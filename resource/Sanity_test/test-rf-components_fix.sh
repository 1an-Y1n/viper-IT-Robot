#!/bin/bash
#
# test-rf-components.sh -- /rf-components get / set / get round trip
#
# Model change (CAMP-1086, YANG update CAMP-2540)
# -------------------------------------------------
# The scalar leaf
#     /rf-components/ds-output-attenuation-db
# no longer exists. It is now a list keyed by port:
#     /rf-components/ds-output-port-atten[port=<PORT>]/attenuation-db
# i.e. the same shape ds-output-port-atten-volatile already had (see
# setDsOutputPortAttenVolatile.sh, which addresses AMP_PORT_MAIN / AMP_PORT_AUX /
# AMP_PORT_AUX2). On the current build a GET of the old path returns null, so the
# previous script computed "null + 1" and compared against null.
#
# Two further fixes, independent of the path:
#   * the jq rule was built with single quotes and then concatenated with
#     "$updated_ds_output_attenuation_db == $new_ds_output_attenuation_db";
#     jq treats those as *variables* and fails with "not defined", which made
#     the whole case fail regardless of the values;
#   * "$($cmd_str)" word-splits and globs the command. The path now contains
#     '[' and ']', so the array is invoked directly instead.
#
# RF_COMPONENT_PORT may be exported to pin a port; otherwise the first key of
# ds-output-port-atten is used.

# Number of keys under /rf-components on this build. Was 14 before CAMP-2540
# added north-afe-equalization-db, south-ds-eq-switch-path, north-us-pa-bias,
# south-ds-pa-bias and turned north-afe-attenuation-db into a list.
RF_COMPONENT_FIELD_COUNT=17
RF_COMPONENT_PORT="${RF_COMPONENT_PORT:-}"

_rf_components_set_atten() {
    # $1 = port, $2 = attenuation in dB
    local port="$1"
    local value="$2"
    gnmic "${gnmic_global_flags[@]}" --timeout 5s set \
        --update "/rf-components/ds-output-port-atten[port=${port}]/attenuation-db:::float:::${value}"
}

test_RF_Components_GetSetGet() {
    local cmd get_result status rule jq_result port existing new_value updated cmp

    # ---------- 1. GET ----------
    cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout" "5s"
        "get"
        "--values-only"
        "--path" "/rf-components"
    )
    echo "CMD: ${cmd[*]}"
    get_result=$("${cmd[@]}")
    status=$?
    echo "GET: $get_result"
    if [ "$status" -ne 0 ]; then
        set_test_error "$get_result"
        return 1
    fi

    # ---------- 2. shape of the whole container ----------
    rule="(type == \"array\") and (length == 1) and (.[0] | type == \"object\") and (.[0] | length == ${RF_COMPONENT_FIELD_COUNT})"
    jq_result=$(printf '%s' "$get_result" | jq -c -r "$rule")
    status=$?
    echo "VALIDATE: $rule"
    echo "JQ: $jq_result"
    if [ "$status" -ne 0 ]; then
        set_test_error "$jq_result"
        return 1
    fi
    if [ "$jq_result" != "true" ]; then
        set_test_error "Expected true, got $jq_result"
        return 1
    fi

    # ---------- 3. which port ----------
    if [ -n "$RF_COMPONENT_PORT" ]; then
        port="$RF_COMPONENT_PORT"
    else
        port=$(printf '%s' "$get_result" | jq -r '.[0]["ds-output-port-atten"] | keys[0] // empty')
        status=$?
        if [ "$status" -ne 0 ] || [ -z "$port" ]; then
            set_test_error "ds-output-port-atten returned no port key"
            return 1
        fi
    fi
    echo "PORT: $port"

    # ---------- 4. current value ----------
    existing=$(printf '%s' "$get_result" | jq -r --arg p "$port" \
        '.[0]["ds-output-port-atten"][$p]["attenuation-db"] // empty')
    if [ -z "$existing" ]; then
        set_test_error "ds-output-port-atten[$port]/attenuation-db is missing"
        return 1
    fi
    echo "EXISTING: $existing"

    new_value=$(awk -v v="$existing" 'BEGIN { printf "%.1f", v + 1 }')
    echo "NEW: $new_value"

    # ---------- 5. SET the new value ----------
    echo "CMD: gnmic ${gnmic_global_flags[*]} --timeout 5s set --update /rf-components/ds-output-port-atten[port=${port}]/attenuation-db:::float:::${new_value}"
    get_result=$(_rf_components_set_atten "$port" "$new_value")
    status=$?
    echo "SET: $get_result"
    if [ "$status" -ne 0 ]; then
        set_test_error "$get_result"
        return 1
    fi

    rule='(.["results"] | length == 1) and (.["results"][0]["operation"] == "UPDATE")'
    jq_result=$(printf '%s' "$get_result" | jq -c -r "$rule")
    status=$?
    echo "VALIDATE: $rule"
    echo "JQ: $jq_result"
    if [ "$status" -ne 0 ] || [ "$jq_result" != "true" ]; then
        _rf_components_set_atten "$port" "$existing" >/dev/null
        set_test_error "SET not acknowledged: ${jq_result:-$get_result}"
        return 1
    fi

    # ---------- 6. read back and compare ----------
    cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout" "5s"
        "get"
        "--values-only"
        "--path" "/rf-components"
    )
    echo "CMD: ${cmd[*]}"
    get_result=$("${cmd[@]}")
    status=$?
    echo "GET: $get_result"
    if [ "$status" -ne 0 ]; then
        _rf_components_set_atten "$port" "$existing" >/dev/null
        set_test_error "$get_result"
        return 1
    fi

    updated=$(printf '%s' "$get_result" | jq -r --arg p "$port" \
        '.[0]["ds-output-port-atten"][$p]["attenuation-db"] // empty')
    echo "UPDATED: $updated"

    # float compare with a tolerance, do not rely on string equality
    cmp=$(awk -v a="$updated" -v b="$new_value" \
        'BEGIN { d = a - b; if (d < 0) d = -d; print (d < 0.001) ? "true" : "false" }')
    echo "COMPARE: updated=$updated expected=$new_value -> $cmp"

    # ---------- 7. always restore ----------
    _rf_components_set_atten "$port" "$existing" >/dev/null
    local restore_status=$?
    echo "RESTORE: ds-output-port-atten[$port]/attenuation-db -> $existing (status=$restore_status)"

    if [ "$cmp" != "true" ]; then
        set_test_error "Read back $updated, expected $new_value"
        return 1
    fi
    if [ "$restore_status" -ne 0 ]; then
        set_test_error "Restore of $existing failed"
        return 1
    fi

    return 0
}

# Add the test function to the test suite
test_suite+=("test_RF_Components_GetSetGet")

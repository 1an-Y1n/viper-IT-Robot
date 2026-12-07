#!/bin/bash
#
# test-ds-us-profiles.sh -- /ds-profile and /us-profile get / set / get round trips
#
# Model change (CAMP-2540 YANG update)
# ------------------------------------
# /ds-profile/step[step-index=*] and /ds-profile/oob[oob-index=*] are not in
# the tree of every unit any more. A profile without steps answers
#     path elem:{name:"ds-profile"} elem:{name:"step" ...} not found
# to a GET of the step list, and the container then carries
# ds-port-configuration alone. The previous script pinned
#     (length == 1) and (.[0] | length == 2)
# so it failed on its first rule and never got to the SET.
#
# What this version does instead:
#   * the shape rule checks ds-port-configuration (both ports, the fields the
#     script reads) and no longer counts the keys of the top level;
#   * the steps and the oob entries that are in the tree are written back
#     unchanged, so the SET stays one atomic request that carries every path
#     of the container; a unit without them sends the five port fields alone;
#   * the read back is compared with a tolerance: the gNMI server answers a
#     float32 (47.400001525878906 for 47.4), so "==" on the JSON numbers is
#     false although the value is the one that was written;
#   * "$($cmd_str)" word-splits and globs the command, and the paths carry
#     '[' and ']': the array is invoked directly;
#   * the original values are written back on every path, also when the SET
#     was not acknowledged or the read back does not match (the previous
#     script returned before its restore).

test_DownStreamProfile_GetSetGet() {
    local cmd get_result status rule jq_result
    local existing_data_set_name existing_ds_power_max_freq_dbmv
    local existing_ds_power_min_freq_dbmv existing_max_freq_hertz existing_min_freq_hertz
    local new_ds_power_max_freq_dbmv updated_ds_power_max_freq_dbmv cmp restore_result
    local index value expected set_ok
    local extra=() set_args=() restore_args=()

    # ---------- 1. GET ----------
    cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout" "5s"
        "get"
        "--values-only"
        "--path" "/ds-profile"
    )
    echo "CMD: ${cmd[*]}"
    # 2>&1: the error of a refused request is printed on stderr, and it is the
    # only thing that says why the check failed.
    get_result=$("${cmd[@]}" 2>&1)
    status=$?
    echo "GET: $get_result"
    if [ "$status" -ne 0 ]; then
        set_test_error "$get_result"
        return 1
    fi

    # ---------- 2. shape of the container ----------
    # ds-port-configuration has to be there with both ports and the five
    # fields the script reads (plus the port itself). The keys of the top
    # level are not counted: a unit without steps carries ds-port-configuration
    # alone.
    rule='(type == "array") and (length == 1) and (.[0] | type == "object") and (.[0]["ds-port-configuration"] | type == "object") and (.[0]["ds-port-configuration"] | length == 2) and (.[0]["ds-port-configuration"]["AMP_PORT_NORTH"] | length == 6) and (.[0]["ds-port-configuration"]["AMP_PORT_SOUTH"] | length == 6)'
    jq_result=$(printf '%s' "$get_result" | jq -c -r "$rule")
    status=$?
    echo "VALIDATE: $rule"
    echo "JQ: $jq_result"
    if [ "$status" -ne 0 ] || [ "$jq_result" != "true" ]; then
        set_test_error "Expected true, got $jq_result"
        return 1
    fi

    # ---------- 3. the values that are there ----------
    existing_data_set_name=$(printf '%s' "$get_result" | jq -r '.[0]["ds-port-configuration"]["AMP_PORT_NORTH"]["data-set-name"]')
    existing_ds_power_max_freq_dbmv=$(printf '%s' "$get_result" | jq -r '.[0]["ds-port-configuration"]["AMP_PORT_NORTH"]["ds-power-max-freq-dbmv"]')
    existing_ds_power_min_freq_dbmv=$(printf '%s' "$get_result" | jq -r '.[0]["ds-port-configuration"]["AMP_PORT_NORTH"]["ds-power-min-freq-dbmv"]')
    existing_max_freq_hertz=$(printf '%s' "$get_result" | jq -r '.[0]["ds-port-configuration"]["AMP_PORT_NORTH"]["max-frequency-hertz"]')
    existing_min_freq_hertz=$(printf '%s' "$get_result" | jq -r '.[0]["ds-port-configuration"]["AMP_PORT_NORTH"]["min-frequency-hertz"]')
    echo "EXISTING: name=$existing_data_set_name max=$existing_ds_power_max_freq_dbmv min=$existing_ds_power_min_freq_dbmv max-hz=$existing_max_freq_hertz min-hz=$existing_min_freq_hertz"

    # ---------- 4. the steps and the oob entries that are in the tree ----------
    # They are written back unchanged, so that the SET carries every path of
    # the container. A unit without them sends the five port fields alone.
    for index in $(printf '%s' "$get_result" | jq -r 'if .[0]["step"] == null then empty else .[0]["step"] | keys[] end'); do
        value=$(printf '%s' "$get_result" | jq -r --arg i "$index" '.[0]["step"][$i]["step-db"]')
        extra+=(--update "/ds-profile/step[step-index=${index}]/step-db:::float:::${value}")
        value=$(printf '%s' "$get_result" | jq -r --arg i "$index" '.[0]["step"][$i]["step-frequency-hz"]')
        extra+=(--update "/ds-profile/step[step-index=${index}]/step-frequency-hz:::uint:::${value}")
    done
    for index in $(printf '%s' "$get_result" | jq -r 'if .[0]["oob"] == null then empty else .[0]["oob"] | keys[] end'); do
        value=$(printf '%s' "$get_result" | jq -r --arg i "$index" '.[0]["oob"][$i]["center-frequency-hz"]')
        extra+=(--update "/ds-profile/oob[oob-index=${index}]/center-frequency-hz:::uint:::${value}")
        value=$(printf '%s' "$get_result" | jq -r --arg i "$index" '.[0]["oob"][$i]["channel-bandwidth-hz"]')
        extra+=(--update "/ds-profile/oob[oob-index=${index}]/channel-bandwidth-hz:::uint:::${value}")
        value=$(printf '%s' "$get_result" | jq -r --arg i "$index" '.[0]["oob"][$i]["channel-power-dbmv-tcp"]')
        extra+=(--update "/ds-profile/oob[oob-index=${index}]/channel-power-dbmv-tcp:::float:::${value}")
    done
    echo "EXTRA UPDATES: $(( ${#extra[@]} / 2 )) (the steps and the oob entries that are in the tree)"

    # ---------- 5. SET the new ds-power-max-freq-dbmv ----------
    new_ds_power_max_freq_dbmv=$(awk -v v="$existing_ds_power_max_freq_dbmv" 'BEGIN { printf "%.1f", v + 1 }')
    echo "NEW: $new_ds_power_max_freq_dbmv"
    expected=$(( 5 + ${#extra[@]} / 2 ))
    set_args=(
        "--update" "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/data-set-name:::string:::${existing_data_set_name}"
        "--update" "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-max-freq-dbmv:::float:::${new_ds_power_max_freq_dbmv}"
        "--update" "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-min-freq-dbmv:::float:::${existing_ds_power_min_freq_dbmv}"
        "--update" "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/max-frequency-hertz:::uint:::${existing_max_freq_hertz}"
        "--update" "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/min-frequency-hertz:::uint:::${existing_min_freq_hertz}"
        "${extra[@]}"
    )
    restore_args=(
        "--update" "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/data-set-name:::string:::${existing_data_set_name}"
        "--update" "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-max-freq-dbmv:::float:::${existing_ds_power_max_freq_dbmv}"
        "--update" "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-min-freq-dbmv:::float:::${existing_ds_power_min_freq_dbmv}"
        "--update" "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/max-frequency-hertz:::uint:::${existing_max_freq_hertz}"
        "--update" "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/min-frequency-hertz:::uint:::${existing_min_freq_hertz}"
        "${extra[@]}"
    )
    cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout" "5s"
        "set"
        "${set_args[@]}"
    )
    echo "CMD: ${cmd[*]}"
    # 2>&1: the error of a refused request is printed on stderr, and it is the
    # only thing that says why the check failed.
    get_result=$("${cmd[@]}" 2>&1)
    status=$?
    echo "SET: $get_result"
    rule='(.["results"] | length == '"${expected}"') and (.["results"] | map(.["operation"]) | unique == ["UPDATE"])'
    jq_result=$(printf '%s' "$get_result" | jq -c -r "$rule")
    set_ok=false
    if [ "$status" -eq 0 ] && [ "$jq_result" == "true" ]; then
        set_ok=true
    fi
    echo "VALIDATE: $rule"
    echo "JQ: $jq_result"

    # ---------- 6. read back and compare ----------
    cmp="false"
    if [ "$set_ok" == "true" ]; then
        cmd=(
            "gnmic"
            "${gnmic_global_flags[@]}"
            "--timeout" "5s"
            "get"
            "--values-only"
            "--path" "/ds-profile"
        )
        echo "CMD: ${cmd[*]}"
        # 2>&1: the error of a refused request is printed on stderr, and it is the
    # only thing that says why the check failed.
    get_result=$("${cmd[@]}" 2>&1)
        status=$?
        echo "GET: $get_result"
        if [ "$status" -ne 0 ]; then
            set_test_error "$get_result"
        else
            updated_ds_power_max_freq_dbmv=$(printf '%s' "$get_result" | jq -r '.[0]["ds-port-configuration"]["AMP_PORT_NORTH"]["ds-power-max-freq-dbmv"]')
            # float compare with a tolerance, do not rely on string equality
            cmp=$(awk -v a="$updated_ds_power_max_freq_dbmv" -v b="$new_ds_power_max_freq_dbmv" \
                'BEGIN { d = a - b; if (d < 0) d = -d; print (d < 0.001) ? "true" : "false" }')
            echo "COMPARE: updated=$updated_ds_power_max_freq_dbmv expected=$new_ds_power_max_freq_dbmv -> $cmp"
        fi
    fi

    # ---------- 7. always restore ----------
    cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout" "5s"
        "set"
        "${restore_args[@]}"
    )
    echo "CMD: ${cmd[*]}"
    # 2>&1: the error of a refused request is printed on stderr, and it is the
    # only thing that says why the check failed.
    get_result=$("${cmd[@]}" 2>&1)
    status=$?
    echo "RESTORE: $get_result"
    rule='(.["results"] | length == '"${expected}"') and (.["results"] | map(.["operation"]) | unique == ["UPDATE"])'
    restore_result=$(printf '%s' "$get_result" | jq -c -r "$rule")
    echo "RESTORE VALIDATE: $rule"
    echo "RESTORE JQ: $restore_result"

    # ---------- 8. verdict ----------
    if [ "$set_ok" != "true" ]; then
        set_test_error "SET not acknowledged: ${jq_result:-$get_result}"
        return 1
    fi
    if [ "$cmp" != "true" ]; then
        set_test_error "Read back ${updated_ds_power_max_freq_dbmv:-nothing}, expected $new_ds_power_max_freq_dbmv"
        return 1
    fi
    if [ "$status" -ne 0 ] || [ "$restore_result" != "true" ]; then
        set_test_error "Restore of the ds-profile failed"
        return 1
    fi
    return 0
}

test_UpStreamProfile_GetSetGet() {
    local cmd get_result status rule jq_result
    local existing_rlsp_dbmv new_rlsp_dbmv updated_rlsp_dbmv cmp restore_result set_ok

    # ---------- 1. GET ----------
    cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout" "5s"
        "get"
        "--values-only"
        "--path" "/us-profile"
    )
    echo "CMD: ${cmd[*]}"
    # 2>&1: the error of a refused request is printed on stderr, and it is the
    # only thing that says why the check failed.
    get_result=$("${cmd[@]}" 2>&1)
    status=$?
    echo "GET: $get_result"
    if [ "$status" -ne 0 ]; then
        set_test_error "$get_result"
        return 1
    fi

    # ---------- 2. shape of the container ----------
    rule='(type == "array") and (length == 1) and (.[0] | type == "object") and (.[0]["us-port-configuration"] | type == "object") and (.[0]["us-port-configuration"] | length == 2) and (.[0]["us-port-configuration"]["AMP_PORT_NORTH"] | length == 2) and (.[0]["us-port-configuration"]["AMP_PORT_SOUTH"] | length == 2)'
    jq_result=$(printf '%s' "$get_result" | jq -c -r "$rule")
    status=$?
    echo "VALIDATE: $rule"
    echo "JQ: $jq_result"
    if [ "$status" -ne 0 ] || [ "$jq_result" != "true" ]; then
        set_test_error "Expected true, got $jq_result"
        return 1
    fi

    # ---------- 3. the value that is there ----------
    existing_rlsp_dbmv=$(printf '%s' "$get_result" | jq -r '.[0]["us-port-configuration"]["AMP_PORT_NORTH"]["rlsp-dbmv"]')
    echo "EXISTING: $existing_rlsp_dbmv"

    # ---------- 4. SET the new rlsp-dbmv ----------
    new_rlsp_dbmv=$(awk -v v="$existing_rlsp_dbmv" 'BEGIN { printf "%.1f", v + 1 }')
    echo "NEW: $new_rlsp_dbmv"
    cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout" "5s"
        "set"
        "--update" "/us-profile/us-port-configuration[port=AMP_PORT_NORTH]/rlsp-dbmv:::float:::${new_rlsp_dbmv}"
    )
    echo "CMD: ${cmd[*]}"
    # 2>&1: the error of a refused request is printed on stderr, and it is the
    # only thing that says why the check failed.
    get_result=$("${cmd[@]}" 2>&1)
    status=$?
    echo "SET: $get_result"
    rule='(.["results"] | length == 1) and (.["results"] | map(.["operation"]) | unique == ["UPDATE"])'
    jq_result=$(printf '%s' "$get_result" | jq -c -r "$rule")
    set_ok=false
    if [ "$status" -eq 0 ] && [ "$jq_result" == "true" ]; then
        set_ok=true
    fi
    echo "VALIDATE: $rule"
    echo "JQ: $jq_result"

    # ---------- 5. read back and compare ----------
    cmp="false"
    if [ "$set_ok" == "true" ]; then
        cmd=(
            "gnmic"
            "${gnmic_global_flags[@]}"
            "--timeout" "5s"
            "get"
            "--values-only"
            "--path" "/us-profile"
        )
        echo "CMD: ${cmd[*]}"
        # 2>&1: the error of a refused request is printed on stderr, and it is the
    # only thing that says why the check failed.
    get_result=$("${cmd[@]}" 2>&1)
        status=$?
        echo "GET: $get_result"
        if [ "$status" -ne 0 ]; then
            set_test_error "$get_result"
        else
            updated_rlsp_dbmv=$(printf '%s' "$get_result" | jq -r '.[0]["us-port-configuration"]["AMP_PORT_NORTH"]["rlsp-dbmv"]')
            # float compare with a tolerance, do not rely on string equality
            cmp=$(awk -v a="$updated_rlsp_dbmv" -v b="$new_rlsp_dbmv" \
                'BEGIN { d = a - b; if (d < 0) d = -d; print (d < 0.001) ? "true" : "false" }')
            echo "COMPARE: updated=$updated_rlsp_dbmv expected=$new_rlsp_dbmv -> $cmp"
        fi
    fi

    # ---------- 6. always restore ----------
    cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout" "5s"
        "set"
        "--update" "/us-profile/us-port-configuration[port=AMP_PORT_NORTH]/rlsp-dbmv:::float:::${existing_rlsp_dbmv}"
    )
    echo "CMD: ${cmd[*]}"
    # 2>&1: the error of a refused request is printed on stderr, and it is the
    # only thing that says why the check failed.
    get_result=$("${cmd[@]}" 2>&1)
    status=$?
    echo "RESTORE: $get_result"
    rule='(.["results"] | length == 1) and (.["results"] | map(.["operation"]) | unique == ["UPDATE"])'
    restore_result=$(printf '%s' "$get_result" | jq -c -r "$rule")
    echo "RESTORE VALIDATE: $rule"
    echo "RESTORE JQ: $restore_result"

    # ---------- 7. verdict ----------
    if [ "$set_ok" != "true" ]; then
        set_test_error "SET not acknowledged: ${jq_result:-$get_result}"
        return 1
    fi
    if [ "$cmp" != "true" ]; then
        set_test_error "Read back ${updated_rlsp_dbmv:-nothing}, expected $new_rlsp_dbmv"
        return 1
    fi
    if [ "$status" -ne 0 ] || [ "$restore_result" != "true" ]; then
        set_test_error "Restore of the us-profile failed"
        return 1
    fi
    return 0
}

# Add the test functions to the test suite
test_suite+=("test_DownStreamProfile_GetSetGet")
test_suite+=("test_UpStreamProfile_GetSetGet")

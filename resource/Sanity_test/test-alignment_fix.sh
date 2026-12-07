#!/bin/sh

test_AmpAlignment_Get() {
    local cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout 10s"
        "get"
        "--values-only"
        "--path /amp-alignment[alignment-type=*]"
    )
    local cmd_str="${cmd[@]}"
    echo "CMD: $cmd_str"

    local get_result=$($cmd_str)
    local status=$?
    echo "GET: $get_result"
    if [ $status -ne 0 ]; then
        set_test_error "$get_result"
        return 1
    fi
    local rule='(length == 5) and (.[0] | length == 3)'
    local jq_result=$(echo "$get_result" | jq -c -r "$rule")
    status=$?
    echo "VALIDATE: $rule"
    echo "JQ: $jq_result"
    if [ $status -ne 0 ]; then
        set_test_error "$jq_result"
        return 1
    fi

    if [ "$jq_result" == "true" ]; then
        return 0
    else
        set_test_error "Expected true, got $jq_result"
        return 1
    fi
}

test_AmpAlignment_All_Subscribe_Once() {
    local cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout 10s"
        "sub"
        "--mode once"
        "--path /amp-alignment[alignment-type=*]"
    )
    local cmd_str="${cmd[@]}"
    echo "CMD: $cmd_str"

    local get_result=$($cmd_str)
    local status=$?
    echo "GET: $get_result"
    if [ $status -ne 0 ]; then
        set_test_error "$get_result"
        return 1
    fi
    local rule='(.updates | length == 15)'
    local jq_result=$(echo "$get_result" | jq -c -r "$rule")
    status=$?
    echo "VALIDATE: $rule"
    echo "JQ: $jq_result"
    if [ $status -ne 0 ]; then
        set_test_error "$jq_result"
        return 1
    fi

    if [ "$jq_result" == "true" ]; then
        return 0
    else
        set_test_error "Expected true, got $jq_result"
        return 1
    fi
}

ampAlignmentGetSetGet() {
    local stage=$1
    # Get
    local cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout 10s"
        "get"
        "--values-only"
        "--path /amp-alignment[alignment-type=$stage]"
    )
    local cmd_str="${cmd[@]}"
    echo "CMD: $cmd_str"

    local get_result=$($cmd_str)
    local status=$?
    echo "GET: $get_result"
    if [ $status -ne 0 ]; then
        set_test_error "$get_result"
        return 1
    fi
    local rule='(.[0]["alignment-status"] == "ALIGN_STATUS_ALIGNED") or (.[0]["alignment-status"] == "ALIGN_STATUS_UNALIGNED")'
    local jq_result=$(echo "$get_result" | jq -r "$rule")
    status=$?
    echo "VALIDATE: $rule"
    echo "JQ: $jq_result"
    if [ $status -ne 0 ]; then
        set_test_error "$jq_result"
        return 1
    fi

    if [ "$jq_result" != "true" ]; then
        set_test_error "Expected true, got $jq_result"
        return 1
    fi
    # Set
    cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout 10s"
        "set"
        "--update /amp-alignment[alignment-type=$stage]/alignment-type:::string:::$stage"
        "--update /amp-alignment[alignment-type=$stage]/alignment-status:::string:::ALIGN_STATUS_IN_PROGRESS"
    )
    cmd_str="${cmd[@]}"
    echo "CMD: $cmd_str"

    local set_result=$($cmd_str)
    status=$?
    echo "SET: $set_result"
    if [ $status -ne 0 ]; then
        set_test_error "$set_result"
        return 1
    fi
    rule='(.["results"] | length == 2)'
    jq_result=$(echo "$set_result" | jq -r "$rule")
    status=$?
    echo "VALIDATE: $rule"
    echo "JQ: $jq_result"
    if [ $status -ne 0 ]; then
        set_test_error "$jq_result"
        return 1
    fi

    if [ "$jq_result" != "true" ]; then
        set_test_error "Expected true, got $jq_result"
        return 1
    fi

    #Get loop
    cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout 10s"
        "get"
        "--values-only"
        "--path /amp-alignment[alignment-type=$stage]"
    )
    cmd_str="${cmd[@]}"
    echo "CMD: $cmd_str"

    local start_time=$(date +%s)
    local timeout=300
    local interval=20
    local get_loop_result=""

    while true; do
        get_loop_result=$($cmd_str)
        status=$?
        echo "GET: $get_loop_result"
        if [ $status -ne 0 ]; then
            set_test_error "$get_loop_result"
            return 1
        fi

        rule='(.[0]["alignment-status"] == "ALIGN_STATUS_ALIGNED")'
        jq_result=$(echo "$get_loop_result" | jq -r "$rule")
        status=$?
        echo "VALIDATE: $rule"
        echo "JQ status: $status"
        echo "JQ: $jq_result"
        if [ $status -ne 0 ]; then
            set_test_error "$jq_result"
            return 1
        fi

        if [ "$jq_result" == "true" ]; then
            return 0
        fi

        current_time=$(date +%s)
        elapsed_time=$((current_time - start_time))
        if [ $elapsed_time -ge $timeout ]; then
            set_test_error "Timeout"
            return 1
        fi

        sleep $interval
    done
}

test_AmpAlignment_DsStage1_Get_Set_Get() {
    ampAlignmentGetSetGet "ALIGN_DOWNSTREAM_STAGE_1"
}

test_AmpAlignment_DsStage2_Get_Set_Get() {
    ampAlignmentGetSetGet "ALIGN_DOWNSTREAM_STAGE_2"
}

test_AmpAlignment_DsStage3_Get_Set_Get() {
    ampAlignmentGetSetGet "ALIGN_DOWNSTREAM_STAGE_3"
}

test_AmpAlignment_Us_Get_Set_Get() {
    ampAlignmentGetSetGet "ALIGN_UPSTREAM"
}

test_AmpAlignment_Full() {
    test_AmpAlignment_DsStage1_Get_Set_Get && \
    test_AmpAlignment_DsStage2_Get_Set_Get && \
    test_AmpAlignment_DsStage3_Get_Set_Get && \
    test_AmpAlignment_Us_Get_Set_Get
}

# Add the test function to the test suite
test_suite+=("test_AmpAlignment_Get")
test_suite+=("test_AmpAlignment_All_Subscribe_Once")
test_suite+=("test_AmpAlignment_Full")

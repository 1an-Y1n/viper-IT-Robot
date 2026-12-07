#!/bin/sh

test_NorthPortStatus_Get() {
    local cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout 5s"
        "get"
        "--values-only"
        "--path /north-port-status"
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
    local rule='(length == 1) and (.[] | length == 15) and (.[0]."enabled" == true)'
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

test_NorthPortMonitorStatus_Get() {
    local cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout 5s"
        "get"
        "--values-only"
        "--path /north-port-monitor-status"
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
    local rule='(length == 1) and (.[] | length == 7) and (.[0]."enabled" == true)'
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

test_SouthPortStatus_Get() {
    local cmd=(
        "gnmic"
        "${gnmic_global_flags[@]}"
        "--timeout 5s"
        "get"
        "--values-only"
        "--path /south-port-status"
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
    local rule='(length == 1) and (.[] | length == 21) and (.[0]."enabled" == true)'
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

# Add the test function to the test suite
test_suite+=("test_NorthPortStatus_Get")
test_suite+=("test_NorthPortMonitorStatus_Get")
test_suite+=("test_SouthPortStatus_Get")

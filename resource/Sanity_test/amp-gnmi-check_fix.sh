#!/bin/sh

show_help() {
    echo "Usage: $0 [options]"
    echo "Options:"
    echo "  -h, --help          Show help message"
    echo "  -t, --test <value>  Specify test prefix to be executed"
    echo "  -c, --config <file> Specify config file (default: config.json)"
}

script_path=$(realpath "$0")
script_dir=$(dirname "$script_path")

test_selected=()
config_file_path="/etc/amp/gnmi/config.json"
script_dir=/usr/bin
script_path=/data/Sanity_test/amp-gnmi-check_fix.sh
echo "args: $#"

while [[ "$#" -gt 0 ]]; do
    case $1 in
        -h|--help)
            show_help
            exit 0
            ;;
        -t|--test)
            if [[ -n "$2" && "$2" != -* ]]; then
                test_selected+=("$2")
                shift
            else
                echo "Error: --test requires a value"
                show_help
                exit 1
            fi
            ;;
        -c|--config)
            if [[ -n "$2" && "$2" != -* ]]; then
                config_file_path=$(realpath "$2")
                if [[ ! -f "$config_file_path" ]]; then
                    echo "Error: Config file $config_file_path does not exist"
                    exit 1
                fi
                if [[ ! -r "$config_file_path" ]]; then
                    echo "Error: Config file $config_file_path is not readable"
                    exit 1
                fi
                shift
            else
                echo "Error: --config requires a value"
                show_help
                exit 1
            fi
            ;;
        *)
            echo "Unknown option: $1"
            show_help
            exit 1
            ;;
    esac
    shift
done

settings=$(jq -c -r '.settings' "$config_file_path")
gnmic_global_flags=$(echo $settings | jq -c -r '.[] | select(.name == "gnmic") | .args[]')
IFS=$'\n' read -r -d '' -a gnmic_global_flags <<< "$gnmic_global_flags"

if [ "${#gnmic_global_flags[@]}" -eq 0 ]; then
    gnmic_global_flags=("-a" "127.0.0.1:9339" "--insecure")
fi

test_error=""

set_test_error() {
    test_error="$1"
}

print_test_error() {
    if [ -n "$test_error" ]; then
        echo "Error: $test_error"
    fi
}

test_suite=()

script_dir_fix=/data/Sanity_test
source "$script_dir_fix/test-alignment_fix.sh"
source "$script_dir_fix/test-ds-us-profiles_fix.sh"
source "$script_dir/test-ec-measurement.sh"
source "$script_dir/test-identification.sh"
source "$script_dir_fix/test-port-status_fix.sh"
source "$script_dir_fix/test-rf-components_fix.sh"
source "$script_dir/test-spectrum-allocation.sh"
source "$script_dir/test-upgrade.sh"

test_results=()
test_passed_count=0
test_failed_count=0

echo "Running tests..."
test_global_start_time=$(date +%s)
for test in "${test_suite[@]}"; do
    if [ "${#test_selected[@]}" -gt 0 ]; then
        found=false
        for selected in "${test_selected[@]}"; do
            if [[ "$test" == "$selected"* ]]; then
                found=true
                break
            fi
        done
        if [ "$found" = false ]; then
            continue
        fi
    fi

    echo "----------------------------------------"
    echo "Running test: $test"
    test_start_time=$(date +%s)
    $test
    status=$?
    if [ $status -eq 0 ]; then
        test_passed_count=$((test_passed_count + 1))
        test_results+=("$test:PASS")
    else
        test_failed_count=$((test_failed_count + 1))
        test_results+=("$test:FAIL")
        print_test_error
    fi
    test_end_time=$(date +%s)
    test_duration=$((test_end_time - test_start_time))
    echo "Test duration: $test_duration second(s)"

done

test_global_end_time=$(date +%s)
test_global_duration=$((test_global_end_time - test_global_start_time))

source "$script_dir/colors.sh"

echo "----------------------------------------"
echo "Total: ${#test_suite[@]}; Run: $(($test_passed_count + $test_failed_count)); Passed: $test_passed_count; Failed: $test_failed_count"
echo "Took: $test_global_duration second(s)"
echo ""
for result in "${test_results[@]}"; do
    key="${result%%:*}"
    value="${result##*:}"
    if [ "$value" == "PASS" ]; then
        value=$(set_green "$value")
    else
        value=$(set_red "$value")
    fi
    echo "[$value] - $key"
done

if [ $test_failed_count -gt 0 ]; then
    exit 1
fi

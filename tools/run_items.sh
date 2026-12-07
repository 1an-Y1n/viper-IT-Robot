#!/usr/bin/env bash
#
# Run the IT items one by one and record the time each of them took.
#
# One item per Robot run, so the time of every item is measured on its own.
# An item that does not pass is recorded and the campaign goes on.
#
#   ./tools/run_items.sh                 every item of PAB, ALIGNMENT, CUST_FACING
#   ./tools/run_items.sh ALIGNMENT       only that sheet
#   ./tools/run_items.sh ALN-004 CF-050  only those items
#
# ASC is not part of this campaign and CHANGELIST does not exist any more.
#
# The rows go to result/item_timings_<date>.csv and the runs land under
# result/run_<time>_<ITEM>/.
set -u

cd "$(dirname "$0")/.."

SHEET_ARGS=""
ITEMS=()

for arg in "$@"; do
    upper=$(printf '%s' "$arg" | tr '[:lower:]' '[:upper:]')
    case "$upper" in
        PAB|ALIGNMENT|CUST_FACING) SHEET_ARGS="$SHEET_ARGS $upper" ;;
        *) ITEMS+=("$upper") ;;
    esac
done
# Without a sheet and without an item the whole campaign runs.
if [ -z "$SHEET_ARGS" ] && [ ${#ITEMS[@]} -eq 0 ]; then
    SHEET_ARGS="PAB ALIGNMENT CUST_FACING"
fi

# The items of the sheets in the order of the template, then the items that
# were named one by one.
FROM_SHEETS=()
for sheet in $SHEET_ARGS; do
    for dir in IT/"$sheet"/*/; do
        [ -e "$dir" ] || continue
        name=$(basename "$dir")
        case "$name" in
            _*) continue ;;
        esac
        FROM_SHEETS+=("$name")
    done
done
ITEMS=("${FROM_SHEETS[@]+"${FROM_SHEETS[@]}"}" "${ITEMS[@]+"${ITEMS[@]}"}")

CSV="result/item_timings_$(date +%Y%m%d).csv"
if [ ! -f "$CSV" ]; then
    echo "item,sheet,result,tests,pass,fail,skip,elapsed_seconds,elapsed,run" > "$CSV"
fi

FAILED=""
for item in "${ITEMS[@]}"; do
    dir=$(find IT -mindepth 2 -maxdepth 2 -type d -name "$item" | head -1)
    if [ -z "$dir" ]; then
        echo "=== ${item}: there is no such item, skipped"
        continue
    fi
    sheet=$(basename "$(dirname "$dir")")
    run="run_$(date +%Y%m%d_%H%M%S)_${item}"
    echo "=== ${item} -> result/${run}"
    start=$(date +%s)
    .venv/bin/robotcode robot \
        --variable VERSION:"$run" \
        --output-dir "result/$run" \
        "$dir" >"result/${run}.console" 2>&1
    rc=$?
    end=$(date +%s)
    wall=$((end - start))

    line=$(python3 - "$run" <<'PY'
import sys, os, xml.etree.ElementTree as ET
run = sys.argv[1]
path = os.path.join("result", run, "output.xml")
try:
    root = ET.parse(path).getroot()
except Exception:
    print("BROKEN,0,0,0,0")
    raise SystemExit
tests = passed = failed = skipped = 0
result = "PASS"
for suite in root.iter("suite"):
    if not (suite.get("source") or "").endswith(".robot"):
        continue
    for test in suite.findall("test"):
        status = test.find("status")
        state = status.get("status") if status is not None else "FAIL"
        tests += 1
        if state == "PASS":
            passed += 1
        elif state == "FAIL":
            failed += 1
            result = "FAIL"
        elif state == "SKIP":
            skipped += 1
# A suite whose cases are all skipped is not a suite that passed.
if not failed and tests and skipped == tests:
    result = "SKIP"
print("%s,%d,%d,%d,%d" % (result, tests, passed, failed, skipped))
PY
)
    result=$(printf '%s' "$line" | cut -d, -f1)
    tests=$(printf '%s' "$line" | cut -d, -f2)
    passed=$(printf '%s' "$line" | cut -d, -f3)
    failed=$(printf '%s' "$line" | cut -d, -f4)
    skipped=$(printf '%s' "$line" | cut -d, -f5)
    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
        "$item" "$sheet" "$result" "$tests" "$passed" "$failed" "$skipped" \
        "$wall" "$(printf '%dm%02ds' $((wall / 60)) $((wall % 60)))" "$run" >> "$CSV"
    echo "=== ${item}: ${result} (${tests} tests, ${failed} failed, ${wall}s)"
    tail -2 "$CSV"

    if [ "$result" != "PASS" ] || [ "$rc" -ne 0 ]; then
        echo "!!! ${item} did not pass, the campaign goes on"
        FAILED="${FAILED} ${item}"
    fi
done

echo
echo "=== the timings are in ${CSV}"
if [ -n "$FAILED" ]; then
    echo "!!! these items did not pass:${FAILED}"
    exit 1
fi
echo "=== every item passed"

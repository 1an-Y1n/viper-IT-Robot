#!/usr/bin/env bash
#
# Run the IT campaign: the environment check first, then the test items.
#
# A sheet may be named to run only that sheet. The sheets are the ones of the
# LE IT test template: ALIGNMENT, ASC, CHANGELIST, CUST_FACING, PAB. The name
# may be written in any case and more than one sheet may be named.
#
#   ./run_it.sh                   the whole campaign
#   ./run_it.sh ASC               only the ASC sheet
#   ./run_it.sh asc alignment     two sheets, in any case
#   ./run_it.sh -e BENCH ASC      without the cases that need the bench
#   ./run_it.sh --suite PAB-016   only the suites that match
#   ./run_it.sh --sheets          the sheets and how many items they hold
#
# Every argument that is not a sheet is handed over to Robot, so the usual
# options work as well. The run gets its own folder under result/, so the runs
# do not write over each other. The name of the folder carries the sheets of
# the run, so a result of a single sheet says so:
#
#   result/run_20261126_153000_ASC
#
set -eu

cd "$(dirname "$0")"

# ----------------------------------------------------------------- the sheets

# The sheets are the directories under IT/. The generator of the suites takes
# the same names, so the two agree by construction.
sheet_list() {
    local dir name
    for dir in IT/*/; do
        name=$(basename "$dir")
        case "$name" in
            _*) continue ;;   # _generator is not a sheet
        esac
        echo "$name"
    done
}

# The number of items of a sheet: one directory per item, one .robot file in
# it.
item_count() {
    local sheet="$1" file n=0
    for file in "IT/$sheet"/*/*.robot; do
        [ -e "$file" ] || continue
        n=$((n + 1))
    done
    echo "$n"
}

show_sheets() {
    local sheet
    echo "the sheets of the LE IT test template:"
    for sheet in $(sheet_list); do
        printf "  %-12s %3s items   IT/%s\n" \
            "$sheet" "$(item_count "$sheet")" "$sheet"
    done
}

ALL_SHEETS=$(sheet_list)

# --------------------------------------------------------------- the options

# The options of Robot that take a value. The token behind such an option
# belongs to the option and not to the sheet list, so the list has to be known
# to tell "./run_it.sh --suite PAB-016" from "./run_it.sh ASC". This is the
# list of Robot Framework 7.4.2, read out of its own usage, plus the options
# of RobotCode that it accepts as well.
OPTS_WITH_VALUE="argumentfile console consolecolors consolelinks consolemarkers \
consolewidth debugfile doc exclude expandkeywords extension flattenkeywords include \
language listener log loglevel logtitle maxassignlength maxerrorlines metadata name \
output outputdir parseinclude parser prerebotmodifier prerunmodifier pythonpath \
randomize removekeywords report reportbackground reporttitle rerunfailed \
rerunfailedsuites settag skip skiponfailure suite suitestatlevel tagdoc \
tagstatcombine tagstatexclude tagstatinclude tagstatlink task test variable \
variablefile xunit log-level log-format log-style log-filename log-config wrapper"

# The short options of Robot that take a value.
SHORT_WITH_VALUE="A C D F G I K L M N P R S V W b d e i l o r s t v x"

usage() {
    cat <<'USAGE'
usage: ./run_it.sh [sheet ...] [robot options ...]

A sheet is one of ALIGNMENT, ASC, CHANGELIST, CUST_FACING, PAB. Without a
sheet the whole campaign runs. The name may be written in any case.

  ./run_it.sh                   the whole campaign
  ./run_it.sh ASC               only the ASC sheet
  ./run_it.sh asc alignment     two sheets
  ./run_it.sh -e BENCH ASC      without the cases that need the bench
  ./run_it.sh --suite PAB-016   only the suites that match
  ./run_it.sh --sheets          the sheets and how many items they hold
  ./run_it.sh --no-live         without the live view (on by default)

The environment check IT_ENV always runs first: it puts the firmware of the
campaign on the firmware server and tells whether the bench can carry the run.
USAGE
}

# -------------------------------------------------------------- the arguments

SHEETS=()
ROBOT_ARGS=()
PATHS=()
EXPECT_VALUE=0
# The live view (result/<run>/live/live.html) is on by default; it is turned
# off by --no-live or by handing Robot a --listener of one's own.
LIVE=1

while [ $# -gt 0 ]; do
    ARG="$1"
    shift
    if [ "$EXPECT_VALUE" -eq 1 ]; then
        ROBOT_ARGS+=("$ARG")
        EXPECT_VALUE=0
        continue
    fi
    case "$ARG" in
        --help|-h)
            usage
            exit 0 ;;
        --sheets)
            show_sheets
            exit 0 ;;
        --no-live)
            # Without the live listener: no live page, no transcripts, no
            # rendered SSH sessions. The run then leaves only the Robot
            # artifacts behind.
            LIVE=0
            continue ;;
        --*=*)
            # --option=value carries its own value
            ROBOT_ARGS+=("$ARG")
            continue ;;
        --*)
            ROBOT_ARGS+=("$ARG")
            case " $OPTS_WITH_VALUE " in
                *" ${ARG#--} "*) EXPECT_VALUE=1 ;;
            esac
            continue ;;
        -?*)
            ROBOT_ARGS+=("$ARG")
            case " $SHORT_WITH_VALUE " in
                *" ${ARG:1:1} "*) EXPECT_VALUE=1 ;;
            esac
            continue ;;
    esac
    # Not an option and not the value of one: a sheet or a path for Robot.
    UPPER=$(printf '%s' "$ARG" | tr '[:lower:]' '[:upper:]')
    if printf '%s\n' "$ALL_SHEETS" | grep -qx "$UPPER"; then
        SHEETS+=("$UPPER")
        continue
    fi
    if [ -e "$ARG" ]; then
        PATHS+=("$ARG")
        continue
    fi
    echo "!!! '${ARG}' is neither a sheet nor a path"
    show_sheets
    exit 1
done

# ----------------------------------------------------------- what to run

# The environment check first, then the sheets that were named, or the whole
# IT tree when no sheet was named. A path that was given on the command line
# is run as well.
TARGETS=()
for sheet in "${SHEETS[@]+"${SHEETS[@]}"}"; do
    TARGETS+=("IT/$sheet")
done
for path in "${PATHS[@]+"${PATHS[@]}"}"; do
    TARGETS+=("$path")
done
if [ ${#TARGETS[@]} -eq 0 ]; then
    TARGETS=(IT)
fi

RUN="run_$(date +%Y%m%d_%H%M%S)"
for sheet in "${SHEETS[@]+"${SHEETS[@]}"}"; do
    RUN="${RUN}_${sheet}"
done
VERSION="$RUN"

# The DUT has to be there before the campaign starts. It disappears from time
# to time (it reboots itself), and a campaign that runs into a missing DUT
# turns every single case red instead of saying what is wrong.
DUT_HOST=""
if [ -f variables/dut_variables.robot ]; then
    DUT_HOST=$(awk '$1 == "&{SSH_DUT_IT}" {
        for (i = 2; i <= NF; i++) {
            if ($i ~ /^host=/) {
                sub(/^host=/, "", $i)
                print $i
                exit
            }
        }
    }' variables/dut_variables.robot)
else
    echo "!!! variables/dut_variables.robot is missing, the address of the DUT"
    echo "    is unknown, so the campaign cannot check whether the DUT is there"
    exit 1
fi
ping_dut() {
    if [[ "${DUT_HOST}" == *:* ]]; then
        ping -6 -c 1 -W 2 "${DUT_HOST}"
    else
        ping -c 1 -W 2 "${DUT_HOST}"
    fi
}
if [ -n "${DUT_HOST:-}" ]; then
    echo "=== the DUT ${DUT_HOST} has to answer before the campaign starts"
    UP=0
    for _ in $(seq 1 30); do
        if ping_dut >/dev/null 2>&1; then
            UP=1
            break
        fi
        sleep 10
    done
    if [ "${UP}" -eq 0 ]; then
        echo "!!! the DUT ${DUT_HOST} does not answer, the campaign is not started"
        exit 1
    fi
fi

echo "=== the campaign runs into result/${VERSION}"
if [ ${#SHEETS[@]} -gt 0 ]; then
    echo "=== the sheets of this run: ${SHEETS[*]}"
fi
# The live view is the default. A --listener of one's own replaces it.
for arg in "${ROBOT_ARGS[@]+"${ROBOT_ARGS[@]}"}"; do
    case "$arg" in
        --listener*) LIVE=0 ;;
    esac
done
LIVE_ARGS=()
if [ "$LIVE" -eq 1 ]; then
    LIVE_ARGS=(--listener lib/Viper/ViperLiveListener.py)
fi
exec .venv/bin/robotcode robot \
    --variable VERSION:"$VERSION" \
    --output-dir "result/${VERSION}" \
    "${ROBOT_ARGS[@]+"${ROBOT_ARGS[@]}"}" \
    "${LIVE_ARGS[@]+"${LIVE_ARGS[@]}"}" \
    IT_ENV "${TARGETS[@]}"

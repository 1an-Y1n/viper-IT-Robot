*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The NP US state machine tracks the eCM TX power
Documentation    ASC | Algorithm flowchart
...              Verify NP US eCM tracking while eCM is online. Skipped until bench controls are implemented.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-016-1]Track eCM TX power after an NP DS round
    [Documentation]
    ...              Step 1. Verify eCM is online and enable Legacy and eCM tracking
    ...              Step 2. Change eCM TX power through the bench API
    ...              Step 3. Trigger an NP DS round and check the following NP US adjustment
    ...              Step 4. Restore the bench state, AGC flags, mode and log level
    [Tags]    CLI    WRITE    MANUAL_BENCH    robot:skip    BENCH
    VAR    ${sc_log}    ${case_name}-1_np_us.log    scope=TEST
    VAR    &{levels}    EMERG=0    ALERT=1    CRIT=2    ERR=3    WARN=4    NOTE=5    INFO=6    DEBUG=7

    # Step 1. Verify eCM is online and enable Legacy and eCM tracking
    ${snapshot}=    IT COMMON - Run Linux Command And Return    sc_cli asc_calib_snapshot show
    ${end_freq}=    IT COMMON - Get Cli Field    ${snapshot}    ds_end_frequency_hz
    Should Be True    int($end_freq.split()[0]) > 0    msg=Calibration snapshot is missing
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    ${mode}=    IT COMMON - Get Cli Field    ${config}    operationMode
    ${interval}=    IT COMMON - Get Cli Field    ${config}    inputInterval
    ${timeout}=    Evaluate    max(int($interval), 120) + 600
    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
    ${level_line}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
    ${level}=    Evaluate    $level_line.split()[0]
    ${level_number}=    Get From Dictionary    ${levels}    ${level}
    ${cm}=    IT COMMON - Run Linux Command And Return    sc_cli get_snmp_cm_status
    Should Contain    ${cm}    eCM is OPERATIONAL
    ${agc}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    ${legacy}=    IT COMMON - Get Cli Field    ${agc}    Legacy enable
    ${track}=    IT COMMON - Get Cli Field    ${agc}    Track eCM power enable
    Should Be True    $legacy in ('true', 'false') and $track in ('true', 'false')
    VAR    ${external_attempted}    ${FALSE}
    VAR    ${ecm_attempted}    ${FALSE}
    VAR    ${flags_attempted}    ${FALSE}
    TRY
        IT ASC - Enable Debug Logging
        IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 1
        ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
        IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
        IT ASC - ADU State Should Be    TRACKING
        Wait Until Keyword Succeeds    180s    5s    IT ASC - NP DS Should Be Idle
        VAR    ${flags_attempted}    ${TRUE}
        ${set_legacy}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 3 1
        Should Contain    ${set_legacy}    set_agc_config...success
        ${set_track}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 8 1
        Should Contain    ${set_track}    set_agc_config...success
        ${fields}=    Create List    Legacy enable=true    Track eCM power enable=true
        IT COMMON - Wait For Dut Cli Fields    sc_cli get_agc_config    ${fields}    timeout=120    interval=5

        # Step 2. Change eCM TX power through the bench API
        VAR    ${ecm_attempted}    ${TRUE}
        IT ASC EXTERNAL - Deviate ECM TX Power

        # Step 3. Trigger an NP DS round and check the following NP US adjustment
        ${cursor}=    IT COMMON - Read Journal Cursor
        VAR    ${external_attempted}    ${TRUE}
        IT ASC EXTERNAL - Set North Port Input Delta    -3
        VAR    ${journal_cmd}    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
        IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    End of Transient Event    timeout=${timeout}    interval=5
        Wait Until Keyword Succeeds    ${timeout}s    5s    IT ASC - NP US ECM Round Should Be Valid    ${journal_cmd}
    FINALLY

        # Step 4. Restore the bench state, AGC flags, mode and log level
        IF    $external_attempted
            Run Keyword And Continue On Failure    IT ASC EXTERNAL - Restore North Port Signal
        END
        IF    $ecm_attempted
            Run Keyword And Continue On Failure    IT ASC EXTERNAL - Restore ECM TX Power
        END
        IF    $flags_attempted
            Run Keyword And Continue On Failure    IT ASC - Restore Legacy And ECM Tracking Flags    ${legacy}    ${track}
        END
        Run Keyword And Continue On Failure    IT ASC - Restore Operation Mode    ${mode}
        Run Keyword And Continue On Failure    IT ASC - Restore Log Level    ${level}    ${level_number}
    END
*** Keywords ***
Suite Initialization
    log to console  \n\t=== Suite Initialization START ===
    AutomationFlow.automation initial
    SSH_IT_ROOT.Connect    ssh_setting=${SSH_DUT_IT}    level=ROOT    main_log_name=${case_name}-ssh_root.log
    SSH_IT.Connect    ssh_setting=${SSH_DUT_IT}    level=FDX    main_log_name=${case_name}-ssh_fdx.log
    GNMI_IT.Connect    ssh_setting=${SSH_DUT_IT}    gnmi_setting=${GNMI_DUT_IT}    main_log_name=${case_name}-gnmi.log
    log to console  \n\t=== Suite Initialization STOP ===

Suite Teardown
    log to console  \n\t=== Suite Teardown START ===
    # the suite has nothing to clean up
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The RF board is committed at the notify interval
Documentation    ASC | Interval
...              Verify the periodic RF commit (User Guide 10.4). Skipped until north port signal control is implemented.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-019-1]Verify periodic RF commit of an uncommitted adjustment
    [Documentation]
    ...              Step 1. Set the RF notify interval to 900 s and observe its aligned timer
    ...              Step 2. Trigger and record an uncommitted RF attenuation adjustment
    ...              Step 3. Verify the next 900 s timer firing and the RF configuration commit
    ...              Step 4. Restore the signal, notify interval, mode and log level
    [Tags]    CLI    WRITE    MANUAL_BENCH    robot:skip    BENCH
    VAR    ${sc_log}    ${case_name}-1_notify.log    scope=TEST
    VAR    &{levels}    EMERG=0    ALERT=1    CRIT=2    ERR=3    WARN=4    NOTE=5    INFO=6    DEBUG=7

    # Step 1. Set the RF notify interval to 900 s and observe its aligned timer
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
    ${agc}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    ${old}=    IT COMMON - Get Cli Field    ${agc}    Rfboard notify interval
    VAR    ${external_attempted}    ${FALSE}
    TRY
        IT ASC - Enable Debug Logging
        IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 1
        ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
        IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
        IT ASC - ADU State Should Be    TRACKING
        Wait Until Keyword Succeeds    180s    5s    IT ASC - NP DS Should Be Idle
        ${cursor}=    IT ASC - Read Syslog Cursor
        IT ASC - Restore RF Notify Interval    900
        ${target}=    IT ASC - Wait For RF Notify Cycle    ${cursor}    900    960

        # Step 2. Trigger and record an uncommitted RF attenuation adjustment
        ${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
        ${signal_cursor}=    IT ASC - Read Syslog Cursor
        VAR    ${external_attempted}    ${TRUE}
        IT ASC EXTERNAL - Set North Port Input Delta    -3
        IT ASC - Wait For Transient End In Syslog    ${signal_cursor}    ${timeout}
        ${pending}=    Wait Until Keyword Succeeds    30s    5s    IT ASC - RF Adjustment Should Be Pending    ${before}
        ${uptime}=    IT COMMON - Run Linux Command And Return Marked    cut -d ' ' -f 1 /proc/uptime
        Should Be True    float($uptime.strip()) < int($target)    msg=The RF commit deadline passed before the uncommitted adjustment was observed

        # Step 3. Verify the next 900 s timer firing and the RF configuration commit
        IT ASC - Wait For RF Notify Cycle    ${cursor}    900    960    ${target}
        ${commit_log}=    IT ASC - Read Syslog Since    ${cursor}    TryCommitRf
        AscTransient.Validate Rf Commit At Deadline    ${commit_log}    ${target}    5
        ${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
        AscTransient.Validate Rf Adjustment Committed    ${pending}    ${after}
    FINALLY

        # Step 4. Restore the signal, notify interval, mode and log level
        IF    $external_attempted
            Run Keyword And Continue On Failure    IT ASC EXTERNAL - Restore North Port Signal
        END
        Run Keyword And Continue On Failure    IT ASC - Restore RF Notify Interval    ${old}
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

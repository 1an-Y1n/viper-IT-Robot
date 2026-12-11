*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The legacy US temperature compensation follows the eCM tracking flag
Documentation    ASC | Temperature compensation
...              Verify that the legacy US temperature compensation process is controlled by the eCM track flag (User Guide 10.4).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-021-1]Verify legacy US temperature compensation with eCM tracking off and on
    [Documentation]
    ...              Step 1. Enable DEBUG logging and disable eCM tracking
    ...              Step 2. Observe an NP DS round and require the legacy US temperature compensation log
    ...              Step 3. Enable eCM tracking and observe an NP DS round without that log
    ...              Step 4. Restore the original eCM tracking flag and log level
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_temp_comp.log    scope=TEST
    VAR    &{levels}    EMERG=0    ALERT=1    CRIT=2    ERR=3    WARN=4    NOTE=5    INFO=6    DEBUG=7

    # Step 1. Enable DEBUG logging and disable eCM tracking
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
    ${interval}=    IT COMMON - Get Cli Field    ${config}    inputInterval
    Should Be True    int($interval) > 0    msg=Invalid NP DS interval
    ${timeout}=    Evaluate    2 * int($interval) + 600
    ${agc}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    ${track}=    IT COMMON - Get Cli Field    ${agc}    Track eCM power enable
    Should Be True    $track in ('true', 'false')    msg=Invalid eCM tracking value: ${track}
    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
    ${level_line}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
    ${level}=    Evaluate    $level_line.split()[0]
    ${level_number}=    Get From Dictionary    ${levels}    ${level}
    IT ASC - ADU State Should Be    TRACKING
    Wait Until Keyword Succeeds    180s    5s    IT ASC - NP DS Should Be Idle
    VAR    ${track_attempted}    ${FALSE}
    TRY
        IT ASC - Enable Debug Logging
        VAR    ${track_attempted}    ${TRUE}
        IT ASC - Set ECM Tracking    false

        # Step 2. Observe an NP DS round and require the legacy US temperature compensation log
        ${cursor}=    IT ASC - Read Syslog Cursor
        IT ASC - Wait For Legacy US Temperature Compensation    ${cursor}    ${FALSE}    ${interval}    ${timeout}
        IT ASC - Debug Logging Should Be Enabled
        ${agc}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
        IT COMMON - Cli Field Should Equal    ${agc}    Track eCM power enable    false

        # Step 3. Enable eCM tracking and observe an NP DS round without that log
        IT ASC - Set ECM Tracking    true
        ${cursor}=    IT ASC - Read Syslog Cursor
        IT ASC - Wait For Legacy US Temperature Compensation    ${cursor}    ${TRUE}    ${interval}    ${timeout}
        IT ASC - Debug Logging Should Be Enabled
        ${agc}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
        IT COMMON - Cli Field Should Equal    ${agc}    Track eCM power enable    true
    FINALLY

        # Step 4. Restore the original eCM tracking flag and log level
        IF    $track_attempted
            Run Keyword And Continue On Failure    IT ASC - Set ECM Tracking    ${track}
        END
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

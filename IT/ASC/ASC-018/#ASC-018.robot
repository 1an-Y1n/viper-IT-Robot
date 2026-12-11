*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The SP DS rounds run at the configured interval
Documentation    ASC | Interval
...              Verify that the SP DS rounds run at the configured interval (User Guide 10.4).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-018-1]Verify the default and changed loop periods
    [Documentation]
    ...              Step 1. Run in FreeRun with outputInterval=600 and check the measured period
    ...              Step 2. Set outputInterval=900 and check the measured period
    ...              Step 3. Restore the original interval, mode and log level
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_interval.log    scope=TEST
    VAR    &{levels}    EMERG=0    ALERT=1    CRIT=2    ERR=3    WARN=4    NOTE=5    INFO=6    DEBUG=7

    # Step 1. Run in FreeRun with outputInterval=600 and check the measured period
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    ${old}=    IT COMMON - Get Cli Field    ${config}    outputInterval
    ${mode}=    IT COMMON - Get Cli Field    ${config}    operationMode
    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
    ${level_line}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
    ${level}=    Evaluate    $level_line.split()[0]
    ${level_number}=    Get From Dictionary    ${levels}    ${level}
    TRY
        IT ASC - Enable Debug Logging
        IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 1
        ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
        IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
        ${cursor}=    IT ASC - Read Syslog Cursor
        IT ASC - Restore Loop Interval    outputInterval    600
        IT ASC - Wait For Loop Timer Period    ${cursor}    ArmSpDsTimer    600    1260

        # Step 2. Set outputInterval=900 and check the measured period
        ${cursor}=    IT ASC - Read Syslog Cursor
        IT ASC - Restore Loop Interval    outputInterval    900
        IT ASC - Wait For Loop Timer Period    ${cursor}    ArmSpDsTimer    900    1860
    FINALLY

        # Step 3. Restore the original interval, mode and log level
        Run Keyword And Continue On Failure    IT ASC - Restore Loop Interval    outputInterval    ${old}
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

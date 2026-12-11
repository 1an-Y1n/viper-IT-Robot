*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The NP clipping events are detected and reported
Documentation    ASC | Clipping Monitor
...              Verify NP clipping notices and new telemetry. Skipped until the external signal control is implemented and validated.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-026-1]Verify NP clipping event notices and telemetry
    [Documentation]
    ...              Step 1. Verify the 2 second clipping interval and save baseline telemetry
    ...              Step 2. Induce clipping and observe counter growth and the start notice
    ...              Step 3. Restore the signal and check the end notice and new telemetry
    [Tags]    CLI    GNMI    MANUAL_BENCH    robot:skip    BENCH
    VAR    ${sc_log}    ${case_name}-1_clipping.log    scope=TEST

    # Step 1. Verify the 2 second clipping interval and save baseline telemetry
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Number Should Equal    ${config}    clippingInterval    2
    IT ASC - FSM Status Should Be Valid    clipping    Clipping    true
    ${port}=    IT COMMON - Run Linux Command And Return    sc_cli get_north_port_status 0
    ${count}=    IT COMMON - Get Cli Field    ${port}    rx_adc_clip_count
    Should Match Regexp    ${count}    ^[0-9]+$
    VAR    ${path}    asc-telemetry/np-ds-clipping-telemetry/telemetry[timestamp=*]
    ${response}=    IT COMMON - Gnmi Get And Return    ${path}
    ${previous}=    AscTransient.Clipping Telemetry Entries    ${response}
    ${cursor}=    IT ASC - Read Syslog Cursor
    VAR    ${external_attempted}    ${FALSE}
    TRY

        # Step 2. Induce clipping and observe counter growth and the start notice
        VAR    ${external_attempted}    ${TRUE}
        IT ASC EXTERNAL - Induce NP Clipping
        IT ASC - Wait For NP Clip Log    ${cursor}    Clipping Event. Clipping count at NP_DS_AFE is increasing
        ${port}=    IT COMMON - Run Linux Command And Return    sc_cli get_north_port_status 0
        ${after}=    IT COMMON - Get Cli Field    ${port}    rx_adc_clip_count
        Should Be True    int($after) > int($count)    msg=NP AFE clipping counter did not grow

        # Step 3. Restore the signal and check the end notice and new telemetry
        IT ASC EXTERNAL - Restore North Port Signal
        VAR    ${external_attempted}    ${FALSE}
        ${logs}=    IT ASC - Wait For NP Clip Log    ${cursor}    Clipping event over: clip count at NP_DS_AFE no longer increasing
        AscTransient.Validate Clipping Event    ${logs}
        Wait Until Keyword Succeeds    120s    5s    IT ASC - New Clipping Telemetry Should Be Valid    ${previous}
    FINALLY
        IF    $external_attempted
            Run Keyword And Continue On Failure    IT ASC EXTERNAL - Restore North Port Signal
        END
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

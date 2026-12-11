*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Run the ASC in Monitor mode and verify that the ATT0 attenuation changes
Documentation    ASC | OperationMode
...              Verify that a north port input change triggers an NP DS decision and changes the ATT0 attenuation value in Monitor mode (User Guide 10.4). Skipped until north port signal control is implemented.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-005-1]Run the ASC in Monitor mode
    [Documentation]
    ...              Step 1. Set the operation mode to Monitor
    ...              Step 2. Read and record the current ATT0 attenuation value
    ...              Step 3. Change the north port input to trigger NP DS adjustment
    ...              Step 4. After one input interval, read ATT0 and verify its value changed
    ...              Step 5. Restore the signal and original operation mode
    [Tags]    CLI    WRITE    MANUAL_BENCH    robot:skip    BENCH
    VAR    ${sc_log}    ${case_name}-1_monitor.log    scope=TEST

    # Step 1. Set the operation mode to Monitor
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    ${mode}=    IT COMMON - Get Cli Field    ${config}    operationMode
    ${interval}=    IT COMMON - Get Cli Field    ${config}    inputInterval
    VAR    ${external_attempted}    ${FALSE}
    TRY
        ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 2

        # Step 2. Read and record the current ATT0 attenuation value
        ${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
        ${matches_before}=    Evaluate    re.findall(r'NP_DS_ATT_BETWEEN_LNAS \(actual value ([+-]?\d+(?:\.\d+)?) dB', $before)    modules=re
        Should Not Be Empty    ${matches_before}
        ${attenuation_before}=    Evaluate    $matches_before[0]

        # Step 3. Change the north port input to trigger NP DS adjustment
        VAR    ${external_attempted}    ${TRUE}
        IT ASC EXTERNAL - Set North Port Input Delta    -3

        # Step 4. After one input interval, read ATT0 and verify its value changed
        Sleep    ${interval}s
        ${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
        ${matches_after}=    Evaluate    re.findall(r'NP_DS_ATT_BETWEEN_LNAS \(actual value ([+-]?\d+(?:\.\d+)?) dB', $after)    modules=re
        Should Not Be Empty    ${matches_after}
        ${attenuation_after}=    Evaluate    $matches_after[0]
        Should Not Be Equal As Numbers    ${attenuation_after}    ${attenuation_before}    msg=ATT0 attenuation did not change after the north port input changed
    FINALLY

        # Step 5. Restore the signal and original operation mode
        IF    $external_attempted
            Run Keyword And Continue On Failure    IT ASC EXTERNAL - Restore North Port Signal
        END
        Run Keyword And Continue On Failure    IT ASC - Restore Operation Mode    ${mode}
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

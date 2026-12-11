*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Ensure the PAB completed and read the whole result container over gNMI
Documentation    PAB | GNMI Result (Container & Stage 1~7)
...              Ensure the PAB has completed a round (restart FreeRun up to 3 times if not), GET the whole pab-result container over gNMI and check that every stage 1 to 7 is present and reports status OK (User Guide 9.16.1).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${path}    pab-result
@{stages}    stage-1    stage-2    stage-3    stage-4    stage-5    stage-6    stage-7
*** Test Cases ***
[PAB-002-1]Check the PAB status and GET the whole result container
    [Documentation]
    ...              Step 1. GET the PAB status with sc_cli get_pab_status
    ...              Step 2. Check Completed=Yes, eCM online=Yes and Running Mode=FREERUN
    ...              Step 3. If the PAB has not completed, restart FreeRun like PAB-001         and wait again, up to 3 times; more than that fails
    ...              Step 4. GET pab-result with gnmic
    ...              Step 5. Check that stage-1 to stage-7 are present
    ...              Step 6. Check that the status of every stage is OK
    [Tags]    CLI    GNMI
    VAR    ${sc_log}    ${case_name}-1_cli_gnmi.log    scope=TEST

    # Step 1. GET the PAB status with sc_cli get_pab_status
    FOR    ${attempt}    IN RANGE    3
        ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_pab_status
        # Step 2. Check Completed=Yes, eCM online=Yes and Running Mode=FREERUN
        ${completed}=    IT COMMON - Get Cli Field    ${status}    Completed
        ${ecm}=    IT COMMON - Get Cli Field    ${status}    eCM online
        ${mode}=    IT COMMON - Get Cli Field    ${status}    Running Mode
        IF    "${completed}" == "Yes" and "${ecm}" == "Yes" and "${mode}" == "FREERUN"
            BREAK
        END

        # Step 3. If the PAB has not completed, restart FreeRun like PAB-001 and wait again, up to 3 times; more than that fails
        ${stop}=    IT COMMON - Run Linux Command And Return    sc_cli pab_control stop
        Should Contain    ${stop}    Success
        ${run}=    IT COMMON - Run Linux Command And Return    sc_cli pab_control free_run
        Should Contain    ${run}    Success
        ${back}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=600    interval=10
        Log    The management path was down for ${back} seconds
        ${fields}=    Create List    Completed=Yes    eCM online=Yes    Running Mode=FREERUN
        ${wait}=    IT COMMON - Wait For Dut Cli Fields    sc_cli get_pab_status    ${fields}    timeout=300    interval=10
        Log    ${wait}
    END
    ${final}=    IT COMMON - Run Linux Command And Return    sc_cli get_pab_status
    IT COMMON - Cli Field Should Equal    ${final}    Completed    Yes
    IT COMMON - Cli Field Should Equal    ${final}    eCM online    Yes
    IT COMMON - Cli Field Should Equal    ${final}    Running Mode    FREERUN

    # Step 4. GET pab-result with gnmic
    ${response}=    IT COMMON - Gnmi Get And Return    ${path}
    ${container}=    IT COMMON - Gnmi Get Leaf Value    ${response}    ${path}

    # Step 5. Check that stage-1 to stage-7 are present
    FOR    ${stage}    IN    @{stages}
        IT COMMON - Gnmi Leaf Should Exist    ${container}    ${stage}
    END

    # Step 6. Check that the status of every stage is OK
    FOR    ${stage}    IN    @{stages}
        ${stage_value}=    IT COMMON - Get Dict Field    ${container}    ${stage}
        ${stage_status}=    IT COMMON - Get Dict Field    ${stage_value}    status
        Should Be Equal    ${stage_status}    OK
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

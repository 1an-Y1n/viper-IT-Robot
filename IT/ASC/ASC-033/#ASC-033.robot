*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The loops stop during the calibration and resume after it
Documentation    ASC | Gating
...              Verify that the loops stop during the calibration and resume after the calibration data store (User Guide 10.4).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-033-1]Verify calibration gates and resumes the ASC
    [Documentation]
    ...              Step 1. Raise the calibration required flag and verify the loops stop and snapshot clears
    ...              Step 2. Perform AUTO calibration and verify the new snapshot and resumed loops
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_calibration_gate.log    scope=TEST

    # Step 1. Raise the calibration required flag and verify the loops stop and snapshot clears
    ${before}=    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag
    IT COMMON - Cli Field Should Equal    ${before}    flag    false
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
    IT ASC - All FSMs Should Have State    true
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/asc_calib_snapshot.json    timeout=30
    Should Not Be Equal    ${size}    0
    VAR    ${completed}    ${FALSE}
    TRY
        IT COMMON - Run Linux Command And Return    sc_cli set_calib_req_config_flag true
        IT COMMON - Wait For Dut Cli Field    sc_cli get_calib_req_config_flag    flag    true    timeout=60    interval=2
        Wait Until Keyword Succeeds    180s    2s    IT ASC - All FSMs Should Have State    false    ${TRUE}
        Wait Until Keyword Succeeds    60s    2s    IT ASC - Snapshot Should Be Cleared

        # Step 2. Perform AUTO calibration and verify the new snapshot and resumed loops
        IT COMMON - Clish Enter View    configure calibration    calibration
        TRY
            ${calibration}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration auto    timeout=600
            IT COMMON - Progress Line Order    ${calibration}    DS1    DS2    DS3    US1
            IT COMMON - Check Calibration Result    ${calibration}    0
        FINALLY
            IT COMMON - Clish Exit View    calibration
        END
        IT COMMON - Wait For Dut Cli Field    sc_cli get_calib_req_config_flag    flag    false    timeout=120    interval=5
        ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/asc_calib_snapshot.json    timeout=120
        Should Not Be Equal    ${size}    0
        Wait Until Keyword Succeeds    180s    5s    IT ASC - All FSMs Should Have State    true
        Wait Until Keyword Succeeds    120s    5s    IT ASC - ADU State Should Be    TRACKING
        VAR    ${completed}    ${TRUE}
    FINALLY
        IF    not $completed
            Log    Calibration may be incomplete and calibration-required may remain set; inspect the DUT before continuing.    WARN
        END
    END

[ASC-033-2]Verify calibration without store logs CRIT
    [Documentation]
    ...              Not implemented: the no-store transition and CRIT message need verification
    [Tags]    CLI    REQUIREMENT_UNRESOLVED    robot:skip    BENCH
    Skip    No-store calibration behavior is not yet verified.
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

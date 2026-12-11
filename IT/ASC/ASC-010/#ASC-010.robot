*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Clear the calibration snapshot
Documentation    ASC | Config/Target Data clear
...              Verify that asc_calib_snapshot clear removes the calibration snapshot (User Guide 10.4).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-010-1]Clear the calibration snapshot and check it
    [Documentation]
    ...              Step 1. Run a full automatic calibration
    ...              Step 2. Run sc_cli asc_calib_snapshot show and confirm data
    ...              Step 3. Run sc_cli asc_calib_snapshot clear
    ...              Step 4. Run show again and check that the snapshot file is gone
    [Tags]    CLI    FILE    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_clear.log    scope=TEST

    # Step 1. Run a full automatic calibration
    IT COMMON - Clish Enter View    configure calibration    calibration
    TRY
        ${start}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration auto    timeout=600
        IT COMMON - Progress Line Order    ${start}    DS1    DS2    DS3    US1
        IT COMMON - Check Calibration Result    ${start}    0
    FINALLY
        IT COMMON - Clish Exit View    calibration
    END

    # Step 2. Run sc_cli asc_calib_snapshot show and confirm data
    ${before}=    IT COMMON - Run Linux Command And Return    sc_cli asc_calib_snapshot show
    ${end_freq}=    IT COMMON - Get Cli Field    ${before}    ds_end_frequency_hz
    Should Be True    int($end_freq.split()[0]) > 0    msg=No calibration snapshot was saved

    # Step 3. Run sc_cli asc_calib_snapshot clear
    ${clear}=    IT COMMON - Run Linux Command And Return    sc_cli asc_calib_snapshot clear
    Should Contain    ${clear}    asc_calib_snapshot clear done

    # Step 4. Run show again and check that the snapshot file is gone
    ${after}=    IT COMMON - Run Linux Command And Return    sc_cli asc_calib_snapshot show
    ${end_freq}=    IT COMMON - Get Cli Field    ${after}    ds_end_frequency_hz
    Should Be Equal    ${end_freq.split()[0]}    0
    ${out}=    IT COMMON - Run Linux Command And Return    ls -l /mnt/sc_nonvol/asc_calib_snapshot.json
    Should Contain    ${out}    ls: /mnt/sc_nonvol/asc_calib_snapshot.json: No such file or directory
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

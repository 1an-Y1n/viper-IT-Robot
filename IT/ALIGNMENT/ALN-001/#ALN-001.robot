*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Run the NAFE calibration of the two NAFE blocks and of both of them
Documentation    ALIGNMENT | Sercomm CLI Calibration
...              Run sc_cli calib_nafe for NAFE_BO1, NAFE_BO2 and ALLNAFE and check that each calibration completes without error (User Guide 3.5, 7.2.2). The suite starts by restoring the factory configuration, which reboots the DUT: the NAFE backoff calibration fails on a unit that carries a leftover lineup, so the calibration has to run on a clean unit.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ALN-001-1]Restore the factory configuration
    [Documentation]
    ...              Step 1. Read the boot id of the DUT
    ...              Step 2. Restore the factory configuration; the DUT reboots itself
    ...              Step 3. Wait until the DUT really rebooted, the boot id has to be different
    ...              Step 4. Wait until the DUT answers again
    ...              Step 5. Run sc_cli calib_nafe NAFE_BO1
    ...              Step 6. Check that the calibration succeeded
    ...              Step 7. Run sc_cli calib_nafe NAFE_BO2
    ...              Step 8. Check that the calibration succeeded
    ...              Step 9. Run sc_cli calib_nafe ALLNAFE
    ...              Step 10. Check that the calibration succeeded
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-factory_reset.log    scope=TEST

    # Step 1. Read the boot id of the DUT
    ${before}=    IT COMMON - Get DUT Boot ID

    # Step 2. Restore the factory configuration; the DUT reboots itself
    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    restore factory config    timeout=30

    # Step 3. Wait until the DUT really rebooted, the boot id has to be different
    ${after}=    IT COMMON - Wait For Dut To Have Rebooted    ${before}    timeout=1200    interval=10

    # Step 4. Wait until the DUT answers again
    IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10

    # Step 5. Run sc_cli calib_nafe NAFE_BO1
    ${out}=    IT COMMON - Run Linux Command And Return    sc_cli calib_nafe NAFE_BO1    timeout=120
    Log    ${out}

    # Step 6. Check that the calibration succeeded
    Should Contain    ${out}    calib_nafe success    msg=the calibration of the NAFE block 1 did not end with the success marker
    Should Not Contain    ${out}    failed    msg=the calibration of the NAFE block 1 reported a failure

    # Step 7. Run sc_cli calib_nafe NAFE_BO2
    ${out}=    IT COMMON - Run Linux Command And Return    sc_cli calib_nafe NAFE_BO2    timeout=120
    Log    ${out}

    # Step 8. Check that the calibration succeeded
    Should Contain    ${out}    calib_nafe success    msg=the calibration of the NAFE block 2 did not end with the success marker
    Should Not Contain    ${out}    failed    msg=the calibration of the NAFE block 2 reported a failure

    # Step 9. Run sc_cli calib_nafe ALLNAFE
    ${out}=    IT COMMON - Run Linux Command And Return    sc_cli calib_nafe ALLNAFE    timeout=120
    Log    ${out}

    # Step 10. Check that the calibration succeeded
    Should Contain    ${out}    calib_nafe success    msg=the calibration of both NAFE blocks did not end with the success marker
    Should Not Contain    ${out}    failed    msg=the calibration of both NAFE blocks reported a failure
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

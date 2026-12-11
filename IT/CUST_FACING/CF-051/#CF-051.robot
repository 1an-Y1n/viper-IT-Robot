*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Reboot the DUT over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Reboot the device with a gNMI SET of the reset control (User Guide 9.17). The reset takes the unit away: the sessions die with it and the unit is back about four minutes later.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${reset_command}    gnmic -u gnmi -p sercommgnmi -a 127.0.0.1:9339 --insecure set --update-path '/system-control/reset-control/reset' --update-value '"RESET_HARD"' --encoding json_ietf
*** Test Cases ***
[CF-051-1]Reset the DUT over gNMI
    [Documentation]
    ...              Step 1. Read the uptime of the unit
    ...              Step 2. SET the reset control to RESET_HARD
    ...              Step 3. Wait until the unit is back
    ...              Step 4. The uptime has to be smaller than it was, so the unit
    ...                      really rebooted
    ...              
    ...              The reset takes the unit away, so the session dies with it.
    ...              That is the expected answer of the command and not a fault of
    ...              the test, so it is caught and the wait for the unit follows.
    [Tags]    GNMI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_reset.log    scope=TEST

    # Step 1. Read the uptime of the unit
    ${before}=    IT COMMON - Get Dut Uptime Seconds
    Log    The unit has been up for ${before} seconds
    TRY

        # Step 2. SET the reset control to RESET_HARD
        ${answer}=    IT COMMON - Run Linux Command And Return Marked    ${reset_command}    timeout=30
        Log    ${answer}
    EXCEPT    AS    ${error}
        Log    The unit took the session away while the reset was running: ${error}
    END

    # Step 4. The uptime has to be smaller than it was, so the unit really rebooted
    ${after}=    IT COMMON - Wait For Dut To Have Rebooted    ${before}    timeout=1200
    Log    The unit has been up for ${after} seconds

    # Step 3. Wait until the unit is back
    IT COMMON - Wait For Dut To Come Back    timeout=1200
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

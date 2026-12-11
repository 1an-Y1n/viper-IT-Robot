*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The login banner
Documentation    CUST_FACING | SSH (Ch14)
...              Verify that the SSH login banner can be configured and removed (User Guide 14.1). The banner is written into the file of the DUT, so the file is read as well as the banner of a new session.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-057-1]Configure the login banner and remove it again
    [Documentation]
    ...              Step 1. Write the banner text and end it with a line that holds only /end
    ...              Step 2. Check that the banner was configured and that it is in the file of the DUT
    ...              Step 3. Open a new session and check that the banner is in it
    ...              Step 4. Remove the banner again
    ...              Step 5. Open a new session and check that the banner is gone
    [Tags]    CLI    WRITE
    VAR    ${sc_log}    ${case_name}-1_banner.log    scope=TEST
    TRY

        # Step 1. Write the banner text and end it with a line that holds only /end
        ${enter}=    IT COMMON - Run Clish Command And Return Buffer    configure banner login    prompt=End message with /end on a line by itself without leading spaces    timeout=5
        Log    ${enter}
        Should Contain    ${enter}    Enter TEXT message
        ${line}=    IT COMMON - Run Clish Command And Return Buffer    This is the login banner of the IT suite    prompt=This is the login banner of the IT suite    timeout=5
        Log    ${line}
        ${end}=    IT COMMON - Run Clish Command And Return    /end
        Log    ${end}
        Should Contain    ${end}    Login banner configured.

        # Step 2. Check that the banner was configured and that it is in the file of the DUT
        ${file}=    IT COMMON - Run Linux Command And Return Marked    cat /mnt/sc_nonvol/ssh/.loginBanner
        Log    ${file}
        Should Contain    ${file}    This is the login banner of the IT suite

        # Step 3. Open a new session and check that the banner is in it
        ${banner}=    IT COMMON - Get Dut Login Banner
        Log    ${banner}
        Should Contain    ${banner}    This is the login banner of the IT suite
    FINALLY

        # Step 4. Remove the banner again
        ${remove}=    IT COMMON - Run Clish Command And Return    configure banner login no
        Log    ${remove}
    END

    # Step 5. Open a new session and check that the banner is gone
    ${after_file}=    IT COMMON - Run Linux Command And Return Marked    cat /mnt/sc_nonvol/ssh/.loginBanner
    Log    ${after_file}
    Should Not Contain    ${after_file}    This is the login banner of the IT suite
    ${after}=    IT COMMON - Get Dut Login Banner
    Log    ${after}
    Should Not Contain    ${after}    This is the login banner of the IT suite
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

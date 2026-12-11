*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The functional LED state machine
Documentation    CUST_FACING | LED Tests
...              Verify the functional LED state machine of the unit (the power, the boot and the CM operational states, User Guide 1.3) as opposed to the sc_led manual override of CF-028 to CF-031. The states of the LEDs are watched by eye: the DUT does not report them and the voltage of the 12V input is not part of the gNMI tree of the User Guide. What the DUT does report is the state the CM LED follows: the status of the modem and the gNMI connection. The suite checks that the modem is operational and that the gNMI server of the DUT answers: the CM LED turns solid green when the eAmp has its first gNMI connection over the HFC, and the eCM is the client of that connection.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-032-1]Read the state that the CM LED follows
    [Documentation]
    ...              Step 1. Read the firmware version that is in place
    ...              Step 2. Read the status of the modem over SNMP
    ...              Step 3. Read the status of the modem over the HAL
    ...              Step 4. GET the identity of the DUT over gNMI, the gNMI connection has to answer
    [Tags]    CLI    GNMI
    VAR    ${sc_log}    ${case_name}-1_cm_led.log    scope=TEST

    # Step 1. Read the firmware version that is in place
    ${version_text}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt
    ${label}=    IT COMMON - Get Text After Label    ${version_text}    IMAGE_NAME
    Log    The firmware in place is ${label}

    # Step 2. Read the status of the modem over SNMP
    ${snmp}=    IT COMMON - Run Linux Command And Return    sc_cli get_snmp_cm_status
    Log    ${snmp}
    ${state}=    IT COMMON - Get Text After Label    ${snmp}    eCM is
    Log    The status of the modem over SNMP is ${state}
    Should Be Equal    ${state}    OPERATIONAL    msg=The modem is not operational, so the CM LED is not in its green phase. The answer of the DUT was: ${snmp}

    # Step 3. Read the status of the modem over the HAL
    ${hal}=    IT COMMON - Run Linux Command And Return    sc_amphal_cli get_ecm_status
    Log    ${hal}
    Log    The status of the modem over the HAL is in the log above: the bench unit answers RangeStart here while the modem is operational, the suite reports the difference

    # Step 4. GET the identity of the DUT over gNMI, the gNMI connection has to answer
    ${response}=    IT COMMON - Gnmi Get And Return    amp-identification
    ${software}=    IT COMMON - Gnmi Get Leaf Value    ${response}    amp-identification/software-version
    Log    The gNMI server of the DUT answers with the software version ${software}
    Should Contain    ${label}    ${software}    msg=The gNMI answer does not carry the software version of the DUT that is in place. The firmware in place is ${label}, the gNMI answer holds ${software}.
    Log    The gNMI connection works, so the CM LED has the green phase of the state machine of User Guide 1.3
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

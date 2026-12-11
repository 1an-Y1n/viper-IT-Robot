*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Show the version of the device and of every AMP module
Documentation    CUST_FACING | Comcast CLI
...              Display the device information and the version of every AMP module (User Guide 3.1).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-007-1]Show the version of the device
    [Documentation]
    ...              Step 1. Run show version
    ...              Step 2. Read the six fields of the device information
    ...              Step 3. Check that the firmware version is a version and that the number of components is a number
    ...              Step 4. Run show version details
    ...              Step 5. Check that the device information is in the answer as well
    ...              Step 6. Check that every component of the device has a name, a model number and a serial number
    ...              Step 7. Check that the applications and the libraries are listed
    [Tags]    CLI
    VAR    ${sc_log}    ${case_name}-1_version.log    scope=TEST

    # Step 1. Run show version
    ${out}=    IT COMMON - Run Clish Command And Return    show version
    Log    ${out}

    # Step 2. Read the six fields of the device information
    ${device_type}=    IT COMMON - Get Cli Field    ${out}    Device Type
    Should Not Be Empty    ${device_type}
    ${hardware}=    IT COMMON - Get Cli Field    ${out}    Hardware Version
    Should Not Be Empty    ${hardware}
    ${part}=    IT COMMON - Get Cli Field    ${out}    Part Number / Revision
    Should Not Be Empty    ${part}
    ${software}=    IT COMMON - Get Cli Field    ${out}    Software Version
    Should Not Be Empty    ${software}

    # Step 3. Check that the firmware version is a version and that the number of components is a number
    Should Match Regexp    ${software}    ^[0-9]+[.][0-9]+[.][0-9]+
    ${components}=    IT COMMON - Get Cli Field    ${out}    Number Of Components
    Should Not Be Empty    ${components}
    ${is_number}=    Evaluate    $components.isdigit()    modules=builtins
    Should Be True    ${is_number}    msg=Number Of Components is ${components}, a number was expected.
    ${uptime}=    IT COMMON - Get Cli Field    ${out}    System Uptime
    Should Not Be Empty    ${uptime}

    # Step 4. Run show version details
    ${out}=    IT COMMON - Run Clish Command And Return    show version details
    Log    ${out}

    # Step 5. Check that the device information is in the answer as well
    Should Contain    ${out}    Device Details:
    Should Contain    ${out}    Component Details:
    ${device_type}=    IT COMMON - Get Cli Field    ${out}    Device Type
    Should Not Be Empty    ${device_type}
    ${components}=    IT COMMON - Get Cli Field    ${out}    Number Of Components
    Should Not Be Empty    ${components}

    # Step 6. Check that every component of the device has a name, a model number and a serial number
    ${names}=    Evaluate    $out.count('Component Name')    modules=builtins
    Should Be Equal As Integers    ${names}    ${components}
    ${models}=    Evaluate    $out.count('Model Number')    modules=builtins
    Should Be Equal As Integers    ${models}    ${components}
    ${serials}=    Evaluate    $out.count('Serial Number')    modules=builtins
    Should Be Equal As Integers    ${serials}    ${components}

    # Step 7. Check that the applications and the libraries are listed
    Should Contain    ${out}    Applications:
    Should Contain    ${out}    Libraries:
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

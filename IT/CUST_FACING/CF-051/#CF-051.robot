*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The firmware upgrade over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Send a SET request that starts a firmware upgrade over the software-upgrade tree (User Guide 9.18). The upgrade itself is a step of the bench procedure: the image has to be on the firmware server and the unit reboots into the new firmware.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${upgrade_image}    ${FW_IMAGE_NEW}
${upgrade_server}    ${FW_SERVER}
*** Test Cases ***
[CF-051-1]GET the software upgrade tree
    [Documentation]
    ...              Step 1. GET software-upgrade
    ...              Step 2. The answer has to hold the four fields of the upgrade
    [Tags]    CUST_FACING    GNMI    BENCH
    VAR    ${sc_log}    ${case_name}-1_get.log    scope=TEST
    ${response}=    IT COMMON - Gnmi Get And Return    software-upgrade
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    software-upgrade
    Log    ${value}
    IT COMMON - Gnmi Leaf Should Exist    ${value}    file-name
    IT COMMON - Gnmi Leaf Should Exist    ${value}    mac-address
    IT COMMON - Gnmi Leaf Should Exist    ${value}    server-address
    IT COMMON - Gnmi Leaf Should Exist    ${value}    update-type

[CF-051-2]SET the update type of the firmware upgrade
    [Documentation]
    ...              Step 1. Read the MAC address of the unit
    ...              Step 2. SET the mac address, the file name, the server address
    ...                      and the update type in one request
    ...              Step 3. The answer has to report the UPDATE of the four paths
    ...              Step 4. Wait until the unit is back and read the update type
    ...              
    ...              The AMP wants the whole request, so the update type is not sent
    ...              on its own. The value of an update type is written without a
    ...              blank in front of it.
    [Tags]    CUST_FACING    GNMI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-2_set.log    scope=TEST
    ${id}=    IT COMMON - Gnmi Get And Return    amp-identification
    ${identity}=    IT COMMON - Gnmi Get Leaf Value    ${id}    amp-identification
    ${mac}=    IT COMMON - Get Dict Field    ${identity}    device-mac-address
    Log    The MAC address of the unit is ${mac}
    ${updates}=    Evaluate    ['/software-upgrade/mac-address:::string:::' + $mac, '/software-upgrade/file-name:::string:::' + $upgrade_image, '/software-upgrade/server-address:::string:::' + $upgrade_server, '/software-upgrade/update-type:::string:::UPDATE_NOW']    modules=builtins
    ${set}=    IT COMMON - Gnmi Set And Return    ${updates}
    Log    ${set}
    Should Contain    ${set}    UPDATE
    Should Contain    ${set}    software-upgrade/mac-address
    Should Contain    ${set}    software-upgrade/file-name
    Should Contain    ${set}    software-upgrade/server-address
    Should Contain    ${set}    software-upgrade/update-type
    IT COMMON - Wait For Dut To Come Back    timeout=1800
    ${after}=    IT COMMON - Gnmi Get And Return    software-upgrade
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    software-upgrade
    ${current}=    IT COMMON - Get Dict Field    ${value}    update-type
    Should Be Equal    ${current}    UPDATE_NOW

[CF-051-3]SET the other five update types
    [Documentation]
    ...              Step 1. SET the update types of the User Guide 9.18.2 that do
    ...                      not start the upgrade
    ...              Step 2. Every answer has to report the UPDATE of the four paths
    ...              Step 3. Read the update type back
    [Tags]    CUST_FACING    GNMI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-3_types.log    scope=TEST
    VAR    @{types}    UPDATE_PUSH_ONLY    UPDATE_ROLL_BACK    UPDATE_STAGE_ONLY    UPDATE_ACTIVATE    UPDATE_DEACTIVATE
    ${id}=    IT COMMON - Gnmi Get And Return    amp-identification
    ${identity}=    IT COMMON - Gnmi Get Leaf Value    ${id}    amp-identification
    ${mac}=    IT COMMON - Get Dict Field    ${identity}    device-mac-address
    FOR    ${type}    IN    @{types}
        ${updates}=    Evaluate    ['/software-upgrade/mac-address:::string:::' + $mac, '/software-upgrade/file-name:::string:::' + $upgrade_image, '/software-upgrade/server-address:::string:::' + $upgrade_server, '/software-upgrade/update-type:::string:::' + $type]    modules=builtins
        ${set}=    IT COMMON - Gnmi Set And Return    ${updates}
        Log    ${set}
        Should Contain    ${set}    UPDATE
        Should Contain    ${set}    software-upgrade/update-type
        IT COMMON - Wait For Dut To Come Back    timeout=1800
        ${after}=    IT COMMON - Gnmi Get And Return    software-upgrade
        ${value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    software-upgrade
        ${current}=    IT COMMON - Get Dict Field    ${value}    update-type
        Should Be Equal    ${current}    ${type}
    END

[CF-051-4]Check the leaves of the software upgrade status
    [Documentation]
    ...              Step 1. GET software-upgrade-status[file-name=*]
    ...              Step 2. Every entry has to hold the five leaves of the User
    ...                      Guide 9.18.3
    [Tags]    CUST_FACING    GNMI    BENCH
    VAR    ${sc_log}    ${case_name}-4_status.log    scope=TEST
    VAR    @{leaves}    file-name    mac-address    status    is-active    is-next-active
    ${response}=    IT COMMON - Gnmi Get And Return    software-upgrade-status[file-name=*]
    Log    ${response}
    ${entries}=    IT COMMON - Gnmi Get All Values    ${response}
    Log    ${entries}
    Should Be True    ${entries}    msg=The unit has no upgrade in its history, so there is no status to read.
    FOR    ${entry}    IN    ${entries}
        IT COMMON - Gnmi Leaves Should Exist    ${entry}    ${leaves}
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

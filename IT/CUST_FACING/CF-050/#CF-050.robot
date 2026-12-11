*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The firmware upgrade over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Send a SET request that starts a firmware upgrade over the software-upgrade tree (User Guide 9.18). The upgrade itself is a step of the bench procedure: the image has to be on the firmware server and the unit reboots into the new firmware. Every update type is sent only when the upgrade activity of the one before it is over: a SET while a download is running is refused with LoadMgrInitiateSSD Failed.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${upgrade_image}    ${FW_IMAGE_NEW}
${upgrade_server}    ${FW_SERVER}
*** Test Cases ***
[CF-050-1]GET the software upgrade tree
    [Documentation]
    ...              Step 1. GET software-upgrade
    ...              Step 2. The answer has to hold the four fields of the upgrade
    ...              Step 3. Read the MAC address of the unit and the boot id
    ...              Step 4. SET the mac address, the file name, the server address
    ...                      and the update type in one request
    ...              Step 5. The answer has to report the UPDATE of the four paths
    ...              Step 6. Read the update type back
    ...              Step 7. Wait until the unit rebooted: the boot id has to be a
    ...                      different one
    ...              Step 8. The unit has to run the version of the image and the image
    ...                      has to be the active one of software-upgrade-status
    ...              
    ...              The AMP wants the whole request, so the update type is not sent
    ...              on its own. The value of an update type is written without a
    ...              blank in front of it.
    ...              
    ...              UPDATE_NOW downloads the image, writes it to flash and reboots the
    ...              unit (the template: Device upgraded and rebooted). The tree of
    ...              software-upgrade carries the defaults again after the reboot, so
    ...              the update type is read back before the unit goes down.
    ...              Step 9. SET the update types of the User Guide 9.18.2 that do
    ...                      not start the upgrade now
    ...              Step 10. Every answer has to report the UPDATE of the four paths
    ...                      and the update type has to be reflected by the tree
    ...              Step 11. Wait until the upgrade activity of a type is over before
    ...                      the next one is sent: a SET while a download is running is
    ...                      refused with LoadMgrInitiateSSD Failed
    ...              Step 12. The unit still has to run the image of the campaign
    ...              
    ...              The type is read back right after the SET: a type that reboots the
    ...              unit leaves the defaults in the tree.
    ...              
    ...              A type that is not accepted, not reflected or whose activity does
    ...              not settle is collected, and the case fails at the end with the
    ...              list: the five types are all sent, whatever the one before them
    ...              answered.
    ...              
    ...              UPDATE_ROLL_BACK is sent last: it may switch the unit to the other
    ...              bank, and the four types before it then run on the firmware of the
    ...              campaign.
    ...              Step 13. GET software-upgrade-status[file-name=*]
    ...              Step 14. Every entry has to hold the five leaves of the User
    ...                      Guide 9.18.3
    [Tags]    GNMI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_get.log    scope=TEST
    VAR    @{types}    UPDATE_PUSH_ONLY    UPDATE_STAGE_ONLY    UPDATE_ACTIVATE    UPDATE_DEACTIVATE    UPDATE_ROLL_BACK
    VAR    @{leaves}    file-name    mac-address    status    is-active    is-next-active

    # Step 1. GET software-upgrade
    ${response}=    IT COMMON - Gnmi Get And Return    software-upgrade

    # Step 2. The answer has to hold the four fields of the upgrade
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    software-upgrade
    Log    ${value}
    IT COMMON - Gnmi Leaf Should Exist    ${value}    file-name
    IT COMMON - Gnmi Leaf Should Exist    ${value}    mac-address
    IT COMMON - Gnmi Leaf Should Exist    ${value}    server-address
    IT COMMON - Gnmi Leaf Should Exist    ${value}    update-type

    # Step 3. Read the MAC address of the unit and the boot id
    ${id}=    IT COMMON - Gnmi Get And Return    amp-identification
    ${identity}=    IT COMMON - Gnmi Get Leaf Value    ${id}    amp-identification
    ${mac}=    IT COMMON - Get Dict Field    ${identity}    device-mac-address
    Log    The MAC address of the unit is ${mac}
    ${boot_before}=    IT COMMON - Get DUT Boot ID

    # Step 4. SET the mac address, the file name, the server address and the update type in one request
    ${updates}=    Evaluate    ['/software-upgrade/mac-address:::string:::' + $mac, '/software-upgrade/file-name:::string:::' + $upgrade_image, '/software-upgrade/server-address:::string:::' + $upgrade_server, '/software-upgrade/update-type:::string:::UPDATE_NOW']    modules=builtins
    ${set}=    IT COMMON - Gnmi Set And Return    ${updates}
    Log    ${set}

    # Step 5. The answer has to report the UPDATE of the four paths
    Should Contain    ${set}    UPDATE
    Should Contain    ${set}    software-upgrade/mac-address
    Should Contain    ${set}    software-upgrade/file-name
    Should Contain    ${set}    software-upgrade/server-address
    Should Contain    ${set}    software-upgrade/update-type

    # Step 6. Read the update type back
    ${after}=    IT COMMON - Gnmi Get And Return    software-upgrade
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    software-upgrade
    ${current}=    IT COMMON - Get Dict Field    ${value}    update-type
    Should Be Equal    ${current}    UPDATE_NOW

    # Step 7. Wait until the unit rebooted: the boot id has to be a different one
    ${boot_after}=    IT COMMON - Wait For Dut To Have Rebooted    ${boot_before}    timeout=1200    interval=10
    Log    The DUT rebooted, the boot id went from ${boot_before} to ${boot_after}
    IT COMMON - Wait For Dut To Come Back    timeout=1800    interval=10

    # Step 8. The unit has to run the version of the image and the image has to be the active one of software-upgrade-status
    ${file}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt
    Log    ${file}
    ${version}=    Evaluate    $upgrade_image.split('-')[2]    modules=builtins
    Should Contain    ${file}    SW_VERSION=${version}
    Should Contain    ${file}    IMAGE_NAME=Viper_LE-CAMP-${version}
    ${status}=    IT COMMON - Gnmi Get And Return    software-upgrade-status[file-name=*]
    Log    ${status}
    ${active}=    IT COMMON - Gnmi Instances With    ${status}    is-active    ${True}
    ${active_names}=    Evaluate    [e.get('file-name') for e in $active]    modules=builtins
    Should Contain    ${active_names}    ${upgrade_image}    msg=The image ${upgrade_image} is not the active one after the upgrade.

    # Step 9. SET the update types of the User Guide 9.18.2 that do not start the upgrade now
    ${id}=    IT COMMON - Gnmi Get And Return    amp-identification
    ${identity}=    IT COMMON - Gnmi Get Leaf Value    ${id}    amp-identification
    ${mac}=    IT COMMON - Get Dict Field    ${identity}    device-mac-address
    ${refused}=    Create List
    FOR    ${type}    IN    @{types}
        ${updates}=    Evaluate    ['/software-upgrade/mac-address:::string:::' + $mac, '/software-upgrade/file-name:::string:::' + $upgrade_image, '/software-upgrade/server-address:::string:::' + $upgrade_server, '/software-upgrade/update-type:::string:::' + $type]    modules=builtins
        ${set}=    IT COMMON - Gnmi Set And Return    ${updates}
        Log    ${set}

        # Step 10. Every answer has to report the UPDATE of the four paths and the update type has to be reflected by the tree
        ${accepted}=    Evaluate    'UPDATE' in $set and 'software-upgrade/update-type' in $set and 'failed' not in $set    modules=builtins
        ${reason}=    Evaluate    '' if $accepted else ' | ' + ' '.join($set.split())[:200]    modules=builtins
        ${read}=    Run Keyword And Ignore Error    IT COMMON - Wait For Gnmi Leaf Value    software-upgrade/update-type    ${{[$type]}}    timeout=30    poll=2
        ${reflected}=    Evaluate    $read[0] == 'PASS'    modules=builtins

        # Step 11. Wait until the upgrade activity of a type is over before the next one is sent: a SET while a download is running is refused with LoadMgrInitiateSSD Failed
        ${settled}=    Run Keyword And Ignore Error    IT COMMON - Wait For Software Upgrade To Settle    timeout=1800    interval=10
        ${settled_ok}=    Evaluate    $settled[0] == 'PASS'    modules=builtins
        Log    ${type}: accepted=${accepted}, reflected=${reflected}, settled=${settled_ok} | ${read[1]}
        IF    not $accepted or not $reflected or not $settled_ok
            ${refused}=    Append To List    ${refused}    ${type}: accepted=${accepted}, reflected=${reflected}, settled=${settled_ok}${reason}
        END
    END
    Should Be Empty    ${refused}    msg=These update types were not accepted and reflected: ${refused}

    # Step 12. The unit still has to run the image of the campaign
    ${file}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt
    Log    ${file}
    ${version}=    Evaluate    $upgrade_image.split('-')[2]    modules=builtins
    Should Contain    ${file}    SW_VERSION=${version}    msg=The DUT does not run ${upgrade_image} any more after the update types.

    # Step 13. GET software-upgrade-status[file-name=*]
    ${response}=    IT COMMON - Gnmi Get And Return    software-upgrade-status[file-name=*]
    Log    ${response}

    # Step 14. Every entry has to hold the five leaves of the User Guide 9.18.3
    ${entries}=    IT COMMON - Gnmi Get All Values    ${response}
    Log    ${entries}
    Should Be True    ${entries}    msg=The unit has no upgrade in its history, so there is no status to read.
    FOR    ${entry}    IN    @{entries}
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

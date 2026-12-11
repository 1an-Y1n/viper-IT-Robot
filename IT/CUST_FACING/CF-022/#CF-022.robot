*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The firmware upgrade
Documentation    CUST_FACING | Sercomm CLI
...              Upgrade the firmware through the Comcast CLI over HTTP (User Guide 11.2). The upgrade itself is a step of the bench procedure: the suite checks that the image of the release is on the server, records the version the DUT runs, upgrades it with the upgradefw command of the clish, reboots it and reads the version again: after the upgrade the DUT has to carry the image of the release under test. The image it ran before the upgrade is recorded only, it is not compared: a campaign can upgrade from one build of a release to another build of the same release, and the unit of the bench does not have to carry the release under test when the campaign starts. The alternative path of the template (the Broadcom brcmupgrade CLI) is not used: the upgrade method is not the point, any method that upgrades the unit counts, and the wrappers of this image cannot be driven the way the template does it.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-022-1]Check that the image of the release is on the firmware server
    [Documentation]
    ...              Step 1. Ask the server for the image of the release under test
    ...              Step 2. The server has to answer with the image, the DUT pulls it over HTTP
    ...              Step 3. Run the upgradefw command of the clish with the firmware server and the image of the release
    ...              Step 4. The DUT downloads the image over HTTP and writes it to flash; the write is proven by the gNMI software-upgrade-status, the clish command does not answer on every firmware
    ...              Step 5. Reboot the DUT with the reset command of the clish and wait until it comes back, the boot id has to change
    ...              Step 6. Read /sc_versions.txt and show version again: the DUT has to carry the image of the release under test
    ...              The image the DUT runs before the upgrade is recorded in the log only, it is not compared with the image after the upgrade
    [Tags]    FILE    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_image.log    scope=TEST
    VAR    ${image}    ${FW_IMAGE_NEW}

    # Step 1. Ask the server for the image of the release under test
    ${head}=    IT COMMON - Firmware Image Should Be On Server    ${FW_IMAGE_NEW}

    # Step 2. The server has to answer with the image, the DUT pulls it over HTTP
    Log    ${head}
    ${file_before}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt
    Log    The version of the DUT before the upgrade: ${file_before}
    ${clish_before}=    IT COMMON - Run Clish Command And Return    show version
    Log    ${clish_before}
    TRY

        # Step 3. Run the upgradefw command of the clish with the firmware server and the image of the release
        ${upgrade}=    IT COMMON - Run Clish Command And Return    upgradefw ${FW_SERVER} ${FW_IMAGE_NEW}    timeout=600
        Log    ${upgrade}
    EXCEPT    AS    ${reason}
        ${upgrade}=    Set Variable    ${EMPTY}
        Log    The upgradefw command did not come back, the write is verified over the gNMI software-upgrade-status: ${reason}
    END
    ${upgrade_failed}=    Evaluate    $upgrade != '' and bool(re.search('(?i).*(fail|error).*', str($upgrade)))    modules=re
    IF    ${upgrade_failed}
        Fail    The upgradefw command reported a failure: ${upgrade}
    END

    # Step 4. The DUT downloads the image over HTTP and writes it to flash; the write is proven by the gNMI software-upgrade-status, the clish command does not answer on every firmware
    ${staged}=    IT COMMON - Wait For Software Upgrade Status    ${FW_IMAGE_NEW}    timeout=900    interval=10
    Log    The image ${FW_IMAGE_NEW} is staged for the next boot: ${staged}
    ${path_back}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path of the DUT was back after ${path_back} seconds

    # Step 5. Reboot the DUT with the reset command of the clish and wait until it comes back, the boot id has to change
    ${boot_before}=    Set Variable    ${EMPTY}
    ${attempt}=    Evaluate    0    modules=builtins
    WHILE    $attempt < 5 and $boot_before == ''
        ${attempt}=    Evaluate    $attempt + 1    modules=builtins
        TRY
            ${boot}=    IT COMMON - Run Linux Command And Return Marked    cat /proc/sys/kernel/random/boot_id
            ${boot_before}=    Evaluate    $boot.strip()    modules=builtins
        EXCEPT    AS    ${reason}
            Log    The boot id of the DUT did not come back (attempt ${attempt}): ${reason}
            IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
        END
    END
    Should Match Regexp    ${boot_before}    ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$
    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    reset
    IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10
    ${start}=    Evaluate    time.monotonic()    modules=time
    ${rebooted}=    Evaluate    False    modules=builtins
    WHILE    time.monotonic() - $start < 900
        TRY
            ${boot_now}=    IT COMMON - Run Linux Command And Return Marked    cat /proc/sys/kernel/random/boot_id
            ${rebooted}=    Evaluate    $boot_now.strip() != $boot_before.strip()    modules=builtins
        EXCEPT
            Log    The DUT does not answer yet
        END
        IF    $rebooted
            BREAK
        END
        TRY
            IT COMMON - Wait For Dut To Come Back    timeout=60    interval=5
        EXCEPT
            Log    The DUT is not back yet
        END
        Sleep    10
    END
    Should Be True    ${rebooted}    msg=The DUT has not rebooted, the boot id is still ${boot_before}.

    # Step 6. Read /sc_versions.txt and show version again: the DUT has to carry the image of the release under test The image the DUT runs before the upgrade is recorded in the log only, it is not compared with the image after the upgrade
    ${version}=    Evaluate    $image.split('-')[2]    modules=builtins
    ${new_image_name}=    Evaluate    $image.replace('-PROD.img', '')    modules=builtins
    ${file}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt
    Log    ${file}
    Should Contain    ${file}    SW_VERSION=${version}
    Should Contain    ${file}    IMAGE_NAME=${new_image_name}
    ${clish}=    IT COMMON - Run Clish Command And Return    show version
    Log    ${clish}
    Should Contain    ${clish}    ${version}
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

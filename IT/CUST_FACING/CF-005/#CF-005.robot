*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Check that the syslog backup appears after the reboot
Documentation    CUST_FACING | System & Basic Configuration
...              Three minutes after the boot the syslog_backup.tar.1.gz has to appear in sc_nonvol (User Guide 10.3). The suite reboots the DUT itself and checks the backup of that boot.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-005-1]Reboot the DUT and check that the syslog backup of this boot appears
    [Documentation]
    ...              Step 1. Reboot the DUT and wait for it to come back
    ...              Step 2. Read the time of the boot of the DUT
    ...              Step 3. Wait for /mnt/sc_nonvol/syslog_backup.tar.1.gz, it is written about three minutes after the boot
    ...              Step 4. The backup has to be there and it must not be empty
    ...              Step 5. The backup has to be the one of this boot, it must be newer than the boot
    [Tags]    FILE
    VAR    ${sc_log}    ${case_name}-1_syslog_backup.log    scope=TEST

    # Step 1. Reboot the DUT and wait for it to come back
    ${after}=    IT COMMON - Reboot The Dut And Wait For It    timeout=1200    interval=10
    Log    The DUT was rebooted, the age of the system is ${after} seconds

    # Step 2. Read the time of the boot of the DUT
    ${uptime}=    IT COMMON - Get Dut Uptime Seconds
    ${now}=    IT COMMON - Run Linux Command And Return    date +%s    timeout=30
    ${boot}=    Evaluate    int($now.strip()) - int($uptime)    modules=builtins
    Log    The DUT booted ${uptime} seconds ago, at ${boot}

    # Step 3. Wait for /mnt/sc_nonvol/syslog_backup.tar.1.gz, it is written about three minutes after the boot
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/syslog_backup.tar.1.gz    timeout=300    interval=15

    # Step 4. The backup has to be there and it must not be empty
    Should Be True    int($size) > 0    msg=The syslog backup of the DUT is empty

    # Step 5. The backup has to be the one of this boot, it must be newer than the boot
    ${stamp}=    IT COMMON - Run Linux Command And Return    ls -l --time-style=+%s /mnt/sc_nonvol/syslog_backup.tar.1.gz    timeout=30
    ${fields}=    Evaluate    $stamp.split()    modules=builtins
    ${mtime}=    Evaluate    $fields[5] if len($fields) > 5 and $fields[5].isdigit() else None    modules=builtins
    IF    $mtime is None
        ${stat}=    IT COMMON - Run Linux Command And Return    stat -c %Y /mnt/sc_nonvol/syslog_backup.tar.1.gz    timeout=30
        ${mtime}=    Evaluate        $stat.strip() if $stat.strip().isdigit() else None    modules=builtins
    END
    Should Be True    $mtime is not None    msg=The time of the syslog backup of the DUT could not be read
    Should Be True    int($mtime) >= int($boot)    msg=The syslog backup of the DUT is older than the boot of the DUT, so it is not the backup of this boot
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

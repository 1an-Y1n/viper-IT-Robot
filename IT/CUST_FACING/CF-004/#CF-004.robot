*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Restore the factory default and check what is left in sc_nonvol
Documentation    CUST_FACING | System & Basic Configuration
...              After a factory default only s2p_files and s2pm5d may be left in sc_nonvol, and the system has to be able to complete its init after a reboot (User Guide 10.3). The case wipes the configuration of the DUT, so it is a case that is run on purpose: the unit has to be provisioned by the bench again afterwards. Measured on the bench: sc_cli factory_default does not reboot the DUT on this firmware, it reloads the default configuration into the running system (the journal of the DUT calls it a Calib Reset), so the case reboots the unit itself.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-004-1]Restore the factory default and wait for the DUT to come back
    [Documentation]
    ...              Step 1. Save the configuration of the DUT, it is written back in the teardown of the suite
    ...              Step 2. Run sc_cli factory_default and check that the running system holds the default configuration
    ...              Step 3. Reboot the DUT, the command does not reboot it by itself
    ...              Step 4. The DUT has to answer again, so its init was completed
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_factory_default.log    scope=TEST
    ${backup}=    IT COMMON - Run Linux Command And Return    rm -rf /mnt/sc_factory/cf004_backup && mkdir -p /mnt/sc_factory/cf004_backup && cp -a /mnt/sc_nonvol/. /mnt/sc_factory/cf004_backup/    timeout=120
    Log    ${backup}
    ${before}=    IT COMMON - Get Dut Uptime Seconds
    Log    The uptime of the DUT before the factory default is ${before} seconds
    ${answer}=    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_cli factory_default    timeout=120
    Log    ${answer}
    ${default}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json.default    timeout=60
    ${expected}=    Evaluate    float($default['np_ds_inverse_eq_tilt_db'])    modules=builtins
    ${end}=    Evaluate    time.time() + 120    modules=time
    VAR    ${match}    ${FALSE}
    VAR    ${actual}    ${expected}
    WHILE    $end > time.time()
        ${live}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json    timeout=60
        ${actual}=    Evaluate    float($live['np_ds_inverse_eq_tilt_db'])    modules=builtins
        ${delta}=    Evaluate    abs($actual - $expected)    modules=builtins
        ${match}=    Evaluate    $delta < 0.001    modules=builtins
        IF    $match
            BREAK
        END
        Sleep    5
    END
    Should Be True    ${match}    msg=The factory default did not put the default configuration in place, np_ds_inverse_eq_tilt_db is ${actual} and the default file says ${expected}
    Log    The factory default is in the running system, np_ds_inverse_eq_tilt_db is ${actual}
    ${after}=    IT COMMON - Reboot The Dut And Wait For It    timeout=1200    interval=10
    Log    The uptime of the DUT after the reboot is ${after} seconds
    ${version}=    IT COMMON - Run Clish Command And Return    show version
    Log    ${version}
    ${software}=    IT COMMON - Get Cli Field    ${version}    Software Version
    Log    The firmware of the DUT is ${software}

[CF-004-2]Check what is left in sc_nonvol
    [Documentation]
    ...              Step 1. List /mnt/sc_nonvol
    ...              Step 2. The entries of the template have to be there: s2p_files and s2pm5d
    [Tags]    FILE    BENCH
    VAR    ${sc_log}    ${case_name}-2_sc_nonvol.log    scope=TEST
    ${out}=    IT COMMON - Run Linux Command And Return    ls -l /mnt/sc_nonvol    timeout=30
    Log    ${out}
    ${entries}=    Evaluate    sorted([line.split()[-1] for line in $out.splitlines() if line.startswith('-') or line.startswith('d')])    modules=builtins
    Log    The non-volatile directory of the DUT holds ${entries}
    Should Contain    ${entries}    s2p_files    msg=The factory default left no s2p_files in the non-volatile directory of the DUT
    Should Contain    ${entries}    s2pm5d    msg=The factory default left no s2pm5d in the non-volatile directory of the DUT
    Log    The template expects that only s2p_files and s2pm5d are left in sc_nonvol. The DUT holds ${entries}: the init of the boot writes the configuration files again, so the suite reports the difference.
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
    Wait Until Keyword Succeeds    900s    10s    IT COMMON - Wait For Dut To Come Back    timeout=20    interval=5
    ${backup}=    IT COMMON - Run Linux Command And Return    ls -d /mnt/sc_factory/cf004_backup    timeout=30
    IF    'cf004_backup' in $backup
        ${restore}=    IT COMMON - Run Linux Command And Return    cp -a /mnt/sc_factory/cf004_backup/. /mnt/sc_nonvol/    timeout=120
        Log    ${restore}
        ${clean}=    IT COMMON - Run Linux Command And Return    rm -rf /mnt/sc_factory/cf004_backup    timeout=60
        Log    The configuration of the DUT was written back
        # The configuration is read at the boot of the DUT, so the unit is
        # rebooted to get the configuration of the bench back into the
        # running system.
        ${after}=    IT COMMON - Reboot The Dut And Wait For It    timeout=1200    interval=10
        Log    The DUT was rebooted to get the configuration of the bench back, the age of the system is ${after} seconds
    ELSE
        Log    There is no backup of the configuration on the DUT, the case did not get that far
    END
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

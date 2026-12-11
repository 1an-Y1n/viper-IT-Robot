*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Set the AGC configuration and read it back
Documentation    ASC | CLI Configuration
...              Set the Legacy and eCM tracking flags, verify the next NP US adjustment and persistence across reboot, then verify the factory-default flags.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-002-1]Set AGC flags and verify adjustment, reboot, and factory reset
    [Documentation]
    ...              Step 1. Verify PAB, calibration, eCM, and NP US prerequisites
    ...              Step 2. Set Legacy (index 3) and eCM tracking (index 8), then read back
    ...              Step 3. Verify that a new NP US legacy adjustment completes
    ...              Step 4. Reboot and verify that both flags persist
    ...              Step 5. Restore factory configuration and verify the default flags
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_agc_config.log    scope=TEST
    VAR    &{levels}    EMERG=0    ALERT=1    CRIT=2    ERR=3    WARN=4    NOTE=5    INFO=6    DEBUG=7

    # Step 1. Verify PAB, calibration, eCM, and NP US prerequisites
    ${pab}=    IT COMMON - Run Linux Command And Return    sc_cli get_pab_status
    IT COMMON - Cli Field Should Equal    ${pab}    Completed    Yes
    ${calib}=    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag
    Should Contain    ${calib}    flag: false
    ${cm}=    IT COMMON - Run Linux Command And Return    sc_cli get_snmp_cm_status
    Should Contain    ${cm}    eCM is OPERATIONAL
    ${fsm}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_fsm_status np_us
    IT COMMON - Cli Field Should Equal    ${fsm}    fsm    NpUs
    IT COMMON - Cli Field Should Equal    ${fsm}    enabled    true
    IT COMMON - Cli Field Should Equal    ${fsm}    running_status    Idle
    ${before}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    Log    ${before}
    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
    ${level_line}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
    ${level}=    Evaluate    $level_line.split()[0]
    ${level_number}=    Get From Dictionary    ${levels}    ${level}
    ${factory_json}=    IT COMMON - Run Linux Command And Return Marked    jq -Mce '[.. | objects | select(has("legacy_flag") and has("track_ecm_flag"))] | select(length == 1) | .[0] | {legacy_flag,track_ecm_flag}' /card0/amp/agc_data.json.default
    ${factory}=    Evaluate    json.loads($factory_json)    modules=json
    ${factory_legacy_value}=    Get From Dictionary    ${factory}    legacy_flag
    ${factory_track_value}=    Get From Dictionary    ${factory}    track_ecm_flag
    ${factory_legacy}=    Evaluate    str($factory_legacy_value).lower()
    ${factory_track}=    Evaluate    str($factory_track_value).lower()
    ${factory_reset_started}=    Set Variable    ${False}
    TRY

        # Step 2. Set Legacy (index 3) and eCM tracking (index 8), then read back
        ${factory_reset_started}=    Set Variable    ${True}
        ${debug}=    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l 7
        ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
        ${debug_level}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
        Run Keyword And Continue On Failure    Should Start With    ${debug_level}    DEBUG
        ${cursor}=    IT COMMON - Read Journal Cursor
        ${legacy_set}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 3 1
        Run Keyword And Continue On Failure    Should Contain    ${legacy_set}    set_agc_config...success
        ${ecm_set}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 8 1
        Run Keyword And Continue On Failure    Should Contain    ${ecm_set}    set_agc_config...success
        ${agc_fields}=    Create List    Legacy enable=true    Track eCM power enable=true
        ${read_status}    ${after}=    Run Keyword And Ignore Error    IT COMMON - Wait For Dut Cli Fields    sc_cli get_agc_config    ${agc_fields}    timeout=120    interval=5
        Run Keyword And Continue On Failure    Should Be Equal    ${read_status}    PASS    msg=AGC flags did not read back after setting them: ${after}
        IF    $read_status == 'PASS'
            Log    ${after}
        END

        # Step 3. Verify that a new NP US legacy adjustment completes
        ${journal_cmd}=    Set Variable    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
        ${adjust_status}    ${adjust_log}=    Run Keyword And Ignore Error    IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    [NpUs][Adjust] legacy ATT adjustment complete    timeout=1800    interval=10
        Run Keyword And Continue On Failure    Should Be Equal    ${adjust_status}    PASS    msg=No new NP US legacy ATT adjustment completed: ${adjust_log}
        IF    $adjust_status == 'PASS'
            Log    ${adjust_log}
        END

        # Step 4. Reboot and verify that both flags persist
        ${boot_id}=    IT ASC - Get DUT Boot ID
        Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    reset
        Wait Until Keyword Succeeds    900s    10s    IT ASC - Confirm DUT Reboot    ${boot_id}
        ${reboot_status}    ${after_reboot}=    Run Keyword And Ignore Error    IT COMMON - Wait For Dut Cli Fields    sc_cli get_agc_config    ${agc_fields}    timeout=120    interval=5
        Run Keyword And Continue On Failure    Should Be Equal    ${reboot_status}    PASS    msg=AGC flags did not persist across reboot: ${after_reboot}
        IF    $reboot_status == 'PASS'
            Log    ${after_reboot}
        END
    FINALLY

        # Step 5. Restore factory configuration and verify the default flags
        IF    $factory_reset_started
            Wait Until Keyword Succeeds    900s    10s    IT COMMON - Wait For Dut To Come Back    timeout=20    interval=5
            ${factory_boot_id}=    IT ASC - Get DUT Boot ID
            Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    restore factory config    timeout=30
            Wait Until Keyword Succeeds    900s    10s    IT ASC - Confirm DUT Reboot    ${factory_boot_id}
            ${factory_fields}=    Create List    Legacy enable=${factory_legacy}    Track eCM power enable=${factory_track}
            ${factory_status}    ${factory_after}=    Run Keyword And Ignore Error    IT COMMON - Wait For Dut Cli Fields    sc_cli get_agc_config    ${factory_fields}    timeout=120    interval=5
            Run Keyword And Continue On Failure    Should Be Equal    ${factory_status}    PASS    msg=AGC factory defaults did not read back: ${factory_after}
            IF    $factory_status == 'PASS'
                Log    ${factory_after}
            END
            ${restore_log}=    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l ${level_number}
            ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
            ${restored_level}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
            Run Keyword And Continue On Failure    Should Start With    ${restored_level}    ${level}
        END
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

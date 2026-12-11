*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Reset the AGC configuration and disable the ASC
Documentation    ASC | CLI Configuration
...              Verify AGC configuration reset and ASC Disable mode. Each case first ensures PAB and calibration are complete.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-003-1]Reset the AGC configuration and verify persistence
    [Documentation]
    ...              Step 1. Restore factory configuration and verify the DUT reboots
    ...              Step 2. Delete agc_data.json, reboot, and verify the file and default FDX return
    ...              Step 3. Get, set FDX (index 4), and get again; verify JSON and reboot persistence
    ...              Step 4. Reset AGC config, verify agc_data.json is absent, reboot, and verify factory defaults
    [Tags]    ASC    CLI    FILE    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_agc_reset.log    scope=TEST

    # Step 1. Restore factory configuration and verify the DUT reboots
    ${factory_json}=    IT COMMON - Run Linux Command And Return Marked    jq -Mce '[.. | objects | select(has("fdx_flag"))] | select(length == 1) | .[0].fdx_flag' /card0/amp/agc_data.json.default
    ${factory_fdx}=    Evaluate    $factory_json.strip()
    Should Be True    $factory_fdx in ('true', 'false')    msg=Could not read the factory FDX default
    ${fdx_json}=    Set Variable    jq -Mce '[.. | objects | select(has("fdx_flag"))] | select(length == 1) | .[0].fdx_flag' /mnt/sc_nonvol/agc_data.json
    ${agc_reset_started}=    Set Variable    ${FALSE}
    ${factory_verified}=    Set Variable    ${FALSE}
    TRY
        ${agc_reset_started}=    Set Variable    ${TRUE}
        ${boot_id}=    IT ASC - Get DUT Boot ID
        ${factory_reset_status}    ${factory_reset_out}=    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    restore factory config    timeout=30
        Log    ${factory_reset_status}: ${factory_reset_out}
        Wait Until Keyword Succeeds    900s    10s    IT ASC - Confirm DUT Reboot    ${boot_id}
        IT ASC - Ensure PAB and Calibration Ready
        ${factory_config}=    IT COMMON - Run Clish Command And Return    debug sc_cli get_agc_config
        IT COMMON - Cli Field Should Equal    ${factory_config}    Fdx enable    ${factory_fdx}

        # Step 2. Delete agc_data.json, reboot, and verify the file and default FDX return
        ${boot_id}=    IT ASC - Get DUT Boot ID
        ${reboot_status}    ${reboot_out}=    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return Marked    rm -f /mnt/sc_nonvol/agc_data.json && sync && sleep 5 && reboot    timeout=60
        Wait Until Keyword Succeeds    900s    10s    IT ASC - Confirm DUT Reboot    ${boot_id}
        ${default_file}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/agc_data.json    timeout=60
        Should Be True    int($default_file) > 0
        ${default_config}=    IT COMMON - Run Clish Command And Return    debug sc_cli get_agc_config
        Log    ${default_config}
        IT COMMON - Cli Field Should Equal    ${default_config}    Fdx enable    ${factory_fdx}
        IT COMMON - Wait For Dut Command Contains    ${fdx_json}    ${factory_fdx}    timeout=300    interval=5

        # Step 3. Get, set FDX (index 4), and get again; verify JSON and reboot persistence
        ${before_fdx}=    IT COMMON - Get Cli Field    ${default_config}    Fdx enable
        ${set}=    IT COMMON - Run Clish Command And Return    debug sc_cli set_agc_config 4 1
        Should Contain    ${set}    set_agc_config...success
        Should Not Contain    ${set}    failed
        ${after_set}=    IT COMMON - Run Clish Command And Return    debug sc_cli get_agc_config
        Log    ${after_set}
        IT COMMON - Cli Field Should Equal    ${after_set}    Fdx enable    true
        IF    $before_fdx != 'true'
            Should Not Be Equal    ${before_fdx}    true    msg=FDX flag was already enabled before the set
        END
        ${set_json_status}    ${set_json}=    Run Keyword And Ignore Error    IT COMMON - Wait For Dut Command Contains    ${fdx_json}    true    timeout=120    interval=5
        Run Keyword And Continue On Failure    Should Be Equal    ${set_json_status}    PASS    msg=FDX JSON flag did not change after set: ${set_json}
        ${set_file_status}    ${set_file}=    Run Keyword And Ignore Error    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/agc_data.json    timeout=60
        Run Keyword And Continue On Failure    Should Be Equal    ${set_file_status}    PASS    msg=AGC file is not valid JSON after set: ${set_file}
        Log    ${set_file}
        ${boot_id}=    IT ASC - Get DUT Boot ID
        ${reboot_status}    ${reboot_out}=    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    reset
        Wait Until Keyword Succeeds    900s    10s    IT ASC - Confirm DUT Reboot    ${boot_id}
        ${persisted_json_status}    ${persisted_json}=    Run Keyword And Ignore Error    IT COMMON - Wait For Dut Command Contains    ${fdx_json}    true    timeout=120    interval=5
        Run Keyword And Continue On Failure    Should Be Equal    ${persisted_json_status}    PASS    msg=FDX JSON flag did not persist after reboot: ${persisted_json}
        ${persisted_status}    ${persisted}=    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    debug sc_cli get_agc_config
        Run Keyword And Continue On Failure    Should Be Equal    ${persisted_status}    PASS    msg=FDX CLI flag did not persist after reboot: ${persisted}
        ${persisted_value_status}    ${persisted_value}=    Run Keyword And Ignore Error    IT COMMON - Get Cli Field    ${persisted}    Fdx enable
        Run Keyword And Continue On Failure    Should Be Equal    ${persisted_value_status}    PASS    msg=Could not read the persisted FDX CLI flag: ${persisted_value}
        Run Keyword And Continue On Failure    Should Be Equal    ${persisted_value}    true    msg=FDX CLI flag did not persist after reboot

        # Step 4. Reset AGC config, verify agc_data.json is absent, reboot, and verify factory defaults
        ${reset}=    IT COMMON - Run Clish Command And Return    debug sc_cli reset_agc_config
        Log    ${reset}
        Should Not Contain    ${reset}    failed
        ${file_status}    ${file_state}=    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return Marked    if test -e /mnt/sc_nonvol/agc_data.json; then echo present; else echo absent; fi
        Run Keyword And Continue On Failure    Should Be Equal    ${file_status}    PASS    msg=Could not check the AGC file after reset: ${file_state}
        ${file_state_text}=    Evaluate    $file_state.strip()
        Run Keyword And Continue On Failure    Should Be Equal    ${file_state_text}    absent    msg=AGC file should not exist immediately after reset
        ${boot_id}=    IT ASC - Get DUT Boot ID
        ${reboot_status}    ${reboot_out}=    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    reset
        Wait Until Keyword Succeeds    900s    10s    IT ASC - Confirm DUT Reboot    ${boot_id}
        ${restored_file}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/agc_data.json    timeout=60
        Should Be True    int($restored_file) > 0
        ${after_reboot}=    IT COMMON - Run Clish Command And Return    debug sc_cli get_agc_config
        ${after_reboot_value}=    IT COMMON - Get Cli Field    ${after_reboot}    Fdx enable
        Run Keyword And Continue On Failure    Should Be Equal    ${after_reboot_value}    ${factory_fdx}    msg=Factory FDX CLI value did not return after reboot
        ${after_reboot_json_status}    ${after_reboot_json}=    Run Keyword And Ignore Error    IT COMMON - Wait For Dut Command Contains    ${fdx_json}    ${factory_fdx}    timeout=120    interval=5
        Run Keyword And Continue On Failure    Should Be Equal    ${after_reboot_json_status}    PASS    msg=Factory FDX JSON value did not persist after reboot: ${after_reboot_json}
        ${factory_verified}=    Evaluate    $after_reboot_value == $factory_fdx and $after_reboot_json_status == 'PASS'
    FINALLY
        IF    $agc_reset_started and not $factory_verified
            Run Keyword And Continue On Failure    IT ASC - Ensure PAB and Calibration Ready
            Run Keyword And Continue On Failure    IT COMMON - Run Clish Command And Return    debug sc_cli reset_agc_config
            Run Keyword And Continue On Failure    IT ASC - Ensure PAB and Calibration Ready
            Run Keyword And Continue On Failure    IT COMMON - Wait For Dut Command Contains    ${fdx_json}    ${factory_fdx}    timeout=300    interval=5
            Run Keyword And Continue On Failure    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/agc_data.json    timeout=300    interval=5
            ${cleanup_config_status}    ${cleanup_config}=    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    debug sc_cli get_agc_config
            Run Keyword And Continue On Failure    Should Be Equal    ${cleanup_config_status}    PASS    msg=Could not read FDX config during cleanup: ${cleanup_config}
            IF    $cleanup_config_status == 'PASS'
                ${cleanup_value_status}    ${cleanup_value}=    Run Keyword And Ignore Error    IT COMMON - Get Cli Field    ${cleanup_config}    Fdx enable
                Run Keyword And Continue On Failure    Should Be Equal    ${cleanup_value_status}    PASS    msg=Could not read FDX flag during cleanup: ${cleanup_value}
                Run Keyword And Continue On Failure    Should Be Equal    ${cleanup_value}    ${factory_fdx}
            END
        END
        Run Keyword And Continue On Failure    IT ASC - Restore Operation Mode    FreeRun
        Run Keyword And Continue On Failure    Wait Until Keyword Succeeds    180s    2s    IT ASC - All FSMs Should Have State    true
    END

[ASC-003-2]Disable the ASC and verify the control loops stop
    [Documentation]
    ...              Step 1. Ensure PAB and calibration are complete and ASC is in FreeRun
    ...              Step 2. Disable ASC and verify the control loops stop
    ...              Step 3. Verify AGC control start is refused and no RF adjustment occurs
    ...              Step 4. Restore FreeRun mode
    [Tags]    ASC    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-2_asc_disable.log    scope=TEST
    VAR    @{fsms}    sp_ds    np_ds    clipping    np_us

    # Step 1. Ensure PAB and calibration are complete and ASC is in FreeRun
    IT ASC - Ensure PAB and Calibration Ready
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
    ${interval}=    IT COMMON - Get Cli Field    ${config}    inputInterval
    Should Be True    int($interval) > 0    msg=Invalid ASC input interval
    Wait Until Keyword Succeeds    600s    5s    IT ASC - All FSMs Should Have State    true    ${TRUE}
    ${loop_counts}=    Create Dictionary
    FOR    ${fsm}    IN    @{fsms}
        ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_fsm_status ${fsm}
        ${count}=    IT COMMON - Get Cli Field    ${status}    loop_count
        Set To Dictionary    ${loop_counts}    ${fsm}=${count}
    END
    ${rf_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
    ${rf_values_before}=    IT COMMON - Get Inline Values    ${rf_before}    last_set
    Should Not Be Empty    ${rf_values_before}
    ${cursor}=    IT COMMON - Read Journal Cursor
    TRY

        # Step 2. Disable ASC and verify the control loops stop
        ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 0
        ${disabled_config}=    IT COMMON - Wait For Dut Cli Field    sc_cli get_asc_config    operationMode    Disable    timeout=30    interval=2
        Log    ${disabled_config}
        ${journal_cmd}=    Set Variable    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
        ${stop_log}=    IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    Control loops stopping    timeout=60    interval=2
        Should Contain    ${stop_log}    Disable AGC
        Should Contain    ${stop_log}    ASC enable=0
        Wait Until Keyword Succeeds    180s    2s    IT ASC - All FSMs Should Have State    false    ${TRUE}

        # Step 3. Verify AGC control start is refused and no RF adjustment occurs
        ${start}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_control start
        Log    ${start}
        Should Contain    ${start}    set_agc_control failed (1)
        Should Not Contain    ${start}    set_agc_control success
        ${disabled_cursor}=    IT COMMON - Read Journal Cursor
        ${stopped_at}=    Evaluate    time.monotonic()    modules=time
        WHILE    time.monotonic() - $stopped_at < int($interval) + 5
            IT ASC - All FSMs Should Have State    false    ${TRUE}
            Sleep    5s
        END
        ${quiet_cmd}=    Set Variable    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${disabled_cursor}'
        ${quiet_log}=    IT COMMON - Run Linux Command And Return Marked    ${quiet_cmd}
        Should Not Contain    ${quiet_log}    [Adjust]
        FOR    ${fsm}    IN    @{fsms}
            ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_fsm_status ${fsm}
            ${count}=    IT COMMON - Get Cli Field    ${status}    loop_count
            ${before_count}=    Get From Dictionary    ${loop_counts}    ${fsm}
            Should Be Equal As Integers    ${count}    ${before_count}    msg=${fsm} started a new round after ASC was disabled
        END
        ${rf_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
        ${rf_values_after}=    IT COMMON - Get Inline Values    ${rf_after}    last_set
        Should Be Equal    ${rf_values_after}    ${rf_values_before}    msg=RF settings changed while ASC was disabled
    FINALLY

        # Step 4. Restore FreeRun mode
        Run Keyword And Continue On Failure    IT ASC - Restore Operation Mode    FreeRun
        Run Keyword And Continue On Failure    Wait Until Keyword Succeeds    180s    2s    IT ASC - All FSMs Should Have State    true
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

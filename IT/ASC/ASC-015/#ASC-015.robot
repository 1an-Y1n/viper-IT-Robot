*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The SP DS state machine corrects the output side drift
Documentation    ASC | Algorithm flowchart
...              Verify that SP DS corrects output drift. Skipped until north port signal control is implemented.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-015-1]Correct SP DS output drift
    [Documentation]
    ...              Step 1. Record the normal SP DS attenuation
    ...              Step 2. Trigger and complete an NP DS transient
    ...              Step 3. Reduce SP DS attenuation by 1 dB and wait for an SP DS round
    ...              Step 4. Check SP DS stages, completion, normal attenuation and new telemetry
    ...              Step 5. Restore the signal, attenuation configuration, mode and log level
    [Tags]    CLI    GNMI    WRITE    MANUAL_BENCH    robot:skip    BENCH
    VAR    ${sc_log}    ${case_name}-1_sp_ds.log    scope=TEST
    VAR    &{levels}    EMERG=0    ALERT=1    CRIT=2    ERR=3    WARN=4    NOTE=5    INFO=6    DEBUG=7

    # Step 1. Record the normal SP DS attenuation
    ${snapshot}=    IT COMMON - Run Linux Command And Return    sc_cli asc_calib_snapshot show
    ${end_freq}=    IT COMMON - Get Cli Field    ${snapshot}    ds_end_frequency_hz
    Should Be True    int($end_freq.split()[0]) > 0    msg=Calibration snapshot is missing
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    ${mode}=    IT COMMON - Get Cli Field    ${config}    operationMode
    ${interval}=    IT COMMON - Get Cli Field    ${config}    inputInterval
    ${timeout}=    Evaluate    max(int($interval), 120) + 600
    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
    ${level_line}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
    ${level}=    Evaluate    $level_line.split()[0]
    ${level_number}=    Get From Dictionary    ${levels}    ${level}
    ${output_interval}=    IT COMMON - Get Cli Field    ${config}    outputInterval
    ${output_timeout}=    Evaluate    max(int($output_interval), 300) + 600
    VAR    ${external_attempted}    ${FALSE}
    VAR    ${attenuation_attempted}    ${FALSE}
    TRY
        IT ASC - Enable Debug Logging
        IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 1
        ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
        IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
        IT ASC - ADU State Should Be    TRACKING
        Wait Until Keyword Succeeds    180s    5s    IT ASC - NP DS Should Be Idle
        ${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
        ${normal}=    AscTransient.Rf Component Value    ${before}    SP_DS_ATT
        ${old_config}=    AscTransient.Rf Component Value    ${before}    SP_DS_ATT    config

        # Step 2. Trigger and complete an NP DS transient
        ${cursor}=    IT COMMON - Read Journal Cursor
        VAR    ${external_attempted}    ${TRUE}
        IT ASC EXTERNAL - Set North Port Input Delta    -3
        VAR    ${journal_cmd}    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
        ${np_journal}=    IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    End of Transient Event    timeout=${timeout}    interval=5
        AscTransient.Validate Np Ds Transient Round    ${np_journal}

        # Step 3. Reduce SP DS attenuation by 1 dB and wait for an SP DS round
        IT COMMON - Wait For Dut Cli Field    sc_cli get_asc_fsm_status sp_ds    current_stage    Idle    timeout=180    interval=5
        ${telemetry}=    IT COMMON - Gnmi Get And Return    asc-telemetry/sp-ds-cable-loss-compensation-telemetry/telemetry[timestamp=*]
        ${previous}=    AscTransient.Cable Loss Timestamps    ${telemetry}    sp-ds
        ${current}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
        ${current_att}=    AscTransient.Rf Component Value    ${current}    SP_DS_ATT
        ${drift}=    Evaluate    $current_att - 1.0
        Should Be True    $drift >= 0    msg=SP DS attenuation is too low to introduce 1 dB drift
        ${cursor}=    IT COMMON - Read Journal Cursor
        VAR    ${attenuation_attempted}    ${TRUE}
        ${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 2 ${drift}
        Should Contain    ${set}    Success.
        Sleep    300s
        VAR    ${journal_cmd}    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
        ${journal}=    IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    [SpDs][Adjust] Complete SP DS    timeout=${output_timeout}    interval=5

        # Step 4. Check SP DS stages, completion, normal attenuation and new telemetry
        AscTransient.Validate Sp Ds Round    ${journal}
        ${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
        ${corrected}=    AscTransient.Rf Component Value    ${after}    SP_DS_ATT
        Should Be Equal As Numbers    ${corrected}    ${normal}    precision=2    msg=SP DS attenuation did not return to its original normal value
        Wait Until Keyword Succeeds    60s    5s    IT ASC - SP DS Cable Loss Telemetry Should Be New    ${previous}
    FINALLY

        # Step 5. Restore the signal, attenuation configuration, mode and log level
        IF    $external_attempted
            Run Keyword And Continue On Failure    IT ASC EXTERNAL - Restore North Port Signal
        END
        IF    $attenuation_attempted
            Run Keyword And Continue On Failure    IT ASC - Restore SP DS Attenuation    ${old_config}
        END
        Run Keyword And Continue On Failure    IT ASC - Restore Operation Mode    ${mode}
        Run Keyword And Continue On Failure    IT ASC - Restore Log Level    ${level}    ${level_number}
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

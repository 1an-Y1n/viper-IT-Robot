*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The low-power path restores the calibration RF state
Documentation    ASC | Algorithm flowchart
...              Verify low-power handling and recovery. Skipped until north port signal control is implemented.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-014-1]Restore calibration RF state under low input power
    [Documentation]
    ...              Step 1. Enable debug logging and verify FreeRun and TRACKING
    ...              Step 2. Lower the north port input by 10 dB through the bench API
    ...              Step 3. Check low-power logs, ON_HOLD, and RF values against calibration
    ...              Step 4. Restore the input and verify TRACKING
    [Tags]    CLI    WRITE    MANUAL_BENCH    robot:skip    BENCH
    VAR    ${sc_log}    ${case_name}-1_low_power.log    scope=TEST
    VAR    &{levels}    EMERG=0    ALERT=1    CRIT=2    ERR=3    WARN=4    NOTE=5    INFO=6    DEBUG=7

    # Step 1. Enable debug logging and verify FreeRun and TRACKING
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
    VAR    ${external_attempted}    ${FALSE}
    TRY
        IT ASC - Enable Debug Logging
        IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 1
        ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
        IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
        IT ASC - ADU State Should Be    TRACKING
        Wait Until Keyword Succeeds    180s    5s    IT ASC - NP DS Should Be Idle
        ${cursor}=    IT COMMON - Read Journal Cursor

        # Step 2. Lower the north port input by 10 dB through the bench API
        VAR    ${external_attempted}    ${TRUE}
        IT ASC EXTERNAL - Set North Port Input Delta    -10

        # Step 3. Check low-power logs, ON_HOLD, and RF values against calibration
        VAR    ${journal_cmd}    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
        ${journal}=    IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    Set ATT/EQ back to calibration state success    timeout=${timeout}    interval=5
        Should Contain    ${journal}    [NpDs][Guardrail] Low power condit
        IT COMMON - Wait For Dut Command Contains    sc_cli get_adu_status    name=ON_HOLD    timeout=120    interval=5
        ${attenuation}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
        ${tilt}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 0
        AscTransient.Validate Calibration Rf State    ${snapshot}    ${attenuation}    ${tilt}

        # Step 4. Restore the input and verify TRACKING
        IT ASC EXTERNAL - Restore North Port Signal
        VAR    ${external_attempted}    ${FALSE}
        IT COMMON - Wait For Dut Command Contains    sc_cli get_adu_status    name=TRACKING    timeout=${timeout}    interval=5
    FINALLY
        IF    $external_attempted
            Run Keyword And Continue On Failure    IT ASC EXTERNAL - Restore North Port Signal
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

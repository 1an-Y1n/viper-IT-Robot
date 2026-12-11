*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The NP DS transient round adjusts ATT and EQ to convergence
Documentation    ASC | Algorithm flowchart
...              Verify the NP DS transient round, adjustment steps and cable-loss telemetry. Skipped until north port signal control is implemented and validated.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-012-1]Handle a north port input transient
    [Documentation]
    ...              Step 1. Set ASC logging to DEBUG and verify FreeRun and TRACKING
    ...              Step 2. Add 3 dB north port attenuation through the bench API
    ...              Step 3. Check the transient round stages, adjustment steps and convergence
    ...              Step 4. Check the corresponding NP DS cable-loss telemetry
    ...              Step 5. Restore the signal, operation mode and log level
    [Tags]    CLI    GNMI    WRITE    MANUAL_BENCH    robot:skip    BENCH
    VAR    ${sc_log}    ${case_name}-1_transient.log    scope=TEST
    VAR    &{levels}    EMERG=0    ALERT=1    CRIT=2    ERR=3    WARN=4    NOTE=5    INFO=6    DEBUG=7

    # Step 1. Set ASC logging to DEBUG and verify FreeRun and TRACKING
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
        IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l 7
        ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
        ${debug_level}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
        Should Start With    ${debug_level}    DEBUG
        IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 1
        ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
        IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
        IT ASC - ADU State Should Be    TRACKING
        Wait Until Keyword Succeeds    180s    5s    IT ASC - NP DS Should Be Idle
        ${telemetry}=    IT COMMON - Gnmi Get And Return    asc-telemetry/np-ds-cable-loss-compensation-telemetry/telemetry[timestamp=*]
        ${previous}=    AscTransient.Np Ds Cable Loss Timestamps    ${telemetry}
        ${cursor}=    IT COMMON - Read Journal Cursor

        # Step 2. Add 3 dB north port attenuation through the bench API
        VAR    ${external_attempted}    ${TRUE}
        IT ASC EXTERNAL - Set North Port Input Delta    -3

        # Step 3. Check the transient round stages, adjustment steps and convergence
        VAR    ${journal_cmd}    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
        ${journal}=    IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    End of Transient Event    timeout=${timeout}    interval=5
        AscTransient.Validate Np Ds Transient Round    ${journal}

        # Step 4. Check the corresponding NP DS cable-loss telemetry
        Wait Until Keyword Succeeds    60s    5s    IT ASC - NP DS Cable Loss Telemetry Should Be New    ${previous}
    FINALLY

        # Step 5. Restore the signal, operation mode and log level
        IF    $external_attempted
            Run Keyword And Continue On Failure    IT ASC EXTERNAL - Restore North Port Signal
        END
        Run Keyword And Continue On Failure    IT ASC - Restore Operation Mode    ${mode}
        Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l ${level_number}
        ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
        ${restored_level}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
        Should Start With    ${restored_level}    ${level}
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

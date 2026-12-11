*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Enable and disable the AGC
Documentation    CUST_FACING | Sercomm CLI
...              Verify the AGC enable and disable through set_asc_config operationMode and the AGC log output (User Guide 8.4). The ASC only runs when the calibration required flag is cleared, so the suite clears the flag, watches the log of the service and puts the flag, the operation mode and the log level back.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${CF022_LOG_LEVEL}    ${NONE}
${CF022_MODE}    ${NONE}
${CF022_CALIB_FLAG}    ${NONE}
*** Test Cases ***
[CF-021-1]Enable the AGC and watch its log
    [Documentation]
    ...              Step 1. Read the log level of the AGC and the AGC configuration
    ...              Step 2. Read the ASC configuration and the calibration required flag
    ...              Step 3. Set the log level of the AGC to debug
    ...              Step 4. Set the operation mode to FreeRun and read the configuration back
    ...              Step 5. Clear the calibration required flag, the ASC only runs without it
    ...              Step 6. The four state machines of the ASC have to report that they are enabled
    ...              Step 7. The log of the AGC has to show that its loop runs
    ...              Step 8. Set the operation mode to Disable and read the configuration back
    ...              Step 9. Try to start the AGC control, it has to be refused
    ...              Step 10. Put the log level and the operation mode that were in place back
    [Tags]    CLI    WRITE
    VAR    ${sc_log}    ${case_name}-1_enable.log    scope=TEST
    VAR    &{levels}    EMERG=0    ALERT=1    CRIT=2    ERR=3    WARN=4    NOTE=5    INFO=6    DEBUG=7
    VAR    &{mode_numbers}    Disable=0    FreeRun=1    Monitor=2

    # Step 1. Read the log level of the AGC and the AGC configuration
    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
    ${level_line}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
    ${level}=    Evaluate    $level_line.split()[0]    modules=builtins
    ${level_number}=    Get From Dictionary    ${levels}    ${level}
    Set Suite Variable    ${CF022_LOG_LEVEL}    ${level_number}
    ${agc}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    Log    ${agc}
    Should Contain    ${agc}    Legacy enable
    Should Contain    ${agc}    Fdx enable
    Should Contain    ${agc}    NP input adjust count

    # Step 2. Read the ASC configuration and the calibration required flag
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    ${mode}=    IT COMMON - Get Cli Field    ${config}    operationMode
    Should Be True    $mode in ('Disable', 'FreeRun', 'Monitor')    msg=The operation mode of the ASC is ${mode}
    ${mode_number}=    Get From Dictionary    ${mode_numbers}    ${mode}
    Set Suite Variable    ${CF022_MODE}    ${mode_number}
    ${flag}=    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag
    ${required}=    IT COMMON - Get Cli Field    ${flag}    flag
    Should Be True    $required in ('true', 'false')    msg=The calibration required flag is ${required}
    Set Suite Variable    ${CF022_CALIB_FLAG}    ${required}
    ${cursor}=    IT COMMON - Read Journal Cursor
    TRY

        # Step 3. Set the log level of the AGC to debug
        IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l 7
        ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
        ${debug}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
        Should Start With    ${debug}    DEBUG

        # Step 4. Set the operation mode to FreeRun and read the configuration back
        IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 1
        ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
        IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun

        # Step 5. Clear the calibration required flag, the ASC only runs without it
        IF    $required == 'true'
            IT COMMON - Run Linux Command And Return    sc_cli set_calib_req_config_flag false
            ${cleared}=    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag
            IT COMMON - Cli Field Should Equal    ${cleared}    flag    false
        END

        # Step 6. The four state machines of the ASC have to report that they are enabled
        IT COMMON - Wait For Dut Cli Field    sc_cli get_asc_fsm_status np_ds    enabled    true    timeout=180    interval=5
        IT COMMON - Wait For Dut Cli Field    sc_cli get_asc_fsm_status sp_ds    enabled    true    timeout=180    interval=5
        IT COMMON - Wait For Dut Cli Field    sc_cli get_asc_fsm_status np_us    enabled    true    timeout=180    interval=5
        IT COMMON - Wait For Dut Cli Field    sc_cli get_asc_fsm_status clipping    enabled    true    timeout=180    interval=5

        # Step 7. The log of the AGC has to show that its loop runs
        ${journal_cmd}=    Set Variable    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
        ${journal}=    IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    NP DS loop timer armed    timeout=300    interval=5
        Log    ${journal}
    FINALLY
        Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode ${mode_number}
        Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l ${level_number}
        IF    $required == 'true'
            Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_calib_req_config_flag ${required}
        END
    END
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    ${mode}=    IT COMMON - Get Cli Field    ${config}    operationMode
    ${mode_number}=    Get From Dictionary    ${mode_numbers}    ${mode}
    ${level_number}=    Get Variable Value    ${CF022_LOG_LEVEL}    default=${NONE}
    IF    $level_number is None
        ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
        ${level_line}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
        ${level}=    Evaluate    $level_line.split()[0]    modules=builtins
        ${level_number}=    Get From Dictionary    ${levels}    ${level}
    END
    TRY

        # Step 8. Set the operation mode to Disable and read the configuration back
        IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 0
        ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
        IT COMMON - Cli Field Should Equal    ${config}    operationMode    Disable

        # Step 9. Try to start the AGC control, it has to be refused
        ${start}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_control start
        Log    ${start}
        Should Contain    ${start}    set_agc_control failed
    FINALLY

        # Step 10. Put the log level and the operation mode that were in place back
        Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode ${mode_number}
        Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l ${level_number}
        ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
        ${restored}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
        Log    The log level of the AGC is back to ${restored}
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
    ${level}=    Get Variable Value    ${CF022_LOG_LEVEL}    default=${NONE}
    IF    $level is not None
        Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l ${level}
    END
    ${mode}=    Get Variable Value    ${CF022_MODE}    default=${NONE}
    IF    $mode is not None
        Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode ${mode}
    END
    ${flag}=    Get Variable Value    ${CF022_CALIB_FLAG}    default=${NONE}
    IF    $flag is not None
        Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_calib_req_config_flag ${flag}
    END
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

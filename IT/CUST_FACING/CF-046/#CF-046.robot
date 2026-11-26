*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Set the PA biases over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Modify the PA bias rf-components (DS_HYBRID_PA_BIAS, US_FINAL_PA_BIAS, DS_DRIVER_BIAS) with gNMI and read the values back (User Guide 9.2.2). The values are factory values of a shared bench unit, so the teardown of the suite puts them back.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${original_0}    ${EMPTY}
${original_1}    ${EMPTY}
${original_2}    ${EMPTY}
*** Test Cases ***
[CF-046-1]SET the PA biases over gNMI and read the values back
    [Documentation]
    ...              Step 1. GET the PA bias of the main port
    ...              Step 2. SET the three PA biases
    ...              Step 3. GET them again and compare them with the values that
    ...                      were written
    ...              
    ...              The values that were in place are kept in the scope of the
    ...              suite, so the teardown can put them back.
    [Tags]    CUST_FACING    GNMI    WRITE
    VAR    ${sc_log}    ${case_name}-1_set.log    scope=TEST
    ${wildcard}=    IT COMMON - Gnmi Get And Return    /rf-components/pa-bias[port=*]
    Log    ${wildcard}
    ${before_0}=    IT COMMON - Gnmi Get And Return    /rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma
    ${original_0}=    IT COMMON - Gnmi Get Leaf Value    ${before_0}    /rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma
    Log    /rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma reads ${original_0}
    VAR    ${original_0}    ${original_0}    scope=SUITE
    ${before_1}=    IT COMMON - Gnmi Get And Return    /rf-components/north-us-pa-bias
    ${original_1}=    IT COMMON - Gnmi Get Leaf Value    ${before_1}    /rf-components/north-us-pa-bias
    Log    /rf-components/north-us-pa-bias reads ${original_1}
    VAR    ${original_1}    ${original_1}    scope=SUITE
    ${before_2}=    IT COMMON - Gnmi Get And Return    /rf-components/south-ds-pa-bias
    ${original_2}=    IT COMMON - Gnmi Get Leaf Value    ${before_2}    /rf-components/south-ds-pa-bias
    Log    /rf-components/south-ds-pa-bias reads ${original_2}
    VAR    ${original_2}    ${original_2}    scope=SUITE
    ${set_0}=    IT COMMON - Gnmi Set And Return    ${{['/rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma:::float:::369.0']}}
    Log    ${set_0}
    Should Contain    ${set_0}    UPDATE
    Should Contain    ${set_0}    rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma
    ${set_1}=    IT COMMON - Gnmi Set And Return    ${{['/rf-components/north-us-pa-bias:::float:::427.5']}}
    Log    ${set_1}
    Should Contain    ${set_1}    UPDATE
    Should Contain    ${set_1}    rf-components/north-us-pa-bias
    ${set_2}=    IT COMMON - Gnmi Set And Return    ${{['/rf-components/south-ds-pa-bias:::float:::334.5']}}
    Log    ${set_2}
    Should Contain    ${set_2}    UPDATE
    Should Contain    ${set_2}    rf-components/south-ds-pa-bias
    ${value_0}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma    ${{[369.0, '369.0']}}    timeout=60
    Log    /rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma reads ${value_0}
    ${value_1}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/north-us-pa-bias    ${{[427.5, '427.5']}}    timeout=60
    Log    /rf-components/north-us-pa-bias reads ${value_1}
    ${value_2}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/south-ds-pa-bias    ${{[334.5, '334.5']}}    timeout=60
    Log    /rf-components/south-ds-pa-bias reads ${value_2}

[CF-046-2]Read the PA biases back with the sc_rfboard_cli
    [Documentation]
    ...              Step 1. Read the three PA biases with sc_rfboard_cli
    ...              Step 2. Every config value has to be the value that was written
    ...                      for that bias
    [Tags]    CUST_FACING    CLI
    VAR    ${sc_log}    ${case_name}-2_cli.log    scope=TEST
    ${cli_0}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_pa_current 1
    Log    ${cli_0}
    ${lines_0}=    Evaluate    [l for l in $cli_0.splitlines() if 'DS_HYBRID_PA_BIAS' in l]    modules=builtins
    ${count_0}=    Get Length    ${lines_0}
    ${found_0}=    Evaluate    $count_0 > 0    modules=builtins
    Should Be True    ${found_0}    msg=The CLI output does not hold the component DS_HYBRID_PA_BIAS:\n${cli_0}
    ${line_0}=    Get From List    ${lines_0}    0
    ${values_0}=    IT COMMON - Get Inline Values    ${line_0}    config
    ${value_count_0}=    Get Length    ${values_0}
    ${has_value_0}=    Evaluate    $value_count_0 > 0    modules=builtins
    Should Be True    ${has_value_0}    msg=The line of DS_HYBRID_PA_BIAS does not hold a config value:\n${line_0}
    ${text_0}=    Get From List    ${values_0}    0
    ${number_0}=    Evaluate    float($text_0.split()[0])    modules=builtins
    ${delta_0}=    Evaluate    abs($number_0 - 369.0)    modules=builtins
    Should Be True    ${delta_0} < 0.001    msg=The config value of DS_HYBRID_PA_BIAS is ${number_0}, expected 369.0:\n${line_0}
    ${cli_1}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_pa_current 3
    Log    ${cli_1}
    ${lines_1}=    Evaluate    [l for l in $cli_1.splitlines() if 'US_FINAL_PA_BIAS' in l]    modules=builtins
    ${count_1}=    Get Length    ${lines_1}
    ${found_1}=    Evaluate    $count_1 > 0    modules=builtins
    Should Be True    ${found_1}    msg=The CLI output does not hold the component US_FINAL_PA_BIAS:\n${cli_1}
    ${line_1}=    Get From List    ${lines_1}    0
    ${values_1}=    IT COMMON - Get Inline Values    ${line_1}    config
    ${value_count_1}=    Get Length    ${values_1}
    ${has_value_1}=    Evaluate    $value_count_1 > 0    modules=builtins
    Should Be True    ${has_value_1}    msg=The line of US_FINAL_PA_BIAS does not hold a config value:\n${line_1}
    ${text_1}=    Get From List    ${values_1}    0
    ${number_1}=    Evaluate    float($text_1.split()[0])    modules=builtins
    ${delta_1}=    Evaluate    abs($number_1 - 427.5)    modules=builtins
    Should Be True    ${delta_1} < 0.001    msg=The config value of US_FINAL_PA_BIAS is ${number_1}, expected 427.5:\n${line_1}
    ${cli_2}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_pa_current 2
    Log    ${cli_2}
    ${lines_2}=    Evaluate    [l for l in $cli_2.splitlines() if 'DS_DRIVER_BIAS' in l]    modules=builtins
    ${count_2}=    Get Length    ${lines_2}
    ${found_2}=    Evaluate    $count_2 > 0    modules=builtins
    Should Be True    ${found_2}    msg=The CLI output does not hold the component DS_DRIVER_BIAS:\n${cli_2}
    ${line_2}=    Get From List    ${lines_2}    0
    ${values_2}=    IT COMMON - Get Inline Values    ${line_2}    config
    ${value_count_2}=    Get Length    ${values_2}
    ${has_value_2}=    Evaluate    $value_count_2 > 0    modules=builtins
    Should Be True    ${has_value_2}    msg=The line of DS_DRIVER_BIAS does not hold a config value:\n${line_2}
    ${text_2}=    Get From List    ${values_2}    0
    ${number_2}=    Evaluate    float($text_2.split()[0])    modules=builtins
    ${delta_2}=    Evaluate    abs($number_2 - 334.5)    modules=builtins
    Should Be True    ${delta_2} < 0.001    msg=The config value of DS_DRIVER_BIAS is ${number_2}, expected 334.5:\n${line_2}

[CF-046-3]Read the PA biases back from the non-volatile file
    [Documentation]
    ...              Step 1. Read the non-volatile file of the RF board
    ...              Step 2. It has to carry the three PA bias values that were
    ...                      written
    [Tags]    CUST_FACING    FILE
    VAR    ${sc_log}    ${case_name}-3_file.log    scope=TEST
    ${end}=    Evaluate    time.time() + 60    modules=time
    VAR    ${match}    ${FALSE}
    VAR    ${data}    ${EMPTY}
    WHILE    $end > time.time()
        ${data}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json    timeout=30
        ${file_0}=    Evaluate    $data.get('ds_hybrid_pa_bias_ma')    modules=builtins
        ${numbers_0}=    Evaluate    $file_0 if isinstance($file_0, list) else [$file_0]    modules=builtins
        ${ok_0}=    Evaluate    any(n is not None and abs(float(n) - 369.0) < 0.001 for n in $numbers_0)    modules=builtins
        ${file_1}=    Evaluate    $data.get('us_final_pa_bias_ma')    modules=builtins
        ${numbers_1}=    Evaluate    $file_1 if isinstance($file_1, list) else [$file_1]    modules=builtins
        ${ok_1}=    Evaluate    any(n is not None and abs(float(n) - 427.5) < 0.001 for n in $numbers_1)    modules=builtins
        ${file_2}=    Evaluate    $data.get('ds_driver_bias_ma')    modules=builtins
        ${numbers_2}=    Evaluate    $file_2 if isinstance($file_2, list) else [$file_2]    modules=builtins
        ${ok_2}=    Evaluate    any(n is not None and abs(float(n) - 334.5) < 0.001 for n in $numbers_2)    modules=builtins
        ${match}=    Evaluate    $ok_0 and $ok_1 and $ok_2    modules=builtins
        IF    $match
            BREAK
        END
        Sleep    5
    END
    Should Be True    ${match}    msg=The non-volatile file of the RF board does not carry the values that were written.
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
    # Put the values back, so the DUT is left as it was: they are the
    # factory values of a shared bench unit.
    ${restore_0}=    Get Variable Value    ${original_0}    default=${EMPTY}
    IF    "${restore_0}" != "${EMPTY}"
        ${update_0}=    Catenate    SEPARATOR=    /rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma:::float:::    ${restore_0}
        ${set_0}=    IT COMMON - Gnmi Set And Return    ${{[$update_0]}}
        Log    ${set_0}
        Run Keyword And Continue On Failure    Should Contain    ${set_0}    UPDATE
        ${back_0}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma    ${{[${restore_0}]}}    timeout=60
        Log    /rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma is back at ${back_0}
    END
    ${restore_1}=    Get Variable Value    ${original_1}    default=${EMPTY}
    IF    "${restore_1}" != "${EMPTY}"
        ${update_1}=    Catenate    SEPARATOR=    /rf-components/north-us-pa-bias:::float:::    ${restore_1}
        ${set_1}=    IT COMMON - Gnmi Set And Return    ${{[$update_1]}}
        Log    ${set_1}
        Run Keyword And Continue On Failure    Should Contain    ${set_1}    UPDATE
        ${back_1}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/north-us-pa-bias    ${{[${restore_1}]}}    timeout=60
        Log    /rf-components/north-us-pa-bias is back at ${back_1}
    END
    ${restore_2}=    Get Variable Value    ${original_2}    default=${EMPTY}
    IF    "${restore_2}" != "${EMPTY}"
        ${update_2}=    Catenate    SEPARATOR=    /rf-components/south-ds-pa-bias:::float:::    ${restore_2}
        ${set_2}=    IT COMMON - Gnmi Set And Return    ${{[$update_2]}}
        Log    ${set_2}
        Run Keyword And Continue On Failure    Should Contain    ${set_2}    UPDATE
        ${back_2}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/south-ds-pa-bias    ${{[${restore_2}]}}    timeout=60
        Log    /rf-components/south-ds-pa-bias is back at ${back_2}
    END
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

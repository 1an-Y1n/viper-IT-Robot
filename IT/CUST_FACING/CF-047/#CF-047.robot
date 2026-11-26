*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Set the US legacy attenuation before the LNA over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Modify the US_LEGACY_ATT_BEFORE_LNA rf-component with gNMI and read the values back (User Guide 9.2.2). The values are factory values of a shared bench unit, so the teardown of the suite puts them back.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${original_0}    ${EMPTY}
${original_1}    ${EMPTY}
*** Test Cases ***
[CF-047-1]SET the US legacy upstream input attenuations over gNMI and read the values back
    [Documentation]
    ...              Step 1. GET the legacy upstream input attenuations
    ...              Step 2. SET the two attenuations
    ...              Step 3. GET them again and compare them with the values that
    ...                      were written
    ...              
    ...              The values that were in place are kept in the scope of the
    ...              suite, so the teardown can put them back.
    [Tags]    CUST_FACING    GNMI    WRITE
    VAR    ${sc_log}    ${case_name}-1_set.log    scope=TEST
    ${wildcard}=    IT COMMON - Gnmi Get And Return    /rf-components/legacy-us-input-atten[port=*][index=*]
    Log    ${wildcard}
    ${before_0}=    IT COMMON - Gnmi Get And Return    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db
    ${original_0}=    IT COMMON - Gnmi Get Leaf Value    ${before_0}    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db
    Log    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db reads ${original_0}
    VAR    ${original_0}    ${original_0}    scope=SUITE
    ${before_1}=    IT COMMON - Gnmi Get And Return    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=1]/attenuation-db
    ${original_1}=    IT COMMON - Gnmi Get Leaf Value    ${before_1}    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=1]/attenuation-db
    Log    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=1]/attenuation-db reads ${original_1}
    VAR    ${original_1}    ${original_1}    scope=SUITE
    ${set_0}=    IT COMMON - Gnmi Set And Return    ${{['/rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db:::float:::17.5']}}
    Log    ${set_0}
    Should Contain    ${set_0}    UPDATE
    Should Contain    ${set_0}    rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db
    ${set_1}=    IT COMMON - Gnmi Set And Return    ${{['/rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=1]/attenuation-db:::float:::19.5']}}
    Log    ${set_1}
    Should Contain    ${set_1}    UPDATE
    Should Contain    ${set_1}    rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=1]/attenuation-db
    ${value_0}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db    ${{[17.5, '17.5']}}    timeout=60
    Log    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db reads ${value_0}
    ${value_1}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=1]/attenuation-db    ${{[19.5, '19.5']}}    timeout=60
    Log    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=1]/attenuation-db reads ${value_1}

[CF-047-2]Read the US legacy upstream input attenuations back with the sc_rfboard_cli
    [Documentation]
    ...              Step 1. Read the two attenuations with sc_rfboard_cli
    ...              Step 2. The config value of the attenuation before the LNA has
    ...                      to be 17.5 and the one after the LNA 19.5
    ...              
    ...              The index 0 of the gNMI path is the attenuation before the LNA
    ...              and the index 1 the one after it (User Guide 9.2.1).
    [Tags]    CUST_FACING    CLI
    VAR    ${sc_log}    ${case_name}-2_cli.log    scope=TEST
    ${cli_0}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_attenuation 6
    Log    ${cli_0}
    ${lines_0}=    Evaluate    [l for l in $cli_0.splitlines() if 'US_LEGACY_ATT_BEFORE_LNA' in l]    modules=builtins
    ${count_0}=    Get Length    ${lines_0}
    ${found_0}=    Evaluate    $count_0 > 0    modules=builtins
    Should Be True    ${found_0}    msg=The CLI output does not hold the component US_LEGACY_ATT_BEFORE_LNA:\n${cli_0}
    ${line_0}=    Get From List    ${lines_0}    0
    ${values_0}=    IT COMMON - Get Inline Values    ${line_0}    config
    ${value_count_0}=    Get Length    ${values_0}
    ${has_value_0}=    Evaluate    $value_count_0 > 0    modules=builtins
    Should Be True    ${has_value_0}    msg=The line of US_LEGACY_ATT_BEFORE_LNA does not hold a config value:\n${line_0}
    ${text_0}=    Get From List    ${values_0}    0
    ${number_0}=    Evaluate    float($text_0.split()[0])    modules=builtins
    ${delta_0}=    Evaluate    abs($number_0 - 17.5)    modules=builtins
    Should Be True    ${delta_0} < 0.001    msg=The config value of US_LEGACY_ATT_BEFORE_LNA is ${number_0}, expected 17.5:\n${line_0}
    ${cli_1}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_attenuation 3
    Log    ${cli_1}
    ${lines_1}=    Evaluate    [l for l in $cli_1.splitlines() if 'US_LEGACY_ATT_AFTER_LNA' in l]    modules=builtins
    ${count_1}=    Get Length    ${lines_1}
    ${found_1}=    Evaluate    $count_1 > 0    modules=builtins
    Should Be True    ${found_1}    msg=The CLI output does not hold the component US_LEGACY_ATT_AFTER_LNA:\n${cli_1}
    ${line_1}=    Get From List    ${lines_1}    0
    ${values_1}=    IT COMMON - Get Inline Values    ${line_1}    config
    ${value_count_1}=    Get Length    ${values_1}
    ${has_value_1}=    Evaluate    $value_count_1 > 0    modules=builtins
    Should Be True    ${has_value_1}    msg=The line of US_LEGACY_ATT_AFTER_LNA does not hold a config value:\n${line_1}
    ${text_1}=    Get From List    ${values_1}    0
    ${number_1}=    Evaluate    float($text_1.split()[0])    modules=builtins
    ${delta_1}=    Evaluate    abs($number_1 - 19.5)    modules=builtins
    Should Be True    ${delta_1} < 0.001    msg=The config value of US_LEGACY_ATT_AFTER_LNA is ${number_1}, expected 19.5:\n${line_1}

[CF-047-3]Read the US legacy upstream input attenuations back from the non-volatile file
    [Documentation]
    ...              Step 1. Read the non-volatile file of the RF board
    ...              Step 2. It has to carry the two attenuation values that were
    ...                      written
    [Tags]    CUST_FACING    FILE
    VAR    ${sc_log}    ${case_name}-3_file.log    scope=TEST
    ${end}=    Evaluate    time.time() + 60    modules=time
    VAR    ${match}    ${FALSE}
    VAR    ${data}    ${EMPTY}
    WHILE    $end > time.time()
        ${data}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json    timeout=30
        ${file_0}=    Evaluate    $data.get('us_legacy_att_before_lna_attenuation_db')    modules=builtins
        ${numbers_0}=    Evaluate    $file_0 if isinstance($file_0, list) else [$file_0]    modules=builtins
        ${ok_0}=    Evaluate    any(n is not None and abs(float(n) - 17.5) < 0.001 for n in $numbers_0)    modules=builtins
        ${file_1}=    Evaluate    $data.get('us_legacy_att_after_lna_attenuation_db')    modules=builtins
        ${numbers_1}=    Evaluate    $file_1 if isinstance($file_1, list) else [$file_1]    modules=builtins
        ${ok_1}=    Evaluate    any(n is not None and abs(float(n) - 19.5) < 0.001 for n in $numbers_1)    modules=builtins
        ${match}=    Evaluate    $ok_0 and $ok_1    modules=builtins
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
        ${update_0}=    Catenate    SEPARATOR=    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db:::float:::    ${restore_0}
        ${set_0}=    IT COMMON - Gnmi Set And Return    ${{[$update_0]}}
        Log    ${set_0}
        Run Keyword And Continue On Failure    Should Contain    ${set_0}    UPDATE
        ${back_0}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db    ${{[${restore_0}]}}    timeout=60
        Log    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db is back at ${back_0}
    END
    ${restore_1}=    Get Variable Value    ${original_1}    default=${EMPTY}
    IF    "${restore_1}" != "${EMPTY}"
        ${update_1}=    Catenate    SEPARATOR=    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=1]/attenuation-db:::float:::    ${restore_1}
        ${set_1}=    IT COMMON - Gnmi Set And Return    ${{[$update_1]}}
        Log    ${set_1}
        Run Keyword And Continue On Failure    Should Contain    ${set_1}    UPDATE
        ${back_1}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=1]/attenuation-db    ${{[${restore_1}]}}    timeout=60
        Log    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=1]/attenuation-db is back at ${back_1}
    END
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

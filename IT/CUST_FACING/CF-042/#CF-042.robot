*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Set the north AFE attenuation over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Modify the north-afe-atten rf-components with gNMI and read the values back (User Guide 9.2.2). The attenuations are the calibration of the unit, so the values that were in place are put back at the end of the suite.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${restore}    ${EMPTY}
*** Test Cases ***
[CF-042-1]SET the three north AFE attenuations over gNMI
    [Documentation]
    ...              Step 1. GET the three attenuations
    ...              Step 2. SET the three attenuations
    ...              Step 3. GET them again and check that they took
    ...              Step 4. Read the attenuation table of the RF board
    ...              Step 5. The configured value of the three components has to be the value that was set
    ...              Step 6. Read the rfboard_data.json of the unit
    [Tags]    GNMI    WRITE    CLI    FILE
    VAR    ${sc_log}    ${case_name}-1_set.log    scope=TEST
    VAR    @{indices}    0    1    2

    # Step 1. GET the three attenuations
    @{originals}=    Create List
    FOR    ${index}    IN    @{indices}
        VAR    ${node_path}    /rf-components/north-afe-attenuation-db[index=${index}]
        ${node}=    IT COMMON - Gnmi Get And Return    ${node_path}
        ${node_value}=    IT COMMON - Gnmi Get Leaf Value    ${node}    ${node_path}
        Log    ${node_value}
        VAR    ${leaf_path}    /rf-components/north-afe-attenuation-db[index=${index}]/attenuation-db
        ${leaf}=    IT COMMON - Gnmi Get And Return    ${leaf_path}
        ${attenuation}=    IT COMMON - Gnmi Get Leaf Value    ${leaf}    ${leaf_path}
        Append To List    ${originals}    ${attenuation}
    END
    ${restore}=    Create List
    FOR    ${index}    IN    @{indices}
        ${original}=    Evaluate    $originals[int($index)]    modules=builtins
        Append To List    ${restore}    /rf-components/north-afe-attenuation-db[index=${index}]/attenuation-db:::float:::${original}
    END
    VAR    ${restore}    ${restore}    scope=SUITE

    # Step 2. SET the three attenuations
    FOR    ${index}    IN    @{indices}
        ${value}=    Evaluate    round(float($originals[int($index)]) + int($index) + 1, 3)    modules=builtins
        VAR    ${target_${index}}    ${value}    scope=SUITE
        ${update}=    Create List    /rf-components/north-afe-attenuation-db[index=${index}]/attenuation-db:::float:::${value}
        ${set}=    IT COMMON - Gnmi Set And Return    ${update}    timeout=180
        Log    ${set}
        Should Contain    ${set}    UPDATE
        Should Contain    ${set}    north-afe-attenuation-db[index=${index}]/attenuation-db

        # Step 3. GET them again and check that they took
        VAR    ${leaf_path}    /rf-components/north-afe-attenuation-db[index=${index}]/attenuation-db
        ${leaf}=    IT COMMON - Gnmi Get And Return    ${leaf_path}
        ${attenuation}=    IT COMMON - Gnmi Get Leaf Value    ${leaf}    ${leaf_path}
        Should Be Equal As Numbers    ${attenuation}    ${value}
    END

    # Step 4. Read the attenuation table of the RF board
    ${back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${back_path} seconds after the SET
    ${cli}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
    Log    ${cli}

    # Step 5. The configured value of the three components has to be the value that was set
    ${before_lines}=    Evaluate    [line for line in $cli.splitlines() if 'NP_DS_ATT_BEFORE_LNA' in line]    modules=builtins
    ${before_count}=    Get Length    ${before_lines}
    Should Be Equal As Integers    ${before_count}    1    msg=The RF board answer does not hold one line for NP_DS_ATT_BEFORE_LNA:\n${cli}
    ${before_line}=    Evaluate    $before_lines[0]    modules=builtins
    ${before_fields}=    IT COMMON - Get Inline Values    ${before_line}    config
    ${before_field_count}=    Get Length    ${before_fields}
    Should Be Equal As Integers    ${before_field_count}    1    msg=The line of NP_DS_ATT_BEFORE_LNA does not hold a config value:\n${before_line}
    ${before_value}=    Evaluate    float($before_fields[0].split()[0])    modules=builtins
    Should Be True    abs(float(${before_value}) - float(${target_0})) <= 0.01    msg=The NP_DS_ATT_BEFORE_LNA is ${before_value}, expected ${target_0}
    ${between_lines}=    Evaluate    [line for line in $cli.splitlines() if 'NP_DS_ATT_BETWEEN_LNAS' in line]    modules=builtins
    ${between_count}=    Get Length    ${between_lines}
    Should Be Equal As Integers    ${between_count}    1    msg=The RF board answer does not hold one line for NP_DS_ATT_BETWEEN_LNAS:\n${cli}
    ${between_line}=    Evaluate    $between_lines[0]    modules=builtins
    ${between_fields}=    IT COMMON - Get Inline Values    ${between_line}    config
    ${between_field_count}=    Get Length    ${between_fields}
    Should Be Equal As Integers    ${between_field_count}    1    msg=The line of NP_DS_ATT_BETWEEN_LNAS does not hold a config value:\n${between_line}
    ${between_value}=    Evaluate    float($between_fields[0].split()[0])    modules=builtins
    Should Be True    abs(float(${between_value}) - float(${target_1})) <= 0.01    msg=The NP_DS_ATT_BETWEEN_LNAS is ${between_value}, expected ${target_1}
    ${after_lines}=    Evaluate    [line for line in $cli.splitlines() if 'NP_DS_ATT_AFTER_LNA' in line]    modules=builtins
    ${after_count}=    Get Length    ${after_lines}
    Should Be Equal As Integers    ${after_count}    1    msg=The RF board answer does not hold one line for NP_DS_ATT_AFTER_LNA:\n${cli}
    ${after_line}=    Evaluate    $after_lines[0]    modules=builtins
    ${after_fields}=    IT COMMON - Get Inline Values    ${after_line}    config
    ${after_field_count}=    Get Length    ${after_fields}
    Should Be Equal As Integers    ${after_field_count}    1    msg=The line of NP_DS_ATT_AFTER_LNA does not hold a config value:\n${after_line}
    ${after_value}=    Evaluate    float($after_fields[0].split()[0])    modules=builtins
    Should Be True    abs(float(${after_value}) - float(${target_2})) <= 0.01    msg=The NP_DS_ATT_AFTER_LNA is ${after_value}, expected ${target_2}

    # Step 6. Read the rfboard_data.json of the unit
    ${json}=    IT COMMON - Run Linux Command And Return    cat /mnt/sc_nonvol/rfboard_data.json
    Log    ${json}
    Should Contain    ${json}    sp_ds_att_attenuation_db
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
    # Put the three north AFE attenuations back.
    ${count}=    Get Length    ${restore}
    IF    ${count} > 0
        ${set}=    IT COMMON - Gnmi Set And Return    ${restore}
        Log    ${set}
    END
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

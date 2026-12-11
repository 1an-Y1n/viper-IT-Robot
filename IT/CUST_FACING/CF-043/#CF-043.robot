*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Read the SP DS ATT over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Read the SP_DS_ATT rf-component over the two downstream attenuation paths (User Guide 9.2.1).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-043-1]GET the SP DS attenuation over both paths
    [Documentation]
    ...              Step 1. GET the non-volatile attenuation
    ...              Step 2. GET the volatile attenuation
    ...              Step 3. The non-volatile value has to be the one of the rfboard_data.json
    ...              Step 4. The volatile value has to be the one of the RF board CLI
    [Tags]    GNMI    CLI    FILE
    VAR    ${sc_log}    ${case_name}-1_get.log    scope=TEST

    # Step 1. GET the non-volatile attenuation
    ${nv}=    IT COMMON - Gnmi Get And Return    /rf-components/ds-output-port-atten[port=AMP_PORT_MAIN]/attenuation-db
    ${nv_value}=    IT COMMON - Gnmi Get Leaf Value    ${nv}    /rf-components/ds-output-port-atten[port=AMP_PORT_MAIN]/attenuation-db
    Log    The non-volatile attenuation is ${nv_value}

    # Step 2. GET the volatile attenuation
    ${vol}=    IT COMMON - Gnmi Get And Return    /rf-components/ds-output-port-atten-volatile[port=AMP_PORT_MAIN]/attenuation-db
    ${vol_value}=    IT COMMON - Gnmi Get Leaf Value    ${vol}    /rf-components/ds-output-port-atten-volatile[port=AMP_PORT_MAIN]/attenuation-db
    Log    The volatile attenuation is ${vol_value}

    # Step 3. The non-volatile value has to be the one of the rfboard_data.json
    ${saved}=    IT COMMON - Run Linux Command And Return    jq -Mr .sp_ds_att_attenuation_db /mnt/sc_nonvol/rfboard_data.json
    Log    The rfboard_data.json holds ${saved}
    ${difference}=    Evaluate    abs(float($nv_value) - float($saved))    modules=builtins
    Should Be True    ${difference} < 0.01    msg=The non-volatile attenuation is ${nv_value}, the rfboard_data.json holds ${saved}

    # Step 4. The volatile value has to be the one of the RF board CLI
    ${cli}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 2
    Log    ${cli}
    ${sp_lines}=    Evaluate    [line for line in $cli.splitlines() if 'SP_DS_ATT' in line]    modules=builtins
    ${sp_count}=    Get Length    ${sp_lines}
    Should Be Equal As Integers    ${sp_count}    1    msg=The RF board answer does not hold one line for SP_DS_ATT:\n${cli}
    ${sp_line}=    Evaluate    $sp_lines[0]    modules=builtins
    ${sp_fields}=    IT COMMON - Get Inline Values    ${sp_line}    volatile
    ${sp_field_count}=    Get Length    ${sp_fields}
    Should Be Equal As Integers    ${sp_field_count}    1    msg=The line of SP_DS_ATT does not hold a volatile value:\n${sp_line}
    ${sp_value}=    Evaluate    float($sp_fields[0].split()[0])    modules=builtins
    ${difference}=    Evaluate    abs(float($vol_value) - float($sp_value))    modules=builtins
    Should Be True    ${difference} < 0.05    msg=The volatile attenuation is ${vol_value}, the RF board CLI holds ${sp_value}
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

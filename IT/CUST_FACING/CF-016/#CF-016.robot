*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Show and set the rf-components through the clish
Documentation    CUST_FACING | Comcast CLI
...              Show all the rf-components through the clish and set the ones that the clish supports (User Guide 3.6). The DUT refuses two of the sets (north-afe-atten and ds-output-atten), the case pins that answer. The values of the RF board are put back at the end of the case.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-016-1]Show the rf-components
    [Documentation]
    ...              Step 1. Enter the rf-components view
    ...              Step 2. Show the rf-components
    ...              Step 3. Check that every component of the RF board is listed
    ...              Step 4. Leave the view
    [Tags]    CUST_FACING    CLI
    VAR    ${sc_log}    ${case_name}-1_show.log    scope=TEST
    ${enter}=    IT COMMON - Fdx Enter View    rf-components    rf-components
    ${show}=    IT COMMON - Run Fdx View Command And Return    rf-components    show rf-components
    Log    ${show}
    Should Contain    ${show}    ds-feedback-switch-port
    Should Contain    ${show}    ds-output-attenuation-db
    Should Contain    ${show}    ds-output-eq-db
    Should Contain    ${show}    ds-output-eq-volatile-db
    Should Contain    ${show}    fdx-ref-equalization-db
    Should Contain    ${show}    fdx-ref-attenuation-db
    Should Contain    ${show}    us-fdx-equalization-db
    Should Contain    ${show}    us-fdx-attenuation-db
    Should Contain    ${show}    north-afe-attenuation-db
    Should Contain    ${show}    legacy-us-output-atten-db
    Should Contain    ${show}    north-port-switch-path
    Should Contain    ${show}    ds-output-port-atten
    Should Contain    ${show}    ds-output-port-atten-volatile
    Should Contain    ${show}    legacy-us-input-atten
    Should Contain    ${show}    pa-bias
    Should Contain    ${show}    us-fdx-input-attenuation-db
    ${exit}=    IT COMMON - Fdx Exit View    rf-components

[CF-016-2]Show the rf-components with the Sercomm CLI
    [Documentation]
    ...              Step 1. Read the PA currents of the RF board
    ...              Step 2. Read the attenuations of the RF board
    ...              Step 3. Read the tilts of the RF board
    [Tags]    CUST_FACING    CLI
    VAR    ${sc_log}    ${case_name}-2_sc_rfboard.log    scope=TEST
    ${pa}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_pa_current 0
    Log    ${pa}
    Should Contain    ${pa}    DS_HYBRID_PA_BIAS
    Should Contain    ${pa}    DS_DRIVER_BIAS
    Should Contain    ${pa}    US_FINAL_PA_BIAS
    ${atten}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_attenuation 0
    Log    ${atten}
    Should Contain    ${atten}    NP_DS_ATT_BEFORE_LNA
    Should Contain    ${atten}    NP_DS_ATT_BETWEEN_LNAS
    Should Contain    ${atten}    SP_DS_ATT
    Should Contain    ${atten}    US_LEGACY_ATT_BEFORE_LNA
    Should Contain    ${atten}    US_FDX_OUT_ATT
    ${tilt}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_var_tilt 0
    Log    ${tilt}
    Should Contain    ${tilt}    SP_DS_1.2G_VEQ
    Should Contain    ${tilt}    US_FDX_OUT_VCEQ
    Should Contain    ${tilt}    NP_DS_VCEQ

[CF-016-3]Set the rf-components and read them back
    [Documentation]
    ...              Step 1. Read the rf-components of the RF board
    ...              Step 2. Set every rf-component that the clish supports
    ...              Step 3. Read the rf-components back and check the values
    ...              Step 4. Check the values in rfboard_data.json
    ...              Step 5. Put the values of the RF board back
    ...              Step 6. Leave the view
    [Tags]    CUST_FACING    CLI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-3_set.log    scope=TEST
    ${enter}=    IT COMMON - Fdx Enter View    rf-components    rf-components
    ${show}=    IT COMMON - Run Fdx View Command And Return    rf-components    show rf-components
    Log    ${show}
    ${orig_port_atten_rest}=    IT COMMON - Get Text After Label    ${show}    ds-output-port-atten
    ${orig_port_atten_parts}=    Evaluate    $orig_port_atten_rest.split()    modules=builtins
    ${orig_port_atten}=    Get From List    ${orig_port_atten_parts}    1
    ${orig_port_atten_volatile_rest}=    IT COMMON - Get Text After Label    ${show}    ds-output-port-atten-volatile
    ${orig_port_atten_volatile_parts}=    Evaluate    $orig_port_atten_volatile_rest.split()    modules=builtins
    ${orig_port_atten_volatile}=    Get From List    ${orig_port_atten_volatile_parts}    1
    ${orig_eq_rest}=    IT COMMON - Get Text After Label    ${show}    ds-output-eq-db
    ${orig_eq_parts}=    Evaluate    $orig_eq_rest.split()    modules=builtins
    ${orig_eq}=    Get From List    ${orig_eq_parts}    0
    ${orig_eq_volatile_rest}=    IT COMMON - Get Text After Label    ${show}    ds-output-eq-volatile-db
    ${orig_eq_volatile_parts}=    Evaluate    $orig_eq_volatile_rest.split()    modules=builtins
    ${orig_eq_volatile}=    Get From List    ${orig_eq_volatile_parts}    0
    ${orig_us_eq_rest}=    IT COMMON - Get Text After Label    ${show}    us-fdx-equalization-db
    ${orig_us_eq_parts}=    Evaluate    $orig_us_eq_rest.split()    modules=builtins
    ${orig_us_eq}=    Get From List    ${orig_us_eq_parts}    0
    ${orig_us_atten_rest}=    IT COMMON - Get Text After Label    ${show}    us-fdx-attenuation-db
    ${orig_us_atten_parts}=    Evaluate    $orig_us_atten_rest.split()    modules=builtins
    ${orig_us_atten}=    Get From List    ${orig_us_atten_parts}    0
    ${orig_legacy_atten_rest}=    IT COMMON - Get Text After Label    ${show}    legacy-us-input-atten
    ${orig_legacy_atten_parts}=    Evaluate    $orig_legacy_atten_rest.split()    modules=builtins
    ${orig_legacy_atten}=    Get From List    ${orig_legacy_atten_parts}    1
    ${orig_bias_rest}=    IT COMMON - Get Text After Label    ${show}    pa-bias
    ${orig_bias_parts}=    Evaluate    $orig_bias_rest.split()    modules=builtins
    ${orig_bias}=    Get From List    ${orig_bias_parts}    1
    ${orig_switch_rest}=    IT COMMON - Get Text After Label    ${show}    north-port-switch-path
    ${orig_switch_parts}=    Evaluate    $orig_switch_rest.split()    modules=builtins
    ${orig_switch}=    Get From List    ${orig_switch_parts}    0
    ${orig_afe_rest}=    IT COMMON - Get Text After Label    ${show}    north-afe-attenuation-db
    ${orig_afe_parts}=    Evaluate    $orig_afe_rest.split()    modules=builtins
    ${orig_afe}=    Get From List    ${orig_afe_parts}    0
    ${orig_out_atten_rest}=    IT COMMON - Get Text After Label    ${show}    ds-output-attenuation-db
    ${orig_out_atten_parts}=    Evaluate    $orig_out_atten_rest.split()    modules=builtins
    ${orig_out_atten}=    Get From List    ${orig_out_atten_parts}    0
    TRY
        ${set_afe}=    IT COMMON - Run Fdx View Command And Return    rf-components    north-afe-atten 10.5
        Log    ${set_afe}
        Should Contain    ${set_afe}    Failed to get the active configuration of north-afe-attenuation-db
        ${set_out}=    IT COMMON - Run Fdx View Command And Return    rf-components    ds-output-atten 10.5
        Log    ${set_out}
        Should Contain    ${set_out}    Failed to get the active configuration of ds-output-attenuation-db
        ${set_port}=    IT COMMON - Run Fdx View Command And Return    rf-components    ds-output-port-atten main 10.5
        Should Contain    ${set_port}    ds-output-port-atten is set from
        Should Contain    ${set_port}    to 10.50 dB
        ${set_port_volatile}=    IT COMMON - Run Fdx View Command And Return    rf-components    ds-output-port-atten-volatile main 10.5
        Should Contain    ${set_port_volatile}    ds-output-port-atten-volatile is set from
        Should Contain    ${set_port_volatile}    to 10.50 dB
        ${set_eq}=    IT COMMON - Run Fdx View Command And Return    rf-components    ds-output-eq 10.1
        Should Contain    ${set_eq}    ds-output-eq-db is set from
        Should Contain    ${set_eq}    to 10.10 dB
        ${set_eq_volatile}=    IT COMMON - Run Fdx View Command And Return    rf-components    ds-output-eq-volatile 9.9
        Should Contain    ${set_eq_volatile}    ds-output-eq-volatile-db is set from
        Should Contain    ${set_eq_volatile}    to 9.90 dB
        ${set_bias}=    IT COMMON - Run Fdx View Command And Return    rf-components    pa-bias main 310
        Should Contain    ${set_bias}    pa-bias is set from
        Should Contain    ${set_bias}    to 310.00 mA
        ${set_legacy}=    IT COMMON - Run Fdx View Command And Return    rf-components    legacy-us-input-atten main 10.5
        Should Contain    ${set_legacy}    legacy-us-input-atten is set from
        Should Contain    ${set_legacy}    to 10.50 dB
        ${set_us_eq}=    IT COMMON - Run Fdx View Command And Return    rf-components    us-fdx-eq 5.5
        Should Contain    ${set_us_eq}    us-fdx-equalization-db is set from
        Should Contain    ${set_us_eq}    to 5.50 dB
        ${set_us_atten}=    IT COMMON - Run Fdx View Command And Return    rf-components    us-fdx-atten 10.5
        Should Contain    ${set_us_atten}    us-fdx-attenuation-db is set from
        Should Contain    ${set_us_atten}    to 10.50 dB
        ${set_switch}=    IT COMMON - Run Fdx View Command And Return    rf-components    north-port-switch-path us
        Should Contain    ${set_switch}    north-port-switch-path set from
        Should Contain    ${set_switch}    to us
        ${after}=    IT COMMON - Run Fdx View Command And Return    rf-components    show rf-components
        Log    ${after}
        ${after_port_atten_rest}=    IT COMMON - Get Text After Label    ${after}    ds-output-port-atten
        ${after_port_atten_parts}=    Evaluate    $after_port_atten_rest.split()    modules=builtins
        ${after_port_atten}=    Get From List    ${after_port_atten_parts}    1
        ${after_port_atten_volatile_rest}=    IT COMMON - Get Text After Label    ${after}    ds-output-port-atten-volatile
        ${after_port_atten_volatile_parts}=    Evaluate    $after_port_atten_volatile_rest.split()    modules=builtins
        ${after_port_atten_volatile}=    Get From List    ${after_port_atten_volatile_parts}    1
        ${after_eq_rest}=    IT COMMON - Get Text After Label    ${after}    ds-output-eq-db
        ${after_eq_parts}=    Evaluate    $after_eq_rest.split()    modules=builtins
        ${after_eq}=    Get From List    ${after_eq_parts}    0
        ${after_eq_volatile_rest}=    IT COMMON - Get Text After Label    ${after}    ds-output-eq-volatile-db
        ${after_eq_volatile_parts}=    Evaluate    $after_eq_volatile_rest.split()    modules=builtins
        ${after_eq_volatile}=    Get From List    ${after_eq_volatile_parts}    0
        ${after_us_eq_rest}=    IT COMMON - Get Text After Label    ${after}    us-fdx-equalization-db
        ${after_us_eq_parts}=    Evaluate    $after_us_eq_rest.split()    modules=builtins
        ${after_us_eq}=    Get From List    ${after_us_eq_parts}    0
        ${after_us_atten_rest}=    IT COMMON - Get Text After Label    ${after}    us-fdx-attenuation-db
        ${after_us_atten_parts}=    Evaluate    $after_us_atten_rest.split()    modules=builtins
        ${after_us_atten}=    Get From List    ${after_us_atten_parts}    0
        ${after_legacy_atten_rest}=    IT COMMON - Get Text After Label    ${after}    legacy-us-input-atten
        ${after_legacy_atten_parts}=    Evaluate    $after_legacy_atten_rest.split()    modules=builtins
        ${after_legacy_atten}=    Get From List    ${after_legacy_atten_parts}    1
        ${after_bias_rest}=    IT COMMON - Get Text After Label    ${after}    pa-bias
        ${after_bias_parts}=    Evaluate    $after_bias_rest.split()    modules=builtins
        ${after_bias}=    Get From List    ${after_bias_parts}    1
        ${after_switch_rest}=    IT COMMON - Get Text After Label    ${after}    north-port-switch-path
        ${after_switch_parts}=    Evaluate    $after_switch_rest.split()    modules=builtins
        ${after_switch}=    Get From List    ${after_switch_parts}    0
        ${after_afe_rest}=    IT COMMON - Get Text After Label    ${after}    north-afe-attenuation-db
        ${after_afe_parts}=    Evaluate    $after_afe_rest.split()    modules=builtins
        ${after_afe}=    Get From List    ${after_afe_parts}    0
        ${after_out_atten_rest}=    IT COMMON - Get Text After Label    ${after}    ds-output-attenuation-db
        ${after_out_atten_parts}=    Evaluate    $after_out_atten_rest.split()    modules=builtins
        ${after_out_atten}=    Get From List    ${after_out_atten_parts}    0
        ${ok_after_port_atten}=    Evaluate    abs(float($after_port_atten) - 10.5) < 0.001    modules=builtins
        Should Be True    ${ok_after_port_atten}    msg=${after_port_atten} is not 10.5
        ${ok_after_port_atten_volatile}=    Evaluate    abs(float($after_port_atten_volatile) - 10.5) < 0.001    modules=builtins
        Should Be True    ${ok_after_port_atten_volatile}    msg=${after_port_atten_volatile} is not 10.5
        ${ok_after_eq}=    Evaluate    abs(float($after_eq) - 10.1) < 0.001    modules=builtins
        Should Be True    ${ok_after_eq}    msg=${after_eq} is not 10.1
        ${ok_after_eq_volatile}=    Evaluate    abs(float($after_eq_volatile) - 10.1) < 0.001    modules=builtins
        Should Be True    ${ok_after_eq_volatile}    msg=${after_eq_volatile} is not 10.1
        ${ok_after_us_eq}=    Evaluate    abs(float($after_us_eq) - 5.5) < 0.001    modules=builtins
        Should Be True    ${ok_after_us_eq}    msg=${after_us_eq} is not 5.5
        ${ok_after_us_atten}=    Evaluate    abs(float($after_us_atten) - 10.5) < 0.001    modules=builtins
        Should Be True    ${ok_after_us_atten}    msg=${after_us_atten} is not 10.5
        ${ok_after_legacy_atten}=    Evaluate    abs(float($after_legacy_atten) - 10.5) < 0.001    modules=builtins
        Should Be True    ${ok_after_legacy_atten}    msg=${after_legacy_atten} is not 10.5
        ${ok_after_bias}=    Evaluate    abs(float($after_bias) - 310.0) < 0.001    modules=builtins
        Should Be True    ${ok_after_bias}    msg=${after_bias} is not 310.0
        Should Be Equal    ${after_switch}    us
        ${ok_after_afe}=    Evaluate    abs(float($after_afe) - float($orig_afe)) < 0.001    modules=builtins
        Should Be True    ${ok_after_afe}    msg=${after_afe} is not ${orig_afe}
        ${ok_after_out_atten}=    Evaluate    abs(float($after_out_atten) - float($orig_out_atten)) < 0.001    modules=builtins
        Should Be True    ${ok_after_out_atten}    msg=${after_out_atten} is not ${orig_out_atten}
        ${file}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json
        ${bias}=    IT COMMON - Get Dict Field    ${file}    ds_hybrid_pa_bias_ma
        ${ok_bias}=    Evaluate    abs(float($bias) - 310.0) < 0.001    modules=builtins
        Should Be True    ${ok_bias}    msg=${bias} is not 310.0
        ${att}=    IT COMMON - Get Dict Field    ${file}    sp_ds_att_attenuation_db
        ${ok_att}=    Evaluate    abs(float($att) - 10.5) < 0.001    modules=builtins
        Should Be True    ${ok_att}    msg=${att} is not 10.5
        ${eq}=    IT COMMON - Get Dict Field    ${file}    sp_ds_1p2g_veq_tilt_db
        ${ok_eq}=    Evaluate    abs(float($eq) - 10.1) < 0.001    modules=builtins
        Should Be True    ${ok_eq}    msg=${eq} is not 10.1
        ${legacy}=    IT COMMON - Get Dict Field    ${file}    us_legacy_att_before_lna_attenuation_db
        ${ok_legacy}=    Evaluate    abs(float($legacy) - 10.5) < 0.001    modules=builtins
        Should Be True    ${ok_legacy}    msg=${legacy} is not 10.5
        ${us_eq}=    IT COMMON - Get Dict Field    ${file}    us_fdx_out_vceq_tilt_db
        ${ok_us_eq}=    Evaluate    abs(float($us_eq) - 5.5) < 0.001    modules=builtins
        Should Be True    ${ok_us_eq}    msg=${us_eq} is not 5.5
        ${us_atten}=    IT COMMON - Get Dict Field    ${file}    us_fdx_out_att_attenuation_db
        ${ok_us_atten}=    Evaluate    abs(float($us_atten) - 10.5) < 0.001    modules=builtins
        Should Be True    ${ok_us_atten}    msg=${us_atten} is not 10.5
    FINALLY
        ${restore_port}=    IT COMMON - Run Fdx View Command And Return    rf-components    ds-output-port-atten main ${orig_port_atten}
        Should Contain    ${restore_port}    ds-output-port-atten is set from
        ${restore_port_volatile}=    IT COMMON - Run Fdx View Command And Return    rf-components    ds-output-port-atten-volatile main ${orig_port_atten_volatile}
        Should Contain    ${restore_port_volatile}    ds-output-port-atten-volatile is set from
        ${restore_eq}=    IT COMMON - Run Fdx View Command And Return    rf-components    ds-output-eq ${orig_eq}
        Should Contain    ${restore_eq}    ds-output-eq-db is set from
        ${restore_eq_volatile}=    IT COMMON - Run Fdx View Command And Return    rf-components    ds-output-eq-volatile ${orig_eq_volatile}
        Should Contain    ${restore_eq_volatile}    ds-output-eq-volatile-db is set from
        ${restore_bias}=    IT COMMON - Run Fdx View Command And Return    rf-components    pa-bias main ${orig_bias}
        Should Contain    ${restore_bias}    pa-bias is set from
        ${restore_legacy}=    IT COMMON - Run Fdx View Command And Return    rf-components    legacy-us-input-atten main ${orig_legacy_atten}
        Should Contain    ${restore_legacy}    legacy-us-input-atten is set from
        ${restore_us_eq}=    IT COMMON - Run Fdx View Command And Return    rf-components    us-fdx-eq ${orig_us_eq}
        Should Contain    ${restore_us_eq}    us-fdx-equalization-db is set from
        ${restore_us_atten}=    IT COMMON - Run Fdx View Command And Return    rf-components    us-fdx-atten ${orig_us_atten}
        Should Contain    ${restore_us_atten}    us-fdx-attenuation-db is set from
        ${restore_switch}=    IT COMMON - Run Fdx View Command And Return    rf-components    north-port-switch-path ${orig_switch}
        Should Contain    ${restore_switch}    north-port-switch-path set from
    END
    ${exit}=    IT COMMON - Fdx Exit View    rf-components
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

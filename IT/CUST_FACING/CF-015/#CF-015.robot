*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Show and set the rf-components through the clish
Documentation    CUST_FACING | Comcast CLI
...              Show all the rf-components through the clish and set the ones that the clish supports (User Guide 3.6). The firmware of this image refuses two of the sets (north-afe-atten and ds-output-atten), so the case that sets them is red on this image: the template expects every set to succeed. The values of the RF board are put back at the end of the cases that set them.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-015-1]Show the rf-components
    [Documentation]
    ...              Step 1. Enter the rf-components view
    ...              Step 2. Show the rf-components
    ...              Step 3. Check that every component of the RF board is listed
    ...              Step 4. Leave the view
    ...              Step 5. Read the PA currents of the RF board
    ...              Step 6. Read the attenuations of the RF board
    ...              Step 7. Read the tilts of the RF board
    ...              Step 8. Read the values of the two components
    ...              Step 9. Set the north-afe-atten and the ds-output-atten of the template
    ...              Step 10. The answer of both sets has to show that the value was set, the template expects every set to succeed
    ...              The firmware of this image answers Failed to get the active configuration of ..., so this case is red here
    ...              Step 11. Put the two values back and check that they are the ones of before
    ...              Step 12. Leave the view
    ...              Step 13. Read the values of the nine components
    ...              Step 14. Set every one of the nine components of the template
    ...              Step 15. Read the rf-components back and check the values
    ...              Step 16. Reboot the DUT and check the values in rfboard_data.json: the firmware writes the file late, it carries the values that were set only after a reboot
    ...              Step 17. Put the values of the RF board back
    ...              The show prints the attenuation values with two decimals (2.00), but the attenuation PTYPEs accept one decimal digit only, so the values are converted (2.0) before they are put back.
    ...              Step 18. Leave the view
    [Tags]    CLI    WRITE    FILE
    VAR    ${sc_log}    ${case_name}-1_show.log    scope=TEST

    # Step 1. Enter the rf-components view
    ${enter}=    IT COMMON - Clish Enter View    rf-components    rf-components

    # Step 2. Show the rf-components
    ${show}=    IT COMMON - Run Clish View Command And Return    rf-components    show rf-components
    Log    ${show}

    # Step 3. Check that every component of the RF board is listed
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

    # Step 4. Leave the view
    ${exit}=    IT COMMON - Clish Exit View    rf-components

    # Step 5. Read the PA currents of the RF board
    ${pa}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current 0
    Log    ${pa}
    Should Contain    ${pa}    DS_HYBRID_PA_BIAS
    Should Contain    ${pa}    DS_DRIVER_BIAS
    Should Contain    ${pa}    US_FINAL_PA_BIAS

    # Step 6. Read the attenuations of the RF board
    ${atten}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
    Log    ${atten}
    Should Contain    ${atten}    NP_DS_ATT_BEFORE_LNA
    Should Contain    ${atten}    NP_DS_ATT_BETWEEN_LNAS
    Should Contain    ${atten}    SP_DS_ATT
    Should Contain    ${atten}    US_LEGACY_ATT_BEFORE_LNA
    Should Contain    ${atten}    US_FDX_OUT_ATT

    # Step 7. Read the tilts of the RF board
    ${tilt}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 0
    Log    ${tilt}
    Should Contain    ${tilt}    SP_DS_1.2G_VEQ
    Should Contain    ${tilt}    US_FDX_OUT_VCEQ
    Should Contain    ${tilt}    NP_DS_VCEQ

    # Step 8. Read the values of the two components
    ${enter}=    IT COMMON - Clish Enter View    rf-components    rf-components
    ${show}=    IT COMMON - Run Clish View Command And Return    rf-components    show rf-components
    Log    ${show}
    ${orig_afe_rest}=    IT COMMON - Get Text After Label    ${show}    north-afe-attenuation-db
    ${orig_afe_parts}=    Evaluate    $orig_afe_rest.split()    modules=builtins
    ${orig_afe}=    Get From List    ${orig_afe_parts}    0
    ${orig_out_atten_rest}=    IT COMMON - Get Text After Label    ${show}    ds-output-attenuation-db
    ${orig_out_atten_parts}=    Evaluate    $orig_out_atten_rest.split()    modules=builtins
    ${orig_out_atten}=    Get From List    ${orig_out_atten_parts}    0
    TRY

        # Step 9. Set the north-afe-atten and the ds-output-atten of the template
        ${set_afe}=    IT COMMON - Run Clish View Command And Return    rf-components    north-afe-atten 10.5
        Log    ${set_afe}
        ${set_out}=    IT COMMON - Run Clish View Command And Return    rf-components    ds-output-atten 10.5
        Log    ${set_out}

        # Step 10. The answer of both sets has to show that the value was set, the template expects every set to succeed The firmware of this image answers Failed to get the active configuration of ..., so this case is red here
        Should Not Contain    ${set_afe}    Failed to get the active configuration of north-afe-attenuation-db    msg=The template expects the set of the north-afe-atten to succeed.
        Should Not Contain    ${set_out}    Failed to get the active configuration of ds-output-attenuation-db    msg=The template expects the set of the ds-output-atten to succeed.
    FINALLY

        # Step 11. Put the two values back and check that they are the ones of before
        ${restore_afe}=    IT COMMON - Run Clish View Command And Return    rf-components    north-afe-atten ${orig_afe}
        Log    ${restore_afe}
        ${restore_out}=    IT COMMON - Run Clish View Command And Return    rf-components    ds-output-atten ${orig_out_atten}
        Log    ${restore_out}
        ${restored}=    IT COMMON - Run Clish View Command And Return    rf-components    show rf-components
        Log    ${restored}
        ${restored_afe_rest}=    IT COMMON - Get Text After Label    ${restored}    north-afe-attenuation-db
        ${restored_afe_parts}=    Evaluate    $restored_afe_rest.split()    modules=builtins
        ${restored_afe}=    Get From List    ${restored_afe_parts}    0
        ${restored_out_atten_rest}=    IT COMMON - Get Text After Label    ${restored}    ds-output-attenuation-db
        ${restored_out_atten_parts}=    Evaluate    $restored_out_atten_rest.split()    modules=builtins
        ${restored_out_atten}=    Get From List    ${restored_out_atten_parts}    0
        ${ok_restored_afe}=    Evaluate    abs(float($restored_afe) - float($orig_afe)) < 0.001    modules=builtins
        Should Be True    ${ok_restored_afe}    msg=${restored_afe} is not ${orig_afe}
        ${ok_restored_out_atten}=    Evaluate    abs(float($restored_out_atten) - float($orig_out_atten)) < 0.001    modules=builtins
        Should Be True    ${ok_restored_out_atten}    msg=${restored_out_atten} is not ${orig_out_atten}
    END

    # Step 12. Leave the view
    ${exit}=    IT COMMON - Clish Exit View    rf-components

    # Step 13. Read the values of the nine components
    ${enter}=    IT COMMON - Clish Enter View    rf-components    rf-components
    ${show}=    IT COMMON - Run Clish View Command And Return    rf-components    show rf-components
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
    TRY

        # Step 14. Set every one of the nine components of the template
        ${set_port}=    IT COMMON - Run Clish View Command And Return    rf-components    ds-output-port-atten main 10.5
        Should Contain    ${set_port}    ds-output-port-atten is set from
        Should Contain    ${set_port}    to 10.50 dB
        ${set_port_volatile}=    IT COMMON - Run Clish View Command And Return    rf-components    ds-output-port-atten-volatile main 10.5
        Should Contain    ${set_port_volatile}    ds-output-port-atten-volatile is set from
        Should Contain    ${set_port_volatile}    to 10.50 dB
        ${set_eq}=    IT COMMON - Run Clish View Command And Return    rf-components    ds-output-eq 10.1
        Should Contain    ${set_eq}    ds-output-eq-db is set from
        Should Contain    ${set_eq}    to 10.10 dB
        ${set_eq_volatile}=    IT COMMON - Run Clish View Command And Return    rf-components    ds-output-eq-volatile 9.9
        Should Contain    ${set_eq_volatile}    ds-output-eq-volatile-db is set from
        Should Contain    ${set_eq_volatile}    to 9.90 dB
        ${set_bias}=    IT COMMON - Run Clish View Command And Return    rf-components    pa-bias main 310
        Should Contain    ${set_bias}    pa-bias is set from
        Should Contain    ${set_bias}    to 310.00 mA
        ${set_legacy}=    IT COMMON - Run Clish View Command And Return    rf-components    legacy-us-input-atten main 10.5
        Should Contain    ${set_legacy}    legacy-us-input-atten is set from
        Should Contain    ${set_legacy}    to 10.50 dB
        ${set_us_eq}=    IT COMMON - Run Clish View Command And Return    rf-components    us-fdx-eq 5.5
        Should Contain    ${set_us_eq}    us-fdx-equalization-db is set from
        Should Contain    ${set_us_eq}    to 5.50 dB
        ${set_us_atten}=    IT COMMON - Run Clish View Command And Return    rf-components    us-fdx-atten 10.5
        Should Contain    ${set_us_atten}    us-fdx-attenuation-db is set from
        Should Contain    ${set_us_atten}    to 10.50 dB
        ${set_switch}=    IT COMMON - Run Clish View Command And Return    rf-components    north-port-switch-path us
        Should Contain    ${set_switch}    north-port-switch-path set from
        Should Contain    ${set_switch}    to us

        # Step 15. Read the rf-components back and check the values
        ${after}=    IT COMMON - Run Clish View Command And Return    rf-components    show rf-components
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

        # Step 16. Reboot the DUT and check the values in rfboard_data.json: the firmware writes the file late, it carries the values that were set only after a reboot
        ${exit}=    IT COMMON - Clish Exit View    rf-components
        ${rebooted}=    IT COMMON - Reboot The Dut And Wait For It    timeout=1200    interval=10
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

        # Step 17. Put the values of the RF board back The show prints the attenuation values with two decimals (2.00), but the attenuation PTYPEs accept one decimal digit only, so the values are converted (2.0) before they are put back.
        ${back}=    IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10
        ${enter}=    IT COMMON - Clish Enter View    rf-components    rf-components
        ${port_atten_clish}=    Evaluate    str(float(${orig_port_atten}))    modules=builtins
        ${port_atten_volatile_clish}=    Evaluate    str(float(${orig_port_atten_volatile}))    modules=builtins
        ${legacy_atten_clish}=    Evaluate    str(float(${orig_legacy_atten}))    modules=builtins
        ${us_atten_clish}=    Evaluate    str(float(${orig_us_atten}))    modules=builtins
        ${restore_port}=    IT COMMON - Run Clish View Command And Return    rf-components    ds-output-port-atten main ${port_atten_clish}
        IF    'ds-output-port-atten is set from' not in $restore_port
            Log    The clish did not put ds-output-port-atten main ${port_atten_clish} back: ${restore_port}
        END
        ${restore_port_volatile}=    IT COMMON - Run Clish View Command And Return    rf-components    ds-output-port-atten-volatile main ${port_atten_volatile_clish}
        IF    'ds-output-port-atten-volatile is set from' not in $restore_port_volatile
            Log    The clish did not put ds-output-port-atten-volatile main ${port_atten_volatile_clish} back: ${restore_port_volatile}
        END
        ${restore_eq}=    IT COMMON - Run Clish View Command And Return    rf-components    ds-output-eq ${orig_eq}
        IF    'ds-output-eq-db is set from' not in $restore_eq
            Log    The clish did not put ds-output-eq ${orig_eq} back: ${restore_eq}
        END
        ${restore_eq_volatile}=    IT COMMON - Run Clish View Command And Return    rf-components    ds-output-eq-volatile ${orig_eq_volatile}
        IF    'ds-output-eq-volatile-db is set from' not in $restore_eq_volatile
            Log    The clish did not put ds-output-eq-volatile ${orig_eq_volatile} back: ${restore_eq_volatile}
        END
        ${restore_bias}=    IT COMMON - Run Clish View Command And Return    rf-components    pa-bias main ${orig_bias}
        IF    'pa-bias is set from' not in $restore_bias
            Log    The clish did not put pa-bias main ${orig_bias} back: ${restore_bias}
        END
        ${restore_legacy}=    IT COMMON - Run Clish View Command And Return    rf-components    legacy-us-input-atten main ${legacy_atten_clish}
        IF    'legacy-us-input-atten is set from' not in $restore_legacy
            Log    The clish did not put legacy-us-input-atten main ${legacy_atten_clish} back: ${restore_legacy}
        END
        ${restore_us_eq}=    IT COMMON - Run Clish View Command And Return    rf-components    us-fdx-eq ${orig_us_eq}
        IF    'us-fdx-equalization-db is set from' not in $restore_us_eq
            Log    The clish did not put us-fdx-eq ${orig_us_eq} back: ${restore_us_eq}
        END
        ${restore_us_atten}=    IT COMMON - Run Clish View Command And Return    rf-components    us-fdx-atten ${us_atten_clish}
        IF    'us-fdx-attenuation-db is set from' not in $restore_us_atten
            Log    The clish did not put us-fdx-atten ${us_atten_clish} back: ${restore_us_atten}
        END
        ${restore_switch}=    IT COMMON - Run Clish View Command And Return    rf-components    north-port-switch-path ${orig_switch}
        IF    'north-port-switch-path set from' not in $restore_switch
            Log    The clish did not put north-port-switch-path ${orig_switch} back: ${restore_switch}
        END
        ${show}=    IT COMMON - Run Clish View Command And Return    rf-components    show rf-components
        ${lines}=    Evaluate    $show.splitlines()    modules=builtins
        ${not_back}=    Create List
        FOR    ${label}    ${original}    IN
        ...    ds-output-port-atten    ${orig_port_atten}
        ...    ds-output-port-atten-volatile    ${orig_port_atten_volatile}
        ...    ds-output-eq-db    ${orig_eq}
        ...    ds-output-eq-volatile-db    ${orig_eq_volatile}
        ...    us-fdx-equalization-db    ${orig_us_eq}
        ...    us-fdx-attenuation-db    ${orig_us_atten}
        ...    legacy-us-input-atten    ${orig_legacy_atten}
        ...    pa-bias    ${orig_bias}
            ${line}=    Evaluate    next((l.strip() for l in $lines if l.strip().split() and l.strip().split()[0] == '${label}'), '')    modules=builtins
            ${numbers}=    Evaluate    [float(t) for t in $line.replace('=', ' ').split() if t.replace('.', '', 1).replace('-', '', 1).isdigit()]    modules=builtins
            ${is_back}=    Evaluate    $line != '' and any(abs(n - float('${original}')) < 0.001 for n in $numbers)    modules=builtins
            IF    not $is_back
                ${not_back}=    Append To List    ${not_back}    ${label} (was ${original}, the DUT shows: ${line})
            END
        END
        ${switch_line}=    Evaluate    next((l.strip() for l in $lines if l.strip().split() and l.strip().split()[0] == 'north-port-switch-path'), '')    modules=builtins
        ${switch_back}=    Evaluate    $switch_line != '' and $orig_switch in $switch_line.split()    modules=builtins
        IF    not $switch_back
            ${not_back}=    Append To List    ${not_back}    north-port-switch-path (was ${orig_switch}, the DUT shows: ${switch_line})
        END

        # Step 18. Leave the view
        ${exit}=    IT COMMON - Clish Exit View    rf-components
        ${gnmi_fixed}=    Create List
        TRY
            ${us_atten_now}=    IT COMMON - Gnmi Get And Return    /rf-components/us-fdx-attenuation-db
            ${us_atten_value}=    IT COMMON - Gnmi Get Leaf Value    ${us_atten_now}    /rf-components/us-fdx-attenuation-db
            ${us_atten_back}=    Evaluate    abs(float($us_atten_value) - float($orig_us_atten)) < 0.001    modules=builtins
            IF    not $us_atten_back
                Log    The clish did not write ${orig_us_atten} back to us-fdx-attenuation-db (it reads ${us_atten_value}), the exact value is written back over gNMI
                ${us_atten_update}=    Catenate    SEPARATOR=    /rf-components/us-fdx-attenuation-db:::float:::    ${orig_us_atten}
                ${us_atten_set}=    IT COMMON - Gnmi Set And Return    ${{[$us_atten_update]}}    timeout=180
                ${us_atten_waited}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/us-fdx-attenuation-db    ${{[float($orig_us_atten), str(float($orig_us_atten))]}}    timeout=60
                Log    /rf-components/us-fdx-attenuation-db is back at ${us_atten_waited}
                ${gnmi_fixed}=    Append To List    ${gnmi_fixed}    us-fdx-attenuation-db
            END
        EXCEPT    AS    ${reason}
            Log    The value of us-fdx-attenuation-db could not be put back over gNMI: ${reason}
        END
        TRY
            ${port_now}=    IT COMMON - Gnmi Get And Return    /rf-components/ds-output-port-atten[port=AMP_PORT_MAIN]/attenuation-db
            ${port_value}=    IT COMMON - Gnmi Get Leaf Value    ${port_now}    /rf-components/ds-output-port-atten[port=AMP_PORT_MAIN]/attenuation-db
            ${port_back}=    Evaluate    abs(float($port_value) - float($orig_port_atten)) < 0.001    modules=builtins
            IF    not $port_back
                Log    The clish did not write ${orig_port_atten} back to ds-output-port-atten (it reads ${port_value}), the exact value is written back over gNMI
                ${port_update}=    Catenate    SEPARATOR=    /rf-components/ds-output-port-atten[port=AMP_PORT_MAIN]/attenuation-db:::float:::    ${orig_port_atten}
                ${port_set}=    IT COMMON - Gnmi Set And Return    ${{[$port_update]}}    timeout=180
                ${port_waited}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/ds-output-port-atten[port=AMP_PORT_MAIN]/attenuation-db    ${{[float($orig_port_atten), str(float($orig_port_atten))]}}    timeout=60
                Log    /rf-components/ds-output-port-atten[port=AMP_PORT_MAIN]/attenuation-db is back at ${port_waited}
                ${gnmi_fixed}=    Append To List    ${gnmi_fixed}    ds-output-port-atten
            END
        EXCEPT    AS    ${reason}
            Log    The value of ds-output-port-atten could not be put back over gNMI: ${reason}
        END
        TRY
            ${legacy_now}=    IT COMMON - Gnmi Get And Return    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db
            ${legacy_value}=    IT COMMON - Gnmi Get Leaf Value    ${legacy_now}    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db
            ${legacy_back}=    Evaluate    abs(float($legacy_value) - float($orig_legacy_atten)) < 0.001    modules=builtins
            IF    not $legacy_back
                Log    The clish did not write ${orig_legacy_atten} back to legacy-us-input-atten (it reads ${legacy_value}), the exact value is written back over gNMI
                ${legacy_update}=    Catenate    SEPARATOR=    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db:::float:::    ${orig_legacy_atten}
                ${legacy_set}=    IT COMMON - Gnmi Set And Return    ${{[$legacy_update]}}    timeout=180
                ${legacy_waited}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db    ${{[float($orig_legacy_atten), str(float($orig_legacy_atten))]}}    timeout=60
                Log    /rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db is back at ${legacy_waited}
                ${gnmi_fixed}=    Append To List    ${gnmi_fixed}    legacy-us-input-atten
            END
        EXCEPT    AS    ${reason}
            Log    The value of legacy-us-input-atten could not be put back over gNMI: ${reason}
        END
        ${path_back}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
        ${still_not_back}=    Evaluate    [item for item in $not_back if item.split(' ')[0] not in $gnmi_fixed]    modules=builtins
        Should Be Empty    ${still_not_back}    msg=These rf-components of the DUT could not be put back: ${still_not_back}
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

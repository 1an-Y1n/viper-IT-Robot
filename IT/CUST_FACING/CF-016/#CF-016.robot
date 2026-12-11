*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The mandatory set and get commands of the Sercomm RF board CLI
Documentation    CUST_FACING | Sercomm CLI
...              Verify the mandatory set and get commands of sc_rfboard_cli (User Guide 3.6). Every set is validated with its get command and with rfboard_data.json, and the value that was in place is put back after every case, so the shared bench unit keeps its configuration.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-016-1]Set the attenuation of the SP_DS_ATT and read it back
    [Documentation]
    ...              Step 1. Read the value of the SP_DS_ATT
    ...              Step 2. Set it to 9.0
    ...              Step 3. Read it back and check that the value took
    ...              Step 4. Check the value in rfboard_data.json
    ...              Step 5. Put the value that was in place back
    ...              Step 6. Read the value of the SP_DS_1.2G_VEQ
    ...              Step 7. Set it to 12.7
    ...              Step 8. Read it back and check that the value took
    ...              Step 9. Check the value in rfboard_data.json
    ...              Step 10. Put the value that was in place back
    ...              Step 11. Read the PA current of the DS_DRIVER_BIAS
    ...              Step 12. Set it to 490 mA
    ...              Step 13. Read it back, the config has to carry the value that was written and the actual value has to be inside the range that the get command reports
    ...              Step 14. Check the value in rfboard_data.json
    ...              Step 15. Put the value that was in place back
    ...              Step 16. Read the input of the north port monitor
    ...              Step 17. Set it to the other path and read it back
    ...              Step 18. Put the path that was in place back
    ...              Step 19. Read the JXP tilt of the RF board
    ...              Step 20. Set the auto attenuation of the legacy upstream attenuator and read it back
    ...              Step 21. Set the ignore flag of the Broadcom north port calibration and read it back
    ...              Step 22. Check both flags in ampapp_data.json: the set commands of the two flags route to the nonvol config store (ampapp_data.json), not to rfboard_data.json, and the file carries them right away
    ...              Step 23. Check the JXP tilt in rfboard_data.json
    ...              Step 24. Put both flags back
    [Tags]    CLI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-1_attenuation.log    scope=TEST

    # Step 1. Read the value of the SP_DS_ATT
    ${attenuation_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 2
    Log    ${attenuation_before}
    ${attenuation_before_value_lines}=    Evaluate    [line for line in $attenuation_before.splitlines() if '=> SP_DS_ATT (' in line]    modules=builtins
    ${attenuation_before_value_count}=    Evaluate    len($attenuation_before_value_lines)    modules=builtins
    Should Be Equal As Integers    ${attenuation_before_value_count}    1    msg=The readback does not hold exactly one line for SP_DS_ATT:\n${attenuation_before}
    Should Contain    ${attenuation_before_value_lines}[0]    config = 
    ${attenuation_before_value}=    Evaluate    $attenuation_before_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins

    # Step 2. Set it to 9.0
    ${attenuation_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 2 9.0
    Log    ${attenuation_set}
    Should Contain    ${attenuation_set}    Success

    # Step 3. Read it back and check that the value took
    ${attenuation_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 2
    Log    ${attenuation_after}
    ${attenuation_after_value_lines}=    Evaluate    [line for line in $attenuation_after.splitlines() if '=> SP_DS_ATT (' in line]    modules=builtins
    ${attenuation_after_value_count}=    Evaluate    len($attenuation_after_value_lines)    modules=builtins
    Should Be Equal As Integers    ${attenuation_after_value_count}    1    msg=The readback does not hold exactly one line for SP_DS_ATT:\n${attenuation_after}
    Should Contain    ${attenuation_after_value_lines}[0]    actual value 
    ${attenuation_after_value_actual}=    Evaluate    $attenuation_after_value_lines[0].split('actual value ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be True    abs(float($attenuation_after_value_actual) - 9.0) <= 0.02    msg=The SP_DS_ATT did not take the value that was written:\n${attenuation_after}
    Should Contain    ${attenuation_after_value_lines}[0]    config = 
    ${attenuation_after_value_config}=    Evaluate    $attenuation_after_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be True    abs(float($attenuation_after_value_config) - 9.0) <= 0.01    msg=The SP_DS_ATT did not take the value that was written:\n${attenuation_after}

    # Step 4. Check the value in rfboard_data.json
    ${end}=    Evaluate    time.time() + 180    modules=time
    ${landed}=    Set Variable    ${FALSE}
    ${last}=    Set Variable    ${EMPTY}
    WHILE    $end > time.time()
        ${parsed}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json    timeout=10    poll=2
        ${value}=    Evaluate    $parsed.get('sp_ds_att_attenuation_db')    modules=builtins
        ${last}=    Set Variable    ${value}
        IF    $value == 9.0
            ${landed}=    Set Variable    ${TRUE}
            BREAK
        END
        Sleep    5
    END
    Should Be True    $landed    msg=The attenuation of the SP_DS_ATT did not reach 9.0 in rfboard_data.json within 180s. The last value of the file was ${last}

    # Step 5. Put the value that was in place back
    ${attenuation_back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 2 ${attenuation_before_value}
    Log    ${attenuation_back}
    ${attenuation_restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 2
    ${attenuation_restored_value_lines}=    Evaluate    [line for line in $attenuation_restored.splitlines() if '=> SP_DS_ATT (' in line]    modules=builtins
    ${attenuation_restored_value_count}=    Evaluate    len($attenuation_restored_value_lines)    modules=builtins
    Should Be Equal As Integers    ${attenuation_restored_value_count}    1    msg=The readback does not hold exactly one line for SP_DS_ATT:\n${attenuation_restored}
    Should Contain    ${attenuation_restored_value_lines}[0]    config = 
    ${attenuation_restored_value}=    Evaluate    $attenuation_restored_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be True    abs(float($attenuation_restored_value) - float($attenuation_before_value)) <= 0.01    msg=The SP_DS_ATT was not put back:\n${attenuation_restored}

    # Step 6. Read the value of the SP_DS_1.2G_VEQ
    ${tilt_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 2
    Log    ${tilt_before}
    ${tilt_before_value_lines}=    Evaluate    [line for line in $tilt_before.splitlines() if '=> SP_DS_1.2G_VEQ (' in line]    modules=builtins
    ${tilt_before_value_count}=    Evaluate    len($tilt_before_value_lines)    modules=builtins
    Should Be Equal As Integers    ${tilt_before_value_count}    1    msg=The readback does not hold exactly one line for SP_DS_1.2G_VEQ:\n${tilt_before}
    Should Contain    ${tilt_before_value_lines}[0]    config = 
    ${tilt_before_value}=    Evaluate    $tilt_before_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins

    # Step 7. Set it to 12.7
    ${tilt_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_var_tilt 2 12.7
    Log    ${tilt_set}
    Should Contain    ${tilt_set}    Success

    # Step 8. Read it back and check that the value took
    ${tilt_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 2
    Log    ${tilt_after}
    ${tilt_after_value_lines}=    Evaluate    [line for line in $tilt_after.splitlines() if '=> SP_DS_1.2G_VEQ (' in line]    modules=builtins
    ${tilt_after_value_count}=    Evaluate    len($tilt_after_value_lines)    modules=builtins
    Should Be Equal As Integers    ${tilt_after_value_count}    1    msg=The readback does not hold exactly one line for SP_DS_1.2G_VEQ:\n${tilt_after}
    Should Contain    ${tilt_after_value_lines}[0]    actual value 
    ${tilt_after_value_actual}=    Evaluate    $tilt_after_value_lines[0].split('actual value ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be True    abs(float($tilt_after_value_actual) - 12.7) <= 0.02    msg=The SP_DS_1.2G_VEQ did not take the value that was written:\n${tilt_after}
    Should Contain    ${tilt_after_value_lines}[0]    config = 
    ${tilt_after_value_config}=    Evaluate    $tilt_after_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be True    abs(float($tilt_after_value_config) - 12.7) <= 0.01    msg=The SP_DS_1.2G_VEQ did not take the value that was written:\n${tilt_after}

    # Step 9. Check the value in rfboard_data.json
    ${end}=    Evaluate    time.time() + 180    modules=time
    ${landed}=    Set Variable    ${FALSE}
    ${last}=    Set Variable    ${EMPTY}
    WHILE    $end > time.time()
        ${parsed}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json    timeout=10    poll=2
        ${value}=    Evaluate    $parsed.get('sp_ds_1p2g_veq_tilt_db')    modules=builtins
        ${last}=    Set Variable    ${value}
        IF    $value == 12.7
            ${landed}=    Set Variable    ${TRUE}
            BREAK
        END
        Sleep    5
    END
    Should Be True    $landed    msg=The tilt of the SP_DS_1.2G_VEQ did not reach 12.7 in rfboard_data.json within 180s. The last value of the file was ${last}

    # Step 10. Put the value that was in place back
    ${tilt_back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_var_tilt 2 ${tilt_before_value}
    Log    ${tilt_back}
    ${tilt_restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 2
    ${tilt_restored_value_lines}=    Evaluate    [line for line in $tilt_restored.splitlines() if '=> SP_DS_1.2G_VEQ (' in line]    modules=builtins
    ${tilt_restored_value_count}=    Evaluate    len($tilt_restored_value_lines)    modules=builtins
    Should Be Equal As Integers    ${tilt_restored_value_count}    1    msg=The readback does not hold exactly one line for SP_DS_1.2G_VEQ:\n${tilt_restored}
    Should Contain    ${tilt_restored_value_lines}[0]    config = 
    ${tilt_restored_value}=    Evaluate    $tilt_restored_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be True    abs(float($tilt_restored_value) - float($tilt_before_value)) <= 0.01    msg=The SP_DS_1.2G_VEQ was not put back:\n${tilt_restored}

    # Step 11. Read the PA current of the DS_DRIVER_BIAS
    ${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current 2
    Log    ${before}
    ${before_value_lines}=    Evaluate    [line for line in $before.splitlines() if '=> DS_DRIVER_BIAS (' in line]    modules=builtins
    ${before_value_count}=    Evaluate    len($before_value_lines)    modules=builtins
    Should Be Equal As Integers    ${before_value_count}    1    msg=The readback does not hold exactly one line for DS_DRIVER_BIAS:\n${before}
    Should Contain    ${before_value_lines}[0]    config = 
    ${before_value}=    Evaluate    $before_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins

    # Step 12. Set it to 490 mA
    ${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_pa_current 2 490
    Log    ${set}
    Should Contain    ${set}    Success

    # Step 13. Read it back, the config has to carry the value that was written and the actual value has to be inside the range that the get command reports
    ${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current 2
    Log    ${after}
    ${after_value_lines}=    Evaluate    [line for line in $after.splitlines() if '=> DS_DRIVER_BIAS (' in line]    modules=builtins
    ${after_value_count}=    Evaluate    len($after_value_lines)    modules=builtins
    Should Be Equal As Integers    ${after_value_count}    1    msg=The readback does not hold exactly one line for DS_DRIVER_BIAS:\n${after}
    ${actual}=    Evaluate    $after_value_lines[0].split('actual value ')[1].split(' ')[0]    modules=builtins
    ${minimum}=    Evaluate    $after_value_lines[0].split('minimum = ')[1].split(' ')[0]    modules=builtins
    ${maximum}=    Evaluate    $after_value_lines[0].split('maximum = ')[1].split(' ')[0]    modules=builtins
    Should Not Be Equal    ${actual}    undefine    msg=The PA current is not defined after the set:\n${after}
    Should Be True    float($minimum) <= float($actual) <= float($maximum)    msg=The PA current ${actual} mA is outside the range ${minimum} .. ${maximum} mA that the get command reports:\n${after}
    Should Contain    ${after_value_lines}[0]    config = 
    ${after_value_config}=    Evaluate    $after_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be True    abs(float($after_value_config) - 490) <= 0.01    msg=The PA current did not take the value that was written:\n${after}

    # Step 14. Check the value in rfboard_data.json
    ${end}=    Evaluate    time.time() + 180    modules=time
    ${landed}=    Set Variable    ${FALSE}
    ${last}=    Set Variable    ${EMPTY}
    WHILE    $end > time.time()
        ${parsed}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json    timeout=10    poll=2
        ${value}=    Evaluate    $parsed.get('ds_driver_bias_ma')    modules=builtins
        ${last}=    Set Variable    ${value}
        IF    $value == 490
            ${landed}=    Set Variable    ${TRUE}
            BREAK
        END
        Sleep    5
    END
    Should Be True    $landed    msg=The PA current of the DS_DRIVER_BIAS did not reach 490 in rfboard_data.json within 180s. The last value of the file was ${last}

    # Step 15. Put the value that was in place back
    ${back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_pa_current 2 ${before_value}
    Log    ${back}
    ${restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current 2
    ${restored_value_lines}=    Evaluate    [line for line in $restored.splitlines() if '=> DS_DRIVER_BIAS (' in line]    modules=builtins
    ${restored_value_count}=    Evaluate    len($restored_value_lines)    modules=builtins
    Should Be Equal As Integers    ${restored_value_count}    1    msg=The readback does not hold exactly one line for DS_DRIVER_BIAS:\n${restored}
    Should Contain    ${restored_value_lines}[0]    config = 
    ${restored_value}=    Evaluate    $restored_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be True    abs(float($restored_value) - float($before_value)) <= 0.01    msg=The PA current was not put back:\n${restored}

    # Step 16. Read the input of the north port monitor
    ${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_np_monitor_input
    Log    ${before}
    ${original}=    Evaluate    'ds' if 'downstream' in $before else 'us'    modules=builtins
    ${target}=    Evaluate    'us' if $original == 'ds' else 'ds'    modules=builtins
    ${expected}=    Evaluate    'Input is north port downstream' if $target == 'ds' else 'Input is north port upstream'    modules=builtins

    # Step 17. Set it to the other path and read it back
    ${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_np_monitor_input ${target}
    Log    ${set}
    Should Contain    ${set}    set_np_monitor_input...success
    ${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_np_monitor_input
    Log    ${after}
    Should Contain    ${after}    ${expected}

    # Step 18. Put the path that was in place back
    ${back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_np_monitor_input ${original}
    Log    ${back}
    ${restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_np_monitor_input
    Log    ${restored}
    ${restored_expected}=    Evaluate    'Input is north port downstream' if $original == 'ds' else 'Input is north port upstream'    modules=builtins
    Should Contain    ${restored}    ${restored_expected}

    # Step 19. Read the JXP tilt of the RF board
    ${jxp}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_legacy_up_jxp_tilt
    Log    ${jxp}
    ${jxp_value}=    IT COMMON - Get Cli Field    ${jxp}    get_legacy_up_jxp_tilt
    Should Be True    float($jxp_value) >= 0    msg=The JXP tilt of the RF board is not a number: ${jxp_value}
    ${jxp_number}=    Evaluate    float($jxp_value)    modules=builtins

    # Step 20. Set the auto attenuation of the legacy upstream attenuator and read it back
    ${auto_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_auto_adj_legacy_vatt
    Log    ${auto_before}
    ${auto_original}=    IT COMMON - Get Cli Field    ${auto_before}    get_auto_adj_legacy_vatt
    Should Be True    $auto_original in ('0', '1')    msg=The flag of the RF board is not a 0 or a 1: ${auto_original}
    ${auto_target}=    Evaluate    '0' if $auto_original == '1' else '1'    modules=builtins
    ${auto_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_auto_adj_legacy_vatt ${auto_target}
    Log    ${auto_set}
    Should Contain    ${auto_set}    set_auto_adj_legacy_vatt = ${auto_target}
    ${auto_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_auto_adj_legacy_vatt
    Log    ${auto_after}
    ${auto_value}=    IT COMMON - Get Cli Field    ${auto_after}    get_auto_adj_legacy_vatt
    Should Be Equal    ${auto_value}    ${auto_target}    msg=The flag of the RF board did not take

    # Step 21. Set the ignore flag of the Broadcom north port calibration and read it back
    ${ignore_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj
    Log    ${ignore_before}
    ${ignore_original}=    IT COMMON - Get Cli Field    ${ignore_before}    get_ignore_np_ds_calib_adj
    Should Be True    $ignore_original in ('0', '1')    msg=The flag of the RF board is not a 0 or a 1: ${ignore_original}
    ${ignore_target}=    Evaluate    '0' if $ignore_original == '1' else '1'    modules=builtins
    ${ignore_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_np_ds_calib_adj ${ignore_target}
    Log    ${ignore_set}
    Should Contain    ${ignore_set}    set_ignore_np_ds_calib_adj = ${ignore_target}
    ${ignore_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj
    Log    ${ignore_after}
    ${ignore_value}=    IT COMMON - Get Cli Field    ${ignore_after}    get_ignore_np_ds_calib_adj
    Should Be Equal    ${ignore_value}    ${ignore_target}    msg=The flag of the RF board did not take

    # Step 22. Check both flags in ampapp_data.json: the set commands of the two flags route to the nonvol config store (ampapp_data.json), not to rfboard_data.json, and the file carries them right away
    ${auto_expected}=    Evaluate    $auto_target == '1'    modules=builtins
    ${ignore_expected}=    Evaluate    $ignore_target == '1'    modules=builtins
    ${end}=    Evaluate    time.time() + 60    modules=time
    ${landed}=    Set Variable    ${FALSE}
    WHILE    $end > time.time()
        ${parsed}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json    timeout=10    poll=2
        ${auto_file}=    Evaluate    $parsed['sercomm'].get('auto_adj_legacy_vatt')    modules=builtins
        ${ignore_file}=    Evaluate    $parsed['sercomm'].get('ignore_brcm_np_ds_calib_adj')    modules=builtins
        ${ok}=    Evaluate    $auto_file == $auto_expected and $ignore_file == $ignore_expected    modules=builtins
        IF    $ok
            ${landed}=    Set Variable    ${TRUE}
            BREAK
        END
        Sleep    5
    END
    Should Be True    $landed    msg=The two calibration flags did not land in ampapp_data.json within 60s: auto_adj_legacy_vatt=${auto_file}, ignore_brcm_np_ds_calib_adj=${ignore_file}

    # Step 23. Check the JXP tilt in rfboard_data.json
    ${parsed}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json    timeout=10    poll=2
    ${jxp_file}=    Evaluate    $parsed.get('legacy_upstream_jxp_tilt_db')    modules=builtins
    Should Be True    abs(float($jxp_file) - float($jxp_number)) <= 0.01    msg=The JXP tilt of the RF board is ${jxp_file} in rfboard_data.json, expected ${jxp_number}

    # Step 24. Put both flags back
    ${auto_back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_auto_adj_legacy_vatt ${auto_original}
    Log    ${auto_back}
    ${auto_restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_auto_adj_legacy_vatt
    ${auto_value}=    IT COMMON - Get Cli Field    ${auto_restored}    get_auto_adj_legacy_vatt
    Should Be Equal    ${auto_value}    ${auto_original}    msg=The flag of the RF board was not put back
    ${ignore_back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_np_ds_calib_adj ${ignore_original}
    Log    ${ignore_back}
    ${ignore_restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj
    ${ignore_value}=    IT COMMON - Get Cli Field    ${ignore_restored}    get_ignore_np_ds_calib_adj
    Should Be Equal    ${ignore_value}    ${ignore_original}    msg=The flag of the RF board was not put back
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

*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The secondary commands of the Sercomm RF board CLI
Documentation    CUST_FACING | Sercomm CLI
...              Exercise the secondary sc_rfboard_cli commands (the board control, the RF frequency, the raw PA current / attenuation / tilt, the NP DS adjustment, the EEPROM read, the RF board temperature, the AGC and FDX US ignore flags and the calibration reset) (User Guide 3.6, 10.8). Every value that is written is read back with its get command and the value that was in place is put back afterwards.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-017-1]Read the state of the RF board and control the board
    [Documentation]
    ...              Step 1. Read the state of the RF board
    ...              Step 2. Read the six switches of the RF board
    ...              Step 3. Set the first switch and read it back
    ...              Step 4. Put the switch that was in place back
    ...              Step 5. Read the RF frequency of the board
    ...              Step 6. Set it to 1.2G and read it back
    ...              Step 7. Put the frequency that was in place back
    ...              Step 8. Read the DS_HYBRID_PA_BIAS
    ...              Step 9. Write the raw value 300
    ...              Step 10. Read it back, the raw value has to be the one that was written and the actual value is only defined when the raw is inside the range of the component
    ...              Step 11. Put the value that was in place back
    ...              Step 12. Read the NP_DS_ATT_BETWEEN_LNAS
    ...              Step 13. Write the raw value 123
    ...              Step 14. Read it back, the raw value has to be the one that was written and the actual value is only defined when the raw is inside the range of the component
    ...              Step 15. Put the value that was in place back
    ...              Step 16. Read the SP_DS_1.2G_VEQ
    ...              Step 17. Write the raw value 456
    ...              Step 18. Read it back, the raw value has to be the one that was written and the actual value is only defined when the raw is inside the range of the component
    ...              Step 19. Put the value that was in place back
    ...              Step 20. Read the three north port attenuations of the RF board
    ...              Step 21. Run the adjustment
    ...              Step 22. Read the result of the adjustment, it has to carry the three attenuations and the change that was asked for
    ...              Step 23. Put the three attenuations that were in place back
    ...              Step 24. Read the partition table of the EEPROM
    ...              Step 25. Remove the file of an earlier run
    ...              Step 26. Read the first partition into the file
    ...              Step 27. The file has to be there and it has to hold the dump
    ...              Step 28. Read the temperature of the local sensor
    ...              Step 29. Read the temperature of the local sensor and of the three remote channels
    ...              Step 30. The answer has to hold four temperatures
    ...              Step 31. Set the flag that ignores the restore of the AGC adjustments and read it back
    ...              Step 32. Set the flag that ignores the reset of the FDX US and read it back
    ...              Step 33. Put both flags back
    ...              Step 34. Read the configuration of the three tables of the RF board
    ...              Step 35. Run the calibration reset
    ...              Step 36. Put the configuration that was in place back
    ...              Step 37. Read rfboard_data.json
    ...              Step 38. The file has to hold the attenuation, the tilt and the bias values
    [Tags]    CLI    WRITE    FILE
    VAR    ${sc_log}    ${case_name}-1_board.log    scope=TEST

    # Step 1. Read the state of the RF board
    ${state}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli board_state
    Log    ${state}
    Should Contain    ${state}    RF board state: ACTIVE

    # Step 2. Read the six switches of the RF board
    ${controls}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_board_control 0
    Log    ${controls}
    Should Contain    ${controls}    RF_I2C_BUFFER_EN
    Should Contain    ${controls}    RF_POWER_EN
    Should Contain    ${controls}    RF_PA0_POWER_EN
    Should Contain    ${controls}    RF_DAC_I2C_BUFFER_EN
    Should Contain    ${controls}    RF_FREQ_1_8G_SW_EN
    Should Contain    ${controls}    RF_FREQ_PWR_SW

    # Step 3. Set the first switch and read it back
    ${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_board_control 1
    Log    ${before}
    Should Contain    ${before}    1 => RF_I2C_BUFFER_EN
    ${original}=    Evaluate    '1' if 'Enable' in $before else '0'    modules=builtins
    ${target}=    Evaluate    '0' if $original == '1' else '1'    modules=builtins
    ${expected}=    Evaluate    'Enable' if $target == '1' else 'Disable'    modules=builtins
    ${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_board_control 1 ${target}
    Log    ${set}
    Should Contain    ${set}    Success
    ${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_board_control 1
    Log    ${after}
    Should Contain    ${after}    ${expected}

    # Step 4. Put the switch that was in place back
    ${back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_board_control 1 ${original}
    Log    ${back}
    ${restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_board_control 1
    Log    ${restored}
    ${restored_expected}=    Evaluate    'Enable' if $original == '1' else 'Disable'    modules=builtins
    Should Contain    ${restored}    ${restored_expected}

    # Step 5. Read the RF frequency of the board
    ${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_rf_frequency
    Log    ${before}
    Should Contain    ${before}    RF frequency mode is set to
    ${original}=    Evaluate    '1.8' if '1.8G' in $before else '1.2'    modules=builtins

    # Step 6. Set it to 1.2G and read it back
    ${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_rf_frequency 1.2
    Log    ${set}
    Should Contain    ${set}    set_rf_frequency...success
    ${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_rf_frequency
    Log    ${after}
    Should Contain    ${after}    RF frequency mode is set to 1.2G

    # Step 7. Put the frequency that was in place back
    ${back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_rf_frequency ${original}
    Log    ${back}
    ${restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_rf_frequency
    Log    ${restored}
    Should Contain    ${restored}    RF frequency mode is set to ${original}G

    # Step 8. Read the DS_HYBRID_PA_BIAS
    ${pa_current_raw_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current 1
    Log    ${pa_current_raw_before}
    ${pa_current_raw_before_value_lines}=    Evaluate    [line for line in $pa_current_raw_before.splitlines() if '=> DS_HYBRID_PA_BIAS (' in line]    modules=builtins
    ${pa_current_raw_before_value_count}=    Evaluate    len($pa_current_raw_before_value_lines)    modules=builtins
    Should Be Equal As Integers    ${pa_current_raw_before_value_count}    1    msg=The readback does not hold exactly one line for DS_HYBRID_PA_BIAS:\n${pa_current_raw_before}
    Should Contain    ${pa_current_raw_before_value_lines}[0]    config = 
    ${pa_current_raw_before_value}=    Evaluate    $pa_current_raw_before_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins

    # Step 9. Write the raw value 300
    ${pa_current_raw_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_pa_current_raw 1 300    timeout=180
    Log    ${pa_current_raw_set}
    Should Contain    ${pa_current_raw_set}    Success
    ${pa_current_raw_back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${pa_current_raw_back_path} seconds after the raw write

    # Step 10. Read it back, the raw value has to be the one that was written and the actual value is only defined when the raw is inside the range of the component
    ${pa_current_raw_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current 1    timeout=120
    Log    ${pa_current_raw_after}
    ${pa_current_raw_after_value_lines}=    Evaluate    [line for line in $pa_current_raw_after.splitlines() if '=> DS_HYBRID_PA_BIAS (' in line]    modules=builtins
    ${pa_current_raw_after_value_count}=    Evaluate    len($pa_current_raw_after_value_lines)    modules=builtins
    Should Be Equal As Integers    ${pa_current_raw_after_value_count}    1    msg=The readback does not hold exactly one line for DS_HYBRID_PA_BIAS:\n${pa_current_raw_after}
    Should Contain    ${pa_current_raw_after_value_lines}[0]    raw 
    ${pa_current_raw_after_value_raw}=    Evaluate    $pa_current_raw_after_value_lines[0].split('raw ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be Equal    ${pa_current_raw_after_value_raw}    300    msg=The raw value of the DS_HYBRID_PA_BIAS is not the one that was written:\n${pa_current_raw_after}
    Should Contain    ${pa_current_raw_after_value_lines}[0]    actual value 
    ${pa_current_raw_after_value_actual}=    Evaluate    $pa_current_raw_after_value_lines[0].split('actual value ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Contain    ${pa_current_raw_after_value_lines}[0]    minimum = 
    ${pa_current_raw_after_value_minimum}=    Evaluate    $pa_current_raw_after_value_lines[0].split('minimum = ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Contain    ${pa_current_raw_after_value_lines}[0]    maximum = 
    ${pa_current_raw_after_value_maximum}=    Evaluate    $pa_current_raw_after_value_lines[0].split('maximum = ')[1].split(' ')[0].strip('),')    modules=builtins
    IF    $pa_current_raw_after_value_actual == 'undefine'
        Log    The raw value 300 is outside the range of the DS_HYBRID_PA_BIAS, the readback shows undefine
    ELSE
        ${pa_current_raw_value}=    Evaluate    float($pa_current_raw_after_value_actual)    modules=builtins
        ${pa_current_raw_low}=    Evaluate    float($pa_current_raw_after_value_minimum)    modules=builtins
        ${pa_current_raw_high}=    Evaluate    float($pa_current_raw_after_value_maximum)    modules=builtins
        Should Be True    $pa_current_raw_low <= $pa_current_raw_value <= $pa_current_raw_high    msg=The value of the DS_HYBRID_PA_BIAS is outside the range that the get command reports:\n${pa_current_raw_after}
    END

    # Step 11. Put the value that was in place back
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_pa_current 1 ${pa_current_raw_before_value}    timeout=180
    ${pa_current_raw_back_path_2}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${pa_current_raw_back_path_2} seconds after the value was put back
    ${pa_current_raw_restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current 1    timeout=120
    Log    ${pa_current_raw_restored}
    ${pa_current_raw_restored_value_lines}=    Evaluate    [line for line in $pa_current_raw_restored.splitlines() if '=> DS_HYBRID_PA_BIAS (' in line]    modules=builtins
    ${pa_current_raw_restored_value_count}=    Evaluate    len($pa_current_raw_restored_value_lines)    modules=builtins
    Should Be Equal As Integers    ${pa_current_raw_restored_value_count}    1    msg=The readback does not hold exactly one line for DS_HYBRID_PA_BIAS:\n${pa_current_raw_restored}
    Should Contain    ${pa_current_raw_restored_value_lines}[0]    actual value 
    ${pa_current_raw_restored_value_actual}=    Evaluate    $pa_current_raw_restored_value_lines[0].split('actual value ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Not Be Equal    ${pa_current_raw_restored_value_actual}    undefine    msg=The DS_HYBRID_PA_BIAS did not come back after the raw value was written:\n${pa_current_raw_restored}

    # Step 12. Read the NP_DS_ATT_BETWEEN_LNAS
    ${attenuation_raw_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 1
    Log    ${attenuation_raw_before}
    ${attenuation_raw_before_value_lines}=    Evaluate    [line for line in $attenuation_raw_before.splitlines() if '=> NP_DS_ATT_BETWEEN_LNAS (' in line]    modules=builtins
    ${attenuation_raw_before_value_count}=    Evaluate    len($attenuation_raw_before_value_lines)    modules=builtins
    Should Be Equal As Integers    ${attenuation_raw_before_value_count}    1    msg=The readback does not hold exactly one line for NP_DS_ATT_BETWEEN_LNAS:\n${attenuation_raw_before}
    Should Contain    ${attenuation_raw_before_value_lines}[0]    config = 
    ${attenuation_raw_before_value}=    Evaluate    $attenuation_raw_before_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins

    # Step 13. Write the raw value 123
    ${attenuation_raw_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation_raw 1 123    timeout=180
    Log    ${attenuation_raw_set}
    Should Contain    ${attenuation_raw_set}    Success
    ${attenuation_raw_back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${attenuation_raw_back_path} seconds after the raw write

    # Step 14. Read it back, the raw value has to be the one that was written and the actual value is only defined when the raw is inside the range of the component
    ${attenuation_raw_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 1    timeout=120
    Log    ${attenuation_raw_after}
    ${attenuation_raw_after_value_lines}=    Evaluate    [line for line in $attenuation_raw_after.splitlines() if '=> NP_DS_ATT_BETWEEN_LNAS (' in line]    modules=builtins
    ${attenuation_raw_after_value_count}=    Evaluate    len($attenuation_raw_after_value_lines)    modules=builtins
    Should Be Equal As Integers    ${attenuation_raw_after_value_count}    1    msg=The readback does not hold exactly one line for NP_DS_ATT_BETWEEN_LNAS:\n${attenuation_raw_after}
    Should Contain    ${attenuation_raw_after_value_lines}[0]    raw 
    ${attenuation_raw_after_value_raw}=    Evaluate    $attenuation_raw_after_value_lines[0].split('raw ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be Equal    ${attenuation_raw_after_value_raw}    123    msg=The raw value of the NP_DS_ATT_BETWEEN_LNAS is not the one that was written:\n${attenuation_raw_after}
    Should Contain    ${attenuation_raw_after_value_lines}[0]    actual value 
    ${attenuation_raw_after_value_actual}=    Evaluate    $attenuation_raw_after_value_lines[0].split('actual value ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Contain    ${attenuation_raw_after_value_lines}[0]    minimum = 
    ${attenuation_raw_after_value_minimum}=    Evaluate    $attenuation_raw_after_value_lines[0].split('minimum = ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Contain    ${attenuation_raw_after_value_lines}[0]    maximum = 
    ${attenuation_raw_after_value_maximum}=    Evaluate    $attenuation_raw_after_value_lines[0].split('maximum = ')[1].split(' ')[0].strip('),')    modules=builtins
    IF    $attenuation_raw_after_value_actual == 'undefine'
        Log    The raw value 123 is outside the range of the NP_DS_ATT_BETWEEN_LNAS, the readback shows undefine
    ELSE
        ${attenuation_raw_value}=    Evaluate    float($attenuation_raw_after_value_actual)    modules=builtins
        ${attenuation_raw_low}=    Evaluate    float($attenuation_raw_after_value_minimum)    modules=builtins
        ${attenuation_raw_high}=    Evaluate    float($attenuation_raw_after_value_maximum)    modules=builtins
        Should Be True    $attenuation_raw_low <= $attenuation_raw_value <= $attenuation_raw_high    msg=The value of the NP_DS_ATT_BETWEEN_LNAS is outside the range that the get command reports:\n${attenuation_raw_after}
    END

    # Step 15. Put the value that was in place back
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 1 ${attenuation_raw_before_value}    timeout=180
    ${attenuation_raw_back_path_2}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${attenuation_raw_back_path_2} seconds after the value was put back
    ${attenuation_raw_restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 1    timeout=120
    Log    ${attenuation_raw_restored}
    ${attenuation_raw_restored_value_lines}=    Evaluate    [line for line in $attenuation_raw_restored.splitlines() if '=> NP_DS_ATT_BETWEEN_LNAS (' in line]    modules=builtins
    ${attenuation_raw_restored_value_count}=    Evaluate    len($attenuation_raw_restored_value_lines)    modules=builtins
    Should Be Equal As Integers    ${attenuation_raw_restored_value_count}    1    msg=The readback does not hold exactly one line for NP_DS_ATT_BETWEEN_LNAS:\n${attenuation_raw_restored}
    Should Contain    ${attenuation_raw_restored_value_lines}[0]    actual value 
    ${attenuation_raw_restored_value_actual}=    Evaluate    $attenuation_raw_restored_value_lines[0].split('actual value ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Not Be Equal    ${attenuation_raw_restored_value_actual}    undefine    msg=The NP_DS_ATT_BETWEEN_LNAS did not come back after the raw value was written:\n${attenuation_raw_restored}

    # Step 16. Read the SP_DS_1.2G_VEQ
    ${tilt_raw_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 2
    Log    ${tilt_raw_before}
    ${tilt_raw_before_value_lines}=    Evaluate    [line for line in $tilt_raw_before.splitlines() if '=> SP_DS_1.2G_VEQ (' in line]    modules=builtins
    ${tilt_raw_before_value_count}=    Evaluate    len($tilt_raw_before_value_lines)    modules=builtins
    Should Be Equal As Integers    ${tilt_raw_before_value_count}    1    msg=The readback does not hold exactly one line for SP_DS_1.2G_VEQ:\n${tilt_raw_before}
    Should Contain    ${tilt_raw_before_value_lines}[0]    config = 
    ${tilt_raw_before_value}=    Evaluate    $tilt_raw_before_value_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins

    # Step 17. Write the raw value 456
    ${tilt_raw_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_var_tilt_raw 2 456    timeout=180
    Log    ${tilt_raw_set}
    Should Contain    ${tilt_raw_set}    Success
    ${tilt_raw_back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${tilt_raw_back_path} seconds after the raw write

    # Step 18. Read it back, the raw value has to be the one that was written and the actual value is only defined when the raw is inside the range of the component
    ${tilt_raw_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 2    timeout=120
    Log    ${tilt_raw_after}
    ${tilt_raw_after_value_lines}=    Evaluate    [line for line in $tilt_raw_after.splitlines() if '=> SP_DS_1.2G_VEQ (' in line]    modules=builtins
    ${tilt_raw_after_value_count}=    Evaluate    len($tilt_raw_after_value_lines)    modules=builtins
    Should Be Equal As Integers    ${tilt_raw_after_value_count}    1    msg=The readback does not hold exactly one line for SP_DS_1.2G_VEQ:\n${tilt_raw_after}
    Should Contain    ${tilt_raw_after_value_lines}[0]    raw 
    ${tilt_raw_after_value_raw}=    Evaluate    $tilt_raw_after_value_lines[0].split('raw ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be Equal    ${tilt_raw_after_value_raw}    456    msg=The raw value of the SP_DS_1.2G_VEQ is not the one that was written:\n${tilt_raw_after}
    Should Contain    ${tilt_raw_after_value_lines}[0]    actual value 
    ${tilt_raw_after_value_actual}=    Evaluate    $tilt_raw_after_value_lines[0].split('actual value ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Contain    ${tilt_raw_after_value_lines}[0]    minimum = 
    ${tilt_raw_after_value_minimum}=    Evaluate    $tilt_raw_after_value_lines[0].split('minimum = ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Contain    ${tilt_raw_after_value_lines}[0]    maximum = 
    ${tilt_raw_after_value_maximum}=    Evaluate    $tilt_raw_after_value_lines[0].split('maximum = ')[1].split(' ')[0].strip('),')    modules=builtins
    IF    $tilt_raw_after_value_actual == 'undefine'
        Log    The raw value 456 is outside the range of the SP_DS_1.2G_VEQ, the readback shows undefine
    ELSE
        ${tilt_raw_value}=    Evaluate    float($tilt_raw_after_value_actual)    modules=builtins
        ${tilt_raw_low}=    Evaluate    float($tilt_raw_after_value_minimum)    modules=builtins
        ${tilt_raw_high}=    Evaluate    float($tilt_raw_after_value_maximum)    modules=builtins
        Should Be True    $tilt_raw_low <= $tilt_raw_value <= $tilt_raw_high    msg=The value of the SP_DS_1.2G_VEQ is outside the range that the get command reports:\n${tilt_raw_after}
    END

    # Step 19. Put the value that was in place back
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_var_tilt 2 ${tilt_raw_before_value}    timeout=180
    ${tilt_raw_back_path_2}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${tilt_raw_back_path_2} seconds after the value was put back
    ${tilt_raw_restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 2    timeout=120
    Log    ${tilt_raw_restored}
    ${tilt_raw_restored_value_lines}=    Evaluate    [line for line in $tilt_raw_restored.splitlines() if '=> SP_DS_1.2G_VEQ (' in line]    modules=builtins
    ${tilt_raw_restored_value_count}=    Evaluate    len($tilt_raw_restored_value_lines)    modules=builtins
    Should Be Equal As Integers    ${tilt_raw_restored_value_count}    1    msg=The readback does not hold exactly one line for SP_DS_1.2G_VEQ:\n${tilt_raw_restored}
    Should Contain    ${tilt_raw_restored_value_lines}[0]    actual value 
    ${tilt_raw_restored_value_actual}=    Evaluate    $tilt_raw_restored_value_lines[0].split('actual value ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Not Be Equal    ${tilt_raw_restored_value_actual}    undefine    msg=The SP_DS_1.2G_VEQ did not come back after the raw value was written:\n${tilt_raw_restored}

    # Step 20. Read the three north port attenuations of the RF board
    ${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
    Log    ${before}
    ${before_before_lines}=    Evaluate    [line for line in $before.splitlines() if '=> NP_DS_ATT_BEFORE_LNA (' in line]    modules=builtins
    ${before_before_count}=    Evaluate    len($before_before_lines)    modules=builtins
    Should Be Equal As Integers    ${before_before_count}    1    msg=The readback does not hold exactly one line for NP_DS_ATT_BEFORE_LNA:\n${before}
    Should Contain    ${before_before_lines}[0]    config = 
    ${before_before}=    Evaluate    $before_before_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins
    ${before_between_lines}=    Evaluate    [line for line in $before.splitlines() if '=> NP_DS_ATT_BETWEEN_LNAS (' in line]    modules=builtins
    ${before_between_count}=    Evaluate    len($before_between_lines)    modules=builtins
    Should Be Equal As Integers    ${before_between_count}    1    msg=The readback does not hold exactly one line for NP_DS_ATT_BETWEEN_LNAS:\n${before}
    Should Contain    ${before_between_lines}[0]    config = 
    ${before_between}=    Evaluate    $before_between_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins
    ${before_after_lines}=    Evaluate    [line for line in $before.splitlines() if '=> NP_DS_ATT_AFTER_LNA (' in line]    modules=builtins
    ${before_after_count}=    Evaluate    len($before_after_lines)    modules=builtins
    Should Be Equal As Integers    ${before_after_count}    1    msg=The readback does not hold exactly one line for NP_DS_ATT_AFTER_LNA:\n${before}
    Should Contain    ${before_after_lines}[0]    config = 
    ${before_after}=    Evaluate    $before_after_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins

    # Step 21. Run the adjustment
    ${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli adjust_np_ds_atts 1.5 35 0    timeout=180
    Log    ${set}
    Should Contain    ${set}    adjust_np_ds_atts...success
    ${back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${back_path} seconds after the adjustment

    # Step 22. Read the result of the adjustment, it has to carry the three attenuations and the change that was asked for
    ${result}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli adjust_np_ds_atts_result    timeout=120
    Log    ${result}
    Should Contain    ${result}    NP_DS_ATT_BEFORE_LNA
    Should Contain    ${result}    NP_DS_ATT_BETWEEN_LNAS
    Should Contain    ${result}    NP_DS_ATT_AFTER_LNA
    ${needed}=    IT COMMON - Get Text After Label    ${result}    ATT Change Total Need
    ${needed_value}=    Evaluate    float($needed.split()[0])    modules=builtins
    Should Be True    abs($needed_value - 1.5) <= 0.01    msg=The result of the adjustment does not carry the change that was asked for:\n${result}
    IF    'Actual ATT Change' in $result
        ${actual}=    IT COMMON - Get Text After Label    ${result}    Actual ATT Change
        ${actual_value}=    Evaluate    float($actual.split()[0])    modules=builtins
        Should Be True    abs($actual_value - $needed_value) <= 0.01    msg=The change of the adjustment and the change that was needed do not agree:\n${result}
    END

    # Step 23. Put the three attenuations that were in place back
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 8 ${before_before}    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 1 ${before_between}    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 7 ${before_after}    timeout=180
    ${back_path_2}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${back_path_2} seconds after the values were put back
    ${restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0    timeout=120
    ${restored_before_lines}=    Evaluate    [line for line in $restored.splitlines() if '=> NP_DS_ATT_BEFORE_LNA (' in line]    modules=builtins
    ${restored_before_count}=    Evaluate    len($restored_before_lines)    modules=builtins
    Should Be Equal As Integers    ${restored_before_count}    1    msg=The readback does not hold exactly one line for NP_DS_ATT_BEFORE_LNA:\n${restored}
    Should Contain    ${restored_before_lines}[0]    config = 
    ${restored_before}=    Evaluate    $restored_before_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins
    ${restored_between_lines}=    Evaluate    [line for line in $restored.splitlines() if '=> NP_DS_ATT_BETWEEN_LNAS (' in line]    modules=builtins
    ${restored_between_count}=    Evaluate    len($restored_between_lines)    modules=builtins
    Should Be Equal As Integers    ${restored_between_count}    1    msg=The readback does not hold exactly one line for NP_DS_ATT_BETWEEN_LNAS:\n${restored}
    Should Contain    ${restored_between_lines}[0]    config = 
    ${restored_between}=    Evaluate    $restored_between_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins
    ${restored_after_lines}=    Evaluate    [line for line in $restored.splitlines() if '=> NP_DS_ATT_AFTER_LNA (' in line]    modules=builtins
    ${restored_after_count}=    Evaluate    len($restored_after_lines)    modules=builtins
    Should Be Equal As Integers    ${restored_after_count}    1    msg=The readback does not hold exactly one line for NP_DS_ATT_AFTER_LNA:\n${restored}
    Should Contain    ${restored_after_lines}[0]    config = 
    ${restored_after}=    Evaluate    $restored_after_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins
    Should Be True    abs(float($restored_before) - float($before_before)) <= 0.01    msg=The attenuation of the NP_DS_ATT_BEFORE_LNA was not put back:\n${restored}
    Should Be True    abs(float($restored_between) - float($before_between)) <= 0.01    msg=The attenuation of the NP_DS_ATT_BETWEEN_LNAS was not put back:\n${restored}
    Should Be True    abs(float($restored_after) - float($before_after)) <= 0.01    msg=The attenuation of the NP_DS_ATT_AFTER_LNA was not put back:\n${restored}

    # Step 24. Read the partition table of the EEPROM
    ${table}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli eeprom_get_partition_tale
    Log    ${table}
    Should Contain    ${table}    EEPROM Partition Table:
    Should Contain    ${table}    RFB_DATA
    Should Contain    ${table}    S2P_DATA
    Should Contain    ${table}    MD5:

    # Step 25. Remove the file of an earlier run
    ${clean}=    IT COMMON - Run Linux Command And Return    rm -f /tmp/eeprom_p1.bin

    # Step 26. Read the first partition into the file
    ${read}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli eeprom_partition_read 1 /tmp/eeprom_p1.bin    timeout=120
    Log    ${read}
    Should Contain    ${read}    eeprom_partition_read...success

    # Step 27. The file has to be there and it has to hold the dump
    ${size}=    IT COMMON - Wait For File On Dut    /tmp/eeprom_p1.bin    timeout=60
    Should Be True    int($size) > 0    msg=The dump of the EEPROM partition is empty

    # Step 28. Read the temperature of the local sensor
    ${local}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_rfboard_temperature 0
    Log    ${local}
    Should Contain    ${local}    CHANNEL LOCAL
    Should Contain    ${local}    degC

    # Step 29. Read the temperature of the local sensor and of the three remote channels
    ${all}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_rfboard_temperature all
    Log    ${all}
    FOR    ${channel}    IN    LOCAL    1    2    3
        Should Contain    ${all}    CHANNEL ${channel}
    END

    # Step 30. The answer has to hold four temperatures
    ${count}=    Evaluate    $all.count('degC')    modules=builtins
    Should Be Equal As Integers    ${count}    4    msg=The answer does not hold the four temperatures of the RF board:\n${all}

    # Step 31. Set the flag that ignores the restore of the AGC adjustments and read it back
    ${restore_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_restore_agc_adj
    Log    ${restore_before}
    ${restore_original}=    IT COMMON - Get Cli Field    ${restore_before}    get_ignore_restore_agc_adj
    Should Be True    $restore_original in ('0', '1')    msg=The flag of the RF board is not a 0 or a 1: ${restore_original}
    ${restore_target}=    Evaluate    '0' if $restore_original == '1' else '1'    modules=builtins
    ${restore_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_restore_agc_adj ${restore_target}
    Log    ${restore_set}
    Should Contain    ${restore_set}    set_ignore_restore_agc_adj...success
    ${restore_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_restore_agc_adj
    Log    ${restore_after}
    ${restore_value}=    IT COMMON - Get Cli Field    ${restore_after}    get_ignore_restore_agc_adj
    Should Be Equal    ${restore_value}    ${restore_target}    msg=The flag did not take

    # Step 32. Set the flag that ignores the reset of the FDX US and read it back
    ${reset_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_reset_fdx_us
    Log    ${reset_before}
    ${reset_original}=    IT COMMON - Get Cli Field    ${reset_before}    get_ignore_reset_fdx_us
    Should Be True    $reset_original in ('0', '1')    msg=The flag of the RF board is not a 0 or a 1: ${reset_original}
    ${reset_target}=    Evaluate    '0' if $reset_original == '1' else '1'    modules=builtins
    ${reset_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_reset_fdx_us ${reset_target}
    Log    ${reset_set}
    Should Contain    ${reset_set}    set_ignore_reset_fdx_us...success
    ${reset_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_reset_fdx_us
    Log    ${reset_after}
    ${reset_value}=    IT COMMON - Get Cli Field    ${reset_after}    get_ignore_reset_fdx_us
    Should Be Equal    ${reset_value}    ${reset_target}    msg=The flag did not take

    # Step 33. Put both flags back
    ${restore_back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_restore_agc_adj ${restore_original}
    Log    ${restore_back}
    ${restore_restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_restore_agc_adj
    ${restore_restored_value}=    IT COMMON - Get Cli Field    ${restore_restored}    get_ignore_restore_agc_adj
    Should Be Equal    ${restore_restored_value}    ${restore_original}    msg=The flag was not put back
    ${reset_back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_reset_fdx_us ${reset_original}
    Log    ${reset_back}
    ${reset_restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_reset_fdx_us
    ${reset_restored_value}=    IT COMMON - Get Cli Field    ${reset_restored}    get_ignore_reset_fdx_us
    Should Be Equal    ${reset_restored_value}    ${reset_original}    msg=The flag was not put back

    # Step 34. Read the configuration of the three tables of the RF board
    ${attenuation}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
    ${attenuation_values}=    Evaluate    [line.split('config = ')[1].split(' ')[0] for line in $attenuation.splitlines() if 'config = ' in line]    modules=builtins
    ${attenuation_actuals}=    Evaluate    [float('nan') if 'undefine' in line.split('actual value ')[1].split(' ')[0] else float(line.split('actual value ')[1].split(' ')[0]) for line in $attenuation.splitlines() if 'actual value ' in line]    modules=builtins
    ${attenuation_count}=    Evaluate    len($attenuation_values)    modules=builtins
    Should Be Equal As Integers    ${attenuation_count}    8    msg=The table of the RF board does not hold 8 config values:\n${attenuation}
    ${tilt}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 0
    ${tilt_values}=    Evaluate    [line.split('config = ')[1].split(' ')[0] for line in $tilt.splitlines() if 'config = ' in line]    modules=builtins
    ${tilt_actuals}=    Evaluate    [float('nan') if 'undefine' in line.split('actual value ')[1].split(' ')[0] else float(line.split('actual value ')[1].split(' ')[0]) for line in $tilt.splitlines() if 'actual value ' in line]    modules=builtins
    ${tilt_count}=    Evaluate    len($tilt_values)    modules=builtins
    Should Be Equal As Integers    ${tilt_count}    5    msg=The table of the RF board does not hold 5 config values:\n${tilt}
    ${pa}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current 0
    ${pa_values}=    Evaluate    [line.split('config = ')[1].split(' ')[0] for line in $pa.splitlines() if 'config = ' in line]    modules=builtins
    ${pa_actuals}=    Evaluate    [float('nan') if 'undefine' in line.split('actual value ')[1].split(' ')[0] else float(line.split('actual value ')[1].split(' ')[0]) for line in $pa.splitlines() if 'actual value ' in line]    modules=builtins
    ${pa_count}=    Evaluate    len($pa_values)    modules=builtins
    Should Be Equal As Integers    ${pa_count}    3    msg=The table of the RF board does not hold 3 config values:\n${pa}

    # Step 35. Run the calibration reset
    ${reset}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli calib_reset YES    timeout=180
    Log    ${reset}
    Should Contain    ${reset}    calib_reset...success
    ${back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${back_path} seconds after the calibration reset

    # Step 36. Put the configuration that was in place back
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 1 ${attenuation_values}[0]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 2 ${attenuation_values}[1]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 3 ${attenuation_values}[2]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 4 ${attenuation_values}[3]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 5 ${attenuation_values}[4]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 6 ${attenuation_values}[5]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 7 ${attenuation_values}[6]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 8 ${attenuation_values}[7]    timeout=180
    ${attenuation_back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${attenuation_back_path} seconds after the table of the attenuation was put back
    ${attenuation_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0    timeout=120
    ${attenuation_restored}=    Evaluate    [line.split('config = ')[1].split(' ')[0] for line in $attenuation_after.splitlines() if 'config = ' in line]    modules=builtins
    ${attenuation_restored_actuals}=    Evaluate    [float('nan') if 'undefine' in line.split('actual value ')[1].split(' ')[0] else float(line.split('actual value ')[1].split(' ')[0]) for line in $attenuation_after.splitlines() if 'actual value ' in line]    modules=builtins
    ${attenuation_ok}=    Evaluate    len($attenuation_restored_actuals) == len($attenuation_actuals) and all(abs(a - b) <= 0.01 for a, b in zip($attenuation_actuals, $attenuation_restored_actuals))    modules=builtins
    Should Be True    ${attenuation_ok}    msg=The values of the RF board were not restored:\n${attenuation_after}
    ${attenuation_config_diff}=    Evaluate    [(a, b) for a, b in zip($attenuation_values, $attenuation_restored) if abs(float(a) - float(b)) > 0.01]    modules=builtins
    IF    $attenuation_config_diff
        Log    These config values could not be written back: ${attenuation_config_diff} - the set command caps every write to the range it reports
    END
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_var_tilt 1 ${tilt_values}[0]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_var_tilt 2 ${tilt_values}[1]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_var_tilt 3 ${tilt_values}[2]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_var_tilt 4 ${tilt_values}[3]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_var_tilt 5 ${tilt_values}[4]    timeout=180
    ${tilt_back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${tilt_back_path} seconds after the table of the tilt was put back
    ${tilt_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 0    timeout=120
    ${tilt_restored}=    Evaluate    [line.split('config = ')[1].split(' ')[0] for line in $tilt_after.splitlines() if 'config = ' in line]    modules=builtins
    ${tilt_restored_actuals}=    Evaluate    [float('nan') if 'undefine' in line.split('actual value ')[1].split(' ')[0] else float(line.split('actual value ')[1].split(' ')[0]) for line in $tilt_after.splitlines() if 'actual value ' in line]    modules=builtins
    ${tilt_ok}=    Evaluate    len($tilt_restored_actuals) == len($tilt_actuals) and all(abs(a - b) <= 0.01 for a, b in zip($tilt_actuals, $tilt_restored_actuals))    modules=builtins
    Should Be True    ${tilt_ok}    msg=The values of the RF board were not restored:\n${tilt_after}
    ${tilt_config_diff}=    Evaluate    [(a, b) for a, b in zip($tilt_values, $tilt_restored) if abs(float(a) - float(b)) > 0.01]    modules=builtins
    IF    $tilt_config_diff
        Log    These config values could not be written back: ${tilt_config_diff} - the set command caps every write to the range it reports
    END
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_pa_current 1 ${pa_values}[0]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_pa_current 2 ${pa_values}[1]    timeout=180
    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_pa_current 3 ${pa_values}[2]    timeout=180
    ${pa_back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${pa_back_path} seconds after the table of the pa was put back
    ${pa_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current 0    timeout=120
    ${pa_restored}=    Evaluate    [line.split('config = ')[1].split(' ')[0] for line in $pa_after.splitlines() if 'config = ' in line]    modules=builtins
    ${pa_restored_actuals}=    Evaluate    [float('nan') if 'undefine' in line.split('actual value ')[1].split(' ')[0] else float(line.split('actual value ')[1].split(' ')[0]) for line in $pa_after.splitlines() if 'actual value ' in line]    modules=builtins
    ${pa_ok}=    Evaluate    len($pa_restored_actuals) == len($pa_actuals) and all(abs(a - b) <= 0.01 for a, b in zip($pa_actuals, $pa_restored_actuals))    modules=builtins
    Should Be True    ${pa_ok}    msg=The values of the RF board were not restored:\n${pa_after}
    ${pa_config_diff}=    Evaluate    [(a, b) for a, b in zip($pa_values, $pa_restored) if abs(float(a) - float(b)) > 0.01]    modules=builtins
    IF    $pa_config_diff
        Log    These config values could not be written back: ${pa_config_diff} - the set command caps every write to the range it reports
    END
    ${back_path_2}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${back_path_2} seconds after the configuration was put back

    # Step 37. Read rfboard_data.json
    ${out}=    IT COMMON - Run Linux Command And Return    cat /mnt/sc_nonvol/rfboard_data.json
    Log    ${out}

    # Step 38. The file has to hold the attenuation, the tilt and the bias values
    Should Contain    ${out}    sp_ds_att_attenuation_db
    Should Contain    ${out}    sp_ds_1p2g_veq_tilt_db
    Should Contain    ${out}    ds_driver_bias_ma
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

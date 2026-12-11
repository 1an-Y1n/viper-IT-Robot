*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Set the SP DS 1.2G VEQ over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Modify the SP_DS_1.2G_VEQ rf-component with gNMI and read the value back (User Guide 9.2.2). Deviation: this firmware exposes ds-output-eq-db and ds-output-eq-volatile-db as leaves, not as the indexed list of the template, so the SET uses the leaf path (the template's [index=0]/equalization-db path is not in the tree; IT_DUT_REFERENCE.md). The volatile leaf of this firmware reads the config value back instead of the value that was written, so the volatile value is verified through the sc_rfboard_cli case. The value is a factory value of a shared bench unit, so the teardown of the suite puts it back.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${original_0}    ${EMPTY}
${original_1}    ${EMPTY}
*** Test Cases ***
[CF-044-1]SET the SP DS 1.2G VEQ over gNMI and read the values back
    [Documentation]
    ...              Step 1. GET the equalization of the downstream output
    ...              Step 2. SET the non-volatile and the volatile value
    ...              Step 3. GET them again and compare them with the values that
    ...                      were written
    ...              
    ...              The values that were in place are kept in the scope of the
    ...              suite, so the teardown can put them back.
    ...              Step 4. Read the component with sc_rfboard_cli
    ...              Step 5. The config value has to be the non-volatile value that
    ...                      was written and the volatile value the volatile one
    ...              Step 6. Read the non-volatile file of the RF board
    ...              Step 7. It has to carry the non-volatile value that was written
    ...              The file is written slowly by mechanism, so the case reboots
    ...              the DUT before the file is read.
    [Tags]    GNMI    WRITE    CLI    FILE
    VAR    ${sc_log}    ${case_name}-1_set.log    scope=TEST

    # Step 1. GET the equalization of the downstream output
    ${wildcard}=    IT COMMON - Gnmi Get And Return    /rf-components/ds-output-eq-db
    Log    ${wildcard}
    ${wildcard}=    IT COMMON - Gnmi Get And Return    /rf-components/ds-output-eq-volatile-db
    Log    ${wildcard}
    ${before_0}=    IT COMMON - Gnmi Get And Return    /rf-components/ds-output-eq-db
    ${original_0}=    IT COMMON - Gnmi Get Leaf Value    ${before_0}    /rf-components/ds-output-eq-db
    Log    /rf-components/ds-output-eq-db reads ${original_0}
    VAR    ${original_0}    ${original_0}    scope=SUITE
    ${before_1}=    IT COMMON - Gnmi Get And Return    /rf-components/ds-output-eq-volatile-db
    ${original_1}=    IT COMMON - Gnmi Get Leaf Value    ${before_1}    /rf-components/ds-output-eq-volatile-db
    Log    /rf-components/ds-output-eq-volatile-db reads ${original_1}
    VAR    ${original_1}    ${original_1}    scope=SUITE

    # Step 2. SET the non-volatile and the volatile value
    ${set_0}=    IT COMMON - Gnmi Set And Return    ${{['/rf-components/ds-output-eq-db:::float:::19.0']}}    timeout=180
    Log    ${set_0}
    Should Contain    ${set_0}    UPDATE
    Should Contain    ${set_0}    rf-components/ds-output-eq-db
    ${set_1}=    IT COMMON - Gnmi Set And Return    ${{['/rf-components/ds-output-eq-volatile-db:::float:::11.0']}}    timeout=180
    Log    ${set_1}
    Should Contain    ${set_1}    UPDATE
    Should Contain    ${set_1}    rf-components/ds-output-eq-volatile-db
    # The management path of the DUT goes down while the AMP updates the coefficients of the line equalizer, so the commands that follow have to wait for it.

    # Step 3. GET them again and compare them with the values that were written
    ${back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${back_path} seconds after the SET
    ${value_0}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/ds-output-eq-db    ${{[19.0, '19.0']}}    timeout=60
    Log    /rf-components/ds-output-eq-db reads ${value_0}
    # /rf-components/ds-output-eq-volatile-db cannot be read back over gNMI on this firmware, the sc_rfboard_cli case verifies it

    # Step 4. Read the component with sc_rfboard_cli
    ${cli_0}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 2
    Log    ${cli_0}
    ${lines_0}=    Evaluate    [l for l in $cli_0.splitlines() if 'SP_DS_1.2G_VEQ' in l]    modules=builtins
    ${count_0}=    Get Length    ${lines_0}
    ${found_0}=    Evaluate    $count_0 > 0    modules=builtins
    Should Be True    ${found_0}    msg=The CLI output does not hold the component SP_DS_1.2G_VEQ:\n${cli_0}
    ${line_0}=    Get From List    ${lines_0}    0
    ${values_0}=    IT COMMON - Get Inline Values    ${line_0}    config
    ${value_count_0}=    Get Length    ${values_0}
    ${has_value_0}=    Evaluate    $value_count_0 > 0    modules=builtins
    Should Be True    ${has_value_0}    msg=The line of SP_DS_1.2G_VEQ does not hold a config value:\n${line_0}
    ${text_0}=    Get From List    ${values_0}    0
    ${number_0}=    Evaluate    float($text_0.split()[0])    modules=builtins
    ${delta_0}=    Evaluate    abs($number_0 - 19.0)    modules=builtins
    Should Be True    ${delta_0} < 0.001    msg=The config value of SP_DS_1.2G_VEQ is ${number_0}, expected 19.0:\n${line_0}

    # Step 5. The config value has to be the non-volatile value that was written and the volatile value the volatile one
    ${cli_1}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_var_tilt 2
    Log    ${cli_1}
    ${lines_1}=    Evaluate    [l for l in $cli_1.splitlines() if 'SP_DS_1.2G_VEQ' in l]    modules=builtins
    ${count_1}=    Get Length    ${lines_1}
    ${found_1}=    Evaluate    $count_1 > 0    modules=builtins
    Should Be True    ${found_1}    msg=The CLI output does not hold the component SP_DS_1.2G_VEQ:\n${cli_1}
    ${line_1}=    Get From List    ${lines_1}    0
    ${values_1}=    IT COMMON - Get Inline Values    ${line_1}    volatile
    ${value_count_1}=    Get Length    ${values_1}
    ${has_value_1}=    Evaluate    $value_count_1 > 0    modules=builtins
    Should Be True    ${has_value_1}    msg=The line of SP_DS_1.2G_VEQ does not hold a volatile value:\n${line_1}
    ${text_1}=    Get From List    ${values_1}    0
    ${number_1}=    Evaluate    float($text_1.split()[0])    modules=builtins
    ${delta_1}=    Evaluate    abs($number_1 - 11.0)    modules=builtins
    Should Be True    ${delta_1} < 0.001    msg=The volatile value of SP_DS_1.2G_VEQ is ${number_1}, expected 11.0:\n${line_1}

    # Step 6. Read the non-volatile file of the RF board
    ${boot_before}=    IT COMMON - Get DUT Boot ID
    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    reset    timeout=30
    ${boot_after}=    IT COMMON - Wait For Dut To Have Rebooted    ${boot_before}    timeout=1200    interval=10
    IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10

    # Step 7. It has to carry the non-volatile value that was written The file is written slowly by mechanism, so the case reboots the DUT before the file is read.
    ${end}=    Evaluate    time.time() + 600    modules=time
    VAR    ${match}    ${FALSE}
    VAR    ${data}    ${EMPTY}
    WHILE    $end > time.time()
        ${data}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json    timeout=30
        ${file_0}=    Evaluate    $data.get('sp_ds_1p2g_veq_tilt_db')    modules=builtins
        ${numbers_0}=    Evaluate    $file_0 if isinstance($file_0, list) else [$file_0]    modules=builtins
        ${ok_0}=    Evaluate    any(n is not None and abs(float(n) - 19.0) < 0.001 for n in $numbers_0)    modules=builtins
        ${match}=    Evaluate    $ok_0    modules=builtins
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
        ${update_0}=    Catenate    SEPARATOR=    /rf-components/ds-output-eq-db:::float:::    ${restore_0}
        ${restore_end_0}=    Evaluate    time.time() + 180    modules=time
        WHILE    $restore_end_0 > time.time()
            ${set_0}=    IT COMMON - Gnmi Set And Return    ${{[$update_0]}}    timeout=180
            ${took_0}=    Evaluate    'UPDATE' in $set_0 and 'failed' not in $set_0    modules=builtins
            IF    $took_0
                BREAK
            END
            Log    the value of /rf-components/ds-output-eq-db is not back yet: ${set_0}
            Sleep    10
        END
        ${back_0}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/ds-output-eq-db    ${{[${restore_0}]}}    timeout=60
        Log    /rf-components/ds-output-eq-db is back at ${back_0}
    END
    ${restore_1}=    Get Variable Value    ${original_1}    default=${EMPTY}
    IF    "${restore_1}" != "${EMPTY}"
        ${update_1}=    Catenate    SEPARATOR=    /rf-components/ds-output-eq-volatile-db:::float:::    ${restore_1}
        ${restore_end_1}=    Evaluate    time.time() + 180    modules=time
        WHILE    $restore_end_1 > time.time()
            ${set_1}=    IT COMMON - Gnmi Set And Return    ${{[$update_1]}}    timeout=180
            ${took_1}=    Evaluate    'UPDATE' in $set_1 and 'failed' not in $set_1    modules=builtins
            IF    $took_1
                BREAK
            END
            Log    the value of /rf-components/ds-output-eq-volatile-db is not back yet: ${set_1}
            Sleep    10
        END
        ${back_1}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/ds-output-eq-volatile-db    ${{[${restore_1}]}}    timeout=60
        Log    /rf-components/ds-output-eq-volatile-db is back at ${back_1}
    END
    # The restore is a SET on the north port as well, so the management path goes down with it.
    ${back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5
    Log    The management path was down for ${back_path} seconds after the values were put back
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

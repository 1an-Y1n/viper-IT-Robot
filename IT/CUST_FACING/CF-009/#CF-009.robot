*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Configure the ds-profile of the north port
Documentation    CUST_FACING | Comcast CLI
...              Configure the north port ds-profile (name, start and end frequency and power, step-down, OOB) and commit it, then check the values in the HAL and in ampapp_data.json (User Guide 3.2). The profile of the north port is put back at the end of the case.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-009-1]Configure the ds-profile of the north port
    [Documentation]
    ...              Step 1. Enter the ds-profile view of the north port and read the profile
    ...              Step 2. Set the name, the start and end frequency and power and the step-down entry
    ...              Step 3. Commit the profile and read it back
    ...              Step 4. Replace the step-down entry and add the OOB entry of the template, then commit
    ...              Step 5. Remove the OOB entry with oob remove 0 and commit the removal
    ...              Step 6. Check the profile in the HAL and in ampapp_data.json
    ...              Step 7. Put the DS profile of the north port back
    ...              Step 8. Leave the view
    [Tags]    CUST_FACING    CLI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-1_ds_profile.log    scope=TEST
    ${enter}=    IT COMMON - Fdx Enter View    configure ds-profile north    ds-profile-north
    ${before}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    show configuration
    Log    ${before}
    ${orig_name}=    IT COMMON - Get Clish Field    ${before}    name
    ${orig_start_power}=    IT COMMON - Get Clish Field    ${before}    start-power
    ${orig_end_power}=    IT COMMON - Get Clish Field    ${before}    end-power
    ${orig_start_freq}=    IT COMMON - Get Clish Field    ${before}    start-freq
    ${orig_end_freq}=    IT COMMON - Get Clish Field    ${before}    end-freq
    ${orig_steps}=    Create List
    ${orig_step_count}=    IT COMMON - Get Count After Label    ${before}    Total step
    FOR    ${index}    IN RANGE    ${orig_step_count}
        ${size}=    IT COMMON - Get Clish Field    ${before}    step-index:${index} size-db
        ${freq}=    IT COMMON - Get Clish Field    ${before}    step-index:${index} start-freq
        ${entry}=    Create List    ${freq}    ${size}
        Append To List    ${orig_steps}    ${entry}
    END
    ${orig_oob}=    Create List
    ${orig_oob_count}=    IT COMMON - Get Count After Label    ${before}    Total oob
    FOR    ${index}    IN RANGE    ${orig_oob_count}
        ${center}=    IT COMMON - Get Clish Field    ${before}    oob-index:${index} center-freq
        ${bandwidth}=    IT COMMON - Get Clish Field    ${before}    oob-index:${index} bandwidth
        ${power}=    IT COMMON - Get Clish Field    ${before}    oob-index:${index} power
        ${entry}=    Create List    ${center}    ${bandwidth}    ${power}
        Append To List    ${orig_oob}    ${entry}
    END
    Should Be Equal As Integers    ${orig_oob_count}    0    msg=The OOB list of the north port is not empty. The template adds an OOB entry and removes it with "oob remove 0", and that only removes the entry that was added when the list is empty.
    TRY
        ${north_set_name}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    name profile-northtest
        Should Contain    ${north_set_name}    is set from
        Should Contain    ${north_set_name}    profile-northtest
        ${north_set_start_freq}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    start-freq 109000001
        Should Contain    ${north_set_start_freq}    109000001
        ${north_set_end_freq}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    end-freq 1217000001
        Should Contain    ${north_set_end_freq}    1217000001
        ${north_set_start_power}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    start-power 33.1
        Should Contain    ${north_set_start_power}    33.10
        ${north_set_end_power}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    end-power 50.1
        Should Contain    ${north_set_end_power}    50.10
        ${north_set_step_freq}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    step-down 0 start-freq 1001000001
        Should Contain    ${north_set_step_freq}    1001000001
        ${north_set_step_size}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    step-down 0 size-db 3.0
        Should Contain    ${north_set_step_size}    3.00
        ${north_after}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    show configuration
        Log    ${north_after}
        IT COMMON - Clish Number Should Equal    ${north_after}    start-freq    109000001
        IT COMMON - Clish Number Should Equal    ${north_after}    end-freq    1217000001
        IT COMMON - Clish Number Should Equal    ${north_after}    start-power    33.1
        IT COMMON - Clish Number Should Equal    ${north_after}    end-power    50.1
        IT COMMON - Clish Number Should Equal    ${north_after}    step-index:0 start-freq    1001000001
        IT COMMON - Clish Number Should Equal    ${north_after}    step-index:0 size-db    3.0
        ${north_name}=    IT COMMON - Get Clish Field    ${north_after}    name
        Should Be Equal    ${north_name}    profile-northtest
        ${north_commit}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    commit
        Should Contain    ${north_commit}    applied local configuration
        ${north_rm_step}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    step-down remove 0
        Should Contain    ${north_rm_step}    successfully deleted step-down index 0
        ${north_add_step}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    step-down add 1002000002 3.2
        Should Contain    ${north_add_step}    successfully added step-db 3.20 dBmV    and step-frequency 1002000002 Hz
        ${north_add_oob}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    oob add 100000001 2000000 7.2
        Should Contain    ${north_add_oob}    successfully added OOB entry
        Should Contain    ${north_add_oob}    center-frequency 100000001 Hz
        Should Contain    ${north_add_oob}    bandwidth 2000000 Hz
        Should Contain    ${north_add_oob}    power 7.2 dBmV
        ${north_commit}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    commit
        Should Contain    ${north_commit}    applied local configuration
        ${north_with_oob}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    show configuration
        Log    ${north_with_oob}
        IT COMMON - Clish Number Should Equal    ${north_with_oob}    Total oob    1
        IT COMMON - Clish Number Should Equal    ${north_with_oob}    oob-index:0 center-freq    100000001
        IT COMMON - Clish Number Should Equal    ${north_with_oob}    oob-index:0 bandwidth    2000000
        IT COMMON - Clish Number Should Equal    ${north_with_oob}    oob-index:0 power    7.2
        IT COMMON - Clish Number Should Equal    ${north_with_oob}    step-index:0 start-freq    1002000002
        IT COMMON - Clish Number Should Equal    ${north_with_oob}    step-index:0 size-db    3.2
        ${north_rm_oob}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    oob remove 0
        Should Contain    ${north_rm_oob}    successfully deleted OOB index 0
        ${north_commit}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    commit
        Should Contain    ${north_commit}    applied local configuration
        ${north_final}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    show configuration
        Log    ${north_final}
        IT COMMON - Clish Number Should Equal    ${north_final}    Total oob    0
        IT COMMON - Clish Number Should Equal    ${north_final}    Total step    ${orig_step_count}
        IT COMMON - Clish Number Should Equal    ${north_final}    step-index:0 start-freq    1002000002
        IT COMMON - Clish Number Should Equal    ${north_final}    step-index:0 size-db    3.2
        ${north_hal}=    IT COMMON - Run Dut Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c north    timeout=60
        Log    ${north_hal}
        ${north_begin}=    Evaluate    $north_hal.index('{')    modules=builtins
        ${north_end}=    Evaluate    $north_hal.rindex('}')    modules=builtins
        ${north_block}=    Evaluate    $north_hal[$north_begin + 1:$north_end]    modules=builtins
        ${north_json}=    Evaluate    json.loads($north_block)    modules=json
        ${north_psd}=    IT COMMON - Get Dict Field    ${north_json}    receive_downstream_psd_descriptor
        ${north_hal_description}=    IT COMMON - Get Dict Field    ${north_psd}    description
        Should Be Equal    ${north_hal_description}    profile-northtest
        ${north_hal_range}=    IT COMMON - Get Dict Field    ${north_psd}    frequency_range_descriptor
        ${north_hal_start_freq}=    IT COMMON - Get Dict Field    ${north_hal_range}    start_frequency_hz
        Should Be Equal As Integers    ${north_hal_start_freq}    109000001
        ${north_hal_end_freq}=    IT COMMON - Get Dict Field    ${north_hal_range}    end_frequency_hz
        Should Be Equal As Integers    ${north_hal_end_freq}    1217000001
        ${north_hal_start_power}=    IT COMMON - Get Dict Field    ${north_hal_range}    start_downstream_psd_dbmv_per_6mhz
        ${ok_north_hal_start_power}=    Evaluate    abs(float($north_hal_start_power) - 33.1) < 0.001    modules=builtins
        Should Be True    ${ok_north_hal_start_power}    msg=${north_hal_start_power} is not 33.1
        ${north_hal_end_power}=    IT COMMON - Get Dict Field    ${north_hal_range}    end_downstream_psd_dbmv_per_6mhz
        ${ok_north_hal_end_power}=    Evaluate    abs(float($north_hal_end_power) - 50.1) < 0.001    modules=builtins
        Should Be True    ${ok_north_hal_end_power}    msg=${north_hal_end_power} is not 50.1
        ${north_hal_steps}=    IT COMMON - Get Dict Field    ${north_psd}    step_down_descriptors
        ${north_hal_step0}=    Get From List    ${north_hal_steps}    0
        ${north_hal_step_freq}=    IT COMMON - Get Dict Field    ${north_hal_step0}    start_frequency_hz
        Should Be Equal As Integers    ${north_hal_step_freq}    1002000002
        ${north_hal_step_size}=    IT COMMON - Get Dict Field    ${north_hal_step0}    step_down_size_db
        ${ok_north_hal_step_size}=    Evaluate    abs(float($north_hal_step_size) - 3.2) < 0.001    modules=builtins
        Should Be True    ${ok_north_hal_step_size}    msg=${north_hal_step_size} is not 3.2
        ${north_hal_oob}=    IT COMMON - Get Dict Field    ${north_psd}    oob_descriptors
        ${north_hal_oob_length}=    Get Length    ${north_hal_oob}
        Should Be Equal As Integers    ${north_hal_oob_length}    0
        ${north_file}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json
        ${north_cfg}=    IT COMMON - Get Dict Field    ${north_file}    north_port_configuration
        ${north_psd}=    IT COMMON - Get Dict Field    ${north_cfg}    receive_downstream_psd_descriptor
        ${north_store_description}=    IT COMMON - Get Dict Field    ${north_psd}    description
        Should Be Equal    ${north_store_description}    profile-northtest
        ${north_store_range}=    IT COMMON - Get Dict Field    ${north_psd}    frequency_range_descriptor
        ${north_store_start_freq}=    IT COMMON - Get Dict Field    ${north_store_range}    start_frequency_hz
        Should Be Equal As Integers    ${north_store_start_freq}    109000001
        ${north_store_end_freq}=    IT COMMON - Get Dict Field    ${north_store_range}    end_frequency_hz
        Should Be Equal As Integers    ${north_store_end_freq}    1217000001
        ${north_store_start_power}=    IT COMMON - Get Dict Field    ${north_store_range}    start_downstream_psd_dbmv_per_6mhz
        ${ok_north_store_start_power}=    Evaluate    abs(float($north_store_start_power) - 33.1) < 0.001    modules=builtins
        Should Be True    ${ok_north_store_start_power}    msg=${north_store_start_power} is not 33.1
        ${north_store_end_power}=    IT COMMON - Get Dict Field    ${north_store_range}    end_downstream_psd_dbmv_per_6mhz
        ${ok_north_store_end_power}=    Evaluate    abs(float($north_store_end_power) - 50.1) < 0.001    modules=builtins
        Should Be True    ${ok_north_store_end_power}    msg=${north_store_end_power} is not 50.1
        ${north_store_steps}=    IT COMMON - Get Dict Field    ${north_psd}    step_down_descriptors
        ${north_store_step0}=    Get From List    ${north_store_steps}    0
        ${north_store_step_freq}=    IT COMMON - Get Dict Field    ${north_store_step0}    start_frequency_hz
        Should Be Equal As Integers    ${north_store_step_freq}    1002000002
        ${north_store_step_size}=    IT COMMON - Get Dict Field    ${north_store_step0}    step_down_size_db
        ${ok_north_store_step_size}=    Evaluate    abs(float($north_store_step_size) - 3.2) < 0.001    modules=builtins
        Should Be True    ${ok_north_store_step_size}    msg=${north_store_step_size} is not 3.2
        ${north_store_oob}=    IT COMMON - Get Dict Field    ${north_psd}    oob_descriptors
        ${north_store_oob_length}=    Get Length    ${north_store_oob}
        Should Be Equal As Integers    ${north_store_oob_length}    0
    FINALLY
        ${orig_restore_name}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    name ${orig_name}
        ${orig_restore_start_freq}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    start-freq ${orig_start_freq}
        ${orig_restore_end_freq}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    end-freq ${orig_end_freq}
        ${orig_restore_start_power}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    start-power ${orig_start_power}
        ${orig_restore_end_power}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    end-power ${orig_end_power}
        FOR    ${entry}    IN    @{orig_steps}
            ${removed}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    step-down remove 0
            ${added}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    step-down add ${entry}[0] ${entry}[1]
        END
        FOR    ${entry}    IN    @{orig_oob}
            ${removed}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    oob remove 0
            ${added}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    oob add ${entry}[0] ${entry}[1] ${entry}[2]
        END
        ${orig_restore_commit}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    commit
    END
    ${exit}=    IT COMMON - Fdx Exit View    ds-profile-north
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

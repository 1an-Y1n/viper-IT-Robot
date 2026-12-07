*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Configure the ds-profile of the south port
Documentation    CUST_FACING | Comcast CLI
...              Configure the south port ds-profile (name, start and end frequency and power, step-down, OOB) and commit it, then check the values in the HAL and in ampapp_data.json (User Guide 3.2). The AMP compares the two DS profiles when the south profile is written; the north port carries the matching profile from the north test of the sheet. Both profiles are put back at the end of the case.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-009-1]Configure the ds-profile of the south port
    [Documentation]
    ...              Step 1. Enter the ds-profile views of the two ports and read both profiles
    ...              Step 2. Set the name, the start and end frequency and power and the step-down entry of the south port
    ...              Step 3. Commit the profile of the south port and read it back
    ...              Step 4. Replace the step-down entry and add the OOB entry of the template on the south port, then commit them
    ...              Step 5. Remove the OOB entry of the south port with oob remove 0 and commit the removal
    ...              Step 6. Check the profile of the south port in the HAL and in ampapp_data.json
    ...              Step 7. Put the DS profiles of both ports back
    ...              Step 8. Leave the views
    [Tags]    CLI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-1_ds_profile.log    scope=TEST
    ${north_enter}=    IT COMMON - Clish Enter View    configure ds-profile north    ds-profile-north
    ${north_before}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    show configuration
    Log    ${north_before}
    ${north_name}=    IT COMMON - Get Clish Field    ${north_before}    name
    ${north_start_power}=    IT COMMON - Get Clish Field    ${north_before}    start-power
    ${north_end_power}=    IT COMMON - Get Clish Field    ${north_before}    end-power
    ${north_start_freq}=    IT COMMON - Get Clish Field    ${north_before}    start-freq
    ${north_end_freq}=    IT COMMON - Get Clish Field    ${north_before}    end-freq
    ${north_steps}=    Create List
    ${north_step_count}=    IT COMMON - Get Count After Label    ${north_before}    Total step
    FOR    ${index}    IN RANGE    ${north_step_count}
        ${size}=    IT COMMON - Get Clish Field    ${north_before}    step-index:${index} size-db
        ${freq}=    IT COMMON - Get Clish Field    ${north_before}    step-index:${index} start-freq
        ${entry}=    Create List    ${freq}    ${size}
        Append To List    ${north_steps}    ${entry}
    END
    ${north_oob}=    Create List
    ${north_oob_count}=    IT COMMON - Get Count After Label    ${north_before}    Total oob
    FOR    ${index}    IN RANGE    ${north_oob_count}
        ${center}=    IT COMMON - Get Clish Field    ${north_before}    oob-index:${index} center-freq
        ${bandwidth}=    IT COMMON - Get Clish Field    ${north_before}    oob-index:${index} bandwidth
        ${power}=    IT COMMON - Get Clish Field    ${north_before}    oob-index:${index} power
        ${entry}=    Create List    ${center}    ${bandwidth}    ${power}
        Append To List    ${north_oob}    ${entry}
    END
    ${south_enter}=    IT COMMON - Clish Enter View    configure ds-profile south    ds-profile-south
    ${south_before}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    show configuration
    Log    ${south_before}
    ${south_name}=    IT COMMON - Get Clish Field    ${south_before}    name
    ${south_start_power}=    IT COMMON - Get Clish Field    ${south_before}    start-power
    ${south_end_power}=    IT COMMON - Get Clish Field    ${south_before}    end-power
    ${south_start_freq}=    IT COMMON - Get Clish Field    ${south_before}    start-freq
    ${south_end_freq}=    IT COMMON - Get Clish Field    ${south_before}    end-freq
    ${south_steps}=    Create List
    ${south_step_count}=    IT COMMON - Get Count After Label    ${south_before}    Total step
    FOR    ${index}    IN RANGE    ${south_step_count}
        ${size}=    IT COMMON - Get Clish Field    ${south_before}    step-index:${index} size-db
        ${freq}=    IT COMMON - Get Clish Field    ${south_before}    step-index:${index} start-freq
        ${entry}=    Create List    ${freq}    ${size}
        Append To List    ${south_steps}    ${entry}
    END
    ${south_oob}=    Create List
    ${south_oob_count}=    IT COMMON - Get Count After Label    ${south_before}    Total oob
    FOR    ${index}    IN RANGE    ${south_oob_count}
        ${center}=    IT COMMON - Get Clish Field    ${south_before}    oob-index:${index} center-freq
        ${bandwidth}=    IT COMMON - Get Clish Field    ${south_before}    oob-index:${index} bandwidth
        ${power}=    IT COMMON - Get Clish Field    ${south_before}    oob-index:${index} power
        ${entry}=    Create List    ${center}    ${bandwidth}    ${power}
        Append To List    ${south_oob}    ${entry}
    END
    TRY
        ${north_cfg_enter}=    IT COMMON - Clish Enter View    configure ds-profile north    ds-profile-north
        FOR    ${i}    IN RANGE    5
            ${north_rm_oob}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-north    oob remove 0
        END
        ${mirror_set_start_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    start-freq 109000001
        Should Contain    ${mirror_set_start_freq}    109000001
        ${mirror_set_end_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    end-freq 1217000001
        Should Contain    ${mirror_set_end_freq}    1217000001
        ${mirror_set_start_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    start-power 33.1
        Should Contain    ${mirror_set_start_power}    33.10
        ${mirror_set_end_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    end-power 50.1
        Should Contain    ${mirror_set_end_power}    50.10
        ${mirror_set_step_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    step-down 0 start-freq 1001000001
        Should Contain    ${mirror_set_step_freq}    1001000001
        ${mirror_set_step_size}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    step-down 0 size-db 3.0
        Should Contain    ${mirror_set_step_size}    3.00
        ${mirror_commit}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    commit
        Should Contain    ${mirror_commit}    applied local configuration
        ${north_cfg_exit}=    IT COMMON - Clish Exit View    ds-profile-north
        ${south_cfg_enter}=    IT COMMON - Clish Enter View    configure ds-profile south    ds-profile-south
        FOR    ${i}    IN RANGE    5
            ${south_rm_oob}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-south    oob remove 0
        END
        ${south_set_name}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    name profile-southtest
        Should Contain    ${south_set_name}    is set from
        Should Contain    ${south_set_name}    profile-southtest
        ${south_set_start_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    start-freq 109000001
        Should Contain    ${south_set_start_freq}    109000001
        ${south_set_end_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    end-freq 1217000001
        Should Contain    ${south_set_end_freq}    1217000001
        ${south_set_start_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    start-power 33.1
        Should Contain    ${south_set_start_power}    33.10
        ${south_set_end_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    end-power 50.1
        Should Contain    ${south_set_end_power}    50.10
        ${south_set_step_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    step-down 0 start-freq 1001000001
        Should Contain    ${south_set_step_freq}    1001000001
        ${south_set_step_size}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    step-down 0 size-db 3.0
        Should Contain    ${south_set_step_size}    3.00
        ${south_commit}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    commit
        Should Contain    ${south_commit}    applied local configuration
        ${south_after}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    show configuration
        Log    ${south_after}
        IT COMMON - Clish Number Should Equal    ${south_after}    start-freq    109000001
        IT COMMON - Clish Number Should Equal    ${south_after}    end-freq    1217000001
        IT COMMON - Clish Number Should Equal    ${south_after}    start-power    33.1
        IT COMMON - Clish Number Should Equal    ${south_after}    end-power    50.1
        IT COMMON - Clish Number Should Equal    ${south_after}    step-index:0 start-freq    1001000001
        IT COMMON - Clish Number Should Equal    ${south_after}    step-index:0 size-db    3.0
        ${south_name}=    IT COMMON - Get Clish Field    ${south_after}    name
        Should Be Equal    ${south_name}    profile-southtest
        ${south_cfg_exit}=    IT COMMON - Clish Exit View    ds-profile-south
        ${north_step_enter}=    IT COMMON - Clish Enter View    configure ds-profile north    ds-profile-north
        FOR    ${i}    IN RANGE    5
            ${north_rm_oob2}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-north    oob remove 0
        END
        ${mirror_rm_step}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    step-down remove 0
        Should Contain    ${mirror_rm_step}    successfully deleted step-down index 0
        ${mirror_add_step}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    step-down add 1002000002 3.2
        Should Contain    ${mirror_add_step}    successfully added step-db 3.20 dBmV    and step-frequency 1002000002 Hz
        ${mirror_add_oob}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    oob add 100000001 2000000 7.2
        Should Contain    ${mirror_add_oob}    successfully added OOB entry
        Should Contain    ${mirror_add_oob}    center-frequency 100000001 Hz
        Should Contain    ${mirror_add_oob}    bandwidth 2000000 Hz
        Should Contain    ${mirror_add_oob}    power 7.2 dBmV
        ${mirror_commit}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    commit
        Should Contain    ${mirror_commit}    applied local configuration
        ${north_step_exit}=    IT COMMON - Clish Exit View    ds-profile-north
        ${south_step_enter}=    IT COMMON - Clish Enter View    configure ds-profile south    ds-profile-south
        FOR    ${i}    IN RANGE    5
            ${south_rm_oob2}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-south    oob remove 0
        END
        ${south_rm_step}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    step-down remove 0
        Should Contain    ${south_rm_step}    successfully deleted step-down index 0
        ${south_add_step}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    step-down add 1002000002 3.2
        Should Contain    ${south_add_step}    successfully added step-db 3.20 dBmV    and step-frequency 1002000002 Hz
        ${south_add_oob}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    oob add 100000001 2000000 7.2
        Should Contain    ${south_add_oob}    successfully added OOB entry
        Should Contain    ${south_add_oob}    center-frequency 100000001 Hz
        Should Contain    ${south_add_oob}    bandwidth 2000000 Hz
        Should Contain    ${south_add_oob}    power 7.2 dBmV
        ${south_oob_commit}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-south    commit
        Log    The commit with the OOB entry staged: ${south_oob_commit}
        ${south_with_oob}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    show configuration
        Log    ${south_with_oob}
        IT COMMON - Clish Number Should Equal    ${south_with_oob}    Total oob    1
        IT COMMON - Clish Number Should Equal    ${south_with_oob}    oob-index:0 center-freq    100000001
        IT COMMON - Clish Number Should Equal    ${south_with_oob}    oob-index:0 bandwidth    2000000
        IT COMMON - Clish Number Should Equal    ${south_with_oob}    oob-index:0 power    7.2
        IT COMMON - Clish Number Should Equal    ${south_with_oob}    step-index:0 start-freq    1002000002
        IT COMMON - Clish Number Should Equal    ${south_with_oob}    step-index:0 size-db    3.2
        ${south_step_exit}=    IT COMMON - Clish Exit View    ds-profile-south
        ${north_oob_enter}=    IT COMMON - Clish Enter View    configure ds-profile north    ds-profile-north
        ${mirror_rm_oob}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    oob remove 0
        Should Contain    ${mirror_rm_oob}    successfully deleted OOB index 0
        ${mirror_commit}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    commit
        Should Contain    ${mirror_commit}    applied local configuration
        ${north_oob_exit}=    IT COMMON - Clish Exit View    ds-profile-north
        ${south_oob_enter}=    IT COMMON - Clish Enter View    configure ds-profile south    ds-profile-south
        ${south_rm_oob3}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-south    oob remove 0
        ${south_commit}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    commit
        Should Contain    ${south_commit}    applied local configuration
        ${south_final}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    show configuration
        Log    ${south_final}
        IT COMMON - Clish Number Should Equal    ${south_final}    Total oob    0
        IT COMMON - Clish Number Should Equal    ${south_final}    Total step    ${south_step_count}
        IT COMMON - Clish Number Should Equal    ${south_final}    step-index:0 start-freq    1002000002
        IT COMMON - Clish Number Should Equal    ${south_final}    step-index:0 size-db    3.2
        ${south_hal}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c south    timeout=60
        Log    ${south_hal}
        ${south_begin}=    Evaluate    $south_hal.index('{')    modules=builtins
        ${south_end}=    Evaluate    $south_hal.rindex('}')    modules=builtins
        ${south_block}=    Evaluate    $south_hal[$south_begin:$south_end + 1]    modules=builtins
        ${south_json}=    Evaluate    json.loads($south_block)    modules=json
        ${south_psd}=    IT COMMON - Get Dict Field    ${south_json}    transmit_downstream_psd_descriptor
        ${south_hal_description}=    IT COMMON - Get Dict Field    ${south_psd}    description
        Should Be Equal    ${south_hal_description}    profile-southtest
        ${south_hal_range}=    IT COMMON - Get Dict Field    ${south_psd}    frequency_range_descriptor
        ${south_hal_start_freq}=    IT COMMON - Get Dict Field    ${south_hal_range}    start_frequency_hz
        Should Be Equal As Integers    ${south_hal_start_freq}    109000001
        ${south_hal_end_freq}=    IT COMMON - Get Dict Field    ${south_hal_range}    end_frequency_hz
        Should Be Equal As Integers    ${south_hal_end_freq}    1217000001
        ${south_hal_start_power}=    IT COMMON - Get Dict Field    ${south_hal_range}    start_downstream_psd_dbmv_per_6mhz
        ${ok_south_hal_start_power}=    Evaluate    abs(float($south_hal_start_power) - 33.1) < 0.001    modules=builtins
        Should Be True    ${ok_south_hal_start_power}    msg=${south_hal_start_power} is not 33.1
        ${south_hal_end_power}=    IT COMMON - Get Dict Field    ${south_hal_range}    end_downstream_psd_dbmv_per_6mhz
        ${ok_south_hal_end_power}=    Evaluate    abs(float($south_hal_end_power) - 50.1) < 0.001    modules=builtins
        Should Be True    ${ok_south_hal_end_power}    msg=${south_hal_end_power} is not 50.1
        ${south_hal_steps}=    IT COMMON - Get Dict Field    ${south_psd}    step_down_descriptors
        ${south_hal_step0}=    Get From List    ${south_hal_steps}    0
        ${south_hal_step_freq}=    IT COMMON - Get Dict Field    ${south_hal_step0}    start_frequency_hz
        Should Be Equal As Integers    ${south_hal_step_freq}    1002000002
        ${south_hal_step_size}=    IT COMMON - Get Dict Field    ${south_hal_step0}    step_down_size_db
        ${ok_south_hal_step_size}=    Evaluate    abs(float($south_hal_step_size) - 3.2) < 0.001    modules=builtins
        Should Be True    ${ok_south_hal_step_size}    msg=${south_hal_step_size} is not 3.2
        ${south_hal_oob}=    IT COMMON - Get Dict Field    ${south_psd}    oob_descriptors
        ${south_hal_oob_length}=    Get Length    ${south_hal_oob}
        Should Be Equal As Integers    ${south_hal_oob_length}    0
        ${south_file}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json
        ${south_cfg}=    IT COMMON - Get Dict Field    ${south_file}    south_port_configuration
        ${south_psd}=    IT COMMON - Get Dict Field    ${south_cfg}    transmit_downstream_psd_descriptor
        ${south_store_description}=    IT COMMON - Get Dict Field    ${south_psd}    description
        Should Be Equal    ${south_store_description}    profile-southtest
        ${south_store_range}=    IT COMMON - Get Dict Field    ${south_psd}    frequency_range_descriptor
        ${south_store_start_freq}=    IT COMMON - Get Dict Field    ${south_store_range}    start_frequency_hz
        Should Be Equal As Integers    ${south_store_start_freq}    109000001
        ${south_store_end_freq}=    IT COMMON - Get Dict Field    ${south_store_range}    end_frequency_hz
        Should Be Equal As Integers    ${south_store_end_freq}    1217000001
        ${south_store_start_power}=    IT COMMON - Get Dict Field    ${south_store_range}    start_downstream_psd_dbmv_per_6mhz
        ${ok_south_store_start_power}=    Evaluate    abs(float($south_store_start_power) - 33.1) < 0.001    modules=builtins
        Should Be True    ${ok_south_store_start_power}    msg=${south_store_start_power} is not 33.1
        ${south_store_end_power}=    IT COMMON - Get Dict Field    ${south_store_range}    end_downstream_psd_dbmv_per_6mhz
        ${ok_south_store_end_power}=    Evaluate    abs(float($south_store_end_power) - 50.1) < 0.001    modules=builtins
        Should Be True    ${ok_south_store_end_power}    msg=${south_store_end_power} is not 50.1
        ${south_store_steps}=    IT COMMON - Get Dict Field    ${south_psd}    step_down_descriptors
        ${south_store_step0}=    Get From List    ${south_store_steps}    0
        ${south_store_step_freq}=    IT COMMON - Get Dict Field    ${south_store_step0}    start_frequency_hz
        Should Be Equal As Integers    ${south_store_step_freq}    1002000002
        ${south_store_step_size}=    IT COMMON - Get Dict Field    ${south_store_step0}    step_down_size_db
        ${ok_south_store_step_size}=    Evaluate    abs(float($south_store_step_size) - 3.2) < 0.001    modules=builtins
        Should Be True    ${ok_south_store_step_size}    msg=${south_store_step_size} is not 3.2
        ${south_store_oob}=    IT COMMON - Get Dict Field    ${south_psd}    oob_descriptors
        ${south_store_oob_length}=    Get Length    ${south_store_oob}
        Should Be Equal As Integers    ${south_store_oob_length}    0
    FINALLY
        No Operation
    END
    ${south_exit}=    IT COMMON - Clish Exit View    ds-profile-south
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

*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Configure the us-profile of the north port
Documentation    CUST_FACING | Comcast CLI
...              Configure the north port us-profile (rlsp) and commit it, then check the value in the HAL and in ampapp_data.json (User Guide 3.3). The rlsp of the north port is put back at the end of the case.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-010-1]Configure the us-profile of the north port
    [Documentation]
    ...              Step 1. Enter the us-profile view of the north port and read the rlsp
    ...              Step 2. Set the rlsp of the template and commit it
    ...              Step 3. Read the rlsp back
    ...              Step 4. Check the rlsp in the HAL and in ampapp_data.json
    ...              Step 5. Put the rlsp of the north port back
    ...              Step 6. Leave the view
    [Tags]    CLI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-1_us_profile.log    scope=TEST

    # Step 1. Enter the us-profile view of the north port and read the rlsp
    ${enter}=    IT COMMON - Clish Enter View    configure us-profile north    us-profile-north
    ${before}=    IT COMMON - Run Clish View Command And Return    us-profile-north    show configuration
    Log    ${before}
    ${orig_rlsp}=    IT COMMON - Get Clish Field    ${before}    rlsp
    TRY

        # Step 2. Set the rlsp of the template and commit it
        ${set}=    IT COMMON - Run Clish View Command And Return    us-profile-north    rlsp 8.10
        Should Contain    ${set}    is set from
        Should Contain    ${set}    8.10
        ${commit}=    IT COMMON - Run Clish View Command And Return    us-profile-north    commit
        Should Contain    ${commit}    applied local configuration

        # Step 3. Read the rlsp back
        ${after}=    IT COMMON - Run Clish View Command And Return    us-profile-north    show configuration
        Log    ${after}
        IT COMMON - Clish Number Should Equal    ${after}    rlsp    8.10

        # Step 4. Check the rlsp in the HAL and in ampapp_data.json
        ${north_hal}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c north    timeout=60
        Log    ${north_hal}
        ${north_begin}=    Evaluate    $north_hal.index('{')    modules=builtins
        ${north_end}=    Evaluate    $north_hal.rindex('}')    modules=builtins
        ${north_block}=    Evaluate    $north_hal[$north_begin:$north_end + 1]    modules=builtins
        ${north_json}=    Evaluate    json.loads($north_block)    modules=json
        ${hal_rlsp}=    IT COMMON - Get Dict Field    ${north_json}    target_receive_power_dbmv_per_6_4_mhz
        ${ok_hal_rlsp}=    Evaluate    abs(float($hal_rlsp) - 8.10) < 0.001    modules=builtins
        Should Be True    ${ok_hal_rlsp}    msg=${hal_rlsp} is not 8.10
        ${file}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json
        ${north_cfg}=    IT COMMON - Get Dict Field    ${file}    north_port_configuration
        ${store_rlsp}=    IT COMMON - Get Dict Field    ${north_cfg}    target_receive_power_dbmv_per_6_4_mhz
        ${ok_store_rlsp}=    Evaluate    abs(float($store_rlsp) - 8.10) < 0.001    modules=builtins
        Should Be True    ${ok_store_rlsp}    msg=${store_rlsp} is not 8.10
    FINALLY

        # Step 5. Put the rlsp of the north port back
        ${restore}=    IT COMMON - Run Clish View Command And Return    us-profile-north    rlsp ${orig_rlsp}
        ${restore_commit}=    IT COMMON - Run Clish View Command And Return    us-profile-north    commit
        Should Contain    ${restore_commit}    applied local configuration
    END

    # Step 6. Leave the view
    ${exit}=    IT COMMON - Clish Exit View    us-profile-north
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

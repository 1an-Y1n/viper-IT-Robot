*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Set the rlsp of the north port over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Read the us-profile of the north port and set its rlsp-dbmv over gNMI (User Guide 9.3.2). The rlsp is the configuration of the unit, so the value that was in place is put back at the end of the suite.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${restore}    ${EMPTY}
*** Test Cases ***
[CF-038-1]SET the rlsp of the north port
    [Documentation]
    ...              Step 1. GET the us-profile of the north port
    ...              Step 2. SET the rlsp-dbmv
    ...              Step 3. GET it again and check that it took
    ...              Step 4. Check the value in ampapp_data.json
    [Tags]    GNMI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-1_set.log    scope=TEST
    VAR    @{updates}    /us-profile/us-port-configuration[port=AMP_PORT_NORTH]/rlsp-dbmv:::float:::10

    # Step 1. GET the us-profile of the north port
    ${before}=    IT COMMON - Gnmi Get And Return    /us-profile/us-port-configuration[port=AMP_PORT_NORTH]
    ${before_value}=    IT COMMON - Gnmi Get Leaf Value    ${before}    /us-profile/us-port-configuration[port=AMP_PORT_NORTH]
    ${before_port}=    Evaluate    $before_value.get('AMP_PORT_NORTH', $before_value) if isinstance($before_value, dict) else $before_value    modules=builtins
    Log    ${before_port}
    IT COMMON - Gnmi Leaf Should Exist    ${before_port}    rlsp-dbmv
    ${before_rlsp}=    IT COMMON - Get Dict Field    ${before_port}    rlsp-dbmv
    ${restore}=    Create List    /us-profile/us-port-configuration[port=AMP_PORT_NORTH]/rlsp-dbmv:::float:::${before_rlsp}
    VAR    ${restore}    ${restore}    scope=SUITE

    # Step 2. SET the rlsp-dbmv
    ${set}=    IT COMMON - Gnmi Set And Return    ${updates}
    Log    ${set}
    Should Contain    ${set}    UPDATE
    Should Not Contain    ${set}    internal set failed
    Should Not Contain    ${set}    Invalid input param
    Should Contain    ${set}    us-port-configuration[port=AMP_PORT_NORTH]/rlsp-dbmv

    # Step 3. GET it again and check that it took
    ${after}=    IT COMMON - Gnmi Get And Return    /us-profile/us-port-configuration[port=AMP_PORT_NORTH]
    ${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    /us-profile/us-port-configuration[port=AMP_PORT_NORTH]
    ${after_port}=    Evaluate    $after_value.get('AMP_PORT_NORTH', $after_value) if isinstance($after_value, dict) else $after_value    modules=builtins
    ${rlsp}=    IT COMMON - Get Dict Field    ${after_port}    rlsp-dbmv
    Should Be Equal As Numbers    ${rlsp}    10

    # Step 4. Check the value in ampapp_data.json
    IT COMMON - Wait For Dut Command Contains    jq -Mr .north_port_configuration.target_receive_power_dbmv_per_6_4_mhz /mnt/sc_nonvol/ampapp_data.json    10    timeout=120
    ${saved}=    IT COMMON - Run Linux Command And Return    jq -Mr .north_port_configuration.target_receive_power_dbmv_per_6_4_mhz /mnt/sc_nonvol/ampapp_data.json
    Log    ${saved}
    Should Be Equal As Numbers    ${saved}    10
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
    # Put the rlsp of the north port back.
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

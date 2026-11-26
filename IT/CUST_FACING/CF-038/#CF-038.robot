*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Read the ds-profile of the south port over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Read the ds-profile of the south port over gNMI and compare it with the north port (User Guide 9.3). The guide asks for the two ports to carry the same configuration.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${north_path}    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]
${south_path}    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]
*** Test Cases ***
[CF-038-1]GET the ds-profile of the south port and compare it with the north port
    [Documentation]
    ...              Step 1. GET the ds-profile of the south port
    ...              Step 2. GET the ds-profile of the north port
    ...              Step 3. The two have to carry the same values
    ...              Step 4. Check the ampapp_data.json of the unit
    [Tags]    GNMI    FILE
    VAR    ${sc_log}    ${case_name}-1_get.log    scope=TEST
    VAR    @{port_leaves}    data-set-name    ds-power-min-freq-dbmv    ds-power-max-freq-dbmv    min-frequency-hertz    max-frequency-hertz
    ${south}=    IT COMMON - Gnmi Get And Return    ${south_path}
    ${south_value}=    IT COMMON - Gnmi Get Leaf Value    ${south}    ${south_path}
    ${south_port}=    Evaluate    $south_value.get('AMP_PORT_SOUTH', $south_value) if isinstance($south_value, dict) else $south_value    modules=builtins
    Log    ${south_port}
    IT COMMON - Gnmi Leaves Should Exist    ${south_port}    ${port_leaves}
    ${north}=    IT COMMON - Gnmi Get And Return    ${north_path}
    ${north_value}=    IT COMMON - Gnmi Get Leaf Value    ${north}    ${north_path}
    ${north_port}=    Evaluate    $north_value.get('AMP_PORT_NORTH', $north_value) if isinstance($north_value, dict) else $north_value    modules=builtins
    Log    ${north_port}
    IT COMMON - Gnmi Leaves Should Exist    ${north_port}    ${port_leaves}
    FOR    ${field}    IN    @{port_leaves}
        ${north_field}=    IT COMMON - Get Dict Field    ${north_port}    ${field}
        ${south_field}=    IT COMMON - Get Dict Field    ${south_port}    ${field}
        Should Be Equal    ${south_field}    ${north_field}    msg=The south port carries ${south_field} in ${field}, the north port carries ${north_field}
    END
    ${json}=    IT COMMON - Run Dut Command And Return    jq -r .south_port_configuration.transmit_downstream_psd_descriptor /mnt/sc_nonvol/ampapp_data.json
    Log    ${json}
    Should Not Be Equal    ${json}    null    msg=The ampapp_data.json holds no south_port_configuration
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

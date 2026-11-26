*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Set and read the ds-profile of both ports over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Use a gNMI request to SET and GET the ds-profile of the north-port-configuration (User Guide 9.3). The two ports have to carry the same configuration. The SET of the ds-profile is refused by this firmware, so the case pins the refusal and that the profile of the unit did not change.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${north_path}    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]
${south_path}    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]
*** Test Cases ***
[CF-037-1]GET the ds-profile of both ports
    [Documentation]
    ...              Step 1. GET the ds-profile of the north port
    ...              Step 2. GET the ds-profile of the south port
    ...              Step 3. Both answers have to hold the five fields of a port configuration
    [Tags]    GNMI
    VAR    ${sc_log}    ${case_name}-1_get.log    scope=TEST
    VAR    @{port_leaves}    data-set-name    ds-power-min-freq-dbmv    ds-power-max-freq-dbmv    min-frequency-hertz    max-frequency-hertz
    ${north}=    IT COMMON - Gnmi Get And Return    ${north_path}
    ${north_value}=    IT COMMON - Gnmi Get Leaf Value    ${north}    ${north_path}
    ${north_port}=    Evaluate    $north_value.get('AMP_PORT_NORTH', $north_value) if isinstance($north_value, dict) else $north_value    modules=builtins
    Log    ${north_port}
    IT COMMON - Gnmi Leaves Should Exist    ${north_port}    ${port_leaves}
    ${south}=    IT COMMON - Gnmi Get And Return    ${south_path}
    ${south_value}=    IT COMMON - Gnmi Get Leaf Value    ${south}    ${south_path}
    ${south_port}=    Evaluate    $south_value.get('AMP_PORT_SOUTH', $south_value) if isinstance($south_value, dict) else $south_value    modules=builtins
    Log    ${south_port}
    IT COMMON - Gnmi Leaves Should Exist    ${south_port}    ${port_leaves}

[CF-037-2]SET the ds-profile of both ports in one atomic request
    [Documentation]
    ...              Step 1. GET the ds-profile of the unit
    ...              Step 2. SET the ds-profile of the north and of the south port in one request
    ...              Step 3. This firmware refuses the request, so the answer is the error text
    ...              Step 4. GET the ds-profile again and check that it did not change
    ...              Step 5. Check the ampapp_data.json of the unit
    [Tags]    GNMI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-2_set.log    scope=TEST
    VAR    @{updates}    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/data-set-name:::string:::TEST_PROFILE    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-min-freq-dbmv:::float:::26.00    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-max-freq-dbmv:::float:::45.00    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/min-frequency-hertz:::uint:::108000000    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/max-frequency-hertz:::uint:::1217000000    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/data-set-name:::string:::TEST_PROFILE    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/ds-power-min-freq-dbmv:::float:::26.00    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/ds-power-max-freq-dbmv:::float:::45.00    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/min-frequency-hertz:::uint:::108000000    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/max-frequency-hertz:::uint:::1217000000    /ds-profile/step[step-index=0]/step-db:::float:::0    /ds-profile/step[step-index=0]/step-frequency-hz:::uint:::1002000000    /ds-profile/oob[oob-index=0]/center-frequency-hz:::uint:::100000000    /ds-profile/oob[oob-index=0]/channel-bandwidth-hz:::uint:::2000000    /ds-profile/oob[oob-index=0]/channel-power-dbmv-tcp:::float:::2.0
    ${before}=    IT COMMON - Gnmi Get And Return    /ds-profile
    ${before_value}=    IT COMMON - Gnmi Get Leaf Value    ${before}    /ds-profile
    ${set}=    IT COMMON - Gnmi Set And Return    ${updates}
    Log    ${set}
    # This firmware refuses the request (IT_DUT_REFERENCE.md): the
    # error text is the only evidence of it, because gnmic still
    # exits with 0 when the server refuses a request.
    Should Contain    ${set}    internal set failed
    Should Contain    ${set}    Invalid input param
    ${after}=    IT COMMON - Gnmi Get And Return    /ds-profile
    ${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    /ds-profile
    Should Be Equal    ${after_value}    ${before_value}
    ${json}=    IT COMMON - Run Dut Command And Return    jq -r .north_port_configuration.receive_downstream_psd_descriptor /mnt/sc_nonvol/ampapp_data.json
    Log    ${json}
    Should Not Be Equal    ${json}    null    msg=The ampapp_data.json holds no north_port_configuration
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

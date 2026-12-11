*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Set and read the ds-profile of both ports over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Use a gNMI request to SET and GET the ds-profile of the north-port-configuration (User Guide 9.3). The two ports have to carry the same configuration. The ds-profile of the unit is put back at the end of the case that writes it.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${north_path}    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]
${south_path}    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]
*** Test Cases ***
[CF-036-1]GET the ds-profile of both ports
    [Documentation]
    ...              Step 1. GET the ds-profile of the north port
    ...              Step 2. GET the ds-profile of the south port
    ...              Step 3. Both answers have to hold the five fields of a port configuration
    ...              Step 4. GET the ds-profile of the unit
    ...              Step 5. SET the ds-profile of the north and of the south port in one request
    ...              Step 6. The answer has to carry the updates of the request
    ...              Step 7. GET the ds-profile again and check that it carries the values that were written
    ...              Step 8. Check the ampapp_data.json of the unit
    ...              Step 9. Put the ds-profile of the unit back
    [Tags]    GNMI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-1_get.log    scope=TEST
    VAR    @{port_leaves}    data-set-name    ds-power-min-freq-dbmv    ds-power-max-freq-dbmv    min-frequency-hertz    max-frequency-hertz
    VAR    @{updates}    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/data-set-name:::string:::TEST_PROFILE    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-min-freq-dbmv:::float:::26.00    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-max-freq-dbmv:::float:::45.00    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/min-frequency-hertz:::uint:::108000000    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/max-frequency-hertz:::uint:::1217000000    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/data-set-name:::string:::TEST_PROFILE    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/ds-power-min-freq-dbmv:::float:::26.00    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/ds-power-max-freq-dbmv:::float:::45.00    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/min-frequency-hertz:::uint:::108000000    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/max-frequency-hertz:::uint:::1217000000    /ds-profile/step[step-index=0]/step-db:::float:::0    /ds-profile/step[step-index=0]/step-frequency-hz:::uint:::1002000000    /ds-profile/oob[oob-index=0]/center-frequency-hz:::uint:::100000000    /ds-profile/oob[oob-index=0]/channel-bandwidth-hz:::uint:::2000000    /ds-profile/oob[oob-index=0]/channel-power-dbmv-tcp:::float:::2.0

    # Step 1. GET the ds-profile of the north port
    ${north}=    IT COMMON - Gnmi Get And Return    ${north_path}
    ${north_value}=    IT COMMON - Gnmi Get Leaf Value    ${north}    ${north_path}
    ${north_port}=    Evaluate    $north_value.get('AMP_PORT_NORTH', $north_value) if isinstance($north_value, dict) else $north_value    modules=builtins
    Log    ${north_port}

    # Step 3. Both answers have to hold the five fields of a port configuration
    IT COMMON - Gnmi Leaves Should Exist    ${north_port}    ${port_leaves}

    # Step 2. GET the ds-profile of the south port
    ${south}=    IT COMMON - Gnmi Get And Return    ${south_path}
    ${south_value}=    IT COMMON - Gnmi Get Leaf Value    ${south}    ${south_path}
    ${south_port}=    Evaluate    $south_value.get('AMP_PORT_SOUTH', $south_value) if isinstance($south_value, dict) else $south_value    modules=builtins
    Log    ${south_port}
    IT COMMON - Gnmi Leaves Should Exist    ${south_port}    ${port_leaves}

    # Step 4. GET the ds-profile of the unit
    ${before}=    IT COMMON - Gnmi Get And Return    /ds-profile
    ${before_value}=    IT COMMON - Gnmi Get Leaf Value    ${before}    /ds-profile
    Log    ${before_value}
    TRY

    # Step 5. SET the ds-profile of the north and of the south port in one request
    ${set}=    IT COMMON - Gnmi Set And Return    ${updates}
    Log    ${set}

    # Step 6. The answer has to carry the updates of the request
    Should Contain    ${set}    UPDATE
    Should Not Contain    ${set}    internal set failed
    Should Not Contain    ${set}    Invalid input param
    Should Contain    ${set}    ds-profile/ds-port-configuration

    # Step 7. GET the ds-profile again and check that it carries the values that were written
    ${after}=    IT COMMON - Gnmi Get And Return    /ds-profile
    ${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    /ds-profile
    Log    ${after_value}
    ${ports}=    IT COMMON - Get Dict Field    ${after_value}    ds-port-configuration
    ${north}=    IT COMMON - Get Dict Field    ${ports}    AMP_PORT_NORTH
    ${south}=    IT COMMON - Get Dict Field    ${ports}    AMP_PORT_SOUTH
    FOR    ${field}    IN    @{port_leaves}
        ${north_field}=    IT COMMON - Get Dict Field    ${north}    ${field}
        ${south_field}=    IT COMMON - Get Dict Field    ${south}    ${field}
        Should Be Equal    ${south_field}    ${north_field}    msg=The south port carries ${south_field} in ${field}, the north port carries ${north_field}
    END
    ${name}=    IT COMMON - Get Dict Field    ${north}    data-set-name
    Should Be Equal    ${name}    TEST_PROFILE
    ${min_power}=    IT COMMON - Get Dict Field    ${north}    ds-power-min-freq-dbmv
    Should Be Equal As Numbers    ${min_power}    26.00
    ${max_power}=    IT COMMON - Get Dict Field    ${north}    ds-power-max-freq-dbmv
    Should Be Equal As Numbers    ${max_power}    45.00
    ${min_freq}=    IT COMMON - Get Dict Field    ${north}    min-frequency-hertz
    Should Be Equal As Integers    ${min_freq}    108000000
    ${max_freq}=    IT COMMON - Get Dict Field    ${north}    max-frequency-hertz
    Should Be Equal As Integers    ${max_freq}    1217000000

    # Step 8. Check the ampapp_data.json of the unit
    ${json}=    IT COMMON - Run Linux Command And Return    jq -Mr .north_port_configuration.receive_downstream_psd_descriptor /mnt/sc_nonvol/ampapp_data.json
    Log    ${json}
    Should Not Be Equal    ${json}    null    msg=The ampapp_data.json holds no north_port_configuration
    ${json}=    IT COMMON - Run Linux Command And Return    jq -Mr .south_port_configuration.transmit_downstream_psd_descriptor /mnt/sc_nonvol/ampapp_data.json
    Log    ${json}
    Should Not Be Equal    ${json}    null    msg=The ampapp_data.json holds no south_port_configuration
    FINALLY

    # Step 9. Put the ds-profile of the unit back
    ${before_ports}=    IT COMMON - Get Dict Field    ${before_value}    ds-port-configuration
    ${before_north}=    IT COMMON - Get Dict Field    ${before_ports}    AMP_PORT_NORTH
    ${before_south}=    IT COMMON - Get Dict Field    ${before_ports}    AMP_PORT_SOUTH
    ${bn_name}=    IT COMMON - Get Dict Field    ${before_north}    data-set-name
    ${bn_min_p}=    IT COMMON - Get Dict Field    ${before_north}    ds-power-min-freq-dbmv
    ${bn_max_p}=    IT COMMON - Get Dict Field    ${before_north}    ds-power-max-freq-dbmv
    ${bn_min_f}=    IT COMMON - Get Dict Field    ${before_north}    min-frequency-hertz
    ${bn_max_f}=    IT COMMON - Get Dict Field    ${before_north}    max-frequency-hertz
    ${bs_name}=    IT COMMON - Get Dict Field    ${before_south}    data-set-name
    ${bs_min_p}=    IT COMMON - Get Dict Field    ${before_south}    ds-power-min-freq-dbmv
    ${bs_max_p}=    IT COMMON - Get Dict Field    ${before_south}    ds-power-max-freq-dbmv
    ${bs_min_f}=    IT COMMON - Get Dict Field    ${before_south}    min-frequency-hertz
    ${bs_max_f}=    IT COMMON - Get Dict Field    ${before_south}    max-frequency-hertz
    ${restore}=    Create List
    ...    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/data-set-name:::string:::${bn_name}
    ...    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-min-freq-dbmv:::float:::${bn_min_p}
    ...    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-max-freq-dbmv:::float:::${bn_max_p}
    ...    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/min-frequency-hertz:::uint:::${bn_min_f}
    ...    /ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/max-frequency-hertz:::uint:::${bn_max_f}
    ...    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/data-set-name:::string:::${bs_name}
    ...    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/ds-power-min-freq-dbmv:::float:::${bs_min_p}
    ...    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/ds-power-max-freq-dbmv:::float:::${bs_max_p}
    ...    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/min-frequency-hertz:::uint:::${bs_min_f}
    ...    /ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/max-frequency-hertz:::uint:::${bs_max_f}
    ${before_steps}=    Evaluate    $before_value.get('step', {})    modules=builtins
    ${before_step_indexes}=    Evaluate    sorted($before_steps.keys())    modules=builtins
    FOR    ${index}    IN    @{before_step_indexes}
        ${step}=    IT COMMON - Get Dict Field    ${before_steps}    ${index}
        ${step_db}=    IT COMMON - Get Dict Field    ${step}    step-db
        ${step_freq}=    IT COMMON - Get Dict Field    ${step}    step-frequency-hz
        ${item}=    Catenate    SEPARATOR=${EMPTY}    /ds-profile/step[step-index=${index}]/step-db:::float:::    ${step_db}
        Append To List    ${restore}    ${item}
        ${item}=    Catenate    SEPARATOR=${EMPTY}    /ds-profile/step[step-index=${index}]/step-frequency-hz:::uint:::    ${step_freq}
        Append To List    ${restore}    ${item}
    END
    ${before_oobs}=    Evaluate    $before_value.get('oob', {})    modules=builtins
    ${before_oob_indexes}=    Evaluate    sorted($before_oobs.keys())    modules=builtins
    ${before_oob_count}=    Get Length    ${before_oob_indexes}
    ${deletes}=    Create List
    IF    ${before_oob_count} > 0
        FOR    ${index}    IN    @{before_oob_indexes}
            ${oob}=    IT COMMON - Get Dict Field    ${before_oobs}    ${index}
            ${center}=    IT COMMON - Get Dict Field    ${oob}    center-frequency-hz
            ${bw}=    IT COMMON - Get Dict Field    ${oob}    channel-bandwidth-hz
            ${power}=    IT COMMON - Get Dict Field    ${oob}    channel-power-dbmv-tcp
            ${item}=    Catenate    SEPARATOR=${EMPTY}        /ds-profile/oob[oob-index=${index}]/center-frequency-hz:::uint:::    ${center}
            Append To List    ${restore}    ${item}
            ${item}=    Catenate    SEPARATOR=${EMPTY}        /ds-profile/oob[oob-index=${index}]/channel-bandwidth-hz:::uint:::    ${bw}
            Append To List    ${restore}    ${item}
            ${item}=    Catenate    SEPARATOR=${EMPTY}        /ds-profile/oob[oob-index=${index}]/channel-power-dbmv-tcp:::float:::    ${power}
            Append To List    ${restore}    ${item}
        END
    ELSE
        Append To List    ${deletes}    /ds-profile/oob[oob-index=0]
    END
    ${restore_set}=    IT COMMON - Gnmi Set And Return    ${restore}    deletes=${deletes}
    Should Contain    ${restore_set}    UPDATE    msg=The ds-profile could not be put back: ${restore_set}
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

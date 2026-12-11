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
[CF-037-1]Restore the factory configuration
    [Documentation]
    ...              Step 1. Read the boot id of the DUT
    ...              Step 2. Restore the factory configuration; the DUT reboots itself
    ...              Step 3. Wait until the DUT really rebooted, the boot id has to be different
    ...              Step 4. Wait until the DUT answers again
    ...              The factory state makes the two ports carry the same ds-profile; a leftover test lineup (e.g. the profiles of CF-008/CF-009) would fail the comparison of this suite
    ...              Step 5. GET the ds-profile of the south port
    ...              Step 6. GET the ds-profile of the north port
    ...              Step 7. The two have to carry the same values
    ...              Step 8. Check the ampapp_data.json of the unit
    [Tags]    CLI    WRITE    GNMI    FILE
    VAR    ${sc_log}    ${case_name}-0_factory_reset.log    scope=TEST
    VAR    @{port_leaves}    data-set-name    ds-power-min-freq-dbmv    ds-power-max-freq-dbmv    min-frequency-hertz    max-frequency-hertz

    # Step 1. Read the boot id of the DUT
    ${before}=    IT COMMON - Get DUT Boot ID

    # Step 2. Restore the factory configuration; the DUT reboots itself
    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    restore factory config    timeout=30

    # Step 3. Wait until the DUT really rebooted, the boot id has to be different
    ${after}=    IT COMMON - Wait For Dut To Have Rebooted    ${before}    timeout=1200    interval=10

    # Step 4. Wait until the DUT answers again The factory state makes the two ports carry the same ds-profile; a leftover test lineup (e.g. the profiles of CF-008/CF-009) would fail the comparison of this suite
    IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10

    # Step 5. GET the ds-profile of the south port
    ${south}=    IT COMMON - Gnmi Get And Return    ${south_path}
    ${south_value}=    IT COMMON - Gnmi Get Leaf Value    ${south}    ${south_path}
    ${south_port}=    Evaluate    $south_value.get('AMP_PORT_SOUTH', $south_value) if isinstance($south_value, dict) else $south_value    modules=builtins
    Log    ${south_port}
    IT COMMON - Gnmi Leaves Should Exist    ${south_port}    ${port_leaves}

    # Step 6. GET the ds-profile of the north port
    ${north}=    IT COMMON - Gnmi Get And Return    ${north_path}
    ${north_value}=    IT COMMON - Gnmi Get Leaf Value    ${north}    ${north_path}
    ${north_port}=    Evaluate    $north_value.get('AMP_PORT_NORTH', $north_value) if isinstance($north_value, dict) else $north_value    modules=builtins
    Log    ${north_port}
    IT COMMON - Gnmi Leaves Should Exist    ${north_port}    ${port_leaves}

    # Step 7. The two have to carry the same values
    FOR    ${field}    IN    @{port_leaves}
        ${north_field}=    IT COMMON - Get Dict Field    ${north_port}    ${field}
        ${south_field}=    IT COMMON - Get Dict Field    ${south_port}    ${field}
        Should Be Equal    ${south_field}    ${north_field}    msg=The south port carries ${south_field} in ${field}, the north port carries ${north_field}
    END

    # Step 8. Check the ampapp_data.json of the unit
    ${json}=    IT COMMON - Run Linux Command And Return    jq -Mr .south_port_configuration.transmit_downstream_psd_descriptor /mnt/sc_nonvol/ampapp_data.json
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

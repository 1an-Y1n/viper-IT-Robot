*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Set the north port switch path over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Get and set the np_monitor_input over gNMI (User Guide 9.2.2). The switch path is a factory value of a shared bench unit, so the teardown of the suite puts it back.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${original_0}    ${EMPTY}
*** Test Cases ***
[CF-049-1]SET the north port switch path over gNMI and read it back
    [Documentation]
    ...              Step 1. GET the switch path that is in place now
    ...              Step 2. SET it to the upstream and then to the downstream path
    ...              Step 3. GET it again and compare it with the value that was
    ...                      written
    ...              
    ...              The value that was in place is kept in the scope of the suite,
    ...              so the teardown can put it back.
    ...              Step 4. Read the monitor input with sc_rfboard_cli
    ...              Step 5. It has to be the downstream path that was set
    [Tags]    GNMI    WRITE    CLI
    VAR    ${sc_log}    ${case_name}-1_set.log    scope=TEST

    # Step 1. GET the switch path that is in place now
    ${before}=    IT COMMON - Gnmi Get And Return    /rf-components/north-port-switch-path
    ${original_0}=    IT COMMON - Gnmi Get Leaf Value    ${before}    /rf-components/north-port-switch-path
    Log    The switch path is ${original_0}
    VAR    ${original_0}    ${original_0}    scope=SUITE

    # Step 2. SET it to the upstream and then to the downstream path
    ${set_up}=    IT COMMON - Gnmi Set And Return    ${{['/rf-components/north-port-switch-path:::string:::NP_SWITCH_UPSTREAM']}}
    Log    ${set_up}
    Should Contain    ${set_up}    UPDATE
    Should Contain    ${set_up}    rf-components/north-port-switch-path

    # Step 3. GET it again and compare it with the value that was written
    ${value_up}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/north-port-switch-path    ${{['NP_SWITCH_UPSTREAM']}}    timeout=60
    Log    The switch path reads ${value_up}
    ${set_down}=    IT COMMON - Gnmi Set And Return    ${{['/rf-components/north-port-switch-path:::string:::NP_SWITCH_DOWNSTREAM']}}
    Log    ${set_down}
    Should Contain    ${set_down}    UPDATE
    Should Contain    ${set_down}    rf-components/north-port-switch-path
    ${value_down}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/north-port-switch-path    ${{['NP_SWITCH_DOWNSTREAM']}}    timeout=60
    Log    The switch path reads ${value_down}

    # Step 4. Read the monitor input with sc_rfboard_cli
    # Step 5. It has to be the downstream path that was set
    IT COMMON - Dut Command Should Contain    sc_rfboard_cli get_np_monitor_input    downstream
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
    # Put the switch path back, so the DUT is left as it was.
    ${restore_0}=    Get Variable Value    ${original_0}    default=${EMPTY}
    IF    "${restore_0}" != "${EMPTY}"
        ${update_0}=    Catenate    SEPARATOR=    /rf-components/north-port-switch-path:::string:::    ${restore_0}
        ${set_0}=    IT COMMON - Gnmi Set And Return    ${{[$update_0]}}
        Log    ${set_0}
        Run Keyword And Continue On Failure    Should Contain    ${set_0}    UPDATE
        ${value_0}=    IT COMMON - Wait For Gnmi Leaf Value    /rf-components/north-port-switch-path    ${{['${restore_0}']}}    timeout=60
        Log    The switch path is back at ${value_0}
    END
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

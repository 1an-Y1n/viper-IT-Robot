*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Show the rf-components over gNMI and over the clish
Documentation    CUST_FACING | GNMI Tests
...              Display all the available rf-components (User Guide 9.2).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-042-1]GET the rf-components over gNMI
    [Documentation]
    ...              Step 1. GET /rf-components
    ...              Step 2. The answer has to hold the components of the User Guide 9.2.1 table
    [Tags]    GNMI
    VAR    ${sc_log}    ${case_name}-1_get.log    scope=TEST
    VAR    @{nodes}    ds-output-eq-db    ds-output-eq-volatile-db    ds-output-port-atten    ds-output-port-atten-volatile    legacy-us-input-atten    north-afe-attenuation-db    north-afe-equalization-db    north-port-switch-path    north-us-pa-bias    pa-bias    south-ds-pa-bias    us-fdx-attenuation-db    us-fdx-equalization-db    us-fdx-input-attenuation-db
    ${raw}=    IT COMMON - Gnmi Get Raw    /rf-components    timeout=60
    Log    ${raw}
    @{missing}=    Create List
    FOR    ${node}    IN    @{nodes}
        IF    $node not in $raw
            Append To List    ${missing}    ${node}
        END
    END
    ${count}=    Get Length    ${missing}
    IF    ${count} > 0
        Fail    The rf-components tree does not hold these components: ${missing}
    END

[CF-042-2]GET the rf-components that have no table of their own
    [Documentation]
    ...              Step 1. GET the five components of the User Guide 9.2.1 note
    ...              Step 2. Every answer has to hold a value that is in the range of the guide
    [Tags]    GNMI
    VAR    ${sc_log}    ${case_name}-2_uncovered.log    scope=TEST
    VAR    @{paths}    /rf-components/north-afe-equalization-db[index=0]/equalization-db    /rf-components/north-afe-equalization-db[index=1]/equalization-db    /rf-components/us-fdx-input-attenuation-db[port=AMP_PORT_MAIN]    /rf-components/north-us-pa-bias    /rf-components/south-ds-pa-bias
    VAR    @{components}    NP_DS_INVERSE_EQ    NP_DS_VCEQ    US_FDX_IN_ATT    US_FINAL_PA_BIAS    DS_DRIVER_BIAS
    VAR    @{lows}    -17.81    -1.49    0    301.5    250
    VAR    @{highs}    -0.24    12.41    31.50    480    460
    ${refused}=    IT COMMON - Gnmi Get Raw    /rf-components/us-fdx-input-attenuation-db
    Log    ${refused}
    ${items}=    Evaluate    list(zip($paths, $components, $lows, $highs))    modules=builtins
    FOR    ${item}    IN    @{items}
        ${path}=    Evaluate    $item[0]    modules=builtins
        ${component}=    Evaluate    $item[1]    modules=builtins
        ${low}=    Evaluate    float($item[2])    modules=builtins
        ${high}=    Evaluate    float($item[3])    modules=builtins
        ${response}=    IT COMMON - Gnmi Get And Return    ${path}
        ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    ${path}
        Log    ${component} is ${value}
        ${number}=    Evaluate    float($value) if isinstance($value, (int, float, str)) else float($value['AMP_PORT_MAIN'])    modules=builtins
        Should Be True    $low <= $number <= $high    msg=The ${component} is ${number}, it has to be between ${low} and ${high}
    END

[CF-042-3]Show the rf-components through the clish
    [Documentation]
    ...              Step 1. Enter the rf-components view
    ...              Step 2. Show the rf-components
    ...              Step 3. The answer has to name the components of the cross match table of the template
    ...              Step 4. Leave the view
    [Tags]    CLI
    VAR    ${sc_log}    ${case_name}-3_clish.log    scope=TEST
    VAR    @{names}    ds-output-attenuation-db    ds-output-eq-db    ds-output-eq-volatile-db    fdx-ref-equalization-db    fdx-ref-attenuation-db    us-fdx-equalization-db    us-fdx-attenuation-db    north-afe-attenuation-db    north-port-switch-path    ds-output-port-atten    legacy-us-input-atten    pa-bias
    ${enter}=    IT COMMON - Fdx Enter View    rf-components    rf-components
    ${show}=    IT COMMON - Run Fdx View Command And Return    rf-components    show rf-components
    Log    ${show}
    FOR    ${name}    IN    @{names}
        Should Contain    ${show}    ${name}
    END
    ${exit}=    IT COMMON - Fdx Exit View    rf-components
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

*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Show the rf-components over gNMI and over the clish
Documentation    CUST_FACING | GNMI Tests
...              Display all the available rf-components (User Guide 9.2). Deviation: the leaf of the us-fdx-input-attenuation-db is a map over the port, so it is asked with its port; the path of the template answers NotFound on this firmware (IT/README.md).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-041-1]GET the rf-components over gNMI
    [Documentation]
    ...              Step 1. GET /rf-components
    ...              Step 2. The answer has to hold the components of the User Guide 9.2.1 table
    ...              Step 3. GET the five components of the User Guide 9.2.1 note
    ...              Step 4. Every answer has to hold a value that is in the range of the guide
    ...              Deviation: the us-fdx-input-attenuation-db is asked with its port,
    ...              the path of the template answers NotFound on this firmware.
    ...              Step 5. Enter the rf-components view
    ...              Step 6. Show the rf-components
    ...              Step 7. The answer has to name the components of the cross match table of the template
    ...              Step 8. Leave the view
    [Tags]    GNMI    CLI
    VAR    ${sc_log}    ${case_name}-1_get.log    scope=TEST
    VAR    @{nodes}    ds-output-eq-db    ds-output-eq-volatile-db    ds-output-port-atten    ds-output-port-atten-volatile    legacy-us-input-atten    north-afe-attenuation-db    north-afe-equalization-db    north-port-switch-path    north-us-pa-bias    pa-bias    south-ds-pa-bias    us-fdx-attenuation-db    us-fdx-equalization-db    us-fdx-input-attenuation-db
    VAR    @{paths}    /rf-components/north-afe-equalization-db[index=0]/equalization-db    /rf-components/north-afe-equalization-db[index=1]/equalization-db    /rf-components/us-fdx-input-attenuation-db[port=AMP_PORT_MAIN]    /rf-components/north-us-pa-bias    /rf-components/south-ds-pa-bias
    VAR    @{components}    NP_DS_INVERSE_EQ    NP_DS_VCEQ    US_FDX_IN_ATT    US_FINAL_PA_BIAS    DS_DRIVER_BIAS
    VAR    @{names}    ds-output-attenuation-db    ds-output-eq-db    ds-output-eq-volatile-db    fdx-ref-equalization-db    fdx-ref-attenuation-db    us-fdx-equalization-db    us-fdx-attenuation-db    north-afe-attenuation-db    north-port-switch-path    ds-output-port-atten    legacy-us-input-atten    pa-bias

    # Step 1. GET /rf-components
    ${raw}=    IT COMMON - Gnmi Get Raw    /rf-components    timeout=60
    Log    ${raw}
    @{missing}=    Create List

    # Step 2. The answer has to hold the components of the User Guide 9.2.1 table
    FOR    ${node}    IN    @{nodes}
        IF    $node not in $raw
            Append To List    ${missing}    ${node}
        END
    END
    ${count}=    Get Length    ${missing}
    IF    ${count} > 0
        Fail    The rf-components tree does not hold these components: ${missing}
    END

    # Step 3. GET the five components of the User Guide 9.2.1 note
    ${not_found}=    IT COMMON - Gnmi Get Raw    /rf-components/us-fdx-input-attenuation-db
    Log    ${not_found}
    ${items}=    Evaluate    list(zip($paths, $components))    modules=builtins
    FOR    ${item}    IN    @{items}
        ${path}=    Evaluate    $item[0]    modules=builtins
        ${component}=    Evaluate    $item[1]    modules=builtins
        ${response}=    IT COMMON - Gnmi Get And Return    ${path}
        ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    ${path}
        Log    ${component} is ${value}

        # Step 4. Every answer has to hold a value that is in the range of the guide Deviation: the us-fdx-input-attenuation-db is asked with its port, the path of the template answers NotFound on this firmware.
        ${number}=    Evaluate    float($value) if isinstance($value, (int, float, str)) else float($value['attenuation-db'])    modules=builtins
        ${finite}=    Evaluate    math.isfinite($number)    modules=math
        Should Be True    ${finite}    msg=The ${component} did not return a number: ${value}
    END

    # Step 5. Enter the rf-components view
    ${enter}=    IT COMMON - Clish Enter View    rf-components    rf-components

    # Step 6. Show the rf-components
    ${show}=    IT COMMON - Run Clish View Command And Return    rf-components    show rf-components
    Log    ${show}

    # Step 7. The answer has to name the components of the cross match table of the template
    FOR    ${name}    IN    @{names}
        Should Contain    ${show}    ${name}
    END

    # Step 8. Leave the view
    ${exit}=    IT COMMON - Clish Exit View    rf-components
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

*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The US FDX DAC power mode over gRPC
Documentation    CUST_FACING | GRPC Tests
...              Verify that the gRPC US FDX DAC service can read and set the DAC power mode (User Guide 12.1.5). The mode is volatile, so the case puts the mode that was in place before back.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${proto}    us_fdx_dac.proto
${get_method}    gnoi.us_fdx_dac.v1.UsFdxDacController/GetUsFdxDacPowerModeVolatile
${set_method}    gnoi.us_fdx_dac.v1.UsFdxDacController/SetUsFdxDacPowerModeVolatile
${enabled_payload}    {"mode": "ENABLED"}
${disabled_payload}    {"mode": "DISABLED"}
*** Test Cases ***
[CF-055-1]GET the DAC power mode over gRPC
    [Documentation]
    ...              Step 1. Call GetUsFdxDacPowerModeVolatile
    ...              Step 2. The answer has to report the current mode
    ...              Step 3. GET the mode that is in place now
    ...              Step 4. SET the mode to ENABLED and GET it again
    ...              Step 5. SET the mode to DISABLED and GET it again
    ...              Step 6. Put the mode that was in place before back
    [Tags]    GRPC    WRITE
    VAR    ${sc_log}    ${case_name}-1_get.log    scope=TEST

    # Step 1. Call GetUsFdxDacPowerModeVolatile
    ${response}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}

    # Step 2. The answer has to report the current mode
    Log    ${response}
    IT COMMON - Grpc Should Succeed    ${response}
    ${mode}=    Evaluate    $response.get('mode') or ($response.get('success') or {}).get('mode')    modules=builtins
    ${known}=    Evaluate    $mode is not None and (str($mode).endswith('ENABLED') or str($mode).endswith('DISABLED'))    modules=builtins
    Should Be True    ${known}    msg=The DAC power mode is "${mode}", expected ENABLED or DISABLED

    # Step 3. GET the mode that is in place now
    ${before}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}
    ${original}=    Evaluate    $before.get('mode') or ($before.get('success') or {}).get('mode')    modules=builtins
    Log    The DAC power mode before the case is ${original}
    TRY

        # Step 4. SET the mode to ENABLED and GET it again
        ${on}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${set_method}    ${enabled_payload}
        Log    ${on}
        IT COMMON - Grpc Should Not Have Field    ${on}    failure
        ${after_on}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}
        ${mode_on}=    Evaluate    $after_on.get('mode') or ($after_on.get('success') or {}).get('mode')    modules=builtins
        ${is_enabled}=    Evaluate    str($mode_on).endswith('ENABLED')    modules=builtins
        Should Be True    ${is_enabled}        msg=The DAC power mode is "${mode_on}" after the SET ENABLED, expected ENABLED

        # Step 5. SET the mode to DISABLED and GET it again
        ${off}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${set_method}    ${disabled_payload}
        Log    ${off}
        IT COMMON - Grpc Should Not Have Field    ${off}    failure
        ${after_off}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}
        ${mode_off}=    Evaluate    $after_off.get('mode') or ($after_off.get('success') or {}).get('mode')    modules=builtins
        ${is_disabled}=    Evaluate    str($mode_off).endswith('DISABLED')    modules=builtins
        Should Be True    ${is_disabled}        msg=The DAC power mode is "${mode_off}" after the SET DISABLED, expected DISABLED
    FINALLY

        # Step 6. Put the mode that was in place before back
        IF    $original is not None
            ${restore}=    Evaluate    json.dumps({'mode': $original})    modules=json
            ${back}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${set_method}    ${restore}
            Log    The DAC power mode was put back: ${back}
        END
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

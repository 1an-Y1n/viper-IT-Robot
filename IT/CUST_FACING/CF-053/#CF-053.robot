*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The WBFFT capture over gRPC
Documentation    CUST_FACING | GRPC Tests
...              Capture the downstream spectrum with the WBFFT capture of the template over gRPC and read the results. This image carries no wbfft data at all, so the call answers with a failure and the case reports it.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${wbfft_proto}    wbfft_capture.proto
${wbfft_method}    gnoi.wbfft.v1.WbfftCapture/GetWbfftCapture
*** Test Cases ***
[CF-053-1]Run the WBFFT capture over gRPC
    [Documentation]
    ...              Step 1. Call GetWbfftCapture with the capture configuration of the template
    ...              Step 2. The answer has to hold wbfftCaptureResults, wbfftCaptureNumber and wbfftConfigurationTime
    ...              Step 3. This image carries no wbfft data at all, so the call answers with a
    ...                      failure object and the case reports it
    [Tags]    GRPC
    VAR    ${sc_log}    ${case_name}-1_wbfft.log    scope=TEST
    VAR    ${payload}    {"wbfft_capture_configuration": {"start_frequency_hz": 0, "end_frequency_hz": 1218000000, "fft_size": 16384, "sampling_rate_hz": 1647000000, "output_format": "OutputFormat_FreqDomainPower", "windowing_mode": "WindowingMode_None", "averaging_mode": "AveragingMode_Time", "output_scale": 6, "aggregation_period_ms": 200, "sample_point": "SamplePoint_NpD", "reset_averaging_between_measurements": false, "measurement_count": 0, "measurement_rate_ms": 1, "total_measurement_duration_ms": 200}}

    # Step 1. Call GetWbfftCapture with the capture configuration of the template
    ${documents}=    IT COMMON - Grpcurl And Return Json List    ${wbfft_proto}    ${wbfft_method}    ${payload}    timeout=120
    Log    ${documents}

    # Step 3. This image carries no wbfft data at all, so the call answers with a failure object and the case reports it
    ${failures}=    Evaluate    [d['failure'] for d in $documents if isinstance(d, dict) and 'failure' in d]    modules=builtins
    IF    $failures
        Fail    The wbfft capture is not available on this image, the DUT answered: ${failures}
    END

    # Step 2. The answer has to hold wbfftCaptureResults, wbfftCaptureNumber and wbfftConfigurationTime
    ${captures}=    Evaluate    [d for d in $documents if isinstance(d, dict) and 'wbfftCaptureResults' in d]    modules=builtins
    Should Not Be Empty    ${captures}    msg=The wbfft capture did not answer with any result:\n${documents}
    ${capture}=    Evaluate    $captures[0]    modules=builtins
    IT COMMON - Grpc Field Should Exist    ${capture}    wbfftCaptureResults
    IT COMMON - Grpc Field Should Exist    ${capture}    wbfftCaptureNumber
    IT COMMON - Grpc Field Should Exist    ${capture}    wbfftConfigurationTime
    ${results}=    IT COMMON - Grpc Get Field    ${capture}    wbfftCaptureResults
    IT COMMON - Grpc Field Should Exist    ${results}    binWidthHz
    IT COMMON - Grpc Field Should Exist    ${results}    binResults
    ${bins}=    IT COMMON - Grpc Get Field    ${results}    binResults
    ${count}=    Get Length    ${bins}
    Should Be True    ${count} > 0    msg=The wbfft capture did not return any bin result:\n${capture}
    ${number}=    IT COMMON - Grpc Get Field    ${capture}    wbfftCaptureNumber
    ${is_number}=    Evaluate    isinstance($number, int) and not isinstance($number, bool)    modules=builtins
    Should Be True    ${is_number}    msg=wbfftCaptureNumber is "${number}", expected a number
    ${time}=    IT COMMON - Grpc Get Field    ${capture}    wbfftConfigurationTime
    IT COMMON - Grpc Field Should Exist    ${time}    localTimestamp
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

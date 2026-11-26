*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The DS Tracker configuration, its process and its monitor data
Documentation    CUST_FACING | DS Tracker (Ch13)
...              Verify the DS Tracker configuration, its process, its gNMI monitor data and the periodic syslog (User Guide 13). The upgrade of the binary is a step of the bench procedure: it needs an HTTP server with the dsTracker binary, so the suite starts at the configuration. This image does not carry the DS Tracker at all, so the calls answer that the tracker is not ready.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${proto}    ds_periodic_maintanence.proto
${set_method}    gnoi.ds_periodic_maintanence.v1.DownstreamPeriodicMaintanence/SetDpmConfiguration
${get_method}    gnoi.ds_periodic_maintanence.v1.DownstreamPeriodicMaintanence/GetDpmConfiguration
*** Test Cases ***
[CF-056-1]Set the DS Tracker configuration over gRPC
    [Documentation]
    ...              Step 1. Call SetDpmConfiguration with the configuration of the template
    ...              Step 2. The answer has to report a success
    ...              Step 3. GET the configuration again
    ...              Step 4. The answer has to hold the configuration that was set
    [Tags]    CUST_FACING    GRPC    WRITE
    VAR    ${sc_log}    ${case_name}-1_set.log    scope=TEST
    VAR    ${payload}    {"enabled": true, "configuration": {"period_in_seconds": 3600, "number_of_wbfft_captures": 200, "number_of_aggregation": 60, "startup_delay_seconds": 0}, "wbfft_capture_configuration": {"description": "Sample FFT config", "start_frequency_hz": 108000000, "end_frequency_hz": 1218000000, "fft_size": 16384, "sampling_rate_hz": 1647000000, "output_format": "OutputFormat_FreqDomainPower", "windowing_mode": "WindowingMode_None", "averaging_mode": "AveragingMode_Time", "output_scale": 6, "aggregation_period_ms": 200, "sample_point": "SamplePoint_NpD", "reset_averaging_between_measurements": false, "measurement_count": 0, "measurement_rate_ms": 1, "total_measurement_duration_ms": 200}, "adjustment_threshold_range": [{"min_value": 188946946, "max_value": 381364161}]}
    ${response}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${set_method}    ${payload}
    Log    ${response}
    ${failure}=    Evaluate    $response.get('failure')    modules=builtins
    IF    $failure
        Fail    The DS Tracker is not deployed on this image, the DUT answered: ${failure}
    END
    IT COMMON - Grpc Should Succeed    ${response}
    ${after}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}
    Log    ${after}
    IT COMMON - Grpc Should Succeed    ${after}
    ${enabled}=    IT COMMON - Grpc Get Field    ${after}    enabled
    Should Be True    ${enabled}    msg=The DS Tracker is not enabled after the configuration was set:\n${after}
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['configuration', 'periodInSeconds']}}    3600
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['configuration', 'numberOfWbfftCaptures']}}    200
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['configuration', 'numberOfAggregation']}}    60
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['wbfftCaptureConfiguration', 'startFrequencyHz']}}    108000000
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['wbfftCaptureConfiguration', 'endFrequencyHz']}}    1218000000
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['wbfftCaptureConfiguration', 'fftSize']}}    16384
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['wbfftCaptureConfiguration', 'samplingRateHz']}}    1647000000
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['wbfftCaptureConfiguration', 'outputScale']}}    6
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['wbfftCaptureConfiguration', 'aggregationPeriodMs']}}    200
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['wbfftCaptureConfiguration', 'totalMeasurementDurationMs']}}    200
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['adjustmentThresholdRange', 0, 'minValue']}}    188946946
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['adjustmentThresholdRange', 0, 'maxValue']}}    381364161

[CF-056-2]Read the monitor data of the DS Tracker over gNMI
    [Documentation]
    ...              Step 1. GET ds-monitor-data
    ...              Step 2. The answer has to hold the state of the tracker
    ...              Step 3. The five monitor stages have to be successful
    [Tags]    CUST_FACING    GNMI
    VAR    ${sc_log}    ${case_name}-2_monitor.log    scope=TEST
    ${raw}=    IT COMMON - Gnmi Get Raw    ds-monitor-data
    Log    ${raw}
    ${parsed}=    Evaluate    json.loads($raw) if $raw.strip().startswith('[') else None    modules=json
    IF    $parsed is None
        Fail    The DS Tracker is not deployed on this image, the gNMI server does not hold ds-monitor-data: ${raw}
    END
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${parsed}    ds-monitor-data
    ${state}=    IT COMMON - Get Dict Field    ${value}    current-loop-state-status
    Should Be Equal    ${state}    DS_TRACKER_RUNNING_ENABLED    msg=The DS Tracker reports the loop state "${state}"
    ${stages}=    IT COMMON - Get Dict Field    ${value}    ds-monitor-stage-status
    FOR    ${stage}    IN    DS_MONITOR_STAGE_1    DS_MONITOR_STAGE_2    DS_MONITOR_STAGE_3    DS_MONITOR_STAGE_4    DS_MONITOR_STAGE_5
        ${entry}=    IT COMMON - Get Dict Field    ${stages}    ${stage}
        ${ok}=    IT COMMON - Get Dict Field    ${entry}    last-stage-status
        Should Be True    ${ok}        msg=The stage ${stage} of the DS Tracker is not successful: ${entry}
    END

[CF-056-3]Check the process of the DS Tracker and its syslog
    [Documentation]
    ...              Step 1. Look for the two processes of the tracker
    ...              Step 2. Look for the periodic telemetry in the syslog
    ...              Step 3. The telemetry has to name the five stages
    [Tags]    CUST_FACING    FILE
    VAR    ${sc_log}    ${case_name}-3_process.log    scope=TEST
    ${process}=    IT COMMON - Run Dut Command And Return    ps aux | grep -i track
    Log    ${process}
    Should Contain    ${process}    dstracker-launcher.sh    msg=The launcher of the DS Tracker is not running:\n${process}
    Should Contain    ${process}    /images/ds-tracker/app/dstracker    msg=The DS Tracker itself is not running:\n${process}
    ${syslog}=    IT COMMON - Run Dut Command And Return    cat /dev/shm/syslog | grep -i 'cached DS telemetry'
    Log    ${syslog}
    FOR    ${stage}    IN    0    1    2    3    4
        Should Contain    ${syslog}    Cached DS telemetry stage:${stage}        msg=The syslog does not hold the telemetry of the stage ${stage}:\n${syslog}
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

*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The DS Tracker configuration, its process and its monitor data
Documentation    CUST_FACING | DS Tracker (Ch13)
...              Verify the DS Tracker configuration, its process, its gNMI monitor data and the periodic syslog (User Guide 13). The first case upgrades the dsTracker binary through the UpgradeDpm gRPC call (the binary sits on the firmware server), then the configuration is set. The tracker has to be running before the SET: rfimgr only accepts the configuration once the tracker sent its ready event, so the case waits for the process. The period of the configuration is 30 s instead of the 3600 s of the template: the tracker writes its telemetry once per configured period, so the first one shows up after a full period, and an hour of waiting is not what this suite is for (measured: with 30 s the five stages are true and the telemetry is in the syslog after about 90 seconds). The teardown puts the period of the template back. The 1800s cold-start wait after a reboot of the User Guide is a bench observation, not a case of this suite.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${proto}    ds_periodic_maintanence.proto
${set_method}    gnoi.ds_periodic_maintanence.v1.DownstreamPeriodicMaintanence/SetDpmConfiguration
${get_method}    gnoi.ds_periodic_maintanence.v1.DownstreamPeriodicMaintanence/GetDpmConfiguration
${template_payload}    {"enabled": true, "configuration": {"period_in_seconds": 3600, "number_of_wbfft_captures": 200, "number_of_aggregation": 60, "startup_delay_seconds": 0}, "wbfft_capture_configuration": {"description": "Sample FFT config", "start_frequency_hz": 108000000, "end_frequency_hz": 1218000000, "fft_size": 16384, "sampling_rate_hz": 1647000000, "output_format": "OutputFormat_FreqDomainPower", "windowing_mode": "WindowingMode_None", "averaging_mode": "AveragingMode_Time", "output_scale": 6, "aggregation_period_ms": 200, "sample_point": "SamplePoint_NpD", "reset_averaging_between_measurements": false, "measurement_count": 0, "measurement_rate_ms": 1, "total_measurement_duration_ms": 200}, "adjustment_threshold_range": [{"min_value": 188946946, "max_value": 381364161}]}
*** Test Cases ***
[CF-056-1]Upgrade the DS Tracker binary over gRPC
    [Documentation]
    ...              Step 1. Call UpgradeDpm with the firmware server and the checksum
    ...              Step 2. The answer has to report a success
    ...              Step 3. The launcher has to start the upgraded binary
    ...              Step 4. Wait until the DS Tracker process is running
    ...              Step 5. Call SetDpmConfiguration with the configuration of the template
    ...              Step 6. The answer has to report a success
    ...              Step 7. GET the configuration again
    ...              Step 8. The answer has to hold the configuration that was set
    ...              The period is 30 s instead of the 3600 s of the template, so that the first telemetry of the tracker shows up within a minute and a half; the teardown puts the period of the template back
    ...              Step 9. GET ds-monitor-data
    ...              Step 10. The answer has to hold the state of the tracker
    ...              Step 11. The five monitor stages have to be successful
    ...              The stages turn true when the tracker has finished a cycle: with the period of the suite that takes about a minute and a half, so the read is repeated
    ...              Step 12. Look for the two processes of the tracker
    ...              Step 13. Look for the periodic telemetry in the syslog
    ...              Step 14. The telemetry has to name the five stages
    ...              The telemetry is written once per configured period: with the period of the suite it shows up after about a minute and a half, so the read is repeated
    [Tags]    GRPC    WRITE    GNMI    FILE
    VAR    ${sc_log}    ${case_name}-0_upgrade.log    scope=TEST
    VAR    ${upgrade_payload}    {"server_address": "2001:50:7:19::111", "file_path": "/amp-dsTracker-v0.7.20-2026_09_16", "sha256_checksum": "17ffe9418627d43ff30436fef9c71588c87ccd2f74a2dd82a5037a2dd2e005fe"}
    VAR    ${upgrade_method}    gnoi.ds_periodic_maintanence.v1.DownstreamPeriodicMaintanence/UpgradeDpm
    VAR    ${payload}    {"enabled": true, "configuration": {"period_in_seconds": 30, "number_of_wbfft_captures": 200, "number_of_aggregation": 60, "startup_delay_seconds": 0}, "wbfft_capture_configuration": {"description": "Sample FFT config", "start_frequency_hz": 108000000, "end_frequency_hz": 1218000000, "fft_size": 16384, "sampling_rate_hz": 1647000000, "output_format": "OutputFormat_FreqDomainPower", "windowing_mode": "WindowingMode_None", "averaging_mode": "AveragingMode_Time", "output_scale": 6, "aggregation_period_ms": 200, "sample_point": "SamplePoint_NpD", "reset_averaging_between_measurements": false, "measurement_count": 0, "measurement_rate_ms": 1, "total_measurement_duration_ms": 200}, "adjustment_threshold_range": [{"min_value": 188946946, "max_value": 381364161}]}

    # Step 1. Call UpgradeDpm with the firmware server and the checksum
    ${response}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${upgrade_method}    ${upgrade_payload}

    # Step 2. The answer has to report a success
    Log    ${response}
    IT COMMON - Grpc Should Succeed    ${response}

    # Step 3. The launcher has to start the upgraded binary
    ${upgrade_end}=    Evaluate    time.time() + 300    modules=time
    VAR    ${upgraded}    ${FALSE}
    WHILE    $upgrade_end > time.time() and not $upgraded
        ${procs}=    IT COMMON - Run Linux Command And Return    ps aux | grep -i track
        ${upgraded}=    Evaluate    '/images/ds-tracker/app/dstracker' in $procs    modules=builtins
        IF    not $upgraded
            Log    the DS Tracker has not started after the upgrade
            Sleep    10
        END
    END
    Should Be True    ${upgraded}    msg=The DS Tracker did not start after the upgrade:\n${procs}

    # Step 4. Wait until the DS Tracker process is running
    ${ready_end}=    Evaluate    time.time() + 300    modules=time
    VAR    ${tracker_ready}    ${FALSE}
    WHILE    $ready_end > time.time() and not $tracker_ready
        ${procs}=    IT COMMON - Run Linux Command And Return    ps aux | grep -i track
        ${tracker_ready}=    Evaluate    'dstracker-launcher' in $procs or '/images/ds-tracker/' in $procs    modules=builtins
        IF    not $tracker_ready
            Log    the DS Tracker is not running yet
            Sleep    10
        END
    END
    Should Be True    ${tracker_ready}    msg=The DS Tracker is not running, the SET would be refused.

    # Step 5. Call SetDpmConfiguration with the configuration of the template
    ${response}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${set_method}    ${payload}
    Log    ${response}

    # Step 6. The answer has to report a success
    ${failure}=    Evaluate    $response.get('failure')    modules=builtins
    IF    $failure
        Fail    The DS Tracker is not ready, the DUT answered: ${failure}
    END
    IT COMMON - Grpc Should Succeed    ${response}

    # Step 7. GET the configuration again
    ${after}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}
    Log    ${after}
    IT COMMON - Grpc Should Succeed    ${after}

    # Step 8. The answer has to hold the configuration that was set The period is 30 s instead of the 3600 s of the template, so that the first telemetry of the tracker shows up within a minute and a half; the teardown puts the period of the template back
    ${enabled}=    IT COMMON - Grpc Get Field    ${after}    enabled
    Should Be True    ${enabled}    msg=The DS Tracker is not enabled after the configuration was set:\n${after}
    IT COMMON - Grpc Number Should Equal    ${after}    ${{['configuration', 'periodInSeconds']}}    30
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

    # Step 9. GET ds-monitor-data
    ${raw}=    IT COMMON - Gnmi Get Raw    ds-monitor-data
    Log    ${raw}

    # Step 10. The answer has to hold the state of the tracker
    ${parsed}=    Evaluate    json.loads($raw) if $raw.strip().startswith('[') else None    modules=json
    IF    $parsed is None
        Fail    The DS Tracker is not deployed on this image, the gNMI server does not hold ds-monitor-data: ${raw}
    END
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${parsed}    ds-monitor-data
    ${state}=    IT COMMON - Get Dict Field    ${value}    current-loop-state-status
    Should Be Equal    ${state}    DS_TRACKER_RUNNING_ENABLED    msg=The DS Tracker reports the loop state "${state}"

    # Step 11. The five monitor stages have to be successful The stages turn true when the tracker has finished a cycle: with the period of the suite that takes about a minute and a half, so the read is repeated
    ${stages_end}=    Evaluate    time.time() + 300    modules=time
    ${all_true}=    Evaluate    False    modules=builtins
    WHILE    $stages_end > time.time() and not $all_true
        ${stages}=    IT COMMON - Get Dict Field    ${value}    ds-monitor-stage-status
        ${all_true}=    Evaluate    True    modules=builtins
        FOR    ${stage}    IN    DS_MONITOR_STAGE_1    DS_MONITOR_STAGE_2    DS_MONITOR_STAGE_3    DS_MONITOR_STAGE_4    DS_MONITOR_STAGE_5
            ${entry}=    IT COMMON - Get Dict Field    ${stages}    ${stage}
            ${ok}=    IT COMMON - Get Dict Field    ${entry}    last-stage-status
            IF    not $ok
                ${all_true}=    Evaluate    False    modules=builtins
            END
        END
        IF    not $all_true
            Log    The DS Tracker has not finished a cycle yet: ${stages}
            Sleep    15
            ${raw}=    IT COMMON - Gnmi Get Raw    ds-monitor-data
            ${parsed}=    Evaluate        json.loads($raw) if $raw.strip().startswith('[') else None        modules=json
            IF    $parsed is not None
                ${value}=    IT COMMON - Gnmi Get Leaf Value    ${parsed}    ds-monitor-data
            END
        END
    END
    ${stages}=    IT COMMON - Get Dict Field    ${value}    ds-monitor-stage-status
    FOR    ${stage}    IN    DS_MONITOR_STAGE_1    DS_MONITOR_STAGE_2    DS_MONITOR_STAGE_3    DS_MONITOR_STAGE_4    DS_MONITOR_STAGE_5
        ${entry}=    IT COMMON - Get Dict Field    ${stages}    ${stage}
        ${ok}=    IT COMMON - Get Dict Field    ${entry}    last-stage-status
        Should Be True    ${ok}        msg=The stage ${stage} of the DS Tracker is not successful: ${entry}
    END

    # Step 12. Look for the two processes of the tracker
    ${process}=    IT COMMON - Run Linux Command And Return    ps aux | grep -i track
    Log    ${process}
    Should Contain    ${process}    dstracker-launcher.sh    msg=The launcher of the DS Tracker is not running:\n${process}
    Should Contain    ${process}    /images/ds-tracker/app/dstracker    msg=The DS Tracker itself is not running:\n${process}

    # Step 13. Look for the periodic telemetry in the syslog
    ${syslog_end}=    Evaluate    time.time() + 300    modules=time
    ${syslog}=    Set Variable    ${EMPTY}
    ${found}=    Evaluate    False    modules=builtins
    WHILE    $syslog_end > time.time() and not $found
        ${syslog}=    IT COMMON - Run Linux Command And Return    cat /dev/shm/syslog | grep -i 'cached DS telemetry'
        ${has_0}=    Run Keyword And Return Status    Should Contain    ${syslog}    Cached DS telemetry stage:0
        ${has_1}=    Run Keyword And Return Status    Should Contain    ${syslog}    Cached DS telemetry stage:1
        ${has_2}=    Run Keyword And Return Status    Should Contain    ${syslog}    Cached DS telemetry stage:2
        ${has_3}=    Run Keyword And Return Status    Should Contain    ${syslog}    Cached DS telemetry stage:3
        ${has_4}=    Run Keyword And Return Status    Should Contain    ${syslog}    Cached DS telemetry stage:4
        ${found}=    Evaluate    $has_0 and $has_1 and $has_2 and $has_3 and $has_4    modules=builtins
        IF    not $found
            Log    The syslog does not hold the telemetry of the five stages yet
            Sleep    15
        END
    END

    # Step 14. The telemetry has to name the five stages The telemetry is written once per configured period: with the period of the suite it shows up after about a minute and a half, so the read is repeated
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
    ${procs}=    IT COMMON - Run Linux Command And Return    ps aux | grep -i track
    IF    '/images/ds-tracker/app/dstracker' in $procs
        ${response}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${set_method}    ${template_payload}
        Log    The period of the template is put back: ${response}
        IT COMMON - Grpc Should Succeed    ${response}
    ELSE
        Log    The DS Tracker is not running, the period of the template could not be put back
    END
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

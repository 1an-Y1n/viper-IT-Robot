*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The three steps of the hardware installation over gRPC
Documentation    CUST_FACING | GRPC Tests
...              Run the three steps of the hardware installation over gRPC: the pre-alignment status, the initial configuration and the calibration. On this image the HAL refuses the port configuration and the calibration gives up on the first stage because the bench unit has no signal source; the cases report what the DUT answers.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${hw_proto}    hw_installation.proto
${pre_method}    gnoi.hw_installation.v1.HwInstallation/GetPreAlignmentStatus
${set_method}    gnoi.hw_installation.v1.HwInstallation/SetInitialConfiguration
${cal_method}    gnoi.hw_installation.v1.HwInstallation/StartCalibration
${spectrum_before}    ${NONE}
*** Test Cases ***
[CF-054-1]Read the pre-alignment status over gRPC
    [Documentation]
    ...              Step 1. Call GetPreAlignmentStatus
    ...              Step 2. The answer has to hold the eCM registration and the two input powers
    ...              Step 3. Compare the eCM registration with the one of get_pab_status
    ...              Step 4. Compare the two input powers with the two north port gNMI readings
    ...              Step 5. Read the spectrum allocation of the DUT
    ...              Step 6. Call SetInitialConfiguration with the configuration of the template
    ...              Step 7. The answer has to report a success
    ...              Step 8. Put the spectrum allocation back when the call changed it
    ...              Step 9. Call StartCalibration
    ...              Step 10. The stream has to report the progress of the stages
    ...              Step 11. Read the calibration status from the clish
    ...              Step 12. The calibration has to end in a success
    [Tags]    GRPC    CLI    GNMI    WRITE
    VAR    ${sc_log}    ${case_name}-1_pre_alignment.log    scope=TEST
    VAR    ${payload}    {"spectrum": {"downstream_begin_hz": 108000000, "downstream_end_hz": 1218000000, "legacy_upstream_begin_hz": 5000000, "legacy_upstream_end_hz": 85000000, "extended_upstream_begin_hz": 108000000, "extended_upstream_end_hz": 684000000, "description": "Default_Genesis_DDD_1.2GHz_Test_by_User", "subband_modes": [3, 3, 3]}, "downstream_profile": [{"port_type": 1, "description": "North port downstream profile", "start_frequency_hz": 120000000, "end_frequency_hz": 1002000000, "start_downstream_psd_dbmv_per_6mhz": 36.8, "end_downstream_psd_dbmv_per_6mhz": 45.0}, {"port_type": 2, "description": "South port downstream profile", "start_frequency_hz": 120000000, "end_frequency_hz": 1002000000, "start_downstream_psd_dbmv_per_6mhz": 36.8, "end_downstream_psd_dbmv_per_6mhz": 45.0}], "upstream_profile": [{"port_type": 1, "target_receive_power_dbmv_per_6_4_mhz": 6.0}, {"port_type": 2, "target_receive_power_dbmv_per_6_4_mhz": 6.0}], "north_port_afe_backoff": 3.0, "north_port_target_tcp": 35.0, "north_port_is_threshold": 4.0}

    # Step 1. Call GetPreAlignmentStatus
    ${response}=    IT COMMON - Grpcurl And Return Json    ${hw_proto}    ${pre_method}

    # Step 2. The answer has to hold the eCM registration and the two input powers
    IT COMMON - Grpc Should Succeed    ${response}
    ${registration}=    IT COMMON - Grpc Get Field    ${response}    ecmRegistration
    ${is_bool}=    Evaluate    isinstance($registration, bool)    modules=builtins
    Should Be True    ${is_bool}    msg=ecmRegistration is "${registration}", expected a boolean
    ${tcp}=    IT COMMON - Grpc Get Field    ${response}    northPortInputTcp
    ${monitor}=    IT COMMON - Grpc Get Field    ${response}    northPortMonitorDsInputTcp
    Log    The gRPC reports the eCM registration ${registration}, the north port input power ${tcp} dBmV and the monitor input power ${monitor} dBmV

    # Step 3. Compare the eCM registration with the one of get_pab_status
    ${pab}=    IT COMMON - Run Linux Command And Return    sc_cli get_pab_status
    Log    ${pab}
    ${pab_ecm}=    IT COMMON - Get Cli Field    ${pab}    eCM online
    ${consistent}=    Evaluate    bool($registration) == ($pab_ecm.strip().lower() == 'yes')    modules=builtins
    Should Be True    ${consistent}    msg=The gRPC reports the eCM registration ${registration}, get_pab_status reports "eCM online : ${pab_ecm}"

    # Step 4. Compare the two input powers with the two north port gNMI readings
    ${status}=    IT COMMON - Gnmi Get And Return    north-port-status/rx-adc-input-power-dbmv-tcp
    ${gnmi_tcp}=    IT COMMON - Gnmi Get Leaf Value    ${status}    north-port-status/rx-adc-input-power-dbmv-tcp
    ${difference}=    Evaluate    abs(float($tcp) - float($gnmi_tcp))    modules=builtins
    Should Be True    ${difference} < 1.0    msg=The gRPC reports the north port input power ${tcp} dBmV, the gNMI server reports ${gnmi_tcp} dBmV
    ${monitor_status}=    IT COMMON - Gnmi Get And Return    north-port-monitor-status/rx-adc-input-power-dbmv-tcp
    ${gnmi_monitor}=    IT COMMON - Gnmi Get Leaf Value    ${monitor_status}    north-port-monitor-status/rx-adc-input-power-dbmv-tcp
    ${monitor_difference}=    Evaluate    abs(float($monitor) - float($gnmi_monitor))    modules=builtins
    Should Be True    ${monitor_difference} < 1.0    msg=The gRPC reports the monitor input power ${monitor} dBmV, the gNMI server reports ${gnmi_monitor} dBmV

    # Step 5. Read the spectrum allocation of the DUT
    ${spectrum_before}=    IT COMMON - Run Linux Command And Return    sc_cli get_spectrum_allocation
    Log    ${spectrum_before}
    VAR    ${spectrum_before}    ${spectrum_before}    scope=SUITE

    # Step 6. Call SetInitialConfiguration with the configuration of the template
    ${response}=    IT COMMON - Grpcurl And Return Json    ${hw_proto}    ${set_method}    ${payload}
    Log    ${response}

    # Step 7. The answer has to report a success
    ${failure}=    Evaluate    $response.get('failure')    modules=builtins
    IF    $failure
        Fail    The initial configuration was refused by the DUT: ${failure}
    END
    IT COMMON - Grpc Should Succeed    ${response}

    # Step 8. Put the spectrum allocation back when the call changed it
    ${now}=    IT COMMON - Run Linux Command And Return    sc_cli get_spectrum_allocation
    ${changed}=    Evaluate    $now.strip() != $spectrum_before.strip()    modules=builtins
    IF    $changed
        ${name}=    IT COMMON - Get Cli Field    ${spectrum_before}    description
        ${restore}=    IT COMMON - Run Linux Command And Return    sc_cli set_spectrum_allocation ${name}
        Log    The spectrum allocation was put back: ${restore}
    END

    # Step 9. Call StartCalibration
    ${documents}=    IT COMMON - Grpcurl And Return Json List    ${hw_proto}    ${cal_method}    ${EMPTY}    timeout=600
    Log    ${documents}

    # Step 10. The stream has to report the progress of the stages
    ${progress}=    Evaluate    [d['progress'] for d in $documents if isinstance(d, dict) and 'progress' in d]    modules=builtins
    ${stages}=    Evaluate    [p.get('status') for p in $progress]    modules=builtins
    Log    The reported stages are ${stages}
    Should Not Be Empty    ${stages}    msg=The calibration stream did not report any stage:\n${documents}
    ${expected}=    Evaluate    ['CALIBRATION_STAGE_DS1', 'CALIBRATION_STAGE_DS2', 'CALIBRATION_STAGE_DS3', 'CALIBRATION_STAGE_US1']    modules=builtins
    ${in_order}=    Evaluate    $stages == $expected[:len($stages)]    modules=builtins
    Should Be True    ${in_order}    msg=The calibration reported the stages ${stages}, expected them in the order ${expected}

    # Step 11. Read the calibration status from the clish
    IT COMMON - Clish Enter View    configure calibration    calibration
    ${status}=    IT COMMON - Run Clish View Command And Return    calibration    show calibration-status
    Log    ${status}
    IT COMMON - Clish Exit View    calibration
    ${shown}=    Evaluate    [s for s in ('DS1', 'DS2', 'DS3', 'US1') if s in $status]    modules=builtins
    Should Not Be Empty    ${shown}    msg=The calibration status does not report any stage:\n${status}

    # Step 12. The calibration has to end in a success
    ${failures}=    Evaluate    [d['failure'] for d in $documents if isinstance(d, dict) and 'failure' in d]    modules=builtins
    IF    $failures
        Fail    The calibration did not complete, the DUT answered: ${failures}
    END
    ${successes}=    Evaluate    [d['success'] for d in $documents if isinstance(d, dict) and 'success' in d]    modules=builtins
    Should Not Be Empty    ${successes}    msg=The calibration stream did not end in a success:\n${documents}
    ${state}=    IT COMMON - Grpc Get Field    ${successes}[0]    status
    Should Be Equal    ${state}    SUCCESS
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
    # Put the spectrum allocation back, so that the DUT is left as it was.
    IF    $spectrum_before is not None
        ${now}=    IT COMMON - Run Linux Command And Return    sc_cli get_spectrum_allocation
        ${changed}=    Evaluate    $now.strip() != $spectrum_before.strip()    modules=builtins
        IF    $changed
            ${name}=    IT COMMON - Get Cli Field    ${spectrum_before}    description
            ${restore}=    IT COMMON - Run Linux Command And Return    sc_cli set_spectrum_allocation ${name}
            Log    The spectrum allocation was put back: ${restore}
        END
    END
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

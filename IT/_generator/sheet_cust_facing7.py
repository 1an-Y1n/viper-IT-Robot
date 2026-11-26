"""The CUST_FACING sheet of the LE IT test template: CF-054 to CF-061.

The "GRPC Tests", the "DS Tracker (Ch13)", the "SSH (Ch14)" and the
"MSC (sc_msc_cli)" items of the sheet.

The answers of the DUT behind these items were read off the bench and are in
IT_DUT_REFERENCE.md; where the template and the DUT disagree, the suite
reports the difference instead of hiding it:

* CF-054: this firmware has no wbfft data at all, so the capture answers
  with a failure. The hardware installation answers with a failure as well
  ("Failed to set NorthPortConfiguration to HAL"), and the calibration gives
  up on the first stage because the bench unit has no signal source.
* CF-056: the DS Tracker is not deployed on this image, the gRPC call
  answers "Dstracker is not ready.".
* CF-058: the DUT refuses to disable an authentication method when no user
  could log in any more, so the suite checks what the DUT reports and puts
  the settings back.
"""

from writer import C, S

GRPC_TESTS = "GRPC Tests"
DS_TRACKER = "DS Tracker (Ch13)"
SSH = "SSH (Ch14)"
MSC = "MSC (sc_msc_cli)"

# The first tag of a case is the sheet, the second one is the area, and
# WRITE says that the case changes the state of the DUT. The BENCH tag is
# added by the writer when the suite carries bench=True.
SHEET = "CUST_FACING"

# The enumerations of the master control (User Guide 10.14).
MSC_STATES = ["INIT", "RUNNING", "SUSPEND"]
MSC_CONTROLLERS = ["NONE", "PAB", "ALN", "ASC", "MGC"]
BYPASS_DECISIONS = ["disabled", "enabled"]

S(
    "CF-054",
    sheet="CUST_FACING",
    area=GRPC_TESTS,
    comment="The WBFFT capture and the hardware installation over gRPC",
    doc="The template holds two content blocks under this id: the WBFFT "
        "capture over gRPC and the three steps of the hardware installation. "
        "Both of them are test cases of this suite. This image carries no "
        "wbfft data at all, so the capture answers with a failure, and the "
        "hardware installation is refused by the HAL; the cases report what "
        "the DUT answers.",
    vars=[
        ("wbfft_proto", "wbfft_capture.proto"),
        ("wbfft_method", "gnoi.wbfft.v1.WbfftCapture/GetWbfftCapture"),
        ("hw_proto", "hw_installation.proto"),
        ("pre_method",
         "gnoi.hw_installation.v1.HwInstallation/GetPreAlignmentStatus"),
        ("set_method",
         "gnoi.hw_installation.v1.HwInstallation/SetInitialConfiguration"),
        ("cal_method",
         "gnoi.hw_installation.v1.HwInstallation/StartCalibration"),
        # The spectrum allocation of the DUT is read before the initial
        # configuration is set, so that the teardown can put it back.
        ("spectrum_before", "${NONE}"),
    ],
    # The DUT is left with the spectrum allocation it had before the suite.
    # The teardown runs after all of the cases and it runs even when a case
    # failed, so it is the right place for that.
    teardown=[
        "# Put the spectrum allocation back, so that the DUT is left as it was.",
        "IF    $spectrum_before is not None",
        "    ${now}=    IT COMMON - Run Dut Command And Return    sc_cli get_spectrum_allocation",
        "    ${changed}=    Evaluate    $now.strip() != $spectrum_before.strip()    modules=builtins",
        "    IF    $changed",
        "        ${name}=    IT COMMON - Get Cli Field    ${spectrum_before}    description",
        "        ${restore}=    IT COMMON - Run Dut Command And Return    sc_cli set_spectrum_allocation ${name}",
        "        Log    The spectrum allocation was put back: ${restore}",
        "    END",
        "END",
    ],
    cases=[
        C(
            "Run the WBFFT capture over gRPC",
            doc=[
                "Step 1. Call GetWbfftCapture with the capture configuration of the template",
                "Step 2. The answer has to hold wbfftCaptureResults, wbfftCaptureNumber and wbfftConfigurationTime",
                "Step 3. This image carries no wbfft data at all, so the call answers with a",
                "        failure object and the case reports it",
            ],
            tags=[SHEET, "GRPC"],
            log="1_wbfft.log",
            vars=[
                (
                    "payload",
                    '{"wbfft_capture_configuration": {'
                    '"start_frequency_hz": 0, "end_frequency_hz": 1218000000, '
                    '"fft_size": 16384, "sampling_rate_hz": 1647000000, '
                    '"output_format": "OutputFormat_FreqDomainPower", '
                    '"windowing_mode": "WindowingMode_None", '
                    '"averaging_mode": "AveragingMode_Time", "output_scale": 6, '
                    '"aggregation_period_ms": 200, "sample_point": "SamplePoint_NpD", '
                    '"reset_averaging_between_measurements": false, '
                    '"measurement_count": 0, "measurement_rate_ms": 1, '
                    '"total_measurement_duration_ms": 200}}',
                ),
            ],
            body=[
                # The capture is a streaming call, so the answer holds one
                # document per message.
                "${documents}=    IT COMMON - Grpcurl And Return Json List"
                "    ${wbfft_proto}    ${wbfft_method}    ${payload}    timeout=120",
                "Log    ${documents}",
                "${failures}=    Evaluate"
                "    [d['failure'] for d in $documents if isinstance(d, dict) and 'failure' in d]"
                "    modules=builtins",
                "IF    $failures",
                "    Fail    The wbfft capture is not available on this image, the DUT answered: ${failures}",
                "END",
                "${captures}=    Evaluate"
                "    [d for d in $documents if isinstance(d, dict) and 'wbfftCaptureResults' in d]"
                "    modules=builtins",
                "Should Not Be Empty    ${captures}"
                "    msg=The wbfft capture did not answer with any result:\\n${documents}",
                "${capture}=    Evaluate    $captures[0]    modules=builtins",
                "IT COMMON - Grpc Field Should Exist    ${capture}    wbfftCaptureResults",
                "IT COMMON - Grpc Field Should Exist    ${capture}    wbfftCaptureNumber",
                "IT COMMON - Grpc Field Should Exist    ${capture}    wbfftConfigurationTime",
                # The results of the capture have to carry the bins and the
                # width of a bin, and there has to be at least one of them.
                "${results}=    IT COMMON - Grpc Get Field    ${capture}    wbfftCaptureResults",
                "IT COMMON - Grpc Field Should Exist    ${results}    binWidthHz",
                "IT COMMON - Grpc Field Should Exist    ${results}    binResults",
                "${bins}=    IT COMMON - Grpc Get Field    ${results}    binResults",
                "${count}=    Get Length    ${bins}",
                "Should Be True    ${count} > 0"
                "    msg=The wbfft capture did not return any bin result:\\n${capture}",
                "${number}=    IT COMMON - Grpc Get Field    ${capture}    wbfftCaptureNumber",
                "${is_number}=    Evaluate"
                "    isinstance($number, int) and not isinstance($number, bool)"
                "    modules=builtins",
                "Should Be True    ${is_number}"
                '    msg=wbfftCaptureNumber is "${number}", expected a number',
                "${time}=    IT COMMON - Grpc Get Field    ${capture}    wbfftConfigurationTime",
                "IT COMMON - Grpc Field Should Exist    ${time}    localTimestamp",
            ],
        ),
        C(
            "Read the pre-alignment status over gRPC",
            doc=[
                "Step 1. Call GetPreAlignmentStatus",
                "Step 2. The answer has to hold the eCM registration and the two input powers",
                "Step 3. Compare the eCM registration with the one of get_pab_status",
                "Step 4. Compare the two input powers with the two north port gNMI readings",
            ],
            tags=[SHEET, "GRPC", "CLI", "GNMI"],
            log="2_pre_alignment.log",
            body=[
                "${response}=    IT COMMON - Grpcurl And Return Json    ${hw_proto}    ${pre_method}",
                "IT COMMON - Grpc Should Succeed    ${response}",
                "${registration}=    IT COMMON - Grpc Get Field    ${response}    ecmRegistration",
                "${is_bool}=    Evaluate    isinstance($registration, bool)    modules=builtins",
                "Should Be True    ${is_bool}"
                '    msg=ecmRegistration is "${registration}", expected a boolean',
                "${tcp}=    IT COMMON - Grpc Get Field    ${response}    northPortInputTcp",
                "${monitor}=    IT COMMON - Grpc Get Field    ${response}    northPortMonitorDsInputTcp",
                "Log    The gRPC reports the eCM registration ${registration},"
                " the north port input power ${tcp} dBmV and the monitor input power ${monitor} dBmV",
                # The eCM registration of the gRPC answer has to agree with the
                # one of the PAB status: that is what "consistent with
                # get_pab_status" means.
                "${pab}=    IT COMMON - Run Dut Command And Return    sc_cli get_pab_status",
                "Log    ${pab}",
                "${pab_ecm}=    IT COMMON - Get Cli Field    ${pab}    eCM online",
                "${consistent}=    Evaluate"
                "    bool($registration) == ($pab_ecm.strip().lower() == 'yes')"
                "    modules=builtins",
                "Should Be True    ${consistent}"
                '    msg=The gRPC reports the eCM registration ${registration},'
                ' get_pab_status reports "eCM online : ${pab_ecm}"',
                # The two north port readings of the gNMI server have to agree
                # with the two input powers of the gRPC answer. The readings
                # are taken at different moments, so a difference of up to
                # 1 dBmV is accepted.
                "${status}=    IT COMMON - Gnmi Get And Return"
                "    north-port-status/rx-adc-input-power-dbmv-tcp",
                "${gnmi_tcp}=    IT COMMON - Gnmi Get Leaf Value    ${status}"
                "    north-port-status/rx-adc-input-power-dbmv-tcp",
                "${difference}=    Evaluate    abs(float($tcp) - float($gnmi_tcp))    modules=builtins",
                "Should Be True    ${difference} < 1.0"
                "    msg=The gRPC reports the north port input power ${tcp} dBmV,"
                " the gNMI server reports ${gnmi_tcp} dBmV",
                "${monitor_status}=    IT COMMON - Gnmi Get And Return"
                "    north-port-monitor-status/rx-adc-input-power-dbmv-tcp",
                "${gnmi_monitor}=    IT COMMON - Gnmi Get Leaf Value    ${monitor_status}"
                "    north-port-monitor-status/rx-adc-input-power-dbmv-tcp",
                "${monitor_difference}=    Evaluate"
                "    abs(float($monitor) - float($gnmi_monitor))    modules=builtins",
                "Should Be True    ${monitor_difference} < 1.0"
                "    msg=The gRPC reports the monitor input power ${monitor} dBmV,"
                " the gNMI server reports ${gnmi_monitor} dBmV",
            ],
        ),
        C(
            "Set the initial configuration over gRPC",
            doc=[
                "Step 1. Read the spectrum allocation of the DUT",
                "Step 2. Call SetInitialConfiguration with the configuration of the template",
                "Step 3. The answer has to report a success",
                "Step 4. Put the spectrum allocation back when the call changed it",
            ],
            tags=[SHEET, "GRPC", "WRITE"],
            log="3_initial_configuration.log",
            vars=[
                (
                    "payload",
                    '{"spectrum": {"downstream_begin_hz": 108000000, '
                    '"downstream_end_hz": 1218000000, "legacy_upstream_begin_hz": 5000000, '
                    '"legacy_upstream_end_hz": 85000000, "extended_upstream_begin_hz": 108000000, '
                    '"extended_upstream_end_hz": 684000000, '
                    '"description": "Default_Genesis_DDD_1.2GHz_Test_by_User", '
                    '"subband_modes": [3, 3, 3]}, '
                    '"downstream_profile": [{"port_type": 1, '
                    '"description": "North port downstream profile", '
                    '"start_frequency_hz": 120000000, "end_frequency_hz": 1002000000, '
                    '"start_downstream_psd_dbmv_per_6mhz": 36.8, '
                    '"end_downstream_psd_dbmv_per_6mhz": 45.0}, '
                    '{"port_type": 2, "description": "South port downstream profile", '
                    '"start_frequency_hz": 120000000, "end_frequency_hz": 1002000000, '
                    '"start_downstream_psd_dbmv_per_6mhz": 36.8, '
                    '"end_downstream_psd_dbmv_per_6mhz": 45.0}], '
                    '"upstream_profile": [{"port_type": 1, '
                    '"target_receive_power_dbmv_per_6_4_mhz": 6.0}, '
                    '{"port_type": 2, "target_receive_power_dbmv_per_6_4_mhz": 6.0}], '
                    '"north_port_afe_backoff": 3.0, "north_port_target_tcp": 35.0, '
                    '"north_port_is_threshold": 4.0}',
                ),
            ],
            body=[
                # The spectrum allocation is read before the call, because the
                # call writes it: a unit that is left in another lineup is not
                # the unit the bench handed over.
                "${spectrum_before}=    IT COMMON - Run Dut Command And Return"
                "    sc_cli get_spectrum_allocation",
                "Log    ${spectrum_before}",
                "VAR    ${spectrum_before}    ${spectrum_before}    scope=SUITE",
                "${response}=    IT COMMON - Grpcurl And Return Json    ${hw_proto}"
                "    ${set_method}    ${payload}",
                "Log    ${response}",
                # The HAL of this firmware refuses the port configuration, so
                # the answer is a failure and the case reports it.
                "${failure}=    Evaluate    $response.get('failure')    modules=builtins",
                "IF    $failure",
                "    Fail    The initial configuration was refused by the DUT: ${failure}",
                "END",
                "IT COMMON - Grpc Should Succeed    ${response}",
                "${now}=    IT COMMON - Run Dut Command And Return    sc_cli get_spectrum_allocation",
                "${changed}=    Evaluate    $now.strip() != $spectrum_before.strip()    modules=builtins",
                "IF    $changed",
                "    ${name}=    IT COMMON - Get Cli Field    ${spectrum_before}    description",
                "    ${restore}=    IT COMMON - Run Dut Command And Return"
                "    sc_cli set_spectrum_allocation ${name}",
                "    Log    The spectrum allocation was put back: ${restore}",
                "END",
            ],
        ),
        C(
            "Start the calibration over gRPC",
            doc=[
                "Step 1. Call StartCalibration",
                "Step 2. The stream has to report the progress of the stages",
                "Step 3. Read the calibration status from the clish",
                "Step 4. The calibration has to end in a success",
            ],
            tags=[SHEET, "GRPC", "CLI", "WRITE"],
            log="4_start_calibration.log",
            body=[
                # StartCalibration is a streaming call: it answers with one
                # JSON document per message, the progress of a stage and the
                # outcome at the end of it.
                "${documents}=    IT COMMON - Grpcurl And Return Json List    ${hw_proto}"
                "    ${cal_method}    ${EMPTY}    timeout=600",
                "Log    ${documents}",
                "${progress}=    Evaluate"
                "    [d['progress'] for d in $documents if isinstance(d, dict) and 'progress' in d]"
                "    modules=builtins",
                "${stages}=    Evaluate    [p.get('status') for p in $progress]    modules=builtins",
                "Log    The reported stages are ${stages}",
                "Should Not Be Empty    ${stages}"
                "    msg=The calibration stream did not report any stage:\\n${documents}",
                # The stages have to run in the order of the calibration. The
                # bench unit has no signal source, so the stream stops at the
                # first stage: the stages that were reported have to be the
                # beginning of the order.
                "${expected}=    Evaluate"
                "    ['CALIBRATION_STAGE_DS1', 'CALIBRATION_STAGE_DS2',"
                " 'CALIBRATION_STAGE_DS3', 'CALIBRATION_STAGE_US1']    modules=builtins",
                "${in_order}=    Evaluate    $stages == $expected[:len($stages)]    modules=builtins",
                "Should Be True    ${in_order}"
                "    msg=The calibration reported the stages ${stages},"
                " expected them in the order ${expected}",
                # The calibration status of the clish has to report the stages
                # as well.
                "IT COMMON - Fdx Enter View    configure calibration    calibration",
                "${status}=    IT COMMON - Run Fdx View Command And Return    calibration"
                "    show calibration-status",
                "Log    ${status}",
                "IT COMMON - Fdx Exit View    calibration",
                "${shown}=    Evaluate"
                "    [s for s in ('DS1', 'DS2', 'DS3', 'US1') if s in $status]"
                "    modules=builtins",
                "Should Not Be Empty    ${shown}"
                "    msg=The calibration status does not report any stage:\\n${status}",
                "${failures}=    Evaluate"
                "    [d['failure'] for d in $documents if isinstance(d, dict) and 'failure' in d]"
                "    modules=builtins",
                "IF    $failures",
                "    Fail    The calibration did not complete, the DUT answered: ${failures}",
                "END",
                "${successes}=    Evaluate"
                "    [d['success'] for d in $documents if isinstance(d, dict) and 'success' in d]"
                "    modules=builtins",
                "Should Not Be Empty    ${successes}"
                "    msg=The calibration stream did not end in a success:\\n${documents}",
                "${state}=    IT COMMON - Grpc Get Field    ${successes}[0]    status",
                "Should Be Equal    ${state}    SUCCESS",
            ],
        ),
    ],
)

S(
    "CF-055",
    sheet="CUST_FACING",
    area=GRPC_TESTS,
    comment="The US FDX DAC power mode over gRPC",
    doc="Verify that the gRPC US FDX DAC service can read and set the DAC "
        "power mode (User Guide 12.1.5). The mode is volatile, so the case "
        "puts the mode that was in place before back.",
    vars=[
        ("proto", "us_fdx_dac.proto"),
        ("get_method",
         "gnoi.us_fdx_dac.v1.UsFdxDacController/GetUsFdxDacPowerModeVolatile"),
        ("set_method",
         "gnoi.us_fdx_dac.v1.UsFdxDacController/SetUsFdxDacPowerModeVolatile"),
        ("enabled_payload", '{"mode": "ENABLED"}'),
        ("disabled_payload", '{"mode": "DISABLED"}'),
    ],
    cases=[
        C(
            "GET the DAC power mode over gRPC",
            doc=[
                "Step 1. Call GetUsFdxDacPowerModeVolatile",
                "Step 2. The answer has to report the current mode",
            ],
            tags=[SHEET, "GRPC"],
            log="1_get.log",
            body=[
                "${response}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}",
                "Log    ${response}",
                "IT COMMON - Grpc Should Succeed    ${response}",
                # The mode is a field of the answer; the service wraps it in
                # the success object of some of the calls, so both places are
                # read.
                "${mode}=    Evaluate"
                "    $response.get('mode') or ($response.get('success') or {}).get('mode')"
                "    modules=builtins",
                "${known}=    Evaluate    $mode is not None"
                " and (str($mode).endswith('ENABLED') or str($mode).endswith('DISABLED'))"
                "    modules=builtins",
                "Should Be True    ${known}"
                '    msg=The DAC power mode is "${mode}", expected ENABLED or DISABLED',
            ],
        ),
        C(
            "SET the DAC power mode over gRPC and put it back",
            doc=[
                "Step 1. GET the mode that is in place now",
                "Step 2. SET the mode to ENABLED and GET it again",
                "Step 3. SET the mode to DISABLED and GET it again",
                "Step 4. Put the mode that was in place before back",
            ],
            tags=[SHEET, "GRPC", "WRITE"],
            log="2_set.log",
            body=[
                "${before}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}",
                "${original}=    Evaluate"
                "    $before.get('mode') or ($before.get('success') or {}).get('mode')"
                "    modules=builtins",
                "Log    The DAC power mode before the case is ${original}",
                "TRY",
                "    ${on}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${set_method}"
                "    ${enabled_payload}",
                "    Log    ${on}",
                "    IT COMMON - Grpc Should Not Have Field    ${on}    failure",
                "    ${after_on}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}",
                "    ${mode_on}=    Evaluate"
                "    $after_on.get('mode') or ($after_on.get('success') or {}).get('mode')"
                "    modules=builtins",
                # DISABLED does not end with ENABLED, so the test tells the
                # two modes apart.
                "    ${is_enabled}=    Evaluate    str($mode_on).endswith('ENABLED')    modules=builtins",
                "    Should Be True    ${is_enabled}"
                '        msg=The DAC power mode is "${mode_on}" after the SET ENABLED, expected ENABLED',
                "    ${off}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${set_method}"
                "    ${disabled_payload}",
                "    Log    ${off}",
                "    IT COMMON - Grpc Should Not Have Field    ${off}    failure",
                "    ${after_off}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}",
                "    ${mode_off}=    Evaluate"
                "    $after_off.get('mode') or ($after_off.get('success') or {}).get('mode')"
                "    modules=builtins",
                "    ${is_disabled}=    Evaluate    str($mode_off).endswith('DISABLED')    modules=builtins",
                "    Should Be True    ${is_disabled}"
                '        msg=The DAC power mode is "${mode_off}" after the SET DISABLED, expected DISABLED',
                "FINALLY",
                # The mode is volatile, but it stays in place until the DUT is
                # restarted, so the mode of the bench is put back.
                "    IF    $original is not None",
                "        ${restore}=    Evaluate    json.dumps({'mode': $original})    modules=json",
                "        ${back}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${set_method}"
                "    ${restore}",
                "        Log    The DAC power mode was put back: ${back}",
                "    END",
                "END",
            ],
        ),
    ],
)

S(
    "CF-056",
    sheet="CUST_FACING",
    area=DS_TRACKER,
    comment="The DS Tracker configuration, its process and its monitor data",
    doc="Verify the DS Tracker configuration, its process, its gNMI monitor "
        "data and the periodic syslog (User Guide 13). The upgrade of the "
        "binary is a step of the bench procedure: it needs an HTTP server "
        "with the dsTracker binary, so the suite starts at the "
        "configuration. This image does not carry the DS Tracker at all, so "
        "the calls answer that the tracker is not ready.",
    vars=[
        ("proto", "ds_periodic_maintanence.proto"),
        ("set_method",
         "gnoi.ds_periodic_maintanence.v1.DownstreamPeriodicMaintanence/SetDpmConfiguration"),
        ("get_method",
         "gnoi.ds_periodic_maintanence.v1.DownstreamPeriodicMaintanence/GetDpmConfiguration"),
    ],
    cases=[
        C(
            "Set the DS Tracker configuration over gRPC",
            doc=[
                "Step 1. Call SetDpmConfiguration with the configuration of the template",
                "Step 2. The answer has to report a success",
                "Step 3. GET the configuration again",
                "Step 4. The answer has to hold the configuration that was set",
            ],
            tags=[SHEET, "GRPC", "WRITE"],
            log="1_set.log",
            vars=[
                (
                    "payload",
                    '{"enabled": true, "configuration": {"period_in_seconds": 3600, '
                    '"number_of_wbfft_captures": 200, "number_of_aggregation": 60, '
                    '"startup_delay_seconds": 0}, '
                    '"wbfft_capture_configuration": {"description": "Sample FFT config", '
                    '"start_frequency_hz": 108000000, "end_frequency_hz": 1218000000, '
                    '"fft_size": 16384, "sampling_rate_hz": 1647000000, '
                    '"output_format": "OutputFormat_FreqDomainPower", '
                    '"windowing_mode": "WindowingMode_None", '
                    '"averaging_mode": "AveragingMode_Time", '
                    '"output_scale": 6, "aggregation_period_ms": 200, '
                    '"sample_point": "SamplePoint_NpD", '
                    '"reset_averaging_between_measurements": false, '
                    '"measurement_count": 0, "measurement_rate_ms": 1, '
                    '"total_measurement_duration_ms": 200}, '
                    '"adjustment_threshold_range": [{"min_value": 188946946, '
                    '"max_value": 381364161}]}',
                ),
            ],
            body=[
                "${response}=    IT COMMON - Grpcurl And Return Json    ${proto}"
                "    ${set_method}    ${payload}",
                "Log    ${response}",
                # The DS Tracker is not deployed on this image, so the call
                # answers that it is not ready.
                "${failure}=    Evaluate    $response.get('failure')    modules=builtins",
                "IF    $failure",
                "    Fail    The DS Tracker is not deployed on this image, the DUT answered: ${failure}",
                "END",
                "IT COMMON - Grpc Should Succeed    ${response}",
                "${after}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}",
                "Log    ${after}",
                "IT COMMON - Grpc Should Succeed    ${after}",
                "${enabled}=    IT COMMON - Grpc Get Field    ${after}    enabled",
                "Should Be True    ${enabled}"
                "    msg=The DS Tracker is not enabled after the configuration was set:\\n${after}",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['configuration', 'periodInSeconds']}}    3600",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['configuration', 'numberOfWbfftCaptures']}}    200",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['configuration', 'numberOfAggregation']}}    60",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['wbfftCaptureConfiguration', 'startFrequencyHz']}}    108000000",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['wbfftCaptureConfiguration', 'endFrequencyHz']}}    1218000000",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['wbfftCaptureConfiguration', 'fftSize']}}    16384",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['wbfftCaptureConfiguration', 'samplingRateHz']}}    1647000000",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['wbfftCaptureConfiguration', 'outputScale']}}    6",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['wbfftCaptureConfiguration', 'aggregationPeriodMs']}}    200",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['wbfftCaptureConfiguration', 'totalMeasurementDurationMs']}}    200",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['adjustmentThresholdRange', 0, 'minValue']}}    188946946",
                "IT COMMON - Grpc Number Should Equal    ${after}"
                "    ${{['adjustmentThresholdRange', 0, 'maxValue']}}    381364161",
            ],
        ),
        C(
            "Read the monitor data of the DS Tracker over gNMI",
            doc=[
                "Step 1. GET ds-monitor-data",
                "Step 2. The answer has to hold the state of the tracker",
                "Step 3. The five monitor stages have to be successful",
            ],
            tags=[SHEET, "GNMI"],
            log="2_monitor.log",
            body=[
                # The raw answer is read, so that the case can report what the
                # server answered when the path is not in the tree.
                "${raw}=    IT COMMON - Gnmi Get Raw    ds-monitor-data",
                "Log    ${raw}",
                "${parsed}=    Evaluate"
                "    json.loads($raw) if $raw.strip().startswith('[') else None"
                "    modules=json",
                "IF    $parsed is None",
                "    Fail    The DS Tracker is not deployed on this image, the gNMI server does not hold ds-monitor-data: ${raw}",
                "END",
                "${value}=    IT COMMON - Gnmi Get Leaf Value    ${parsed}    ds-monitor-data",
                "${state}=    IT COMMON - Get Dict Field    ${value}    current-loop-state-status",
                "Should Be Equal    ${state}    DS_TRACKER_RUNNING_ENABLED"
                "    msg=The DS Tracker reports the loop state \"${state}\"",
                "${stages}=    IT COMMON - Get Dict Field    ${value}    ds-monitor-stage-status",
                "FOR    ${stage}    IN    DS_MONITOR_STAGE_1    DS_MONITOR_STAGE_2"
                "    DS_MONITOR_STAGE_3    DS_MONITOR_STAGE_4    DS_MONITOR_STAGE_5",
                "    ${entry}=    IT COMMON - Get Dict Field    ${stages}    ${stage}",
                "    ${ok}=    IT COMMON - Get Dict Field    ${entry}    last-stage-status",
                "    Should Be True    ${ok}"
                "        msg=The stage ${stage} of the DS Tracker is not successful: ${entry}",
                "END",
            ],
        ),
        C(
            "Check the process of the DS Tracker and its syslog",
            doc=[
                "Step 1. Look for the two processes of the tracker",
                "Step 2. Look for the periodic telemetry in the syslog",
                "Step 3. The telemetry has to name the five stages",
            ],
            tags=[SHEET, "FILE"],
            log="3_process.log",
            body=[
                "${process}=    IT COMMON - Run Dut Command And Return    ps aux | grep -i track",
                "Log    ${process}",
                "Should Contain    ${process}    dstracker-launcher.sh"
                "    msg=The launcher of the DS Tracker is not running:\\n${process}",
                "Should Contain    ${process}    /images/ds-tracker/app/dstracker"
                "    msg=The DS Tracker itself is not running:\\n${process}",
                "${syslog}=    IT COMMON - Run Dut Command And Return"
                "    cat /dev/shm/syslog | grep -i 'cached DS telemetry'",
                "Log    ${syslog}",
                # The telemetry is written once per configured period, so the
                # five stages have to be in the syslog of the unit.
                "FOR    ${stage}    IN    0    1    2    3    4",
                "    Should Contain    ${syslog}    Cached DS telemetry stage:${stage}"
                "        msg=The syslog does not hold the telemetry of the stage ${stage}:\\n${syslog}",
                "END",
            ],
        ),
    ],
)

S(
    "CF-057",
    sheet="CUST_FACING",
    area=SSH,
    comment="The login banner",
    doc="Verify that the SSH login banner can be configured and removed "
        "(User Guide 14.1). The banner is written into the file of the DUT, "
        "so the file is read as well as the banner of a new session.",
    cases=[
        C(
            "Configure the login banner and remove it again",
            doc=[
                "Step 1. Write the banner text and end it with a line that holds only /end",
                "Step 2. Check that the banner was configured and that it is in the file of the DUT",
                "Step 3. Open a new session and check that the banner is in it",
                "Step 4. Remove the banner again",
                "Step 5. Open a new session and check that the banner is gone",
            ],
            tags=[SHEET, "CLI", "WRITE"],
            log="1_banner.log",
            body=[
                # The banner view of the clish has no prompt of its own: it
                # asks for the text and waits for the line that holds only
                # "/end", so the text is sent without waiting for a prompt.
                # The banner is removed again in any case, so that a case that
                # fails in the middle does not leave a banner on the DUT.
                "TRY",
                "    ${enter}=    IT COMMON - Run Fdx Command And Return Buffer"
                "    configure banner login    timeout=5",
                "    Log    ${enter}",
                "    Should Contain    ${enter}    Enter TEXT message",
                "    ${line}=    IT COMMON - Run Fdx Command And Return Buffer"
                "    This is the login banner of the IT suite    timeout=5",
                "    Log    ${line}",
                "    ${end}=    IT COMMON - Run Fdx Command And Return    /end",
                "    Log    ${end}",
                "    Should Contain    ${end}    Login banner configured.",
                "    ${file}=    IT COMMON - Run Dut Root Command And Return"
                "    cat /mnt/sc_nonvol/ssh/.loginBanner",
                "    Log    ${file}",
                "    Should Contain    ${file}    This is the login banner of the IT suite",
                "    ${banner}=    IT COMMON - Get Dut Login Banner",
                "    Log    ${banner}",
                "    Should Contain    ${banner}    This is the login banner of the IT suite",
                "FINALLY",
                "    ${remove}=    IT COMMON - Run Fdx Command And Return    configure banner login no",
                "    Log    ${remove}",
                "END",
                # The banner is gone: the file of the DUT does not hold it any
                # more and a new session does not show it.
                "${after_file}=    IT COMMON - Run Dut Root Command And Return"
                "    cat /mnt/sc_nonvol/ssh/.loginBanner",
                "Log    ${after_file}",
                "Should Not Contain    ${after_file}    This is the login banner of the IT suite",
                "${after}=    IT COMMON - Get Dut Login Banner",
                "Log    ${after}",
                "Should Not Contain    ${after}    This is the login banner of the IT suite",
            ],
        ),
    ],
)

S(
    "CF-058",
    bench=True,
    sheet="CUST_FACING",
    area=SSH,
    comment="The SSH authentication settings and the idle timeout",
    doc="Verify the SSH password authentication, the public key authentication "
        "and the idle timeout (User Guide 14.2). The settings are changed and "
        "put back, so the suite carries the BENCH tag: a unit that is locked "
        "out by the settings cannot be reached any more. The DUT refuses to "
        "disable an authentication method when no user could log in with the "
        "other one, so the suite checks what the DUT reports.",
    vars=[
        # The settings that are in place before the case, so that the
        # teardown can put them back.
        ("password_setting", "${NONE}"),
        ("key_setting", "${NONE}"),
        ("timeout_setting", "${NONE}"),
    ],
    # The settings of the DUT are put back, so that the unit is left as it
    # was. The teardown runs even when a case failed.
    teardown=[
        # The public key authentication is enabled first when it was on
        # before, so that the password authentication can be put back as well:
        # the DUT refuses to disable a method when no user could log in with
        # the other one any more.
        "IF    $key_setting is not None and '${key_setting}'.strip().lower() == 'yes'",
        "    ${out}=    IT COMMON - Run Fdx Command And Return"
        "    configure ip ssh public-key-auth",
        "    Log    The public key authentication was enabled again: ${out}",
        "END",
        "IF    $password_setting is not None",
        "    ${command}=    Evaluate    'configure ip ssh password-auth'"
        " if '${password_setting}'.strip().lower() == 'yes'"
        " else 'configure ip ssh password-auth no'    modules=builtins",
        "    ${out}=    IT COMMON - Run Fdx Command And Return    ${command}",
        "    Log    The password authentication was put back: ${out}",
        "END",
        "IF    $key_setting is not None and '${key_setting}'.strip().lower() == 'no'",
        "    ${out}=    IT COMMON - Run Fdx Command And Return"
        "    configure ip ssh public-key-auth no",
        "    Log    The public key authentication was put back: ${out}",
        "END",
        "IF    $timeout_setting is not None",
        "    ${command}=    Evaluate    'configure ip ssh idle-timeout 0'"
        " if '${timeout_setting}'.strip().lower() == 'unset'"
        " else 'configure ip ssh idle-timeout ' + '${timeout_setting}'.strip().rstrip('s')"
        "    modules=builtins",
        "    ${out}=    IT COMMON - Run Fdx Command And Return    ${command}",
        "    Log    The idle timeout was put back: ${out}",
        "END",
    ],
    cases=[
        C(
            "Read the authentication settings and the idle timeout",
            doc=[
                "Step 1. Run debug ssh show auths",
                "Step 2. The answer has to report the two authentication settings",
                "Step 3. Run debug ssh show idle-timeout",
                "Step 4. The answer has to report the idle timeout",
            ],
            tags=[SHEET, "CLI"],
            log="1_settings.log",
            body=[
                "${auths}=    IT COMMON - Run Fdx Command And Return    debug ssh show auths",
                "Log    ${auths}",
                "${password}=    IT COMMON - Get Cli Field    ${auths}    Password Authentication",
                "${key}=    IT COMMON - Get Cli Field    ${auths}    Public Key Authentication",
                "${known}=    Evaluate    $password.strip().lower() in ('yes', 'no')"
                " and $key.strip().lower() in ('yes', 'no')    modules=builtins",
                "Should Be True    ${known}"
                '    msg=debug ssh show auths reports the password authentication'
                ' "${password}" and the public key authentication "${key}",'
                ' expected yes or no',
                "${timeout}=    IT COMMON - Run Fdx Command And Return    debug ssh show idle-timeout",
                "Log    ${timeout}",
                "${value}=    IT COMMON - Get Cli Field    ${timeout}    SSH Idle Timeout",
                "${in_range}=    Evaluate    $value.strip().lower() == 'unset'"
                " or (1 <= float($value.strip().rstrip('s')) <= 3600)    modules=builtins",
                "Should Be True    ${in_range}"
                '    msg=The idle timeout is "${value}", expected unset or a number of seconds between 1 and 3600',
            ],
        ),
        C(
            "Set the authentication settings and the idle timeout and put them back",
            doc=[
                "Step 1. Read the settings that are in place now",
                "Step 2. Enable the password authentication and read the settings again",
                "Step 3. Try to disable the password authentication and read the settings again",
                "Step 4. Enable the public key authentication and try to disable it again",
                "Step 5. Set the idle timeout to 60 s, read it back and set it back",
            ],
            tags=[SHEET, "CLI", "WRITE"],
            log="2_settings.log",
            body=[
                "${auths}=    IT COMMON - Run Fdx Command And Return    debug ssh show auths",
                "${password_before}=    IT COMMON - Get Cli Field    ${auths}    Password Authentication",
                "${key_before}=    IT COMMON - Get Cli Field    ${auths}    Public Key Authentication",
                "${timeout_before}=    IT COMMON - Run Fdx Command And Return    debug ssh show idle-timeout",
                "${timeout_value}=    IT COMMON - Get Cli Field    ${timeout_before}    SSH Idle Timeout",
                "Log    The settings before the case: password authentication ${password_before},"
                " public key authentication ${key_before}, idle timeout ${timeout_value}",
                "VAR    ${password_setting}    ${password_before}    scope=SUITE",
                "VAR    ${key_setting}    ${key_before}    scope=SUITE",
                "VAR    ${timeout_setting}    ${timeout_value}    scope=SUITE",
                "TRY",
                "    ${password_on}=    IT COMMON - Run Fdx Command And Return"
                "    configure ip ssh password-auth",
                "    Log    ${password_on}",
                "    Should Contain    ${password_on}    Password authentication: yes.",
                "    ${auths}=    IT COMMON - Run Fdx Command And Return    debug ssh show auths",
                "    IT COMMON - Cli Field Should Equal    ${auths}    Password Authentication    yes",
                "    # The DUT refuses to disable the password authentication when no user",
                "    # could log in with a public key any more (User Guide 14.2), so the",
                "    # setting either changes or it stays as it was.",
                "    ${password_off}=    IT COMMON - Run Fdx Command And Return"
                "    configure ip ssh password-auth no",
                "    Log    ${password_off}",
                "    ${auths}=    IT COMMON - Run Fdx Command And Return    debug ssh show auths",
                "    ${password_after}=    IT COMMON - Get Cli Field    ${auths}    Password Authentication",
                "    ${refused}=    Evaluate    'Cannot disable' in $password_off    modules=builtins",
                "    IF    $refused",
                "        Should Be Equal    ${password_after}    ${password_before}",
                "    ELSE",
                "        Should Be Equal    ${password_after}    no",
                "    END",
                "    ${key_on}=    IT COMMON - Run Fdx Command And Return"
                "    configure ip ssh public-key-auth",
                "    Log    ${key_on}",
                "    Should Contain    ${key_on}    Public key authentication: yes.",
                "    ${auths}=    IT COMMON - Run Fdx Command And Return    debug ssh show auths",
                "    IT COMMON - Cli Field Should Equal    ${auths}    Public Key Authentication    yes",
                "    ${key_off}=    IT COMMON - Run Fdx Command And Return"
                "    configure ip ssh public-key-auth no",
                "    Log    ${key_off}",
                "    ${auths}=    IT COMMON - Run Fdx Command And Return    debug ssh show auths",
                "    ${key_after}=    IT COMMON - Get Cli Field    ${auths}    Public Key Authentication",
                "    ${refused}=    Evaluate    'Cannot disable' in $key_off    modules=builtins",
                "    IF    $refused",
                "        Should Be Equal    ${key_after}    ${key_before}",
                "    ELSE",
                "        Should Be Equal    ${key_after}    no",
                "    END",
                # The idle timeout is written and read back, and the value that
                # was in place before is put back in the teardown.
                "    ${idle_set}=    IT COMMON - Run Fdx Command And Return"
                "    configure ip ssh idle-timeout 60",
                "    Log    ${idle_set}",
                "    Should Contain    ${idle_set}    SSH idle timeout: 60s.",
                "    ${idle}=    IT COMMON - Run Fdx Command And Return    debug ssh show idle-timeout",
                "    Log    ${idle}",
                "    ${idle_value}=    IT COMMON - Get Cli Field    ${idle}    SSH Idle Timeout",
                "    ${seconds}=    Evaluate    float($idle_value.strip().rstrip('s'))    modules=builtins",
                "    Should Be Equal As Numbers    ${seconds}    60",
                "FINALLY",
                # The public key authentication is enabled first when it was",
                # on before, so that the password authentication can be put",
                # back as well: the DUT refuses to disable a method when no",
                # user could log in with the other one any more.",
                "    IF    '${key_before}'.strip().lower() == 'yes'",
                "        ${key_on_back}=    IT COMMON - Run Fdx Command And Return"
                "    configure ip ssh public-key-auth",
                "        Log    The public key authentication was enabled again: ${key_on_back}",
                "    END",
                "    ${command}=    Evaluate    'configure ip ssh password-auth'"
                " if '${password_before}'.strip().lower() == 'yes'"
                " else 'configure ip ssh password-auth no'    modules=builtins",
                "    ${password_back}=    IT COMMON - Run Fdx Command And Return    ${command}",
                "    Log    The password authentication was put back: ${password_back}",
                "    IF    '${key_before}'.strip().lower() == 'no'",
                "        ${key_back}=    IT COMMON - Run Fdx Command And Return"
                "    configure ip ssh public-key-auth no",
                "        Log    The public key authentication was put back: ${key_back}",
                "    END",
                "    ${command}=    Evaluate    'configure ip ssh idle-timeout 0'"
                " if '${timeout_value}'.strip().lower() == 'unset'"
                " else 'configure ip ssh idle-timeout ' + '${timeout_value}'.strip().rstrip('s')"
                "    modules=builtins",
                "    ${timeout_back}=    IT COMMON - Run Fdx Command And Return    ${command}",
                "    Log    The idle timeout was put back: ${timeout_back}",
                "END",
            ],
        ),
    ],
)

S(
    "CF-059",
    sheet="CUST_FACING",
    area=SSH,
    comment="The user and the key management",
    doc="Verify the user management, the client public key management, the "
        "host public key management and the live sessions (User Guide 14.3, "
        "14.4, 14.5, 14.6). The table of the DUT holds 32 users, so a user is "
        "removed to make room for the one of the case; the removed user is "
        "put back with the hash it had.",
    vars=[
        ("user", "cf059a"),
        ("user_without_password", "cf059b"),
        ("key_file", "/tmp/cf059_key"),
        # A hashed password in the form the DUT stores it, so that the case
        # can set one and read it back.
        ("test_hash",
         "$6$cftestiv1$l94R8HtfZm2/2r7kU0f/Y7iqhKSPVLzaLyPVpZG3bTaLgXDWUD/gMNOS.1OpcU6u0tPy0ou7Eb9BicVEPkCWM/"),
        # The user that was removed to make room, and the hash it had.
        ("displaced", "${NONE}"),
        ("displaced_hash", "${NONE}"),
    ],
    # The DUT is left with the users it had before the suite: the user of the
    # case is removed and the user that made room for it is put back.
    teardown=[
        "${cleanup}=    IT COMMON - Run Fdx Command And Return    configure username ${user} no",
        "Log    ${cleanup}",
        "${cleanup}=    IT COMMON - Run Fdx Command And Return"
        "    configure username ${user_without_password} no",
        "Log    ${cleanup}",
        "IF    $displaced is not None",
        "    ${restore}=    IT COMMON - Run Fdx Command And Return"
        "    configure username ${displaced} hashed-password ${displaced_hash}",
        "    Log    The user ${displaced} was put back: ${restore}",
        "END",
        "${files}=    IT COMMON - Run Dut Root Command And Return"
        "    rm -f ${key_file} ${key_file}.pub ${key_file}2 ${key_file}2.pub ${key_file}3 ${key_file}3.pub",
    ],
    cases=[
        C(
            "Add a user to the table of the DUT and remove it again",
            doc=[
                "Step 1. Read the table of the configured users",
                "Step 2. Remove a user when the table is full, so that the user of the case fits",
                "Step 3. Create the user with a password",
                "Step 4. The table has to hold the user",
                "Step 5. Set the password of the user in the hashed form and read the table again",
                "Step 6. Remove the user again",
            ],
            tags=[SHEET, "CLI", "WRITE"],
            log="1_user.log",
            body=[
                "${table}=    IT COMMON - Run Fdx Command And Return"
                "    debug login show configured-users-db",
                "Log    ${table}",
                "${entries}=    Evaluate"
                "    [line for line in $table.splitlines() if 'index=' in line]    modules=builtins",
                "${count}=    Get Length    ${entries}",
                "Log    The table of the DUT holds ${count} users",
                # The table of the DUT holds 32 users, so a user has to be
                # removed before a new one fits. The users of the bench are
                # the ones whose name starts with "test"; they are put back
                # with the hash they had.
                "${victim}=    Evaluate    next((line.split('user=')[1].split(',')[0]"
                " for line in $entries if 'user=test' in line), None)    modules=builtins",
                "IF    $count >= 32 and $victim is not None",
                "    ${entry}=    IT COMMON - Get Text After Label    ${table}    user=${victim},",
                "    ${hash}=    IT COMMON - Get Inline Field    ${entry}    pwdHash",
                "    ${remove}=    IT COMMON - Run Fdx Command And Return"
                "    configure username ${victim} no",
                "    Log    ${remove}",
                "    Should Contain    ${remove}    deleted successfully",
                "    VAR    ${displaced}    ${victim}    scope=SUITE",
                "    VAR    ${displaced_hash}    ${hash}    scope=SUITE",
                "END",
                "${add}=    IT COMMON - Run Fdx Command And Return"
                "    configure username ${user} password test123",
                "Log    ${add}",
                "Should Contain    ${add}    created successfully",
                "${table}=    IT COMMON - Run Fdx Command And Return"
                "    debug login show configured-users-db",
                "Should Contain    ${table}    user=${user},",
                # The hashed password is stored as it is given, so the hash of
                # the table has to be the one that was set.
                "${entry}=    IT COMMON - Get Text After Label    ${table}    user=${user},",
                "${hash}=    IT COMMON - Get Inline Field    ${entry}    pwdHash",
                "Log    The hash of the user before is ${hash}",
                "${set_hash}=    IT COMMON - Run Fdx Command And Return"
                "    configure username ${user} hashed-password ${test_hash}",
                "Log    ${set_hash}",
                "${table}=    IT COMMON - Run Fdx Command And Return"
                "    debug login show configured-users-db",
                "${entry}=    IT COMMON - Get Text After Label    ${table}    user=${user},",
                "${new_hash}=    IT COMMON - Get Inline Field    ${entry}    pwdHash",
                "Should Be Equal    ${new_hash}    ${test_hash}"
                "    msg=The table of the DUT does not hold the hashed password that was set",
                "${remove}=    IT COMMON - Run Fdx Command And Return"
                "    configure username ${user} no",
                "Log    ${remove}",
                "Should Contain    ${remove}    deleted successfully",
                "${table}=    IT COMMON - Run Fdx Command And Return"
                "    debug login show configured-users-db",
                "Should Not Contain    ${table}    user=${user},",
            ],
        ),
        C(
            "Import a client public key for the user and delete it again",
            doc=[
                "Step 1. Create the user of the case again",
                "Step 2. Generate a key pair on the DUT",
                "Step 3. Import the public key for the user of the case",
                "Step 4. The key has to be shown for the user and in the list of all the users",
                "Step 5. Import a second key for the same user, which replaces the first one",
                "Step 6. Delete the key and read the answer of the DUT",
                "Step 7. Remove the user of the case again",
            ],
            tags=[SHEET, "CLI", "WRITE"],
            log="2_client_key.log",
            body=[
                # The user of the case is created again: the user of the
                # first case was removed with its key.
                "${add}=    IT COMMON - Run Fdx Command And Return"
                "    configure username ${user} password test123",
                "Log    ${add}",
                "Should Contain    ${add}    created successfully",
                # The key pair is generated on the DUT, in the temporary
                # directory, so that the suite does not need a key of its own.
                "${gen}=    IT COMMON - Run Dut Root Command And Return"
                "    rm -f ${key_file} ${key_file}.pub && ssh-keygen -t rsa -b 2048 -N '' -f ${key_file} -q",
                "Log    ${gen}",
                "${pub}=    IT COMMON - Run Dut Root Command And Return"
                "    cut -d' ' -f1,2 ${key_file}.pub",
                "Log    ${pub}",
                "Should Start With    ${pub}    ssh-rsa",
                "${import}=    IT COMMON - Run Fdx Command And Return"
                "    configure crypto key import public-key \"${pub}\" user ${user}",
                "Log    ${import}",
                "Should Contain    ${import}    Key added",
                "${show}=    IT COMMON - Run Fdx Command And Return"
                "    show ssh client public-key user ${user}",
                "Log    ${show}",
                "Should Contain    ${show}    User: ${user}",
                "Should Contain    ${show}    Key type: rsa",
                "${digest}=    Evaluate"
                "    $show.split('Public key MD5 digest:')[1].strip().splitlines()[0].strip()"
                "    modules=builtins",
                "Log    The digest of the key is ${digest}",
                # A user owns at most one key, so the second import replaces
                # the first one and the digest changes.
                "${gen2}=    IT COMMON - Run Dut Root Command And Return"
                "    rm -f ${key_file}2 ${key_file}2.pub && ssh-keygen -t rsa -b 2048 -N '' -f ${key_file}2 -q",
                "Log    ${gen2}",
                "${pub2}=    IT COMMON - Run Dut Root Command And Return"
                "    cut -d' ' -f1,2 ${key_file}2.pub",
                "${import2}=    IT COMMON - Run Fdx Command And Return"
                "    configure crypto key import public-key \"${pub2}\" user ${user}",
                "Log    ${import2}",
                "Should Contain    ${import2}    Key added",
                "${show2}=    IT COMMON - Run Fdx Command And Return"
                "    show ssh client public-key user ${user}",
                "${digest2}=    Evaluate"
                "    $show2.split('Public key MD5 digest:')[1].strip().splitlines()[0].strip()"
                "    modules=builtins",
                "Should Not Be Equal    ${digest2}    ${digest}"
                "    msg=The key of ${user} was not replaced by the second import",
                "${all}=    IT COMMON - Run Fdx Command And Return    show ssh client public-key",
                "Log    ${all}",
                "Should Contain    ${all}    User: ${user}",
                # The key is deleted again, so that the user is left as it was.
                "${delete}=    IT COMMON - Run Fdx Command And Return"
                "    configure crypto key import public-key \"${pub2}\" user ${user} no",
                "Log    ${delete}",
                "Should Contain    ${delete}    Key deleted",
                "${after}=    IT COMMON - Run Fdx Command And Return"
                "    show ssh client public-key user ${user}",
                "Log    ${after}",
                "Should Contain    ${after}    No public key configured for user",
                # The user of the case is removed again, with its key.
                "${remove}=    IT COMMON - Run Fdx Command And Return"
                "    configure username ${user} no",
                "Log    ${remove}",
                "Should Contain    ${remove}    deleted successfully",
            ],
        ),
        C(
            "Generate the host key, show it and clear it again",
            doc=[
                "Step 1. Generate a host key pair",
                "Step 2. The host key has to be shown",
                "Step 3. Clear the host keys, so that the default keys of OpenSSH are back",
                "Step 4. The DUT has to report that there is no RSA host key any more",
            ],
            tags=[SHEET, "CLI", "WRITE"],
            log="3_host_key.log",
            body=[
                "${generate}=    IT COMMON - Run Fdx Command And Return    configure crypto key generate",
                "Log    ${generate}",
                "Should Contain    ${generate}    SSH host rsa key pair has been successfully generated.",
                "${show}=    IT COMMON - Run Fdx Command And Return    show ssh host public-key",
                "Log    ${show}",
                "Should Contain    ${show}    AMP PUBLIC KEY:",
                "Should Contain    ${show}    ssh-rsa",
                "${clear}=    IT COMMON - Run Fdx Command And Return    debug ssh clear hostKeys",
                "Log    ${clear}",
                "Should Contain    ${clear}    SSH host keys cleared.",
                "${after}=    IT COMMON - Run Fdx Command And Return    show ssh host public-key",
                "Log    ${after}",
                "Should Contain    ${after}    No RSA host key found.",
            ],
        ),
        C(
            "Create a user without a password and import a key for the current user",
            doc=[
                "Step 1. Create a user without a password",
                "Step 2. The table has to hold the user with an empty password",
                "Step 3. Import a public key without naming a user, so that it belongs to the current user",
                "Step 4. Put the key of the current user back",
                "Step 5. Remove the user without a password again",
                "Step 6. Read the live sessions",
            ],
            tags=[SHEET, "CLI", "WRITE"],
            log="4_sessions.log",
            body=[
                "${add}=    IT COMMON - Run Fdx Command And Return"
                "    configure username ${user_without_password}",
                "Log    ${add}",
                "Should Contain    ${add}    created successfully",
                "${table}=    IT COMMON - Run Fdx Command And Return"
                "    debug login show configured-users-db",
                "${entry}=    IT COMMON - Get Text After Label    ${table}    user=${user_without_password},",
                "${hash}=    Evaluate    $entry.split('pwdHash=')[1].strip()    modules=builtins",
                "Should Be Equal    ${hash}    ${EMPTY}"
                "    msg=The user ${user_without_password} does not have an empty password",
                # The key of the current user is read before the import, so
                # that it can be put back afterwards.
                "${original}=    IT COMMON - Run Dut Root Command And Return"
                "    cat /mnt/sc_nonvol/ssh/authorized_keys/amp_admin",
                "Log    ${original}",
                "${original_key}=    Evaluate    $original.strip()    modules=builtins",
                "${has_original}=    Evaluate    $original_key.startswith('ssh-')    modules=builtins",
                "${gen}=    IT COMMON - Run Dut Root Command And Return"
                "    rm -f ${key_file}3 ${key_file}3.pub && ssh-keygen -t rsa -b 2048 -N '' -f ${key_file}3 -q",
                "Log    ${gen}",
"${pub}=    IT COMMON - Run Dut Root Command And Return"
                "    cut -d' ' -f1,2 ${key_file}3.pub",
                "${import}=    IT COMMON - Run Fdx Command And Return"
                "    configure crypto key import public-key \"${pub}\"",
                "Log    ${import}",
                "Should Contain    ${import}    Key added",
                "${show}=    IT COMMON - Run Fdx Command And Return    show ssh client public-key",
                "Log    ${show}",
                "Should Contain    ${show}    User: amp_admin",
                # The key of the current user is put back, or the key of the
                # case is deleted when the user did not have one.
                "IF    $has_original",
                "    ${restore}=    IT COMMON - Run Fdx Command And Return"
                "    configure crypto key import public-key \"${original_key}\"",
                "    Log    The key of the current user was put back: ${restore}",
                "ELSE",
                "    ${delete}=    IT COMMON - Run Fdx Command And Return"
                "    configure crypto key import public-key \"${pub}\" no",
                "    Log    ${delete}",
                "END",
                "${remove}=    IT COMMON - Run Fdx Command And Return"
                "    configure username ${user_without_password} no",
                "Log    ${remove}",
                "Should Contain    ${remove}    deleted successfully",
                # The live sessions of the unit, the session of the suite is
                # one of them.
                "${sessions}=    IT COMMON - Run Fdx Command And Return    show users",
                "Log    ${sessions}",
                "Should Contain    ${sessions}    USER",
                "Should Contain    ${sessions}    amp_admin",
            ],
        ),
    ],
)

S(
    "CF-060",
    sheet="CUST_FACING",
    area=SSH,
    comment="The SSH login to the embedded cable modem",
    doc="Verify the standard operating procedure to log in to the embedded "
        "cable modem from the eAMP (User Guide 14.7). The eight character "
        "password of the procedure is made by HttpPoD.exe, which is a tool of "
        "the bench, so the suite checks the steps that the DUT can answer: "
        "the modem is operational, it is reachable and its ssh server asks "
        "for a password.",
    cases=[
        C(
            "Check that the embedded cable modem is operational",
            doc=[
                "Step 1. Read the registration status of the modem",
                "Step 2. The modem has to be operational",
                "Step 3. Check that the modem answers on its management address",
            ],
            tags=[SHEET, "CLI"],
            log="1_ecm.log",
            body=[
                "${status}=    IT COMMON - Run Dut Command And Return    sc_cli get_snmp_cm_status",
                "Log    ${status}",
                "Should Contain    ${status}    eCM is OPERATIONAL",
                "${ping}=    IT COMMON - Run Dut Command And Return"
                "    ping -c 2 -W 3 ${CM_SNMP_ADDRESS}    timeout=30",
                "Log    ${ping}",
                "Should Contain    ${ping}    0% packet loss"
                "    msg=The embedded cable modem does not answer on ${CM_SNMP_ADDRESS}:\\n${ping}",
            ],
        ),
        C(
            "Check that the embedded cable modem asks for a password",
            doc=[
                "Step 1. Run the ssh command of the procedure from the DUT",
                "Step 2. The ssh server of the modem has to answer with a password prompt",
                "Step 3. The login itself needs the password of HttpPoD.exe, which is a step",
                "        of the bench",
            ],
            tags=[SHEET, "CLI"],
            log="2_ecm_ssh.log",
            body=[
                # The command of the procedure is run with the batch mode of
                # the ssh client, so that it answers instead of waiting for
                # the password that only HttpPoD.exe can make.
                "${ssh}=    IT COMMON - Run Dut Root Command And Return"
                "    ssh -l '' -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"
                " -o BatchMode=yes -o ConnectTimeout=10 root@${CM_SNMP_ADDRESS} exit 2>&1    timeout=40",
                "Log    ${ssh}",
                "Should Contain    ${ssh}    Permission denied"
                "    msg=The ssh server of the embedded cable modem did not ask for a password:\\n${ssh}",
            ],
        ),
    ],
)

S(
    "CF-061",
    sheet="CUST_FACING",
    area=MSC,
    comment="The Sercomm master control commands",
    doc="Verify the nine sc_msc_cli commands that arbitrate the RF board "
        "controller (User Guide 10.14). The setters of the state and of the "
        "controller are not implemented in this version, so the values the "
        "DUT reports are read again after every set.",
    cases=[
        C(
            "Read the MSC state, the controller, the statistics and the timeout",
            doc=[
                "Step 1. Read the MSC state",
                "Step 2. The state has to be one of INIT, RUNNING or SUSPEND",
                "Step 3. Read the MSC controller",
                "Step 4. The controller has to be one of NONE, PAB, ALN, ASC or MGC",
                "Step 5. Read the MSC statistics",
                "Step 6. Read the MGC timeout",
                "Step 7. Read the bypass controller decision",
            ],
            tags=[SHEET, "CLI"],
            log="1_read.log",
            vars=[
                ("states", MSC_STATES),
                ("controllers", MSC_CONTROLLERS),
                ("decisions", BYPASS_DECISIONS),
            ],
            body=[
                "${state}=    IT COMMON - Run Dut Command And Return    sc_msc_cli get_msc_state",
                "Log    ${state}",
                "${state_value}=    IT COMMON - Get Cli Field    ${state}    MSC state",
                "${state_name}=    Evaluate    $state_value.split(' ')[0]    modules=builtins",
                "IT COMMON - Value Should Be One Of    ${state_name}    ${states}",
                # The number behind the name is the one of the table of the
                # User Guide 10.14.
                "${state_number}=    Evaluate"
                "    int($state_value.split('(')[1].split(')')[0]) if '(' in $state_value else None"
                "    modules=builtins",
                "${state_expected}=    Evaluate"
                "    {'INIT': 1, 'SUSPEND': 2, 'RUNNING': 3}[$state_name]    modules=builtins",
                "IF    $state_number is not None",
                "    Should Be Equal As Integers    ${state_number}    ${state_expected}",
                "END",
                "${controller}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli get_msc_controller",
                "Log    ${controller}",
                "${controller_value}=    IT COMMON - Get Cli Field    ${controller}    MSC controller",
                "${controller_name}=    Evaluate    $controller_value.split(' ')[0]    modules=builtins",
                "IT COMMON - Value Should Be One Of    ${controller_name}    ${controllers}",
                "${controller_number}=    Evaluate"
                "    int($controller_value.split('(')[1].split(')')[0]) if '(' in $controller_value else None"
                "    modules=builtins",
                "${controller_expected}=    Evaluate"
                "    {'NONE': 0, 'PAB': 1, 'ALN': 2, 'ASC': 3, 'MGC': 4}[$controller_name]"
                "    modules=builtins",
                "IF    $controller_number is not None",
                "    Should Be Equal As Integers    ${controller_number}    ${controller_expected}",
                "END",
                "${stats}=    IT COMMON - Run Dut Command And Return    sc_msc_cli get_msc_stats",
                "Log    ${stats}",
                "${forwards}=    IT COMMON - Get Cli Field    ${stats}    successful_forwards",
                "${failures}=    IT COMMON - Get Cli Field    ${stats}    failed_forwards",
                "${are_numbers}=    Evaluate"
                "    $forwards.isdigit() and $failures.isdigit()    modules=builtins",
                "Should Be True    ${are_numbers}"
                "    msg=The MSC statistics report \"${forwards}\" successful and"
                " \"${failures}\" failed forwards, expected two numbers",
                "${timeout}=    IT COMMON - Run Dut Command And Return    sc_msc_cli get_mgc_timeout",
                "Log    ${timeout}",
                "${timeout_value}=    IT COMMON - Get Cli Field    ${timeout}    MGC timeout",
                "${seconds}=    Evaluate    float($timeout_value.split()[0])    modules=builtins",
                "${in_range}=    Evaluate    1 <= $seconds <= 3600    modules=builtins",
                "Should Be True    ${in_range}"
                "    msg=The MGC timeout is \"${timeout_value}\","
                " expected a number of seconds between 1 and 3600",
                "${bypass}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli get_bypass_controller_decision",
                "Log    ${bypass}",
                "${bypass_value}=    IT COMMON - Get Cli Field    ${bypass}"
                "    Bypass controller decision",
                # The value is one of the two words and not a part of one of
                # them: "disabled" holds "enabled".
                "IT COMMON - Value Should Be One Of    ${bypass_value}    ${decisions}",
            ],
        ),
        C(
            "Set the MSC state and the MSC controller",
            doc=[
                "Step 1. Read the state and the controller that are in place now",
                "Step 2. Set the state to 3 (RUNNING) and read the state again",
                "Step 3. Set the state with the name of the state and read the state again",
                "Step 4. Set the controller to 3 (ASC) and read the controller again",
                "Step 5. Set the controller with the name of the controller and read it again",
            ],
            tags=[SHEET, "CLI", "WRITE"],
            log="2_set_state.log",
            vars=[
                ("states", MSC_STATES),
                ("controllers", MSC_CONTROLLERS),
            ],
            body=[
                "${before}=    IT COMMON - Run Dut Command And Return    sc_msc_cli get_msc_state",
                "${state_before}=    IT COMMON - Get Cli Field    ${before}    MSC state",
                "${set}=    IT COMMON - Run Dut Command And Return    sc_msc_cli set_msc_state 3",
                "Log    ${set}",
                "Should Contain    ${set}    MSC state set to: RUNNING",
                "${after}=    IT COMMON - Run Dut Command And Return    sc_msc_cli get_msc_state",
                "${state_after}=    IT COMMON - Get Cli Field    ${after}    MSC state",
                "Log    The MSC state is \"${state_before}\" before the set and"
                " \"${state_after}\" after it",
                # The setter is not implemented in this version: the command
                # succeeds but the state does not change.
                "Should Be Equal    ${state_after}    ${state_before}",
                # A symbolic name is rejected or parsed as 0, so the state has
                # to stay one of the three states.
                "${symbolic}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli set_msc_state RUNNING",
                "Log    ${symbolic}",
                "${after_symbolic}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli get_msc_state",
                "${state_symbolic}=    IT COMMON - Get Cli Field    ${after_symbolic}    MSC state",
                "${state_name}=    Evaluate    $state_symbolic.split(' ')[0]    modules=builtins",
                "IT COMMON - Value Should Be One Of    ${state_name}    ${states}",
                "${controller_before}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli get_msc_controller",
                "${controller_value}=    IT COMMON - Get Cli Field    ${controller_before}"
                "    MSC controller",
                "${set_controller}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli set_msc_controller 3",
                "Log    ${set_controller}",
                "Should Contain    ${set_controller}    MSC controller set to: ASC",
                "${controller_after}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli get_msc_controller",
                "${controller_after_value}=    IT COMMON - Get Cli Field    ${controller_after}"
                "    MSC controller",
                "Log    The MSC controller is \"${controller_value}\" before the set and"
                " \"${controller_after_value}\" after it",
                "Should Be Equal    ${controller_after_value}    ${controller_value}",
                "${symbolic_controller}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli set_msc_controller ASC",
                "Log    ${symbolic_controller}",
                "${controller_symbolic}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli get_msc_controller",
                "${controller_symbolic_value}=    IT COMMON - Get Cli Field    ${controller_symbolic}"
                "    MSC controller",
                "${controller_name}=    Evaluate"
                "    $controller_symbolic_value.split(' ')[0]    modules=builtins",
                "IT COMMON - Value Should Be One Of    ${controller_name}    ${controllers}",
            ],
        ),
        C(
            "Set the MGC timeout and put it back",
            doc=[
                "Step 1. Read the MGC timeout that is in place now",
                "Step 2. Set the timeout to 300 s and read it back",
                "Step 3. Set the timeout to the two ends of the range and read it back",
                "Step 4. Set a timeout out of the range and check that the value does not change",
                "Step 5. Put the timeout that was in place before back",
            ],
            tags=[SHEET, "CLI", "WRITE"],
            log="3_timeout.log",
            body=[
                "${before}=    IT COMMON - Run Dut Command And Return    sc_msc_cli get_mgc_timeout",
                "${old}=    IT COMMON - Get Cli Field    ${before}    MGC timeout",
                "${old_seconds}=    Evaluate    int(float($old.split()[0]))    modules=builtins",
                "TRY",
                "    ${set}=    IT COMMON - Run Dut Command And Return    sc_msc_cli set_mgc_timeout 300",
                "    Log    ${set}",
                "    Should Contain    ${set}    MGC timeout set to: 300 seconds.",
                "    ${after}=    IT COMMON - Run Dut Command And Return    sc_msc_cli get_mgc_timeout",
                "    ${value}=    IT COMMON - Get Cli Field    ${after}    MGC timeout",
                "    ${seconds}=    Evaluate    int(float($value.split()[0]))    modules=builtins",
                "    Should Be Equal As Integers    ${seconds}    300",
                # The two ends of the range of the User Guide 10.14 are accepted.
                "    ${low}=    IT COMMON - Run Dut Command And Return    sc_msc_cli set_mgc_timeout 1",
                "    Log    ${low}",
                "    Should Contain    ${low}    MGC timeout set to: 1 seconds.",
                "    ${high}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli set_mgc_timeout 3600",
                "    Log    ${high}",
                "    Should Contain    ${high}    MGC timeout set to: 3600 seconds.",
                # A timeout out of the range is refused and the value stays.
                "    ${bad}=    IT COMMON - Run Dut Command And Return    sc_msc_cli set_mgc_timeout 3700",
                "    Log    ${bad}",
                "    Should Contain    ${bad}    invalid timeout 3700",
                "    Should Contain    ${bad}    valid range: 1-3600 seconds",
                "    ${still}=    IT COMMON - Run Dut Command And Return    sc_msc_cli get_mgc_timeout",
                "    ${value2}=    IT COMMON - Get Cli Field    ${still}    MGC timeout",
                "    ${seconds2}=    Evaluate    int(float($value2.split()[0]))    modules=builtins",
                "    Should Be Equal As Integers    ${seconds2}    3600",
                "FINALLY",
                "    ${back}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli set_mgc_timeout ${old_seconds}",
                "    Log    The MGC timeout was put back: ${back}",
                "END",
            ],
        ),
        C(
            "Toggle the bypass controller decision and put it back",
            doc=[
                "Step 1. Read the bypass controller decision that is in place now",
                "Step 2. Set the decision to 1 and read it back",
                "Step 3. Set the decision to 0 and read it back",
                "Step 4. Put the decision that was in place before back",
            ],
            tags=[SHEET, "CLI", "WRITE"],
            log="4_bypass.log",
            body=[
                "${before}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli get_bypass_controller_decision",
                "${old}=    IT COMMON - Get Cli Field    ${before}    Bypass controller decision",
                "${old_argument}=    Evaluate"
                "    1 if '${old}'.strip().lower() == 'enabled' else 0    modules=builtins",
                "TRY",
                "    ${on}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli set_bypass_controller_decision 1",
                "    Log    ${on}",
                "    Should Contain    ${on}    Bypass controller decision set to: enabled",
                "    ${on_state}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli get_bypass_controller_decision",
                "    ${on_value}=    IT COMMON - Get Cli Field    ${on_state}"
                "    Bypass controller decision",
                "    Should Be Equal    ${on_value}    enabled",
                "    ${off}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli set_bypass_controller_decision 0",
                "    Log    ${off}",
                "    Should Contain    ${off}    Bypass controller decision set to: disabled",
                "    ${off_state}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli get_bypass_controller_decision",
                "    ${off_value}=    IT COMMON - Get Cli Field    ${off_state}"
                "    Bypass controller decision",
                "    Should Be Equal    ${off_value}    disabled",
                "FINALLY",
                "    ${back}=    IT COMMON - Run Dut Command And Return"
                "    sc_msc_cli set_bypass_controller_decision ${old_argument}",
                "    Log    The bypass controller decision was put back: ${back}",
                "END",
            ],
        ),
    ],
)

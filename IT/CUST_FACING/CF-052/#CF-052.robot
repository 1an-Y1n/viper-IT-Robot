*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The gNMI containers that have no test case of their own
Documentation    CUST_FACING | GNMI Tests
...              Verify the gNMI containers that have no dedicated test case, focusing on the field semantics (User Guide 9.5, 9.6, 9.7, 9.8, 9.13, 9.14, 9.15, 9.17). The existence of the paths is covered by CF-034, so the cases here check what the fields mean.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
&{leaf_table}    north-port-status=["downstream-equalizer-adjustment-db", "downstream-line-equalizer-coefficients", "downstream-line-equalizer-coefficients-sha256sum", "enabled", "measured-rx-adc-backoff-db", "nominal-rx-adc-backoff-db", "rx-adc-backoff-db", "rx-adc-clip-count", "rx-adc-input-power-dbmv-tcp", "rx-adc-lna-gain-db", "rx-adc-lna-gain-frozen", "rx-adc-lna-mode", "rx-adc-pga-gain-code", "upstream-pre-equalizer-coefficients", "upstream-pre-equalizer-coefficients-sha256sum"]    south-port-status=["downstream-shaping-filter-coefficients", "downstream-shaping-filter-coefficients-sha256sum", "downstream-shaping-filter-gain-db", "enabled", "measured-nc-adc-backoff-db", "measured-rx-adc-backoff-db", "nc-adc-backoff-db", "nc-adc-clip-count", "nc-adc-enabled", "nc-adc-input-power-dbmv-tcp", "nc-adc-lna-gain-db", "nc-adc-lna-gain-frozen", "nc-adc-lna-mode", "nominal-nc-adc-backoff-db", "nominal-rx-adc-backoff-db", "rx-adc-backoff-db", "rx-adc-clip-count", "rx-adc-input-power-dbmv-tcp", "rx-adc-lna-gain-db", "rx-adc-lna-gain-frozen", "rx-adc-lna-mode"]    north-port-monitor-status=["enabled", "measured-rx-adc-backoff-db", "rx-adc-clip-count", "rx-adc-input-power-dbmv-tcp", "rx-adc-lna-gain-db", "rx-adc-lna-gain-frozen", "rx-adc-lna-mode"]    system-status=["crash-status", "system-reboot-info"]    ds-monitor-data=["bad-sample-count", "current-loop-state-status", "ds-monitor-stage-status", "failed-adjustment-count", "last-accepted-adjustment-time", "last-adjustment-status", "non-quiet-data-count", "quiet-data-count", "version"]    fallback-status=["description", "fallback-happened"]    segment-allocation=["channel-count", "segment-count", "segments"]    extended-upstream-spectrum-status=["ec-convergence"]    configuration-status=["spectrum-state"]
*** Test Cases ***
[CF-052-1]GET the containers and check the leaves they carry
    [Documentation]
    ...              Step 1. GET every container of the User Guide
    ...              Step 2. Every container has to hold the leaves of its table
    ...              Step 3. GET north-port-status
    ...              Step 4. The leaves have to hold the values the User Guide
    ...                      describes: a boolean, a level, a count or a hash
    ...              Step 5. GET south-port-status
    ...              Step 6. The leaves have to hold the values the User Guide
    ...                      describes
    ...              Step 7. GET north-port-monitor-status
    ...              Step 8. The leaves have to hold the values the User Guide
    ...                      describes
    ...              Step 9. GET system-status
    ...              Step 10. The crash status has to hold a boolean
    ...              Step 11. The reboot info has to hold the reason of the last
    ...                      reboot and its code
    ...              Step 12. GET fallback-status
    ...              Step 13. The fallback has to be a boolean and the description
    ...                      a text
    ...              Step 14. GET ds-monitor-data
    ...              Step 15. The counts have to be counts and the state of the loop
    ...                      the name of a state
    ...              Step 16. Every stage of the monitor has to hold its four leaves
    ...              Step 17. GET segment-allocation
    ...              Step 18. The counts have to be counts and the number of the
    ...                      segments has to be the count of the segments
    ...              Step 19. Every segment has to hold a range and every channel of
    ...                      it a range of its own
    ...              Step 20. GET extended-upstream-spectrum-status
    ...              Step 21. Every subband has to hold the state of the echo
    ...                      cancellation, the number of the toggles and the
    ...                      parameters of it
    ...              Step 22. GET ec-measurement[measurement-type=*][subband-id=*]
    ...              Step 23. Every measurement has to hold the type of it, the
    ...                      subband it belongs to, the frequency it starts at and
    ...                      its data
    ...              
    ...              The name of the leaf that carries the start frequency is
    ...              measurement-start_frequency-hz on the DUT, while the User
    ...              Guide writes it with a blank in front of the frequency.
    ...              Step 24. GET configuration-status/spectrum-state
    ...              Step 25. The value has to be one of the four known states
    [Tags]    GNMI
    VAR    ${sc_log}    ${case_name}-1_leaves.log    scope=TEST
    VAR    @{containers}    north-port-status    south-port-status    north-port-monitor-status    system-status    ds-monitor-data    fallback-status    segment-allocation    extended-upstream-spectrum-status    configuration-status
    VAR    @{counts}    bad-sample-count    failed-adjustment-count    non-quiet-data-count    quiet-data-count
    VAR    @{stage_leaves}    failed-count    last-failure-timestamp    last-stage-status    stage
    VAR    @{types}    FREQ_DOMAIN_COEF    TIME_DOMAIN_COEF    CANCELLATION_DEPTH    ECHO_POWER_FREQ    RESIDUAL_ECHO_POWER_FREQ    DS_POWER_FREQ    US_POWER_FREQ
    VAR    @{states}    MID_SPLIT    FDX_PENDING    FDX_COARSE    FDX_FINE

    # Step 1. GET every container of the User Guide
    FOR    ${path}    IN    @{containers}
        ${response}=    IT COMMON - Gnmi Get And Return    ${path}
        ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    ${path}
        ${leaves}=    Evaluate    json.loads($leaf_table[$path])    modules=json

        # Step 2. Every container has to hold the leaves of its table
        IT COMMON - Gnmi Leaves Should Exist    ${value}    ${leaves}
        Log    ${path} holds ${leaves}
    END
    ${nested_response_0}=    IT COMMON - Gnmi Get And Return    system-status
    ${nested_value_0}=    IT COMMON - Gnmi Get Leaf Value    ${nested_response_0}    system-status
    ${nested_0}=    IT COMMON - Get Dict Field    ${nested_value_0}    crash-status
    IT COMMON - Gnmi Leaves Should Exist    ${nested_0}    ${{['crash-data-available']}}
    ${nested_response_1}=    IT COMMON - Gnmi Get And Return    system-status
    ${nested_value_1}=    IT COMMON - Gnmi Get Leaf Value    ${nested_response_1}    system-status
    ${nested_1}=    IT COMMON - Get Dict Field    ${nested_value_1}    system-reboot-info
    IT COMMON - Gnmi Leaves Should Exist    ${nested_1}    ${{['last-reboot-reason', 'reason-code']}}

    # Step 3. GET north-port-status
    ${response}=    IT COMMON - Gnmi Get And Return    north-port-status
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    north-port-status

    # Step 4. The leaves have to hold the values the User Guide describes: a boolean, a level, a count or a hash
    ${np_enabled}=    IT COMMON - Get Dict Field    ${value}    enabled
    ${np_enabled_ok}=    Evaluate    isinstance($np_enabled, bool)    modules=builtins
    Should Be True    ${np_enabled_ok}    msg=The enabled leaf of the north-port-status is ${np_enabled}, it has to be a boolean.
    ${np_rx_adc_lna_gain_frozen}=    IT COMMON - Get Dict Field    ${value}    rx-adc-lna-gain-frozen
    ${np_rx_adc_lna_gain_frozen_ok}=    Evaluate    isinstance($np_rx_adc_lna_gain_frozen, bool)    modules=builtins
    Should Be True    ${np_rx_adc_lna_gain_frozen_ok}    msg=The rx-adc-lna-gain-frozen leaf of the north-port-status is ${np_rx_adc_lna_gain_frozen}, it has to be a boolean.
    ${np_rx_adc_lna_mode}=    IT COMMON - Get Dict Field    ${value}    rx-adc-lna-mode
    ${np_rx_adc_lna_mode_ok}=    Evaluate    isinstance($np_rx_adc_lna_mode, str) and $np_rx_adc_lna_mode.startswith('LNA_MODE_')    modules=builtins
    Should Be True    ${np_rx_adc_lna_mode_ok}    msg=The rx-adc-lna-mode leaf of the north-port-status is ${np_rx_adc_lna_mode}, it has to be the name of an LNA mode.
    ${np_rx_adc_backoff_db}=    IT COMMON - Get Dict Field    ${value}    rx-adc-backoff-db
    ${np_rx_adc_backoff_db_ok}=    Evaluate    isinstance($np_rx_adc_backoff_db, (int, float)) and not isinstance($np_rx_adc_backoff_db, bool) and $np_rx_adc_backoff_db >= 0    modules=builtins
    Should Be True    ${np_rx_adc_backoff_db_ok}    msg=The rx-adc-backoff-db leaf of the north-port-status is ${np_rx_adc_backoff_db}, it has to be a level of dB.
    ${np_rx_adc_clip_count}=    IT COMMON - Get Dict Field    ${value}    rx-adc-clip-count
    ${np_rx_adc_clip_count_ok}=    Evaluate    isinstance($np_rx_adc_clip_count, int) and not isinstance($np_rx_adc_clip_count, bool) and $np_rx_adc_clip_count >= 0    modules=builtins
    Should Be True    ${np_rx_adc_clip_count_ok}    msg=The rx-adc-clip-count leaf of the north-port-status is ${np_rx_adc_clip_count}, it has to be a count.
    ${np_rx_adc_input_power_dbmv_tcp}=    IT COMMON - Get Dict Field    ${value}    rx-adc-input-power-dbmv-tcp
    ${np_rx_adc_input_power_dbmv_tcp_ok}=    Evaluate    isinstance($np_rx_adc_input_power_dbmv_tcp, (int, float)) and not isinstance($np_rx_adc_input_power_dbmv_tcp, bool)    modules=builtins
    Should Be True    ${np_rx_adc_input_power_dbmv_tcp_ok}    msg=The rx-adc-input-power-dbmv-tcp leaf of the north-port-status is ${np_rx_adc_input_power_dbmv_tcp}, it has to be a number.
    ${np_upstream_pre_equalizer_coefficients_sha256sum}=    IT COMMON - Get Dict Field    ${value}    upstream-pre-equalizer-coefficients-sha256sum
    ${np_upstream_pre_equalizer_coefficients_sha256sum_ok}=    Evaluate    isinstance($np_upstream_pre_equalizer_coefficients_sha256sum, str) and len($np_upstream_pre_equalizer_coefficients_sha256sum) == 64 and all(c in '0123456789abcdefABCDEF' for c in $np_upstream_pre_equalizer_coefficients_sha256sum)    modules=builtins
    Should Be True    ${np_upstream_pre_equalizer_coefficients_sha256sum_ok}    msg=The upstream-pre-equalizer-coefficients-sha256sum leaf of the north-port-status is ${np_upstream_pre_equalizer_coefficients_sha256sum}, it has to be the SHA256 sum of the coefficients.
    ${np_upstream_pre_equalizer_coefficients}=    IT COMMON - Get Dict Field    ${value}    upstream-pre-equalizer-coefficients
    ${np_upstream_pre_equalizer_coefficients_ok}=    Evaluate    isinstance($np_upstream_pre_equalizer_coefficients, str) and len($np_upstream_pre_equalizer_coefficients) > 0 and all(c in '0123456789abcdefABCDEF' for c in $np_upstream_pre_equalizer_coefficients)    modules=builtins
    Should Be True    ${np_upstream_pre_equalizer_coefficients_ok}    msg=The upstream-pre-equalizer-coefficients leaf of the north-port-status is ${np_upstream_pre_equalizer_coefficients}, it has to be the coefficients as a hex string.

    # Step 5. GET south-port-status
    ${response}=    IT COMMON - Gnmi Get And Return    south-port-status
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    south-port-status

    # Step 6. The leaves have to hold the values the User Guide describes
    ${np_enabled}=    IT COMMON - Get Dict Field    ${value}    enabled
    ${np_enabled_ok}=    Evaluate    isinstance($np_enabled, bool)    modules=builtins
    Should Be True    ${np_enabled_ok}    msg=The enabled leaf of the south-port-status is ${np_enabled}, it has to be a boolean.
    ${np_nc_adc_enabled}=    IT COMMON - Get Dict Field    ${value}    nc-adc-enabled
    ${np_nc_adc_enabled_ok}=    Evaluate    isinstance($np_nc_adc_enabled, bool)    modules=builtins
    Should Be True    ${np_nc_adc_enabled_ok}    msg=The nc-adc-enabled leaf of the south-port-status is ${np_nc_adc_enabled}, it has to be a boolean.
    ${np_rx_adc_lna_gain_frozen}=    IT COMMON - Get Dict Field    ${value}    rx-adc-lna-gain-frozen
    ${np_rx_adc_lna_gain_frozen_ok}=    Evaluate    isinstance($np_rx_adc_lna_gain_frozen, bool)    modules=builtins
    Should Be True    ${np_rx_adc_lna_gain_frozen_ok}    msg=The rx-adc-lna-gain-frozen leaf of the south-port-status is ${np_rx_adc_lna_gain_frozen}, it has to be a boolean.
    ${np_nc_adc_lna_gain_frozen}=    IT COMMON - Get Dict Field    ${value}    nc-adc-lna-gain-frozen
    ${np_nc_adc_lna_gain_frozen_ok}=    Evaluate    isinstance($np_nc_adc_lna_gain_frozen, bool)    modules=builtins
    Should Be True    ${np_nc_adc_lna_gain_frozen_ok}    msg=The nc-adc-lna-gain-frozen leaf of the south-port-status is ${np_nc_adc_lna_gain_frozen}, it has to be a boolean.
    ${np_rx_adc_lna_mode}=    IT COMMON - Get Dict Field    ${value}    rx-adc-lna-mode
    ${np_rx_adc_lna_mode_ok}=    Evaluate    isinstance($np_rx_adc_lna_mode, str) and $np_rx_adc_lna_mode.startswith('LNA_MODE_')    modules=builtins
    Should Be True    ${np_rx_adc_lna_mode_ok}    msg=The rx-adc-lna-mode leaf of the south-port-status is ${np_rx_adc_lna_mode}, it has to be the name of an LNA mode.
    ${np_nc_adc_lna_mode}=    IT COMMON - Get Dict Field    ${value}    nc-adc-lna-mode
    ${np_nc_adc_lna_mode_ok}=    Evaluate    isinstance($np_nc_adc_lna_mode, str) and $np_nc_adc_lna_mode.startswith('LNA_MODE_')    modules=builtins
    Should Be True    ${np_nc_adc_lna_mode_ok}    msg=The nc-adc-lna-mode leaf of the south-port-status is ${np_nc_adc_lna_mode}, it has to be the name of an LNA mode.
    ${np_rx_adc_clip_count}=    IT COMMON - Get Dict Field    ${value}    rx-adc-clip-count
    ${np_rx_adc_clip_count_ok}=    Evaluate    isinstance($np_rx_adc_clip_count, int) and not isinstance($np_rx_adc_clip_count, bool) and $np_rx_adc_clip_count >= 0    modules=builtins
    Should Be True    ${np_rx_adc_clip_count_ok}    msg=The rx-adc-clip-count leaf of the south-port-status is ${np_rx_adc_clip_count}, it has to be a count.
    ${np_downstream_shaping_filter_coefficients_sha256sum}=    IT COMMON - Get Dict Field    ${value}    downstream-shaping-filter-coefficients-sha256sum
    ${np_downstream_shaping_filter_coefficients_sha256sum_ok}=    Evaluate    isinstance($np_downstream_shaping_filter_coefficients_sha256sum, str) and len($np_downstream_shaping_filter_coefficients_sha256sum) == 64 and all(c in '0123456789abcdefABCDEF' for c in $np_downstream_shaping_filter_coefficients_sha256sum)    modules=builtins
    Should Be True    ${np_downstream_shaping_filter_coefficients_sha256sum_ok}    msg=The downstream-shaping-filter-coefficients-sha256sum leaf of the south-port-status is ${np_downstream_shaping_filter_coefficients_sha256sum}, it has to be the SHA256 sum of the coefficients.

    # Step 7. GET north-port-monitor-status
    ${response}=    IT COMMON - Gnmi Get And Return    north-port-monitor-status
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    north-port-monitor-status

    # Step 8. The leaves have to hold the values the User Guide describes
    ${np_enabled}=    IT COMMON - Get Dict Field    ${value}    enabled
    ${np_enabled_ok}=    Evaluate    isinstance($np_enabled, bool)    modules=builtins
    Should Be True    ${np_enabled_ok}    msg=The enabled leaf of the north-port-monitor-status is ${np_enabled}, it has to be a boolean.
    ${np_rx_adc_lna_gain_frozen}=    IT COMMON - Get Dict Field    ${value}    rx-adc-lna-gain-frozen
    ${np_rx_adc_lna_gain_frozen_ok}=    Evaluate    isinstance($np_rx_adc_lna_gain_frozen, bool)    modules=builtins
    Should Be True    ${np_rx_adc_lna_gain_frozen_ok}    msg=The rx-adc-lna-gain-frozen leaf of the north-port-monitor-status is ${np_rx_adc_lna_gain_frozen}, it has to be a boolean.
    ${np_rx_adc_lna_mode}=    IT COMMON - Get Dict Field    ${value}    rx-adc-lna-mode
    ${np_rx_adc_lna_mode_ok}=    Evaluate    isinstance($np_rx_adc_lna_mode, str) and $np_rx_adc_lna_mode.startswith('LNA_MODE_')    modules=builtins
    Should Be True    ${np_rx_adc_lna_mode_ok}    msg=The rx-adc-lna-mode leaf of the north-port-monitor-status is ${np_rx_adc_lna_mode}, it has to be the name of an LNA mode.
    ${np_measured_rx_adc_backoff_db}=    IT COMMON - Get Dict Field    ${value}    measured-rx-adc-backoff-db
    ${np_measured_rx_adc_backoff_db_ok}=    Evaluate    isinstance($np_measured_rx_adc_backoff_db, (int, float)) and not isinstance($np_measured_rx_adc_backoff_db, bool) and $np_measured_rx_adc_backoff_db >= 0    modules=builtins
    Should Be True    ${np_measured_rx_adc_backoff_db_ok}    msg=The measured-rx-adc-backoff-db leaf of the north-port-monitor-status is ${np_measured_rx_adc_backoff_db}, it has to be a level of dB.
    ${np_rx_adc_clip_count}=    IT COMMON - Get Dict Field    ${value}    rx-adc-clip-count
    ${np_rx_adc_clip_count_ok}=    Evaluate    isinstance($np_rx_adc_clip_count, int) and not isinstance($np_rx_adc_clip_count, bool) and $np_rx_adc_clip_count >= 0    modules=builtins
    Should Be True    ${np_rx_adc_clip_count_ok}    msg=The rx-adc-clip-count leaf of the north-port-monitor-status is ${np_rx_adc_clip_count}, it has to be a count.

    # Step 9. GET system-status
    ${response}=    IT COMMON - Gnmi Get And Return    system-status
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    system-status
    Log    ${value}

    # Step 10. The crash status has to hold a boolean
    ${crash}=    IT COMMON - Get Dict Field    ${value}    crash-status
    ${available}=    IT COMMON - Get Dict Field    ${crash}    crash-data-available
    ${is_bool}=    Evaluate    isinstance($available, bool)    modules=builtins
    Should Be True    ${is_bool}    msg=The crash-data-available leaf of the system-status is ${available}, it has to be a boolean.

    # Step 11. The reboot info has to hold the reason of the last reboot and its code
    ${reboot}=    IT COMMON - Get Dict Field    ${value}    system-reboot-info
    ${reason}=    IT COMMON - Get Dict Field    ${reboot}    last-reboot-reason
    ${is_text}=    Evaluate    isinstance($reason, str)    modules=builtins
    Should Be True    ${is_text}    msg=The last-reboot-reason leaf of the system-status is ${reason}, it has to be a text.
    ${code}=    IT COMMON - Get Dict Field    ${reboot}    reason-code
    ${is_code}=    Evaluate    isinstance($code, int) and not isinstance($code, bool) and $code >= 0    modules=builtins
    Should Be True    ${is_code}    msg=The reason-code leaf of the system-status is ${code}, it has to be a count.

    # Step 12. GET fallback-status
    ${response}=    IT COMMON - Gnmi Get And Return    fallback-status
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    fallback-status
    Log    ${value}

    # Step 13. The fallback has to be a boolean and the description a text
    ${happened}=    IT COMMON - Get Dict Field    ${value}    fallback-happened
    ${is_bool}=    Evaluate    isinstance($happened, bool)    modules=builtins
    Should Be True    ${is_bool}    msg=The fallback-happened leaf is ${happened}, it has to be a boolean.
    ${description}=    IT COMMON - Get Dict Field    ${value}    description
    ${is_text}=    Evaluate    isinstance($description, str) and len($description) > 0    modules=builtins
    Should Be True    ${is_text}    msg=The description leaf is ${description}, it has to be a text.

    # Step 14. GET ds-monitor-data
    ${response}=    IT COMMON - Gnmi Get And Return    ds-monitor-data
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    ds-monitor-data
    Log    ${value}

    # Step 15. The counts have to be counts and the state of the loop the name of a state
    FOR    ${count}    IN    @{counts}
        ${number}=    IT COMMON - Get Dict Field    ${value}    ${count}
        ${is_count}=    Evaluate    isinstance($number, int) and not isinstance($number, bool) and $number >= 0    modules=builtins
        Should Be True    ${is_count}    msg=The ${count} leaf of the ds-monitor-data is ${number}, it has to be a count.
    END
    ${state}=    IT COMMON - Get Dict Field    ${value}    current-loop-state-status
    ${is_state}=    Evaluate    isinstance($state, str) and $state.startswith('DS_TRACKER_')    modules=builtins
    Should Be True    ${is_state}    msg=The current-loop-state-status leaf is ${state}, it has to be the name of a state of the tracker.

    # Step 16. Every stage of the monitor has to hold its four leaves
    ${stages}=    IT COMMON - Get Dict Field    ${value}    ds-monitor-stage-status
    ${stage_values}=    Evaluate    list($stages.values())    modules=builtins
    FOR    ${stage}    IN    @{stage_values}
        IT COMMON - Gnmi Leaves Should Exist    ${stage}    ${stage_leaves}
    END

    # Step 17. GET segment-allocation
    ${response}=    IT COMMON - Gnmi Get And Return    segment-allocation
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    segment-allocation
    Log    ${value}

    # Step 18. The counts have to be counts and the number of the segments has to be the count of the segments
    ${segment_count}=    IT COMMON - Get Dict Field    ${value}    segment-count
    ${is_count}=    Evaluate    isinstance($segment_count, int) and not isinstance($segment_count, bool) and $segment_count >= 0    modules=builtins
    Should Be True    ${is_count}    msg=The segment-count leaf is ${segment_count}, it has to be a count.
    ${channel_count}=    IT COMMON - Get Dict Field    ${value}    channel-count
    ${is_count}=    Evaluate    isinstance($channel_count, int) and not isinstance($channel_count, bool) and $channel_count >= 0    modules=builtins
    Should Be True    ${is_count}    msg=The channel-count leaf is ${channel_count}, it has to be a count.
    ${segments}=    IT COMMON - Get Dict Field    ${value}    segments
    ${segment_values}=    Evaluate    list($segments.values())    modules=builtins
    ${number_of_segments}=    Get Length    ${segment_values}
    Should Be Equal As Integers    ${number_of_segments}    ${segment_count}    msg=The allocation holds ${number_of_segments} segments and the segment-count says ${segment_count}.

    # Step 19. Every segment has to hold a range and every channel of it a range of its own
    FOR    ${segment}    IN    @{segment_values}
        ${start}=    IT COMMON - Get Dict Field    ${segment}    start-hz
        ${end}=    IT COMMON - Get Dict Field    ${segment}    end-hz
        ${is_range}=    Evaluate    isinstance($start, int) and isinstance($end, int) and $start < $end    modules=builtins
        Should Be True    ${is_range}    msg=The segment runs from ${start} Hz to ${end} Hz, the range has to be a real one.
        ${channels}=    IT COMMON - Get Dict Field    ${segment}    channels
        ${channel_values}=    Evaluate    list($channels.values())    modules=builtins
        FOR    ${channel}    IN    @{channel_values}
            ${min}=    IT COMMON - Get Dict Field    ${channel}    min-start-hz
            ${max}=    IT COMMON - Get Dict Field    ${channel}    max-end-hz
            ${is_range}=    Evaluate    isinstance($min, int) and isinstance($max, int) and $min < $max    modules=builtins
            Should Be True    ${is_range}        msg=The channel runs from ${min} Hz to ${max} Hz, the range has to be a real one.
        END
    END

    # Step 20. GET extended-upstream-spectrum-status
    ${response}=    IT COMMON - Gnmi Get And Return    extended-upstream-spectrum-status
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    extended-upstream-spectrum-status
    Log    ${value}

    # Step 21. Every subband has to hold the state of the echo cancellation, the number of the toggles and the parameters of it
    ${convergence}=    IT COMMON - Get Dict Field    ${value}    ec-convergence
    Should Be True    ${convergence}    msg=The extended-upstream-spectrum-status holds no echo cancellation at all.
    ${band_values}=    Evaluate    list($convergence.values())    modules=builtins
    FOR    ${band}    IN    @{band_values}
        ${subband}=    IT COMMON - Get Dict Field    ${band}    subband-id
        ${is_subband}=    Evaluate    isinstance($subband, int) and not isinstance($subband, bool) and $subband >= 0    modules=builtins
        Should Be True    ${is_subband}    msg=The subband-id leaf is ${subband}, it has to be the number of a subband.
        ${status}=    IT COMMON - Get Dict Field    ${band}    ec-status
        ${is_status}=    Evaluate    isinstance($status, str) and $status.startswith('EC_CONV_')    modules=builtins
        Should Be True    ${is_status}    msg=The ec-status leaf is ${status}, it has to be the name of a state of the echo cancellation.
        ${toggles}=    IT COMMON - Get Dict Field    ${band}    ec-toggle-count
        ${is_toggles}=    Evaluate    isinstance($toggles, int) and not isinstance($toggles, bool) and $toggles >= 0    modules=builtins
        Should Be True    ${is_toggles}    msg=The ec-toggle-count leaf is ${toggles}, it has to be a count.
        ${parameters}=    IT COMMON - Get Dict Field    ${band}    ec-parameters
        ${duration}=    IT COMMON - Get Dict Field    ${parameters}    ecto-duration-usec
        ${period}=    IT COMMON - Get Dict Field    ${parameters}    ecto-period-msec
        ${is_parameters}=    Evaluate    isinstance($duration, int) and isinstance($period, int) and $duration >= 0 and $period >= 0    modules=builtins
        Should Be True    ${is_parameters}    msg=The ec-parameters leaf holds ${duration} usec and ${period} msec, both have to be times.
    END

    # Step 22. GET ec-measurement[measurement-type=*][subband-id=*]
    ${response}=    IT COMMON - Gnmi Get And Return    ec-measurement[measurement-type=*][subband-id=*]
    ${entries}=    IT COMMON - Gnmi Get All Values    ${response}
    Log    ${entries}
    Should Be True    ${entries}    msg=The unit holds no echo cancellation measurement at all.

    # Step 23. Every measurement has to hold the type of it, the subband it belongs to, the frequency it starts at and its data
    FOR    ${entry}    IN    @{entries}
        ${type}=    IT COMMON - Get Dict Field    ${entry}    measurement-type
        IT COMMON - Value Should Be One Of    ${type}    ${types}
        ${subband}=    IT COMMON - Get Dict Field    ${entry}    subband-id
        ${is_subband}=    Evaluate    isinstance($subband, int) and not isinstance($subband, bool) and $subband >= 0 and $subband <= 2    modules=builtins
        Should Be True    ${is_subband}    msg=The subband-id leaf is ${subband}, it has to be the number of a subband of the band plan.
        ${start}=    IT COMMON - Get Dict Field    ${entry}    measurement-start_frequency-hz
        ${is_start}=    Evaluate    isinstance($start, int) and not isinstance($start, bool) and $start >= 0    modules=builtins
        Should Be True    ${is_start}    msg=The measurement-start_frequency-hz leaf is ${start}, it has to be a frequency.
        ${data}=    IT COMMON - Get Dict Field    ${entry}    measurement-data
        ${is_data}=    Evaluate    isinstance($data, str)    modules=builtins
        Should Be True    ${is_data}    msg=The measurement-data leaf is ${data}, it has to be the data of the measurement.
    END

    # Step 24. GET configuration-status/spectrum-state
    ${response}=    IT COMMON - Gnmi Get And Return    configuration-status/spectrum-state
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    configuration-status/spectrum-state
    Log    ${value}

    # Step 25. The value has to be one of the four known states
    IT COMMON - Value Should Be One Of    ${value}    ${states}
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

*** Settings ***
Resource    IT_Common.resource
Library    ../../lib/Viper/AscTransient.py    WITH NAME    AscTransient

*** Keywords ***
IT ASC - NP DS Cable Loss Telemetry Should Be New
    [Arguments]    ${previous}
    ${response}=    IT COMMON - Gnmi Get And Return    asc-telemetry/np-ds-cable-loss-compensation-telemetry/telemetry[timestamp=*]
    ${new}=    AscTransient.Validate New Np Ds Cable Loss Telemetry    ${response}    ${previous}
    Log    New NP DS cable-loss telemetry timestamps: ${new}

IT ASC - SP DS Cable Loss Telemetry Should Be New
    [Arguments]    ${previous}
    ${response}=    IT COMMON - Gnmi Get And Return    asc-telemetry/sp-ds-cable-loss-compensation-telemetry/telemetry[timestamp=*]
    ${new}=    AscTransient.Validate New Sp Ds Cable Loss Telemetry    ${response}    ${previous}
    Log    New SP DS cable-loss telemetry timestamps: ${new}

IT ASC - New Clipping Telemetry Should Be Valid
    [Arguments]    ${previous}
    ${response}=    IT COMMON - Gnmi Get And Return    asc-telemetry/np-ds-clipping-telemetry/telemetry[timestamp=*]
    ${new}=    AscTransient.Validate New Clipping Telemetry    ${response}    ${previous}
    Log    New NP clipping telemetry timestamps: ${new}

IT ASC - NP US ECM Round Should Be Valid
    [Arguments]    ${journal_cmd}
    ${journal}=    IT COMMON - Run Linux Command And Return    ${journal_cmd}
    AscTransient.Validate Np Us Ecm Track    ${journal}

IT ASC - Restore SP DS Attenuation
    [Arguments]    ${value}
    ${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 2 ${value}
    Should Contain    ${set}    Success.
    ${output}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
    ${restored}=    AscTransient.Rf Component Value    ${output}    SP_DS_ATT    config
    Should Be Equal As Numbers    ${restored}    ${value}    precision=2

IT ASC - Enable Debug Logging
    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l 7
    IT ASC - Debug Logging Should Be Enabled

IT ASC - Debug Logging Should Be Enabled
    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
    ${level}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
    Should Start With    ${level}    DEBUG

IT ASC - Restore Log Level
    [Arguments]    ${level}    ${level_number}
    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l ${level_number}
    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
    ${restored}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
    Should Start With    ${restored}    ${level}

IT ASC - Restore Loop Interval
    [Arguments]    ${field}    ${value}
    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config ${field} ${value}
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Number Should Equal    ${config}    ${field}    ${value}

IT ASC - Restore RF Notify Interval
    [Arguments]    ${value}
    ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 11 ${value}
    Should Contain    ${set}    set_agc_config...success
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    IT COMMON - Cli Number Should Equal    ${config}    Rfboard notify interval    ${value}

IT ASC - Read Syslog Cursor
    ${stat}=    IT COMMON - Run Linux Command And Return Marked    stat -c '%i %s' /dev/shm/syslog
    ${cursor}=    Evaluate    $stat.split()
    Should Be Equal As Integers    ${{len($cursor)}}    2
    Should Match Regexp    ${cursor}[0]    ^[0-9]+$
    Should Match Regexp    ${cursor}[1]    ^[0-9]+$
    RETURN    ${cursor}

IT ASC - Read Syslog Since
    [Arguments]    ${cursor}    ${marker}
    Should Be True    $marker in ('ArmNpDsTimer', 'ArmSpDsTimer', 'ArmRfboardNotifyTimer', 'End of Transient Event', 'TryCommitRf', 'TempComp', '[Clip][Np]')
    ${current}=    IT ASC - Read Syslog Cursor
    Should Be Equal    ${current}[0]    ${cursor}[0]    msg=Syslog was rotated during observation
    Should Be True    int($current[1]) >= int($cursor[1])    msg=Syslog was truncated during observation
    ${start}=    Evaluate    int($cursor[1]) + 1
    ${logs}=    IT COMMON - Run Linux Command And Return Marked    tail -c +${start} /dev/shm/syslog | grep -F '${marker}'
    ${current}=    IT ASC - Read Syslog Cursor
    Should Be Equal    ${current}[0]    ${cursor}[0]    msg=Syslog was rotated during observation
    Should Be True    int($current[1]) >= int($cursor[1])    msg=Syslog was truncated during observation
    RETURN    ${logs}

IT ASC - Wait For NP Clip Log
    [Arguments]    ${cursor}    ${text}    ${timeout}=120
    ${end}=    Evaluate    time.monotonic() + float($timeout)    modules=time
    WHILE    time.monotonic() < $end
        ${logs}=    IT ASC - Read Syslog Since    ${cursor}    [Clip][Np]
        IF    $text in $logs
            RETURN    ${logs}
        END
        Sleep    2s
    END
    Fail    NP clipping log "${text}" not observed within ${timeout} seconds.

IT ASC - Set NP Clipping Guardrail
    [Arguments]    ${value}
    ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 9 ${value}
    Should Contain    ${set}    set_agc_config...success
    ${agc}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    IT COMMON - Cli Number Should Equal    ${agc}    NP Clipping Guardrail    ${value}

IT ASC - Simulation Command Should Succeed
    [Arguments]    ${command}    ${expected}
    ${output}=    IT COMMON - Run Linux Command And Return    sc_cli ${command}
    Should Contain    ${output}    ${expected}
    Should Not Contain    ${output}    failed    ignore_case=${TRUE}

IT ASC - Simulation Path Should Be Set
    [Arguments]    ${kind}    ${path}
    Should Be True    $kind in ('record', 'replay')
    Should Match Regexp    ${path}    ^/[A-Za-z0-9_./-]+$
    IT ASC - Simulation Command Should Succeed    asc_sim_path ${kind} ${path}    asc_sim_path ${kind} = ${path}

IT ASC - List Simulation Sessions
    ${output}=    IT COMMON - Run Linux Command And Return Marked    if [ -d /tmp/asc_sim/record ]; then find /tmp/asc_sim/record -maxdepth 1 -type d -name 'session_*' -print && echo SESSIONS_END; else echo SESSIONS_END; fi
    Should Contain    ${output}    SESSIONS_END
    ${sessions}=    Evaluate    '\\n'.join(line for line in $output.splitlines() if line.startswith('/tmp/asc_sim/record/session_'))
    RETURN    ${sessions}

IT ASC - SP DS Simulation Round Should Be Recorded
    [Arguments]    ${before}
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli asc_sim_status
    IT COMMON - Cli Field Should Equal    ${status}    mode    record
    ${count}=    IT COMMON - Get Cli Field    ${status}    rounds_recorded
    Should Be True    int($count) >= 1
    ${after}=    IT ASC - List Simulation Sessions
    ${session}=    AscTransient.New Simulation Session    ${before}    ${after}
    ${exists}=    IT COMMON - Run Linux Command And Return Marked    test -f ${session}/scenario/SpDs_round_0001/scenario.json && echo SCENARIO_EXISTS
    Should Contain    ${exists}    SCENARIO_EXISTS
    RETURN    ${session}

IT ASC - Check SP DS Simulation Scenarios
    [Arguments]    ${session}
    FOR    ${scenario}    ${loop}    ${kind}    ${stage}    ${verified}    IN
    ...    NpDs_round_0002    NpDs    input    TempComp    true
    ...    NpDs_round_0001_pass_1    NpDs    pre_output    PreOutput    true
    ...    NpDs_round_0001_pass_2    NpDs    pre_output    Measure    false
    ...    NpDs_round_0001_pass_3    NpDs    pre_output    Measure    false
    ...    NpUs_round_0001    NpUs    -    -    true
    ...    SpDs_round_0001    SpDs    -    Measure    true
        ${out}=    IT COMMON - Run Linux Command And Return Marked    jq -e '.loop == "${loop}" and (.round_kind // "-") == "${kind}" and (.start_stage // "-") == "${stage}" and .values_verified == ${verified} and .scenario == "${scenario}"' ${session}/scenario/${scenario}/scenario.json && echo SCENARIO_OK
        Should Contain    ${out}    SCENARIO_OK    msg=Invalid or missing scenario ${scenario}: ${out}
    END

IT ASC - Replay Simulation Scenario
    [Arguments]    ${session}    ${scenario}    ${fsm}    ${stage}    ${gate}    ${required}
    IT ASC - Simulation Command Should Succeed    asc_sim_mode start    asc_sim_mode start accepted
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli asc_sim_status
    IT COMMON - Cli Field Should Equal    ${status}    mode    replay
    IT COMMON - Cli Field Should Equal    ${status}    replay_path    ${session}/scenario/${scenario}
    IT COMMON - Cli Field Should Equal    ${status}    scenario_id    ${scenario}
    IT ASC - Simulation Command Should Succeed    asc_fsm_manual_run ${fsm} ${stage}    asc_fsm_manual_run success (${fsm} from stage ${stage})
    ${fsm_status}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_fsm_status ${fsm}
    IT COMMON - Cli Field Should Equal    ${fsm_status}    enabled    true
    ${report}=    IT COMMON - Run Linux Command And Return Marked    if [ -d ${session}/scenario/${scenario}/result ]; then find ${session}/scenario/${scenario}/result -name report.json -type f -print && echo REPORT_LIST_END; else echo REPORT_LIST_END; fi
    Should Contain    ${report}    REPORT_LIST_END
    ${paths}=    Evaluate    [line for line in $report.splitlines() if line.startswith($session + '/scenario/' + $scenario + '/result/')]
    IF    $required
        Should Be Equal As Integers    ${{len($paths)}}    1    msg=Expected one replay report for ${scenario}
    ELSE
        Should Be True    len($paths) <= 1    msg=Multiple replay reports for ${scenario}
    END
    IF    $paths
        ${out}=    IT COMMON - Run Linux Command And Return Marked    jq -e '.gate == ${gate} and .pass == true' ${paths}[0] && echo REPORT_OK
        Should Contain    ${out}    REPORT_OK    msg=Invalid replay report for ${scenario}: ${out}
    END
    IT ASC - Simulation Command Should Succeed    asc_sim_mode stop    asc_sim_mode stop accepted

IT ASC - Set ECM Tracking
    [Arguments]    ${enabled}
    Should Be True    $enabled in ('true', 'false')    msg=Invalid eCM tracking value: ${enabled}
    ${number}=    Evaluate    int($enabled == 'true')
    ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 8 ${number}
    Should Contain    ${set}    set_agc_config...success
    Should Not Contain    ${set}    failed    ignore_case=${TRUE}
    IT COMMON - Wait For Dut Cli Field    sc_cli get_agc_config    Track eCM power enable    ${enabled}    timeout=120    interval=5

IT ASC - Wait For Legacy US Temperature Compensation
    [Arguments]    ${cursor}    ${tracking_enabled}    ${interval}    ${timeout}
    Sleep    ${interval}s
    ${end}=    Evaluate    time.monotonic() + float($timeout)    modules=time
    WHILE    time.monotonic() < $end
        ${logs}=    IT ASC - Read Syslog Since    ${cursor}    TempComp
        ${observed}=    AscTransient.Legacy Us Temp Comp Observed    ${logs}    ${tracking_enabled}
        IF    $observed
            RETURN
        END
        Sleep    5s
    END
    Fail    Two NP DS temperature-compensation summaries did not appear within ${timeout} seconds after the initial interval.

IT ASC - Wait For Loop Timer Period
    [Arguments]    ${cursor}    ${timer}    ${interval}    ${timeout}
    ${end}=    Evaluate    time.monotonic() + float($timeout)    modules=time
    WHILE    time.monotonic() < $end
        ${journal}=    IT ASC - Read Syslog Since    ${cursor}    ${timer}
        ${observed}=    AscTransient.Timer Period Observed    ${journal}    ${timer}    ${interval}    5
        IF    $observed
            Log    ${timer} period matches ${interval} seconds within 5 seconds.
            RETURN
        END
        Sleep    5s
    END
    Fail    No complete ${timer} period of ${interval} seconds observed within ${timeout} seconds.

IT ASC - Wait For Timer Period
    [Arguments]    ${journal_cmd}    ${timer}    ${interval}    ${timeout}
    ${end}=    Evaluate    time.monotonic() + float($timeout)    modules=time
    WHILE    time.monotonic() < $end
        ${journal}=    IT COMMON - Run Linux Command And Return Marked    ${journal_cmd}
        ${observed}=    AscTransient.Timer Period Observed    ${journal}    ${timer}    ${interval}    5
        IF    $observed
            Log    ${timer} period matches ${interval} seconds within 5 seconds.
            RETURN
        END
        Sleep    5s
    END
    Fail    No complete ${timer} period of ${interval} seconds observed within ${timeout} seconds.

IT ASC - Wait For RF Notify Cycle
    [Arguments]    ${cursor}    ${interval}    ${timeout}    ${target}=${NONE}
    ${end}=    Evaluate    time.monotonic() + float($timeout)    modules=time
    WHILE    time.monotonic() < $end
        ${journal}=    IT ASC - Read Syslog Since    ${cursor}    ArmRfboardNotifyTimer
        ${next}=    AscTransient.Rf Notify Cycle Observed    ${journal}    ${interval}    5    ${target}
        IF    $next is not None
            RETURN    ${next}
        END
        Sleep    5s
    END
    Fail    No RF notify firing at the expected deadline within ${timeout} seconds.

IT ASC - Wait For Transient End In Syslog
    [Arguments]    ${cursor}    ${timeout}
    ${end}=    Evaluate    time.monotonic() + float($timeout)    modules=time
    WHILE    time.monotonic() < $end
        ${journal}=    IT ASC - Read Syslog Since    ${cursor}    End of Transient Event
        IF    'End of Transient Event' in $journal
            RETURN
        END
        Sleep    5s
    END
    Fail    No transient completion observed within ${timeout} seconds.

IT ASC - RF Adjustment Should Be Pending
    [Arguments]    ${before}
    ${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
    ${pending}=    AscTransient.Pending Rf Adjustment    ${before}    ${after}
    RETURN    ${pending}

IT ASC - MSC Controller Should Be
    [Arguments]    ${expected}
    ${controller}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_controller
    Should Contain    ${controller}    MSC controller: ${expected}

IT ASC - MGC Should Be Released
    ${controller}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_controller
    Should Be True    'MSC controller: NONE' in $controller or 'MSC controller: ASC' in $controller    msg=MGC not released to NONE or ASC: ${controller}

IT ASC - Restore MGC Attenuation And Wait
    [Arguments]    ${old}    ${timeout}
    ${controller}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_controller
    Should Be True    'MSC controller: MGC' in $controller or 'MSC controller: NONE' in $controller or 'MSC controller: ASC' in $controller    msg=Another MSC controller is active; refusing to alter its RF state: ${controller}
    ${rf}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
    ${value}=    AscTransient.Rf Component Value    ${rf}    NP_DS_ATT_BETWEEN_LNAS
    IF    'MSC controller: MGC' in $controller or abs(float($value) - float($old)) > 0.01
        ${restore}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 1 ${old}
        Should Contain    ${restore}    Success.
        ${wait}=    Evaluate    int($timeout) + 60
        Wait Until Keyword Succeeds    ${wait}s    5s    IT ASC - MGC Should Be Released
    END
    ${rf}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
    ${value}=    AscTransient.Rf Component Value    ${rf}    NP_DS_ATT_BETWEEN_LNAS
    Should Be Equal As Numbers    ${value}    ${old}    precision=2

IT ASC - Restore Legacy And ECM Tracking Flags
    [Arguments]    ${legacy}    ${track}
    Should Be True    $legacy in ('true', 'false') and $track in ('true', 'false')
    ${legacy_number}=    Evaluate    int($legacy == 'true')
    ${track_number}=    Evaluate    int($track == 'true')
    ${legacy_result}=    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 3 ${legacy_number}
    Run Keyword And Continue On Failure    Should Contain    ${legacy_result}    set_agc_config...success
    ${track_result}=    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 8 ${track_number}
    Run Keyword And Continue On Failure    Should Contain    ${track_result}    set_agc_config...success
    ${agc}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    Run Keyword And Continue On Failure    IT COMMON - Cli Field Should Equal    ${agc}    Legacy enable    ${legacy}
    IT COMMON - Cli Field Should Equal    ${agc}    Track eCM power enable    ${track}

IT ASC - NP DS Should Be Idle
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_fsm_status np_ds
    ${enabled}=    IT COMMON - Get Cli Field    ${status}    enabled
    ${stage}=    IT COMMON - Get Cli Field    ${status}    current_stage
    Should Be Equal    ${enabled}    true
    Should Be Equal    ${stage}    Idle

IT ASC - NP DS Should Be Running
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_fsm_status np_ds
    ${enabled}=    IT COMMON - Get Cli Field    ${status}    enabled
    ${stage}=    IT COMMON - Get Cli Field    ${status}    current_stage
    Should Be Equal    ${enabled}    true
    Should Not Be Equal    ${stage}    Idle    msg=NP DS has not started a round.
    RETURN    ${status}

IT ASC - ADU State Should Be
    [Arguments]    ${expected}
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_adu_status
    ${actual}=    IT COMMON - Get Inline Field    ${status}    name
    Should Be Equal    ${actual}    ${expected}

IT ASC - All FSMs Should Have State
    [Arguments]    ${expected_enabled}    ${idle}=${FALSE}
    FOR    ${fsm}    IN    np_ds    sp_ds    np_us    clipping
        ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_fsm_status ${fsm}
        ${enabled}=    IT COMMON - Get Cli Field    ${status}    enabled
        Should Be Equal    ${enabled}    ${expected_enabled}    msg=${fsm} enabled state differs
        IF    $idle
            ${stage}=    IT COMMON - Get Cli Field    ${status}    current_stage
            Should Be Equal    ${stage}    Idle    msg=${fsm} has not stopped
        END
    END

IT ASC - FSM Status Should Be Valid
    [Arguments]    ${fsm}    ${name}    ${expected_enabled}
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_fsm_status ${fsm}
    ${actual_name}=    IT COMMON - Get Cli Field    ${status}    fsm
    ${enabled}=    IT COMMON - Get Cli Field    ${status}    enabled
    ${count}=    IT COMMON - Get Cli Field    ${status}    loop_count
    ${stage}=    IT COMMON - Get Cli Field    ${status}    current_stage
    ${next}=    IT COMMON - Get Cli Field    ${status}    next_stage
    ${running}=    IT COMMON - Get Cli Field    ${status}    running_status
    Should Be Equal    ${actual_name}    ${name}
    Should Be Equal    ${enabled}    ${expected_enabled}
    Should Match Regexp    ${count}    ^[0-9]+$
    Should Not Be Empty    ${stage}
    Should Not Be Empty    ${next}
    Should Be True    $running in ('Idle', 'Done', 'ContinueDelay', 'Wait', 'Error')    msg=Unknown FSM running status: ${running}
    RETURN    ${status}

IT ASC - Get DUT Boot ID
    ${out}=    IT COMMON - Run Linux Command And Return Marked    cat /proc/sys/kernel/random/boot_id
    ${boot_id}=    Evaluate    $out.strip()
    Should Match Regexp    ${boot_id}    ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$
    RETURN    ${boot_id}

IT ASC - Confirm DUT Reboot
    [Arguments]    ${before}
    IT COMMON - Wait For Dut To Come Back    timeout=20    interval=5
    ${after}=    IT ASC - Get DUT Boot ID
    Should Not Be Equal    ${after}    ${before}    msg=The DUT has not rebooted yet.

IT ASC - Service Should Be Active
    ${status}=    IT COMMON - Run Linux Command And Return    systemctl is-active sc-asc
    ${status}=    Evaluate    $status.strip()
    Should Be Equal    ${status}    active

IT ASC - Recover ASC Service If Needed
    ${status}=    IT COMMON - Run Linux Command And Return Marked    systemctl is-active sc-asc
    IF    $status.strip() == 'failed'
        ${start}=    IT COMMON - Run Linux Command And Return Marked    systemctl reset-failed sc-asc && systemctl start sc-asc && echo SC_ASC_RECOVERED    timeout=120
        Should Contain    ${start}    SC_ASC_RECOVERED
    ELSE IF    $status.strip() == 'inactive'
        ${start}=    IT COMMON - Run Linux Command And Return Marked    systemctl start sc-asc && echo SC_ASC_RECOVERED    timeout=120
        Should Contain    ${start}    SC_ASC_RECOVERED
    ELSE
        Should Be Equal    ${status.strip()}    active
    END
    Wait Until Keyword Succeeds    120s    5s    IT ASC - Service Should Be Active

IT ASC - Restore AGC File Backup
    [Arguments]    ${backup}
    Should Match Regexp    ${backup}    ^/tmp/it_asc035_[A-Za-z0-9]+$
    ${restore}=    IT COMMON - Run Linux Command And Return Marked    systemctl stop sc-asc && cp -p ${backup} /mnt/sc_nonvol/agc_data.json && cmp -s ${backup} /mnt/sc_nonvol/agc_data.json && systemctl start sc-asc && echo AGC_BACKUP_RESTORED    timeout=120
    Should Contain    ${restore}    AGC_BACKUP_RESTORED    msg=Backup retained at ${backup}; restore or service restart failed: ${restore}
    Wait Until Keyword Succeeds    120s    5s    IT ASC - Service Should Be Active

IT ASC - Restore Snapshot Backup
    [Arguments]    ${backup}
    Should Match Regexp    ${backup}    ^/tmp/it_asc037_[A-Za-z0-9]+$
    ${restore}=    IT COMMON - Run Linux Command And Return Marked    systemctl stop sc-asc && cp -p ${backup} /mnt/sc_nonvol/asc_calib_snapshot.json && cmp -s ${backup} /mnt/sc_nonvol/asc_calib_snapshot.json && systemctl reset-failed sc-asc && systemctl start sc-asc && echo SNAPSHOT_BACKUP_RESTORED    timeout=120
    Should Contain    ${restore}    SNAPSHOT_BACKUP_RESTORED    msg=Backup retained at ${backup}; snapshot restore or service restart failed: ${restore}
    Wait Until Keyword Succeeds    120s    5s    IT ASC - Service Should Be Active

IT ASC - Snapshot Should Be Cleared
    ${missing}=    IT COMMON - Run Linux Command And Return Marked    test ! -e /mnt/sc_nonvol/asc_calib_snapshot.json && echo SNAPSHOT_CLEARED
    Should Contain    ${missing}    SNAPSHOT_CLEARED

IT ASC - Telemetry Interval Should Equal
    [Arguments]    ${expected}
    ${agc}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    IT COMMON - Cli Number Should Equal    ${agc}    Telemetry persist interval    ${expected}
    ${parsed}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/agc_data.json    timeout=5    poll=1
    ${private}=    IT COMMON - Get Dict Field    ${parsed}    private_config
    ${saved}=    IT COMMON - Get Dict Field    ${private}    telemetry_persist_interval
    Should Be Equal As Integers    ${saved}    ${expected}

IT ASC - Grpc And CLI Configuration Should Equal
    [Arguments]    ${expected}
    ${response}=    IT COMMON - Grpcurl And Return Json    asc_config.proto    gnoi.asc_config.v1.AscConfigService/GetAscConfiguration
    IT COMMON - Grpc Should Succeed    ${response}
    ${config}=    IT COMMON - Grpc Get Field    ${response}    ascConfig
    ${cli}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    VAR    @{fields}    inputInterval    outputInterval    clippingInterval    inputPowerTransientThreshold    deltaPilotDiffThreshold    maxPositiveAdjustment    maxNegativeAdjustment    firstPilotFrequency    secondPilotFrequency    thirdPilotFrequency
    ${enable}=    Get From Dictionary    ${expected}    enable
    ${actual_enable}=    IT COMMON - Grpc Get Field    ${config}    enable
    Should Be Equal As Integers    ${actual_enable}    ${enable}
    VAR    &{modes}    0=Disable    1=FreeRun    2=Monitor
    ${enable_key}=    Convert To String    ${enable}
    ${mode}=    Get From Dictionary    ${modes}    ${enable_key}
    IT COMMON - Cli Field Should Equal    ${cli}    operationMode    ${mode}
    FOR    ${field}    IN    @{fields}
        ${value}=    Get From Dictionary    ${expected}    ${field}
        ${actual}=    IT COMMON - Grpc Get Field    ${config}    ${field}
        Should Be Equal As Numbers    ${actual}    ${value}    msg=gRPC ${field} differs
        IT COMMON - Cli Number Should Equal    ${cli}    ${field}    ${value}
    END

IT ASC - Persisted Configuration Should Equal
    [Arguments]    ${mode}    ${interval}    ${power_threshold}    ${att_threshold}    ${eq_threshold}    ${notify_interval}
    ${parsed}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/agc_data.json    timeout=5    poll=1
    ${public}=    IT COMMON - Get Dict Field    ${parsed}    public_config
    ${private}=    IT COMMON - Get Dict Field    ${parsed}    private_config
    ${saved_mode}=    IT COMMON - Get Dict Field    ${public}    operation_mode
    ${saved_interval}=    IT COMMON - Get Dict Field    ${public}    input_interval
    ${saved_power}=    IT COMMON - Get Dict Field    ${public}    input_power_transient_threshold
    ${saved_att}=    IT COMMON - Get Dict Field    ${private}    fdx_us_att_threshold
    ${saved_eq}=    IT COMMON - Get Dict Field    ${private}    fdx_us_eq_threshold
    ${saved_notify}=    IT COMMON - Get Dict Field    ${private}    rfboard_notify_interval
    VAR    &{modes}    Disable=0    FreeRun=1    Monitor=2
    ${mode_number}=    Get From Dictionary    ${modes}    ${mode}
    Should Be Equal As Integers    ${saved_mode}    ${mode_number}
    Should Be Equal As Integers    ${saved_interval}    ${interval}
    Should Be Equal As Numbers    ${saved_power}    ${power_threshold}
    Should Be Equal As Numbers    ${saved_att}    ${att_threshold}
    Should Be Equal As Numbers    ${saved_eq}    ${eq_threshold}
    Should Be Equal As Integers    ${saved_notify}    ${notify_interval}

IT ASC - Live Configuration Should Equal
    [Arguments]    ${mode}    ${interval}    ${power_threshold}    ${att_threshold}    ${eq_threshold}    ${notify_interval}
    ${asc}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    ${agc}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    IT COMMON - Cli Field Should Equal    ${asc}    operationMode    ${mode}
    IT COMMON - Cli Number Should Equal    ${asc}    inputInterval    ${interval}
    IT COMMON - Cli Number Should Equal    ${asc}    inputPowerTransientThreshold    ${power_threshold}
    IT COMMON - Cli Number Should Equal    ${agc}    pathloss change ATT Threshold    ${att_threshold}
    IT COMMON - Cli Number Should Equal    ${agc}    pathloss change EQ Threshold    ${eq_threshold}
    IT COMMON - Cli Number Should Equal    ${agc}    Rfboard notify interval    ${notify_interval}

IT ASC - Set And Verify Persisted Configuration
    [Arguments]    ${mode}    ${interval}    ${power_threshold}    ${att_threshold}    ${eq_threshold}    ${notify_interval}
    VAR    &{modes}    Disable=0    FreeRun=1    Monitor=2
    ${mode_number}=    Get From Dictionary    ${modes}    ${mode}
    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config inputInterval ${interval}
    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config inputPowerTransientThreshold ${power_threshold}
    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode ${mode_number}
    ${set_agc}=    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 1 ${att_threshold}
    Run Keyword And Continue On Failure    Should Contain    ${set_agc}    set_agc_config...success
    ${set_eq}=    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 2 ${eq_threshold}
    Run Keyword And Continue On Failure    Should Contain    ${set_eq}    set_agc_config...success
    ${set_notify}=    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_agc_config 11 ${notify_interval}
    Run Keyword And Continue On Failure    Should Contain    ${set_notify}    set_agc_config...success
    Run Keyword And Continue On Failure    Wait Until Keyword Succeeds    120s    5s    IT ASC - Live Configuration Should Equal    ${mode}    ${interval}    ${power_threshold}    ${att_threshold}    ${eq_threshold}    ${notify_interval}
    Run Keyword And Continue On Failure    Wait Until Keyword Succeeds    120s    5s    IT ASC - Persisted Configuration Should Equal    ${mode}    ${interval}    ${power_threshold}    ${att_threshold}    ${eq_threshold}    ${notify_interval}

IT ASC - Restore ASC Configuration
    [Arguments]    ${mode}    ${interval}    ${threshold}    ${pilot}
    VAR    &{modes}    Disable=0    FreeRun=1    Monitor=2
    ${mode_number}=    Get From Dictionary    ${modes}    ${mode}
    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config inputInterval ${interval}
    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config inputPowerTransientThreshold ${threshold}
    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config thirdPilotFrequency ${pilot}
    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode ${mode_number}
    ${after}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    Run Keyword And Continue On Failure    IT COMMON - Cli Field Should Equal    ${after}    operationMode    ${mode}
    Run Keyword And Continue On Failure    IT COMMON - Cli Number Should Equal    ${after}    inputInterval    ${interval}
    Run Keyword And Continue On Failure    IT COMMON - Cli Number Should Equal    ${after}    inputPowerTransientThreshold    ${threshold}
    Run Keyword And Continue On Failure    IT COMMON - Cli Number Should Equal    ${after}    thirdPilotFrequency    ${pilot}

IT ASC - Restore Operation Mode
    [Arguments]    ${mode}
    VAR    &{modes}    Disable=0    FreeRun=1    Monitor=2
    ${number}=    Get From Dictionary    ${modes}    ${mode}
    ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode ${number}
    ${after}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Field Should Equal    ${after}    operationMode    ${mode}

IT ASC - Ensure PAB and Calibration Ready
    ${pab}=    IT COMMON - Run Linux Command And Return    sc_cli get_pab_status
    ${pab_mode}=    IT COMMON - Get Cli Field    ${pab}    Running Mode
    IF    $pab_mode != 'FREERUN'
        ${run}=    IT COMMON - Run Linux Command And Return    sc_cli pab_control free_run
        Should Contain    ${run}    Success
        Should Not Contain    ${run}    failed
    END
    ${pab_fields}=    Create List    Running Mode=FREERUN    Completed=Yes    Current Stage=IDLE
    ${pab_status}=    IT COMMON - Wait For Dut Cli Fields    sc_cli get_pab_status    ${pab_fields}    timeout=300    interval=10
    IT COMMON - Cli Field Should Equal    ${pab_status}    Enabled    Yes
    ${ecm}=    IT COMMON - Wait For Dut Command Contains    sc_amphal_cli get_ecm_status    eCM status = Operational    timeout=600    interval=10
    ${flag}=    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag
    ${required}=    IT COMMON - Get Cli Field    ${flag}    flag
    ${enter}=    IT COMMON - Clish Enter View    configure calibration    calibration
    TRY
        ${status}=    IT COMMON - Run Clish View Command And Return    calibration    show calibration-status
        ${calibrating}=    IT COMMON - Get Text After Label    ${status}    Calibrating
        Should Be Equal    ${calibrating}    false    msg=Another calibration is already running
        ${needs_calibration}=    Set Variable    ${FALSE}
        IF    $required == 'true'
            ${needs_calibration}=    Set Variable    ${TRUE}
        END
        VAR    @{stages}    STAGE_DS1    STAGE_DS2    STAGE_DS3    STAGE_US1
        FOR    ${stage}    IN    @{stages}
            ${aligned}=    Run Keyword And Return Status    Should Contain    ${status}    Stage: ${stage}, Status: ALIGNED
            IF    not $aligned
                ${needs_calibration}=    Set Variable    ${TRUE}
            END
        END
        IF    $needs_calibration
            ${calibration}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration auto    timeout=600
            Log    ${calibration}
            FOR    ${stage}    IN    @{stages}
                Should Contain    ${calibration}    Progress: ${stage}
            END
            Should Contain    ${calibration}    Result: SUCCESS
            ${status}=    IT COMMON - Run Clish View Command And Return    calibration    show calibration-status
        END
        FOR    ${stage}    IN    @{stages}
            Should Contain    ${status}    Stage: ${stage}, Status: ALIGNED
        END
        ${calibrating}=    IT COMMON - Get Text After Label    ${status}    Calibrating
        Should Be Equal    ${calibrating}    false
    FINALLY
        ${exit}=    IT COMMON - Clish Exit View    calibration
    END
    IF    $required == 'true'
        ${clear}=    IT COMMON - Run Linux Command And Return    sc_cli set_calib_req_config_flag false
        ${cleared}=    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag
        IT COMMON - Cli Field Should Equal    ${cleared}    flag    false
    END
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    ${mode}=    IT COMMON - Get Cli Field    ${config}    operationMode
    IF    $mode != 'FreeRun'
        ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 1
    END
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
    Wait Until Keyword Succeeds    180s    2s    IT ASC - All FSMs Should Have State    true

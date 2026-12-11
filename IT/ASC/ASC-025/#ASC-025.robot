*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Record and replay SP DS simulation scenarios
Documentation    ASC | Simulation
...              Record SP DS and NP DS traces and replay the recorded scenarios. Skipped until bench control and the complete flow are validated. AUTO calibration changes the calibration state.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-025-1]Record and replay the SP DS flow
    [Documentation]
    ...              Step 1. Stop loops, insert the 3 dB pad and start both traces and recording
    ...              Step 2. Start loops, record a round, then stop recording and traces
    ...              Step 3. Run AUTO calibration and inspect this recording's scenarios
    ...              Step 4. Replay NP DS PreOutput and Measure and SP DS Measure
    ...              Step 5. Restore signal, loops and simulation settings
    [Tags]    CLI    WRITE    MANUAL_BENCH    robot:skip    BENCH
    VAR    ${sc_log}    ${case_name}-1_simulation.log    scope=TEST

    # Step 1. Stop loops, insert the 3 dB pad and start both traces and recording
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
    ${interval}=    IT COMMON - Get Cli Field    ${config}    outputInterval
    Should Be True    int($interval) > 0
    IT ASC - All FSMs Should Have State    true
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli asc_sim_status
    IT COMMON - Cli Field Should Equal    ${status}    mode    normal
    ${trace}=    IT COMMON - Get Cli Field    ${status}    trace
    Should Be Equal    ${trace}    sp_ds=off np_ds=off np_us=off
    ${record_path}=    IT COMMON - Get Cli Field    ${status}    record_path
    ${replay_path}=    IT COMMON - Get Cli Field    ${status}    replay_path
    Should Match Regexp    ${record_path}    ^/[A-Za-z0-9_./-]+$
    Should Match Regexp    ${replay_path}    ^/[A-Za-z0-9_./-]+$
    ${before}=    IT ASC - List Simulation Sessions
    VAR    ${loops_attempted}    ${FALSE}
    VAR    ${external_attempted}    ${FALSE}
    VAR    ${sp_trace_attempted}    ${FALSE}
    VAR    ${np_trace_attempted}    ${FALSE}
    VAR    ${record_attempted}    ${FALSE}
    VAR    ${replay_attempted}    ${FALSE}
    VAR    ${paths_attempted}    ${FALSE}
    TRY
        VAR    ${loops_attempted}    ${TRUE}
        ${stop}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_control stop
        Should Contain    ${stop}    set_agc_control success
        Wait Until Keyword Succeeds    180s    2s    IT ASC - All FSMs Should Have State    false    ${TRUE}
        VAR    ${external_attempted}    ${TRUE}
        IT ASC EXTERNAL - Set North Port Input Delta    -3
        ${signal}=    IT COMMON - Run Linux Command And Return    sc_cli get_north_port_status 0
        Should Contain    ${signal}    tcp    ignore_case=${TRUE}
        VAR    ${paths_attempted}    ${TRUE}
        IT ASC - Simulation Path Should Be Set    record    /tmp/asc_sim/record
        VAR    ${sp_trace_attempted}    ${TRUE}
        IT ASC - Simulation Command Should Succeed    asc_sim_trace sp_ds start    asc_sim_trace sp_ds start
        VAR    ${np_trace_attempted}    ${TRUE}
        IT ASC - Simulation Command Should Succeed    asc_sim_trace np_ds start    asc_sim_trace np_ds start
        VAR    ${record_attempted}    ${TRUE}
        IT ASC - Simulation Command Should Succeed    asc_sim_record start    asc_sim_record start accepted
        ${status}=    IT COMMON - Run Linux Command And Return    sc_cli asc_sim_status
        IT COMMON - Cli Field Should Equal    ${status}    mode    record
        IT COMMON - Cli Field Should Equal    ${status}    record_path    /tmp/asc_sim/record
        IT COMMON - Cli Field Should Equal    ${status}    trace    sp_ds=on np_ds=on np_us=off
        IT COMMON - Cli Number Should Equal    ${status}    rounds_recorded    0

        # Step 2. Start loops, record a round, then stop recording and traces
        ${start}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_control start
        Should Contain    ${start}    set_agc_control success
        Wait Until Keyword Succeeds    180s    2s    IT ASC - All FSMs Should Have State    true
        ${timeout}=    Evaluate    int($interval) + 600
        ${session}=    Wait Until Keyword Succeeds    ${timeout}s    5s    IT ASC - SP DS Simulation Round Should Be Recorded    ${before}
        IT ASC - Simulation Command Should Succeed    asc_sim_record stop    asc_sim_record stop accepted
        VAR    ${record_attempted}    ${FALSE}
        IT ASC - Simulation Command Should Succeed    asc_sim_trace sp_ds stop    asc_sim_trace sp_ds stop
        VAR    ${sp_trace_attempted}    ${FALSE}
        IT ASC - Simulation Command Should Succeed    asc_sim_trace np_ds stop    asc_sim_trace np_ds stop
        VAR    ${np_trace_attempted}    ${FALSE}
        ${status}=    IT COMMON - Run Linux Command And Return    sc_cli asc_sim_status
        IT COMMON - Cli Field Should Equal    ${status}    mode    normal
        IT COMMON - Cli Field Should Equal    ${status}    trace    sp_ds=off np_ds=off np_us=off
        ${after}=    IT ASC - List Simulation Sessions
        ${confirmed_session}=    AscTransient.New Simulation Session    ${before}    ${after}
        Should Be Equal    ${session}    ${confirmed_session}

        # Step 3. Run AUTO calibration and inspect this recording's scenarios
        IT COMMON - Clish Enter View    configure calibration    calibration
        TRY
            ${calibration}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration auto    timeout=600
            IT COMMON - Progress Line Order    ${calibration}    DS1    DS2    DS3    US1
            IT COMMON - Check Calibration Result    ${calibration}    0
        FINALLY
            IT COMMON - Clish Exit View    calibration
        END
        IT ASC - Check SP DS Simulation Scenarios    ${session}

        # Step 4. Replay NP DS PreOutput and Measure and SP DS Measure
        FOR    ${scenario}    ${fsm}    ${stage}    ${gate}    ${required}    IN
        ...    NpDs_round_0001_pass_1    np_ds    PreOutput    true    ${TRUE}
        ...    NpDs_round_0001_pass_2    np_ds    Measure    false    ${FALSE}
        ...    NpDs_round_0001_pass_3    np_ds    Measure    false    ${FALSE}
        ...    SpDs_round_0001    sp_ds    Measure    true    ${TRUE}
            IT ASC - Simulation Path Should Be Set    replay    ${session}/scenario/${scenario}
            VAR    ${replay_attempted}    ${TRUE}
            IT ASC - Replay Simulation Scenario    ${session}    ${scenario}    ${fsm}    ${stage}    ${gate}    ${required}
            VAR    ${replay_attempted}    ${FALSE}
        END
    FINALLY

        # Step 5. Restore signal, loops and simulation settings
        IF    $replay_attempted
            Run Keyword And Continue On Failure    IT ASC - Simulation Command Should Succeed    asc_sim_mode stop    asc_sim_mode stop accepted
        END
        IF    $record_attempted
            Run Keyword And Continue On Failure    IT ASC - Simulation Command Should Succeed    asc_sim_record stop    asc_sim_record stop accepted
        END
        IF    $sp_trace_attempted
            Run Keyword And Continue On Failure    IT ASC - Simulation Command Should Succeed    asc_sim_trace sp_ds stop    asc_sim_trace sp_ds stop
        END
        IF    $np_trace_attempted
            Run Keyword And Continue On Failure    IT ASC - Simulation Command Should Succeed    asc_sim_trace np_ds stop    asc_sim_trace np_ds stop
        END
        IF    $paths_attempted
            Run Keyword And Continue On Failure    IT ASC - Simulation Path Should Be Set    record    ${record_path}
            Run Keyword And Continue On Failure    IT ASC - Simulation Path Should Be Set    replay    ${replay_path}
        END
        IF    $external_attempted
            Run Keyword And Continue On Failure    IT ASC EXTERNAL - Restore North Port Signal
        END
        IF    $loops_attempted
            ${start}=    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_agc_control start
            Run Keyword And Continue On Failure    Should Contain    ${start}    set_agc_control success
            Run Keyword And Continue On Failure    Wait Until Keyword Succeeds    180s    2s    IT ASC - All FSMs Should Have State    true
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

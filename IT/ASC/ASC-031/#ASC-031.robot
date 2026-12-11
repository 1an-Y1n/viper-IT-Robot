*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The ASC rounds do not start while the MGC holds the RF board
Documentation    ASC | Gating
...              Verify that the ASC rounds do not start while the MGC controller preempts the right to use the RF board (User Guide 10.4).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-031-1]Verify ASC is gated during MGC preemption and resumes
    [Documentation]
    ...              Step 1. Save RF attenuation and take MGC control through an RF board write
    ...              Step 2. Observe an input interval with the ASC gated
    ...              Step 3. Restore attenuation, wait for MGC timeout, and verify ASC resumes
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_msc.log    scope=TEST

    # Step 1. Save RF attenuation and take MGC control through an RF board write
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
    ${interval}=    IT COMMON - Get Cli Field    ${config}    inputInterval
    ${mgc}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_mgc_timeout
    ${timeout}=    IT COMMON - Get Text After Label    ${mgc}    MGC timeout:
    ${timeout}=    Evaluate    int($timeout.split()[0])
    Should Be True    $timeout > int($interval) + 30    msg=MGC timeout is too short to observe one NP DS interval
    ${bypass}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_bypass_controller_decision
    ${controller}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_controller
    Should Contain    ${bypass}    Bypass controller decision: disabled
    Should Contain    ${controller}    MSC controller: NONE
    IT ASC - All FSMs Should Have State    true
    Wait Until Keyword Succeeds    180s    5s    IT ASC - NP DS Should Be Idle
    ${rf}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
    ${old}=    AscTransient.Rf Component Value    ${rf}    NP_DS_ATT_BETWEEN_LNAS    config
    ${actual}=    AscTransient.Rf Component Value    ${rf}    NP_DS_ATT_BETWEEN_LNAS
    ${last}=    AscTransient.Rf Component Value    ${rf}    NP_DS_ATT_BETWEEN_LNAS    last_set
    Should Be Equal As Numbers    ${actual}    ${old}    precision=2
    Should Be Equal As Numbers    ${last}    ${old}    precision=2
    ${changed}=    Evaluate    round($old + 2 if $old <= 29 else $old - 2, 2)
    Wait Until Keyword Succeeds    600s    1s    IT ASC - NP DS Should Be Running
    ${cursor}=    IT COMMON - Read Journal Cursor
    VAR    ${rf_attempted}    ${FALSE}
    TRY
        VAR    ${rf_attempted}    ${TRUE}
        ${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 1 ${changed}
        Should Contain    ${set}    Success.

        # Step 2. Observe an input interval with the ASC gated
        Wait Until Keyword Succeeds    30s    2s    IT ASC - MSC Controller Should Be    MGC
        Wait Until Keyword Succeeds    180s    2s    IT ASC - All FSMs Should Have State    false    ${TRUE}
        ${until}=    Evaluate    time.monotonic() + int($interval) + 5    modules=time
        WHILE    time.monotonic() < $until
            IT ASC - MSC Controller Should Be    MGC
            IT ASC - All FSMs Should Have State    false    ${TRUE}
            Sleep    5s
        END
    FINALLY

        # Step 3. Restore attenuation, wait for MGC timeout, and verify ASC resumes
        IF    $rf_attempted
            Run Keyword And Continue On Failure    IT ASC - Restore MGC Attenuation And Wait    ${old}    ${timeout}
        END
    END
    Wait Until Keyword Succeeds    180s    5s    IT ASC - All FSMs Should Have State    true
    ${wait}=    Evaluate    int($interval) + 180
    Wait Until Keyword Succeeds    ${wait}s    2s    IT ASC - NP DS Should Be Running
    ${journal}=    IT COMMON - Run Linux Command And Return Marked    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
    Should Not Match Regexp    ${journal}    (?m)^[^\\n]* (ERR|CRIT)[ ]

[ASC-031-2]Verify MSC refusal notice during preemption
    [Documentation]
    ...              Not implemented: the refusal notice and its occurrence conditions need verification
    [Tags]    CLI    REQUIREMENT_UNRESOLVED    robot:skip    BENCH
    Skip    MSC refusal notice is not yet verified.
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

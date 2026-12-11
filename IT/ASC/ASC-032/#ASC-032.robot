*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The loops stay stopped until the PAB is over
Documentation    ASC | Gating
...              Verify that the loops stay stopped until the PAB completes (User Guide 10.4).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-032-1]Verify PAB gates ASC until completion
    [Documentation]
    ...              Step 1. Verify FreeRun and a completed PAB
    ...              Step 2. Start a new PAB and check the ASC loops are gated
    ...              Step 3. Wait for PAB completion and ASC recovery
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_pab_gate.log    scope=TEST

    # Step 1. Verify FreeRun and a completed PAB
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
    ${pab}=    IT COMMON - Run Linux Command And Return    sc_cli get_pab_status
    IT COMMON - Cli Field Should Equal    ${pab}    Enabled    Yes
    IT COMMON - Cli Field Should Equal    ${pab}    Completed    Yes
    IT COMMON - Cli Field Should Equal    ${pab}    Running Mode    FREERUN
    IT COMMON - Cli Field Should Equal    ${pab}    Current Stage    IDLE
    IT ASC - All FSMs Should Have State    true
    VAR    ${pab_attempted}    ${FALSE}
    TRY

        # Step 2. Start a new PAB and check the ASC loops are gated
        VAR    ${pab_attempted}    ${TRUE}
        ${stop}=    IT COMMON - Run Linux Command And Return    sc_cli pab_control stop
        Should Contain    ${stop}    Success
        ${run}=    IT COMMON - Run Linux Command And Return    sc_cli pab_control free_run
        Should Contain    ${run}    Success
        ${back}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=600    interval=10
        ${pending}=    IT COMMON - Wait For Dut Cli Field    sc_cli get_pab_status    Completed    No    timeout=60    interval=1
        IT COMMON - Cli Field Should Equal    ${pending}    Enabled    Yes
        Wait Until Keyword Succeeds    30s    1s    IT ASC - All FSMs Should Have State    false
        ${pending}=    IT COMMON - Run Linux Command And Return    sc_cli get_pab_status
        IT COMMON - Cli Field Should Equal    ${pending}    Completed    No

        # Step 3. Wait for PAB completion and ASC recovery
        VAR    @{pab_fields}    Running Mode=FREERUN    Completed=Yes    Current Stage=IDLE
        IT COMMON - Wait For Dut Cli Fields    sc_cli get_pab_status    ${pab_fields}    timeout=600    interval=5
        Wait Until Keyword Succeeds    180s    5s    IT ASC - All FSMs Should Have State    true
    FINALLY
        IF    $pab_attempted
            ${pab}=    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli get_pab_status
            ${mode}=    Run Keyword And Continue On Failure    IT COMMON - Get Cli Field    ${pab}    Running Mode
            IF    $mode == 'STOP'
                ${run}=    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli pab_control free_run
                Run Keyword And Continue On Failure    Should Contain    ${run}    Success
            END
            VAR    @{pab_fields}    Running Mode=FREERUN    Completed=Yes    Current Stage=IDLE
            Run Keyword And Continue On Failure    IT COMMON - Wait For Dut Cli Fields    sc_cli get_pab_status    ${pab_fields}    timeout=600    interval=5
            Run Keyword And Continue On Failure    Wait Until Keyword Succeeds    180s    5s    IT ASC - All FSMs Should Have State    true
        END
    END

[ASC-032-2]Verify PAB pending notice
    [Documentation]
    ...              Not implemented: the expected pending notice needs verification
    [Tags]    CLI    REQUIREMENT_UNRESOLVED    robot:skip    BENCH
    Skip    PAB pending notice is not yet verified.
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

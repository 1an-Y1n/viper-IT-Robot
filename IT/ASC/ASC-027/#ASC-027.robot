*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The near clipping guardrail of the NP port
Documentation    ASC | Clipping Monitor
...              Verify the near-clipping warning threshold and the guardrail configuration. Skipped until external signal control is validated.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-027-1]Verify near-clipping warnings before and after changing the guardrail
    [Documentation]
    ...              Step 1. Read the guardrail and trigger a near-clipping warning
    ...              Step 2. Restore the signal and wait for the warning to clear
    ...              Step 3. Change the guardrail and check a new warning
    ...              Step 4. Restore the original guardrail and signal
    [Tags]    CLI    WRITE    MANUAL_BENCH    robot:skip    BENCH
    VAR    ${sc_log}    ${case_name}-1_guardrail.log    scope=TEST

    # Step 1. Read the guardrail and trigger a near-clipping warning
    ${before}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    ${old}=    IT COMMON - Get Cli Field    ${before}    NP Clipping Guardrail
    IT COMMON - Cli Number Should Equal    ${before}    NP Clipping Guardrail    2
    VAR    ${changed}    1
    VAR    ${external_attempted}    ${FALSE}
    VAR    ${guardrail_attempted}    ${FALSE}
    TRY
        ${cursor}=    IT ASC - Read Syslog Cursor
        VAR    ${external_attempted}    ${TRUE}
        IT ASC EXTERNAL - Induce NP Near Clipping
        ${logs}=    IT ASC - Wait For NP Clip Log    ${cursor}    NP_DS_AFE is near clipping
        AscTransient.Validate Near Clipping Warning    ${logs}    ${old}

        # Step 2. Restore the signal and wait for the warning to clear
        IT ASC EXTERNAL - Restore North Port Signal
        VAR    ${external_attempted}    ${FALSE}
        IT ASC - Wait For NP Clip Log    ${cursor}    NP_DS_AFE no longer near clipping

        # Step 3. Change the guardrail and check a new warning
        VAR    ${guardrail_attempted}    ${TRUE}
        IT ASC - Set NP Clipping Guardrail    ${changed}
        ${cursor}=    IT ASC - Read Syslog Cursor
        VAR    ${external_attempted}    ${TRUE}
        IT ASC EXTERNAL - Induce NP Near Clipping
        ${logs}=    IT ASC - Wait For NP Clip Log    ${cursor}    NP_DS_AFE is near clipping
        AscTransient.Validate Near Clipping Warning    ${logs}    ${changed}
    FINALLY

        # Step 4. Restore the original guardrail and signal
        IF    $external_attempted
            Run Keyword And Continue On Failure    IT ASC EXTERNAL - Restore North Port Signal
        END
        IF    $guardrail_attempted
            Run Keyword And Continue On Failure    IT ASC - Set NP Clipping Guardrail    ${old}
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

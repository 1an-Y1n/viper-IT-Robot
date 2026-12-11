*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The configuration and the snapshot survive a restart of the daemon
Documentation    ASC | Robustness
...              Verify that the configuration and the snapshot survive a restart of the sc-asc daemon (User Guide 10.4).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-034-1]Verify configuration and snapshot across repeated restarts
    [Documentation]
    ...              Step 1. Save live configuration and the snapshot hash
    ...              Step 2. Restart sc-asc three times and inspect shutdown and startup
    ...              Step 3. Check configuration, snapshot and loop recovery after each restart
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_restart.log    scope=TEST

    # Step 1. Save live configuration and the snapshot hash
    ${asc_before}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Field Should Equal    ${asc_before}    operationMode    FreeRun
    ${agc_before}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    IT ASC - Service Should Be Active
    IT ASC - All FSMs Should Have State    true
    ${hash}=    IT COMMON - Run Linux Command And Return Marked    sha256sum /mnt/sc_nonvol/asc_calib_snapshot.json
    Should Match Regexp    ${hash.strip()}    ^[0-9a-f]{64}[ ]
    TRY

        # Step 2. Restart sc-asc three times and inspect shutdown and startup
        FOR    ${attempt}    IN RANGE    3
            ${rf_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
            ${last_set}=    IT COMMON - Get Inline Values    ${rf_before}    last_set
            Should Not Be Empty    ${last_set}
            ${cursor}=    IT COMMON - Read Journal Cursor
            ${restart}=    IT COMMON - Run Linux Command And Return Marked    systemctl restart sc-asc && echo SC_ASC_RESTART_OK    timeout=120
            Should Contain    ${restart}    SC_ASC_RESTART_OK
            Wait Until Keyword Succeeds    120s    5s    IT ASC - Service Should Be Active
            Wait Until Keyword Succeeds    180s    5s    IT ASC - All FSMs Should Have State    true

            # Step 3. Check configuration, snapshot and loop recovery after each restart
            ${asc_after}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
            ${agc_after}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
            Should Be Equal    ${asc_after}    ${asc_before}
            Should Be Equal    ${agc_after}    ${agc_before}
            ${rf_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
            ${committed}=    IT COMMON - Get Inline Values    ${rf_after}    config
            Should Be Equal    ${committed}    ${last_set}    msg=RF attenuations were not committed across restart
            ${after_hash}=    IT COMMON - Run Linux Command And Return Marked    sha256sum /mnt/sc_nonvol/asc_calib_snapshot.json
            Should Be Equal    ${after_hash.strip()}    ${hash.strip()}
            ${journal}=    IT COMMON - Run Linux Command And Return Marked    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
            Should Contain    ${journal}    Persisting last-temperature baselines during shutdown
            Should Contain    ${journal}    Control loops starting
            Should Not Match Regexp    ${journal}    (?m)^[^\\n]* (ERR|CRIT)[ ]
            IF    $attempt < 2
                Sleep    15s
            END
        END
        ${interval}=    IT COMMON - Get Cli Field    ${asc_before}    inputInterval
        ${wait}=    Evaluate    int($interval) + 180
        Wait Until Keyword Succeeds    ${wait}s    2s    IT ASC - NP DS Should Be Running
    FINALLY
        Run Keyword And Continue On Failure    IT ASC - Recover ASC Service If Needed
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

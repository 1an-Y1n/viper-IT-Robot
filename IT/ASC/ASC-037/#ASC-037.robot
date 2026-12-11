*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The ASC runs without a calibration snapshot
Documentation    ASC | Robustness
...              Verify the behaviour of the ASC when the calibration snapshot is lost (User Guide 10.4).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-037-1]Verify missing snapshot behavior and recalibration
    [Documentation]
    ...              Step 1. Back up the snapshot and enable DEBUG logging
    ...              Step 2. Remove the snapshot and restart sc-asc
    ...              Step 3. Check missing reference and PSD fallback logs
    ...              Step 4. Recalibrate, verify the new snapshot and restore log level
    [Tags]    CLI    FILE    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_snapshot_lost.log    scope=TEST
    VAR    &{levels}    EMERG=0    ALERT=1    CRIT=2    ERR=3    WARN=4    NOTE=5    INFO=6    DEBUG=7

    # Step 1. Back up the snapshot and enable DEBUG logging
    IT ASC - Service Should Be Active
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun
    ${interval}=    IT COMMON - Get Cli Field    ${config}    inputInterval
    IT ASC - All FSMs Should Have State    true
    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli
    ${level_line}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc
    ${level}=    Evaluate    $level_line.split()[0]
    ${level_number}=    Get From Dictionary    ${levels}    ${level}
    ${backup}=    IT COMMON - Run Linux Command And Return Marked    mktemp /tmp/it_asc037_XXXXXXXX
    ${backup}=    Evaluate    $backup.strip()
    Should Match Regexp    ${backup}    ^/tmp/it_asc037_[A-Za-z0-9]+$
    ${saved}=    IT COMMON - Run Linux Command And Return Marked    jq -e . /mnt/sc_nonvol/asc_calib_snapshot.json >/dev/null && cp -p /mnt/sc_nonvol/asc_calib_snapshot.json ${backup} && cmp -s /mnt/sc_nonvol/asc_calib_snapshot.json ${backup} && echo BACKUP_OK
    Should Contain    ${saved}    BACKUP_OK
    VAR    ${snapshot_removed}    ${FALSE}
    VAR    ${calibration_attempted}    ${FALSE}
    VAR    ${completed}    ${FALSE}
    TRY
        IT ASC - Enable Debug Logging

        # Step 2. Remove the snapshot and restart sc-asc
        ${cursor}=    IT COMMON - Read Journal Cursor
        VAR    ${snapshot_removed}    ${TRUE}
        ${remove}=    IT COMMON - Run Linux Command And Return Marked    rm -- /mnt/sc_nonvol/asc_calib_snapshot.json && echo SNAPSHOT_REMOVED
        Should Contain    ${remove}    SNAPSHOT_REMOVED
        ${restart}=    IT COMMON - Run Linux Command And Return Marked    systemctl restart sc-asc && echo SC_ASC_RESTART_OK    timeout=120
        Should Contain    ${restart}    SC_ASC_RESTART_OK
        Wait Until Keyword Succeeds    120s    5s    IT ASC - Service Should Be Active

        # Step 3. Check missing reference and PSD fallback logs
        VAR    ${journal_cmd}    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
        IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    No calibration snapshot    timeout=120    interval=5
        IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    Can't find calibration target sp_ds_spectrum    timeout=120    interval=5
        ${wait}=    Evaluate    int($interval) + 600
        IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    NP DS DSIS spectrum is empty    timeout=${wait}    interval=5

        # Step 4. Recalibrate, verify the new snapshot and restore log level
        IT COMMON - Clish Enter View    configure calibration    calibration
        TRY
            VAR    ${calibration_attempted}    ${TRUE}
            ${calibration}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration auto    timeout=600
            IT COMMON - Progress Line Order    ${calibration}    DS1    DS2    DS3    US1
            IT COMMON - Check Calibration Result    ${calibration}    0
        FINALLY
            IT COMMON - Clish Exit View    calibration
        END
        ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/asc_calib_snapshot.json    timeout=120
        Should Not Be Equal    ${size}    0
        ${snapshot}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/asc_calib_snapshot.json    timeout=120
        Should Not Be Empty    ${snapshot}
        Wait Until Keyword Succeeds    180s    5s    IT ASC - All FSMs Should Have State    true
        Wait Until Keyword Succeeds    120s    5s    IT ASC - ADU State Should Be    TRACKING
        VAR    ${completed}    ${TRUE}
    FINALLY
        IF    $snapshot_removed and not $calibration_attempted
            Run Keyword And Continue On Failure    IT ASC - Restore Snapshot Backup    ${backup}
        END
        Run Keyword And Continue On Failure    IT ASC - Restore Log Level    ${level}    ${level_number}
        IF    $completed
            ${removed}=    IT COMMON - Run Linux Command And Return Marked    rm -f -- ${backup} && echo BACKUP_REMOVED
            Should Contain    ${removed}    BACKUP_REMOVED
        ELSE
            Log    Snapshot backup retained at ${backup}; calibration or recovery requires review.    WARN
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

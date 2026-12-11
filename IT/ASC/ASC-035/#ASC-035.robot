*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The daemon recovers from a corrupted agc_data.json
Documentation    ASC | Robustness
...              Verify the recovery from a corrupted agc_data.json (User Guide 10.4).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[ASC-035-1]Corrupt the configuration file and restart the daemon
    [Documentation]
    ...              Step 1. Back up /mnt/sc_nonvol/agc_data.json
    ...              Step 2. Overwrite it with something that is not JSON
    ...              Step 3. Restart the sc-asc daemon
    ...              Step 4. Check shutdown rewrites valid JSON and the live configuration survives
    ...              Step 5. On failure, restore the backup with the service stopped
    [Tags]    CLI    FILE    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_corrupt.log    scope=TEST

    # Step 1. Back up /mnt/sc_nonvol/agc_data.json
    IT ASC - Service Should Be Active
    ${asc_before}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
    ${agc_before}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
    ${backup}=    IT COMMON - Run Linux Command And Return Marked    mktemp /tmp/it_asc035_XXXXXXXX
    ${backup}=    Evaluate    $backup.strip()
    Should Match Regexp    ${backup}    ^/tmp/it_asc035_[A-Za-z0-9]+$
    ${saved}=    IT COMMON - Run Linux Command And Return Marked    jq -e . /mnt/sc_nonvol/agc_data.json >/dev/null && cp -p /mnt/sc_nonvol/agc_data.json ${backup} && cmp -s /mnt/sc_nonvol/agc_data.json ${backup} && echo BACKUP_OK
    Should Contain    ${saved}    BACKUP_OK
    VAR    ${damaged}    ${FALSE}
    TRY

        # Step 2. Overwrite it with something that is not JSON
        ${cursor}=    IT COMMON - Read Journal Cursor
        VAR    ${damaged}    ${TRUE}
        ${write}=    IT COMMON - Run Linux Command And Return Marked    printf 'invalid json\\n' > /mnt/sc_nonvol/agc_data.json && echo CORRUPTED
        Should Contain    ${write}    CORRUPTED
        ${invalid}=    IT COMMON - Run Linux Command And Return Marked    jq -e . /mnt/sc_nonvol/agc_data.json >/dev/null 2>&1; s=$?; [ $s -eq 4 ] && echo INVALID_JSON
        Should Contain    ${invalid}    INVALID_JSON

        # Step 3. Restart the sc-asc daemon
        ${restart}=    IT COMMON - Run Linux Command And Return Marked    systemctl restart sc-asc && echo SC_ASC_RESTART_OK    timeout=120
        Should Contain    ${restart}    SC_ASC_RESTART_OK
        Wait Until Keyword Succeeds    120s    5s    IT ASC - Service Should Be Active

        # Step 4. Check shutdown rewrites valid JSON and the live configuration survives
        ${valid}=    IT COMMON - Run Linux Command And Return Marked    jq -e . /mnt/sc_nonvol/agc_data.json >/dev/null && echo VALID_JSON
        Should Contain    ${valid}    VALID_JSON
        ${asc_after}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config
        ${agc_after}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config
        Should Be Equal    ${asc_after}    ${asc_before}
        Should Be Equal    ${agc_after}    ${agc_before}
        ${journal}=    IT COMMON - Run Linux Command And Return Marked    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'
        Should Contain    ${journal}    Persisting last-temperature baselines during shutdown
        Should Contain    ${journal}    WriteToFile: successfully wrote /mnt/sc_nonvol/agc_data.json
        VAR    ${damaged}    ${FALSE}
    FINALLY

        # Step 5. On failure, restore the backup with the service stopped
        IF    $damaged
            IT ASC - Restore AGC File Backup    ${backup}
        END
        ${removed}=    IT COMMON - Run Linux Command And Return Marked    rm -f -- ${backup} && echo BACKUP_REMOVED
        Should Contain    ${removed}    BACKUP_REMOVED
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

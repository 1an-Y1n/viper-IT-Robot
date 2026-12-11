*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The ICS button, pressed twice
Documentation    CUST_FACING | LED Tests
...              Press the ICS button twice on the bench: 16 dB of attenuation, the mode times out after 20 minutes and the second ICS LED turns on (User Guide 1.4). The button is a physical one, so the press is a step of the bench procedure and the suite reads the state of the RF board after it. The LED itself is not readable: the DUT does not report the state of the LEDs and the sc_led CLI can only override them. The suite checks that the 16 dB of the ICS mode show up in the attenuation table of the RF board as the difference between the volatile value and the configured value of one entry.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-026-1]Read the state of the RF board after two presses of the ICS button
    [Documentation]
    ...              Step 1. The ICS button was pressed two times on the bench, every press held for 1 second (User Guide 1.4)
    ...              Step 2. Read the attenuation table of the RF board
    ...              Step 3. The 16 dB of the ICS mode have to show up in the table
    ...              Step 4. The LED of the ICS and the timeout of the mode are watched by eye
    ...              The case is skipped when the button was not pressed on the bench: the attenuation table carries no difference then
    [Tags]    CLI
    VAR    ${sc_log}    ${case_name}-1_ics16.log    scope=TEST

    # Step 2. Read the attenuation table of the RF board
    ${out}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0
    Log    ${out}
    ${names}=    Evaluate    [l.split('=> ')[1].split(' (')[0] for l in $out.splitlines() if '=> ' in l]    modules=builtins
    ${entries}=    Get Length    ${names}
    Should Be True    $entries > 0    msg=The attenuation table of the RF board is empty. The answer of the DUT was: ${out}

    # Step 3. The 16 dB of the ICS mode have to show up in the table
    ${volatiles}=    IT COMMON - Get Inline Values    ${out}    volatile
    ${configs}=    IT COMMON - Get Inline Values    ${out}    config
    ${volatile_count}=    Get Length    ${volatiles}
    Should Be Equal As Integers    ${volatile_count}    ${entries}    msg=The attenuation table does not carry the volatile value of every entry. The answer of the DUT was: ${out}
    ${config_count}=    Get Length    ${configs}
    Should Be Equal As Integers    ${config_count}    ${entries}    msg=The attenuation table does not carry the configured value of every entry. The answer of the DUT was: ${out}
    ${offsets}=    Evaluate    [abs(float($volatiles[i].split()[0]) - float($configs[i].split()[0])) for i in range(len($volatiles))]    modules=builtins
    ${report}=    Evaluate    ['%s: %.2f dB' % (n, o) for n, o in zip($names, $offsets)]    modules=builtins
    Log    The difference between the volatile value and the configured value of every entry of the table: ${report}
    ${pressed}=    Evaluate    any(o > 0.05 for o in $offsets)    modules=builtins
    IF    not $pressed
        Skip    The ICS button was not pressed on the bench (two times): no entry of the attenuation table carries a difference between its volatile value and its configured value. Pressing the button is a step of the bench procedure. The differences of the table are: ${report}
    END
    ${hit}=    Evaluate    [n for n, o in zip($names, $offsets) if abs(o - 16.0) < 0.05]    modules=builtins
    ${hits}=    Get Length    ${hit}
    IF    $hits == 0
        Fail    The ICS mode of 16.0 dB does not show up in the attenuation table of the RF board: no entry has a difference of 16.00 dB between its volatile value and its configured value, although the table carries a difference. The differences of the table are: ${report}
    END
    Log    The ICS mode of 16.00 dB shows up in ${hit}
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

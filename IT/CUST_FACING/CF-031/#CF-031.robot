*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The ICS 16 dB LED
Documentation    CUST_FACING | LED Tests
...              Turn the ICS 16 dB LED on and off with the sc_led CLI of the template (User Guide 1.3). The command prints nothing when it is accepted, so the suite checks that the CLI did not refuse the request; the LED itself is watched by eye, the template expects the second ICS LED to be on. The template gives the color of the command as orange and the color of the observation as red, the suite uses the color of the command. The manual override has no readback on this firmware, so the suite puts the LED back the way the functional state machine drives it: the ICS LEDs are off unless the ICS mode is active.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-031-1]Turn the ICS 16 dB LED on and off
    [Documentation]
    ...              Step 1. Turn the ics_16 LED on
    ...              Step 2. Check that the CLI accepted the command
    ...              Step 3. Turn the ics_16 LED off again
    ...              Step 4. Check that the CLI accepted the command
    ...              Step 5. Put the LED back the way the functional state machine drives it
    [Tags]    CLI    WRITE
    VAR    ${sc_log}    ${case_name}-1_ics16.log    scope=TEST
    TRY

        # Step 1. Turn the ics_16 LED on
        ${on}=    IT COMMON - Run Linux Command And Return    sc_led -l ics_16 -c orange -o on
        Log    ${on}

        # Step 2. Check that the CLI accepted the command
        ${on_words}=    Evaluate    [w for w in ('error', 'invalid', 'unknown', 'not found', 'usage', 'failed') if w in $on.lower()]    modules=builtins
        ${on_count}=    Get Length    ${on_words}
        Should Be Equal As Integers    ${on_count}    0    msg=The sc_led command did not turn the ics_16 LED on, it answered: ${on_words}. The answer of the CLI was: ${on}

        # Step 3. Turn the ics_16 LED off again
        ${off}=    IT COMMON - Run Linux Command And Return    sc_led -l ics_16 -c orange -o off
        Log    ${off}

        # Step 4. Check that the CLI accepted the command
        ${off_words}=    Evaluate    [w for w in ('error', 'invalid', 'unknown', 'not found', 'usage', 'failed') if w in $off.lower()]    modules=builtins
        ${off_count}=    Get Length    ${off_words}
        Should Be Equal As Integers    ${off_count}    0    msg=The sc_led command did not turn the ics_16 LED off, it answered: ${off_words}. The answer of the CLI was: ${off}
    FINALLY

        # Step 5. Put the LED back the way the functional state machine drives it
        Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_led -l ics_16 -c orange -o off
        Log    The ics_16 LED is put back the way the functional state machine drives it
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

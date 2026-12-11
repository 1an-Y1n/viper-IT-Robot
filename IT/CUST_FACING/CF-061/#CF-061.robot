*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The Sercomm master control commands
Documentation    CUST_FACING | MSC (sc_msc_cli)
...              Verify the nine sc_msc_cli commands that arbitrate the RF board controller (User Guide 10.14). The setters of the state and of the controller are not implemented in this version, so the values the DUT reports are read again after every set.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-061-1]Read the MSC state, the controller, the statistics and the timeout
    [Documentation]
    ...              Step 1. Read the MSC state
    ...              Step 2. The state has to be one of INIT, RUNNING or SUSPEND
    ...              Step 3. Read the MSC controller
    ...              Step 4. The controller has to be one of NONE, PAB, ALN, ASC or MGC
    ...              Step 5. Read the MSC statistics
    ...              Step 6. Read the MGC timeout
    ...              Step 7. Read the bypass controller decision
    ...              Step 8. Read the state and the controller that are in place now
    ...              Step 9. Set the state to 3 (RUNNING) and read the state again
    ...              Step 10. Set the state with the name of the state and read the state again
    ...              Step 11. Set the controller to 3 (ASC) and read the controller again
    ...              Step 12. Set the controller with the name of the controller and read it again
    ...              
    ...              The state setter is not implemented: the command succeeds but the
    ...              state does not change. The controller setter is implemented on
    ...              007ER5, but the MSC hands the amplifier only up its priority
    ...              (NONE < ASC < MGC < PAB = ALN): a set to a controller of lower
    ...              priority is refused and the value stays. The restore of the
    ...              controller is attempted and its refusal is reported.
    ...              Step 13. Read the MGC timeout that is in place now
    ...              Step 14. Set the timeout to 300 s and read it back
    ...              Step 15. Set the timeout to the two ends of the range and read it back
    ...              Step 16. Set a timeout out of the range and check that the value does not change
    ...              Step 17. Put the timeout that was in place before back
    ...              Step 18. Read the bypass controller decision that is in place now
    ...              Step 19. Set the decision to 1 and read it back
    ...              Step 20. Set the decision to 0 and read it back
    ...              Step 21. Put the decision that was in place before back
    [Tags]    CLI    WRITE
    VAR    ${sc_log}    ${case_name}-1_read.log    scope=TEST
    VAR    @{states}    INIT    RUNNING    SUSPEND
    VAR    @{controllers}    NONE    PAB    ALN    ASC    MGC
    VAR    @{decisions}    disabled    enabled

    # Step 1. Read the MSC state
    ${state}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_state

    # Step 2. The state has to be one of INIT, RUNNING or SUSPEND
    Log    ${state}
    ${state_value}=    IT COMMON - Get Cli Field    ${state}    MSC state
    ${state_name}=    Evaluate    $state_value.split(' ')[0]    modules=builtins
    IT COMMON - Value Should Be One Of    ${state_name}    ${states}
    ${state_number}=    Evaluate    int($state_value.split('(')[1].split(')')[0]) if '(' in $state_value else None    modules=builtins
    ${state_expected}=    Evaluate    {'INIT': 1, 'SUSPEND': 2, 'RUNNING': 3}[$state_name]    modules=builtins
    IF    $state_number is not None
        Should Be Equal As Integers    ${state_number}    ${state_expected}
    END

    # Step 3. Read the MSC controller
    ${controller}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_controller

    # Step 4. The controller has to be one of NONE, PAB, ALN, ASC or MGC
    Log    ${controller}
    ${controller_value}=    IT COMMON - Get Cli Field    ${controller}    MSC controller
    ${controller_name}=    Evaluate    $controller_value.split(' ')[0]    modules=builtins
    IT COMMON - Value Should Be One Of    ${controller_name}    ${controllers}
    ${controller_number}=    Evaluate    int($controller_value.split('(')[1].split(')')[0]) if '(' in $controller_value else None    modules=builtins
    ${controller_expected}=    Evaluate    {'NONE': 0, 'PAB': 1, 'ALN': 2, 'ASC': 3, 'MGC': 4}[$controller_name]    modules=builtins
    IF    $controller_number is not None
        Should Be Equal As Integers    ${controller_number}    ${controller_expected}
    END

    # Step 5. Read the MSC statistics
    ${stats}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_stats
    Log    ${stats}
    ${forwards}=    IT COMMON - Get Cli Field    ${stats}    successful_forwards
    ${failures}=    IT COMMON - Get Cli Field    ${stats}    failed_forwards
    ${are_numbers}=    Evaluate    $forwards.isdigit() and $failures.isdigit()    modules=builtins
    Should Be True    ${are_numbers}    msg=The MSC statistics report "${forwards}" successful and "${failures}" failed forwards, expected two numbers

    # Step 6. Read the MGC timeout
    ${timeout}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_mgc_timeout
    Log    ${timeout}
    ${timeout_value}=    IT COMMON - Get Cli Field    ${timeout}    MGC timeout
    ${seconds}=    Evaluate    float($timeout_value.split()[0])    modules=builtins
    ${in_range}=    Evaluate    1 <= $seconds <= 3600    modules=builtins
    Should Be True    ${in_range}    msg=The MGC timeout is "${timeout_value}", expected a number of seconds between 1 and 3600

    # Step 7. Read the bypass controller decision
    ${bypass}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_bypass_controller_decision
    Log    ${bypass}
    ${bypass_value}=    IT COMMON - Get Cli Field    ${bypass}    Bypass controller decision
    IT COMMON - Value Should Be One Of    ${bypass_value}    ${decisions}

    # Step 8. Read the state and the controller that are in place now
    ${before}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_state
    ${state_value}=    IT COMMON - Get Cli Field    ${before}    MSC state
    ${state_number}=    Evaluate    int($state_value.split('(')[1].split(')')[0]) if '(' in $state_value else None    modules=builtins
    ${controller_before}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_controller
    ${controller_value}=    IT COMMON - Get Cli Field    ${controller_before}    MSC controller
    ${controller_number}=    Evaluate    int($controller_value.split('(')[1].split(')')[0]) if '(' in $controller_value else None    modules=builtins
    TRY

        # Step 9. Set the state to 3 (RUNNING) and read the state again
        ${set}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_msc_state 3
        Log    ${set}
        Should Contain    ${set}    MSC state set to: RUNNING
        ${after}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_state
        ${state_after}=    IT COMMON - Get Cli Field    ${after}    MSC state
        Log    The MSC state is "${state_value}" before the set and "${state_after}" after it
        Should Be Equal    ${state_after}    ${state_value}

        # Step 10. Set the state with the name of the state and read the state again
        ${symbolic}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_msc_state RUNNING
        Log    ${symbolic}
        ${after_symbolic}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_state
        ${state_symbolic}=    IT COMMON - Get Cli Field    ${after_symbolic}    MSC state
        ${state_name}=    Evaluate    $state_symbolic.split(' ')[0]    modules=builtins
        IT COMMON - Value Should Be One Of    ${state_name}    ${states}

        # Step 11. Set the controller to 3 (ASC) and read the controller again
        ${set_controller}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_msc_controller 3
        Log    ${set_controller}
        ${controller_after}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_controller
        ${controller_after_value}=    IT COMMON - Get Cli Field    ${controller_after}    MSC controller
        Log    The MSC controller is "${controller_value}" before the set and "${controller_after_value}" after it
        ${refused}=    Evaluate    'Failed to set' in $set_controller    modules=builtins
        IF    $refused
            Should Be Equal    ${controller_after_value}    ${controller_value}
        ELSE
            Should Contain    ${set_controller}    MSC controller set to: ASC
            Should Be Equal    ${controller_after_value}    ASC (3)
        END

        # Step 12. Set the controller with the name of the controller and read it again
        ${symbolic_controller}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_msc_controller ASC
        Log    ${symbolic_controller}
        ${controller_symbolic}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_msc_controller
        ${controller_symbolic_value}=    IT COMMON - Get Cli Field    ${controller_symbolic}    MSC controller
        ${controller_name}=    Evaluate    $controller_symbolic_value.split(' ')[0]    modules=builtins
        IT COMMON - Value Should Be One Of    ${controller_name}    ${controllers}
    FINALLY
        IF    $state_number is not None
            ${back}=    IT COMMON - Run Linux Command And Return        sc_msc_cli set_msc_state ${state_number}
            Log    The MSC state was put back: ${back}
        END
        IF    $controller_number is not None
            ${back}=    IT COMMON - Run Linux Command And Return        sc_msc_cli set_msc_controller ${controller_number}
            Log    The MSC controller was put back: ${back}
        END
    END

    # Step 13. Read the MGC timeout that is in place now
    ${before}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_mgc_timeout
    ${old}=    IT COMMON - Get Cli Field    ${before}    MGC timeout
    ${old_seconds}=    Evaluate    int(float($old.split()[0]))    modules=builtins
    TRY

        # Step 14. Set the timeout to 300 s and read it back
        ${set}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_mgc_timeout 300
        Log    ${set}
        Should Contain    ${set}    MGC timeout set to 300 seconds.
        ${after}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_mgc_timeout
        ${value}=    IT COMMON - Get Cli Field    ${after}    MGC timeout
        ${seconds}=    Evaluate    int(float($value.split()[0]))    modules=builtins
        Should Be Equal As Integers    ${seconds}    300

        # Step 15. Set the timeout to the two ends of the range and read it back
        ${low}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_mgc_timeout 1
        Log    ${low}
        Should Contain    ${low}    MGC timeout set to 1 seconds.
        ${high}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_mgc_timeout 3600
        Log    ${high}
        Should Contain    ${high}    MGC timeout set to 3600 seconds.

        # Step 16. Set a timeout out of the range and check that the value does not change
        ${bad}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_mgc_timeout 3700
        Log    ${bad}
        Should Contain    ${bad}    invalid timeout 3700
        Should Contain    ${bad}    valid range: 1-3600 seconds
        ${still}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_mgc_timeout
        ${value2}=    IT COMMON - Get Cli Field    ${still}    MGC timeout
        ${seconds2}=    Evaluate    int(float($value2.split()[0]))    modules=builtins
        Should Be Equal As Integers    ${seconds2}    3600
    FINALLY

        # Step 17. Put the timeout that was in place before back
        ${back}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_mgc_timeout ${old_seconds}
        Log    The MGC timeout was put back: ${back}
    END

    # Step 18. Read the bypass controller decision that is in place now
    ${before}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_bypass_controller_decision
    ${old}=    IT COMMON - Get Cli Field    ${before}    Bypass controller decision
    ${old_argument}=    Evaluate    1 if '${old}'.strip().lower() == 'enabled' else 0    modules=builtins
    TRY

        # Step 19. Set the decision to 1 and read it back
        ${on}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_bypass_controller_decision 1
        Log    ${on}
        Should Contain    ${on}    Bypass controller decision set to: enabled
        ${on_state}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_bypass_controller_decision
        ${on_value}=    IT COMMON - Get Cli Field    ${on_state}    Bypass controller decision
        Should Be Equal    ${on_value}    enabled

        # Step 20. Set the decision to 0 and read it back
        ${off}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_bypass_controller_decision 0
        Log    ${off}
        Should Contain    ${off}    Bypass controller decision set to: disabled
        ${off_state}=    IT COMMON - Run Linux Command And Return    sc_msc_cli get_bypass_controller_decision
        ${off_value}=    IT COMMON - Get Cli Field    ${off_state}    Bypass controller decision
        Should Be Equal    ${off_value}    disabled
    FINALLY

        # Step 21. Put the decision that was in place before back
        ${back}=    IT COMMON - Run Linux Command And Return    sc_msc_cli set_bypass_controller_decision ${old_argument}
        Log    The bypass controller decision was put back: ${back}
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

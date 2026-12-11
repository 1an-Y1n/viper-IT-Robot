*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The SSH authentication settings and the idle timeout
Documentation    CUST_FACING | SSH (Ch14)
...              Verify the SSH password authentication, the public key authentication and the idle timeout (User Guide 14.2). The settings are changed and put back, so the suite carries the BENCH tag: a unit that is locked out by the settings cannot be reached any more. The DUT refuses to disable an authentication method when no user could log in with the other one, so the suite checks what the DUT reports.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${password_setting}    ${NONE}
${key_setting}    ${NONE}
${timeout_setting}    ${NONE}
*** Test Cases ***
[CF-058-1]Read the authentication settings and the idle timeout
    [Documentation]
    ...              Step 1. Run debug ssh show auths
    ...              Step 2. The answer has to report the two authentication settings
    ...              Step 3. Run debug ssh show idle-timeout
    ...              Step 4. The answer has to report the idle timeout
    ...              Step 5. Read the settings that are in place now
    ...              Step 6. Enable the password authentication and read the settings again
    ...              Step 7. Try to disable the password authentication and read the settings again
    ...              Step 8. Enable the public key authentication and try to disable it again
    ...              Step 9. Set the idle timeout to 60 s, read it back and set it back
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_settings.log    scope=TEST

    # Step 1. Run debug ssh show auths
    ${auths}=    IT COMMON - Run Clish Command And Return    debug ssh show auths

    # Step 2. The answer has to report the two authentication settings
    Log    ${auths}
    ${password}=    IT COMMON - Get Cli Field    ${auths}    Password Authentication
    ${key}=    IT COMMON - Get Cli Field    ${auths}    Public Key Authentication
    ${known}=    Evaluate    $password.strip().lower() in ('yes', 'no') and $key.strip().lower() in ('yes', 'no')    modules=builtins
    Should Be True    ${known}    msg=debug ssh show auths reports the password authentication "${password}" and the public key authentication "${key}", expected yes or no

    # Step 3. Run debug ssh show idle-timeout
    ${timeout}=    IT COMMON - Run Clish Command And Return    debug ssh show idle-timeout

    # Step 4. The answer has to report the idle timeout
    Log    ${timeout}
    ${value}=    IT COMMON - Get Cli Field    ${timeout}    SSH Idle Timeout
    ${in_range}=    Evaluate    $value.strip().lower() == 'unset' or (1 <= float($value.strip().rstrip('s')) <= 3600)    modules=builtins
    Should Be True    ${in_range}    msg=The idle timeout is "${value}", expected unset or a number of seconds between 1 and 3600

    # Step 5. Read the settings that are in place now
    ${auths}=    IT COMMON - Run Clish Command And Return    debug ssh show auths
    ${password_before}=    IT COMMON - Get Cli Field    ${auths}    Password Authentication
    ${key_before}=    IT COMMON - Get Cli Field    ${auths}    Public Key Authentication
    ${timeout_before}=    IT COMMON - Run Clish Command And Return    debug ssh show idle-timeout
    ${timeout_value}=    IT COMMON - Get Cli Field    ${timeout_before}    SSH Idle Timeout
    Log    The settings before the case: password authentication ${password_before}, public key authentication ${key_before}, idle timeout ${timeout_value}
    VAR    ${password_setting}    ${password_before}    scope=SUITE
    VAR    ${key_setting}    ${key_before}    scope=SUITE
    VAR    ${timeout_setting}    ${timeout_value}    scope=SUITE
    TRY

        # Step 6. Enable the password authentication and read the settings again
        ${password_on}=    IT COMMON - Run Clish Command And Return    configure ip ssh password-auth
        Log    ${password_on}
        Should Contain    ${password_on}    Password authentication: yes.
        ${auths}=    IT COMMON - Run Clish Command And Return    debug ssh show auths
        IT COMMON - Cli Field Should Equal    ${auths}    Password Authentication    yes
        # The DUT refuses to disable the password authentication when no user
        # could log in with a public key any more (User Guide 14.2), so the
        # setting either changes or it stays as it was.

        # Step 7. Try to disable the password authentication and read the settings again
        ${password_off}=    IT COMMON - Run Clish Command And Return    configure ip ssh password-auth no
        Log    ${password_off}
        ${auths}=    IT COMMON - Run Clish Command And Return    debug ssh show auths
        ${password_after}=    IT COMMON - Get Cli Field    ${auths}    Password Authentication
        ${refused}=    Evaluate    'Cannot disable' in $password_off    modules=builtins
        IF    $refused
            Should Be Equal    ${password_after}    ${password_before}
        ELSE
            Should Be Equal    ${password_after}    no
        END

        # Step 8. Enable the public key authentication and try to disable it again
        ${key_on}=    IT COMMON - Run Clish Command And Return    configure ip ssh public-key-auth
        Log    ${key_on}
        Should Contain    ${key_on}    Public key authentication: yes.
        ${auths}=    IT COMMON - Run Clish Command And Return    debug ssh show auths
        IT COMMON - Cli Field Should Equal    ${auths}    Public Key Authentication    yes
        ${key_off}=    IT COMMON - Run Clish Command And Return    configure ip ssh public-key-auth no
        Log    ${key_off}
        ${auths}=    IT COMMON - Run Clish Command And Return    debug ssh show auths
        ${key_after}=    IT COMMON - Get Cli Field    ${auths}    Public Key Authentication
        ${refused}=    Evaluate    'Cannot disable' in $key_off    modules=builtins
        IF    $refused
            Should Be Equal    ${key_after}    ${key_before}
        ELSE
            Should Be Equal    ${key_after}    no
        END

        # Step 9. Set the idle timeout to 60 s, read it back and set it back
        ${idle_set}=    IT COMMON - Run Clish Command And Return    configure ip ssh idle-timeout 60
        Log    ${idle_set}
        Should Contain    ${idle_set}    SSH idle timeout: 60s.
        ${idle}=    IT COMMON - Run Clish Command And Return    debug ssh show idle-timeout
        Log    ${idle}
        ${idle_value}=    IT COMMON - Get Cli Field    ${idle}    SSH Idle Timeout
        ${seconds}=    Evaluate    float($idle_value.strip().rstrip('s'))    modules=builtins
        Should Be Equal As Numbers    ${seconds}    60
    FINALLY
        IF    '${key_before}'.strip().lower() == 'yes'
            ${key_on_back}=    IT COMMON - Run Clish Command And Return    configure ip ssh public-key-auth
            Log    The public key authentication was enabled again: ${key_on_back}
        END
        ${command}=    Evaluate    'configure ip ssh password-auth' if '${password_before}'.strip().lower() == 'yes' else 'configure ip ssh password-auth no'    modules=builtins
        ${password_back}=    IT COMMON - Run Clish Command And Return    ${command}
        Log    The password authentication was put back: ${password_back}
        IF    '${key_before}'.strip().lower() == 'no'
            ${key_back}=    IT COMMON - Run Clish Command And Return    configure ip ssh public-key-auth no
            Log    The public key authentication was put back: ${key_back}
        END
        ${command}=    Evaluate    'configure ip ssh idle-timeout 0' if '${timeout_value}'.strip().lower() == 'unset' else 'configure ip ssh idle-timeout ' + '${timeout_value}'.strip().rstrip('s')    modules=builtins
        ${timeout_back}=    IT COMMON - Run Clish Command And Return    ${command}
        Log    The idle timeout was put back: ${timeout_back}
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
    IF    $key_setting is not None and '${key_setting}'.strip().lower() == 'yes'
        ${out}=    IT COMMON - Run Clish Command And Return    configure ip ssh public-key-auth
        Log    The public key authentication was enabled again: ${out}
    END
    IF    $password_setting is not None
        ${command}=    Evaluate    'configure ip ssh password-auth' if '${password_setting}'.strip().lower() == 'yes' else 'configure ip ssh password-auth no'    modules=builtins
        ${out}=    IT COMMON - Run Clish Command And Return    ${command}
        Log    The password authentication was put back: ${out}
    END
    IF    $key_setting is not None and '${key_setting}'.strip().lower() == 'no'
        ${out}=    IT COMMON - Run Clish Command And Return    configure ip ssh public-key-auth no
        Log    The public key authentication was put back: ${out}
    END
    IF    $timeout_setting is not None
        ${command}=    Evaluate    'configure ip ssh idle-timeout 0' if '${timeout_setting}'.strip().lower() == 'unset' else 'configure ip ssh idle-timeout ' + '${timeout_setting}'.strip().rstrip('s')    modules=builtins
        ${out}=    IT COMMON - Run Clish Command And Return    ${command}
        Log    The idle timeout was put back: ${out}
    END
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

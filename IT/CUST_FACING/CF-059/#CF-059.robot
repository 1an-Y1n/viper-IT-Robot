*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The user and the key management
Documentation    CUST_FACING | SSH (Ch14)
...              Verify the user management, the client public key management, the host public key management and the live sessions (User Guide 14.3, 14.4, 14.5, 14.6). The table of the DUT holds 32 users, so a user is removed to make room for the one of the case; the removed user is put back with the hash it had.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${user}    cf059a
${user_without_password}    cf059b
${key_file}    /tmp/cf059_key
${test_hash}    $6$cftestiv1$l94R8HtfZm2/2r7kU0f/Y7iqhKSPVLzaLyPVpZG3bTaLgXDWUD/gMNOS.1OpcU6u0tPy0ou7Eb9BicVEPkCWM/
${displaced}    ${NONE}
${displaced_hash}    ${NONE}
*** Test Cases ***
[CF-059-1]Add a user to the table of the DUT and remove it again
    [Documentation]
    ...              Step 1. Read the table of the configured users
    ...              Step 2. Remove a user when the table is full, so that the user of the case fits
    ...              Step 3. Create the user with a password
    ...              Step 4. The table has to hold the user
    ...              Step 5. Set the password of the user in the hashed form and read the table again
    ...              Step 6. Remove the user again
    ...              Step 7. Create the user of the case again
    ...              Step 8. Generate a key pair on the DUT
    ...              Step 9. Import the public key for the user of the case
    ...              Step 10. The key has to be shown for the user and in the list of all the users
    ...              Step 11. Import a second key for the same user, which replaces the first one
    ...              Step 12. Delete the key and read the answer of the DUT
    ...              Step 13. Remove the user of the case again
    ...              Step 14. Generate a host key pair
    ...              Step 15. The host key has to be shown
    ...              Step 16. Clear the host keys, so that the default keys of OpenSSH are back
    ...              Step 17. The DUT has to report that there is no RSA host key any more
    ...              Step 18. Create a user without a password
    ...              Step 19. The table has to hold the user with an empty password
    ...              Step 20. Import a public key without naming a user, so that it belongs to the current user
    ...              Step 21. Put the key of the current user back
    ...              Step 22. Remove the user without a password again
    ...              Step 23. Read the live sessions
    [Tags]    CLI    WRITE
    VAR    ${sc_log}    ${case_name}-1_user.log    scope=TEST

    # Step 1. Read the table of the configured users
    ${table}=    IT COMMON - Run Clish Command And Return    debug login show configured-users-db
    Log    ${table}

    # Step 2. Remove a user when the table is full, so that the user of the case fits
    ${entries}=    Evaluate    [line for line in $table.splitlines() if 'index=' in line]    modules=builtins
    ${count}=    Get Length    ${entries}
    Log    The table of the DUT holds ${count} users
    ${victim}=    Evaluate    next((line.split('user=')[1].split(',')[0] for line in $entries if 'user=test' in line), None)    modules=builtins
    IF    $count >= 32 and $victim is not None
        ${entry}=    IT COMMON - Get Text After Label    ${table}    user=${victim},
        ${hash}=    IT COMMON - Get Inline Field    ${entry}    pwdHash
        ${remove}=    IT COMMON - Run Clish Command And Return    configure username ${victim} no
        Log    ${remove}
        Should Contain    ${remove}    deleted successfully
        VAR    ${displaced}    ${victim}    scope=SUITE
        VAR    ${displaced_hash}    ${hash}    scope=SUITE
    END

    # Step 3. Create the user with a password
    ${add}=    IT COMMON - Run Clish Command And Return    configure username ${user} password test123
    Log    ${add}
    Should Contain    ${add}    created successfully

    # Step 4. The table has to hold the user
    ${table}=    IT COMMON - Run Clish Command And Return    debug login show configured-users-db
    Should Contain    ${table}    user=${user},
    ${entry}=    IT COMMON - Get Text After Label    ${table}    user=${user},
    ${hash}=    IT COMMON - Get Inline Field    ${entry}    pwdHash
    Log    The hash of the user before is ${hash}

    # Step 5. Set the password of the user in the hashed form and read the table again
    ${set_hash}=    IT COMMON - Run Clish Command And Return    configure username ${user} hashed-password ${test_hash}
    Log    ${set_hash}
    ${table}=    IT COMMON - Run Clish Command And Return    debug login show configured-users-db
    ${entry}=    IT COMMON - Get Text After Label    ${table}    user=${user},
    ${new_hash}=    IT COMMON - Get Inline Field    ${entry}    pwdHash
    Should Be Equal    ${new_hash}    ${test_hash}    msg=The table of the DUT does not hold the hashed password that was set

    # Step 6. Remove the user again
    ${remove}=    IT COMMON - Run Clish Command And Return    configure username ${user} no
    Log    ${remove}
    Should Contain    ${remove}    deleted successfully
    ${table}=    IT COMMON - Run Clish Command And Return    debug login show configured-users-db
    Should Not Contain    ${table}    user=${user},

    # Step 7. Create the user of the case again
    ${add}=    IT COMMON - Run Clish Command And Return    configure username ${user} password test123
    Log    ${add}
    Should Contain    ${add}    created successfully

    # Step 8. Generate a key pair on the DUT
    ${gen}=    IT COMMON - Run Linux Command And Return Marked    rm -f ${key_file} ${key_file}.pub && ssh-keygen -t rsa -b 2048 -N '' -f ${key_file} -q
    Log    ${gen}
    ${pub}=    IT COMMON - Run Linux Command And Return Marked    cut -d' ' -f1,2 ${key_file}.pub
    Log    ${pub}
    ${pub}=    Evaluate    $pub.strip()    modules=builtins
    Should Start With    ${pub}    ssh-rsa

    # Step 9. Import the public key for the user of the case
    ${import}=    IT COMMON - Run Clish Command And Return    configure crypto key import public-key "${pub}" user ${user}
    Log    ${import}
    Should Contain    ${import}    Key added

    # Step 10. The key has to be shown for the user and in the list of all the users
    ${show}=    IT COMMON - Run Clish Command And Return    show ssh client public-key user ${user}
    Log    ${show}
    Should Contain    ${show}    User: ${user}
    Should Contain    ${show}    Key type: rsa
    ${digest}=    Evaluate    $show.split('Public key MD5 digest:')[1].strip().splitlines()[0].strip()    modules=builtins
    Log    The digest of the key is ${digest}

    # Step 11. Import a second key for the same user, which replaces the first one
    ${gen2}=    IT COMMON - Run Linux Command And Return Marked    rm -f ${key_file}2 ${key_file}2.pub && ssh-keygen -t rsa -b 2048 -N '' -f ${key_file}2 -q
    Log    ${gen2}
    ${pub2}=    IT COMMON - Run Linux Command And Return Marked    cut -d' ' -f1,2 ${key_file}2.pub
    ${pub2}=    Evaluate    $pub2.strip()    modules=builtins
    ${import2}=    IT COMMON - Run Clish Command And Return    configure crypto key import public-key "${pub2}" user ${user}
    Log    ${import2}
    Should Contain    ${import2}    Key added
    ${show2}=    IT COMMON - Run Clish Command And Return    show ssh client public-key user ${user}
    ${digest2}=    Evaluate    $show2.split('Public key MD5 digest:')[1].strip().splitlines()[0].strip()    modules=builtins
    Should Not Be Equal    ${digest2}    ${digest}    msg=The key of ${user} was not replaced by the second import
    ${all}=    IT COMMON - Run Clish Command And Return    show ssh client public-key
    Log    ${all}
    Should Contain    ${all}    User: ${user}

    # Step 12. Delete the key and read the answer of the DUT
    ${delete}=    IT COMMON - Run Clish Command And Return    configure crypto key import public-key "${pub2}" user ${user} no
    Log    ${delete}
    Should Contain    ${delete}    Key deleted
    ${after}=    IT COMMON - Run Clish Command And Return    show ssh client public-key user ${user}
    Log    ${after}
    Should Contain    ${after}    No public key configured for user

    # Step 13. Remove the user of the case again
    ${remove}=    IT COMMON - Run Clish Command And Return    configure username ${user} no
    Log    ${remove}
    Should Contain    ${remove}    deleted successfully

    # Step 14. Generate a host key pair
    ${generate}=    IT COMMON - Run Clish Command And Return    configure crypto key generate
    Log    ${generate}
    Should Contain    ${generate}    SSH host rsa key pair has been successfully generated.

    # Step 15. The host key has to be shown
    ${show}=    IT COMMON - Run Clish Command And Return    show ssh host public-key
    Log    ${show}
    Should Contain    ${show}    AMP PUBLIC KEY:
    Should Contain    ${show}    ssh-rsa

    # Step 16. Clear the host keys, so that the default keys of OpenSSH are back
    ${clear}=    IT COMMON - Run Clish Command And Return    debug ssh clear hostKeys
    Log    ${clear}
    Should Contain    ${clear}    SSH host keys cleared.

    # Step 17. The DUT has to report that there is no RSA host key any more
    ${after}=    IT COMMON - Run Clish Command And Return    show ssh host public-key
    Log    ${after}
    Should Contain    ${after}    No RSA host key found.

    # Step 18. Create a user without a password
    ${add}=    IT COMMON - Run Clish Command And Return    configure username ${user_without_password}
    Log    ${add}
    Should Contain    ${add}    created successfully

    # Step 19. The table has to hold the user with an empty password
    ${table}=    IT COMMON - Run Clish Command And Return    debug login show configured-users-db
    ${entry}=    IT COMMON - Get Text After Label    ${table}    user=${user_without_password},
    ${hash}=    Evaluate    $entry.split('pwdHash=')[1].strip()    modules=builtins
    Should Be Equal    ${hash}    ${EMPTY}    msg=The user ${user_without_password} does not have an empty password
    ${original}=    IT COMMON - Run Linux Command And Return Marked    cat /mnt/sc_nonvol/ssh/authorized_keys/${SSH_DUT_IT}[username]
    Log    ${original}
    ${original_key}=    Evaluate    $original.strip()    modules=builtins
    ${has_original}=    Evaluate    $original_key.startswith('ssh-')    modules=builtins

    # Step 20. Import a public key without naming a user, so that it belongs to the current user
    ${gen}=    IT COMMON - Run Linux Command And Return Marked    rm -f ${key_file}3 ${key_file}3.pub && ssh-keygen -t rsa -b 2048 -N '' -f ${key_file}3 -q
    Log    ${gen}
    ${pub}=    IT COMMON - Run Linux Command And Return Marked    cut -d' ' -f1,2 ${key_file}3.pub
    ${pub}=    Evaluate    $pub.strip()    modules=builtins
    ${import}=    IT COMMON - Run Clish Command And Return    configure crypto key import public-key "${pub}"
    Log    ${import}
    Should Contain    ${import}    Key added
    ${show}=    IT COMMON - Run Clish Command And Return    show ssh client public-key
    Log    ${show}
    Should Contain    ${show}    User: ${SSH_DUT_IT}[username]

    # Step 21. Put the key of the current user back
    IF    $has_original
        ${restore}=    IT COMMON - Run Clish Command And Return    configure crypto key import public-key "${original_key}"
        Log    The key of the current user was put back: ${restore}
    ELSE
        ${delete}=    IT COMMON - Run Clish Command And Return    configure crypto key import public-key "${pub}" no
        Log    ${delete}
    END

    # Step 22. Remove the user without a password again
    ${remove}=    IT COMMON - Run Clish Command And Return    configure username ${user_without_password} no
    Log    ${remove}
    Should Contain    ${remove}    deleted successfully

    # Step 23. Read the live sessions
    ${sessions}=    IT COMMON - Run Clish Command And Return    show users
    Log    ${sessions}
    Should Contain    ${sessions}    USER
    Should Contain    ${sessions}    ${SSH_DUT_IT}[username]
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
    ${cleanup}=    IT COMMON - Run Clish Command And Return    configure username ${user} no
    Log    ${cleanup}
    ${cleanup}=    IT COMMON - Run Clish Command And Return    configure username ${user_without_password} no
    Log    ${cleanup}
    IF    $displaced is not None
        ${restore}=    IT COMMON - Run Clish Command And Return    configure username ${displaced} hashed-password ${displaced_hash}
        Log    The user ${displaced} was put back: ${restore}
    END
    ${files}=    IT COMMON - Run Linux Command And Return Marked    rm -f ${key_file} ${key_file}.pub ${key_file}2 ${key_file}2.pub ${key_file}3 ${key_file}3.pub
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

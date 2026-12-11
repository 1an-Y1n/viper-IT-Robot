*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The SSH login to the embedded cable modem
Documentation    CUST_FACING | SSH (Ch14)
...              Verify the standard operating procedure to log in to the embedded cable modem from the eAMP (User Guide 14.7). The eight character password of the procedure is made by HttpPoD.exe, which is a tool of the bench, so the suite checks the steps that the DUT can answer: the modem is operational, it is reachable and its ssh server asks for a password.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-060-1]Check that the embedded cable modem is operational
    [Documentation]
    ...              Step 1. Read the registration status of the modem
    ...              Step 2. The modem has to be operational
    ...              Step 3. Check that the modem answers on its management address
    ...              Step 4. Run the ssh command of the procedure from the DUT
    ...              Step 5. The ssh server of the modem has to answer with a password prompt
    ...              Step 6. The login itself needs the password of HttpPoD.exe, which is a step
    ...                      of the bench
    [Tags]    CLI
    VAR    ${sc_log}    ${case_name}-1_ecm.log    scope=TEST

    # Step 1. Read the registration status of the modem
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_snmp_cm_status

    # Step 2. The modem has to be operational
    Log    ${status}
    Should Contain    ${status}    eCM is OPERATIONAL

    # Step 3. Check that the modem answers on its management address
    ${ping}=    IT COMMON - Run Linux Command And Return    ping -c 2 -W 3 ${CM_SNMP_ADDRESS}    timeout=30
    Log    ${ping}
    Should Contain    ${ping}    0% packet loss    msg=The embedded cable modem does not answer on ${CM_SNMP_ADDRESS}:\n${ping}

    # Step 4. Run the ssh command of the procedure from the DUT
    ${ssh}=    IT COMMON - Run Linux Command And Return Marked    ssh -l '' -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -o ConnectTimeout=10 root@${CM_SNMP_ADDRESS} exit 2>&1    timeout=40
    Log    ${ssh}

    # Step 5. The ssh server of the modem has to answer with a password prompt
    Should Contain    ${ssh}    Permission denied    msg=The ssh server of the embedded cable modem did not ask for a password:\n${ssh}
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

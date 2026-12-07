*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Check the login and the prompts of the three shells
Documentation    CUST_FACING | System & Basic Configuration
...              Check that the tester can log in with the default account and that the expected prompts are seen (User Guide 1.1). The MAC address in front of the clish prompt is the one of the DUT, so the prompt is checked by its end.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-002-1]Log in with the default account and check the clish prompt
    [Documentation]
    ...              Step 1. The suite logs in with the default account of the template, the login itself is done by the suite setup
    ...              Step 2. Run a command on the clish shell
    ...              Step 3. The prompt of the clish shell has to be the one of the template
    [Tags]    CLI
    VAR    ${sc_log}    ${case_name}-1_clish_prompt.log    scope=TEST
    ${account}=    Evaluate    $SSH_DUT_IT['username']    modules=builtins
    Should Be Equal    ${account}    admin    msg=The suite does not log in with the default account of the template
    ${buffer}=    IT COMMON - Run Clish Command And Return Raw    show version
    Log    ${buffer}
    ${lines}=    Evaluate    [line for line in $buffer.splitlines() if 'FDX-AMP>$' in line]    modules=builtins
    Should Not Be Empty    ${lines}    msg=The clish shell of the DUT did not answer with its prompt
    ${prompt}=    Evaluate    $lines[-1].strip()    modules=builtins
    Log    The prompt of the clish shell is ${prompt}
    Should Start With    ${prompt}    [    msg=The clish prompt of the DUT does not carry the MAC address of the DUT: ${prompt}
    Should End With    ${prompt}    FDX-AMP>$    msg=The prompt of the clish shell is not the one of the template: ${prompt}

[CF-002-2]Enter the linux shell and check its prompt
    [Documentation]
    ...              Step 1. Execute debug shell on the clish shell
    ...              Step 2. The prompt of the linux shell has to be bash-3.2#
    ...              Step 3. Leave the linux shell again, the prompt of the clish comes back
    [Tags]    CLI
    VAR    ${sc_log}    ${case_name}-2_linux_prompt.log    scope=TEST
    ${buffer}=    IT COMMON - Run Clish Command And Return Buffer    debug shell    timeout=20    prompt=bash-3.2#
    Log    ${buffer}
    ${lines}=    Evaluate    [line for line in $buffer.splitlines() if 'bash-3.2#' in line]    modules=builtins
    Should Not Be Empty    ${lines}    msg=debug shell did not answer with the prompt of the linux shell
    ${out}=    IT COMMON - Run Clish Command And Return Raw    exit    prompt=FDX-AMP>$
    Log    ${out}
    Should Contain    ${out}    FDX-AMP>$    msg=The linux shell did not give the clish shell back

[CF-002-3]Check the prompt of the Broadcom HAL
    [Documentation]
    ...              Step 1. Reach the HAL through the brcmhal wrapper of the linux shell
    ...              Step 2. The prompt of the HAL has to be there
    [Tags]    CLI
    VAR    ${sc_log}    ${case_name}-3_hal_prompt.log    scope=TEST
    ${hal}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -c '' -s /tmp/brcmhal.sock -t 2000    timeout=60
    Log    ${hal}
    Should Contain    ${hal}    hal>    msg=The HAL of the DUT did not print its prompt

[CF-002-4]Check the three Broadcom CLI wrappers
    [Documentation]
    ...              Step 1. Enter the brcmsystem wrapper and check its prompt
    ...              Step 2. Enter the brcmhal wrapper and check its prompt
    ...              Step 3. Enter the brcmupgrade wrapper and check its prompt
    [Tags]    CLI
    VAR    ${sc_log}    ${case_name}-4_cliwrapper.log    scope=TEST
    ${brcmsystem}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -c '' -s /tmp/brcmsystem.sock -t 2000    timeout=60
    Log    ${brcmsystem}
    Should Contain    ${brcmsystem}    brcmsystem>    msg=The brcmsystem wrapper of the DUT did not print its prompt
    ${brcmhal}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -c '' -s /tmp/brcmhal.sock -t 2000    timeout=60
    Log    ${brcmhal}
    Should Contain    ${brcmhal}    hal>    msg=The brcmhal wrapper of the DUT did not print its prompt
    ${brcmupgrade}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -c '' -s /tmp/brcmupgrade.sock -t 2000    timeout=60
    Log    ${brcmupgrade}
    Should Contain    ${brcmupgrade}    brcmupgrade>    msg=The brcmupgrade wrapper of the DUT did not print its prompt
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

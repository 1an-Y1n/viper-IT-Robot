*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The management IP mode
Documentation    CUST_FACING | Sercomm CLI
...              Show the management port IP configuration and change it with the CLISH mgmtip commands (User Guide 10.6). Every mgmtip command restarts the management port of the DUT, so the management connection drops and the suite waits for the DUT to come back. The switch to DHCP is a step of the bench procedure, because it takes the unit off the management network; the suite runs the static steps with the address that is in place and puts the gateway back.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-020-1]Show the management IP configuration
    [Documentation]
    ...              Step 1. Run mgmtip show
    ...              Step 2. The answer has to hold the mode, the address, the netmask and the gateway
    ...              Step 3. The address and the netmask have to be IPv4 addresses
    [Tags]    CLI    BENCH
    VAR    ${sc_log}    ${case_name}-1_mgmtip_show.log    scope=TEST
    VAR    @{modes}    static    dhcp
    ${out}=    IT COMMON - Run Clish Command And Return    mgmtip show
    Log    ${out}
    ${mode}=    IT COMMON - Get Cli Field    ${out}    Mode
    ${address}=    IT COMMON - Get Cli Field    ${out}    Address
    ${netmask}=    IT COMMON - Get Cli Field    ${out}    Netmask
    ${gateway}=    IT COMMON - Get Cli Field Or Default    ${out}    Gateway    ${EMPTY}
    Log    The management port is on ${address}/${netmask} with the gateway ${gateway} in the mode ${mode}
    IT COMMON - Value Should Be One Of    ${mode}    ${modes}
    ${octets}=    Evaluate    $address.split('.')    modules=builtins
    ${count}=    Evaluate    len($octets)    modules=builtins
    Should Be Equal As Integers    ${count}    4    msg=The address of the management port is not an IPv4 address: ${address}
    FOR    ${octet}    IN    @{octets}
        Should Be True    $octet.isdigit() and 0 <= int($octet) <= 255    msg=The address of the management port is not an IPv4 address: ${address}
    END
    ${mask}=    Evaluate    $netmask.split('.')    modules=builtins
    ${mask_count}=    Evaluate    len($mask)    modules=builtins
    Should Be Equal As Integers    ${mask_count}    4    msg=The netmask of the management port is not an IPv4 netmask: ${netmask}
    FOR    ${octet}    IN    @{mask}
        Should Be True    $octet.isdigit() and 0 <= int($octet) <= 255    msg=The netmask of the management port is not an IPv4 netmask: ${netmask}
    END

[CF-020-2]Set the static address of the management port and put the gateway back
    [Documentation]
    ...              Step 1. Read the management IP configuration
    ...              Step 2. Set the static address with the gateway that is in place
    ...              Step 3. The command drops the management connection, wait for the DUT
    ...              Step 4. Read the configuration again and check that it took
    ...              Step 5. Set the static address without the gateway
    ...              Step 6. Read the configuration again, the gateway has to be gone
    ...              Step 7. Put the gateway back
    ...              Step 8. The switch to DHCP is a step of the bench procedure, the unit would leave the management network
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-2_mgmtip_static.log    scope=TEST
    ${out}=    IT COMMON - Run Clish Command And Return    mgmtip show
    Log    ${out}
    ${mode}=    IT COMMON - Get Cli Field    ${out}    Mode
    Should Be Equal    ${mode}    static    msg=The static steps of the template need a management port that is in the static mode, it is in ${mode}
    ${address}=    IT COMMON - Get Cli Field    ${out}    Address
    ${netmask}=    IT COMMON - Get Cli Field    ${out}    Netmask
    ${gateway}=    IT COMMON - Get Cli Field Or Default    ${out}    Gateway    ${EMPTY}
    ${with_gw}=    Evaluate    'mgmtip static ip ' + $address + ' net-mask ' + $netmask + ('' if $gateway == '' else ' gateway ' + $gateway)    modules=builtins
    ${without_gw}=    Evaluate    'mgmtip static ip ' + $address + ' net-mask ' + $netmask    modules=builtins
    TRY
        ${set}=    IT COMMON - Run Clish Command And Return Buffer    ${with_gw}
        Log    ${set}
        Should Contain    ${set}    Management port set to static ${address}/${netmask}
        IT COMMON - Wait For Dut To Come Back    timeout=300    interval=5
        ${after}=    IT COMMON - Run Clish Command And Return    mgmtip show
        Log    ${after}
        IT COMMON - Cli Field Should Equal    ${after}    Mode    static
        IT COMMON - Cli Field Should Equal    ${after}    Address    ${address}
        IT COMMON - Cli Field Should Equal    ${after}    Netmask    ${netmask}
        IT COMMON - Cli Field Should Equal    ${after}    Gateway    ${gateway}
        ${nogw}=    IT COMMON - Run Clish Command And Return Buffer    ${without_gw}
        Log    ${nogw}
        Should Contain    ${nogw}    Management port set to static ${address}/${netmask} (no gateway)
        IT COMMON - Wait For Dut To Come Back    timeout=300    interval=5
        ${after2}=    IT COMMON - Run Clish Command And Return    mgmtip show
        Log    ${after2}
        IT COMMON - Cli Field Should Equal    ${after2}    Mode    static
        IT COMMON - Cli Field Should Equal    ${after2}    Address    ${address}
        IT COMMON - Cli Field Should Equal    ${after2}    Netmask    ${netmask}
        ${left}=    IT COMMON - Get Cli Field Or Default    ${after2}    Gateway    ${EMPTY}
        Should Be Equal    ${left}    ${EMPTY}    msg=The gateway of the management port is still there:\n${after2}
    FINALLY
        ${back}=    IT COMMON - Run Clish Command And Return Buffer    ${with_gw}
        Log    ${back}
        IT COMMON - Wait For Dut To Come Back    timeout=300    interval=5
        ${restored}=    IT COMMON - Run Clish Command And Return    mgmtip show
        Log    ${restored}
        IT COMMON - Cli Field Should Equal    ${restored}    Mode    static
        IT COMMON - Cli Field Should Equal    ${restored}    Address    ${address}
        IT COMMON - Cli Field Should Equal    ${restored}    Netmask    ${netmask}
        IT COMMON - Cli Field Should Equal    ${restored}    Gateway    ${gateway}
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

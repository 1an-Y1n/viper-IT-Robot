*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The management IP mode
Documentation    CUST_FACING | Sercomm CLI
...              Show the management port IP configuration and change it with the CLISH mgmtip commands (User Guide 10.6). The suite switches the port to DHCP, checks that the mode and the address of eth0 change, then runs the static steps of the template (with and without the gateway) and puts the gateway back. Every mgmtip command restarts the management port of the DUT; the management SSH of the bench runs over the IPv6 DOCSIS link (cm0), which the mgmtip commands do not touch, so the connection survives the switch.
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
    ...              Step 4. Read the management IP configuration
    ...              Step 5. Switch the management port to DHCP and check that the mode and the address of eth0 change
    ...              Step 6. Set the static address with the gateway that is in place
    ...              Step 7. The command drops the management connection, wait for the DUT
    ...              Step 8. Read the configuration again and check that it took
    ...              Step 9. Set the static address without the gateway
    ...              Step 10. Read the configuration again, the gateway has to be gone
    ...              Step 11. Put the gateway back
    [Tags]    CLI    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_mgmtip_show.log    scope=TEST
    VAR    @{modes}    static    dhcp

    # Step 1. Run mgmtip show
    ${out}=    IT COMMON - Run Clish Command And Return    mgmtip show
    Log    ${out}

    # Step 2. The answer has to hold the mode, the address, the netmask and the gateway
    ${mode}=    IT COMMON - Get Cli Field    ${out}    Mode
    ${address}=    IT COMMON - Get Cli Field    ${out}    Address
    ${netmask}=    IT COMMON - Get Cli Field    ${out}    Netmask
    ${gateway}=    IT COMMON - Get Cli Field Or Default    ${out}    Gateway    ${EMPTY}
    Log    The management port is on ${address}/${netmask} with the gateway ${gateway} in the mode ${mode}
    IT COMMON - Value Should Be One Of    ${mode}    ${modes}

    # Step 3. The address and the netmask have to be IPv4 addresses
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

    # Step 4. Read the management IP configuration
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

        # Step 5. Switch the management port to DHCP and check that the mode and the address of eth0 change
        ${dhcp}=    IT COMMON - Run Clish Command And Return Buffer    mgmtip dhcp
        Log    ${dhcp}
        Should Contain    ${dhcp}    Management port switched to DHCP
        Sleep    15
        ${dhcp_show}=    IT COMMON - Run Clish Command And Return    mgmtip show
        Log    ${dhcp_show}
        IT COMMON - Cli Field Should Equal    ${dhcp_show}    Mode    dhcp
        ${eth0}=    IT COMMON - Run Linux Command And Return    ip addr show eth0
        Log    ${eth0}
        Should Contain    ${eth0}    inet     msg=The DHCP client of the management port did not get an address on eth0:\n${eth0}

        # Step 6. Set the static address with the gateway that is in place
        ${set}=    IT COMMON - Run Clish Command And Return Buffer    ${with_gw}
        Log    ${set}
        Should Contain    ${set}    Management port set to static ${address}/${netmask}

        # Step 7. The command drops the management connection, wait for the DUT
        IT COMMON - Wait For Dut To Come Back    timeout=300    interval=5

        # Step 8. Read the configuration again and check that it took
        ${after}=    IT COMMON - Run Clish Command And Return    mgmtip show
        Log    ${after}
        IT COMMON - Cli Field Should Equal    ${after}    Mode    static
        IT COMMON - Cli Field Should Equal    ${after}    Address    ${address}
        IT COMMON - Cli Field Should Equal    ${after}    Netmask    ${netmask}
        IT COMMON - Cli Field Should Equal    ${after}    Gateway    ${gateway}

        # Step 9. Set the static address without the gateway
        ${nogw}=    IT COMMON - Run Clish Command And Return Buffer    ${without_gw}
        Log    ${nogw}
        Should Contain    ${nogw}    Management port set to static ${address}/${netmask} (no gateway)

        # Step 10. Read the configuration again, the gateway has to be gone
        IT COMMON - Wait For Dut To Come Back    timeout=300    interval=5
        ${after2}=    IT COMMON - Run Clish Command And Return    mgmtip show
        Log    ${after2}
        IT COMMON - Cli Field Should Equal    ${after2}    Mode    static
        IT COMMON - Cli Field Should Equal    ${after2}    Address    ${address}
        IT COMMON - Cli Field Should Equal    ${after2}    Netmask    ${netmask}
        ${left}=    IT COMMON - Get Cli Field Or Default    ${after2}    Gateway    ${EMPTY}
        Should Be Equal    ${left}    ${EMPTY}    msg=The gateway of the management port is still there:\n${after2}
    FINALLY

        # Step 11. Put the gateway back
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

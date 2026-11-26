*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Check that the configuration survives a reboot
Documentation    CUST_FACING | Comcast CLI
...              Reboot the DUT and check that every configuration is the same as it was before the reboot, in the clish, in ampapp_data.json and in the HAL (User Guide 3.5). The reboot takes the management connection away, so the case waits for the unit to come back.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-015-1]Read the configuration, reboot the DUT and read the configuration again
    [Documentation]
    ...              Step 1. Read the configuration of the DUT: the clish views, ampapp_data.json and the HAL
    ...              Step 2. Reboot the DUT with the reset command of the clish
    ...              Step 3. Wait until the DUT comes back and check that it really rebooted
    ...              Step 4. Read the configuration again
    ...              Step 5. Compare it with the configuration of before the reboot
    [Tags]    CUST_FACING    CLI    FILE    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_reboot.log    scope=TEST
    ${before_ds_north_enter}=    IT COMMON - Fdx Enter View    configure ds-profile north    ds-profile-north
    ${before_ds_north}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    show configuration
    ${before_ds_north_exit}=    IT COMMON - Fdx Exit View    ds-profile-north
    ${before_ds_south_enter}=    IT COMMON - Fdx Enter View    configure ds-profile south    ds-profile-south
    ${before_ds_south}=    IT COMMON - Run Fdx View Command And Return    ds-profile-south    show configuration
    ${before_ds_south_exit}=    IT COMMON - Fdx Exit View    ds-profile-south
    ${before_us_north_enter}=    IT COMMON - Fdx Enter View    configure us-profile north    us-profile-north
    ${before_us_north}=    IT COMMON - Run Fdx View Command And Return    us-profile-north    show configuration
    ${before_us_north_exit}=    IT COMMON - Fdx Exit View    us-profile-north
    ${before_us_south_enter}=    IT COMMON - Fdx Enter View    configure us-profile south    us-profile-south
    ${before_us_south}=    IT COMMON - Run Fdx View Command And Return    us-profile-south    show configuration
    ${before_us_south_exit}=    IT COMMON - Fdx Exit View    us-profile-south
    ${before_spectrum_enter}=    IT COMMON - Fdx Enter View    configure spectrum    spectrum
    ${before_spectrum}=    IT COMMON - Run Fdx View Command And Return    spectrum    show configuration
    ${before_spectrum_exit}=    IT COMMON - Fdx Exit View    spectrum
    ${before_file}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json
    ${before_north_cfg}=    IT COMMON - Get Dict Field    ${before_file}    north_port_configuration
    ${before_north_text}=    Evaluate    json.dumps($before_north_cfg, sort_keys=True)    modules=json
    ${before_south_cfg}=    IT COMMON - Get Dict Field    ${before_file}    south_port_configuration
    ${before_south_text}=    Evaluate    json.dumps($before_south_cfg, sort_keys=True)    modules=json
    ${before_spectrum_cfg}=    IT COMMON - Get Dict Field    ${before_file}    spectrum_allocation
    ${before_spectrum_text}=    Evaluate    json.dumps($before_spectrum_cfg, sort_keys=True)    modules=json
    ${before_hal_north_hal}=    IT COMMON - Run Dut Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c north    timeout=60
    Log    ${before_hal_north_hal}
    ${before_hal_north_begin}=    Evaluate    $before_hal_north_hal.index('{')    modules=builtins
    ${before_hal_north_end}=    Evaluate    $before_hal_north_hal.rindex('}')    modules=builtins
    ${before_hal_north_block}=    Evaluate    $before_hal_north_hal[$before_hal_north_begin + 1:$before_hal_north_end]    modules=builtins
    ${before_hal_north_json}=    Evaluate    json.loads($before_hal_north_block)    modules=json
    ${before_hal_north_text}=    Evaluate    json.dumps($before_hal_north_json, sort_keys=True)    modules=json
    ${before_hal_south_hal}=    IT COMMON - Run Dut Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c south    timeout=60
    Log    ${before_hal_south_hal}
    ${before_hal_south_begin}=    Evaluate    $before_hal_south_hal.index('{')    modules=builtins
    ${before_hal_south_end}=    Evaluate    $before_hal_south_hal.rindex('}')    modules=builtins
    ${before_hal_south_block}=    Evaluate    $before_hal_south_hal[$before_hal_south_begin + 1:$before_hal_south_end]    modules=builtins
    ${before_hal_south_json}=    Evaluate    json.loads($before_hal_south_block)    modules=json
    ${before_hal_south_text}=    Evaluate    json.dumps($before_hal_south_json, sort_keys=True)    modules=json
    ${before_hal_spectrum_hal}=    IT COMMON - Run Dut Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c spectrum    timeout=60
    Log    ${before_hal_spectrum_hal}
    ${before_hal_spectrum_begin}=    Evaluate    $before_hal_spectrum_hal.index('{')    modules=builtins
    ${before_hal_spectrum_end}=    Evaluate    $before_hal_spectrum_hal.rindex('}')    modules=builtins
    ${before_hal_spectrum_block}=    Evaluate    $before_hal_spectrum_hal[$before_hal_spectrum_begin + 1:$before_hal_spectrum_end]    modules=builtins
    ${before_hal_spectrum_json}=    Evaluate    json.loads($before_hal_spectrum_block)    modules=json
    ${before_hal_spectrum_text}=    Evaluate    json.dumps($before_hal_spectrum_json, sort_keys=True)    modules=json
    ${boot_before}=    IT COMMON - Run Dut Root Command And Return    cat /proc/sys/kernel/random/boot_id
    Should Match Regexp    ${boot_before}    ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$
    Run Keyword And Ignore Error    IT COMMON - Run Fdx Command And Return    reset
    IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10
    ${start}=    Evaluate    time.monotonic()    modules=time
    ${rebooted}=    Evaluate    False    modules=builtins
    WHILE    time.monotonic() - $start < 900
        TRY
            ${boot_now}=    IT COMMON - Run Dut Root Command And Return    cat /proc/sys/kernel/random/boot_id
            ${rebooted}=    Evaluate    $boot_now != $boot_before    modules=builtins
        EXCEPT
            Log    The DUT does not answer yet
        END
        IF    $rebooted
            BREAK
        END
        TRY
            IT COMMON - Wait For Dut To Come Back    timeout=60    interval=5
        EXCEPT
            Log    The DUT is not back yet
        END
        Sleep    10
    END
    Should Be True    ${rebooted}    msg=The DUT has not rebooted, the boot id is still ${boot_before}.
    ${after_ds_north_enter}=    IT COMMON - Fdx Enter View    configure ds-profile north    ds-profile-north
    ${after_ds_north}=    IT COMMON - Run Fdx View Command And Return    ds-profile-north    show configuration
    ${after_ds_north_exit}=    IT COMMON - Fdx Exit View    ds-profile-north
    ${after_ds_south_enter}=    IT COMMON - Fdx Enter View    configure ds-profile south    ds-profile-south
    ${after_ds_south}=    IT COMMON - Run Fdx View Command And Return    ds-profile-south    show configuration
    ${after_ds_south_exit}=    IT COMMON - Fdx Exit View    ds-profile-south
    ${after_us_north_enter}=    IT COMMON - Fdx Enter View    configure us-profile north    us-profile-north
    ${after_us_north}=    IT COMMON - Run Fdx View Command And Return    us-profile-north    show configuration
    ${after_us_north_exit}=    IT COMMON - Fdx Exit View    us-profile-north
    ${after_us_south_enter}=    IT COMMON - Fdx Enter View    configure us-profile south    us-profile-south
    ${after_us_south}=    IT COMMON - Run Fdx View Command And Return    us-profile-south    show configuration
    ${after_us_south_exit}=    IT COMMON - Fdx Exit View    us-profile-south
    ${after_spectrum_enter}=    IT COMMON - Fdx Enter View    configure spectrum    spectrum
    ${after_spectrum}=    IT COMMON - Run Fdx View Command And Return    spectrum    show configuration
    ${after_spectrum_exit}=    IT COMMON - Fdx Exit View    spectrum
    ${after_file}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json
    ${after_north_cfg}=    IT COMMON - Get Dict Field    ${after_file}    north_port_configuration
    ${after_north_text}=    Evaluate    json.dumps($after_north_cfg, sort_keys=True)    modules=json
    ${after_south_cfg}=    IT COMMON - Get Dict Field    ${after_file}    south_port_configuration
    ${after_south_text}=    Evaluate    json.dumps($after_south_cfg, sort_keys=True)    modules=json
    ${after_spectrum_cfg}=    IT COMMON - Get Dict Field    ${after_file}    spectrum_allocation
    ${after_spectrum_text}=    Evaluate    json.dumps($after_spectrum_cfg, sort_keys=True)    modules=json
    ${after_hal_north_hal}=    IT COMMON - Run Dut Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c north    timeout=60
    Log    ${after_hal_north_hal}
    ${after_hal_north_begin}=    Evaluate    $after_hal_north_hal.index('{')    modules=builtins
    ${after_hal_north_end}=    Evaluate    $after_hal_north_hal.rindex('}')    modules=builtins
    ${after_hal_north_block}=    Evaluate    $after_hal_north_hal[$after_hal_north_begin + 1:$after_hal_north_end]    modules=builtins
    ${after_hal_north_json}=    Evaluate    json.loads($after_hal_north_block)    modules=json
    ${after_hal_north_text}=    Evaluate    json.dumps($after_hal_north_json, sort_keys=True)    modules=json
    ${after_hal_south_hal}=    IT COMMON - Run Dut Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c south    timeout=60
    Log    ${after_hal_south_hal}
    ${after_hal_south_begin}=    Evaluate    $after_hal_south_hal.index('{')    modules=builtins
    ${after_hal_south_end}=    Evaluate    $after_hal_south_hal.rindex('}')    modules=builtins
    ${after_hal_south_block}=    Evaluate    $after_hal_south_hal[$after_hal_south_begin + 1:$after_hal_south_end]    modules=builtins
    ${after_hal_south_json}=    Evaluate    json.loads($after_hal_south_block)    modules=json
    ${after_hal_south_text}=    Evaluate    json.dumps($after_hal_south_json, sort_keys=True)    modules=json
    ${after_hal_spectrum_hal}=    IT COMMON - Run Dut Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c spectrum    timeout=60
    Log    ${after_hal_spectrum_hal}
    ${after_hal_spectrum_begin}=    Evaluate    $after_hal_spectrum_hal.index('{')    modules=builtins
    ${after_hal_spectrum_end}=    Evaluate    $after_hal_spectrum_hal.rindex('}')    modules=builtins
    ${after_hal_spectrum_block}=    Evaluate    $after_hal_spectrum_hal[$after_hal_spectrum_begin + 1:$after_hal_spectrum_end]    modules=builtins
    ${after_hal_spectrum_json}=    Evaluate    json.loads($after_hal_spectrum_block)    modules=json
    ${after_hal_spectrum_text}=    Evaluate    json.dumps($after_hal_spectrum_json, sort_keys=True)    modules=json
    Should Be Equal    ${after_ds_north}    ${before_ds_north}    msg=The clish configuration of ds_north changed over the reboot.
    Should Be Equal    ${after_ds_south}    ${before_ds_south}    msg=The clish configuration of ds_south changed over the reboot.
    Should Be Equal    ${after_us_north}    ${before_us_north}    msg=The clish configuration of us_north changed over the reboot.
    Should Be Equal    ${after_us_south}    ${before_us_south}    msg=The clish configuration of us_south changed over the reboot.
    Should Be Equal    ${after_spectrum}    ${before_spectrum}    msg=The clish configuration of spectrum changed over the reboot.
    Should Be Equal    ${after_north_text}    ${before_north_text}    msg=The configuration of north in ampapp_data.json changed over the reboot.
    Should Be Equal    ${after_hal_north_text}    ${before_hal_north_text}    msg=The configuration of north in the HAL changed over the reboot.
    Should Be Equal    ${after_south_text}    ${before_south_text}    msg=The configuration of south in ampapp_data.json changed over the reboot.
    Should Be Equal    ${after_hal_south_text}    ${before_hal_south_text}    msg=The configuration of south in the HAL changed over the reboot.
    Should Be Equal    ${after_spectrum_text}    ${before_spectrum_text}    msg=The configuration of spectrum in ampapp_data.json changed over the reboot.
    Should Be Equal    ${after_hal_spectrum_text}    ${before_hal_spectrum_text}    msg=The configuration of spectrum in the HAL changed over the reboot.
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

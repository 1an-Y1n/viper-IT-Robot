*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Check that the clish, the file and the HAL agree after a reboot
Documentation    CUST_FACING | Comcast CLI
...              Reboot the DUT, then read the configuration through the clish, ampapp_data.json and the HAL, and check that the three access paths report the same values (User Guide 3.5). Nothing is read before the reboot: the HAL applies the nonvol values only at boot, so the state after the reboot is the one that has to be consistent. The reboot takes the management connection away, so the case waits for the unit to come back.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-014-1]Reboot the DUT and check that the clish, the file and the HAL agree
    [Documentation]
    ...              Step 1. Reboot the DUT with the reset command of the clish
    ...              Step 2. Wait until the DUT comes back and check that it really rebooted
    ...              Step 3. Read the configuration after the reboot: the clish views, ampapp_data.json and the HAL
    ...              Step 4. Check that the three access paths agree: the HAL matches ampapp_data.json, and the clish fields equal the same values in the file
    [Tags]    CLI    FILE    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_reboot.log    scope=TEST

    # Step 1. Reboot the DUT with the reset command of the clish
    ${boot_before}=    IT COMMON - Run Linux Command And Return Marked    cat /proc/sys/kernel/random/boot_id
    ${boot_before}=    Evaluate    $boot_before.strip()    modules=builtins
    Should Match Regexp    ${boot_before}    ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$
    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    reset

    # Step 2. Wait until the DUT comes back and check that it really rebooted
    IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10
    ${start}=    Evaluate    time.monotonic()    modules=time
    ${rebooted}=    Evaluate    False    modules=builtins
    WHILE    time.monotonic() - $start < 900
        TRY
            ${boot_now}=    IT COMMON - Run Linux Command And Return Marked    cat /proc/sys/kernel/random/boot_id
            ${rebooted}=    Evaluate    $boot_now.strip() != $boot_before.strip()    modules=builtins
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

    # Step 3. Read the configuration after the reboot: the clish views, ampapp_data.json and the HAL
    ${after_ds_north_enter}=    IT COMMON - Clish Enter View    configure ds-profile north    ds-profile-north
    ${after_ds_north}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    show configuration
    ${after_ds_north_exit}=    IT COMMON - Clish Exit View    ds-profile-north
    ${after_ds_south_enter}=    IT COMMON - Clish Enter View    configure ds-profile south    ds-profile-south
    ${after_ds_south}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    show configuration
    ${after_ds_south_exit}=    IT COMMON - Clish Exit View    ds-profile-south
    ${after_us_north_enter}=    IT COMMON - Clish Enter View    configure us-profile north    us-profile-north
    ${after_us_north}=    IT COMMON - Run Clish View Command And Return    us-profile-north    show configuration
    ${after_us_north_exit}=    IT COMMON - Clish Exit View    us-profile-north
    ${after_us_south_enter}=    IT COMMON - Clish Enter View    configure us-profile south    us-profile-south
    ${after_us_south}=    IT COMMON - Run Clish View Command And Return    us-profile-south    show configuration
    ${after_us_south_exit}=    IT COMMON - Clish Exit View    us-profile-south
    ${after_spectrum_enter}=    IT COMMON - Clish Enter View    configure spectrum    spectrum
    ${after_spectrum}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
    ${after_spectrum_exit}=    IT COMMON - Clish Exit View    spectrum
    ${after_file}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json
    ${after_north_cfg}=    IT COMMON - Get Dict Field    ${after_file}    north_port_configuration
    ${after_north_text}=    Evaluate    json.dumps($after_north_cfg, sort_keys=True)    modules=json
    ${after_south_cfg}=    IT COMMON - Get Dict Field    ${after_file}    south_port_configuration
    ${after_south_text}=    Evaluate    json.dumps($after_south_cfg, sort_keys=True)    modules=json
    ${after_spectrum_cfg}=    IT COMMON - Get Dict Field    ${after_file}    spectrum_allocation
    ${after_spectrum_text}=    Evaluate    json.dumps($after_spectrum_cfg, sort_keys=True)    modules=json
    ${after_hal_north_hal}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c north    timeout=60
    Log    ${after_hal_north_hal}
    ${after_hal_north_begin}=    Evaluate    $after_hal_north_hal.index('{')    modules=builtins
    ${after_hal_north_end}=    Evaluate    $after_hal_north_hal.rindex('}')    modules=builtins
    ${after_hal_north_block}=    Evaluate    $after_hal_north_hal[$after_hal_north_begin:$after_hal_north_end + 1]    modules=builtins
    ${after_hal_north_json}=    Evaluate    json.loads($after_hal_north_block)    modules=json
    ${after_hal_north_text}=    Evaluate    json.dumps($after_hal_north_json, sort_keys=True)    modules=json
    ${after_hal_south_hal}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c south    timeout=60
    Log    ${after_hal_south_hal}
    ${after_hal_south_begin}=    Evaluate    $after_hal_south_hal.index('{')    modules=builtins
    ${after_hal_south_end}=    Evaluate    $after_hal_south_hal.rindex('}')    modules=builtins
    ${after_hal_south_block}=    Evaluate    $after_hal_south_hal[$after_hal_south_begin:$after_hal_south_end + 1]    modules=builtins
    ${after_hal_south_json}=    Evaluate    json.loads($after_hal_south_block)    modules=json
    ${after_hal_south_text}=    Evaluate    json.dumps($after_hal_south_json, sort_keys=True)    modules=json
    ${after_hal_spectrum_hal}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c spectrum    timeout=60
    Log    ${after_hal_spectrum_hal}
    ${after_hal_spectrum_begin}=    Evaluate    $after_hal_spectrum_hal.index('{')    modules=builtins
    ${after_hal_spectrum_end}=    Evaluate    $after_hal_spectrum_hal.rindex('}')    modules=builtins
    ${after_hal_spectrum_block}=    Evaluate    $after_hal_spectrum_hal[$after_hal_spectrum_begin:$after_hal_spectrum_end + 1]    modules=builtins
    ${after_hal_spectrum_json}=    Evaluate    json.loads($after_hal_spectrum_block)    modules=json
    ${after_hal_spectrum_text}=    Evaluate    json.dumps($after_hal_spectrum_json, sort_keys=True)    modules=json

    # Step 4. Check that the three access paths agree: the HAL matches ampapp_data.json, and the clish fields equal the same values in the file
    IT COMMON - Dicts Should Match Numerically    ${after_north_cfg}    ${after_hal_north_json}    north
    IT COMMON - Dicts Should Match Numerically    ${after_south_cfg}    ${after_hal_south_json}    south
    IT COMMON - Dicts Should Match Numerically    ${after_spectrum_cfg}    ${after_hal_spectrum_json}    spectrum
    ${after_ds_north_psd}=    IT COMMON - Get Dict Field    ${after_north_cfg}    receive_downstream_psd_descriptor
    ${after_ds_north_freq}=    IT COMMON - Get Dict Field    ${after_ds_north_psd}    frequency_range_descriptor
    ${after_ds_north_name}=    IT COMMON - Get Clish Field    ${after_ds_north}    name
    ${after_ds_north_desc}=    IT COMMON - Get Dict Field    ${after_ds_north_psd}    description
    Should Be Equal    ${after_ds_north_name}    ${after_ds_north_desc}    msg=The name of ds_north differs from the file: ${after_ds_north_name} != ${after_ds_north_desc}
    ${after_ds_north_fstart}=    IT COMMON - Get Dict Field    ${after_ds_north_freq}    start_frequency_hz
    IT COMMON - Clish Number Should Equal    ${after_ds_north}    start-freq    ${after_ds_north_fstart}
    ${after_ds_north_fend}=    IT COMMON - Get Dict Field    ${after_ds_north_freq}    end_frequency_hz
    IT COMMON - Clish Number Should Equal    ${after_ds_north}    end-freq    ${after_ds_north_fend}
    ${after_ds_north_pstart}=    IT COMMON - Get Dict Field    ${after_ds_north_freq}    start_downstream_psd_dbmv_per_6mhz
    ${after_ds_north_pstart}=    Evaluate    round(${after_ds_north_pstart}, 2)    modules=builtins
    IT COMMON - Clish Number Should Equal    ${after_ds_north}    start-power    ${after_ds_north_pstart}
    ${after_ds_north_pend}=    IT COMMON - Get Dict Field    ${after_ds_north_freq}    end_downstream_psd_dbmv_per_6mhz
    ${after_ds_north_pend}=    Evaluate    round(${after_ds_north_pend}, 2)    modules=builtins
    IT COMMON - Clish Number Should Equal    ${after_ds_north}    end-power    ${after_ds_north_pend}
    ${after_ds_south_psd}=    IT COMMON - Get Dict Field    ${after_south_cfg}    transmit_downstream_psd_descriptor
    ${after_ds_south_freq}=    IT COMMON - Get Dict Field    ${after_ds_south_psd}    frequency_range_descriptor
    ${after_ds_south_name}=    IT COMMON - Get Clish Field    ${after_ds_south}    name
    ${after_ds_south_desc}=    IT COMMON - Get Dict Field    ${after_ds_south_psd}    description
    Should Be Equal    ${after_ds_south_name}    ${after_ds_south_desc}    msg=The name of ds_south differs from the file: ${after_ds_south_name} != ${after_ds_south_desc}
    ${after_ds_south_fstart}=    IT COMMON - Get Dict Field    ${after_ds_south_freq}    start_frequency_hz
    IT COMMON - Clish Number Should Equal    ${after_ds_south}    start-freq    ${after_ds_south_fstart}
    ${after_ds_south_fend}=    IT COMMON - Get Dict Field    ${after_ds_south_freq}    end_frequency_hz
    IT COMMON - Clish Number Should Equal    ${after_ds_south}    end-freq    ${after_ds_south_fend}
    ${after_ds_south_pstart}=    IT COMMON - Get Dict Field    ${after_ds_south_freq}    start_downstream_psd_dbmv_per_6mhz
    ${after_ds_south_pstart}=    Evaluate    round(${after_ds_south_pstart}, 2)    modules=builtins
    IT COMMON - Clish Number Should Equal    ${after_ds_south}    start-power    ${after_ds_south_pstart}
    ${after_ds_south_pend}=    IT COMMON - Get Dict Field    ${after_ds_south_freq}    end_downstream_psd_dbmv_per_6mhz
    ${after_ds_south_pend}=    Evaluate    round(${after_ds_south_pend}, 2)    modules=builtins
    IT COMMON - Clish Number Should Equal    ${after_ds_south}    end-power    ${after_ds_south_pend}
    ${after_us_north_align}=    IT COMMON - Get Dict Field    ${after_file}    alignment
    ${after_us_north_rlsp}=    IT COMMON - Get Dict Field    ${after_us_north_align}    np_legacy_rlsp
    IT COMMON - Clish Number Should Equal    ${after_us_north}    rlsp    ${after_us_north_rlsp}
    ${after_us_south_align}=    IT COMMON - Get Dict Field    ${after_file}    alignment
    ${after_us_south_rlsp}=    IT COMMON - Get Dict Field    ${after_us_south_align}    sp_legacy_rlsp
    IT COMMON - Clish Number Should Equal    ${after_us_south}    rlsp    ${after_us_south_rlsp}
    ${after_spectrum_ds_begin}=    IT COMMON - Get Dict Field    ${after_spectrum_cfg}    downstream_begin_hz
    IT COMMON - Clish Number Should Equal    ${after_spectrum}    ds-start-freq    ${after_spectrum_ds_begin}
    ${after_spectrum_ds_end}=    IT COMMON - Get Dict Field    ${after_spectrum_cfg}    downstream_end_hz
    IT COMMON - Clish Number Should Equal    ${after_spectrum}    ds-end-freq    ${after_spectrum_ds_end}
    ${after_spectrum_leg_begin}=    IT COMMON - Get Dict Field    ${after_spectrum_cfg}    legacy_upstream_begin_hz
    IT COMMON - Clish Number Should Equal    ${after_spectrum}    us-legacy-start-freq    ${after_spectrum_leg_begin}
    ${after_spectrum_leg_end}=    IT COMMON - Get Dict Field    ${after_spectrum_cfg}    legacy_upstream_end_hz
    IT COMMON - Clish Number Should Equal    ${after_spectrum}    us-legacy-end-freq    ${after_spectrum_leg_end}
    ${after_spectrum_ext_begin}=    IT COMMON - Get Dict Field    ${after_spectrum_cfg}    extended_upstream_begin_hz
    IT COMMON - Clish Number Should Equal    ${after_spectrum}    us-extended-start-freq    ${after_spectrum_ext_begin}
    ${after_spectrum_ext_end}=    IT COMMON - Get Dict Field    ${after_spectrum_cfg}    extended_upstream_end_hz
    IT COMMON - Clish Number Should Equal    ${after_spectrum}    us-extended-end-freq    ${after_spectrum_ext_end}
    ${after_spectrum_subbands}=    Get Length    ${after_spectrum_cfg}[subband_modes]
    IT COMMON - Clish Number Should Equal    ${after_spectrum}    Total subbands    ${after_spectrum_subbands}
    ${after_spectrum_excl}=    Get Length    ${after_spectrum_cfg}[frequency_exclusion_descriptors]
    IT COMMON - Clish Number Should Equal    ${after_spectrum}    Total frequency exclusions    ${after_spectrum_excl}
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

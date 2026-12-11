*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Non FDX alignment, Legacy Mid-Split
Documentation    ALIGNMENT | FDX & Non-FDX Alignment
...              Set the ds-profile, the us-profile and the spectrum allocation to Non-FDX (Legacy Mid-Split), run the PAB FreeRun and the Non-FDX alignment flow DS1 -> DS2 -> DS3 -> US (User Guide 5.2, 7.1, 7.2.1). The suite starts by restoring the factory configuration and waits for the PAB round that the reboot starts, which are the preconditions of the template; the DUT is rebooted again between the configuration and the PAB, which is a step of the bench procedure.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${ALN_LINEUP_FAILED}    ${FALSE}
*** Test Cases ***
[ALN-003-1]Restore the factory configuration
    [Documentation]
    ...              Step 1. Read the boot id of the DUT
    ...              Step 2. Restore the factory configuration; the DUT reboots itself
    ...              Step 3. Wait until the DUT really rebooted, the boot id has to be different
    ...              Step 4. Wait until the DUT answers again
    ...              Step 5. Read the PAB status
    ...              Step 6. Wait until Running Status = DONE and Current Stage = IDLE
    ...              Step 7. Enter the ds-profile view of the north port
    ...              Step 8. Set the name and the frequency / power range
    ...              Step 9. Show the configuration and commit it
    ...              Step 10. Leave the view
    ...              Step 11. Enter the ds-profile view of the south port
    ...              Step 12. Set the name and the frequency / power range
    ...              Step 13. Show the configuration and commit it
    ...              Step 14. Leave the view
    ...              Step 15. Read the legacy RLSP of both ports
    ...              Step 16. Set both to 8 dBmV
    ...              Step 17. Read them back
    ...              Step 18. Enter the spectrum view
    ...              Step 19. Set the downstream and the legacy upstream range
    ...              Step 20. Remove the three subbands, the current version has a
    ...                      minimum subband number limitation
    ...              Step 21. Remove the frequency exclusions, the preset below has
    ...                      none and the commit refuses the allocation as long as
    ...                      one of them is there
    ...              Step 22. Apply the Legacy_MidSplit_DS_1.2GHz preset and commit it
    ...              Step 23. Check the allocation over sc_cli
    ...              Step 24. Set the configuration state
    ...              Step 25. GET configuration-status over gNMI
    ...              Step 26. Check that the spectrum state is MID_SPLIT
    ...              Step 27. GET configuration-status/spectrum-state over gNMI
    ...              Step 28. Reboot the DUT with the reset command of the clish
    ...              Step 29. Wait until the DUT really rebooted, the boot id has to be different
    ...              Step 30. Wait until the DUT answers again
    ...              Step 31. GET configuration-status over gNMI
    ...              Step 32. The spectrum state has to be MID_SPLIT
    ...              Step 33. GET configuration-status/spectrum-state over gNMI
    ...              Step 34. Set the PAB configuration
    ...              Step 35. GET the configuration back
    ...              Step 36. Stop the PAB and start it again in FreeRun
    ...              Step 37. Wait until the round is over
    ...              Step 38. Check that the PAB reports the eCM online
    ...              Step 39. Read the four calibration control flags
    ...              Step 40. Allow the NP DS calibration adjustment and the legacy vATT adjustment
    ...              Step 41. Read the flags back
    ...              Step 42. Set the station mode to with_cable_sim
    ...              Step 43. Enter the alignment view
    ...              Step 44. Run the stages in order: ds1, ds2, ds3, us
    ...              Step 45. Show the alignment status
    ...              Step 46. Leave the view
    ...              Step 47. Read the JXP tilt of the RF board
    ...              Step 48. Disable the US DAC so that it does not affect the FDX US path
    ...              Step 49. Set the US FDX out attenuation
    ...              Step 50. Read the calibration required flag
    ...              Step 51. Clear it
    ...              Step 52. Read it back
    [Tags]    CLI    WRITE    GNMI    BENCH
    VAR    ${sc_log}    ${case_name}-factory_reset.log    scope=TEST
    VAR    ${state}    MID_SPLIT
    VAR    ${lna_mode}    2
    VAR    ${lna_mode_name}    FREE_RUNNING
    VAR    ${target_tcp}    36.00
    VAR    ${rpd_threshold}    -21.78
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${TRUE}

    # Step 1. Read the boot id of the DUT
    ${before}=    IT COMMON - Get DUT Boot ID

    # Step 2. Restore the factory configuration; the DUT reboots itself
    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    restore factory config    timeout=30

    # Step 3. Wait until the DUT really rebooted, the boot id has to be different
    ${after}=    IT COMMON - Wait For Dut To Have Rebooted    ${before}    timeout=1200    interval=10

    # Step 4. Wait until the DUT answers again
    IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${FALSE}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${TRUE}

    # Step 5. Read the PAB status
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_pab_status
    Log    ${status}

    # Step 6. Wait until Running Status = DONE and Current Stage = IDLE
    ${fields}=    Create List    Running Status=DONE    Current Stage=IDLE
    ${done}=    IT COMMON - Wait For Dut Cli Fields    sc_cli get_pab_status    ${fields}    timeout=1800    interval=10
    Log    ${done}
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${FALSE}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${TRUE}

    # Step 7. Enter the ds-profile view of the north port
    ${enter}=    IT COMMON - Clish Enter View    configure ds-profile north    ds-profile-north

    # Step 8. Set the name and the frequency / power range
    ${name}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    name profile-3
    ${start_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    start-freq 110000000
    ${start_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    start-power 31.8
    ${end_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    end-freq 1216000000
    ${end_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    end-power 45.0
    ${step}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    step-down 0 start-freq 1002000000
    ${size}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    step-down 0 size-db 0.0

    # Step 9. Show the configuration and commit it
    ${before}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    show configuration
    ${commit}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    commit    timeout=180
    Should Contain    ${commit}    applied local configuration
    ${after}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    show configuration

    # Step 10. Leave the view
    ${exit}=    IT COMMON - Clish Exit View    ds-profile-north
    ${actual_name}=    IT COMMON - Get Clish Field    ${after}    name
    Should Be Equal    ${actual_name}    profile-3
    IT COMMON - Clish Number Should Equal    ${after}    start-freq    110000000
    IT COMMON - Clish Number Should Equal    ${after}    start-power    31.8
    IT COMMON - Clish Number Should Equal    ${after}    end-freq    1216000000
    IT COMMON - Clish Number Should Equal    ${after}    end-power    45.0
    IT COMMON - Clish Number Should Equal    ${after}    step-index:0 start-freq    1002000000
    IT COMMON - Clish Number Should Equal    ${after}    step-index:0 size-db    0
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${FALSE}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${TRUE}

    # Step 11. Enter the ds-profile view of the south port
    ${enter}=    IT COMMON - Clish Enter View    configure ds-profile south    ds-profile-south

    # Step 12. Set the name and the frequency / power range
    ${name}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    name profile-3
    ${start_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    start-freq 110000000
    ${start_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    start-power 31.8
    ${end_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    end-freq 1216000000
    ${end_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    end-power 45.0
    ${step}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    step-down 0 start-freq 1002000000
    ${size}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    step-down 0 size-db 0.0

    # Step 13. Show the configuration and commit it
    ${before}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    show configuration
    ${commit}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    commit    timeout=180
    Should Contain    ${commit}    applied local configuration
    ${after}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    show configuration

    # Step 14. Leave the view
    ${exit}=    IT COMMON - Clish Exit View    ds-profile-south
    ${actual_name}=    IT COMMON - Get Clish Field    ${after}    name
    Should Be Equal    ${actual_name}    profile-3
    IT COMMON - Clish Number Should Equal    ${after}    start-freq    110000000
    IT COMMON - Clish Number Should Equal    ${after}    start-power    31.8
    IT COMMON - Clish Number Should Equal    ${after}    end-freq    1216000000
    IT COMMON - Clish Number Should Equal    ${after}    end-power    45.0
    IT COMMON - Clish Number Should Equal    ${after}    step-index:0 start-freq    1002000000
    IT COMMON - Clish Number Should Equal    ${after}    step-index:0 size-db    0
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${FALSE}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${TRUE}

    # Step 15. Read the legacy RLSP of both ports
    ${before_north}=    IT COMMON - Run Linux Command And Return    sc_cli get_legacy_rlsp north
    ${before_south}=    IT COMMON - Run Linux Command And Return    sc_cli get_legacy_rlsp south

    # Step 16. Set both to 8 dBmV
    ${set_north}=    IT COMMON - Run Linux Command And Return    sc_cli set_legacy_rlsp north 8
    ${set_south}=    IT COMMON - Run Linux Command And Return    sc_cli set_legacy_rlsp south 8

    # Step 17. Read them back
    ${north}=    IT COMMON - Run Linux Command And Return    sc_cli get_legacy_rlsp north
    ${south}=    IT COMMON - Run Linux Command And Return    sc_cli get_legacy_rlsp south
    Log    ${north}
    Should Contain    ${north}    North Port rlsp: 8.000000 dBmv
    Should Contain    ${south}    South Port rlsp: 8.000000 dBmv
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${FALSE}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${TRUE}

    # Step 18. Enter the spectrum view
    ${enter}=    IT COMMON - Clish Enter View    configure spectrum    spectrum

    # Step 19. Set the downstream and the legacy upstream range
    ${ds_start}=    IT COMMON - Run Clish View Command And Return    spectrum    ds-start-freq 108000000
    ${ds_end}=    IT COMMON - Run Clish View Command And Return    spectrum    ds-end-freq 1218000000
    ${us_start}=    IT COMMON - Run Clish View Command And Return    spectrum    us-legacy-start-freq 5000000
    ${us_end}=    IT COMMON - Run Clish View Command And Return    spectrum    us-legacy-end-freq 85000000
    ${ext_start}=    IT COMMON - Run Clish View Command And Return    spectrum    us-extended-start-freq 0
    ${ext_end}=    IT COMMON - Run Clish View Command And Return    spectrum    us-extended-end-freq 0

    # Step 20. Remove the three subbands, the current version has a minimum subband number limitation
    ${rm0}=    IT COMMON - Run Clish View Command And Return    spectrum    subband remove 0
    ${rm1}=    IT COMMON - Run Clish View Command And Return    spectrum    subband remove 1
    ${rm2}=    IT COMMON - Run Clish View Command And Return    spectrum    subband remove 2

    # Step 21. Remove the frequency exclusions, the preset below has none and the commit refuses the allocation as long as one of them is there
    ${before}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
    ${exclusions}=    IT COMMON - Get Count After Label    ${before}    Total frequency exclusions
    Log    ${before}
    FOR    ${index}    IN RANGE    ${exclusions}
        ${rm_excl}=    IT COMMON - Run Clish View Command And Return    spectrum    remove freq-exclusion ${index}
    END

    # Step 22. Apply the Legacy_MidSplit_DS_1.2GHz preset and commit it
    ${preset}=    IT COMMON - Run Clish View Command And Return    spectrum    debug sc_cli set_spectrum_allocation Legacy_MidSplit_DS_1.2GHz
    ${commit}=    IT COMMON - Run Clish View Command And Return    spectrum    commit    timeout=120
    Should Contain    ${commit}    applied local configuration
    ${after}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
    ${exit}=    IT COMMON - Clish Exit View    spectrum

    # Step 23. Check the allocation over sc_cli
    ${cli}=    IT COMMON - Run Linux Command And Return    sc_cli get_spectrum_allocation
    Log    ${cli}
    Should Contain    ${cli}    description: Legacy_MidSplit_DS_1.2GHz
    Should Contain    ${cli}    dsBeginHz: 108000000
    Should Contain    ${cli}    dsEndHz: 1218000000
    Should Contain    ${cli}    usExtendedBeginHz: 0
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${FALSE}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 24. Set the configuration state
    ${set}=    IT COMMON - Run Clish Command And Return    configuration-state ${state}
    Log    ${set}
    Should Contain    ${set}    ${state}

    # Step 25. GET configuration-status over gNMI
    ${response}=    IT COMMON - Gnmi Get And Return    configuration-status
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    configuration-status
    ${spectrum_state}=    IT COMMON - Get Dict Field    ${value}    spectrum-state

    # Step 26. Check that the spectrum state is MID_SPLIT
    Should Be Equal    ${spectrum_state}    ${state}

    # Step 27. GET configuration-status/spectrum-state over gNMI
    ${leaf_response}=    IT COMMON - Gnmi Get And Return    configuration-status/spectrum-state
    ${leaf}=    IT COMMON - Gnmi Get Leaf Value    ${leaf_response}    configuration-status/spectrum-state
    Should Be Equal    ${leaf}    ${state}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 28. Reboot the DUT with the reset command of the clish
    ${after}=    IT COMMON - Reboot The Dut And Wait For It    timeout=1200    interval=10
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 31. GET configuration-status over gNMI
    ${response}=    IT COMMON - Gnmi Get And Return    configuration-status
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    configuration-status
    ${spectrum_state}=    IT COMMON - Get Dict Field    ${value}    spectrum-state

    # Step 32. The spectrum state has to be MID_SPLIT
    Should Be Equal    ${spectrum_state}    ${state}

    # Step 33. GET configuration-status/spectrum-state over gNMI
    ${leaf_response}=    IT COMMON - Gnmi Get And Return    configuration-status/spectrum-state
    ${leaf}=    IT COMMON - Gnmi Get Leaf Value    ${leaf_response}    configuration-status/spectrum-state
    Should Be Equal    ${leaf}    ${state}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 34. Set the PAB configuration
    ${set_cmd}=    Catenate    SEPARATOR=${SPACE}    sc_cli set_pab_config    ${lna_mode}    2.74    ${target_tcp}    60    60    ${rpd_threshold}    6
    ${set_out}=    IT COMMON - Run Linux Command And Return    ${set_cmd}    timeout=30
    Log    ${set_out}
    Should Contain    ${set_out}    Success

    # Step 35. GET the configuration back
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_pab_config
    ${mode}=    IT COMMON - Get Cli Field    ${config}    rx adc lna mode
    Should Be Equal    ${mode}    ${lna_mode} (${lna_mode_name})
    IT COMMON - Cli Number Should Equal    ${config}    target tcp    ${target_tcp}
    IT COMMON - Cli Number Should Equal    ${config}    rx adc lna gain    2.74
    IT COMMON - Cli Number Should Equal    ${config}    RPD power threshold    ${rpd_threshold}

    # Step 36. Stop the PAB and start it again in FreeRun
    ${stop}=    IT COMMON - Run Linux Command And Return    sc_cli pab_control stop
    Should Contain    ${stop}    Success
    ${run}=    IT COMMON - Run Linux Command And Return    sc_cli pab_control free_run
    Should Contain    ${run}    Success
    ${back}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=600    interval=10
    Log    The management path was down for ${back} seconds

    # Step 37. Wait until the round is over
    ${fields}=    Create List    Running Mode=FREERUN    Completed=Yes    Current Stage=IDLE
    ${status}=    IT COMMON - Wait For Dut Cli Fields    sc_cli get_pab_status    ${fields}    timeout=300    interval=10
    Log    ${status}

    # Step 38. Check that the PAB reports the eCM online
    ${ecm_fields}=    Create List    eCM online=Yes
    ${ecm}=    IT COMMON - Wait For Dut Cli Fields    sc_cli get_pab_status    ${ecm_fields}    timeout=1800    interval=10
    Log    ${ecm}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 39. Read the four calibration control flags
    ${ignore_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj
    ${auto_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_auto_adj_legacy_vatt
    ${station_before}=    IT COMMON - Run Linux Command And Return    sc_cli get_station_mode

    # Step 40. Allow the NP DS calibration adjustment and the legacy vATT adjustment
    ${ignore_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_np_ds_calib_adj 0
    ${auto_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_auto_adj_legacy_vatt 1

    # Step 41. Read the flags back
    ${ignore}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj
    ${auto}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_auto_adj_legacy_vatt
    Should Contain    ${ignore}    get_ignore_np_ds_calib_adj = 0
    Should Contain    ${auto}    get_auto_adj_legacy_vatt = 1

    # Step 42. Set the station mode to with_cable_sim
    ${station_set}=    IT COMMON - Run Linux Command And Return    sc_cli set_station_mode with_cable_sim
    ${station}=    IT COMMON - Run Linux Command And Return    sc_cli get_station_mode
    Should Contain    ${station}    with_cable_sim
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 43. Enter the alignment view
    ${enter}=    IT COMMON - Clish Enter View    configure alignment    alignment

    # Step 44. Run the stages in order: ds1, ds2, ds3, us
    ${ds1}=    IT COMMON - Run Clish View Command And Return    alignment    start-ds1    timeout=300
    Should Contain    ${ds1}    Completed DS1 alignment
    ${ds2}=    IT COMMON - Run Clish View Command And Return    alignment    start-ds2    timeout=300
    Should Contain    ${ds2}    Completed DS2 alignment
    ${ds3}=    IT COMMON - Run Clish View Command And Return    alignment    start-ds3    timeout=300
    Should Contain    ${ds3}    Completed DS3 alignment
    ${us}=    IT COMMON - Run Clish View Command And Return    alignment    start-us    timeout=300
    Should Contain    ${us}    Completed US alignment

    # Step 45. Show the alignment status
    ${status}=    IT COMMON - Run Clish View Command And Return    alignment    show alignment-status
    Log    ${status}
    Should Contain    ${status}    DS1:ALIGNED    msg=the DS1 stage is not aligned, the answer was: ${status}
    Should Contain    ${status}    DS2:ALIGNED    msg=the DS2 stage is not aligned, the answer was: ${status}
    Should Contain    ${status}    DS3:ALIGNED    msg=the DS3 stage is not aligned, the answer was: ${status}
    Should Contain    ${status}    US:ALIGNED    msg=the US stage is not aligned, the answer was: ${status}

    # Step 46. Leave the view
    ${action}=    IT COMMON - Run Clish View Command And Return    alignment    show alignment-action
    ${exit}=    IT COMMON - Clish Exit View    alignment
    Log    ${action}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 47. Read the JXP tilt of the RF board
    ${jxp}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_legacy_up_jxp_tilt
    Log    ${jxp}
    Should Contain    ${jxp}    get_legacy_up_jxp_tilt =

    # Step 48. Disable the US DAC so that it does not affect the FDX US path
    ${dac}=    IT COMMON - Run Hal Command And Return    /leap/np_dac_power_mode_set 0 0
    Log    ${dac}
    Should Contain    ${dac}    Successfully set NP-DAC power mode

    # Step 49. Set the US FDX out attenuation
    ${atten}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 5 31.5
    Log    ${atten}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 50. Read the calibration required flag
    ${before}=    Wait Until Keyword Succeeds    3x    10 s    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag

    # Step 51. Clear it
    ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_calib_req_config_flag false

    # Step 52. Read it back
    ${after}=    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag
    Log    ${after}
    Should Contain    ${after}    flag: false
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

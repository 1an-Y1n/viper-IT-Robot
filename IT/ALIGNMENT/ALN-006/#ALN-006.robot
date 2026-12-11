*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Partial FDX alignment with dummy DS energy
Documentation    ALIGNMENT | FDX & Non-FDX Alignment
...              Set the ds-profile, the us-profile and the spectrum allocation to Partial FDX with Dummy DS Energy (the three subbands are bidi and the frequency exclusion is added), run the PAB FreeRun, the FDX calibration flow, the NAFE calibration and the second pass (User Guide 5.4, 7.1, 7.2.2). The AUTO calibration is not used here, the stages are run manually the way the workaround of the User Guide says. The suite starts by restoring the factory configuration and waits for the PAB round that the reboot starts, which are the preconditions of the template; the DUT is rebooted twice more, which is a step of the bench procedure.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${ALN_LINEUP_FAILED}    ${FALSE}
*** Test Cases ***
[ALN-006-1]Restore the factory configuration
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
    ...              Step 15. Set the rlsp of the north and the south us-profile
    ...              Step 16. Set the legacy rlsp of both ports
    ...              Step 17. Enter the spectrum view
    ...              Step 18. Set the downstream, the legacy upstream and the extended upstream range
    ...              Step 19. Add missing subbands if needed and set their modes
    ...              Step 20. Show the configuration
    ...              Step 21. Add the frequency exclusion
    ...              Step 22. Commit it and leave the view
    ...              Step 23. Set the NP SoC target TCP to 29 dBmV
    ...              Step 24. Read it back
    ...              Step 25. Set the configuration state
    ...              Step 26. GET configuration-status over gNMI
    ...              Step 27. Check that the spectrum state is FDX_FINE
    ...              Step 28. GET configuration-status/spectrum-state over gNMI
    ...              Step 29. Reboot the DUT with the reset command of the clish
    ...              Step 30. Wait until the DUT really rebooted, the boot id has to be different
    ...              Step 31. Wait until the DUT answers again
    ...              Step 32. GET configuration-status over gNMI
    ...              Step 33. The spectrum state has to be FDX_FINE
    ...              Step 34. GET configuration-status/spectrum-state over gNMI
    ...              Step 35. Set the PAB configuration
    ...              Step 36. GET the configuration back
    ...              Step 37. Stop the PAB and start it again in FreeRun
    ...              Step 38. Wait until the round is over
    ...              Step 39. Check that the PAB reports the eCM online
    ...              Step 40. Read the four calibration control flags
    ...              Step 41. Allow the NP DS calibration adjustment and the legacy vATT adjustment
    ...              Step 42. Read the flags back
    ...              Step 43. Set the station mode to with_cable_sim
    ...              Step 44. Enter the calibration view
    ...              Step 45. Run the DS1 and the DS2 stages in manual mode
    ...              Step 46. Read the input power of the AFE
    ...              Step 47. Set the NP target TCP to the AFE input TCP minus 0.2 dB,
    ...                      at least 23.5 dBmV
    ...              Step 48. Run the DS3 and the US1 stages in manual mode
    ...              Step 49. Show the calibration status and leave the view
    ...              Step 50. Read the JXP tilt of the RF board
    ...              Step 51. The US legacy calibration assumes a JXP value of 0 dB
    ...              Step 52. Read the JXP tilt of the RF board
    ...              Step 53. Disable the NP DS calibration adjustment
    ...              Step 54. Run the NAFE calibration of both blocks
    ...              Step 55. Enable the NP DS calibration adjustment again
    ...              Step 56. Set the interference ratio based to 3 dB
    ...              Step 57. Set the NP SoC target TCP back to 36 dBmV
    ...              Step 58. Read both back
    ...              Step 59. Reboot the DUT with the reset command of the clish
    ...              Step 60. Wait until the DUT really rebooted, the boot id has to be different
    ...              Step 61. Wait until the DUT answers again
    ...              Step 62. Enter the calibration view
    ...              Step 63. Run the DS1 and the DS2 stages in manual mode
    ...              Step 64. Read the input power of the AFE
    ...              Step 65. Set the NP target TCP to the AFE input TCP minus 0.2 dB,
    ...                      at least 23.5 dBmV
    ...              Step 66. Run the DS3 and the US1 stages in manual mode
    ...              Step 67. Show the calibration status and leave the view
    ...              Step 68. Read the calibration required flag
    ...              Step 69. Clear it
    ...              Step 70. Read it back
    [Tags]    CLI    WRITE    GNMI    BENCH
    VAR    ${sc_log}    ${case_name}-factory_reset.log    scope=TEST
    VAR    ${state}    FDX_FINE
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
    ${end_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    end-freq 1096000000
    ${end_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    end-power 46.4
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
    IT COMMON - Clish Number Should Equal    ${after}    end-freq    1096000000
    IT COMMON - Clish Number Should Equal    ${after}    end-power    46.4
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
    ${end_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    end-freq 1096000000
    ${end_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    end-power 46.4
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
    IT COMMON - Clish Number Should Equal    ${after}    end-freq    1096000000
    IT COMMON - Clish Number Should Equal    ${after}    end-power    46.4
    IT COMMON - Clish Number Should Equal    ${after}    step-index:0 start-freq    1002000000
    IT COMMON - Clish Number Should Equal    ${after}    step-index:0 size-db    0
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${FALSE}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${TRUE}

    # Step 15. Set the rlsp of the north and the south us-profile
    ${enter_north}=    IT COMMON - Clish Enter View    configure us-profile north    us-profile-north
    ${rlsp_north}=    IT COMMON - Run Clish View Command And Return    us-profile-north    rlsp 8.0
    ${commit_north}=    IT COMMON - Run Clish View Command And Return    us-profile-north    commit    timeout=180
    Should Contain    ${commit_north}    applied local configuration
    ${after_north}=    IT COMMON - Run Clish View Command And Return    us-profile-north    show configuration
    ${exit_north}=    IT COMMON - Clish Exit View    us-profile-north
    ${enter_south}=    IT COMMON - Clish Enter View    configure us-profile south    us-profile-south
    ${rlsp_south}=    IT COMMON - Run Clish View Command And Return    us-profile-south    rlsp 8.0
    ${commit_south}=    IT COMMON - Run Clish View Command And Return    us-profile-south    commit    timeout=180
    Should Contain    ${commit_south}    applied local configuration
    ${after_south}=    IT COMMON - Run Clish View Command And Return    us-profile-south    show configuration
    ${exit_south}=    IT COMMON - Clish Exit View    us-profile-south

    # Step 16. Set the legacy rlsp of both ports
    ${legacy_north}=    IT COMMON - Run Linux Command And Return    sc_cli set_legacy_rlsp north 8
    Should Contain    ${legacy_north}    Set legacy rlsp Success
    ${legacy_south}=    IT COMMON - Run Linux Command And Return    sc_cli set_legacy_rlsp south 8
    Should Contain    ${legacy_south}    Set legacy rlsp Success
    IT COMMON - Clish Number Should Equal    ${after_north}    rlsp    8
    IT COMMON - Clish Number Should Equal    ${after_south}    rlsp    8
    ${get_north}=    IT COMMON - Run Linux Command And Return    sc_cli get_legacy_rlsp north
    ${get_south}=    IT COMMON - Run Linux Command And Return    sc_cli get_legacy_rlsp south
    IT COMMON - Cli Number Should Equal    ${get_north}    North Port rlsp    8
    IT COMMON - Cli Number Should Equal    ${get_south}    South Port rlsp    8
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${FALSE}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${TRUE}

    # Step 17. Enter the spectrum view
    ${enter}=    IT COMMON - Clish Enter View    configure spectrum    spectrum
    TRY
        ${initial}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
        ${subband_count}=    IT COMMON - Get Count After Label    ${initial}    Total subbands
        Should Be True    $subband_count <= 3    Spectrum has more than three subbands; refusing to remove any.
        FOR    ${index}    IN RANGE    ${subband_count}
            ${existing}=    IT COMMON - Get Clish Field    ${initial}    subBand:${index} mode
        END

        # Step 19. Add missing subbands if needed and set their modes
        FOR    ${index}    IN RANGE    ${subband_count}    3
            ${add}=    IT COMMON - Run Clish View Command And Return    spectrum    subband add bidi
            Should Contain    ${add}    successfully added mode bidi
        END
        ${prepared}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
        IT COMMON - Clish Number Should Equal    ${prepared}    Total subbands    3
        FOR    ${index}    IN RANGE    3
            ${existing}=    IT COMMON - Get Clish Field    ${prepared}    subBand:${index} mode
        END

        # Step 18. Set the downstream, the legacy upstream and the extended upstream range
        ${ds_start}=    IT COMMON - Run Clish View Command And Return    spectrum    ds-start-freq 108000000
        Should Contain    ${ds_start}    is set from
        ${ds_end}=    IT COMMON - Run Clish View Command And Return    spectrum    ds-end-freq 1218000000
        Should Contain    ${ds_end}    is set from
        ${us_start}=    IT COMMON - Run Clish View Command And Return    spectrum    us-legacy-start-freq 5000000
        Should Contain    ${us_start}    is set from
        ${us_end}=    IT COMMON - Run Clish View Command And Return    spectrum    us-legacy-end-freq 85000000
        Should Contain    ${us_end}    is set from
        ${ext_start}=    IT COMMON - Run Clish View Command And Return    spectrum    us-extended-start-freq 108000000
        Should Contain    ${ext_start}    is set from
        ${ext_end}=    IT COMMON - Run Clish View Command And Return    spectrum    us-extended-end-freq 396000000
        Should Contain    ${ext_end}    is set from
        ${sub0}=    IT COMMON - Run Clish View Command And Return    spectrum    subband 0 bidi
        Should Contain    ${sub0}    is set from
        ${sub1}=    IT COMMON - Run Clish View Command And Return    spectrum    subband 1 bidi
        Should Contain    ${sub1}    is set from
        ${sub2}=    IT COMMON - Run Clish View Command And Return    spectrum    subband 2 bidi
        Should Contain    ${sub2}    is set from

        # Step 20. Show the configuration
        ${before}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
        ${exclusions}=    IT COMMON - Get Count After Label    ${before}    Total frequency exclusions
        Log    ${before}
        FOR    ${index}    IN RANGE    ${exclusions}
            ${rm_excl}=    IT COMMON - Run Clish View Command And Return    spectrum    remove freq-exclusion ${index}
            Should Contain    ${rm_excl}    successfully deleted
        END

        # Step 21. Add the frequency exclusion
        ${excl}=    IT COMMON - Run Clish View Command And Return    spectrum    add freq-exclusion 383000000 396000000 PASS_OTHER EXCLUDED
        Should Contain    ${excl}    successfully added
        ${staged}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
        IT COMMON - Clish Number Should Equal    ${staged}    ds-start-freq    108000000
        IT COMMON - Clish Number Should Equal    ${staged}    ds-end-freq    1218000000
        IT COMMON - Clish Number Should Equal    ${staged}    us-legacy-start-freq    5000000
        IT COMMON - Clish Number Should Equal    ${staged}    us-legacy-end-freq    85000000
        IT COMMON - Clish Number Should Equal    ${staged}    us-extended-start-freq    108000000
        IT COMMON - Clish Number Should Equal    ${staged}    us-extended-end-freq    396000000
        IT COMMON - Clish Number Should Equal    ${staged}    Total subbands    3
        FOR    ${index}    IN RANGE    3
            ${mode}=    IT COMMON - Get Clish Field    ${staged}    subBand:${index} mode
            Should Be Equal    ${mode}    "bidi"
        END
        IT COMMON - Clish Number Should Equal    ${staged}    Total frequency exclusions    1
        IT COMMON - Clish Number Should Equal    ${staged}    Freq-Exclusion:0 start-hz    383000000
        IT COMMON - Clish Number Should Equal    ${staged}    Freq-Exclusion:0 end-hz    396000000
        ${ds_type}=    IT COMMON - Get Clish Field    ${staged}    Freq-Exclusion:0 ds-fe-type
        Should Be Equal    ${ds_type}    PASS_OTHER
        ${us_type}=    IT COMMON - Get Clish Field    ${staged}    Freq-Exclusion:0 us-fe-type
        Should Be Equal    ${us_type}    EXCLUDED

        # Step 22. Commit it and leave the view
        ${commit}=    IT COMMON - Run Clish View Command And Return    spectrum    commit    timeout=120
        Should Contain    ${commit}    applied local configuration
        ${after}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
        IT COMMON - Clish Number Should Equal    ${after}    ds-start-freq    108000000
        IT COMMON - Clish Number Should Equal    ${after}    ds-end-freq    1218000000
        IT COMMON - Clish Number Should Equal    ${after}    us-legacy-start-freq    5000000
        IT COMMON - Clish Number Should Equal    ${after}    us-legacy-end-freq    85000000
        IT COMMON - Clish Number Should Equal    ${after}    us-extended-start-freq    108000000
        IT COMMON - Clish Number Should Equal    ${after}    us-extended-end-freq    396000000
        IT COMMON - Clish Number Should Equal    ${after}    Total subbands    3
        FOR    ${index}    IN RANGE    3
            ${mode}=    IT COMMON - Get Clish Field    ${after}    subBand:${index} mode
            Should Be Equal    ${mode}    "bidi"
        END
        IT COMMON - Clish Number Should Equal    ${after}    Total frequency exclusions    1
        IT COMMON - Clish Number Should Equal    ${after}    Freq-Exclusion:0 start-hz    383000000
        IT COMMON - Clish Number Should Equal    ${after}    Freq-Exclusion:0 end-hz    396000000
        ${ds_type}=    IT COMMON - Get Clish Field    ${after}    Freq-Exclusion:0 ds-fe-type
        Should Be Equal    ${ds_type}    PASS_OTHER
        ${us_type}=    IT COMMON - Get Clish Field    ${after}    Freq-Exclusion:0 us-fe-type
        Should Be Equal    ${us_type}    EXCLUDED
    FINALLY
        ${exit}=    IT COMMON - Clish Exit View    spectrum
    END
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${FALSE}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 23. Set the NP SoC target TCP to 29 dBmV
    ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_np_soc_target_tcp 29

    # Step 24. Read it back
    ${out}=    IT COMMON - Run Linux Command And Return    sc_cli get_np_soc_target_tcp
    Log    ${out}
    IT COMMON - Cli Inline Number Should Equal    ${out}    value    29
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 25. Set the configuration state
    ${set}=    IT COMMON - Run Clish Command And Return    configuration-state ${state}
    Log    ${set}
    Should Contain    ${set}    ${state}

    # Step 26. GET configuration-status over gNMI
    ${response}=    IT COMMON - Gnmi Get And Return    configuration-status
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    configuration-status
    ${spectrum_state}=    IT COMMON - Get Dict Field    ${value}    spectrum-state

    # Step 27. Check that the spectrum state is FDX_FINE
    Should Be Equal    ${spectrum_state}    ${state}

    # Step 28. GET configuration-status/spectrum-state over gNMI
    ${leaf_response}=    IT COMMON - Gnmi Get And Return    configuration-status/spectrum-state
    ${leaf}=    IT COMMON - Gnmi Get Leaf Value    ${leaf_response}    configuration-status/spectrum-state
    Should Be Equal    ${leaf}    ${state}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 29. Reboot the DUT with the reset command of the clish
    ${after}=    IT COMMON - Reboot The Dut And Wait For It    timeout=1200    interval=10
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 32. GET configuration-status over gNMI
    ${response}=    IT COMMON - Gnmi Get And Return    configuration-status
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    configuration-status
    ${spectrum_state}=    IT COMMON - Get Dict Field    ${value}    spectrum-state

    # Step 33. The spectrum state has to be FDX_FINE
    Should Be Equal    ${spectrum_state}    ${state}

    # Step 34. GET configuration-status/spectrum-state over gNMI
    ${leaf_response}=    IT COMMON - Gnmi Get And Return    configuration-status/spectrum-state
    ${leaf}=    IT COMMON - Gnmi Get Leaf Value    ${leaf_response}    configuration-status/spectrum-state
    Should Be Equal    ${leaf}    ${state}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 35. Set the PAB configuration
    ${set_cmd}=    Catenate    SEPARATOR=${SPACE}    sc_cli set_pab_config    ${lna_mode}    2.74    ${target_tcp}    60    60    ${rpd_threshold}    6
    ${set_out}=    IT COMMON - Run Linux Command And Return    ${set_cmd}    timeout=30
    Log    ${set_out}
    Should Contain    ${set_out}    Success

    # Step 36. GET the configuration back
    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_pab_config
    ${mode}=    IT COMMON - Get Cli Field    ${config}    rx adc lna mode
    Should Be Equal    ${mode}    ${lna_mode} (${lna_mode_name})
    IT COMMON - Cli Number Should Equal    ${config}    target tcp    ${target_tcp}
    IT COMMON - Cli Number Should Equal    ${config}    rx adc lna gain    2.74
    IT COMMON - Cli Number Should Equal    ${config}    RPD power threshold    ${rpd_threshold}

    # Step 37. Stop the PAB and start it again in FreeRun
    ${stop}=    IT COMMON - Run Linux Command And Return    sc_cli pab_control stop
    Should Contain    ${stop}    Success
    ${run}=    IT COMMON - Run Linux Command And Return    sc_cli pab_control free_run
    Should Contain    ${run}    Success
    ${back}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=600    interval=10
    Log    The management path was down for ${back} seconds

    # Step 38. Wait until the round is over
    ${fields}=    Create List    Running Mode=FREERUN    Completed=Yes    Current Stage=IDLE
    ${status}=    IT COMMON - Wait For Dut Cli Fields    sc_cli get_pab_status    ${fields}    timeout=300    interval=10
    Log    ${status}

    # Step 39. Check that the PAB reports the eCM online
    ${ecm_fields}=    Create List    eCM online=Yes
    ${ecm}=    IT COMMON - Wait For Dut Cli Fields    sc_cli get_pab_status    ${ecm_fields}    timeout=1800    interval=10
    Log    ${ecm}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 40. Read the four calibration control flags
    ${ignore_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj
    ${auto_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_auto_adj_legacy_vatt
    ${station_before}=    IT COMMON - Run Linux Command And Return    sc_cli get_station_mode

    # Step 41. Allow the NP DS calibration adjustment and the legacy vATT adjustment
    ${ignore_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_np_ds_calib_adj 0
    ${auto_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_auto_adj_legacy_vatt 1

    # Step 42. Read the flags back
    ${ignore}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj
    ${auto}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_auto_adj_legacy_vatt
    Should Contain    ${ignore}    get_ignore_np_ds_calib_adj = 0
    Should Contain    ${auto}    get_auto_adj_legacy_vatt = 1

    # Step 43. Set the station mode to with_cable_sim
    ${station_set}=    IT COMMON - Run Linux Command And Return    sc_cli set_station_mode with_cable_sim
    ${station}=    IT COMMON - Run Linux Command And Return    sc_cli get_station_mode
    Should Contain    ${station}    with_cable_sim
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 44. Enter the calibration view
    ${enter}=    IT COMMON - Clish Enter View    configure calibration    calibration

    # Step 45. Run the DS1 and the DS2 stages in manual mode
    ${ds1}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual ds1    timeout=900
    Should Contain    ${ds1}    Result: SUCCESS
    ${ds2}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual ds2    timeout=900
    Should Contain    ${ds2}    Result: SUCCESS

    # Step 46. Read the input power of the AFE
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_north_port_status 0 | grep tcp
    Log    ${status}
    ${input_tcp}=    IT COMMON - Get Cli Field    ${status}    rx_adc_input_power_dbmv_tcp

    # Step 47. Set the NP target TCP to the AFE input TCP minus 0.2 dB, at least 23.5 dBmV
    ${target}=    Evaluate    max(float($input_tcp) - 0.2, 23.5)    modules=builtins
    ${tcp_set}=    IT COMMON - Run Linux Command And Return    sc_cli set_np_soc_target_tcp ${target}
    ${tcp}=    IT COMMON - Run Linux Command And Return    sc_cli get_np_soc_target_tcp
    Log    ${tcp}
    IT COMMON - Cli Inline Number Should Equal    ${tcp}    value    ${target}

    # Step 48. Run the DS3 and the US1 stages in manual mode
    ${ds3}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual ds3    timeout=900
    Should Contain    ${ds3}    Result: SUCCESS
    ${us1}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual us1    timeout=900
    Should Contain    ${us1}    Result: SUCCESS

    # Step 49. Show the calibration status and leave the view
    ${cal_status}=    IT COMMON - Clish View Command With Retry    configure calibration    calibration    show calibration-status
    ${exit}=    IT COMMON - Clish Exit View    calibration
    Log    ${cal_status}
    Should Contain    ${cal_status}    STAGE_DS1, Status: ALIGNED
    Should Contain    ${cal_status}    STAGE_DS2, Status: ALIGNED
    Should Contain    ${cal_status}    STAGE_DS3, Status: ALIGNED
    Should Contain    ${cal_status}    STAGE_US1, Status: ALIGNED
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 50. Read the JXP tilt of the RF board
    ${jxp}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_legacy_up_jxp_tilt
    Log    ${jxp}
    Should Contain    ${jxp}    get_legacy_up_jxp_tilt =
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 52. Read the JXP tilt of the RF board
    ${jxp}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_legacy_up_jxp_tilt
    TRY

        # Step 53. Disable the NP DS calibration adjustment
        ${ignore_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_np_ds_calib_adj 1
        ${ignore}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj
        Should Contain    ${ignore}    get_ignore_np_ds_calib_adj = 1

        # Step 54. Run the NAFE calibration of both blocks
        ${calib}=    IT COMMON - Run Linux Command And Return    sc_cli calib_nafe ALLNAFE    timeout=300
        Log    ${calib}
        Should Contain    ${calib}    calib_nafe success
        Should Not Contain    ${calib}    failed
    FINALLY

        # Step 55. Enable the NP DS calibration adjustment again
        ${ignore_back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_np_ds_calib_adj 0
        ${ignore_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj
        Should Contain    ${ignore_after}    get_ignore_np_ds_calib_adj = 0
    END
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 56. Set the interference ratio based to 3 dB
    ${ratio_set}=    IT COMMON - Run Linux Command And Return    sc_cli set_interference_ratio_based 3

    # Step 58. Read both back
    ${ratio}=    IT COMMON - Run Linux Command And Return    sc_cli get_interference_ratio_based
    Log    ${ratio}
    IT COMMON - Cli Inline Number Should Equal    ${ratio}    value    3

    # Step 57. Set the NP SoC target TCP back to 36 dBmV
    ${tcp_set}=    IT COMMON - Run Linux Command And Return    sc_cli set_np_soc_target_tcp 36
    ${tcp}=    IT COMMON - Run Linux Command And Return    sc_cli get_np_soc_target_tcp
    Log    ${tcp}
    IT COMMON - Cli Inline Number Should Equal    ${tcp}    value    36
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 59. Reboot the DUT with the reset command of the clish
    ${after}=    IT COMMON - Reboot The Dut And Wait For It    timeout=1200    interval=10
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 62. Enter the calibration view
    ${enter}=    IT COMMON - Clish Enter View    configure calibration    calibration

    # Step 63. Run the DS1 and the DS2 stages in manual mode
    ${ds1}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual ds1    timeout=900
    Should Contain    ${ds1}    Result: SUCCESS
    ${ds2}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual ds2    timeout=900
    Should Contain    ${ds2}    Result: SUCCESS

    # Step 64. Read the input power of the AFE
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_north_port_status 0 | grep tcp
    Log    ${status}
    ${input_tcp}=    IT COMMON - Get Cli Field    ${status}    rx_adc_input_power_dbmv_tcp

    # Step 65. Set the NP target TCP to the AFE input TCP minus 0.2 dB, at least 23.5 dBmV
    ${target}=    Evaluate    max(float($input_tcp) - 0.2, 23.5)    modules=builtins
    ${tcp_set}=    IT COMMON - Run Linux Command And Return    sc_cli set_np_soc_target_tcp ${target}
    ${tcp}=    IT COMMON - Run Linux Command And Return    sc_cli get_np_soc_target_tcp
    Log    ${tcp}
    IT COMMON - Cli Inline Number Should Equal    ${tcp}    value    ${target}

    # Step 66. Run the DS3 and the US1 stages in manual mode
    ${ds3}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual ds3    timeout=900
    Should Contain    ${ds3}    Result: SUCCESS
    ${us1}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual us1    timeout=900
    Should Contain    ${us1}    Result: SUCCESS

    # Step 67. Show the calibration status and leave the view
    ${cal_status}=    IT COMMON - Clish View Command With Retry    configure calibration    calibration    show calibration-status
    ${exit}=    IT COMMON - Clish Exit View    calibration
    Log    ${cal_status}
    Should Contain    ${cal_status}    STAGE_DS1, Status: ALIGNED
    Should Contain    ${cal_status}    STAGE_DS2, Status: ALIGNED
    Should Contain    ${cal_status}    STAGE_DS3, Status: ALIGNED
    Should Contain    ${cal_status}    STAGE_US1, Status: ALIGNED
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 68. Read the calibration required flag
    ${before}=    Wait Until Keyword Succeeds    3x    10 s    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag

    # Step 69. Clear it
    ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_calib_req_config_flag false

    # Step 70. Read it back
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

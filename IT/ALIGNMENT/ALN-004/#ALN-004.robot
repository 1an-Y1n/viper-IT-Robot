*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Full FDX alignment, AUTO calibration and a second manual pass
Documentation    ALIGNMENT | FDX & Non-FDX Alignment
...              Configure the Full FDX lineup, run the PAB FreeRun until the eCM is operational, then run the full FDX calibration: AUTO calibration, NAFE backoff, reboot and a second manual pass (IT-025, User Guide 5.3, 7.2.2). The suite starts by restoring the factory configuration and waits for the PAB round that the reboot starts, which are the preconditions of the template; the DUT is rebooted twice more, which is a step of the bench procedure.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${ALN_LINEUP_FAILED}    ${FALSE}
*** Test Cases ***
[ALN-004-1]Restore the factory configuration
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
    ...              Step 21. Commit it and leave the view
    ...              Step 22. Set the configuration state
    ...              Step 23. GET configuration-status over gNMI
    ...              Step 24. Check that the spectrum state is FDX_FINE
    ...              Step 25. GET configuration-status/spectrum-state over gNMI
    ...              Step 26. Set the NP SoC target TCP to 29 dBmV
    ...              Step 27. Read it back
    ...              Step 28. Reboot the DUT with the reset command of the clish
    ...              Step 29. Wait until the DUT really rebooted, the boot id has to be different
    ...              Step 30. Wait until the DUT answers again
    ...              Step 31. GET configuration-status over gNMI
    ...              Step 32. The spectrum state has to be FDX_FINE
    ...              Step 33. GET configuration-status/spectrum-state over gNMI
    ...              Step 34. Set the PAB configuration
    ...              Step 35. GET the configuration back
    ...              Step 36. Stop the PAB and start it again in FreeRun
    ...              Step 37. Wait until the round is over
    ...              Step 38. Check that the PAB reports the eCM online
    ...              Step 39. Ask the cable modem for its DOCSIS operational status
    ...                      over SNMP, from the DUT
    ...              Step 40. The answer has to be INTEGER: 12, that is operational
    ...              Step 41. The console of the cable modem is a manual step of the
    ...                      bench procedure: 'CM> show status' has to report
    ...                      'Docsis Registration Status: Operational'
    ...              Step 42. Enter the calibration view
    ...              Step 43. Start the calibration in auto mode
    ...              Step 44. The four stages have to run and end with a success
    ...              Step 45. Show the calibration status
    ...              Step 46. Leave the view
    ...              Step 47. Read the JXP tilt of the RF board
    ...              Step 48. Disable the NP DS calibration adjustment
    ...              Step 49. Run the NAFE calibration of both blocks
    ...              Step 50. Enable the NP DS calibration adjustment again
    ...              Step 51. Set the interference ratio based to 0.0078125
    ...              Step 52. Set the NP SoC target TCP to 36 dBmV
    ...              Step 53. Read both back
    ...              Step 54. Reboot the DUT with the reset command of the clish
    ...              Step 55. Wait until the DUT really rebooted, the boot id has to be different
    ...              Step 56. Wait until the DUT answers again
    ...              Step 57. Enter the calibration view
    ...              Step 58. Run the DS1 and the DS2 stages in manual mode
    ...              Step 59. Read the input power of the AFE
    ...              Step 60. Set the NP target TCP to the AFE input TCP minus 0.2 dB,
    ...                      at least 23.5 dBmV
    ...              Step 61. Run the DS3 and the US1 stages in manual mode
    ...              Step 62. Show the calibration status and leave the view
    ...              Step 63. Read the calibration required flag
    ...              Step 64. Clear it
    ...              Step 65. Read it back
    [Tags]    CLI    WRITE    GNMI    SNMP    BENCH
    VAR    ${sc_log}    ${case_name}-factory_reset.log    scope=TEST
    VAR    ${state}    FDX_FINE
    VAR    ${lna_mode}    3
    VAR    ${lna_mode_name}    FIXED_GAIN
    VAR    ${target_tcp}    29
    VAR    ${rpd_threshold}    -27.78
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
    ${name}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    name profile-4
    ${start_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    start-freq 110000000
    ${start_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    start-power 32.0
    ${end_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    end-freq 1216000000
    ${end_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-north    end-power 53.0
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
    Should Be Equal    ${actual_name}    profile-4
    IT COMMON - Clish Number Should Equal    ${after}    start-freq    110000000
    IT COMMON - Clish Number Should Equal    ${after}    start-power    32.0
    IT COMMON - Clish Number Should Equal    ${after}    end-freq    1216000000
    IT COMMON - Clish Number Should Equal    ${after}    end-power    53.0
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
    ${name}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    name profile-4
    ${start_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    start-freq 110000000
    ${start_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    start-power 32.0
    ${end_freq}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    end-freq 1216000000
    ${end_power}=    IT COMMON - Run Clish View Command And Return    ds-profile-south    end-power 53.0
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
    Should Be Equal    ${actual_name}    profile-4
    IT COMMON - Clish Number Should Equal    ${after}    start-freq    110000000
    IT COMMON - Clish Number Should Equal    ${after}    start-power    32.0
    IT COMMON - Clish Number Should Equal    ${after}    end-freq    1216000000
    IT COMMON - Clish Number Should Equal    ${after}    end-power    53.0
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
        ${ext_end}=    IT COMMON - Run Clish View Command And Return    spectrum    us-extended-end-freq 684000000
        Should Contain    ${ext_end}    is set from
        ${sub0}=    IT COMMON - Run Clish View Command And Return    spectrum    subband 0 bidi
        Should Contain    ${sub0}    is set from
        ${sub1}=    IT COMMON - Run Clish View Command And Return    spectrum    subband 1 bidi
        Should Contain    ${sub1}    is set from
        ${sub2}=    IT COMMON - Run Clish View Command And Return    spectrum    subband 2 bidi
        Should Contain    ${sub2}    is set from

        # Step 20. Show the configuration
        ${staged}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
        IT COMMON - Clish Number Should Equal    ${staged}    ds-start-freq    108000000
        IT COMMON - Clish Number Should Equal    ${staged}    ds-end-freq    1218000000
        IT COMMON - Clish Number Should Equal    ${staged}    us-legacy-start-freq    5000000
        IT COMMON - Clish Number Should Equal    ${staged}    us-legacy-end-freq    85000000
        IT COMMON - Clish Number Should Equal    ${staged}    us-extended-start-freq    108000000
        IT COMMON - Clish Number Should Equal    ${staged}    us-extended-end-freq    684000000
        IT COMMON - Clish Number Should Equal    ${staged}    Total subbands    3
        FOR    ${index}    IN RANGE    3
            ${mode}=    IT COMMON - Get Clish Field    ${staged}    subBand:${index} mode
            Should Be Equal    ${mode}    "bidi"
        END

        # Step 21. Commit it and leave the view
        ${commit}=    IT COMMON - Run Clish View Command And Return    spectrum    commit    timeout=120
        Should Contain    ${commit}    applied local configuration
        ${after}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
        IT COMMON - Clish Number Should Equal    ${after}    ds-start-freq    108000000
        IT COMMON - Clish Number Should Equal    ${after}    ds-end-freq    1218000000
        IT COMMON - Clish Number Should Equal    ${after}    us-legacy-start-freq    5000000
        IT COMMON - Clish Number Should Equal    ${after}    us-legacy-end-freq    85000000
        IT COMMON - Clish Number Should Equal    ${after}    us-extended-start-freq    108000000
        IT COMMON - Clish Number Should Equal    ${after}    us-extended-end-freq    684000000
        IT COMMON - Clish Number Should Equal    ${after}    Total subbands    3
        FOR    ${index}    IN RANGE    3
            ${mode}=    IT COMMON - Get Clish Field    ${after}    subBand:${index} mode
            Should Be Equal    ${mode}    "bidi"
        END
    FINALLY
        ${exit}=    IT COMMON - Clish Exit View    spectrum
    END
    Set Suite Variable    ${ALN_LINEUP_FAILED}    ${FALSE}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 22. Set the configuration state
    ${set}=    IT COMMON - Run Clish Command And Return    configuration-state ${state}
    Log    ${set}
    Should Contain    ${set}    ${state}

    # Step 23. GET configuration-status over gNMI
    ${response}=    IT COMMON - Gnmi Get And Return    configuration-status
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    configuration-status
    ${spectrum_state}=    IT COMMON - Get Dict Field    ${value}    spectrum-state

    # Step 24. Check that the spectrum state is FDX_FINE
    Should Be Equal    ${spectrum_state}    ${state}

    # Step 25. GET configuration-status/spectrum-state over gNMI
    ${leaf_response}=    IT COMMON - Gnmi Get And Return    configuration-status/spectrum-state
    ${leaf}=    IT COMMON - Gnmi Get Leaf Value    ${leaf_response}    configuration-status/spectrum-state
    Should Be Equal    ${leaf}    ${state}
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 26. Set the NP SoC target TCP to 29 dBmV
    ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_np_soc_target_tcp 29

    # Step 27. Read it back
    ${out}=    IT COMMON - Run Linux Command And Return    sc_cli get_np_soc_target_tcp
    Log    ${out}
    IT COMMON - Cli Inline Number Should Equal    ${out}    value    29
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

    # Step 32. The spectrum state has to be FDX_FINE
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

    # Step 39. Ask the cable modem for its DOCSIS operational status over SNMP, from the DUT
    ${out}=    IT COMMON - Run Linux Command And Return    snmpget -v2c -c public ${CM_SNMP_ADDRESS} 1.3.6.1.2.1.10.127.1.2.2.1.1.2
    Log    ${out}

    # Step 40. The answer has to be INTEGER: 12, that is operational
    Should Contain    ${out}    INTEGER: 12
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 42. Enter the calibration view
    ${enter}=    IT COMMON - Clish Enter View    configure calibration    calibration

    # Step 43. Start the calibration in auto mode
    ${start}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration    timeout=1800
    Log    ${start}

    # Step 44. The four stages have to run and end with a success
    Should Contain    ${start}    Progress: STAGE_DS1
    Should Contain    ${start}    Progress: STAGE_DS2
    Should Contain    ${start}    Progress: STAGE_DS3
    Should Contain    ${start}    Progress: STAGE_US1
    Should Contain    ${start}    Result: SUCCESS

    # Step 45. Show the calibration status
    ${status}=    IT COMMON - Run Clish View Command And Return    calibration    show calibration-status

    # Step 46. Leave the view
    ${exit}=    IT COMMON - Clish Exit View    calibration
    Log    ${status}
    Should Contain    ${status}    STAGE_DS1, Status: ALIGNED
    Should Contain    ${status}    STAGE_DS2, Status: ALIGNED
    Should Contain    ${status}    STAGE_DS3, Status: ALIGNED
    Should Contain    ${status}    STAGE_US1, Status: ALIGNED
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 47. Read the JXP tilt of the RF board
    ${jxp}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_legacy_up_jxp_tilt
    TRY

        # Step 48. Disable the NP DS calibration adjustment
        ${ignore_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_np_ds_calib_adj 1
        ${ignore}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj
        Should Contain    ${ignore}    get_ignore_np_ds_calib_adj = 1

        # Step 49. Run the NAFE calibration of both blocks
        ${calib}=    IT COMMON - Run Linux Command And Return    sc_cli calib_nafe ALLNAFE    timeout=300
        Log    ${calib}
        Should Contain    ${calib}    calib_nafe success
        Should Not Contain    ${calib}    failed
    FINALLY

        # Step 50. Enable the NP DS calibration adjustment again
        ${ignore_back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_np_ds_calib_adj 0
        ${ignore_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj
        Should Contain    ${ignore_after}    get_ignore_np_ds_calib_adj = 0
    END
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 51. Set the interference ratio based to 0.0078125
    ${ratio_set}=    IT COMMON - Run Linux Command And Return    sc_cli set_interference_ratio_based 0.0078125

    # Step 53. Read both back
    ${ratio}=    IT COMMON - Run Linux Command And Return    sc_cli get_interference_ratio_based
    Log    ${ratio}
    IT COMMON - Cli Inline Number Should Equal    ${ratio}    value    0.0078125

    # Step 52. Set the NP SoC target TCP to 36 dBmV
    ${tcp_set}=    IT COMMON - Run Linux Command And Return    sc_cli set_np_soc_target_tcp 36
    ${tcp}=    IT COMMON - Run Linux Command And Return    sc_cli get_np_soc_target_tcp
    Log    ${tcp}
    IT COMMON - Cli Inline Number Should Equal    ${tcp}    value    36
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 54. Reboot the DUT with the reset command of the clish
    ${after}=    IT COMMON - Reboot The Dut And Wait For It    timeout=1200    interval=10
    IF    $ALN_LINEUP_FAILED
        Skip    A preceding lineup configuration failed; dependent steps must not run.
    END

    # Step 57. Enter the calibration view
    ${enter}=    IT COMMON - Clish Enter View    configure calibration    calibration

    # Step 58. Run the DS1 and the DS2 stages in manual mode
    ${ds1}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual ds1    timeout=900
    Should Contain    ${ds1}    Result: SUCCESS
    ${ds2}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual ds2    timeout=900
    Should Contain    ${ds2}    Result: SUCCESS

    # Step 59. Read the input power of the AFE
    ${status}=    IT COMMON - Run Linux Command And Return    sc_cli get_north_port_status 0 | grep tcp
    Log    ${status}
    ${input_tcp}=    IT COMMON - Get Cli Field    ${status}    rx_adc_input_power_dbmv_tcp

    # Step 60. Set the NP target TCP to the AFE input TCP minus 0.2 dB, at least 23.5 dBmV
    ${target}=    Evaluate    max(float($input_tcp) - 0.2, 23.5)    modules=builtins
    ${tcp_set}=    IT COMMON - Run Linux Command And Return    sc_cli set_np_soc_target_tcp ${target}
    ${tcp}=    IT COMMON - Run Linux Command And Return    sc_cli get_np_soc_target_tcp
    Log    ${tcp}
    IT COMMON - Cli Inline Number Should Equal    ${tcp}    value    ${target}

    # Step 61. Run the DS3 and the US1 stages in manual mode
    ${ds3}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual ds3    timeout=900
    Should Contain    ${ds3}    Result: SUCCESS
    ${us1}=    IT COMMON - Run Clish View Command And Return    calibration    start-calibration manual us1    timeout=900
    Should Contain    ${us1}    Result: SUCCESS

    # Step 62. Show the calibration status and leave the view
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

    # Step 63. Read the calibration required flag
    ${before}=    Wait Until Keyword Succeeds    3x    10 s    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag

    # Step 64. Clear it
    ${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_calib_req_config_flag false

    # Step 65. Read it back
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

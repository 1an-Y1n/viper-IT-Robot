*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Configure the spectrum allocation
Documentation    CUST_FACING | Comcast CLI
...              Configure the spectrum allocation (the downstream, the legacy upstream and the extended upstream frequency range, the subband modes) and commit it, then check the values in the HAL and in ampapp_data.json (User Guide 3.4). The allocation is put back at the end of the case.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-012-1]Configure the spectrum allocation and commit it
    [Documentation]
    ...              Step 1. Enter the spectrum view and read the allocation
    ...              Step 2. Make sure that the local configuration holds the three subbands of the template
    ...              Step 3. Set the six frequency ranges and the mode of the three subbands
    ...              Step 4. Add a fourth subband and remove it again, as the template asks
    ...              Step 5. Commit the allocation and read it back
    ...              Step 6. Check the allocation in the HAL and in ampapp_data.json
    ...              Step 7. Put the spectrum allocation back
    ...              Step 8. Leave the view
    [Tags]    CLI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-1_spectrum.log    scope=TEST

    # Step 1. Enter the spectrum view and read the allocation
    ${enter}=    IT COMMON - Clish Enter View    configure spectrum    spectrum
    ${before}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
    Log    ${before}
    ${orig_ds_start}=    IT COMMON - Get Clish Field    ${before}    ds-start-freq
    ${orig_ds_end}=    IT COMMON - Get Clish Field    ${before}    ds-end-freq
    ${orig_us_legacy_start}=    IT COMMON - Get Clish Field    ${before}    us-legacy-start-freq
    ${orig_us_legacy_end}=    IT COMMON - Get Clish Field    ${before}    us-legacy-end-freq
    ${orig_us_ext_start}=    IT COMMON - Get Clish Field    ${before}    us-extended-start-freq
    ${orig_us_ext_end}=    IT COMMON - Get Clish Field    ${before}    us-extended-end-freq
    ${orig_subbands}=    IT COMMON - Get Count After Label    ${before}    Total subbands
    ${orig_modes}=    Create List
    FOR    ${index}    IN RANGE    ${orig_subbands}
        ${mode}=    IT COMMON - Get Clish Field    ${before}    subBand:${index} mode
        Append To List    ${orig_modes}    ${mode}
    END
    ${orig_exclusions}=    IT COMMON - Get Count After Label    ${before}    Total frequency exclusions
    Should Be True    $orig_subbands <= 3    msg=The DUT holds ${orig_subbands} subbands; refusing to remove one.
    TRY

        # Step 2. Make sure that the local configuration holds the three subbands of the template
        FOR    ${index}    IN RANGE    ${orig_subbands}    3
            ${added}=    IT COMMON - Run Clish View Command And Return    spectrum    subband add bidi
            Should Contain    ${added}    successfully added mode bidi
        END
        ${staged}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
        IT COMMON - Clish Number Should Equal    ${staged}    Total subbands    3

        # Step 3. Set the six frequency ranges and the mode of the three subbands
        ${ds_start}=    IT COMMON - Run Clish View Command And Return    spectrum    ds-start-freq 108000000
        Should Contain    ${ds_start}    is set from
        ${ds_end}=    IT COMMON - Run Clish View Command And Return    spectrum    ds-end-freq 1218000000
        Should Contain    ${ds_end}    is set from
        ${us_legacy_start}=    IT COMMON - Run Clish View Command And Return    spectrum    us-legacy-start-freq 5000000
        Should Contain    ${us_legacy_start}    is set from
        ${us_legacy_end}=    IT COMMON - Run Clish View Command And Return    spectrum    us-legacy-end-freq 85000000
        Should Contain    ${us_legacy_end}    is set from
        ${us_ext_start}=    IT COMMON - Run Clish View Command And Return    spectrum    us-extended-start-freq 108000000
        Should Contain    ${us_ext_start}    is set from
        ${us_ext_end}=    IT COMMON - Run Clish View Command And Return    spectrum    us-extended-end-freq 396000000
        Should Contain    ${us_ext_end}    is set from
        ${sub0}=    IT COMMON - Run Clish View Command And Return    spectrum    subband 0 ds
        Should Contain    ${sub0}    is set from
        ${sub1}=    IT COMMON - Run Clish View Command And Return    spectrum    subband 1 ds
        Should Contain    ${sub1}    is set from
        ${sub2}=    IT COMMON - Run Clish View Command And Return    spectrum    subband 2 ds
        Should Contain    ${sub2}    is set from

        # Step 4. Add a fourth subband and remove it again, as the template asks
        ${add}=    IT COMMON - Run Clish View Command And Return    spectrum    subband add bidi
        Should Contain    ${add}    successfully added mode bidi
        ${remove}=    IT COMMON - Run Clish View Command And Return    spectrum    subband remove 3
        Should Contain    ${remove}    successfully deleted index 3

        # Step 5. Commit the allocation and read it back
        ${commit}=    IT COMMON - Run Clish View Command And Return    spectrum    commit    timeout=120
        Should Contain    ${commit}    applied local configuration
        ${after}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
        Log    ${after}
        IT COMMON - Clish Number Should Equal    ${after}    ds-start-freq    108000000
        IT COMMON - Clish Number Should Equal    ${after}    ds-end-freq    1218000000
        IT COMMON - Clish Number Should Equal    ${after}    us-legacy-start-freq    5000000
        IT COMMON - Clish Number Should Equal    ${after}    us-legacy-end-freq    85000000
        IT COMMON - Clish Number Should Equal    ${after}    us-extended-start-freq    108000000
        IT COMMON - Clish Number Should Equal    ${after}    us-extended-end-freq    396000000
        IT COMMON - Clish Number Should Equal    ${after}    Total subbands    3
        FOR    ${index}    IN RANGE    3
            ${mode}=    IT COMMON - Get Clish Field    ${after}    subBand:${index} mode
            Should Be Equal    ${mode}    "ds"
        END

        # Step 6. Check the allocation in the HAL and in ampapp_data.json
        ${spectrum_hal}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c spectrum    timeout=60
        Log    ${spectrum_hal}
        ${spectrum_begin}=    Evaluate    $spectrum_hal.index('{')    modules=builtins
        ${spectrum_end}=    Evaluate    $spectrum_hal.rindex('}')    modules=builtins
        ${spectrum_block}=    Evaluate    $spectrum_hal[$spectrum_begin:$spectrum_end + 1]    modules=builtins
        ${spectrum_json}=    Evaluate    json.loads($spectrum_block)    modules=json
        ${hal_ds_start}=    IT COMMON - Get Dict Field    ${spectrum_json}    downstream_begin_hz
        Should Be Equal As Integers    ${hal_ds_start}    108000000
        ${hal_ds_end}=    IT COMMON - Get Dict Field    ${spectrum_json}    downstream_end_hz
        Should Be Equal As Integers    ${hal_ds_end}    1218000000
        ${hal_us_legacy_start}=    IT COMMON - Get Dict Field    ${spectrum_json}    legacy_upstream_begin_hz
        Should Be Equal As Integers    ${hal_us_legacy_start}    5000000
        ${hal_us_legacy_end}=    IT COMMON - Get Dict Field    ${spectrum_json}    legacy_upstream_end_hz
        Should Be Equal As Integers    ${hal_us_legacy_end}    85000000
        ${hal_us_ext_start}=    IT COMMON - Get Dict Field    ${spectrum_json}    extended_upstream_begin_hz
        Should Be Equal As Integers    ${hal_us_ext_start}    108000000
        ${hal_us_ext_end}=    IT COMMON - Get Dict Field    ${spectrum_json}    extended_upstream_end_hz
        Should Be Equal As Integers    ${hal_us_ext_end}    396000000
        ${hal_modes}=    IT COMMON - Get Dict Field    ${spectrum_json}    subband_modes
        ${hal_modes_length}=    Get Length    ${hal_modes}
        Should Be Equal As Integers    ${hal_modes_length}    3
        FOR    ${index}    IN RANGE    3
            ${mode}=    Get From List    ${hal_modes}    ${index}
            Should Be Equal    ${mode}    DownstreamOnly
        END
        ${hal_exclusions}=    IT COMMON - Get Dict Field    ${spectrum_json}    frequency_exclusion_descriptors
        ${hal_exclusions_length}=    Get Length    ${hal_exclusions}
        Should Be Equal As Integers    ${hal_exclusions_length}    ${orig_exclusions}
        ${file}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json
        ${alloc}=    IT COMMON - Get Dict Field    ${file}    spectrum_allocation
        ${store_ds_start}=    IT COMMON - Get Dict Field    ${alloc}    downstream_begin_hz
        Should Be Equal As Integers    ${store_ds_start}    108000000
        ${store_ds_end}=    IT COMMON - Get Dict Field    ${alloc}    downstream_end_hz
        Should Be Equal As Integers    ${store_ds_end}    1218000000
        ${store_us_legacy_start}=    IT COMMON - Get Dict Field    ${alloc}    legacy_upstream_begin_hz
        Should Be Equal As Integers    ${store_us_legacy_start}    5000000
        ${store_us_legacy_end}=    IT COMMON - Get Dict Field    ${alloc}    legacy_upstream_end_hz
        Should Be Equal As Integers    ${store_us_legacy_end}    85000000
        ${store_us_ext_start}=    IT COMMON - Get Dict Field    ${alloc}    extended_upstream_begin_hz
        Should Be Equal As Integers    ${store_us_ext_start}    108000000
        ${store_us_ext_end}=    IT COMMON - Get Dict Field    ${alloc}    extended_upstream_end_hz
        Should Be Equal As Integers    ${store_us_ext_end}    396000000
        ${store_modes}=    IT COMMON - Get Dict Field    ${alloc}    subband_modes
        ${store_modes_length}=    Get Length    ${store_modes}
        Should Be Equal As Integers    ${store_modes_length}    3
        FOR    ${index}    IN RANGE    3
            ${mode}=    Get From List    ${store_modes}    ${index}
            Should Be Equal    ${mode}    DownstreamOnly
        END
        ${store_exclusions}=    IT COMMON - Get Dict Field    ${alloc}    frequency_exclusion_descriptors
        ${store_exclusions_length}=    Get Length    ${store_exclusions}
        Should Be Equal As Integers    ${store_exclusions_length}    ${orig_exclusions}
    FINALLY

        # Step 7. Put the spectrum allocation back
        ${restore_ds_start}=    IT COMMON - Run Clish View Command And Return    spectrum    ds-start-freq ${orig_ds_start}
        ${restore_ds_end}=    IT COMMON - Run Clish View Command And Return    spectrum    ds-end-freq ${orig_ds_end}
        ${restore_us_legacy_start}=    IT COMMON - Run Clish View Command And Return    spectrum    us-legacy-start-freq ${orig_us_legacy_start}
        ${restore_us_legacy_end}=    IT COMMON - Run Clish View Command And Return    spectrum    us-legacy-end-freq ${orig_us_legacy_end}
        ${restore_us_ext_start}=    IT COMMON - Run Clish View Command And Return    spectrum    us-extended-start-freq ${orig_us_ext_start}
        ${restore_us_ext_end}=    IT COMMON - Run Clish View Command And Return    spectrum    us-extended-end-freq ${orig_us_ext_end}
        ${restored}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
        ${count_now}=    IT COMMON - Get Count After Label    ${restored}    Total subbands
        ${remove_from}=    Evaluate    $count_now - 1    modules=builtins
        ${remove_to}=    Evaluate    $orig_subbands - 1    modules=builtins
        FOR    ${index}    IN RANGE    ${remove_from}    ${remove_to}    -1
            ${removed}=    IT COMMON - Run Clish View Command And Return    spectrum    subband remove ${index}
            Should Contain    ${removed}    successfully deleted index ${index}
        END
        FOR    ${index}    IN RANGE    ${orig_subbands}
            ${mode}=    Get From List    ${orig_modes}    ${index}
            ${mode}=    Evaluate    $mode.strip('"')    modules=builtins
            ${set_mode}=    IT COMMON - Run Clish View Command And Return    spectrum    subband ${index} ${mode}
            Should Contain    ${set_mode}    is set from
        END
        ${restore_commit}=    IT COMMON - Run Clish View Command And Return    spectrum    commit    timeout=120
        Should Contain    ${restore_commit}    applied local configuration
    END

    # Step 8. Leave the view
    ${exit}=    IT COMMON - Clish Exit View    spectrum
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

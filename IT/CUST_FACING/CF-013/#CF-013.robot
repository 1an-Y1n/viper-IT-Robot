*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Add and remove a frequency exclusion
Documentation    CUST_FACING | Comcast CLI
...              Add a frequency exclusion and commit it, then remove it again and commit the removal, and check the values in the HAL and in ampapp_data.json (User Guide 3.4). The frequency exclusions the DUT holds are put back at the end of the case.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${exclusions}    ${NONE}
*** Test Cases ***
[CF-013-1]Add a frequency exclusion and commit it
    [Documentation]
    ...              Step 1. Enter the spectrum view and read the frequency exclusions
    ...              Step 2. Remove the exclusions the DUT holds, the index of an exclusion does not move
    ...              Step 3. Add the frequency exclusion of the template and commit it
    ...              Step 4. Check the exclusion in the clish, in the HAL and in ampapp_data.json
    ...              Step 5. Leave the view
    ...              Step 6. Enter the spectrum view and check that the exclusion of the template is there
    ...              Step 7. Remove the frequency exclusion with remove freq-exclusion 0 and commit the removal
    ...              Step 8. Check that the exclusion is gone in the clish, in the HAL and in ampapp_data.json
    ...              Step 9. Put the frequency exclusions the DUT held back
    ...              Step 10. Leave the view
    [Tags]    CLI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-1_add.log    scope=TEST

    # Step 1. Enter the spectrum view and read the frequency exclusions
    ${enter}=    IT COMMON - Clish Enter View    configure spectrum    spectrum
    ${before}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
    Log    ${before}
    ${count}=    IT COMMON - Get Count After Label    ${before}    Total frequency exclusions
    ${orig_exclusions}=    Create List
    FOR    ${index}    IN RANGE    ${count}
        ${start}=    IT COMMON - Get Clish Field    ${before}    Freq-Exclusion:${index} start-hz
        ${end}=    IT COMMON - Get Clish Field    ${before}    Freq-Exclusion:${index} end-hz
        ${ds_type}=    IT COMMON - Get Clish Field    ${before}    Freq-Exclusion:${index} ds-fe-type
        ${us_type}=    IT COMMON - Get Clish Field    ${before}    Freq-Exclusion:${index} us-fe-type
        ${entry}=    Create List    ${start}    ${end}    ${ds_type}    ${us_type}
        Append To List    ${orig_exclusions}    ${entry}
    END
    ${snapshot}=    Evaluate    json.dumps($orig_exclusions)    modules=json
    Set Suite Variable    ${exclusions}    ${snapshot}

    # Step 2. Remove the exclusions the DUT holds, the index of an exclusion does not move
    FOR    ${index}    IN RANGE    ${count}
        ${removed}=    IT COMMON - Run Clish View Command And Return    spectrum    remove freq-exclusion ${index}
        Should Contain    ${removed}    successfully deleted frequency exclusion
    END
    ${empty}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
    IT COMMON - Clish Number Should Equal    ${empty}    Total frequency exclusions    0

    # Step 3. Add the frequency exclusion of the template and commit it
    ${added}=    IT COMMON - Run Clish View Command And Return    spectrum    add freq-exclusion 150000000 200000000 PASS_OTHER INTERFERENCE
    Should Contain    ${added}    successfully added frequency exclusion
    ${commit}=    IT COMMON - Run Clish View Command And Return    spectrum    commit    timeout=120
    Should Contain    ${commit}    applied local configuration

    # Step 4. Check the exclusion in the clish, in the HAL and in ampapp_data.json
    ${after}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
    Log    ${after}
    IT COMMON - Clish Number Should Equal    ${after}    Total frequency exclusions    1
    IT COMMON - Clish Number Should Equal    ${after}    Freq-Exclusion:0 start-hz    150000000
    IT COMMON - Clish Number Should Equal    ${after}    Freq-Exclusion:0 end-hz    200000000
    ${ds_type}=    IT COMMON - Get Clish Field    ${after}    Freq-Exclusion:0 ds-fe-type
    Should Be Equal    ${ds_type}    PASS_OTHER
    ${us_type}=    IT COMMON - Get Clish Field    ${after}    Freq-Exclusion:0 us-fe-type
    Should Be Equal    ${us_type}    INTERFERENCE
    ${spectrum_hal}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c spectrum    timeout=60
    Log    ${spectrum_hal}
    ${spectrum_begin}=    Evaluate    $spectrum_hal.index('{')    modules=builtins
    ${spectrum_end}=    Evaluate    $spectrum_hal.rindex('}')    modules=builtins
    ${spectrum_block}=    Evaluate    $spectrum_hal[$spectrum_begin:$spectrum_end + 1]    modules=builtins
    ${spectrum_json}=    Evaluate    json.loads($spectrum_block)    modules=json
    ${hal_exclusions}=    IT COMMON - Get Dict Field    ${spectrum_json}    frequency_exclusion_descriptors
    ${hal_exclusions_length}=    Get Length    ${hal_exclusions}
    Should Be Equal As Integers    ${hal_exclusions_length}    1
    ${hal_exclusion}=    Get From List    ${hal_exclusions}    0
    ${hal_start}=    IT COMMON - Get Dict Field    ${hal_exclusion}    start_frequency_hz
    Should Be Equal As Integers    ${hal_start}    150000000
    ${hal_end}=    IT COMMON - Get Dict Field    ${hal_exclusion}    end_frequency_hz
    Should Be Equal As Integers    ${hal_end}    200000000
    ${hal_ds_type}=    IT COMMON - Get Dict Field    ${hal_exclusion}    downstream_exclusion_type
    Should Be Equal    ${hal_ds_type}    PassOtherDownstream
    ${hal_us_type}=    IT COMMON - Get Dict Field    ${hal_exclusion}    upstream_exclusion_type
    Should Be Equal    ${hal_us_type}    UpstreamInterference
    ${file}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json
    ${alloc}=    IT COMMON - Get Dict Field    ${file}    spectrum_allocation
    ${store_exclusions}=    IT COMMON - Get Dict Field    ${alloc}    frequency_exclusion_descriptors
    ${store_exclusions_length}=    Get Length    ${store_exclusions}
    Should Be Equal As Integers    ${store_exclusions_length}    1
    ${store_exclusion}=    Get From List    ${store_exclusions}    0
    ${store_start}=    IT COMMON - Get Dict Field    ${store_exclusion}    start_frequency_hz
    Should Be Equal As Integers    ${store_start}    150000000
    ${store_end}=    IT COMMON - Get Dict Field    ${store_exclusion}    end_frequency_hz
    Should Be Equal As Integers    ${store_end}    200000000
    ${store_ds_type}=    IT COMMON - Get Dict Field    ${store_exclusion}    downstream_exclusion_type
    Should Be Equal    ${store_ds_type}    PassOtherDownstream
    ${store_us_type}=    IT COMMON - Get Dict Field    ${store_exclusion}    upstream_exclusion_type
    Should Be Equal    ${store_us_type}    UpstreamInterference

    # Step 5. Leave the view
    ${exit}=    IT COMMON - Clish Exit View    spectrum

    # Step 6. Enter the spectrum view and check that the exclusion of the template is there
    ${enter}=    IT COMMON - Clish Enter View    configure spectrum    spectrum
    ${before}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
    Log    ${before}
    IT COMMON - Clish Number Should Equal    ${before}    Total frequency exclusions    1
    IT COMMON - Clish Number Should Equal    ${before}    Freq-Exclusion:0 start-hz    150000000

    # Step 7. Remove the frequency exclusion with remove freq-exclusion 0 and commit the removal
    TRY
        ${removed}=    IT COMMON - Run Clish View Command And Return    spectrum    remove freq-exclusion 0
        Should Contain    ${removed}    successfully deleted frequency exclusion
        ${commit}=    IT COMMON - Run Clish View Command And Return    spectrum    commit    timeout=120
        Should Contain    ${commit}    applied local configuration

        # Step 8. Check that the exclusion is gone in the clish, in the HAL and in ampapp_data.json
        ${after}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
        Log    ${after}
        IT COMMON - Clish Number Should Equal    ${after}    Total frequency exclusions    0
        ${spectrum_hal}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -s /tmp/brcmhal.sock -c spectrum    timeout=60
        Log    ${spectrum_hal}
        ${spectrum_begin}=    Evaluate    $spectrum_hal.index('{')    modules=builtins
        ${spectrum_end}=    Evaluate    $spectrum_hal.rindex('}')    modules=builtins
        ${spectrum_block}=    Evaluate    $spectrum_hal[$spectrum_begin:$spectrum_end + 1]    modules=builtins
        ${spectrum_json}=    Evaluate    json.loads($spectrum_block)    modules=json
        ${hal_exclusions}=    IT COMMON - Get Dict Field    ${spectrum_json}    frequency_exclusion_descriptors
        ${hal_exclusions_length}=    Get Length    ${hal_exclusions}
        Should Be Equal As Integers    ${hal_exclusions_length}    0
        ${file}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json
        ${alloc}=    IT COMMON - Get Dict Field    ${file}    spectrum_allocation
        ${store_exclusions}=    IT COMMON - Get Dict Field    ${alloc}    frequency_exclusion_descriptors
        ${store_exclusions_length}=    Get Length    ${store_exclusions}
        Should Be Equal As Integers    ${store_exclusions_length}    0
    FINALLY

        # Step 9. Put the frequency exclusions the DUT held back
        IF    $exclusions is not None
            ${orig_exclusions}=    Evaluate    json.loads($exclusions)    modules=json
            ${current}=    IT COMMON - Run Clish View Command And Return    spectrum    show configuration
            ${current_count}=    IT COMMON - Get Count After Label    ${current}    Total frequency exclusions
            FOR    ${index}    IN RANGE    ${current_count}
                ${removed}=    IT COMMON - Run Clish View Command And Return    spectrum    remove freq-exclusion ${index}
            END
            FOR    ${entry}    IN    @{orig_exclusions}
                ${added}=    IT COMMON - Run Clish View Command And Return    spectrum    add freq-exclusion ${entry}[0] ${entry}[1]    ${entry}[2] ${entry}[3]
                Should Contain    ${added}    successfully added frequency exclusion
            END
            ${restore_commit}=    IT COMMON - Run Clish View Command And Return    spectrum    commit    timeout=120
            Should Contain    ${restore_commit}    applied local configuration
        END
    END

    # Step 10. Leave the view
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

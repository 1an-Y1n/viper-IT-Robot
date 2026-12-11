*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Set the spectrum allocation over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Set the spectrum allocation to the Midsplit 1.2GHz with the frequency exclusions over gNMI (User Guide 9.4). The allocation of the unit is put back at the end of the case.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-040-1]GET and SET the spectrum allocation over gNMI
    [Documentation]
    ...              Step 1. GET /spectrum-allocation
    ...              Step 2. The answer has to hold the leaves of the allocation
    ...              Step 3. SET the allocation
    ...              Step 4. The answer has to carry the updates of the request
    ...              Step 5. GET the allocation again and check that it carries the values that were written
    ...              Step 6. Check the ampapp_data.json of the unit
    ...              Step 7. Put the allocation of the unit back
    [Tags]    GNMI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-1_set.log    scope=TEST
    VAR    @{leaves}    ds-begin-hz    ds-end-hz    us-legacy-begin-hz    us-legacy-end-hz    us-extended-begin-hz    us-extended-end-hz    subband-modes
    VAR    @{updates}    /spectrum-allocation/ds-begin-hz:::uint:::108000000    /spectrum-allocation/ds-end-hz:::uint:::1218000000    /spectrum-allocation/us-legacy-begin-hz:::uint:::5000000    /spectrum-allocation/us-legacy-end-hz:::uint:::85000000    /spectrum-allocation/us-extended-begin-hz:::uint:::108000000    /spectrum-allocation/us-extended-end-hz:::uint:::684000000    /spectrum-allocation/subband-modes[subband-index=0]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL    /spectrum-allocation/subband-modes[subband-index=1]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL    /spectrum-allocation/subband-modes[subband-index=2]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL    /spectrum-allocation/frequency-exclusions[index=0]/start-hz:::uint:::383000000    /spectrum-allocation/frequency-exclusions[index=0]/end-hz:::uint:::396000000    /spectrum-allocation/frequency-exclusions[index=0]/ds-fe-type:::string:::DS_FE_PASS_OTHER    /spectrum-allocation/frequency-exclusions[index=0]/us-fe-type:::string:::US_FE_EXCLUDED

    # Step 1. GET /spectrum-allocation
    ${response}=    IT COMMON - Gnmi Get And Return    /spectrum-allocation

    # Step 2. The answer has to hold the leaves of the allocation
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    /spectrum-allocation
    Log    ${value}
    IT COMMON - Gnmi Leaves Should Exist    ${value}    ${leaves}
    TRY

    # Step 3. SET the allocation
    ${set}=    IT COMMON - Gnmi Set And Return    ${updates}
    Log    ${set}

    # Step 4. The answer has to carry the updates of the request
    Should Contain    ${set}    UPDATE
    Should Not Contain    ${set}    internal set failed
    Should Not Contain    ${set}    Invalid input param
    Should Contain    ${set}    spectrum-allocation

    # Step 5. GET the allocation again and check that it carries the values that were written
    ${after}=    IT COMMON - Gnmi Get And Return    /spectrum-allocation
    ${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    /spectrum-allocation
    Log    ${after_value}
    ${ds_begin}=    IT COMMON - Get Dict Field    ${after_value}    ds-begin-hz
    Should Be Equal As Integers    ${ds_begin}    108000000
    ${ds_end}=    IT COMMON - Get Dict Field    ${after_value}    ds-end-hz
    Should Be Equal As Integers    ${ds_end}    1218000000
    ${us_legacy_begin}=    IT COMMON - Get Dict Field    ${after_value}    us-legacy-begin-hz
    Should Be Equal As Integers    ${us_legacy_begin}    5000000
    ${us_legacy_end}=    IT COMMON - Get Dict Field    ${after_value}    us-legacy-end-hz
    Should Be Equal As Integers    ${us_legacy_end}    85000000
    ${us_extended_begin}=    IT COMMON - Get Dict Field    ${after_value}    us-extended-begin-hz
    Should Be Equal As Integers    ${us_extended_begin}    108000000
    ${us_extended_end}=    IT COMMON - Get Dict Field    ${after_value}    us-extended-end-hz
    Should Be Equal As Integers    ${us_extended_end}    684000000
    FOR    ${index}    IN    0    1    2
        VAR    ${mode_path}    /spectrum-allocation/subband-modes[subband-index=${index}]/subband-mode
        ${mode_response}=    IT COMMON - Gnmi Get And Return    ${mode_path}
        ${mode}=    IT COMMON - Gnmi Get Leaf Value    ${mode_response}    ${mode_path}
        Should Be Equal    ${mode}    SUBBAND_MODE_BIDIRECTIONAL
    END
    ${leaf_response}=    IT COMMON - Gnmi Get And Return    /spectrum-allocation/frequency-exclusions[index=0]/start-hz
    ${leaf_value}=    IT COMMON - Gnmi Get Leaf Value    ${leaf_response}    /spectrum-allocation/frequency-exclusions[index=0]/start-hz
    Should Be Equal As Integers    ${leaf_value}    383000000
    ${leaf_response}=    IT COMMON - Gnmi Get And Return    /spectrum-allocation/frequency-exclusions[index=0]/end-hz
    ${leaf_value}=    IT COMMON - Gnmi Get Leaf Value    ${leaf_response}    /spectrum-allocation/frequency-exclusions[index=0]/end-hz
    Should Be Equal As Integers    ${leaf_value}    396000000
    ${leaf_response}=    IT COMMON - Gnmi Get And Return    /spectrum-allocation/frequency-exclusions[index=0]/ds-fe-type
    ${leaf_value}=    IT COMMON - Gnmi Get Leaf Value    ${leaf_response}    /spectrum-allocation/frequency-exclusions[index=0]/ds-fe-type
    Should Be Equal    ${leaf_value}    DS_FE_PASS_OTHER
    ${leaf_response}=    IT COMMON - Gnmi Get And Return    /spectrum-allocation/frequency-exclusions[index=0]/us-fe-type
    ${leaf_value}=    IT COMMON - Gnmi Get Leaf Value    ${leaf_response}    /spectrum-allocation/frequency-exclusions[index=0]/us-fe-type
    Should Be Equal    ${leaf_value}    US_FE_EXCLUDED

    # Step 6. Check the ampapp_data.json of the unit
    ${keys}=    IT COMMON - Run Linux Command And Return    jq -Mr keys[] /mnt/sc_nonvol/ampapp_data.json
    Log    ${keys}
    ${spectrum_keys}=    Evaluate    [key for key in $keys.splitlines() if 'spectrum' in key.lower()]    modules=builtins
    ${count}=    Get Length    ${spectrum_keys}
    Should Be True    ${count} > 0    msg=The ampapp_data.json holds no spectrum allocation: ${keys}
    FINALLY

    # Step 7. Put the allocation of the unit back
    ${restore}=    Create List
    ...    /spectrum-allocation/ds-begin-hz:::uint:::${value}[ds-begin-hz]
    ...    /spectrum-allocation/ds-end-hz:::uint:::${value}[ds-end-hz]
    ...    /spectrum-allocation/us-legacy-begin-hz:::uint:::${value}[us-legacy-begin-hz]
    ...    /spectrum-allocation/us-legacy-end-hz:::uint:::${value}[us-legacy-end-hz]
    ...    /spectrum-allocation/us-extended-begin-hz:::uint:::${value}[us-extended-begin-hz]
    ...    /spectrum-allocation/us-extended-end-hz:::uint:::${value}[us-extended-end-hz]
    ${before_subbands}=    Evaluate    $value.get('subband-modes', {})    modules=builtins
    ${before_sub_indexes}=    Evaluate    sorted($before_subbands.keys())    modules=builtins
    FOR    ${index}    IN    @{before_sub_indexes}
        ${sub}=    IT COMMON - Get Dict Field    ${before_subbands}    ${index}
        ${mode}=    IT COMMON - Get Dict Field    ${sub}    subband-mode
        ${item}=    Catenate    SEPARATOR=${EMPTY}    /spectrum-allocation/subband-modes[subband-index=${index}]/subband-mode:::string:::    ${mode}
        Append To List    ${restore}    ${item}
    END
    ${before_excl}=    Evaluate    $value.get('frequency-exclusions', {})    modules=builtins
    ${before_excl_indexes}=    Evaluate    sorted($before_excl.keys())    modules=builtins
    ${before_excl_count}=    Get Length    ${before_excl_indexes}
    ${deletes}=    Create List
    IF    ${before_excl_count} > 0
        FOR    ${index}    IN    @{before_excl_indexes}
            ${excl}=    IT COMMON - Get Dict Field    ${before_excl}    ${index}
            ${start}=    IT COMMON - Get Dict Field    ${excl}    start-hz
            ${end}=    IT COMMON - Get Dict Field    ${excl}    end-hz
            ${ds_type}=    IT COMMON - Get Dict Field    ${excl}    ds-fe-type
            ${us_type}=    IT COMMON - Get Dict Field    ${excl}    us-fe-type
            ${item}=    Catenate    SEPARATOR=${EMPTY}        /spectrum-allocation/frequency-exclusions[index=${index}]/start-hz:::uint:::    ${start}
            Append To List    ${restore}    ${item}
            ${item}=    Catenate    SEPARATOR=${EMPTY}        /spectrum-allocation/frequency-exclusions[index=${index}]/end-hz:::uint:::    ${end}
            Append To List    ${restore}    ${item}
            ${item}=    Catenate    SEPARATOR=${EMPTY}        /spectrum-allocation/frequency-exclusions[index=${index}]/ds-fe-type:::string:::    ${ds_type}
            Append To List    ${restore}    ${item}
            ${item}=    Catenate    SEPARATOR=${EMPTY}        /spectrum-allocation/frequency-exclusions[index=${index}]/us-fe-type:::string:::    ${us_type}
            Append To List    ${restore}    ${item}
        END
    ELSE
        Append To List    ${deletes}    /spectrum-allocation/frequency-exclusions[index=0]
    END
    ${restore_set}=    IT COMMON - Gnmi Set And Return    ${restore}    deletes=${deletes}
    Should Contain    ${restore_set}    UPDATE    msg=The spectrum allocation could not be put back: ${restore_set}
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

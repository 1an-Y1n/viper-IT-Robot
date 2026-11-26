*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Set the spectrum allocation over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Set the spectrum allocation to the Midsplit 1.2GHz with the frequency exclusions over gNMI (User Guide 9.4). The SET of the spectrum allocation is refused by this firmware, so the case pins the refusal and that the allocation of the unit did not change.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-041-1]GET and SET the spectrum allocation over gNMI
    [Documentation]
    ...              Step 1. GET /spectrum-allocation
    ...              Step 2. The answer has to hold the leaves of the allocation
    ...              Step 3. SET the allocation
    ...              Step 4. This firmware refuses the request, so the answer is the error text
    ...              Step 5. GET the allocation again and check that it did not change
    ...              Step 6. Check the ampapp_data.json of the unit
    [Tags]    GNMI    FILE    WRITE
    VAR    ${sc_log}    ${case_name}-1_set.log    scope=TEST
    VAR    @{leaves}    ds-begin-hz    ds-end-hz    us-legacy-begin-hz    us-legacy-end-hz    us-extended-begin-hz    us-extended-end-hz    subband-modes    frequency-exclusions
    VAR    @{updates}    /spectrum-allocation/ds-begin-hz:::uint:::108000000    /spectrum-allocation/ds-end-hz:::uint:::1218000000    /spectrum-allocation/us-legacy-begin-hz:::uint:::5000000    /spectrum-allocation/us-legacy-end-hz:::uint:::85000000    /spectrum-allocation/us-extended-begin-hz:::uint:::108000000    /spectrum-allocation/us-extended-end-hz:::uint:::684000000    /spectrum-allocation/subband-modes[subband-index=0]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL    /spectrum-allocation/subband-modes[subband-index=1]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL    /spectrum-allocation/subband-modes[subband-index=2]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL    /spectrum-allocation/frequency-exclusions[index=0]/start-hz:::uint:::383000000    /spectrum-allocation/frequency-exclusions[index=0]/end-hz:::uint:::396000000    /spectrum-allocation/frequency-exclusions[index=0]/ds-fe-type:::string:::DS_FE_PASS_OTHER    /spectrum-allocation/frequency-exclusions[index=0]/us-fe-type:::string:::US_FE_EXCLUDED
    ${response}=    IT COMMON - Gnmi Get And Return    /spectrum-allocation
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    /spectrum-allocation
    Log    ${value}
    IT COMMON - Gnmi Leaves Should Exist    ${value}    ${leaves}
    ${set}=    IT COMMON - Gnmi Set And Return    ${updates}
    Log    ${set}
    # This firmware refuses the request (IT_DUT_REFERENCE.md): the
    # error text is the only evidence of it, because gnmic still
    # exits with 0 when the server refuses a request.
    Should Contain    ${set}    internal set failed
    Should Contain    ${set}    Invalid input param
    ${after}=    IT COMMON - Gnmi Get And Return    /spectrum-allocation
    ${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    /spectrum-allocation
    Should Be Equal    ${after_value}    ${value}
    ${keys}=    IT COMMON - Run Dut Command And Return    jq -r keys[] /mnt/sc_nonvol/ampapp_data.json
    Log    ${keys}
    ${spectrum_keys}=    Evaluate    [key for key in $keys.splitlines() if 'spectrum' in key.lower()]    modules=builtins
    ${count}=    Get Length    ${spectrum_keys}
    Should Be True    ${count} > 0    msg=The ampapp_data.json holds no spectrum allocation: ${keys}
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

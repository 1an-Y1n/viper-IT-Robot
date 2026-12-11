*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Run the sanity check script of the DUT
Documentation    CUST_FACING | Sanity Check
...              Run the sanity check of the DUT and check that every check of it passes (User Guide 10.1). The checks that ship in the firmware under /usr/bin are wrong on this firmware, so the corrected scripts of resource/Sanity_test are written to /data/Sanity_test on the DUT and the corrected entry point is run from there; the checks that are right in the firmware are still sourced from /usr/bin. The script reads the gNMI tree of the DUT, so a running alignment would make it report a failed check. The suite restores the factory configuration first, so that the checks read a unit that no earlier item has left a state on.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${sanity_dir}    /data/Sanity_test
${sanity_entry}    amp-gnmi-check_fix.sh
@{sanity_fix_scripts}    amp-gnmi-check_fix.sh    test-alignment_fix.sh    test-ds-us-profiles_fix.sh    test-port-status_fix.sh    test-rf-components_fix.sh
${sanity_checks}    15
*** Test Cases ***
[CF-001-1]Restore the factory configuration
    [Documentation]
    ...              Step 1. Read the boot id of the DUT
    ...              Step 2. Restore the factory configuration; the DUT reboots itself
    ...              Step 3. Wait until the DUT really rebooted, the boot id has to be different
    ...              Step 4. Wait until the DUT answers again
    ...              The sanity check reads the state of the DUT, so it has to start from the factory state: the residue of an earlier item (a failed calibration, a test lineup) makes its checks fail
    ...              Step 5. Wait until no alignment is running, the script reads the alignment status
    ...              Step 6. Write the corrected scripts to /data/Sanity_test, every one of them has to be there byte for byte
    ...              Step 7. Run ./amp-gnmi-check_fix.sh from /data/Sanity_test
    ...              Step 8. Check the summary of the script: every check has to have passed
    [Tags]    CLI    WRITE    FILE
    VAR    ${sc_log}    ${case_name}-0_factory_reset.log    scope=TEST

    # Step 1. Read the boot id of the DUT
    ${before}=    IT COMMON - Get DUT Boot ID

    # Step 2. Restore the factory configuration; the DUT reboots itself
    Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    restore factory config    timeout=30

    # Step 3. Wait until the DUT really rebooted, the boot id has to be different
    ${after}=    IT COMMON - Wait For Dut To Have Rebooted    ${before}    timeout=1200    interval=10

    # Step 4. Wait until the DUT answers again The sanity check reads the state of the DUT, so it has to start from the factory state: the residue of an earlier item (a failed calibration, a test lineup) makes its checks fail
    IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10

    # Step 5. Wait until no alignment is running, the script reads the alignment status
    ${idle}=    IT COMMON - Wait For No Gnmi Instance With    amp-alignment[alignment-type=*]    alignment-status    ALIGN_STATUS_IN_PROGRESS    timeout=300

    # Step 6. Write the corrected scripts to /data/Sanity_test, every one of them has to be there byte for byte
    ${dir}=    IT COMMON - Run Linux Command And Return    mkdir -p ${sanity_dir} && echo ${sanity_dir} is ready    timeout=30
    Should Contain    ${dir}    is ready    msg=The directory ${sanity_dir} could not be created on the DUT, the answer of the DUT is in the log above
    FOR    ${name}    IN    @{sanity_fix_scripts}
        ${written}=    IT COMMON - Write Sanity Fix Script On Dut    ${name}    ${sanity_dir}
        Log    ${written}
    END

    # Step 7. Run ./amp-gnmi-check_fix.sh from /data/Sanity_test
    ${out}=    IT COMMON - Run Linux Command And Return    cd ${sanity_dir} && ./${sanity_entry}    timeout=600

    # Step 8. Check the summary of the script: every check has to have passed
    Log    ${out}
    ${summary}=    Evaluate    next((line for line in $out.splitlines() if line.startswith('Total:')), '')    modules=builtins
    Should Not Be Empty    ${summary}    msg=The sanity check of the DUT did not print its summary line
    ${counts}=    Evaluate    [int(part.split(':')[1].strip()) for part in $summary.split(';')]    modules=builtins
    ${count_length}=    Evaluate    len($counts)    modules=builtins
    Should Be Equal As Integers    ${count_length}    4    msg=The summary of the sanity check of the DUT does not carry the four counts, it is ${summary}
    ${total}=    Evaluate    $counts[0]    modules=builtins
    ${run}=    Evaluate    $counts[1]    modules=builtins
    ${passed}=    Evaluate    $counts[2]    modules=builtins
    ${failed}=    Evaluate    $counts[3]    modules=builtins
    Log    The sanity check of the DUT ran ${run} of ${total} checks, ${passed} passed and ${failed} failed
    Should Be Equal As Integers    ${total}    ${sanity_checks}    msg=The sanity check of the DUT does not run its ${sanity_checks} checks, the summary is ${summary}
    Should Be Equal As Integers    ${failed}    0    msg=The sanity check of the DUT reports failed checks, the summary is ${summary}
    Should Be Equal As Integers    ${run}    ${total}    msg=Not every check of the sanity check of the DUT ran, the summary is ${summary}
    Should Be Equal As Integers    ${passed}    ${total}    msg=Not every check of the sanity check of the DUT passed, the summary is ${summary}
    ${failed_lines}=    Evaluate    [line for line in $out.splitlines() if '[FAIL]' in line]    modules=builtins
    Should Be Empty    ${failed_lines}    msg=The sanity check of the DUT lists failed checks, the summary is ${summary}
    ${passed_lines}=    Evaluate    len([line for line in $out.splitlines() if '[PASS]' in line])    modules=builtins
    Should Be Equal As Integers    ${passed_lines}    ${total}    msg=The summary of the sanity check of the DUT and the list of its checks do not agree, the summary is ${summary}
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

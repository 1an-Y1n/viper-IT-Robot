*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Check the factory files, the non-volatile files and the EC PNM statistics
Documentation    CUST_FACING | System & Basic Configuration
...              Verify that the mandatory factory and non-volatile files exist and that the Broadcom EC PNM statistics can be collected (User Guide 2.1, 2.2, 10.1).
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-006-1]Check the factory files
    [Documentation]
    ...              Step 1. Check the mandatory factory files of the 1.2G band
    ...              Step 2. Check the factory files of the 1.8G band, they are optional
    ...              Step 3. The files of the 1.8G band have to be there when the unit holds an 1.8G s2p file
    [Tags]    FILE
    VAR    ${sc_log}    ${case_name}-1_factory_files.log    scope=TEST
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_factory/MainBID.json    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_factory/MainBID.json of the DUT is empty
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_factory/AmpMFGID.json    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_factory/AmpMFGID.json of the DUT is empty
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_factory/SP_DTS_OUT_1p2G_Mode.DAT    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_factory/SP_DTS_OUT_1p2G_Mode.DAT of the DUT is empty
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p2G_Mode.txt    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p2G_Mode.txt of the DUT is empty
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p2G_Mode_Temp.txt    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p2G_Mode_Temp.txt of the DUT is empty
    ${s2p}=    IT COMMON - Run Linux Command And Return    ls -1 /mnt/sc_nonvol/s2p_files    timeout=30
    ${has_1p8g}=    Evaluate    ('1p8G' in $s2p) or ('1.8G' in $s2p)    modules=builtins
    Log    The s2p files of the DUT are in the log above, the unit supports the 1.8G band: ${has_1p8g}
    IF    $has_1p8g
        ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_factory/SP_DTS_OUT_1p8G_Mode.DAT    timeout=60
        Should Be True    int($size) > 0    msg=The file /mnt/sc_factory/SP_DTS_OUT_1p8G_Mode.DAT of the DUT is empty
        ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p8G_Mode.txt    timeout=60
        Should Be True    int($size) > 0    msg=The file /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p8G_Mode.txt of the DUT is empty
        ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p8G_Mode_Temp.txt    timeout=60
        Should Be True    int($size) > 0    msg=The file /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p8G_Mode_Temp.txt of the DUT is empty
    ELSE
        Log    The unit has no 1.8G s2p file, so the factory files of the 1.8G band are optional on this model
    END

[CF-006-2]Check the non-volatile files
    [Documentation]
    ...              Step 1. Check the configuration files of the non-volatile directory
    ...              Step 2. Check the directory of the s2p files
    [Tags]    FILE
    VAR    ${sc_log}    ${case_name}-2_nonvol_files.log    scope=TEST
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/ampapp_data.json    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_nonvol/ampapp_data.json of the DUT is empty
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/rfboard_data.json    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_nonvol/rfboard_data.json of the DUT is empty
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/rfboard_data.json.default    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_nonvol/rfboard_data.json.default of the DUT is empty
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/sc_amp_cfg.json    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_nonvol/sc_amp_cfg.json of the DUT is empty
    ${out}=    IT COMMON - Run Linux Command And Return    ls -l /mnt/sc_nonvol/s2p_files    timeout=30
    Log    ${out}
    Should Not Contain    ${out}    No such file    msg=The non-volatile directory of the DUT holds no s2p_files
    ${entries}=    Evaluate    [line for line in $out.splitlines() if line.strip() and not line.startswith('total')]    modules=builtins
    Should Not Be Empty    ${entries}    msg=The directory of the s2p files of the DUT is empty

[CF-006-3]Collect the EC PNM statistics
    [Documentation]
    ...              Step 1. Run the EC PNM statistics command through the Broadcom CLI wrapper
    ...              Step 2. The command has to complete
    [Tags]    CLI
    VAR    ${sc_log}    ${case_name}-3_ec_pnm.log    scope=TEST
    ${out}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -c '/ec_pnm_stats 6 0' -s /tmp/brcmhal.sock -t 2000    timeout=60
    Log    ${out}
    ${success}=    Evaluate    [line for line in $out.splitlines() if line.strip() == 'SUCCESS']    modules=builtins
    Should Not Be Empty    ${success}    msg=The EC PNM statistics command of the DUT did not report SUCCESS, its answer is in the log above

[CF-006-4]Check the result file of the EC PNM statistics
    [Documentation]
    ...              Step 1. Note the time of a marker file on the DUT
    ...              Step 2. Run the EC PNM statistics command again
    ...              Step 3. The command has to leave a result file behind
    [Tags]    FILE
    VAR    ${sc_log}    ${case_name}-4_ec_pnm_file.log    scope=TEST
    ${marker}=    IT COMMON - Run Linux Command And Return    touch /tmp/cf007_marker    timeout=30
    ${out}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -c '/ec_pnm_stats 6 0' -s /tmp/brcmhal.sock -t 2000    timeout=60
    Log    ${out}
    ${files}=    IT COMMON - Run Linux Command And Return    find /tmp /root /var/tmp -type f -newer /tmp/cf007_marker 2>/dev/null    timeout=60
    ${new}=    Evaluate    [line for line in $files.splitlines() if line.strip() and 'cf007_marker' not in line]    modules=builtins
    Log    The files that the EC PNM statistics command wrote: ${new}
    Should Not Be Empty    ${new}    msg=The EC PNM statistics command of the DUT wrote no file under /tmp, /root or /var/tmp
    ${clean}=    IT COMMON - Run Linux Command And Return    rm -f /tmp/cf007_marker    timeout=30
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

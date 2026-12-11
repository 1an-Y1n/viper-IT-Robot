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
    ...              Step 4. Check the configuration files of the non-volatile directory
    ...              Step 5. Check the directory of the s2p files
    ...              Step 6. Run the EC PNM statistics command through the Broadcom CLI wrapper
    ...              Step 7. The command has to complete
    ...              Step 8. Run the EC PNM statistics command
    ...              Step 9. brcmhal writes the result file ec_pnm_stats_output_sb0_type6.dat.hex into /tmp (subband 0, type 6)
    ...              Step 10. The file has to be there and hold the hex numbers of the statistics
    [Tags]    FILE    CLI
    VAR    ${sc_log}    ${case_name}-1_factory_files.log    scope=TEST

    # Step 1. Check the mandatory factory files of the 1.2G band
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

    # Step 2. Check the factory files of the 1.8G band, they are optional
    ${s2p}=    IT COMMON - Run Linux Command And Return    ls -1 /mnt/sc_nonvol/s2p_files    timeout=30
    ${has_1p8g}=    Evaluate    ('1p8G' in $s2p) or ('1.8G' in $s2p)    modules=builtins
    Log    The s2p files of the DUT are in the log above, the unit supports the 1.8G band: ${has_1p8g}

    # Step 3. The files of the 1.8G band have to be there when the unit holds an 1.8G s2p file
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

    # Step 4. Check the configuration files of the non-volatile directory
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/ampapp_data.json    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_nonvol/ampapp_data.json of the DUT is empty
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/rfboard_data.json    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_nonvol/rfboard_data.json of the DUT is empty
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/rfboard_data.json.default    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_nonvol/rfboard_data.json.default of the DUT is empty
    ${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/sc_amp_cfg.json    timeout=60
    Should Be True    int($size) > 0    msg=The file /mnt/sc_nonvol/sc_amp_cfg.json of the DUT is empty

    # Step 5. Check the directory of the s2p files
    ${out}=    IT COMMON - Run Linux Command And Return    ls -l /mnt/sc_nonvol/s2p_files    timeout=30
    Log    ${out}
    Should Not Contain    ${out}    No such file    msg=The non-volatile directory of the DUT holds no s2p_files
    ${entries}=    Evaluate    [line for line in $out.splitlines() if line.strip() and not line.startswith('total')]    modules=builtins
    Should Not Be Empty    ${entries}    msg=The directory of the s2p files of the DUT is empty

    # Step 6. Run the EC PNM statistics command through the Broadcom CLI wrapper
    ${out}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -c '/ec_pnm_stats 6 0' -s /tmp/brcmhal.sock -t 2000    timeout=60
    Log    ${out}

    # Step 7. The command has to complete
    ${success}=    Evaluate    [line for line in $out.splitlines() if line.strip() == 'SUCCESS']    modules=builtins
    Should Not Be Empty    ${success}    msg=The EC PNM statistics command of the DUT did not report SUCCESS, its answer is in the log above

    # Step 8. Run the EC PNM statistics command
    ${out}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -c '/ec_pnm_stats 6 0' -s /tmp/brcmhal.sock -t 2000    timeout=60
    Log    ${out}

    # Step 9. brcmhal writes the result file ec_pnm_stats_output_sb0_type6.dat.hex into /tmp (subband 0, type 6)
    ${size}=    IT COMMON - Wait For File On Dut    /tmp/ec_pnm_stats_output_sb0_type6.dat.hex    timeout=30

    # Step 10. The file has to be there and hold the hex numbers of the statistics
    Should Be True    int($size) > 0    msg=The EC PNM statistics command of the DUT left no result file /tmp/ec_pnm_stats_output_sb0_type6.dat.hex
    ${result}=    IT COMMON - Run Linux Command And Return    cat /tmp/ec_pnm_stats_output_sb0_type6.dat.hex    timeout=30
    ${lines}=    Evaluate    $result.splitlines()    modules=builtins
    Should Be Equal    ${lines[0]}    StatType:6    msg=The result file of the EC PNM statistics does not name the requested statistic: ${lines[0]}
    ${bad}=    Evaluate    [ln for ln in $lines[1:] if ln and not ln.startswith(('StatType:', 'NumBins:', 'StartFreq:')) and (not ln.startswith('0x') or any(c not in '0123456789abcdefABCDEF' for c in ln[2:]))]    modules=builtins
    Should Be Empty    ${bad}    msg=The result file of the EC PNM statistics holds lines that are not hex numbers: ${bad[:3]}
    Log    The EC PNM statistics of type 6 / subband 0 wrote the result file /tmp/ec_pnm_stats_output_sb0_type6.dat.hex (${size} bytes, $len($lines) lines)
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

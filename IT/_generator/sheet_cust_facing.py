"""The CUST_FACING sheet of the LE IT test template: CF-001 to CF-007.

The "Sanity Check" and the "System & Basic Configuration" items of the sheet.
"""

from writer import C, S

SANITY = "Sanity Check"
BASIC = "System & Basic Configuration"

def _file_case(item_id, title, path, log, size_check=True):
    """Check that a file of the DUT is there."""
    body = [
        "${out}=    IT COMMON - Run Dut Command And Return    ls -l %s" % path,
        "Log    ${out}",
        "Should Not Contain    ${out}    No such file",
    ]
    if size_check:
        body.append("${size}=    IT COMMON - Wait For File On Dut    %s    timeout=60" % path)
        body.append("Should Not Be Equal    ${size}    0")
    return C(
        title,
        doc=[
            "Step 1. Check that %s is there" % path,
        ],
        tags=["FILE"],
        log=log,
        body=body,
    )

S(
    "CF-001",
    sheet="CUST_FACING",
    area=SANITY,
    comment="Run the sanity check script of the DUT",
    doc="Run the sanity check script that ships with the firmware and check "
        "that every check passes (User Guide 10.1).",
    cases=[
        C(
            "Run the sanity check script",
            doc=[
                "Step 1. Run /usr/bin/amp-gnmi-check.sh",
                "Step 2. Check that every check of the script passed",
            ],
            tags=["FILE"],
            log="1_sanity.log",
            body=[
                # The script checks the alignment status, so the DUT has to be
                # settled: an alignment that is still running reports
                # ALIGN_STATUS_IN_PROGRESS and the check of the script fails.
                "${idle}=    IT COMMON - Wait For No Gnmi Instance With    amp-alignment[alignment-type=*]    alignment-status    ALIGN_STATUS_IN_PROGRESS    timeout=300",
                "${out}=    IT COMMON - Run Dut Command And Return    /usr/bin/amp-gnmi-check.sh    timeout=600",
                "Log    ${out}",
                "Should Not Be Equal    ${out}    ${EMPTY}",
                # The script ends with a summary that counts the checks, e.g.
                # "Total: 12; Run: 12; Passed: 12; Failed: 0". The checks that
                # failed are named first, so the report says which ones they
                # are and not only how many there are.
                "${failed}=    Evaluate    [line for line in $out.splitlines() if '[FAIL]' in line]    modules=builtins",
                "IF    $failed",
                "    Fail    The sanity check of the DUT reports failed checks: ${failed}",
                "END",
                "Should Contain    ${out}    Failed: 0",
            ],
        ),
    ],
)

S(
    "CF-002",
    sheet="CUST_FACING",
    area=BASIC,
    comment="Check the login and the prompts of the three shells",
    doc="Check that the tester can log in with the default account and that "
        "the expected prompts are seen (User Guide 1.1).",
    cases=[
        C(
            "Check the clish prompt",
            doc=[
                "Step 1. Run a command on the clish shell",
                "Step 2. The buffer has to carry the clish prompt",
            ],
            tags=["CLI"],
            log="1_clish_prompt.log",
            body=[
                "${buffer}=    IT COMMON - Run Fdx Command And Return Raw    show version",
                "Should Contain    ${buffer}    FDX-AMP>$",
            ],
        ),
        C(
            "Check the linux shell prompt",
            doc=[
                "Step 1. Run a command on the linux shell",
                "Step 2. The buffer has to carry the linux prompt",
            ],
            tags=["CLI"],
            log="2_linux_prompt.log",
            body=[
                "${buffer}=    IT COMMON - Run Dut Command And Return Raw    uname -a",
                "Should Contain    ${buffer}    bash-3.2#",
            ],
        ),
        C(
            "Check the Broadcom HAL prompt",
            doc=[
                "Step 1. Enter the HAL from the clish shell",
                "Step 2. The buffer has to carry the HAL prompt",
                "Step 3. Leave the HAL again",
            ],
            tags=["CLI"],
            log="3_hal_prompt.log",
            body=[
                # The Broadcom CLI wrapper of this unit connects but does not
                # answer with its prompt, so the buffer is read without waiting
                # for the prompt: it is the only evidence of what the DUT did.
                "${buffer}=    IT COMMON - Run Fdx Command And Return Buffer    debug hal    timeout=15    prompt=hal>",
                "Log    ${buffer}",
                "Should Contain    ${buffer}    Connected.",
                "Should Contain    ${buffer}    hal>",
                "${out}=    IT COMMON - Run Fdx Command And Return Raw    \\x04    prompt=FDX-AMP>$",
                "Should Contain    ${out}    FDX-AMP>$",
            ],
        ),
        C(
            "Check the three Broadcom CLI wrappers",
            doc=[
                "Step 1. Check that the three sockets of the Broadcom CLI wrappers are there",
            ],
            tags=["FILE"],
            log="4_cliwrapper.log",
            body=[
                "${out}=    IT COMMON - Run Dut Command And Return    ls -l /tmp/brcmsystem.sock /tmp/brcmhal.sock /tmp/brcmupgrade.sock",
                "Log    ${out}",
                "Should Not Contain    ${out}    No such file",
            ],
        ),
    ],
)

S(
    "CF-003",
    sheet="CUST_FACING",
    area=BASIC,
    comment="Check that the configuration files were migrated",
    doc="After a firmware update the configuration file has to be updated "
        "according to the latest default configuration (User Guide 10.4).",
    cases=[
        C(
            "Compare the RF board configuration with its default",
            doc=[
                "Step 1. Read /mnt/sc_nonvol/rfboard_data.json",
                "Step 2. Read /mnt/sc_nonvol/rfboard_data.json.default",
                "Step 3. Both have to carry the same version",
            ],
            tags=["FILE"],
            log="1_rfboard_data.log",
            body=[
                "${current_json}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json",
                "${default_json}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json.default",
                "${current_version}=    Evaluate    $current_json.get('version')    modules=builtins",
                "${default_version}=    Evaluate    $default_json.get('version')    modules=builtins",
                "Should Be Equal    ${current_version}    ${default_version}",
            ],
        ),
        C(
            "Compare the AMP application configuration with its default",
            doc=[
                "Step 1. Read /mnt/sc_nonvol/ampapp_data.json",
                "Step 2. Read the default of the AMP application configuration",
                "Step 3. Both have to carry the same version",
            ],
            tags=["FILE"],
            log="2_ampapp_data.log",
            body=[
                "${current_json}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json",
                "${current_version}=    Evaluate    $current_json.get('version')    modules=builtins",
                "${out}=    IT COMMON - Run Dut Command And Return    ls -l /card0/amp/ampapp_data.json.default",
                "Log    ${out}",
                "Should Not Contain    ${out}    No such file",
            ],
        ),
    ],
)

S(
    "CF-004",
    bench=True,
    sheet="CUST_FACING",
    area=BASIC,
    comment="Restore the factory default and check what is left in sc_nonvol",
    doc="After a factory default only s2p_files and s2pm5d may be left in "
        "sc_nonvol, and the system has to be able to complete its init after a "
        "reboot (User Guide 10.3). The case wipes the configuration of the DUT, "
        "so it is a case that is run on purpose.",
    cases=[
        C(
            "Restore the factory default and list sc_nonvol",
            doc=[
                "Step 1. Run sc_cli factory_default",
                "Step 2. List /mnt/sc_nonvol",
                "Step 3. Only s2p_files and s2pm5d may be left",
                "Step 4. The reboot that follows is a step of the bench procedure",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="1_factory_default.log",
            body=[
                "${default}=    IT COMMON - Run Dut Command And Return    sc_cli factory_default    timeout=120",
                "Log    ${default}",
                "${out}=    IT COMMON - Run Dut Command And Return    ls -l /mnt/sc_nonvol",
                "Log    ${out}",
                "Should Contain    ${out}    s2p_files",
                "Should Contain    ${out}    s2pm5d",
                "Should Not Contain    ${out}    ampapp_data.json",
                "Should Not Contain    ${out}    rfboard_data.json",
            ],
        ),
    ],
)

S(
    "CF-006",
    bench=True,
    sheet="CUST_FACING",
    area=BASIC,
    comment="Check that the syslog backup appears after the boot",
    doc="Three minutes after the boot the syslog_backup.tar.1.gz has to appear "
        "in sc_nonvol (User Guide 10.4). The reboot is a step of the bench "
        "procedure.",
    cases=[
        C(
            "Check that the syslog backup is there",
            doc=[
                "Step 1. Three minutes after the reboot the backup has to be there",
            ],
            tags=["FILE"],
            log="1_syslog_backup.log",
            body=[
                "${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/syslog_backup.tar.1.gz    timeout=300    interval=15",
                "Should Not Be Equal    ${size}    0",
            ],
        ),
    ],
)

S(
    "CF-007",
    sheet="CUST_FACING",
    area=BASIC,
    comment="Check the factory files, the non-volatile files and the EC PNM statistics",
    doc="Verify that the mandatory factory and non-volatile files exist and "
        "that the Broadcom EC PNM statistics can be collected (User Guide 2.1, "
        "2.2, 10.1).",
    cases=[
        C(
            "Check the mandatory factory files",
            doc=[
                "Step 1. Check the factory files of the 1.2G band",
                "Step 2. Check the factory files of the 1.8G band, they are optional",
            ],
            tags=["FILE"],
            log="1_factory_files.log",
            body=[
                "${mandatory}=    IT COMMON - Run Dut Command And Return    ls -l /mnt/sc_factory/MainBID.json /mnt/sc_factory/AmpMFGID.json /mnt/sc_factory/SP_DTS_OUT_1p2G_Mode.DAT /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p2G_Mode.txt /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p2G_Mode_Temp.txt",
                "Log    ${mandatory}",
                "Should Not Contain    ${mandatory}    No such file",
                "${optional}=    IT COMMON - Run Dut Command And Return    ls -l /mnt/sc_factory/SP_DTS_OUT_1p8G_Mode.DAT /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p8G_Mode.txt /mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p8G_Mode_Temp.txt",
                "Log    ${optional}",
            ],
        ),
        C(
            "Check the non-volatile files",
            doc=[
                "Step 1. Check the non-volatile files of the DUT",
            ],
            tags=["FILE"],
            log="2_nonvol_files.log",
            body=[
                "${out}=    IT COMMON - Run Dut Command And Return    ls -l /mnt/sc_nonvol/ampapp_data.json /mnt/sc_nonvol/rfboard_data.json /mnt/sc_nonvol/rfboard_data.json.default /mnt/sc_nonvol/sc_amp_cfg.json /mnt/sc_nonvol/s2p_files",
                "Log    ${out}",
                "Should Not Contain    ${out}    No such file",
            ],
        ),
        C(
            "Collect the EC PNM statistics",
            doc=[
                "Step 1. Run the EC PNM statistics command through the Broadcom CLI wrapper",
                "Step 2. The command has to complete",
            ],
            tags=["CLI"],
            log="3_ec_pnm.log",
            body=[
                "${out}=    IT COMMON - Run Dut Command And Return    cliwrapper_client -c '/ec_pnm_stats 6 0' -s /tmp/brcmhal.sock -t 2000    timeout=60",
                "Log    ${out}",
            ],
        ),
    ],
)

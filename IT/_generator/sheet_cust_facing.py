"""The CUST_FACING sheet of the LE IT template: CF-001 to CF-006.

The "Sanity Check" and the "System & Basic Configuration" items of the sheet.

The three sources of truth for the assertions of this module are the template
(the row of the sheet), the User Guide (the chapter that the row names) and
IT_DUT_REFERENCE.md (what the DUT really answers, read off the bench).  Where
the guide and the DUT disagree, the difference is written down in the suite
instead of being worked around silently.
"""

from writer import C, S

SANITY = "Sanity Check"
BASIC = "System & Basic Configuration"

# The factory data of the RF board (User Guide 2.1).  The files of the 1.2G
# band are mandatory, the ones of the 1.8G band are optional.
FACTORY_1P2G = [
    "/mnt/sc_factory/MainBID.json",
    "/mnt/sc_factory/AmpMFGID.json",
    "/mnt/sc_factory/SP_DTS_OUT_1p2G_Mode.DAT",
    "/mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p2G_Mode.txt",
    "/mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p2G_Mode_Temp.txt",
]
FACTORY_1P8G = [
    "/mnt/sc_factory/SP_DTS_OUT_1p8G_Mode.DAT",
    "/mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p8G_Mode.txt",
    "/mnt/sc_factory/SF_WBFFT_ADC_DP0_Factory_1p8G_Mode_Temp.txt",
]
# The configuration files of the non-volatile directory (User Guide 2.2).
NONVOL_FILES = [
    "/mnt/sc_nonvol/ampapp_data.json",
    "/mnt/sc_nonvol/rfboard_data.json",
    "/mnt/sc_nonvol/rfboard_data.json.default",
    "/mnt/sc_nonvol/sc_amp_cfg.json",
]
# The three Broadcom CLI wrappers of the DUT (User Guide 1.2.1) and the
# prompt that each of them prints.
WRAPPERS = [
    ("brcmsystem", "/tmp/brcmsystem.sock", "brcmsystem>"),
    ("brcmhal", "/tmp/brcmhal.sock", "hal>"),
    ("brcmupgrade", "/tmp/brcmupgrade.sock", "brcmupgrade>"),
]

# The sanity check of the DUT (CF-001). The checks that ship in the firmware
# under /usr/bin pin leaf counts that the gNMI tree of this firmware does not
# have (CF_FAILURE_DETAILS.md: north-port-monitor-status 5 leaves, the DUT has
# 7; rf-components 14, the DUT has 16), so the corrected scripts are part of
# the robot (resource/Sanity_test) and are written to this directory of the DUT
# before the check runs.
SANITY_DIR = "/data/Sanity_test"
SANITY_ENTRY = "amp-gnmi-check_fix.sh"
# The corrected scripts of resource/Sanity_test. The entry point sources the
# four corrected check files from SANITY_DIR and the checks that are right in
# the firmware (EC measurement, identification, spectrum, upgrade) from
# /usr/bin.
SANITY_FIX_SCRIPTS = [
    "amp-gnmi-check_fix.sh",
    "test-alignment_fix.sh",
    "test-ds-us-profiles_fix.sh",
    "test-port-status_fix.sh",
    "test-rf-components_fix.sh",
]
# How many checks the sanity check runs: 15, in the recording of the template
# and in every run on the bench. The number is pinned so that a check file
# that is not there (the entry point sources eight files) cannot pass the suite
# by running fewer checks.
SANITY_CHECKS = 15


def _file_is_there(path, timeout=60):
    """The body that checks that one file of the DUT is there and not empty.

    The size comes back from the keyword as a string, so it is compared as a
    number: "0" and 0 are two different values for Should Not Be Equal, so a
    comparison of the string against the number 0 would never fail.
    """
    return [
        "${size}=    IT COMMON - Wait For File On Dut    %s    timeout=%d" % (path, timeout),
        "Should Be True    int($size) > 0"
        "    msg=The file %s of the DUT is empty" % path,
    ]


def _version_of(name, path):
    """The body that reads the version out of a configuration file.

    The version of the configuration is not a field of the top level, it sits
    in the "header" of the file (measured: "header": {"hal_version": ...,
    "version": 9}).  A file that carries it somewhere else is reported, so the
    reader sees what the DUT answered.
    """
    return [
        "${%s_version}=    Evaluate"
        "    $%s['header']['version'] if 'version' in $%s.get('header', {})"
        " else $%s.get('version')    modules=builtins" % (name, name, name, name),
        "Should Be True    $%s_version is not None"
        "    msg=%s carries no version" % (name, path),
    ]


def _factory_reset_case():
    """Restore the factory configuration; the DUT reboots itself.

    `restore factory config` (User Guide 10.3) swaps the configuration for the
    factory data and restarts the DUT on its own: the SSH session goes down
    shortly after the command and the unit answers again after about five
    minutes. The answer of the command may be lost on the way out, so it is
    sent without judging it, and the wait proves the reboot by the boot id of
    the running system. The same case opens CF-037.
    """
    return C(
        "Restore the factory configuration",
        doc=[
            "Step 1. Read the boot id of the DUT",
            "Step 2. Restore the factory configuration; the DUT reboots itself",
            "Step 3. Wait until the DUT really rebooted, the boot id has to be different",
            "Step 4. Wait until the DUT answers again",
            "The sanity check reads the state of the DUT, so it has to start from the factory state: the residue of an earlier item (a failed calibration, a test lineup) makes its checks fail",
        ],
        tags=["CLI", "WRITE"],
        log="0_factory_reset.log",
        body=[
            "${before}=    IT COMMON - Get DUT Boot ID",
            "Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    restore factory config    timeout=30",
            "${after}=    IT COMMON - Wait For Dut To Have Rebooted    ${before}    timeout=1200    interval=10",
            "IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10",
        ],
    )


S(
    "CF-001",
    sheet="CUST_FACING",
    area=SANITY,
    comment="Run the sanity check script of the DUT",
    doc="Run the sanity check of the DUT and check that every check of it passes "
        "(User Guide 10.1). The checks that ship in the firmware under /usr/bin "
        "are wrong on this firmware, so the corrected scripts of "
        "resource/Sanity_test are written to /data/Sanity_test on the DUT and "
        "the corrected entry point is run from there; the checks that are right "
        "in the firmware are still sourced from /usr/bin. The script reads the "
        "gNMI tree of the DUT, so a running alignment would make it report a "
        "failed check. The suite restores the factory configuration first, so "
        "that the checks read a unit that no earlier item has left a state on.",
    vars=[
        ("sanity_dir", SANITY_DIR),
        ("sanity_entry", SANITY_ENTRY),
        ("sanity_fix_scripts", SANITY_FIX_SCRIPTS),
        ("sanity_checks", SANITY_CHECKS),
    ],
    cases=[
        _factory_reset_case(),
        C(
            "Run the sanity check script",
            doc=[
                "Step 1. Wait until no alignment is running, the script reads the alignment status",
                "Step 2. Write the corrected scripts to /data/Sanity_test, every one of them has to be there byte for byte",
                "Step 3. Run ./amp-gnmi-check_fix.sh from /data/Sanity_test",
                "Step 4. Check the summary of the script: every check has to have passed",
            ],
            tags=["FILE", "WRITE"],
            log="1_sanity.log",
            body=[
                # The script checks the alignment status, so the DUT has to be
                # settled: an alignment that is still running reports
                # ALIGN_STATUS_IN_PROGRESS and the check of the script fails.
                "${idle}=    IT COMMON - Wait For No Gnmi Instance With    amp-alignment[alignment-type=*]    alignment-status    ALIGN_STATUS_IN_PROGRESS    timeout=300",
                # The corrected scripts are written to the DUT, so the directory
                # is created first. The keyword that writes a file reads it
                # back: it only returns when the file on the DUT is the file of
                # the robot, byte for byte.
                "${dir}=    IT COMMON - Run Linux Command And Return"
                "    mkdir -p ${sanity_dir} && echo ${sanity_dir} is ready    timeout=30",
                "Should Contain    ${dir}    is ready"
                "    msg=The directory ${sanity_dir} could not be created on the DUT,"
                " the answer of the DUT is in the log above",
                "FOR    ${name}    IN    @{sanity_fix_scripts}",
                "    ${written}=    IT COMMON - Write Sanity Fix Script On Dut"
                "    ${name}    ${sanity_dir}",
                "    Log    ${written}",
                "END",
                # The script runs 15 checks and it took 234 s on the unit of
                # the template (124 s on the bench), so the command is given ten
                # minutes. It is run the way it is run by hand: from its own
                # directory, as ./amp-gnmi-check_fix.sh.
                "${out}=    IT COMMON - Run Linux Command And Return"
                "    cd ${sanity_dir} && ./${sanity_entry}    timeout=600",
                "Log    ${out}",
                # The summary of the script reads
                # "Total: 15; Run: 15; Passed: 15; Failed: 0" and every check
                # is listed on a line of its own, "[PASS] - <name>" or
                # "[FAIL] - <name>".  The counts are read out of the summary
                # and compared as numbers, so the assertion pins the values
                # and not the presence of a word.
                "${summary}=    Evaluate"
                "    next((line for line in $out.splitlines() if line.startswith('Total:')), '')"
                "    modules=builtins",
                "Should Not Be Empty    ${summary}"
                "    msg=The sanity check of the DUT did not print its summary line",
                "${counts}=    Evaluate"
                "    [int(part.split(':')[1].strip()) for part in $summary.split(';')]"
                "    modules=builtins",
                "${count_length}=    Evaluate    len($counts)    modules=builtins",
                "Should Be Equal As Integers    ${count_length}    4"
                "    msg=The summary of the sanity check of the DUT does not carry the four counts, it is ${summary}",
                "${total}=    Evaluate    $counts[0]    modules=builtins",
                "${run}=    Evaluate    $counts[1]    modules=builtins",
                "${passed}=    Evaluate    $counts[2]    modules=builtins",
                "${failed}=    Evaluate    $counts[3]    modules=builtins",
                "Log    The sanity check of the DUT ran ${run} of ${total} checks, ${passed} passed and ${failed} failed",
                # The entry point sources eight files, five of them from the
                # firmware. A file that is not there takes its checks out of
                # the suite of the script without a word, so the number of the
                # checks is pinned as well.
                "Should Be Equal As Integers    ${total}    ${sanity_checks}"
                "    msg=The sanity check of the DUT does not run its ${sanity_checks} checks, the summary is ${summary}",
                "Should Be Equal As Integers    ${failed}    0"
                "    msg=The sanity check of the DUT reports failed checks, the summary is ${summary}",
                "Should Be Equal As Integers    ${run}    ${total}"
                "    msg=Not every check of the sanity check of the DUT ran, the summary is ${summary}",
                "Should Be Equal As Integers    ${passed}    ${total}"
                "    msg=Not every check of the sanity check of the DUT passed, the summary is ${summary}",
                # The lines of the single checks have to agree with the summary,
                # so a summary that counts a check as passed while the check
                # itself is listed as failed does not pass the case.
                "${failed_lines}=    Evaluate"
                "    [line for line in $out.splitlines() if '[FAIL]' in line]"
                "    modules=builtins",
                "Should Be Empty    ${failed_lines}"
                "    msg=The sanity check of the DUT lists failed checks, the summary is ${summary}",
                "${passed_lines}=    Evaluate"
                "    len([line for line in $out.splitlines() if '[PASS]' in line])"
                "    modules=builtins",
                "Should Be Equal As Integers    ${passed_lines}    ${total}"
                "    msg=The summary of the sanity check of the DUT and the list of its checks do not agree, the summary is ${summary}",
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
        "the expected prompts are seen (User Guide 1.1). The MAC address in "
        "front of the clish prompt is the one of the DUT, so the prompt is "
        "checked by its end.",
    cases=[
        C(
            "Log in with the default account and check the clish prompt",
            doc=[
                "Step 1. The suite logs in with the default account of the template, the login itself is done by the suite setup",
                "Step 2. Run a command on the clish shell",
                "Step 3. The prompt of the clish shell has to be the one of the template",
            ],
            tags=["CLI"],
            log="1_clish_prompt.log",
            body=[
                # The suite setup opens the SSH session with the account of
                # ${SSH_DUT_IT}, so the account is checked here and the login
                # itself is proven by the session that is open.
                "${account}=    Evaluate    $SSH_DUT_IT['username']    modules=builtins",
                "Should Be Equal    ${account}    admin"
                "    msg=The suite does not log in with the default account of the template",
                "${buffer}=    IT COMMON - Run Clish Command And Return Raw    show version",
                "Log    ${buffer}",
                "${lines}=    Evaluate"
                "    [line for line in $buffer.splitlines() if 'FDX-AMP>$' in line]"
                "    modules=builtins",
                "Should Not Be Empty    ${lines}"
                "    msg=The clish shell of the DUT did not answer with its prompt",
                "${prompt}=    Evaluate    $lines[-1].strip()    modules=builtins",
                "Log    The prompt of the clish shell is ${prompt}",
                # The template shows the prompt with the MAC address of the
                # DUT in front of it.  The address is not known, so the shape
                # of the prompt is checked: it starts with the address and it
                # ends with the prompt of the clish.
                "Should Start With    ${prompt}    ["
                "    msg=The clish prompt of the DUT does not carry the MAC address of the DUT: ${prompt}",
                "Should End With    ${prompt}    FDX-AMP>$"
                "    msg=The prompt of the clish shell is not the one of the template: ${prompt}",
            ],
        ),
        C(
            "Enter the linux shell and check its prompt",
            doc=[
                "Step 1. Execute debug shell on the clish shell",
                "Step 2. The prompt of the linux shell has to be bash-3.2#",
                "Step 3. Leave the linux shell again, the prompt of the clish comes back",
            ],
            tags=["CLI"],
            log="2_linux_prompt.log",
            body=[
                "${buffer}=    IT COMMON - Run Clish Command And Return Buffer    debug shell    timeout=20    prompt=bash-3.2#",
                "Log    ${buffer}",
                "${lines}=    Evaluate"
                "    [line for line in $buffer.splitlines() if 'bash-3.2#' in line]"
                "    modules=builtins",
                "Should Not Be Empty    ${lines}"
                "    msg=debug shell did not answer with the prompt of the linux shell",
                # The clish shell is left again, so the next case of the suite
                # finds the session where it belongs.
                "${out}=    IT COMMON - Run Clish Command And Return Raw    exit    prompt=FDX-AMP>$",
                "Log    ${out}",
                "Should Contain    ${out}    FDX-AMP>$"
                "    msg=The linux shell did not give the clish shell back",
            ],
        ),
        C(
            "Check the prompt of the Broadcom HAL",
            doc=[
                "Step 1. Reach the HAL through the brcmhal wrapper of the linux shell",
                "Step 2. The prompt of the HAL has to be there",
            ],
            tags=["CLI"],
            log="3_hal_prompt.log",
            body=[
                # The clish "debug hal" command takes the SSH session down
                # with it on this DUT (the SSH channel closes with EOF), so
                # the HAL is reached through the brcmhal wrapper of the linux
                # shell instead: the wrapper prints the "hal>" prompt of the
                # HAL without touching the session.
                "${hal}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -c '' -s /tmp/brcmhal.sock -t 2000    timeout=60",
                "Log    ${hal}",
                "Should Contain    ${hal}    hal>"
                "    msg=The HAL of the DUT did not print its prompt",
            ],
        ),
        C(
            "Check the three Broadcom CLI wrappers",
            doc=[
                "Step 1. Enter the brcmsystem wrapper and check its prompt",
                "Step 2. Enter the brcmhal wrapper and check its prompt",
                "Step 3. Enter the brcmupgrade wrapper and check its prompt",
            ],
            tags=["CLI"],
            log="4_cliwrapper.log",
            body=[
                # The wrapper is entered in the one shot form, with the empty
                # command: the wrapper connects, prints its prompt and answers
                # the command with its error, so the answer of the DUT shows
                # that the CLI was entered.  The interactive form needs a
                # session that is not at its prompt, and no shared keyword can
                # write into such a session; the Ctrl+D of the HAL is checked
                # in the case above.
                #
                # The banner of the wrapper ("Trying to connect... / Connected.
                # / Press Ctrl-D to exit") is only printed on the interactive
                # path, which was measured on the DUT on 2026-11-26: the one
                # shot form answers with the prompt alone.  So the prompt is
                # what is checked here — the prompt shows that the CLI was
                # entered.
            ]
            + [
                line
                for name, socket, prompt in WRAPPERS
                for line in (
                    "${%s}=    IT COMMON - Run Linux Command And Return"
                    "    cliwrapper_client -c '' -s %s -t 2000    timeout=60"
                    % (name, socket),
                    "Log    ${%s}" % name,
                    "Should Contain    ${%s}    %s"
                    "    msg=The %s wrapper of the DUT did not print its prompt"
                    % (name, prompt, name),
                )
            ],
        ),
    ],
)

S(
    "CF-003",
    sheet="CUST_FACING",
    area=BASIC,
    comment="Check that the configuration files were migrated",
    doc="After a firmware update the configuration files have to be updated "
        "according to the latest default configuration (User Guide 10.3). The "
        "upgrade itself is a step of the bench: the suite only reads the "
        "configuration files and compares their version with the one of the "
        "defaults of the firmware. Two groups of files are compared: the RF "
        "board configuration (the running one, its default and the RFB_DFT "
        "section of the factory configuration) and the AMP application "
        "configuration (the running one and its default). The data fields of "
        "the files are not compared.",
    cases=[
        C(
            "Compare the version of the RF board configuration files",
            doc=[
                "Prerequisite of the bench: the DUT was upgraded from a previous firmware version",
                "Step 1. Read /mnt/sc_nonvol/rfboard_data.json",
                "Step 2. Read /mnt/sc_nonvol/rfboard_data.json.default",
                "Step 3. Read the RFB_DFT section of /card0/amp/sc_amp_cfg.json",
                "Step 4. The three of them have to carry the same version",
            ],
            tags=["FILE"],
            log="1_rfboard_version.log",
            body=[
                "${current}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json",
                "${default}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json.default",
                "${cfg}=    IT COMMON - Wait For Dut Json File    /card0/amp/sc_amp_cfg.json",
                "${sections}=    Evaluate    sorted($cfg)    modules=builtins",
                "Log    The sections of /card0/amp/sc_amp_cfg.json are ${sections}",
                "${reference}=    Evaluate    $cfg.get('RFB_DFT')    modules=builtins",
                "Should Be True    $reference is not None"
                "    msg=The file /card0/amp/sc_amp_cfg.json of the DUT has no RFB_DFT section, its sections are in the log above",
                # The version of the configuration is a field of the header of
                # the file, not a field of the top level.
            ]
            + _version_of("current", "/mnt/sc_nonvol/rfboard_data.json")
            + _version_of("default", "/mnt/sc_nonvol/rfboard_data.json.default")
            + _version_of("reference", "the RFB_DFT section of /card0/amp/sc_amp_cfg.json")
            + [
                "Log    The versions are ${current_version} (rfboard_data.json), ${default_version} (rfboard_data.json.default) and ${reference_version} (RFB_DFT)",
                "Should Be Equal As Integers    ${current_version}    ${reference_version}"
                "    msg=The configuration of the RF board was not migrated to the version of the default",
                "Should Be Equal As Integers    ${default_version}    ${reference_version}"
                "    msg=The default of the configuration of the RF board does not carry the version of the firmware",
            ],
        ),
        C(
            "Compare the version of the AMP application configuration files",
            doc=[
                "Step 1. Read /mnt/sc_nonvol/ampapp_data.json",
                "Step 2. Read /card0/amp/ampapp_data.json.default",
                "Step 3. Both of them have to carry the same version",
            ],
            tags=["FILE"],
            log="2_ampapp_version.log",
            body=[
                "${current}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json",
                "${default}=    IT COMMON - Wait For Dut Json File    /card0/amp/ampapp_data.json.default",
                # The version of the configuration is a field of the header of
                # the file, not a field of the top level.
            ]
            + _version_of("current", "/mnt/sc_nonvol/ampapp_data.json")
            + _version_of("default", "/card0/amp/ampapp_data.json.default")
            + [
                "Log    The versions are ${current_version} (ampapp_data.json) and ${default_version} (ampapp_data.json.default)",
                "Should Be Equal As Integers    ${current_version}    ${default_version}"
                "    msg=The configuration of the AMP application was not migrated to the version of the default",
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
    doc="After a factory default the s2p_files and s2pm5d of sc_nonvol have "
        "to be there (User Guide 10.3), and the system has to be able to "
        "complete its init after a reboot. The case wipes the configuration "
        "of the DUT, so it is a case that is run on purpose: the unit has to "
        "be provisioned by the bench again afterwards. Measured on the bench: "
        "sc_cli factory_default does not reboot the DUT on this firmware, it "
        "reloads the default configuration into the running system (the journal "
        "of the DUT calls it a Calib Reset), so the case reboots the unit "
        "itself.",
    cases=[
        C(
            "Restore the factory default, check sc_nonvol and wait for the DUT to come back",
            doc=[
                "Step 1. Save the configuration of the DUT, it is written back in the teardown of the suite",
                "Step 2. Run sc_cli factory_default and check that the running system holds the default configuration",
                "Step 3. Check that s2p_files and s2pm5d survived the factory default in /mnt/sc_nonvol",
                "Step 4. Reboot the DUT, the command does not reboot it by itself",
                "Step 5. The DUT has to answer again, so its init was completed",
            ],
            tags=["CLI", "WRITE", "FILE"],
            log="1_factory_default.log",
            body=[
                # The configuration of the DUT is wiped by the case, so a copy
                # of it is kept on the DUT.  It sits in the factory directory
                # because that one is not wiped by the reset and it survives
                # the reboot.
                "${backup}=    IT COMMON - Run Linux Command And Return    rm -rf /mnt/sc_factory/cf004_backup && mkdir -p /mnt/sc_factory/cf004_backup && cp -a /mnt/sc_nonvol/. /mnt/sc_factory/cf004_backup/    timeout=120",
                "Log    ${backup}",
                "${before}=    IT COMMON - Get Dut Uptime Seconds",
                "Log    The uptime of the DUT before the factory default is ${before} seconds",
                # The command answers without a word and it does not take the
                # session down on this firmware, but a firmware that reboots
                # the DUT with it would kill the session, so the error of the
                # command is not the end of the case.
                "${answer}=    Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_cli factory_default    timeout=120",
                "Log    ${answer}",
                # The factory default deletes the configuration of sc_nonvol;
                # the s2p files and the m5d key have to survive it.  The check
                # runs right after the command: on this firmware the command
                # does not clean the directory down to those two (the services
                # and the init write their files again), so the suite checks
                # that the two survive and reports what else is there.
                "${nonvol}=    IT COMMON - Run Linux Command And Return    ls -1 /mnt/sc_nonvol    timeout=30",
                "Log    The non-volatile directory of the DUT right after the factory default holds ${nonvol}",
                "${entries}=    Evaluate    sorted([line.strip() for line in $nonvol.splitlines() if line.strip()])    modules=builtins",
                "Should Contain    ${entries}    s2p_files"
                "    msg=The factory default left no s2p_files in the non-volatile directory of the DUT",
                "Should Contain    ${entries}    s2pm5d"
                "    msg=The factory default left no s2pm5d in the non-volatile directory of the DUT",
                "Log    The factory default left ${entries} in sc_nonvol; the s2p files and the m5d key are the two that have to survive it",
                # The factory default has to be in the running system: the
                # values of the non-volatile file of the RF board are the
                # values of the default file.  The services of the DUT write
                # their file after the reset, so the file is read again until
                # it carries the default.
                "${default}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json.default    timeout=60",
                "${expected}=    Evaluate    float($default['np_ds_inverse_eq_tilt_db'])    modules=builtins",
                "${end}=    Evaluate    time.time() + 120    modules=time",
                "VAR    ${match}    ${FALSE}",
                "VAR    ${actual}    ${expected}",
                "WHILE    $end > time.time()",
                "    ${live}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json    timeout=60",
                "    ${actual}=    Evaluate    float($live['np_ds_inverse_eq_tilt_db'])    modules=builtins",
                "    ${delta}=    Evaluate    abs($actual - $expected)    modules=builtins",
                "    ${match}=    Evaluate    $delta < 0.001    modules=builtins",
                "    IF    $match",
                "        BREAK",
                "    END",
                "    Sleep    5",
                "END",
                "Should Be True    ${match}"
                "    msg=The factory default did not put the default configuration in place, np_ds_inverse_eq_tilt_db is ${actual} and the default file says ${expected}",
                "Log    The factory default is in the running system, np_ds_inverse_eq_tilt_db is ${actual}",
                # The command does not reboot the DUT, so the case reboots the
                # unit itself: the User Guide wants the init of the boot to be
                # complete after a factory default.
                "${after}=    IT COMMON - Reboot The Dut And Wait For It    timeout=1200    interval=10",
                "Log    The uptime of the DUT after the reboot is ${after} seconds",
                # The DUT answers again, so the init of the boot was completed.
                "${version}=    IT COMMON - Run Clish Command And Return    show version",
                "Log    ${version}",
                "${software}=    IT COMMON - Get Cli Field    ${version}    Software Version",
                "Log    The firmware of the DUT is ${software}",
            ],
        ),
    ],
    teardown=[
        # The factory default wiped the configuration of the DUT, so the copy
        # that the case took is written back.  The factory data of the unit
        # itself is deleted by the reset and cannot be written back here: the
        # bench has to provision the unit again.
        "Wait Until Keyword Succeeds    900s    10s    IT COMMON - Wait For Dut To Come Back    timeout=20    interval=5",
        "${backup}=    IT COMMON - Run Linux Command And Return    ls -d /mnt/sc_factory/cf004_backup    timeout=30",
        "IF    'cf004_backup' in $backup",
        "    ${restore}=    IT COMMON - Run Linux Command And Return    cp -a /mnt/sc_factory/cf004_backup/. /mnt/sc_nonvol/    timeout=120",
        "    Log    ${restore}",
        "    ${clean}=    IT COMMON - Run Linux Command And Return    rm -rf /mnt/sc_factory/cf004_backup    timeout=60",
        "    Log    The configuration of the DUT was written back",
        "    # The configuration is read at the boot of the DUT, so the unit is",
        "    # rebooted to get the configuration of the bench back into the",
        "    # running system.",
        "    ${after}=    IT COMMON - Reboot The Dut And Wait For It    timeout=1200    interval=10",
        "    Log    The DUT was rebooted to get the configuration of the bench back, the age of the system is ${after} seconds",
        "ELSE",
        "    Log    There is no backup of the configuration on the DUT, the case did not get that far",
        "END",
    ],
)

S(
    "CF-005",
    sheet="CUST_FACING",
    area=BASIC,
    comment="Check that the syslog backup appears after the reboot",
    doc="Three minutes after the boot the syslog_backup.tar.1.gz has to appear "
        "in sc_nonvol (User Guide 10.3). The suite reboots the DUT itself and "
        "checks the backup of that boot.",
    cases=[
        C(
            "Reboot the DUT and check that the syslog backup of this boot appears",
            doc=[
                "Step 1. Reboot the DUT and wait for it to come back",
                "Step 2. Read the time of the boot of the DUT",
                "Step 3. Wait for /mnt/sc_nonvol/syslog_backup.tar.1.gz, it is written about three minutes after the boot",
                "Step 4. The backup has to be there and it must not be empty",
                "Step 5. The backup has to be the one of this boot, it must be newer than the boot",
            ],
            tags=["FILE"],
            log="1_syslog_backup.log",
            body=[
                # The suite reboots the DUT itself, so the backup that appears
                # is the backup of this very boot.
                "${after}=    IT COMMON - Reboot The Dut And Wait For It    timeout=1200    interval=10",
                "Log    The DUT was rebooted, the age of the system is ${after} seconds",
                # The time of the boot is the time of the DUT minus its
                # uptime, so the backup can be told apart from the one of an
                # earlier boot.
                "${uptime}=    IT COMMON - Get Dut Uptime Seconds",
                "${now}=    IT COMMON - Run Linux Command And Return    date +%s    timeout=30",
                "${boot}=    Evaluate    int($now.strip()) - int($uptime)    modules=builtins",
                "Log    The DUT booted ${uptime} seconds ago, at ${boot}",
                "${size}=    IT COMMON - Wait For File On Dut    /mnt/sc_nonvol/syslog_backup.tar.1.gz    timeout=300    interval=15",
                "Should Be True    int($size) > 0"
                "    msg=The syslog backup of the DUT is empty",
                # The time of the file is read with ls, the time of the boot
                # with the uptime of the DUT.  stat is the second way, it is
                # used when the ls of the DUT does not know the option.
                "${stamp}=    IT COMMON - Run Linux Command And Return    ls -l --time-style=+%s /mnt/sc_nonvol/syslog_backup.tar.1.gz    timeout=30",
                "${fields}=    Evaluate    $stamp.split()    modules=builtins",
                "${mtime}=    Evaluate"
                "    $fields[5] if len($fields) > 5 and $fields[5].isdigit() else None"
                "    modules=builtins",
                "IF    $mtime is None",
                "    ${stat}=    IT COMMON - Run Linux Command And Return    stat -c %Y /mnt/sc_nonvol/syslog_backup.tar.1.gz    timeout=30",
                "    ${mtime}=    Evaluate"
                "        $stat.strip() if $stat.strip().isdigit() else None    modules=builtins",
                "END",
                "Should Be True    $mtime is not None"
                "    msg=The time of the syslog backup of the DUT could not be read",
                "Should Be True    int($mtime) >= int($boot)"
                "    msg=The syslog backup of the DUT is older than the boot of the DUT, so it is not the backup of this boot",
            ],
        ),
    ],
)

S(
    "CF-006",
    sheet="CUST_FACING",
    area=BASIC,
    comment="Check the factory files, the non-volatile files and the EC PNM statistics",
    doc="Verify that the mandatory factory and non-volatile files exist and "
        "that the Broadcom EC PNM statistics can be collected (User Guide 2.1, "
        "2.2, 10.1).",
    cases=[
        C(
            "Check the factory files",
            doc=[
                "Step 1. Check the mandatory factory files of the 1.2G band",
                "Step 2. Check the factory files of the 1.8G band, they are optional",
                "Step 3. The files of the 1.8G band have to be there when the unit holds an 1.8G s2p file",
            ],
            tags=["FILE"],
            log="1_factory_files.log",
            body=[
                # The files of the 1.2G band are mandatory, so each of them is
                # checked on its own: the listing of the directory does not
                # say which of the files is missing.
            ]
            + [line for path in FACTORY_1P2G for line in _file_is_there(path)]
            + [
                # The files of the 1.8G band are optional (User Guide 2.1).
                # The unit supports the band when its s2p files hold one of
                # them, and then the factory files of the band have to be there
                # as well.
                "${s2p}=    IT COMMON - Run Linux Command And Return    ls -1 /mnt/sc_nonvol/s2p_files    timeout=30",
                "${has_1p8g}=    Evaluate    ('1p8G' in $s2p) or ('1.8G' in $s2p)    modules=builtins",
                "Log    The s2p files of the DUT are in the log above, the unit supports the 1.8G band: ${has_1p8g}",
                "IF    $has_1p8g",
            ]
            + ["    " + line for path in FACTORY_1P8G for line in _file_is_there(path)]
            + [
                "ELSE",
                "    Log    The unit has no 1.8G s2p file, so the factory files of the 1.8G band are optional on this model",
                "END",
            ],
        ),
        C(
            "Check the non-volatile files",
            doc=[
                "Step 1. Check the configuration files of the non-volatile directory",
                "Step 2. Check the directory of the s2p files",
            ],
            tags=["FILE"],
            log="2_nonvol_files.log",
            body=[
            ]
            + [line for path in NONVOL_FILES for line in _file_is_there(path)]
            + [
                # The s2p files of the RF board are in a directory, so it is
                # checked with a listing of its own.
                "${out}=    IT COMMON - Run Linux Command And Return    ls -l /mnt/sc_nonvol/s2p_files    timeout=30",
                "Log    ${out}",
                "Should Not Contain    ${out}    No such file"
                "    msg=The non-volatile directory of the DUT holds no s2p_files",
                "${entries}=    Evaluate"
                "    [line for line in $out.splitlines()"
                " if line.strip() and not line.startswith('total')]"
                "    modules=builtins",
                "Should Not Be Empty    ${entries}"
                "    msg=The directory of the s2p files of the DUT is empty",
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
                "${out}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -c '/ec_pnm_stats 6 0' -s /tmp/brcmhal.sock -t 2000    timeout=60",
                "Log    ${out}",
                # The command answers with the word SUCCESS on a line of its
                # own.  The line is compared as a whole, so a word success in
                # an error message does not pass the case.
                "${success}=    Evaluate"
                "    [line for line in $out.splitlines() if line.strip() == 'SUCCESS']"
                "    modules=builtins",
                "Should Not Be Empty    ${success}"
                "    msg=The EC PNM statistics command of the DUT did not report SUCCESS, its answer is in the log above",
            ],
        ),
        C(
            "Check the result file of the EC PNM statistics",
            doc=[
                "Step 1. Run the EC PNM statistics command",
                "Step 2. brcmhal writes the result file ec_pnm_stats_output_sb0_type6.dat.hex into /tmp (subband 0, type 6)",
                "Step 3. The file has to be there and hold the hex numbers of the statistics",
            ],
            tags=["FILE"],
            log="4_ec_pnm_file.log",
            body=[
                "${out}=    IT COMMON - Run Linux Command And Return    cliwrapper_client -c '/ec_pnm_stats 6 0' -s /tmp/brcmhal.sock -t 2000    timeout=60",
                "Log    ${out}",
                # brcmhal answers the request by writing a result file into
                # /tmp whose name carries the subband and the type of the
                # request: ec_pnm_stats_output_sb<subband>_type<type>.dat.hex.
                # The request above is type 6, subband 0, so the file is
                # /tmp/ec_pnm_stats_output_sb0_type6.dat.hex
                # (libsc_amphal_api.cpp).
                "${size}=    IT COMMON - Wait For File On Dut    /tmp/ec_pnm_stats_output_sb0_type6.dat.hex    timeout=30",
                "Should Be True    int($size) > 0"
                "    msg=The EC PNM statistics command of the DUT left no result file /tmp/ec_pnm_stats_output_sb0_type6.dat.hex",
                # The payload is a text: a header that names the statistic,
                # then one hex number per line (measured on the bench:
                # StatType:6 / NumBins:956 / StartFreq:107949050 / 0xe8e1 /
                # 0xe906 / ...).
                "${result}=    IT COMMON - Run Linux Command And Return    cat /tmp/ec_pnm_stats_output_sb0_type6.dat.hex    timeout=30",
                "${lines}=    Evaluate    $result.splitlines()    modules=builtins",
                "Should Be Equal    ${lines[0]}    StatType:6"
                "    msg=The result file of the EC PNM statistics does not name the requested statistic: ${lines[0]}",
                "${bad}=    Evaluate"
                "    [ln for ln in $lines[1:] if ln and not ln.startswith(('StatType:', 'NumBins:', 'StartFreq:'))"
                " and (not ln.startswith('0x')"
                " or any(c not in '0123456789abcdefABCDEF' for c in ln[2:]))]    modules=builtins",
                "Should Be Empty    ${bad}"
                "    msg=The result file of the EC PNM statistics holds lines that are not hex numbers: ${bad[:3]}",
                "Log    The EC PNM statistics of type 6 / subband 0 wrote the result file /tmp/ec_pnm_stats_output_sb0_type6.dat.hex (${size} bytes, $len($lines) lines)",
            ],
        ),
    ],
)

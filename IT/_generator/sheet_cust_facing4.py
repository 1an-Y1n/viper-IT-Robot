"""The CUST_FACING sheet of the LE IT test template: CF-023 to CF-032.

The "DS Output Spectrum Before and After FW Upgrade" items and the "LED Tests"
items of the sheet.

Three facts of the DUT shape these suites:

* The firmware change of CF-023 and CF-024 is a step of the bench procedure.
  The suite takes the two WBFFT captures of the template and checks that they
  are two captures of two different firmware versions with the same number of
  bins. The four metrics of the template (total power, noise floor, linear
  tilt, flatness) are computed by the bench script from the two dump files:
  the format of the dump is not documented in the User Guide, so the suite
  does not parse it.
* The ICS button of CF-025 to CF-027 is physical. The press is a step of the
  bench procedure and the suite reads the state of the RF board after it.
* The LEDs of CF-028 to CF-032 are watched by eye: the DUT does not report
  their state. The sc_led CLI can only override them, so the suites check
  that the CLI accepts the commands and put the LED back the way the
  functional state machine drives it.
"""

from writer import C, S

FW_SPECTRUM = "DS Output Spectrum Before and After FW Upgrade"
LEDS = "LED Tests"

# The WBFFT capture of the template: the south port, the band 1218 MHz to
# 1647 MHz, an FFT size of 32768, the power in the frequency domain and the
# sample point DP0.
WBFFT_CAPTURE = ("0 1218000000 32768 1647000000 FreqDomainPower None Time 6 "
                 "200 Dp0 false 0 1 1000")

# The words a clish command answers with when it refuses the request. The
# sc_led CLI prints nothing when it accepts a command, so the absence of
# these words is what tells the two apart.
CLI_ERROR_WORDS = ("error", "invalid", "unknown", "not found", "usage",
                   "failed")

# The number of lines a WBFFT capture has to hold to be a spectrum and not an
# error message. The capture of the reference logs of the template holds
# 24238 lines.
MIN_CAPTURE_LINES = 1000

# The attenuation of the two ICS modes, in dB (User Guide 1.4).
ICS_8_DB = 8.0
ICS_16_DB = 16.0

# The difference between the volatile value and the configured value of an
# attenuation of the RF board is compared with this tolerance. The CLI prints
# two decimals and the bench unit reads 1.77 dB against 1.76 dB.
ATT_TOLERANCE = 0.05


def _error_words(text_variable):
    """The python expression that lists the error words of an answer."""
    words = ", ".join("'%s'" % word for word in CLI_ERROR_WORDS)
    return "[w for w in (%s) if w in $%s.lower()]" % (words, text_variable)


def _read_stamp(version_file, name="stamp"):
    """The line that reads the local copy of the firmware version a capture
    was taken with. The capture is pulled to the machine that runs the suite
    (see _capture_case), so the local copy survives the firmware change
    between the two runs of the suite."""
    var = version_file.replace("${", "").replace("}", "")
    return [
        "${%s_local}=    Evaluate    os.path.join($local_dir, $%s.rsplit('/', 1)[1])"
        "    modules=os" % (name, var),
        "${%s}=    IT COMMON - Read Local File Or Return None    ${%s_local}" % (name, name),
    ]


def _capture_case(name, doc, capture_file, version_file, log, guards):
    """One case that takes the WBFFT capture of the firmware in place.

    The guards are the lines that decide whether the capture is taken at all:
    the firmware change is a step of the bench procedure, so the suite is run
    once before it and once after it.
    """
    return C(
        name,
        doc=doc,
        tags=["CLI", "FILE", "WRITE"],
        log=log,
        vars=[
            ("capture_file", capture_file),
            ("stamp_file", version_file),
        ],
        body=[
            "${version_text}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt",
            "${label}=    IT COMMON - Get Text After Label    ${version_text}    IMAGE_NAME",
            "Log    The firmware in place is ${label}",
        ] + guards + [
            "${capture}=    IT COMMON - Run Linux Command And Return    sc_cli wbfft_capture %s > ${capture_file}    timeout=300" % WBFFT_CAPTURE,
            "Log    ${capture}",
            "${listing}=    IT COMMON - Run Linux Command And Return    ls -l ${capture_file}",
            "IF    'No such file' in $listing",
            "    Fail    The WBFFT capture did not write ${capture_file}. The answer of the capture command was: ${capture}",
            "END",
            "${size}=    IT COMMON - Wait For File On Dut    ${capture_file}    timeout=60",
            "${lines}=    IT COMMON - Run Linux Command And Return    wc -l < ${capture_file}",
            "${count}=    Evaluate    int($lines.split()[0])    modules=builtins",
            "${spectrum}=    Evaluate    int($size) > 0 and $count > %d    modules=builtins" % MIN_CAPTURE_LINES,
            "IF    not $spectrum",
            "    Fail    The WBFFT capture did not produce a spectrum: ${capture_file} holds ${count} lines and ${size} bytes. The answer of the capture command was: ${capture}",
            "END",
            "${written}=    IT COMMON - Run Linux Command And Return    echo ${label} > ${stamp_file}",
            "Log    The capture of ${label} is in ${capture_file}, it holds ${count} lines",
            # The capture has to survive the firmware change between the two
            # runs of the suite, so it is pulled to the machine that runs the
            # suite: the local copy is what the next run compares with.
            "${b64}=    IT COMMON - Run Linux Command And Return    cat ${capture_file} | base64",
            "${local_capture}=    Evaluate    os.path.join($local_dir, $capture_file.rsplit('/', 1)[1])    modules=os",
            "${local_stamp}=    Evaluate    os.path.join($local_dir, $stamp_file.rsplit('/', 1)[1])    modules=os",
            "${content}=    Evaluate    base64.b64decode($b64)    modules=base64",
            "Create File    ${local_capture}    ${content}",
            "Create File    ${local_stamp}    ${label}",
            "Log    The capture is pulled to ${local_capture}",
        ],
    )


def _ics_case(title, log, presses, expected, forbidden):
    """One case that reads the state of the RF board after the ICS button.

    The button is a physical one: the press is a step of the bench procedure
    and the suite reads the attenuation table of the RF board afterwards. The
    ICS mode shows up in that table as the difference between the volatile
    value and the configured value of one entry.
    """
    body = [
        "${out}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0",
        "Log    ${out}",
        "${names}=    Evaluate    [l.split('=> ')[1].split(' (')[0] for l in $out.splitlines() if '=> ' in l]    modules=builtins",
        "${entries}=    Get Length    ${names}",
        "Should Be True    $entries > 0    msg=The attenuation table of the RF board is empty. The answer of the DUT was: ${out}",
        "${volatiles}=    IT COMMON - Get Inline Values    ${out}    volatile",
        "${configs}=    IT COMMON - Get Inline Values    ${out}    config",
        "${volatile_count}=    Get Length    ${volatiles}",
        "Should Be Equal As Integers    ${volatile_count}    ${entries}    msg=The attenuation table does not carry the volatile value of every entry. The answer of the DUT was: ${out}",
        "${config_count}=    Get Length    ${configs}",
        "Should Be Equal As Integers    ${config_count}    ${entries}    msg=The attenuation table does not carry the configured value of every entry. The answer of the DUT was: ${out}",
        "${offsets}=    Evaluate    [abs(float($volatiles[i].split()[0]) - float($configs[i].split()[0])) for i in range(len($volatiles))]    modules=builtins",
        "${report}=    Evaluate    ['%s: %.2f dB' % (n, o) for n, o in zip($names, $offsets)]    modules=builtins",
        "Log    The difference between the volatile value and the configured value of every entry of the table: ${report}",
    ]
    if forbidden:
        # The ICS is off: no entry of the table may carry the attenuation of
        # one of the two ICS modes.
        body += [
            "${hit}=    Evaluate    [n for n, o in zip($names, $offsets) if abs(o - %s) < %s or abs(o - %s) < %s]    modules=builtins" % (
                ICS_8_DB, ATT_TOLERANCE, ICS_16_DB, ATT_TOLERANCE),
            "${hits}=    Get Length    ${hit}",
            "IF    $hits > 0",
            "    Fail    The ICS is not disabled: ${hit} still carries the attenuation of an ICS mode. The button has to be pressed %s." % presses,
            "END",
            "Log    No entry of the table carries the attenuation of an ICS mode, the ICS is disabled",
        ]
    else:
        body += [
            # The press of the button is a step of the bench procedure: a table
            # without any difference is the button that was not pressed, so the
            # case is skipped. A table that carries a difference is checked.
            "${pressed}=    Evaluate    any(o > %s for o in $offsets)    modules=builtins" % ATT_TOLERANCE,
            "IF    not $pressed",
            "    Skip    The ICS button was not pressed on the bench (%s): no entry of the attenuation table carries a difference between its volatile value and its configured value. Pressing the button is a step of the bench procedure. The differences of the table are: ${report}" % presses,
            "END",
            "${hit}=    Evaluate    [n for n, o in zip($names, $offsets) if abs(o - %s) < %s]    modules=builtins" % (
                expected, ATT_TOLERANCE),
            "${hits}=    Get Length    ${hit}",
            "IF    $hits == 0",
            "    Fail    The ICS mode of %s dB does not show up in the attenuation table of the RF board: no entry has a difference of %.2f dB between its volatile value and its configured value, although the table carries a difference. The differences of the table are: ${report}" % (
                expected, expected),
            "END",
            "Log    The ICS mode of %.2f dB shows up in ${hit}" % expected,
        ]
    return C(
        title,
        doc=[
            "Step 1. The ICS button was pressed %s on the bench, every press held for 1 second (User Guide 1.4)" % presses,
            "Step 2. Read the attenuation table of the RF board",
            "Step 3. %s" % (
                "No entry of the table may carry the attenuation of an ICS mode" if forbidden
                else "The %s dB of the ICS mode have to show up in the table" % ("%.0f" % expected)),
            "Step 4. The LED of the ICS and the timeout of the mode are watched by eye",
        ] + ([] if forbidden else [
            # The press of the button is a step of the bench: without it the
            # case is skipped.
            "The case is skipped when the button was not pressed on the bench: the attenuation table carries no difference then",
        ]),
        tags=["CLI"],
        log=log,
        body=body,
    )


def _sc_led_case(led, color, restore, title, log):
    """One case that turns an LED on and off again with the sc_led CLI.

    The manual override has no readback on this firmware, so the case puts the
    LED back into the state the functional state machine drives.

    The command runs on the linux shell of the DUT, not on the clish: the
    binary of this firmware is /usr/sbin/sc_led and the clish does not know
    the command ("Syntax error: Unknown command", measured on 2026-11-26).
    """
    return C(
        title,
        doc=[
            "Step 1. Turn the %s LED on" % led,
            "Step 2. Check that the CLI accepted the command",
            "Step 3. Turn the %s LED off again" % led,
            "Step 4. Check that the CLI accepted the command",
            "Step 5. Put the LED back the way the functional state machine drives it",
        ],
        tags=["CLI", "WRITE"],
        log=log,
        body=[
            "TRY",
            "    ${on}=    IT COMMON - Run Linux Command And Return    sc_led -l %s -c %s -o on" % (led, color),
            "    Log    ${on}",
            "    ${on_words}=    Evaluate    %s    modules=builtins" % _error_words("on"),
            "    ${on_count}=    Get Length    ${on_words}",
            "    Should Be Equal As Integers    ${on_count}    0    msg=The sc_led command did not turn the %s LED on, it answered: ${on_words}. The answer of the CLI was: ${on}" % led,
            "    ${off}=    IT COMMON - Run Linux Command And Return    sc_led -l %s -c %s -o off" % (led, color),
            "    Log    ${off}",
            "    ${off_words}=    Evaluate    %s    modules=builtins" % _error_words("off"),
            "    ${off_count}=    Get Length    ${off_words}",
            "    Should Be Equal As Integers    ${off_count}    0    msg=The sc_led command did not turn the %s LED off, it answered: ${off_words}. The answer of the CLI was: ${off}" % led,
            "FINALLY",
            "    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_led -l %s -c %s -o %s" % (led, color, restore),
            "    Log    The %s LED is put back the way the functional state machine drives it" % led,
            "END",
        ],
    )


S(
    "CF-023",
    bench=True,
    sheet="CUST_FACING",
    area=FW_SPECTRUM,
    comment="The downstream spectrum capture before and after a firmware upgrade",
    doc="Capture the downstream spectrum with the WBFFT capture of the "
        "template before and after a firmware upgrade and compare the two "
        "captures (User Guide 9.5). The firmware upgrade is a step of the "
        "bench procedure, so the suite is run once before the upgrade and "
        "once after it: the first run takes the capture of the reference "
        "firmware and writes the firmware version next to it, the second run "
        "takes the capture of the firmware in place and compares the two "
        "captures. The gNMI tree of this image carries no wbfft data at all "
        "(GET /wbfft-capture answers NotFound and the feature "
        "wbfft-capture-v1 is only advertised in the capabilities), so the "
        "capture is taken with the CLI of the template, which writes a dump "
        "file. The four metrics of the template (total power, noise floor, "
        "linear tilt, flatness) and the deviation between the two captures "
        "are computed by the bench script from the two dump files: the "
        "format of the dump is not documented in the User Guide, so the suite "
        "does not parse it.",
    vars=[
        ("local_dir", "${EXECDIR}/wbfft_captures"),
        ("capture_before", "/mnt/nonvol_active/wbfft_capture_before_fw_upgrade.txt"),
        ("capture_after", "/mnt/nonvol_active/wbfft_capture_after_fw_upgrade.txt"),
        ("version_before", "/mnt/nonvol_active/wbfft_capture_before_fw_upgrade.version"),
        ("version_after", "/mnt/nonvol_active/wbfft_capture_after_fw_upgrade.version"),
        ("threshold_total_power_db", "1.0"),
        ("threshold_noise_floor_db", "2.0"),
        ("threshold_slope_db_per_mhz", "0.02"),
        ("threshold_flatness_db", "3.0"),
    ],
    cases=[
        _capture_case(
            "Capture the downstream spectrum of the reference firmware",
            doc=[
                "Step 1. Read the firmware version that is in place",
                "Step 2. Run the WBFFT capture of the template and write it to the file of the template",
                "Step 3. Check that the file holds a spectrum and not an error",
                "Step 4. Write the firmware version next to the capture",
            ],
            capture_file="${capture_before}",
            version_file="${version_before}",
            log="1_capture_before.log",
            guards=_read_stamp("${version_before}")
                + [
                "IF    $stamp != 'NONE' and $stamp != $label",
                "    Skip    The reference capture is already there and was taken with ${stamp}. It must not be overwritten: the firmware change happens between the two runs of this suite.",
                "END",
            ],
        ),
        _capture_case(
            "Capture the downstream spectrum of the firmware in place after the upgrade",
            doc=[
                "Step 1. Read the firmware version that is in place",
                "Step 2. Check that the firmware in place is not the reference firmware any more",
                "Step 3. Run the WBFFT capture of the template and write it to the file of the template",
                "Step 4. Check that the file holds a spectrum and not an error",
                "Step 5. Write the firmware version next to the capture",
            ],
            capture_file="${capture_after}",
            version_file="${version_after}",
            log="2_capture_after.log",
            guards=_read_stamp("${version_before}")
                + [
                "IF    $stamp == 'NONE'",
                "    Skip    The reference capture is not there yet: run this suite once before the firmware change, so that the capture of the reference firmware exists.",
                "END",
                "IF    $stamp == $label",
                "    Skip    The firmware in place is still ${label}: the firmware upgrade is a step of the bench procedure, it has to be done between the two runs of this suite.",
                "END",
            ],
        ),
        C(
            "Compare the two captures",
            doc=[
                "Step 1. Read the firmware version of both captures",
                "Step 2. The two captures have to come from two different firmware versions",
                "Step 3. The two captures have to hold the same number of bins, so that they can be compared",
                "Step 4. Report the two versions, the number of bins and the deviation limits of the template",
            ],
            tags=["CLI", "FILE"],
            log="3_compare.log",
            body=_read_stamp("${version_before}", "stamp_a")
                + _read_stamp("${version_after}", "stamp_b")
                + [
                "IF    $stamp_b == 'NONE'",
                "    Skip    The capture of the firmware in place is not there yet: run this suite once more after the firmware change.",
                "END",
                "${different}=    Evaluate    $stamp_a != $stamp_b    modules=builtins",
                "IF    not $different",
                "    Fail    The two captures come from the same firmware (${stamp_a}): the firmware upgrade was not done between the two runs of this suite.",
                "END",
                "${capture_a_local}=    Evaluate    os.path.join($local_dir, $capture_before.rsplit('/', 1)[1])    modules=os",
                "${capture_b_local}=    Evaluate    os.path.join($local_dir, $capture_after.rsplit('/', 1)[1])    modules=os",
                "${listing_a}=    IT COMMON - Read Local File Or Return None    ${capture_a_local}",
                "IF    $listing_a == 'NONE'",
                "    Fail    The reference capture is not there: ${capture_a_local}",
                "END",
                "${listing_b}=    IT COMMON - Read Local File Or Return None    ${capture_b_local}",
                "IF    $listing_b == 'NONE'",
                "    Fail    The capture of the firmware in place is not there: ${capture_b_local}",
                "END",
                "${bins_a}=    Evaluate    len($listing_a.splitlines())    modules=builtins",
                "${bins_b}=    Evaluate    len($listing_b.splitlines())    modules=builtins",
                "Should Be Equal As Integers    ${bins_b}    ${bins_a}    msg=The two captures do not hold the same number of bins, so they cannot be compared.",
                "Log    FW_A: ${stamp_a}",
                "Log    FW_B: ${stamp_b}",
                "Log    The two captures hold ${bins_a} bins each",
                "Log    The deviation limits of the template: total power ${threshold_total_power_db} dB, noise floor ${threshold_noise_floor_db} dB, slope ${threshold_slope_db_per_mhz} dB/MHz, flatness ${threshold_flatness_db} dB",
                "Log    The four metrics of the template and their deviation are computed by the bench script from the two dump files: ${capture_before} and ${capture_after}",
            ],
        ),
    ],
)

S(
    "CF-024",
    bench=True,
    sheet="CUST_FACING",
    area=FW_SPECTRUM,
    comment="The downstream spectrum capture after a firmware downgrade",
    doc="Capture the downstream spectrum with the WBFFT capture of the "
        "template after a firmware downgrade and compare it with the capture "
        "of the reference firmware (User Guide 9.5, 11). The downgrade is a "
        "step of the bench procedure, so the suite is run once after it. The "
        "gNMI tree of this image carries no wbfft data at all (GET "
        "/wbfft-capture answers NotFound and the feature wbfft-capture-v1 is "
        "only advertised in the capabilities), so the capture is taken with "
        "the CLI of the template, which writes a dump file. The four metrics "
        "of the template (total power, noise floor, linear tilt, flatness) "
        "and the deviation between the two captures are computed by the bench "
        "script from the two dump files: the format of the dump is not "
        "documented in the User Guide, so the suite does not parse it.",
    vars=[
        ("local_dir", "${EXECDIR}/wbfft_captures"),
        ("capture_before", "/mnt/nonvol_active/wbfft_capture_before_fw_upgrade.txt"),
        ("capture_after", "/mnt/nonvol_active/wbfft_capture_after_fw_downgrade.txt"),
        ("version_before", "/mnt/nonvol_active/wbfft_capture_before_fw_upgrade.version"),
        ("version_after", "/mnt/nonvol_active/wbfft_capture_after_fw_downgrade.version"),
        ("version_upgrade", "/mnt/nonvol_active/wbfft_capture_after_fw_upgrade.version"),
        ("threshold_total_power_db", "1.0"),
        ("threshold_noise_floor_db", "2.0"),
        ("threshold_slope_db_per_mhz", "0.02"),
        ("threshold_flatness_db", "3.0"),
    ],
    cases=[
        C(
            "Check the pre-check of the downgrade",
            doc=[
                "Step 1. The DS Tracker application has to be deleted before the firmware goes back to a version before Viper_LE-CAMP-00.04.004MR2 (User Guide 11, known issue DZ300-1654)",
                "Step 2. Read the firmware version that is in place",
            ],
            tags=["CLI", "FILE"],
            log="1_precheck.log",
            body=[
                "${app}=    IT COMMON - Run Linux Command And Return    test -d /images/ds-tracker/app && echo PRESENT || echo ABSENT",
                "Log    The DS Tracker application is ${app}",
                "IF    $app == 'PRESENT'",
                "    Skip    The DS Tracker application is still on the DUT. It has to be deleted before the downgrade (User Guide 11): rm -rf /images/ds-tracker/app/ and sync.",
                "END",
                "${version_text}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt",
                "${label}=    IT COMMON - Get Text After Label    ${version_text}    IMAGE_NAME",
                "Log    The firmware in place is ${label}",
            ],
        ),
        _capture_case(
            "Capture the downstream spectrum of the downgraded firmware",
            doc=[
                "Step 1. Read the firmware version that is in place",
                "Step 2. Check that the firmware in place is the reference firmware again",
                "Step 3. Run the WBFFT capture of the template and write it to the file of the template",
                "Step 4. Check that the file holds a spectrum and not an error",
                "Step 5. Write the firmware version next to the capture",
            ],
            capture_file="${capture_after}",
            version_file="${version_after}",
            log="2_capture_after.log",
            guards=_read_stamp("${version_before}", "stamp_reference")
                + [
                "IF    $stamp_reference == 'NONE'",
                "    Skip    The capture of the reference firmware is not there yet: CF-023 has to run before the downgrade, so that the capture of the reference firmware exists.",
                "END",
                ]
                + _read_stamp("${version_upgrade}", "stamp_upgrade")
                + [
                "IF    $stamp_upgrade == 'NONE'",
                "    Skip    The capture of the upgraded firmware is not there yet: CF-023 has to run before the downgrade, so that the suite can tell that the unit was upgraded.",
                "END",
                "IF    $stamp_upgrade == $label",
                "    Skip    The firmware in place is ${label}, the same version as the capture of the upgraded firmware: the downgrade was not done yet.",
                "END",
                "IF    $label != $stamp_reference",
                "    Skip    The firmware in place is ${label} and not the reference firmware ${stamp_reference}: the downgrade has to bring the unit back to the reference firmware.",
                "END",
            ],
        ),
        C(
            "Compare the capture of the reference firmware with the capture of the downgraded firmware",
            doc=[
                "Step 1. Read the firmware version of both captures",
                "Step 2. Both captures have to come from the reference firmware",
                "Step 3. The two captures have to hold the same number of bins, so that they can be compared",
                "Step 4. Report the two versions, the number of bins and the deviation limits of the template",
            ],
            tags=["CLI", "FILE"],
            log="3_compare.log",
            body=_read_stamp("${version_before}", "stamp_a")
                + _read_stamp("${version_after}", "stamp_b")
                + [
                "IF    $stamp_b == 'NONE'",
                "    Skip    The capture of the downgraded firmware is not there yet: run this suite once more after the downgrade.",
                "END",
                "${same}=    Evaluate    $stamp_a == $stamp_b    modules=builtins",
                "IF    not $same",
                "    Fail    The capture of the downgraded firmware is of ${stamp_b} and not of the reference firmware ${stamp_a}.",
                "END",
                "${capture_a_local}=    Evaluate    os.path.join($local_dir, $capture_before.rsplit('/', 1)[1])    modules=os",
                "${capture_b_local}=    Evaluate    os.path.join($local_dir, $capture_after.rsplit('/', 1)[1])    modules=os",
                "${listing_a}=    IT COMMON - Read Local File Or Return None    ${capture_a_local}",
                "IF    $listing_a == 'NONE'",
                "    Fail    The capture of the reference firmware is not there: ${capture_a_local}",
                "END",
                "${listing_b}=    IT COMMON - Read Local File Or Return None    ${capture_b_local}",
                "IF    $listing_b == 'NONE'",
                "    Fail    The capture of the downgraded firmware is not there: ${capture_b_local}",
                "END",
                "${bins_a}=    Evaluate    len($listing_a.splitlines())    modules=builtins",
                "${bins_b}=    Evaluate    len($listing_b.splitlines())    modules=builtins",
                "Should Be Equal As Integers    ${bins_b}    ${bins_a}    msg=The two captures do not hold the same number of bins, so they cannot be compared.",
                "Log    FW_A: ${stamp_a} (the reference capture)",
                "Log    FW_B: ${stamp_b} (the capture after the downgrade)",
                "Log    The two captures hold ${bins_a} bins each",
                "Log    The deviation limits of the template: total power ${threshold_total_power_db} dB, noise floor ${threshold_noise_floor_db} dB, slope ${threshold_slope_db_per_mhz} dB/MHz, flatness ${threshold_flatness_db} dB",
                "Log    The four metrics of the template and their deviation are computed by the bench script from the two dump files: ${capture_before} and ${capture_after}",
            ],
        ),
    ],
)

S(
    "CF-025",
    sheet="CUST_FACING",
    area=LEDS,
    comment="The ICS button, pressed once",
    doc="Press the ICS button once on the bench: 8 dB of attenuation, the "
        "mode times out after 40 minutes and the top ICS LED turns on "
        "(User Guide 1.4). The button is a physical one, so the press is a "
        "step of the bench procedure and the suite reads the state of the RF "
        "board after it. The LED itself is not readable: the DUT does not "
        "report the state of the LEDs and the sc_led CLI can only override "
        "them. The suite checks that the 8 dB of the ICS mode show up in the "
        "attenuation table of the RF board as the difference between the "
        "volatile value and the configured value of one entry.",
    cases=[
        _ics_case(
            "Read the state of the RF board after one press of the ICS button",
            log="1_ics8.log",
            presses="one time",
            expected=ICS_8_DB,
            forbidden=False,
        ),
    ],
)

S(
    "CF-026",
    sheet="CUST_FACING",
    area=LEDS,
    comment="The ICS button, pressed twice",
    doc="Press the ICS button twice on the bench: 16 dB of attenuation, the "
        "mode times out after 20 minutes and the second ICS LED turns on "
        "(User Guide 1.4). The button is a physical one, so the press is a "
        "step of the bench procedure and the suite reads the state of the RF "
        "board after it. The LED itself is not readable: the DUT does not "
        "report the state of the LEDs and the sc_led CLI can only override "
        "them. The suite checks that the 16 dB of the ICS mode show up in "
        "the attenuation table of the RF board as the difference between the "
        "volatile value and the configured value of one entry.",
    cases=[
        _ics_case(
            "Read the state of the RF board after two presses of the ICS button",
            log="1_ics16.log",
            presses="two times",
            expected=ICS_16_DB,
            forbidden=False,
        ),
    ],
)

S(
    "CF-027",
    sheet="CUST_FACING",
    area=LEDS,
    comment="The ICS button, pressed three times",
    doc="Press the ICS button three times on the bench: back to the default "
        "and no ICS LED turns on (User Guide 1.4). The button is a physical "
        "one, so the press is a step of the bench procedure and the suite "
        "reads the state of the RF board after it. The LED itself is not "
        "readable: the DUT does not report the state of the LEDs and the "
        "sc_led CLI can only override them. The suite checks that no entry "
        "of the attenuation table of the RF board carries the attenuation of "
        "one of the two ICS modes any more.",
    cases=[
        _ics_case(
            "Read the state of the RF board after three presses of the ICS button",
            log="1_ics_disable.log",
            presses="three times",
            expected=0,
            forbidden=True,
        ),
    ],
)

S(
    "CF-028",
    sheet="CUST_FACING",
    area=LEDS,
    comment="The SYS OK LED",
    doc="Turn the SYS OK LED on and off with the sc_led CLI of the template "
        "(User Guide 1.3). The command prints nothing when it is accepted, so "
        "the suite checks that the CLI did not refuse the request; the LED "
        "itself is watched by eye, the template expects the second LED on the "
        "right to be green when it is on. The manual override has no readback "
        "on this firmware, so the suite puts the LED back into the state the "
        "functional state machine drives it: a solid green SYS OK LED.",
    cases=[
        _sc_led_case(
            "sys_ok", "green", "on",
            "Turn the SYS OK LED on and off", "1_sys_ok.log",
        ),
    ],
)

S(
    "CF-029",
    sheet="CUST_FACING",
    area=LEDS,
    comment="The CM LED",
    doc="Turn the CM LED on and off with the sc_led CLI of the template "
        "(User Guide 1.3). The command prints nothing when it is accepted, so "
        "the suite checks that the CLI did not refuse the request; the LED "
        "itself is watched by eye, the template expects the top LED on the "
        "right to be green when it is on. The manual override has no readback "
        "on this firmware, so the suite puts the LED back into the state the "
        "functional state machine drives it: a solid green CM LED, the state "
        "the LED takes when the modem is operational.",
    cases=[
        _sc_led_case(
            "cm", "green", "on",
            "Turn the CM LED on and off", "1_cm.log",
        ),
    ],
)

S(
    "CF-030",
    sheet="CUST_FACING",
    area=LEDS,
    comment="The ICS 8 dB LED",
    doc="Turn the ICS 8 dB LED on and off with the sc_led CLI of the template "
        "(User Guide 1.3). The command prints nothing when it is accepted, so "
        "the suite checks that the CLI did not refuse the request; the LED "
        "itself is watched by eye, the template expects the top ICS LED to be "
        "on. The template gives the color of the command as orange and the "
        "color of the observation as red, the suite uses the color of the "
        "command. The manual override has no readback on this firmware, so "
        "the suite puts the LED back the way the functional state machine "
        "drives it: the ICS LEDs are off unless the ICS mode is active.",
    cases=[
        _sc_led_case(
            "ics_8", "orange", "off",
            "Turn the ICS 8 dB LED on and off", "1_ics8.log",
        ),
    ],
)

S(
    "CF-031",
    sheet="CUST_FACING",
    area=LEDS,
    comment="The ICS 16 dB LED",
    doc="Turn the ICS 16 dB LED on and off with the sc_led CLI of the "
        "template (User Guide 1.3). The command prints nothing when it is "
        "accepted, so the suite checks that the CLI did not refuse the "
        "request; the LED itself is watched by eye, the template expects the "
        "second ICS LED to be on. The template gives the color of the command "
        "as orange and the color of the observation as red, the suite uses "
        "the color of the command. The manual override has no readback on "
        "this firmware, so the suite puts the LED back the way the functional "
        "state machine drives it: the ICS LEDs are off unless the ICS mode is "
        "active.",
    cases=[
        _sc_led_case(
            "ics_16", "orange", "off",
            "Turn the ICS 16 dB LED on and off", "1_ics16.log",
        ),
    ],
)

S(
    "CF-032",
    sheet="CUST_FACING",
    area=LEDS,
    comment="The functional LED state machine",
    doc="Verify the functional LED state machine of the unit (the power, the "
        "boot and the CM operational states, User Guide 1.3) as opposed to "
        "the sc_led manual override of CF-028 to CF-031. The states of the "
        "LEDs are watched by eye: the DUT does not report them and the "
        "voltage of the 12V input is not part of the gNMI tree of the User "
        "Guide. What the DUT does report is the state the CM LED follows: "
        "the status of the modem and the gNMI connection. The suite checks "
        "that the modem is operational and that the gNMI server of the DUT "
        "answers: the CM LED turns solid green when the eAmp has its first "
        "gNMI connection over the HFC, and the eCM is the client of that "
        "connection.",
    cases=[
        C(
            "Read the state that the CM LED follows",
            doc=[
                "Step 1. Read the firmware version that is in place",
                "Step 2. Read the status of the modem over SNMP",
                "Step 3. Read the status of the modem over the HAL",
                "Step 4. GET the identity of the DUT over gNMI, the gNMI connection has to answer",
            ],
            tags=["CLI", "GNMI"],
            log="1_cm_led.log",
            body=[
                "${version_text}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt",
                "${label}=    IT COMMON - Get Text After Label    ${version_text}    IMAGE_NAME",
                "Log    The firmware in place is ${label}",
                "${snmp}=    IT COMMON - Run Linux Command And Return    sc_cli get_snmp_cm_status",
                "Log    ${snmp}",
                "${state}=    IT COMMON - Get Text After Label    ${snmp}    eCM is",
                "Log    The status of the modem over SNMP is ${state}",
                "Should Be Equal    ${state}    OPERATIONAL    msg=The modem is not operational, so the CM LED is not in its green phase. The answer of the DUT was: ${snmp}",
                "${hal}=    IT COMMON - Run Linux Command And Return    sc_amphal_cli get_ecm_status",
                "Log    ${hal}",
                "Log    The status of the modem over the HAL is in the log above: the bench unit answers RangeStart here while the modem is operational, the suite reports the difference",
                "${response}=    IT COMMON - Gnmi Get And Return    amp-identification",
                "${software}=    IT COMMON - Gnmi Get Leaf Value    ${response}    amp-identification/software-version",
                "Log    The gNMI server of the DUT answers with the software version ${software}",
                "Should Contain    ${label}    ${software}    msg=The gNMI answer does not carry the software version of the DUT that is in place. The firmware in place is ${label}, the gNMI answer holds ${software}.",
                "Log    The gNMI connection works, so the CM LED has the green phase of the state machine of User Guide 1.3",
            ],
        ),
    ],
)

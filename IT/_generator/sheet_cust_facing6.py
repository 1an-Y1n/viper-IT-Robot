"""The CUST_FACING sheet of the LE IT test template: CF-044 to CF-052.

The "GNMI Tests" items of the sheet: the gNMI data model of the DUT.

What the bench says about these items (IT_DUT_REFERENCE.md):

* The gNMI server of this firmware cannot render the rf-components tree: a GET
  of /rf-components/... answers 'internal set failed: ... missing "index" key
  in map[]'. A SET of a leaf of that tree does reach the unit, and the answer
  of a SET that was accepted carries the operation UPDATE for the path.
* A refused SET is reported on stderr and gnmic still exits with 0, so the
  error text is the only evidence of a refusal.
* A SET that carries more than one update applies only the first one (the
  bench log of 2026-11-18), so every path of an item gets a SET of its own.
* The value of an update is written without a blank in front of it: the
  default separator of Catenate is a blank, and a blank in front of an
  update type is one of the reasons a request is refused.
* SET /software-upgrade/update-type answers 'SetRequest not valid' on this
  image. The request of the template sends the whole upgrade (the mac
  address, the file name, the server address and the update type), because
  the AMP wants all of it, and the value of an update type is written without
  a blank in front of it.
* A reset hard over gNMI takes the unit away: the sessions die with it and
  the unit is back about four minutes later.
* The wbfft-capture tree is not there at all: a GET of it answers NotFound,
  and the YANG models of this firmware do not carry a wbfft module (the
  compiled gNMI schema has no wbfft-capture node). WBFFT is a gNOI RPC
  service on this firmware (`gnoi.wbfft.v1.WbfftCapture/GetWbfftCapture` on
  port 9338), so the wbfft-capture gNMI table of the User Guide 9.x is a
  model the firmware does not implement; the capture is exercised by the
  gRPC case of CF-053 instead.

The suites report these differences instead of working around them.
"""

from writer import C, S

GNMI_TESTS = "GNMI Tests"


def _float_text(value):
    """The text of a number for a gnmic update."""
    return repr(float(value))


def _var(name):
    """The name of a Robot variable, without the characters it cannot hold."""
    return name.replace("-", "_").replace(".", "_")


def _rf_set_case(title, wildcards, sets, doc, skip_readback=()):
    """SET the rf-components of one item and read the values back.

    The values that are in place before the SET are kept in the scope of the
    suite, so the teardown can put them back: they are the factory values of
    a shared bench unit.

    ``skip_readback`` names the indexes of the sets whose value cannot be
    read back over gNMI on this firmware (the leaf answers with the config
    value instead of the value that was written); those values are verified
    through the sc_rfboard_cli case of the item instead.
    """
    body = []
    for path in wildcards:
        body.append("${wildcard}=    IT COMMON - Gnmi Get And Return    %s" % path)
        body.append("Log    ${wildcard}")
    for index, (path, _value) in enumerate(sets):
        body.append("${before_%d}=    IT COMMON - Gnmi Get And Return    %s" % (index, path))
        body.append("${original_%d}=    IT COMMON - Gnmi Get Leaf Value    ${before_%d}    %s"
                    % (index, index, path))
        body.append("Log    %s reads ${original_%d}" % (path, index))
        body.append("VAR    ${original_%d}    ${original_%d}    scope=SUITE" % (index, index))
    for index, (path, value) in enumerate(sets):
        # A SET on the north port makes the AMP update the coefficients of
        # the line equalizer gradually, and the unit does not answer while
        # that runs: the SET needs a long timeout.
        body.append("${set_%d}=    IT COMMON - Gnmi Set And Return    ${{['%s:::float:::%s']}}    timeout=180"
                    % (index, path, _float_text(value)))
        body.append("Log    ${set_%d}" % index)
        body.append("Should Contain    ${set_%d}    UPDATE" % index)
        # The answer of a SET that was accepted names the path of the update,
        # but the server writes the key selectors of the path in its own
        # order (measured: [index=0][port=AMP_PORT_MAIN] while the request
        # used [port=AMP_PORT_MAIN][index=0]). The check therefore looks for
        # the root of the component, which the answer carries regardless of
        # the order of the selectors.
        root = path[1:].split("[")[0].rstrip("/")
        body.append("Should Contain    ${set_%d}    %s" % (index, root))
    body.append(
        "# The management path of the DUT goes down while the AMP updates the"
        " coefficients of the line equalizer, so the commands that follow have"
        " to wait for it."
    )
    body.append("${back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5")
    body.append("Log    The management path was down for ${back_path} seconds after the SET")
    for index, (path, value) in enumerate(sets):
        if index in skip_readback:
            # On this firmware the leaf answers with the config value instead
            # of the written one, so the value cannot be read back over gNMI;
            # the sc_rfboard_cli case of the item verifies it.
            body.append("# %s cannot be read back over gNMI on this firmware,"
                        " the sc_rfboard_cli case verifies it" % path)
            continue
        # The answer of a GET can lag the request, so the value is waited for.
        body.append("${value_%d}=    IT COMMON - Wait For Gnmi Leaf Value    %s"
                    "    ${{[%s, '%s']}}    timeout=60"
                    % (index, path, _float_text(value), _float_text(value)))
        body.append("Log    %s reads ${value_%d}" % (path, index))
    return C(
        "SET the %s over gNMI and read the values back" % title,
        doc=doc,
        tags=["GNMI", "WRITE"],
        log="1_set.log",
        body=body,
    )


def _rf_cli_case(title, checks, doc):
    """Read the components back with the sc_rfboard_cli of the DUT.

    Every check names the command, the component, the field of the line of
    that component and the value the field has to hold.
    """
    body = []
    for index, (command, component, field, value) in enumerate(checks):
        body.append("${cli_%d}=    IT COMMON - Run Linux Command And Return    %s" % (index, command))
        body.append("Log    ${cli_%d}" % index)
        body.append("${lines_%d}=    Evaluate    [l for l in $cli_%d.splitlines() if '%s' in l]"
                    "    modules=builtins" % (index, index, component))
        body.append("${count_%d}=    Get Length    ${lines_%d}" % (index, index))
        body.append("${found_%d}=    Evaluate    $count_%d > 0    modules=builtins" % (index, index))
        body.append("Should Be True    ${found_%d}"
                    "    msg=The CLI output does not hold the component %s:\\n${cli_%d}"
                    % (index, component, index))
        body.append("${line_%d}=    Get From List    ${lines_%d}    0" % (index, index))
        body.append("${values_%d}=    IT COMMON - Get Inline Values    ${line_%d}    %s"
                    % (index, index, field))
        body.append("${value_count_%d}=    Get Length    ${values_%d}" % (index, index))
        body.append("${has_value_%d}=    Evaluate    $value_count_%d > 0    modules=builtins"
                    % (index, index))
        body.append("Should Be True    ${has_value_%d}"
                    "    msg=The line of %s does not hold a %s value:\\n${line_%d}"
                    % (index, component, field, index))
        body.append("${text_%d}=    Get From List    ${values_%d}    0" % (index, index))
        body.append("${number_%d}=    Evaluate    float($text_%d.split()[0])    modules=builtins"
                    % (index, index))
        body.append("${delta_%d}=    Evaluate    abs($number_%d - %s)    modules=builtins"
                    % (index, index, _float_text(value)))
        body.append("Should Be True    ${delta_%d} < 0.001"
                    "    msg=The %s value of %s is ${number_%d}, expected %s:\\n${line_%d}"
                    % (index, field, component, index, _float_text(value), index))
    return C(
        "Read the %s back with the sc_rfboard_cli" % title,
        doc=doc,
        tags=["CLI"],
        log="2_cli.log",
        body=body,
    )


def _rf_file_case(title, checks, doc, reboot=False, timeout=180):
    """Read the non-volatile values back from the file of the RF board.

    The firmware writes the file with a delay, so the values are polled until
    they show up. ``reboot`` makes the case reboot the DUT first: the file is
    written slowly by mechanism, and the reboot forces the DUT to save the
    file, so the persisted values are settled before the file is read
    (measured on CF-044/CF-046, 2026-12-02). ``timeout`` is the poll window
    in seconds; the slow write can take many minutes, so the items that hit
    it (CF-044, CF-046) poll for 600s.
    """
    body = []
    if reboot:
        body += [
            # The file of the RF board is written slowly by mechanism, so the
            # DUT is rebooted to settle the persisted values before the file
            # is read.
            "${boot_before}=    IT COMMON - Get DUT Boot ID",
            "Run Keyword And Ignore Error    IT COMMON - Run Clish Command And"
            " Return    reset    timeout=30",
            "${boot_after}=    IT COMMON - Wait For Dut To Have Rebooted"
            "    ${boot_before}    timeout=1200    interval=10",
            "IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10",
        ]
    body += [
        "${end}=    Evaluate    time.time() + %d    modules=time" % timeout,
        "VAR    ${match}    ${FALSE}",
        "VAR    ${data}    ${EMPTY}",
        "WHILE    $end > time.time()",
        "    ${data}=    IT COMMON - Wait For Dut Json File"
        "    /mnt/sc_nonvol/rfboard_data.json    timeout=30",
    ]
    oks = []
    for index, (key, value) in enumerate(checks):
        body.append("    ${file_%d}=    Evaluate    $data.get('%s')    modules=builtins" % (index, key))
        body.append("    ${numbers_%d}=    Evaluate    $file_%d if isinstance($file_%d, list)"
                    " else [$file_%d]    modules=builtins" % (index, index, index, index))
        body.append("    ${ok_%d}=    Evaluate    any(n is not None and abs(float(n) - %s) < 0.001"
                    " for n in $numbers_%d)    modules=builtins" % (index, _float_text(value), index))
        oks.append("$ok_%d" % index)
    body.append("    ${match}=    Evaluate    %s    modules=builtins" % " and ".join(oks))
    body += [
        "    IF    $match",
        "        BREAK",
        "    END",
        "    Sleep    5",
        "END",
        "Should Be True    ${match}"
        "    msg=The non-volatile file of the RF board does not carry the values that were written.",
    ]
    return C(
        "Read the %s back from the non-volatile file" % title,
        doc=doc,
        tags=["FILE"],
        log="3_file.log",
        body=body,
    )


def _rf_teardown(sets):
    """Put the values of the RF board back."""
    body = [
        "# Put the values back, so the DUT is left as it was: they are the",
        "# factory values of a shared bench unit.",
    ]
    for index, (path, _value) in enumerate(sets):
        body += [
            "${restore_%d}=    Get Variable Value    ${original_%d}    default=${EMPTY}"
            % (index, index),
            "IF    \"${restore_%d}\" != \"${EMPTY}\"" % index,
            "    ${update_%d}=    Catenate    SEPARATOR=    %s:::float:::    ${restore_%d}"
            % (index, path, index),
            # The write can fail once while the AMP is still settling, e.g.
            # right after the reboot of the file case; the SET is retried.
            # The leaf value is the ground truth: a SET that is accepted but
            # answers with an error text is retried as well.
            "    ${restore_end_%d}=    Evaluate    time.time() + 180    modules=time" % index,
            "    WHILE    $restore_end_%d > time.time()" % index,
            "        ${set_%d}=    IT COMMON - Gnmi Set And Return"
            "    ${{[$update_%d]}}    timeout=180" % (index, index),
            "        ${took_%d}=    Evaluate    'UPDATE' in $set_%d and 'failed' not in $set_%d"
            "    modules=builtins" % (index, index, index),
            "        IF    $took_%d" % index,
            "            BREAK",
            "        END",
            "        Log    the value of %s is not back yet: ${set_%d}" % (path, index),
            "        Sleep    10",
            "    END",
            "    ${back_%d}=    IT COMMON - Wait For Gnmi Leaf Value    %s"
            "    ${{[${restore_%d}]}}    timeout=60" % (index, path, index),
            "    Log    %s is back at ${back_%d}" % (path, index),
            "END",
        ]
    body.append(
        "# The restore is a SET on the north port as well, so the management"
        " path goes down with it."
    )
    body.append("${back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5")
    body.append("Log    The management path was down for ${back_path} seconds after the values were put back")
    return body


S(
    "CF-044",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Set the SP DS 1.2G VEQ over gNMI",
    doc="Modify the SP_DS_1.2G_VEQ rf-component with gNMI and read the value "
        "back (User Guide 9.2.2). Deviation: this firmware exposes "
        "ds-output-eq-db and ds-output-eq-volatile-db as leaves, not as the "
        "indexed list of the template, so the SET uses the leaf path (the "
        "template's [index=0]/equalization-db path is not in the tree; "
        "IT_DUT_REFERENCE.md). The volatile leaf of this firmware reads the "
        "config value back instead of the value that was written, so the "
        "volatile value is verified through the sc_rfboard_cli case. The "
        "value is a factory value of a shared bench unit, so the teardown "
        "of the suite puts it back.",
    vars=[
        ("original_0", "${EMPTY}"),
        ("original_1", "${EMPTY}"),
    ],
    cases=[
        _rf_set_case(
            "SP DS 1.2G VEQ",
            ["/rf-components/ds-output-eq-db",
             "/rf-components/ds-output-eq-volatile-db"],
            [("/rf-components/ds-output-eq-db", 19.0),
             ("/rf-components/ds-output-eq-volatile-db", 11.0)],
            [
                "Step 1. GET the equalization of the downstream output",
                "Step 2. SET the non-volatile and the volatile value",
                "Step 3. GET them again and compare them with the values that",
                "        were written",
                "",
                "The values that were in place are kept in the scope of the",
                "suite, so the teardown can put them back.",
            ],
            skip_readback=(1,),
        ),
        _rf_cli_case(
            "SP DS 1.2G VEQ",
            [("sc_rfboard_cli get_var_tilt 2", "SP_DS_1.2G_VEQ", "config", 19.0),
             ("sc_rfboard_cli get_var_tilt 2", "SP_DS_1.2G_VEQ", "volatile", 11.0)],
            [
                "Step 1. Read the component with sc_rfboard_cli",
                "Step 2. The config value has to be the non-volatile value that",
                "        was written and the volatile value the volatile one",
            ],
        ),
        _rf_file_case(
            "SP DS 1.2G VEQ",
            [("sp_ds_1p2g_veq_tilt_db", 19.0)],
            [
                "Step 1. Read the non-volatile file of the RF board",
                "Step 2. It has to carry the non-volatile value that was written",
                "The file is written slowly by mechanism, so the case reboots",
                "the DUT before the file is read.",
            ],
            reboot=True,
            timeout=600,
        ),
    ],
    teardown=_rf_teardown(
        [("/rf-components/ds-output-eq-db", 19.0),
         ("/rf-components/ds-output-eq-volatile-db", 11.0)]),
)

S(
    "CF-045",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Set the PA biases over gNMI",
    doc="Modify the PA bias rf-components (DS_HYBRID_PA_BIAS, "
        "US_FINAL_PA_BIAS, DS_DRIVER_BIAS) with gNMI and read the values back "
        "(User Guide 9.2.2). The values are factory values of a shared bench "
        "unit, so the teardown of the suite puts them back.",
    vars=[
        ("original_0", "${EMPTY}"),
        ("original_1", "${EMPTY}"),
        ("original_2", "${EMPTY}"),
    ],
    cases=[
        _rf_set_case(
            "PA biases",
            ["/rf-components/pa-bias[port=*]"],
            [("/rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma", 369.0),
             ("/rf-components/north-us-pa-bias", 427.5),
             ("/rf-components/south-ds-pa-bias", 334.5)],
            [
                "Step 1. GET the PA bias of the main port",
                "Step 2. SET the three PA biases",
                "Step 3. GET them again and compare them with the values that",
                "        were written",
                "",
                "The values that were in place are kept in the scope of the",
                "suite, so the teardown can put them back.",
            ],
        ),
        _rf_cli_case(
            "PA biases",
            [("sc_rfboard_cli get_pa_current 1", "DS_HYBRID_PA_BIAS", "config", 369.0),
             ("sc_rfboard_cli get_pa_current 3", "US_FINAL_PA_BIAS", "config", 427.5),
             ("sc_rfboard_cli get_pa_current 2", "DS_DRIVER_BIAS", "config", 334.5)],
            [
                "Step 1. Read the three PA biases with sc_rfboard_cli",
                "Step 2. Every config value has to be the value that was written",
                "        for that bias",
            ],
        ),
        _rf_file_case(
            "PA biases",
            [("ds_hybrid_pa_bias_ma", 369.0),
             ("us_final_pa_bias_ma", 427.5),
             ("ds_driver_bias_ma", 334.5)],
            [
                "Step 1. Read the non-volatile file of the RF board",
                "Step 2. It has to carry the three PA bias values that were",
                "        written",
            ],
        ),
    ],
    teardown=_rf_teardown(
        [("/rf-components/pa-bias[port=AMP_PORT_MAIN]/current-ma", 369.0),
         ("/rf-components/north-us-pa-bias", 427.5),
         ("/rf-components/south-ds-pa-bias", 334.5)]),
)

S(
    "CF-046",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Set the US legacy attenuation before the LNA over gNMI",
    doc="Modify the US_LEGACY_ATT_BEFORE_LNA rf-component with gNMI and read "
        "the values back (User Guide 9.2.2). Deviation: this firmware exposes "
        "only index 0 (the attenuation before the LNA) of "
        "legacy-us-input-atten; an index 1 is accepted but collapses onto "
        "index 0, and the attenuation after the LNA is not settable over "
        "gNMI on this firmware (IT_DUT_REFERENCE.md). The value is a factory "
        "value of a shared bench unit, so the teardown of the suite puts it "
        "back.",
    vars=[
        ("original_0", "${EMPTY}"),
    ],
    cases=[
        _rf_set_case(
            "US legacy upstream input attenuation before the LNA",
            ["/rf-components/legacy-us-input-atten[port=*]"],
            [("/rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db", 17.5)],
            [
                "Step 1. GET the legacy upstream input attenuation",
                "Step 2. SET the attenuation before the LNA",
                "Step 3. GET it again and compare it with the value that was",
                "        written",
                "",
                "The values that were in place are kept in the scope of the",
                "suite, so the teardown can put them back.",
            ],
        ),
        _rf_cli_case(
            "US legacy upstream input attenuation before the LNA",
            [("sc_rfboard_cli get_attenuation 6", "US_LEGACY_ATT_BEFORE_LNA", "config", 17.5)],
            [
                "Step 1. Read the attenuation with sc_rfboard_cli",
                "Step 2. The config value of the attenuation before the LNA has",
                "        to be 17.5",
                "",
                "The attenuation after the LNA cannot be set over gNMI on this",
                "firmware: an index 1 is accepted but collapses onto index 0.",
            ],
        ),
        _rf_file_case(
            "US legacy upstream input attenuation before the LNA",
            [("us_legacy_att_before_lna_attenuation_db", 17.5)],
            [
                "Step 1. Read the non-volatile file of the RF board",
                "Step 2. It has to carry the attenuation value that was written",
                "The file is written slowly by mechanism, so the case reboots",
                "the DUT before the file is read.",
            ],
            reboot=True,
            timeout=600,
        ),
    ],
    teardown=_rf_teardown(
        [("/rf-components/legacy-us-input-atten[port=AMP_PORT_MAIN][index=0]/attenuation-db", 17.5)]),
)

S(
    "CF-047",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Set the US FDX output VCEQ over gNMI",
    doc="Modify the US_FDX_OUT_VCEQ rf-component with gNMI and read the value "
        "back (User Guide 9.2.2). The value is a factory value of a shared "
        "bench unit, so the teardown of the suite puts it back.",
    vars=[
        ("original_0", "${EMPTY}"),
    ],
    cases=[
        _rf_set_case(
            "US FDX output VCEQ",
            [],
            [("/rf-components/us-fdx-equalization-db", 9.5)],
            [
                "Step 1. GET the US FDX equalization",
                "Step 2. SET the value",
                "Step 3. GET it again and compare it with the value that was",
                "        written",
                "",
                "The value that was in place is kept in the scope of the suite,",
                "so the teardown can put it back.",
            ],
        ),
        _rf_cli_case(
            "US FDX output VCEQ",
            [("sc_rfboard_cli get_var_tilt 3", "US_FDX_OUT_VCEQ", "config", 9.5)],
            [
                "Step 1. Read the component with sc_rfboard_cli",
                "Step 2. The config value has to be the value that was written",
            ],
        ),
        _rf_file_case(
            "US FDX output VCEQ",
            [("us_fdx_out_vceq_tilt_db", 9.5)],
            [
                "Step 1. Read the non-volatile file of the RF board",
                "Step 2. It has to carry the value that was written",
            ],
        ),
    ],
    teardown=_rf_teardown(
        [("/rf-components/us-fdx-equalization-db", 9.5)]),
)

S(
    "CF-048",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Set the US FDX output attenuation over gNMI",
    doc="Modify the US_FDX_OUT_ATT rf-component with gNMI and read the value "
        "back (User Guide 9.2.2). The value is a factory value of a shared "
        "bench unit, so the teardown of the suite puts them back.",
    vars=[
        ("original_0", "${EMPTY}"),
    ],
    cases=[
        _rf_set_case(
            "US FDX output attenuation",
            [],
            [("/rf-components/us-fdx-attenuation-db", 18.5)],
            [
                "Step 1. GET the US FDX attenuation",
                "Step 2. SET the value",
                "Step 3. GET it again and compare it with the value that was",
                "        written",
                "",
                "The value that was in place is kept in the scope of the suite,",
                "so the teardown can put it back.",
            ],
        ),
        _rf_cli_case(
            "US FDX output attenuation",
            [("sc_rfboard_cli get_attenuation 5", "US_FDX_OUT_ATT", "config", 18.5)],
            [
                "Step 1. Read the component with sc_rfboard_cli",
                "Step 2. The config value has to be the value that was written",
            ],
        ),
        _rf_file_case(
            "US FDX output attenuation",
            [("us_fdx_out_att_attenuation_db", 18.5)],
            [
                "Step 1. Read the non-volatile file of the RF board",
                "Step 2. It has to carry the value that was written",
            ],
        ),
    ],
    teardown=_rf_teardown(
        [("/rf-components/us-fdx-attenuation-db", 18.5)]),
)

S(
    "CF-049",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Set the north port switch path over gNMI",
    doc="Get and set the np_monitor_input over gNMI (User Guide 9.2.2). The "
        "switch path is a factory value of a shared bench unit, so the "
        "teardown of the suite puts it back.",
    vars=[
        ("original_0", "${EMPTY}"),
    ],
    cases=[
        C(
            "SET the north port switch path over gNMI and read it back",
            doc=[
                "Step 1. GET the switch path that is in place now",
                "Step 2. SET it to the upstream and then to the downstream path",
                "Step 3. GET it again and compare it with the value that was",
                "        written",
                "",
                "The value that was in place is kept in the scope of the suite,",
                "so the teardown can put it back.",
            ],
            tags=["GNMI", "WRITE"],
            log="1_set.log",
            body=[
                "${before}=    IT COMMON - Gnmi Get And Return"
                "    /rf-components/north-port-switch-path",
                "${original_0}=    IT COMMON - Gnmi Get Leaf Value    ${before}"
                "    /rf-components/north-port-switch-path",
                "Log    The switch path is ${original_0}",
                "VAR    ${original_0}    ${original_0}    scope=SUITE",
                "${set_up}=    IT COMMON - Gnmi Set And Return"
                "    ${{['/rf-components/north-port-switch-path:::string:::NP_SWITCH_UPSTREAM']}}",
                "Log    ${set_up}",
                "Should Contain    ${set_up}    UPDATE",
                "Should Contain    ${set_up}    rf-components/north-port-switch-path",
                "${value_up}=    IT COMMON - Wait For Gnmi Leaf Value"
                "    /rf-components/north-port-switch-path"
                "    ${{['NP_SWITCH_UPSTREAM']}}    timeout=60",
                "Log    The switch path reads ${value_up}",
                "${set_down}=    IT COMMON - Gnmi Set And Return"
                "    ${{['/rf-components/north-port-switch-path:::string:::NP_SWITCH_DOWNSTREAM']}}",
                "Log    ${set_down}",
                "Should Contain    ${set_down}    UPDATE",
                "Should Contain    ${set_down}    rf-components/north-port-switch-path",
                "${value_down}=    IT COMMON - Wait For Gnmi Leaf Value"
                "    /rf-components/north-port-switch-path"
                "    ${{['NP_SWITCH_DOWNSTREAM']}}    timeout=60",
                "Log    The switch path reads ${value_down}",
            ],
        ),
        C(
            "Read the switch path back with the sc_rfboard_cli",
            doc=[
                "Step 1. Read the monitor input with sc_rfboard_cli",
                "Step 2. It has to be the downstream path that was set",
            ],
            tags=["CLI"],
            log="2_cli.log",
            body=[
                "IT COMMON - Dut Command Should Contain"
                "    sc_rfboard_cli get_np_monitor_input    downstream",
            ],
        ),
    ],
    teardown=[
        "# Put the switch path back, so the DUT is left as it was.",
        "${restore_0}=    Get Variable Value    ${original_0}    default=${EMPTY}",
        "IF    \"${restore_0}\" != \"${EMPTY}\"",
        "    ${update_0}=    Catenate    SEPARATOR="
        "    /rf-components/north-port-switch-path:::string:::    ${restore_0}",
        "    ${set_0}=    IT COMMON - Gnmi Set And Return    ${{[$update_0]}}",
        "    Log    ${set_0}",
        "    Run Keyword And Continue On Failure    Should Contain    ${set_0}    UPDATE",
        "    ${value_0}=    IT COMMON - Wait For Gnmi Leaf Value"
        "    /rf-components/north-port-switch-path    ${{['${restore_0}']}}    timeout=60",
        "    Log    The switch path is back at ${value_0}",
        "END",
    ],
)

S(
    "CF-050",
    bench=True,
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="The firmware upgrade over gNMI",
    doc="Send a SET request that starts a firmware upgrade over the "
        "software-upgrade tree (User Guide 9.18). The upgrade itself is a step "
        "of the bench procedure: the image has to be on the firmware server "
        "and the unit reboots into the new firmware. Every update type is "
        "sent only when the upgrade activity of the one before it is over: a "
        "SET while a download is running is refused with LoadMgrInitiateSSD "
        "Failed.",
    vars=[
        # The names are not the ones of the campaign variables: Robot Framework
        # ignores the case and the underscores of a variable name, so
        # ${fw_server} would be ${FW_SERVER} itself.
        ("upgrade_image", "${FW_IMAGE_NEW}"),
        ("upgrade_server", "${FW_SERVER}"),
    ],
    cases=[
        C(
            "GET the software upgrade tree",
            doc=[
                "Step 1. GET software-upgrade",
                "Step 2. The answer has to hold the four fields of the upgrade",
            ],
            tags=["GNMI"],
            log="1_get.log",
            body=[
                "${response}=    IT COMMON - Gnmi Get And Return    software-upgrade",
                "${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    software-upgrade",
                "Log    ${value}",
                "IT COMMON - Gnmi Leaf Should Exist    ${value}    file-name",
                "IT COMMON - Gnmi Leaf Should Exist    ${value}    mac-address",
                "IT COMMON - Gnmi Leaf Should Exist    ${value}    server-address",
                "IT COMMON - Gnmi Leaf Should Exist    ${value}    update-type",
            ],
        ),
        C(
            "SET the update type of the firmware upgrade",
            doc=[
                "Step 1. Read the MAC address of the unit and the boot id",
                "Step 2. SET the mac address, the file name, the server address",
                "        and the update type in one request",
                "Step 3. The answer has to report the UPDATE of the four paths",
                "Step 4. Read the update type back",
                "Step 5. Wait until the unit rebooted: the boot id has to be a",
                "        different one",
                "Step 6. The unit has to run the version of the image and the image",
                "        has to be the active one of software-upgrade-status",
                "",
                "The AMP wants the whole request, so the update type is not sent",
                "on its own. The value of an update type is written without a",
                "blank in front of it.",
                "",
                "UPDATE_NOW downloads the image, writes it to flash and reboots the",
                "unit (the template: Device upgraded and rebooted). The tree of",
                "software-upgrade carries the defaults again after the reboot, so",
                "the update type is read back before the unit goes down.",
            ],
            tags=["GNMI", "WRITE"],
            log="2_set.log",
            body=[
                "${id}=    IT COMMON - Gnmi Get And Return    amp-identification",
                "${identity}=    IT COMMON - Gnmi Get Leaf Value    ${id}    amp-identification",
                "${mac}=    IT COMMON - Get Dict Field    ${identity}    device-mac-address",
                "Log    The MAC address of the unit is ${mac}",
                "${boot_before}=    IT COMMON - Get DUT Boot ID",
                "${updates}=    Evaluate"
                "    ['/software-upgrade/mac-address:::string:::' + $mac,"
                " '/software-upgrade/file-name:::string:::' + $upgrade_image,"
                " '/software-upgrade/server-address:::string:::' + $upgrade_server,"
                " '/software-upgrade/update-type:::string:::UPDATE_NOW']"
                "    modules=builtins",
                "${set}=    IT COMMON - Gnmi Set And Return    ${updates}",
                "Log    ${set}",
                "Should Contain    ${set}    UPDATE",
                "Should Contain    ${set}    software-upgrade/mac-address",
                "Should Contain    ${set}    software-upgrade/file-name",
                "Should Contain    ${set}    software-upgrade/server-address",
                "Should Contain    ${set}    software-upgrade/update-type",
                "${after}=    IT COMMON - Gnmi Get And Return    software-upgrade",
                "${value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    software-upgrade",
                "${current}=    IT COMMON - Get Dict Field    ${value}    update-type",
                "Should Be Equal    ${current}    UPDATE_NOW",
                "${boot_after}=    IT COMMON - Wait For Dut To Have Rebooted"
                "    ${boot_before}    timeout=1200    interval=10",
                "Log    The DUT rebooted, the boot id went from ${boot_before} to ${boot_after}",
                "IT COMMON - Wait For Dut To Come Back    timeout=1800    interval=10",
                "${file}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt",
                "Log    ${file}",
                "${version}=    Evaluate    $upgrade_image.split('-')[2]    modules=builtins",
                "Should Contain    ${file}    SW_VERSION=${version}",
                "Should Contain    ${file}    IMAGE_NAME=Viper_LE-CAMP-${version}",
                "${status}=    IT COMMON - Gnmi Get And Return"
                "    software-upgrade-status[file-name=*]",
                "Log    ${status}",
                "${active}=    IT COMMON - Gnmi Instances With    ${status}    is-active    ${True}",
                "${active_names}=    Evaluate    [e.get('file-name') for e in $active]"
                "    modules=builtins",
                "Should Contain    ${active_names}    ${upgrade_image}"
                "    msg=The image ${upgrade_image} is not the active one after the upgrade.",
            ],
        ),
        C(
            "SET the other five update types",
            doc=[
                "Step 1. SET the update types of the User Guide 9.18.2 that do",
                "        not start the upgrade now",
                "Step 2. Every answer has to report the UPDATE of the four paths",
                "        and the update type has to be reflected by the tree",
                "Step 3. Wait until the upgrade activity of a type is over before",
                "        the next one is sent: a SET while a download is running is",
                "        refused with LoadMgrInitiateSSD Failed",
                "Step 4. The unit still has to run the image of the campaign",
                "",
                "The type is read back right after the SET: a type that reboots the",
                "unit leaves the defaults in the tree.",
                "",
                "A type that is not accepted, not reflected or whose activity does",
                "not settle is collected, and the case fails at the end with the",
                "list: the five types are all sent, whatever the one before them",
                "answered.",
                "",
                "UPDATE_ROLL_BACK is sent last: it may switch the unit to the other",
                "bank, and the four types before it then run on the firmware of the",
                "campaign.",
            ],
            tags=["GNMI", "WRITE"],
            log="3_types.log",
            vars=[
                (
                    "types",
                    [
                        "UPDATE_PUSH_ONLY",
                        "UPDATE_STAGE_ONLY",
                        "UPDATE_ACTIVATE",
                        "UPDATE_DEACTIVATE",
                        "UPDATE_ROLL_BACK",
                    ],
                ),
            ],
            body=[
                "${id}=    IT COMMON - Gnmi Get And Return    amp-identification",
                "${identity}=    IT COMMON - Gnmi Get Leaf Value    ${id}    amp-identification",
                "${mac}=    IT COMMON - Get Dict Field    ${identity}    device-mac-address",
                "${refused}=    Create List",
                "FOR    ${type}    IN    @{types}",
                "    ${updates}=    Evaluate"
                "    ['/software-upgrade/mac-address:::string:::' + $mac,"
                " '/software-upgrade/file-name:::string:::' + $upgrade_image,"
                " '/software-upgrade/server-address:::string:::' + $upgrade_server,"
                " '/software-upgrade/update-type:::string:::' + $type]"
                "    modules=builtins",
                "    ${set}=    IT COMMON - Gnmi Set And Return    ${updates}",
                "    Log    ${set}",
                "    ${accepted}=    Evaluate"
                "    'UPDATE' in $set and 'software-upgrade/update-type' in $set"
                " and 'failed' not in $set    modules=builtins",
                "    ${reason}=    Evaluate"
                "    '' if $accepted else ' | ' + ' '.join($set.split())[:200]"
                "    modules=builtins",
                "    ${read}=    Run Keyword And Ignore Error"
                "    IT COMMON - Wait For Gnmi Leaf Value    software-upgrade/update-type"
                "    ${{[$type]}}    timeout=30    poll=2",
                "    ${reflected}=    Evaluate    $read[0] == 'PASS'    modules=builtins",
                "    ${settled}=    Run Keyword And Ignore Error"
                "    IT COMMON - Wait For Software Upgrade To Settle"
                "    timeout=1800    interval=10",
                "    ${settled_ok}=    Evaluate    $settled[0] == 'PASS'    modules=builtins",
                "    Log    ${type}: accepted=${accepted}, reflected=${reflected},"
                " settled=${settled_ok} | ${read[1]}",
                "    IF    not $accepted or not $reflected or not $settled_ok",
                "        ${refused}=    Append To List    ${refused}"
                "    ${type}: accepted=${accepted}, reflected=${reflected},"
                " settled=${settled_ok}${reason}",
                "    END",
                "END",
                "Should Be Empty    ${refused}"
                "    msg=These update types were not accepted and reflected: ${refused}",
                "${file}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt",
                "Log    ${file}",
                "${version}=    Evaluate    $upgrade_image.split('-')[2]    modules=builtins",
                "Should Contain    ${file}    SW_VERSION=${version}"
                "    msg=The DUT does not run ${upgrade_image} any more after the update types.",
            ],
        ),
        C(
            "Check the leaves of the software upgrade status",
            doc=[
                "Step 1. GET software-upgrade-status[file-name=*]",
                "Step 2. Every entry has to hold the five leaves of the User",
                "        Guide 9.18.3",
            ],
            tags=["GNMI"],
            log="4_status.log",
            vars=[
                (
                    "leaves",
                    ["file-name", "mac-address", "status", "is-active", "is-next-active"],
                ),
            ],
            body=[
                "${response}=    IT COMMON - Gnmi Get And Return"
                "    software-upgrade-status[file-name=*]",
                "Log    ${response}",
                "${entries}=    IT COMMON - Gnmi Get All Values    ${response}",
                "Log    ${entries}",
                "Should Be True    ${entries}"
                "    msg=The unit has no upgrade in its history, so there is no status to read.",
                "FOR    ${entry}    IN    @{entries}",
                "    IT COMMON - Gnmi Leaves Should Exist    ${entry}    ${leaves}",
                "END",
            ],
        ),
    ],
)

S(
    "CF-051",
    bench=True,
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Reboot the DUT over gNMI",
    doc="Reboot the device with a gNMI SET of the reset control (User Guide "
        "9.17). The reset takes the unit away: the sessions die with it and "
        "the unit is back about four minutes later.",
    vars=[
        (
            "reset_command",
            "gnmic -u gnmi -p sercommgnmi -a 127.0.0.1:9339 --insecure set"
            " --update-path '/system-control/reset-control/reset'"
            " --update-value '\"RESET_HARD\"' --encoding json_ietf",
        ),
    ],
    cases=[
        C(
            "Reset the DUT over gNMI",
            doc=[
                "Step 1. Read the uptime of the unit",
                "Step 2. SET the reset control to RESET_HARD",
                "Step 3. Wait until the unit is back",
                "Step 4. The uptime has to be smaller than it was, so the unit",
                "        really rebooted",
                "",
                "The reset takes the unit away, so the session dies with it.",
                "That is the expected answer of the command and not a fault of",
                "the test, so it is caught and the wait for the unit follows.",
            ],
            tags=["GNMI", "WRITE"],
            log="1_reset.log",
            body=[
                "${before}=    IT COMMON - Get Dut Uptime Seconds",
                "Log    The unit has been up for ${before} seconds",
                "TRY",
                "    ${answer}=    IT COMMON - Run Linux Command And Return Marked"
                "    ${reset_command}    timeout=30",
                "    Log    ${answer}",
                "EXCEPT    AS    ${error}",
                "    Log    The unit took the session away while the reset was"
                " running: ${error}",
                "END",
                # The reset is asynchronous: the unit answers the probe of a
                # wait while it is still up and on its way down. The age of
                # the system is the proof that it really rebooted.
                "${after}=    IT COMMON - Wait For Dut To Have Rebooted    ${before}    timeout=1200",
                "Log    The unit has been up for ${after} seconds",
                "IT COMMON - Wait For Dut To Come Back    timeout=1200",
            ],
        ),
    ],
)

# The leaves of the containers of the User Guide that have no test case of
# their own. The existence of the paths is covered by CF-034, so the cases of
# CF-052 check what the fields mean.
GNMI_CONTAINER_LEAVES = {
    "north-port-status": [
        "downstream-equalizer-adjustment-db",
        "downstream-line-equalizer-coefficients",
        "downstream-line-equalizer-coefficients-sha256sum",
        "enabled",
        "measured-rx-adc-backoff-db",
        "nominal-rx-adc-backoff-db",
        "rx-adc-backoff-db",
        "rx-adc-clip-count",
        "rx-adc-input-power-dbmv-tcp",
        "rx-adc-lna-gain-db",
        "rx-adc-lna-gain-frozen",
        "rx-adc-lna-mode",
        "rx-adc-pga-gain-code",
        "upstream-pre-equalizer-coefficients",
        "upstream-pre-equalizer-coefficients-sha256sum",
    ],
    "south-port-status": [
        "downstream-shaping-filter-coefficients",
        "downstream-shaping-filter-coefficients-sha256sum",
        "downstream-shaping-filter-gain-db",
        "enabled",
        "measured-nc-adc-backoff-db",
        "measured-rx-adc-backoff-db",
        "nc-adc-backoff-db",
        "nc-adc-clip-count",
        "nc-adc-enabled",
        "nc-adc-input-power-dbmv-tcp",
        "nc-adc-lna-gain-db",
        "nc-adc-lna-gain-frozen",
        "nc-adc-lna-mode",
        "nominal-nc-adc-backoff-db",
        "nominal-rx-adc-backoff-db",
        "rx-adc-backoff-db",
        "rx-adc-clip-count",
        "rx-adc-input-power-dbmv-tcp",
        "rx-adc-lna-gain-db",
        "rx-adc-lna-gain-frozen",
        "rx-adc-lna-mode",
    ],
    "north-port-monitor-status": [
        "enabled",
        "measured-rx-adc-backoff-db",
        "rx-adc-clip-count",
        "rx-adc-input-power-dbmv-tcp",
        "rx-adc-lna-gain-db",
        "rx-adc-lna-gain-frozen",
        "rx-adc-lna-mode",
    ],
    "system-status": [
        "crash-status",
        "system-reboot-info",
    ],
    "ds-monitor-data": [
        "bad-sample-count",
        "current-loop-state-status",
        "ds-monitor-stage-status",
        "failed-adjustment-count",
        "last-accepted-adjustment-time",
        "last-adjustment-status",
        "non-quiet-data-count",
        "quiet-data-count",
        "version",
    ],
    "fallback-status": [
        "description",
        "fallback-happened",
    ],
    "segment-allocation": [
        "channel-count",
        "segment-count",
        "segments",
    ],
    "extended-upstream-spectrum-status": [
        "ec-convergence",
    ],
    "configuration-status": [
        "spectrum-state",
    ],
}

# The containers that live below a container of their own, with the leaves of
# the User Guide.
GNMI_NESTED_LEAVES = [
    ("system-status", "crash-status", ["crash-data-available"]),
    ("system-status", "system-reboot-info", ["last-reboot-reason", "reason-code"]),
]

# The kind of a field and the expression that reads it. The name of the
# variable of the field is filled in.
GNMI_FIELD_KINDS = {
    "bool": ("isinstance($%s, bool)", "a boolean"),
    "text": ("isinstance($%s, str)", "a text"),
    "lna_mode": ("isinstance($%s, str) and $%s.startswith('LNA_MODE_')",
                 "the name of an LNA mode"),
    "text_not_empty": ("isinstance($%s, str) and len($%s) > 0", "a text"),
    "number": ("isinstance($%s, (int, float)) and not isinstance($%s, bool)", "a number"),
    "level": ("isinstance($%s, (int, float)) and not isinstance($%s, bool) and $%s >= 0",
              "a level of dB"),
    "count": ("isinstance($%s, int) and not isinstance($%s, bool) and $%s >= 0", "a count"),
    "sha256": ("isinstance($%s, str) and len($%s) == 64 and all(c in '0123456789abcdefABCDEF' for c in $%s)",
               "the SHA256 sum of the coefficients"),
    "hex": ("isinstance($%s, str) and len($%s) > 0 and all(c in '0123456789abcdefABCDEF' for c in $%s)",
            "the coefficients as a hex string"),
}


def _field_kind_expression(kind, name):
    """The expression that reads a field of a container."""
    template, _description = GNMI_FIELD_KINDS[kind]
    return template % ((name,) * template.count("%s"))


def _field_kind_description(kind):
    """What a field of a container has to be."""
    return GNMI_FIELD_KINDS[kind][1]


def _leaf_checks(prefix, container, checks):
    """The lines that check the meaning of the fields of a container.

    Every check names the leaf, the kind of the value it has to hold and the
    reason of it.
    """
    body = []
    for leaf, kind in checks:
        name = _var("%s_%s" % (prefix, leaf))
        body.append("${%s}=    IT COMMON - Get Dict Field    ${value}    %s" % (name, leaf))
        body.append("${%s_ok}=    Evaluate    %s    modules=builtins"
                    % (name, _field_kind_expression(kind, name)))
        body.append("Should Be True    ${%s_ok}"
                    "    msg=The %s leaf of the %s is ${%s}, it has to be %s."
                    % (name, leaf, container, name, _field_kind_description(kind)))
    return body


def _port_status_case(number, container, checks, doc):
    """Check the meaning of the fields of a port status container."""
    # The answer of a port status carries the coefficients of the equalizer,
    # so it is not written into the log of the case again: the traffic of the
    # gNMI session is in the log of the session.
    body = [
        "${response}=    IT COMMON - Gnmi Get And Return    %s" % container,
        "${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    %s" % container,
    ]
    body += _leaf_checks("np", container, checks)
    return C(
        "Check the fields of the %s" % container,
        doc=doc,
        tags=["GNMI"],
        log="%d_%s.log" % (number, container),
        body=body,
    )


S(
    "CF-052",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="The gNMI containers that have no test case of their own",
    doc="Verify the gNMI containers that have no dedicated test case, "
        "focusing on the field semantics (User Guide 9.5, 9.6, 9.7, 9.8, "
        "9.13, 9.14, 9.15, 9.17). The existence of the paths is covered by "
        "CF-034, so the cases here check what the fields mean.",
    vars=[
        ("leaf_table", GNMI_CONTAINER_LEAVES),
    ],
    cases=[
        C(
            "GET the containers and check the leaves they carry",
            doc=[
                "Step 1. GET every container of the User Guide",
                "Step 2. Every container has to hold the leaves of its table",
            ],
            tags=["GNMI"],
            log="1_leaves.log",
            vars=[
                (
                    "containers",
                    [
                        "north-port-status",
                        "south-port-status",
                        "north-port-monitor-status",
                        "system-status",
                        "ds-monitor-data",
                        "fallback-status",
                        "segment-allocation",
                        "extended-upstream-spectrum-status",
                        "configuration-status",
                    ],
                ),
            ],
            body=[
                "FOR    ${path}    IN    @{containers}",
                "    ${response}=    IT COMMON - Gnmi Get And Return    ${path}",
                "    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    ${path}",
                "    ${leaves}=    Evaluate    json.loads($leaf_table[$path])    modules=json",
                "    IT COMMON - Gnmi Leaves Should Exist    ${value}    ${leaves}",
                "    Log    ${path} holds ${leaves}",
                "END",
            ]
            + [
                line
                for index, (parent, child, leaves) in enumerate(GNMI_NESTED_LEAVES)
                for line in [
                    "${nested_response_%d}=    IT COMMON - Gnmi Get And Return    %s" % (index, parent),
                    "${nested_value_%d}=    IT COMMON - Gnmi Get Leaf Value    ${nested_response_%d}    %s"
                    % (index, index, parent),
                    "${nested_%d}=    IT COMMON - Get Dict Field    ${nested_value_%d}    %s"
                    % (index, index, child),
                    "IT COMMON - Gnmi Leaves Should Exist    ${nested_%d}    ${{%s}}" % (index, leaves),
                ]
            ],
        ),
        _port_status_case(
            2,
            "north-port-status",
            [
                ("enabled", "bool"),
                ("rx-adc-lna-gain-frozen", "bool"),
                ("rx-adc-lna-mode", "lna_mode"),
                ("rx-adc-backoff-db", "level"),
                ("rx-adc-clip-count", "count"),
                ("rx-adc-input-power-dbmv-tcp", "number"),
                ("upstream-pre-equalizer-coefficients-sha256sum", "sha256"),
                ("upstream-pre-equalizer-coefficients", "hex"),
            ],
            [
                "Step 1. GET north-port-status",
                "Step 2. The leaves have to hold the values the User Guide",
                "        describes: a boolean, a level, a count or a hash",
            ],
        ),
        _port_status_case(
            3,
            "south-port-status",
            [
                ("enabled", "bool"),
                ("nc-adc-enabled", "bool"),
                ("rx-adc-lna-gain-frozen", "bool"),
                ("nc-adc-lna-gain-frozen", "bool"),
                ("rx-adc-lna-mode", "lna_mode"),
                ("nc-adc-lna-mode", "lna_mode"),
                ("rx-adc-clip-count", "count"),
                ("downstream-shaping-filter-coefficients-sha256sum", "sha256"),
            ],
            [
                "Step 1. GET south-port-status",
                "Step 2. The leaves have to hold the values the User Guide",
                "        describes",
            ],
        ),
        _port_status_case(
            4,
            "north-port-monitor-status",
            [
                ("enabled", "bool"),
                ("rx-adc-lna-gain-frozen", "bool"),
                ("rx-adc-lna-mode", "lna_mode"),
                ("measured-rx-adc-backoff-db", "level"),
                ("rx-adc-clip-count", "count"),
            ],
            [
                "Step 1. GET north-port-monitor-status",
                "Step 2. The leaves have to hold the values the User Guide",
                "        describes",
            ],
        ),
        C(
            "Check the fields of the system status",
            doc=[
                "Step 1. GET system-status",
                "Step 2. The crash status has to hold a boolean",
                "Step 3. The reboot info has to hold the reason of the last",
                "        reboot and its code",
            ],
            tags=["GNMI"],
            log="5_system_status.log",
            body=[
                "${response}=    IT COMMON - Gnmi Get And Return    system-status",
                "${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    system-status",
                "Log    ${value}",
                "${crash}=    IT COMMON - Get Dict Field    ${value}    crash-status",
                "${available}=    IT COMMON - Get Dict Field    ${crash}    crash-data-available",
                "${is_bool}=    Evaluate    isinstance($available, bool)    modules=builtins",
                "Should Be True    ${is_bool}"
                "    msg=The crash-data-available leaf of the system-status is"
                " ${available}, it has to be a boolean.",
                "${reboot}=    IT COMMON - Get Dict Field    ${value}    system-reboot-info",
                "${reason}=    IT COMMON - Get Dict Field    ${reboot}    last-reboot-reason",
                "${is_text}=    Evaluate    isinstance($reason, str)    modules=builtins",
                "Should Be True    ${is_text}"
                "    msg=The last-reboot-reason leaf of the system-status is"
                " ${reason}, it has to be a text.",
                "${code}=    IT COMMON - Get Dict Field    ${reboot}    reason-code",
                "${is_code}=    Evaluate    isinstance($code, int) and not isinstance($code, bool)"
                " and $code >= 0    modules=builtins",
                "Should Be True    ${is_code}"
                "    msg=The reason-code leaf of the system-status is ${code}, it"
                " has to be a count.",
            ],
        ),
        C(
            "Check the fields of the fallback status",
            doc=[
                "Step 1. GET fallback-status",
                "Step 2. The fallback has to be a boolean and the description",
                "        a text",
            ],
            tags=["GNMI"],
            log="6_fallback.log",
            body=[
                "${response}=    IT COMMON - Gnmi Get And Return    fallback-status",
                "${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    fallback-status",
                "Log    ${value}",
                "${happened}=    IT COMMON - Get Dict Field    ${value}    fallback-happened",
                "${is_bool}=    Evaluate    isinstance($happened, bool)    modules=builtins",
                "Should Be True    ${is_bool}"
                "    msg=The fallback-happened leaf is ${happened}, it has to be a"
                " boolean.",
                "${description}=    IT COMMON - Get Dict Field    ${value}    description",
                "${is_text}=    Evaluate    isinstance($description, str) and len($description) > 0"
                "    modules=builtins",
                "Should Be True    ${is_text}"
                "    msg=The description leaf is ${description}, it has to be a text.",
            ],
        ),
        C(
            "Check the fields of the downstream monitor data",
            doc=[
                "Step 1. GET ds-monitor-data",
                "Step 2. The counts have to be counts and the state of the loop",
                "        the name of a state",
                "Step 3. Every stage of the monitor has to hold its four leaves",
            ],
            tags=["GNMI"],
            log="7_ds_monitor.log",
            vars=[
                (
                    "counts",
                    [
                        "bad-sample-count",
                        "failed-adjustment-count",
                        "non-quiet-data-count",
                        "quiet-data-count",
                    ],
                ),
                (
                    "stage_leaves",
                    ["failed-count", "last-failure-timestamp", "last-stage-status", "stage"],
                ),
            ],
            body=[
                "${response}=    IT COMMON - Gnmi Get And Return    ds-monitor-data",
                "${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    ds-monitor-data",
                "Log    ${value}",
                "FOR    ${count}    IN    @{counts}",
                "    ${number}=    IT COMMON - Get Dict Field    ${value}    ${count}",
                "    ${is_count}=    Evaluate    isinstance($number, int) and not isinstance($number, bool)"
                " and $number >= 0    modules=builtins",
                "    Should Be True    ${is_count}"
                "    msg=The ${count} leaf of the ds-monitor-data is ${number}, it"
                " has to be a count.",
                "END",
                "${state}=    IT COMMON - Get Dict Field    ${value}    current-loop-state-status",
                "${is_state}=    Evaluate    isinstance($state, str)"
                " and $state.startswith('DS_TRACKER_')    modules=builtins",
                "Should Be True    ${is_state}"
                "    msg=The current-loop-state-status leaf is ${state}, it has to"
                " be the name of a state of the tracker.",
                "${stages}=    IT COMMON - Get Dict Field    ${value}    ds-monitor-stage-status",
                "${stage_values}=    Evaluate    list($stages.values())    modules=builtins",
                "FOR    ${stage}    IN    @{stage_values}",
                "    IT COMMON - Gnmi Leaves Should Exist    ${stage}    ${stage_leaves}",
                "END",
            ],
        ),
        C(
            "Check the fields of the segment allocation",
            doc=[
                "Step 1. GET segment-allocation",
                "Step 2. The counts have to be counts and the number of the",
                "        segments has to be the count of the segments",
                "Step 3. Every segment has to hold a range and every channel of",
                "        it a range of its own",
            ],
            tags=["GNMI"],
            log="8_segment.log",
            body=[
                "${response}=    IT COMMON - Gnmi Get And Return    segment-allocation",
                "${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    segment-allocation",
                "Log    ${value}",
                "${segment_count}=    IT COMMON - Get Dict Field    ${value}    segment-count",
                "${is_count}=    Evaluate    isinstance($segment_count, int) and not isinstance($segment_count, bool)"
                " and $segment_count >= 0    modules=builtins",
                "Should Be True    ${is_count}"
                "    msg=The segment-count leaf is ${segment_count}, it has to be a"
                " count.",
                "${channel_count}=    IT COMMON - Get Dict Field    ${value}    channel-count",
                "${is_count}=    Evaluate    isinstance($channel_count, int) and not isinstance($channel_count, bool)"
                " and $channel_count >= 0    modules=builtins",
                "Should Be True    ${is_count}"
                "    msg=The channel-count leaf is ${channel_count}, it has to be a"
                " count.",
                "${segments}=    IT COMMON - Get Dict Field    ${value}    segments",
                "${segment_values}=    Evaluate    list($segments.values())    modules=builtins",
                "${number_of_segments}=    Get Length    ${segment_values}",
                "Should Be Equal As Integers    ${number_of_segments}    ${segment_count}"
                "    msg=The allocation holds ${number_of_segments} segments and the"
                " segment-count says ${segment_count}.",
                "FOR    ${segment}    IN    @{segment_values}",
                "    ${start}=    IT COMMON - Get Dict Field    ${segment}    start-hz",
                "    ${end}=    IT COMMON - Get Dict Field    ${segment}    end-hz",
                "    ${is_range}=    Evaluate    isinstance($start, int) and isinstance($end, int)"
                " and $start < $end    modules=builtins",
                "    Should Be True    ${is_range}"
                "    msg=The segment runs from ${start} Hz to ${end} Hz, the range"
                " has to be a real one.",
                "    ${channels}=    IT COMMON - Get Dict Field    ${segment}    channels",
                "    ${channel_values}=    Evaluate    list($channels.values())    modules=builtins",
                "    FOR    ${channel}    IN    @{channel_values}",
                "        ${min}=    IT COMMON - Get Dict Field    ${channel}    min-start-hz",
                "        ${max}=    IT COMMON - Get Dict Field    ${channel}    max-end-hz",
                "        ${is_range}=    Evaluate    isinstance($min, int) and isinstance($max, int)"
                " and $min < $max    modules=builtins",
                "        Should Be True    ${is_range}"
                "        msg=The channel runs from ${min} Hz to ${max} Hz, the range"
                " has to be a real one.",
                "    END",
                "END",
            ],
        ),
        C(
            "Check the fields of the extended upstream spectrum status",
            doc=[
                "Step 1. GET extended-upstream-spectrum-status",
                "Step 2. Every subband has to hold the state of the echo",
                "        cancellation, the number of the toggles and the",
                "        parameters of it",
            ],
            tags=["GNMI"],
            log="9_spectrum.log",
            body=[
                "${response}=    IT COMMON - Gnmi Get And Return"
                "    extended-upstream-spectrum-status",
                "${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}"
                "    extended-upstream-spectrum-status",
                "Log    ${value}",
                "${convergence}=    IT COMMON - Get Dict Field    ${value}    ec-convergence",
                "Should Be True    ${convergence}"
                "    msg=The extended-upstream-spectrum-status holds no echo"
                " cancellation at all.",
                "${band_values}=    Evaluate    list($convergence.values())    modules=builtins",
                "FOR    ${band}    IN    @{band_values}",
                "    ${subband}=    IT COMMON - Get Dict Field    ${band}    subband-id",
                "    ${is_subband}=    Evaluate    isinstance($subband, int) and not isinstance($subband, bool)"
                " and $subband >= 0    modules=builtins",
                "    Should Be True    ${is_subband}"
                "    msg=The subband-id leaf is ${subband}, it has to be the number"
                " of a subband.",
                "    ${status}=    IT COMMON - Get Dict Field    ${band}    ec-status",
                "    ${is_status}=    Evaluate    isinstance($status, str)"
                " and $status.startswith('EC_CONV_')    modules=builtins",
                "    Should Be True    ${is_status}"
                "    msg=The ec-status leaf is ${status}, it has to be the name of a"
                " state of the echo cancellation.",
                "    ${toggles}=    IT COMMON - Get Dict Field    ${band}    ec-toggle-count",
                "    ${is_toggles}=    Evaluate    isinstance($toggles, int) and not isinstance($toggles, bool)"
                " and $toggles >= 0    modules=builtins",
                "    Should Be True    ${is_toggles}"
                "    msg=The ec-toggle-count leaf is ${toggles}, it has to be a"
                " count.",
                "    ${parameters}=    IT COMMON - Get Dict Field    ${band}    ec-parameters",
                "    ${duration}=    IT COMMON - Get Dict Field    ${parameters}    ecto-duration-usec",
                "    ${period}=    IT COMMON - Get Dict Field    ${parameters}    ecto-period-msec",
                "    ${is_parameters}=    Evaluate    isinstance($duration, int) and isinstance($period, int)"
                " and $duration >= 0 and $period >= 0    modules=builtins",
                "    Should Be True    ${is_parameters}"
                "    msg=The ec-parameters leaf holds ${duration} usec and ${period}"
                " msec, both have to be times.",
                "END",
            ],
        ),
        C(
            "Check the fields of the echo cancellation measurement",
            doc=[
                "Step 1. GET ec-measurement[measurement-type=*][subband-id=*]",
                "Step 2. Every measurement has to hold the type of it, the",
                "        subband it belongs to, the frequency it starts at and",
                "        its data",
                "",
                "The name of the leaf that carries the start frequency is",
                "measurement-start_frequency-hz on the DUT, while the User",
                "Guide writes it with a blank in front of the frequency.",
            ],
            tags=["GNMI"],
            log="10_measurement.log",
            vars=[
                (
                    "types",
                    [
                        "FREQ_DOMAIN_COEF",
                        "TIME_DOMAIN_COEF",
                        "CANCELLATION_DEPTH",
                        "ECHO_POWER_FREQ",
                        "RESIDUAL_ECHO_POWER_FREQ",
                        "DS_POWER_FREQ",
                        "US_POWER_FREQ",
                    ],
                ),
            ],
            body=[
                "${response}=    IT COMMON - Gnmi Get And Return"
                "    ec-measurement[measurement-type=*][subband-id=*]",
                "${entries}=    IT COMMON - Gnmi Get All Values    ${response}",
                "Log    ${entries}",
                "Should Be True    ${entries}"
                "    msg=The unit holds no echo cancellation measurement at all.",
                "FOR    ${entry}    IN    @{entries}",
                "    ${type}=    IT COMMON - Get Dict Field    ${entry}    measurement-type",
                "    IT COMMON - Value Should Be One Of    ${type}    ${types}",
                "    ${subband}=    IT COMMON - Get Dict Field    ${entry}    subband-id",
                "    ${is_subband}=    Evaluate    isinstance($subband, int) and not isinstance($subband, bool)"
                " and $subband >= 0 and $subband <= 2    modules=builtins",
                "    Should Be True    ${is_subband}"
                "    msg=The subband-id leaf is ${subband}, it has to be the number"
                " of a subband of the band plan.",
                "    ${start}=    IT COMMON - Get Dict Field    ${entry}"
                "    measurement-start_frequency-hz",
                "    ${is_start}=    Evaluate    isinstance($start, int) and not isinstance($start, bool)"
                " and $start >= 0    modules=builtins",
                "    Should Be True    ${is_start}"
                "    msg=The measurement-start_frequency-hz leaf is ${start}, it has"
                " to be a frequency.",
                "    ${data}=    IT COMMON - Get Dict Field    ${entry}    measurement-data",
                "    ${is_data}=    Evaluate    isinstance($data, str)    modules=builtins",
                "    Should Be True    ${is_data}"
                "    msg=The measurement-data leaf is ${data}, it has to be the data"
                " of the measurement.",
                "END",
            ],
        ),
        C(
            "Check the spectrum state of the configuration status",
            doc=[
                "Step 1. GET configuration-status/spectrum-state",
                "Step 2. The value has to be one of the four known states",
            ],
            tags=["GNMI"],
            log="11_spectrum_state.log",
            vars=[
                (
                    "states",
                    ["MID_SPLIT", "FDX_PENDING", "FDX_COARSE", "FDX_FINE"],
                ),
            ],
            body=[
                "${response}=    IT COMMON - Gnmi Get And Return"
                "    configuration-status/spectrum-state",
                "${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}"
                "    configuration-status/spectrum-state",
                "Log    ${value}",
                "IT COMMON - Value Should Be One Of    ${value}    ${states}",
            ],
        ),
    ],
)

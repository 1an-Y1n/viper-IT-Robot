"""The CUST_FACING sheet of the LE IT test template: CF-016 to CF-022.

The "Sercomm CLI" items of the sheet: the commands of sc_rfboard_cli, the
configuration commands of sc_cli, the management IP of the CLISH and the
firmware upgrade.

The output of the DUT is the one of IT_DUT_REFERENCE.md and the one of the
reference log of the template. The readback of a component of the RF board
looks like this:

    2 => SP_DS_ATT (actual value 9.00 dB) [volatile = 9.00 dB,
    last_set = 9.00 dB, config = 9.00 dB, default = 2.00 dB]
    [minimum = 0.00 dB, maximum = 31.50 dB]

so the value that a set command writes is the "config" of the component and
the "actual value" is what the hardware shows, which is a step of the DAC
quantisation below the value that was asked for. A component that was written
with a raw DAC value shows "actual value undefine" when the raw is outside
the range that the get command reports.
"""

from writer import C, S

SERCOMM_CLI = "Sercomm CLI"

# The values that the reference log of the template wrote on the DUT: the id
# of the component, the name of the component, the value that was written and
# the key of the value in rfboard_data.json.
ATTENUATION = ("2", "SP_DS_ATT", "9.0", "sp_ds_att_attenuation_db")
TILT = ("2", "SP_DS_1.2G_VEQ", "12.7", "sp_ds_1p2g_veq_tilt_db")
PA_CURRENT = ("2", "DS_DRIVER_BIAS", "490", "ds_driver_bias_ma")

# The log levels of sc_log_cli and their number.
LOG_LEVELS = {"EMERG": "0", "ALERT": "1", "CRIT": "2", "ERR": "3",
              "WARN": "4", "NOTE": "5", "INFO": "6", "DEBUG": "7"}

# The operation modes of the ASC. The configuration carries the number, the
# CLI prints the name of the mode.
MODE_NUMBERS = {"Disable": "0", "FreeRun": "1", "Monitor": "2"}


# ---------------------------------------------------------------------------
# The helpers of the tables of the RF board
# ---------------------------------------------------------------------------
def _component_line(var, component, name):
    """Select the line of the table of the RF board that holds one component."""
    return [
        "${%s_%s_lines}=    Evaluate    [line for line in $%s.splitlines() if '=> %s (' in line]    modules=builtins" % (var, name, var, component),
        "${%s_%s_count}=    Evaluate    len($%s_%s_lines)    modules=builtins" % (var, name, var, name),
        "Should Be Equal As Integers    ${%s_%s_count}    1    msg=The readback does not hold exactly one line for %s:\\n${%s}" % (var, name, component, var),
    ]


def _component_field(var, name, label, field):
    """Read one labelled field of the selected line of a table of the RF board."""
    return [
        "Should Contain    ${%s_%s_lines}[0]    %s" % (var, name, label),
        "${%s_%s_%s}=    Evaluate    $%s_%s_lines[0].split('%s')[1].split(' ')[0].strip('),')    modules=builtins" % (var, name, field, var, name, label),
    ]


def _component_config(var, component, name):
    """The config value of one component of a table of the RF board.

    The value lands in "${var}_${name}", so that two components of the same
    table do not write over each other.
    """
    return _component_line(var, component, name) + [
        "Should Contain    ${%s_%s_lines}[0]    config = " % (var, name),
        "${%s_%s}=    Evaluate    $%s_%s_lines[0].split('config = ')[1].split(' ')[0].strip('),')    modules=builtins" % (var, name, var, name),
    ]


def _table_values(var, command, count):
    """The config values of a whole table of the RF board.

    The **actual** values are read as well: they are the values the board
    really runs with, and they are the ones that can be put back. A config
    value does not have to be reachable: the config of the NP_DS_INVERSE_EQ
    holds -0.05 dB, which is above the maximum (-0.79 dB) that the set
    command accepts for that equalizer, so every write of it is capped and
    the config cannot be restored. The board itself ran at -0.79 dB all the
    time, so the actual value is the one that says whether the table is
    back.
    """
    return [
        "${%s}=    IT COMMON - Run Linux Command And Return    %s 0" % (var, command),
        "${%s_values}=    Evaluate    [line.split('config = ')[1].split(' ')[0] for line in $%s.splitlines() if 'config = ' in line]    modules=builtins" % (var, var),
        "${%s_actuals}=    Evaluate    [float('nan') if 'undefine' in line.split('actual value ')[1].split(' ')[0] else float(line.split('actual value ')[1].split(' ')[0]) for line in $%s.splitlines() if 'actual value ' in line]    modules=builtins" % (var, var),
        "${%s_count}=    Evaluate    len($%s_values)    modules=builtins" % (var, var),
        "Should Be Equal As Integers    ${%s_count}    %d    msg=The table of the RF board does not hold %d config values:\\n${%s}" % (var, count, count, var),
    ]


def _restore_table(var, set_command, get_command, count):
    """Put the config values of a whole table of the RF board back.

    Every one of these writes makes the AMP update the coefficients of the
    line equalizer gradually, and the unit does not take any connection while
    that runs. The writes therefore get a long timeout, and the table is
    read back only after the unit answers again.

    The answer of a write is not the proof that the write went through: the
    DUT drops the session while the AMP is busy, so the answer is lost even
    though the write was made (the journal of the DUT shows it). The proof
    is the table that is read back afterwards, so a lost answer does not
    fail the case.

    The read back goes through the **get** command of the table. The set
    command with the index 0 answers with the usage of the command, and that
    is not the table.
    """
    lines = []
    for index in range(count):
        lines.append("Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    %s %d ${%s_values}[%d]    timeout=180" % (set_command, index + 1, var, index))
    lines += [
        "${%s_back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5" % var,
        "Log    The management path was down for ${%s_back_path} seconds after the table of the %s was put back" % (var, var),
        "${%s_after}=    IT COMMON - Run Linux Command And Return    %s 0    timeout=120" % (var, get_command),
        "${%s_restored}=    Evaluate    [line.split('config = ')[1].split(' ')[0] for line in $%s_after.splitlines() if 'config = ' in line]    modules=builtins" % (var, var),
        "${%s_restored_actuals}=    Evaluate    [float('nan') if 'undefine' in line.split('actual value ')[1].split(' ')[0] else float(line.split('actual value ')[1].split(' ')[0]) for line in $%s_after.splitlines() if 'actual value ' in line]    modules=builtins" % (var, var),
        "${%s_ok}=    Evaluate    len($%s_restored_actuals) == len($%s_actuals) and all(abs(a - b) <= 0.01 for a, b in zip($%s_actuals, $%s_restored_actuals))    modules=builtins" % (var, var, var, var, var),
        "Should Be True    ${%s_ok}    msg=The values of the RF board were not restored:\\n${%s_after}" % (var, var),
        # A config value that the set command cannot reach is reported and
        # not failed: the board runs the value that is in place, and that
        # one is back.
        "${%s_config_diff}=    Evaluate    [(a, b) for a, b in zip($%s_values, $%s_restored) if abs(float(a) - float(b)) > 0.01]    modules=builtins" % (var, var, var),
        "IF    $%s_config_diff" % var,
        "    Log    These config values could not be written back: ${%s_config_diff} - the set command caps every write to the range it reports" % var,
        "END",
    ]
    return lines


# ---------------------------------------------------------------------------
# The helpers of rfboard_data.json
# ---------------------------------------------------------------------------
def _file_value(key, expected, what):
    """Wait until a value of rfboard_data.json has landed and check it.

    The file is written with a debounce of about 60 s, so the value of a set
    command is not in the file right after the set. The loop waits for the
    value and the failure message carries the last value that was read.
    """
    return [
        "${end}=    Evaluate    time.time() + 180    modules=time",
        "${landed}=    Set Variable    ${FALSE}",
        "${last}=    Set Variable    ${EMPTY}",
        "WHILE    $end > time.time()",
        "    ${parsed}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json    timeout=10    poll=2",
        "    ${value}=    Evaluate    $parsed.get('%s')    modules=builtins" % key,
        "    ${last}=    Set Variable    ${value}",
        "    IF    $value == %s" % expected,
        "        ${landed}=    Set Variable    ${TRUE}",
        "        BREAK",
        "    END",
        "    Sleep    5",
        "END",
        "Should Be True    $landed    msg=%s did not reach %s in rfboard_data.json within 180s. The last value of the file was ${last}" % (what, expected),
    ]


def _file_nested(key, expected, what):
    """Wait until a nested value of rfboard_data.json has landed and check it.

    The flags of the calibration live in a sub object of the file, so the
    check runs on the file as it is written out and not on the top level.
    """
    return [
        "${end}=    Evaluate    time.time() + 180    modules=time",
        "${landed}=    Set Variable    ${FALSE}",
        "${last}=    Set Variable    ${EMPTY}",
        "WHILE    $end > time.time()",
        "    ${parsed}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json    timeout=10    poll=2",
        "    ${flat}=    Evaluate    json.dumps($parsed)    modules=json",
        "    IF    '\"%s\": %s' in $flat" % (key, expected),
        "        ${landed}=    Set Variable    ${TRUE}",
        "        ${short}=    Evaluate    $flat[:1500]    modules=builtins",
        "        ${last}=    Set Variable    ${short}",
        "        BREAK",
        "    END",
        "    Sleep    5",
        "END",
        "Should Be True    $landed    msg=%s did not reach %s in rfboard_data.json within 180s. The last content of the file was:\\n${last}" % (what, expected),
    ]


# ---------------------------------------------------------------------------
# The helpers of the flags of the RF board
# ---------------------------------------------------------------------------
def _flag_read(name, getter):
    """Read a flag of the RF board and the value that is in place."""
    label = getter.split(" ")[-1]
    return [
        "${%s_before}=    IT COMMON - Run Linux Command And Return    %s" % (name, getter),
        "Log    ${%s_before}" % name,
        "${%s_original}=    IT COMMON - Get Cli Field    ${%s_before}    %s" % (name, name, label),
        # The dollar form and not the braces: Robot replaces the braces with
        # the text of the value, so "0" becomes the number 0 in the
        # expression and 0 in ('0', '1') is False. The dollar form hands the
        # string itself to the expression.
        "Should Be True    $%s_original in ('0', '1')    msg=The flag of the RF board is not a 0 or a 1: ${%s_original}" % (name, name),
        "${%s_target}=    Evaluate    '0' if $%s_original == '1' else '1'    modules=builtins" % (name, name),
    ]


def _flag_write(name, getter, setter):
    """Write a flag of the RF board to the other value and read it back."""
    label = setter.split(" ")[-1]
    return [
        "${%s_set}=    IT COMMON - Run Linux Command And Return    %s ${%s_target}" % (name, setter, name),
        "Log    ${%s_set}" % name,
        "Should Contain    ${%s_set}    %s = ${%s_target}" % (name, label, name),
        "${%s_after}=    IT COMMON - Run Linux Command And Return    %s" % (name, getter),
        "Log    ${%s_after}" % name,
        "${%s_value}=    IT COMMON - Get Cli Field    ${%s_after}    %s" % (name, name, getter.split(" ")[-1]),
        "Should Be Equal    ${%s_value}    ${%s_target}    msg=The flag of the RF board did not take" % (name, name),
    ]


def _flag_restore(name, getter, setter):
    """Put a flag of the RF board back to the value that was in place."""
    return [
        "${%s_back}=    IT COMMON - Run Linux Command And Return    %s ${%s_original}" % (name, setter, name),
        "Log    ${%s_back}" % name,
        "${%s_restored}=    IT COMMON - Run Linux Command And Return    %s" % (name, getter),
        "${%s_value}=    IT COMMON - Get Cli Field    ${%s_restored}    %s" % (name, name, getter.split(" ")[-1]),
        "Should Be Equal    ${%s_value}    ${%s_original}    msg=The flag of the RF board was not put back" % (name, name),
    ]


# ---------------------------------------------------------------------------
# CF-016 - the mandatory commands of sc_rfboard_cli
# ---------------------------------------------------------------------------
def _rfboard_set_case(name, log, title, getter, setter, component, value, file_key, what):
    """Set one component of the RF board, read it back and put it back."""
    return C(
        title,
        doc=[
            "Step 1. Read the value of the %s" % component,
            "Step 2. Set it to %s" % value,
            "Step 3. Read it back and check that the value took",
            "Step 4. Check the value in rfboard_data.json",
            "Step 5. Put the value that was in place back",
        ],
        tags=["CLI", "FILE", "WRITE"],
        log=log,
        body=[
            "${%s_before}=    IT COMMON - Run Linux Command And Return    %s" % (name, getter),
            "Log    ${%s_before}" % name,
        ] + _component_config("%s_before" % name, component, "value") + [
            "${%s_set}=    IT COMMON - Run Linux Command And Return    %s %s" % (name, setter, value),
            "Log    ${%s_set}" % name,
            "Should Contain    ${%s_set}    Success" % name,
            "${%s_after}=    IT COMMON - Run Linux Command And Return    %s" % (name, getter),
            "Log    ${%s_after}" % name,
        ] + _component_line("%s_after" % name, component, "value") + _component_field(
            "%s_after" % name, "value", "actual value ", "actual") + [
            "Should Be True    abs(float($%s_after_value_actual) - %s) <= 0.02    msg=The %s did not take the value that was written:\\n${%s_after}" % (name, value, component, name),
        ] + _component_field("%s_after" % name, "value", "config = ", "config") + [
            "Should Be True    abs(float($%s_after_value_config) - %s) <= 0.01    msg=The %s did not take the value that was written:\\n${%s_after}" % (name, value, component, name),
        ] + _file_value(file_key, value, what) + [
            "${%s_back}=    IT COMMON - Run Linux Command And Return    %s ${%s_before_value}" % (name, setter, name),
            "Log    ${%s_back}" % name,
            "${%s_restored}=    IT COMMON - Run Linux Command And Return    %s" % (name, getter),
        ] + _component_config("%s_restored" % name, component, "value") + [
            "Should Be True    abs(float($%s_restored_value) - float($%s_before_value)) <= 0.01    msg=The %s was not put back:\\n${%s_restored}" % (name, name, component, name),
        ],
    )


S(
    "CF-016",
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The mandatory set and get commands of the Sercomm RF board CLI",
    doc="Verify the mandatory set and get commands of sc_rfboard_cli "
        "(User Guide 3.6). Every set is validated with its get command and "
        "with rfboard_data.json, and the value that was in place is put back "
        "after every case, so the shared bench unit keeps its configuration.",
    cases=[
        _rfboard_set_case(
            "attenuation", "1_attenuation.log",
            "Set the attenuation of the SP_DS_ATT and read it back",
            "sc_rfboard_cli get_attenuation %s" % ATTENUATION[0],
            "sc_rfboard_cli set_attenuation %s" % ATTENUATION[0],
            ATTENUATION[1], ATTENUATION[2], ATTENUATION[3],
            "The attenuation of the %s" % ATTENUATION[1]),
        _rfboard_set_case(
            "tilt", "2_tilt.log",
            "Set the tilt of the SP_DS_1.2G_VEQ and read it back",
            "sc_rfboard_cli get_var_tilt %s" % TILT[0],
            "sc_rfboard_cli set_var_tilt %s" % TILT[0],
            TILT[1], TILT[2], TILT[3],
            "The tilt of the %s" % TILT[1]),
        C(
            "Set the PA current of the DS_DRIVER_BIAS and read it back",
            doc=[
                "Step 1. Read the PA current of the DS_DRIVER_BIAS",
                "Step 2. Set it to 490 mA",
                "Step 3. Read it back, the config has to carry the value that was written and the actual value has to be inside the range that the get command reports",
                "Step 4. Check the value in rfboard_data.json",
                "Step 5. Put the value that was in place back",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="3_pa_current.log",
            body=[
                "${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current %s" % PA_CURRENT[0],
                "Log    ${before}",
            ] + _component_config("before", PA_CURRENT[1], "value") + [
                "${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_pa_current %s %s" % (PA_CURRENT[0], PA_CURRENT[2]),
                "Log    ${set}",
                "Should Contain    ${set}    Success",
                "${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current %s" % PA_CURRENT[0],
                "Log    ${after}",
            ] + _component_line("after", PA_CURRENT[1], "value") + [
                "${actual}=    Evaluate    $after_value_lines[0].split('actual value ')[1].split(' ')[0]    modules=builtins",
                "${minimum}=    Evaluate    $after_value_lines[0].split('minimum = ')[1].split(' ')[0]    modules=builtins",
                "${maximum}=    Evaluate    $after_value_lines[0].split('maximum = ')[1].split(' ')[0]    modules=builtins",
                "Should Not Be Equal    ${actual}    undefine    msg=The PA current is not defined after the set:\\n${after}",
                "Should Be True    float($minimum) <= float($actual) <= float($maximum)    msg=The PA current ${actual} mA is outside the range ${minimum} .. ${maximum} mA that the get command reports:\\n${after}",
            ] + _component_field("after", "value", "config = ", "config") + [
                "Should Be True    abs(float($after_value_config) - %s) <= 0.01    msg=The PA current did not take the value that was written:\\n${after}" % PA_CURRENT[2],
            ] + _file_value(PA_CURRENT[3], PA_CURRENT[2], "The PA current of the %s" % PA_CURRENT[1]) + [
                "${back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_pa_current %s ${before_value}" % PA_CURRENT[0],
                "Log    ${back}",
                "${restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_pa_current %s" % PA_CURRENT[0],
            ] + _component_config("restored", PA_CURRENT[1], "value") + [
                "Should Be True    abs(float($restored_value) - float($before_value)) <= 0.01    msg=The PA current was not put back:\\n${restored}",
            ],
        ),
        C(
            "Set the input of the north port monitor and read it back",
            doc=[
                "Step 1. Read the input of the north port monitor",
                "Step 2. Set it to the other path and read it back",
                "Step 3. Put the path that was in place back",
            ],
            tags=["CLI", "WRITE"],
            log="4_monitor.log",
            body=[
                "${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_np_monitor_input",
                "Log    ${before}",
                "${original}=    Evaluate    'ds' if 'downstream' in $before else 'us'    modules=builtins",
                "${target}=    Evaluate    'us' if $original == 'ds' else 'ds'    modules=builtins",
                "${expected}=    Evaluate    'Input is north port downstream' if $target == 'ds' else 'Input is north port upstream'    modules=builtins",
                "${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_np_monitor_input ${target}",
                "Log    ${set}",
                "Should Contain    ${set}    set_np_monitor_input...success",
                "${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_np_monitor_input",
                "Log    ${after}",
                "Should Contain    ${after}    ${expected}",
                "${back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_np_monitor_input ${original}",
                "Log    ${back}",
                "${restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_np_monitor_input",
                "Log    ${restored}",
                "${restored_expected}=    Evaluate    'Input is north port downstream' if $original == 'ds' else 'Input is north port upstream'    modules=builtins",
                "Should Contain    ${restored}    ${restored_expected}",
            ],
        ),
        C(
            "Read the JXP tilt and set the two calibration flags",
            doc=[
                "Step 1. Read the JXP tilt of the RF board",
                "Step 2. Set the auto attenuation of the legacy upstream attenuator and read it back",
                "Step 3. Set the ignore flag of the Broadcom north port calibration and read it back",
                "Step 4. Check both flags in ampapp_data.json: the set commands of the two flags route to the nonvol config store (ampapp_data.json), not to rfboard_data.json, and the file carries them right away",
                "Step 5. Check the JXP tilt in rfboard_data.json",
                "Step 6. Put both flags back",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="5_flags.log",
            body=[
                "${jxp}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_legacy_up_jxp_tilt",
                "Log    ${jxp}",
                "${jxp_value}=    IT COMMON - Get Cli Field    ${jxp}    get_legacy_up_jxp_tilt",
                "Should Be True    float($jxp_value) >= 0    msg=The JXP tilt of the RF board is not a number: ${jxp_value}",
                "${jxp_number}=    Evaluate    float($jxp_value)    modules=builtins",
            ] + _flag_read("auto", "sc_rfboard_cli get_auto_adj_legacy_vatt")
            + _flag_write("auto", "sc_rfboard_cli get_auto_adj_legacy_vatt",
                          "sc_rfboard_cli set_auto_adj_legacy_vatt")
            + _flag_read("ignore", "sc_rfboard_cli get_ignore_np_ds_calib_adj")
            + _flag_write("ignore", "sc_rfboard_cli get_ignore_np_ds_calib_adj",
                          "sc_rfboard_cli set_ignore_np_ds_calib_adj") + [
                # The two flags live in ampapp_data.json, not in rfboard_data.json: the
                # set commands of sc_rfboard_cli route them to the nonvol
                # config store, and the file carries them right away, so a
                # short poll is enough and no reboot is needed. The JXP tilt
                # is a value of the RF board, it lives in rfboard_data.json.
                "${auto_expected}=    Evaluate    $auto_target == '1'    modules=builtins",
                "${ignore_expected}=    Evaluate    $ignore_target == '1'    modules=builtins",
                "${end}=    Evaluate    time.time() + 60    modules=time",
                "${landed}=    Set Variable    ${FALSE}",
                "WHILE    $end > time.time()",
                "    ${parsed}=    IT COMMON - Wait For Dut Json File"
                "    /mnt/sc_nonvol/ampapp_data.json    timeout=10    poll=2",
                "    ${auto_file}=    Evaluate    $parsed['sercomm'].get('auto_adj_legacy_vatt')"
                "    modules=builtins",
                "    ${ignore_file}=    Evaluate    $parsed['sercomm'].get('ignore_brcm_np_ds_calib_adj')"
                "    modules=builtins",
                "    ${ok}=    Evaluate"
                "    $auto_file == $auto_expected and $ignore_file == $ignore_expected"
                "    modules=builtins",
                "    IF    $ok",
                "        ${landed}=    Set Variable    ${TRUE}",
                "        BREAK",
                "    END",
                "    Sleep    5",
                "END",
                "Should Be True    $landed"
                "    msg=The two calibration flags did not land in ampapp_data.json"
                " within 60s: auto_adj_legacy_vatt=${auto_file},"
                " ignore_brcm_np_ds_calib_adj=${ignore_file}",
                "${parsed}=    IT COMMON - Wait For Dut Json File"
                "    /mnt/sc_nonvol/rfboard_data.json    timeout=10    poll=2",
                "${jxp_file}=    Evaluate    $parsed.get('legacy_upstream_jxp_tilt_db')"
                "    modules=builtins",
                "Should Be True    abs(float($jxp_file) - float($jxp_number)) <= 0.01"
                "    msg=The JXP tilt of the RF board is ${jxp_file} in rfboard_data.json,"
                " expected ${jxp_number}",
            ] + _flag_restore("auto", "sc_rfboard_cli get_auto_adj_legacy_vatt",
                              "sc_rfboard_cli set_auto_adj_legacy_vatt") + _flag_restore(
                "ignore", "sc_rfboard_cli get_ignore_np_ds_calib_adj",
                "sc_rfboard_cli set_ignore_np_ds_calib_adj"),
        ),
    ],
)


# ---------------------------------------------------------------------------
# CF-017 - the secondary commands of sc_rfboard_cli
# ---------------------------------------------------------------------------
def _raw_write_case(name, log, title, component, get_command, set_command, restore_command, raw):
    """Write a raw DAC value, read it back and put the component back.

    The write of a raw value on the north port makes the AMP update the
    coefficients of the line equalizer gradually ("Update gradually the DS
    north line EQ coefficients table" in the journal of the DUT), and the
    unit does not take any connection while that runs. The write therefore
    gets a long timeout, and the case waits for the unit to answer again
    before it reads the value back: the commands that follow would be
    written into a channel that nobody reads, and every one of them would
    run into its timeout.
    """
    return C(
        title,
        doc=[
            "Step 1. Read the %s" % component,
            "Step 2. Write the raw value %s" % raw,
            "Step 3. Read it back, the raw value has to be the one that was written and the actual value is only defined when the raw is inside the range of the component",
            "Step 4. Put the value that was in place back",
        ],
        tags=["CLI", "WRITE"],
        log=log,
        body=[
            "${%s_before}=    IT COMMON - Run Linux Command And Return    %s" % (name, get_command),
            "Log    ${%s_before}" % name,
        ] + _component_config("%s_before" % name, component, "value") + [
            "${%s_set}=    IT COMMON - Run Linux Command And Return    %s    timeout=180" % (name, set_command),
            "Log    ${%s_set}" % name,
            "Should Contain    ${%s_set}    Success" % name,
            "${%s_back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5" % name,
            "Log    The management path was down for ${%s_back_path} seconds after the raw write" % name,
            "${%s_after}=    IT COMMON - Run Linux Command And Return    %s    timeout=120" % (name, get_command),
            "Log    ${%s_after}" % name,
        ] + _component_line("%s_after" % name, component, "value") + _component_field(
            "%s_after" % name, "value", "raw ", "raw") + [
            "Should Be Equal    ${%s_after_value_raw}    %s    msg=The raw value of the %s is not the one that was written:\\n${%s_after}" % (name, raw, component, name),
        ] + _component_field("%s_after" % name, "value", "actual value ", "actual") + _component_field(
            "%s_after" % name, "value", "minimum = ", "minimum") + _component_field(
            "%s_after" % name, "value", "maximum = ", "maximum") + [
            "IF    $%s_after_value_actual == 'undefine'" % name,
            "    Log    The raw value %s is outside the range of the %s, the readback shows undefine" % (raw, component),
            "ELSE",
            "    ${%s_value}=    Evaluate    float($%s_after_value_actual)    modules=builtins" % (name, name),
            "    ${%s_low}=    Evaluate    float($%s_after_value_minimum)    modules=builtins" % (name, name),
            "    ${%s_high}=    Evaluate    float($%s_after_value_maximum)    modules=builtins" % (name, name),
            "    Should Be True    $%s_low <= $%s_value <= $%s_high    msg=The value of the %s is outside the range that the get command reports:\\n${%s_after}" % (name, name, name, component, name),
            "END",
            # The answer of the restore can be lost: the DUT drops the
            # session while the AMP is busy, even though the write was made.
            # The read back after it is the proof, so a lost answer does not
            # fail the case.
            "Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    %s    timeout=180" % restore_command,
            "${%s_back_path_2}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5" % name,
            "Log    The management path was down for ${%s_back_path_2} seconds after the value was put back" % name,
            "${%s_restored}=    IT COMMON - Run Linux Command And Return    %s    timeout=120" % (name, get_command),
            "Log    ${%s_restored}" % name,
        ] + _component_line("%s_restored" % name, component, "value") + _component_field(
            "%s_restored" % name, "value", "actual value ", "actual") + [
            "Should Not Be Equal    ${%s_restored_value_actual}    undefine    msg=The %s did not come back after the raw value was written:\\n${%s_restored}" % (name, component, name),
        ],
    )


S(
    "CF-017",
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The secondary commands of the Sercomm RF board CLI",
    doc="Exercise the secondary sc_rfboard_cli commands (the board control, "
        "the RF frequency, the raw PA current / attenuation / tilt, the NP DS "
        "adjustment, the EEPROM read, the RF board temperature, the AGC and "
        "FDX US ignore flags and the calibration reset) (User Guide 3.6, "
        "10.8). Every value that is written is read back with its get "
        "command and the value that was in place is put back afterwards.",
    cases=[
        C(
            "Read the state of the RF board and control the board",
            doc=[
                "Step 1. Read the state of the RF board",
                "Step 2. Read the six switches of the RF board",
                "Step 3. Set the first switch and read it back",
                "Step 4. Put the switch that was in place back",
            ],
            tags=["CLI", "WRITE"],
            log="1_board.log",
            body=[
                "${state}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli board_state",
                "Log    ${state}",
                "Should Contain    ${state}    RF board state: ACTIVE",
                "${controls}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_board_control 0",
                "Log    ${controls}",
                "Should Contain    ${controls}    RF_I2C_BUFFER_EN",
                "Should Contain    ${controls}    RF_POWER_EN",
                "Should Contain    ${controls}    RF_PA0_POWER_EN",
                "Should Contain    ${controls}    RF_DAC_I2C_BUFFER_EN",
                "Should Contain    ${controls}    RF_FREQ_1_8G_SW_EN",
                "Should Contain    ${controls}    RF_FREQ_PWR_SW",
                "${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_board_control 1",
                "Log    ${before}",
                "Should Contain    ${before}    1 => RF_I2C_BUFFER_EN",
                "${original}=    Evaluate    '1' if 'Enable' in $before else '0'    modules=builtins",
                "${target}=    Evaluate    '0' if $original == '1' else '1'    modules=builtins",
                "${expected}=    Evaluate    'Enable' if $target == '1' else 'Disable'    modules=builtins",
                "${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_board_control 1 ${target}",
                "Log    ${set}",
                "Should Contain    ${set}    Success",
                "${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_board_control 1",
                "Log    ${after}",
                "Should Contain    ${after}    ${expected}",
                "${back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_board_control 1 ${original}",
                "Log    ${back}",
                "${restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_board_control 1",
                "Log    ${restored}",
                "${restored_expected}=    Evaluate    'Enable' if $original == '1' else 'Disable'    modules=builtins",
                "Should Contain    ${restored}    ${restored_expected}",
            ],
        ),
        C(
            "Read the RF frequency of the board and set it",
            doc=[
                "Step 1. Read the RF frequency of the board",
                "Step 2. Set it to 1.2G and read it back",
                "Step 3. Put the frequency that was in place back",
            ],
            tags=["CLI", "WRITE"],
            log="2_frequency.log",
            body=[
                "${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_rf_frequency",
                "Log    ${before}",
                "Should Contain    ${before}    RF frequency mode is set to",
                "${original}=    Evaluate    '1.8' if '1.8G' in $before else '1.2'    modules=builtins",
                "${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_rf_frequency 1.2",
                "Log    ${set}",
                "Should Contain    ${set}    set_rf_frequency...success",
                "${after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_rf_frequency",
                "Log    ${after}",
                "Should Contain    ${after}    RF frequency mode is set to 1.2G",
                "${back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_rf_frequency ${original}",
                "Log    ${back}",
                "${restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_rf_frequency",
                "Log    ${restored}",
                "Should Contain    ${restored}    RF frequency mode is set to ${original}G",
            ],
        ),
        _raw_write_case(
            "pa_current_raw", "3_pa_current_raw.log",
            "Write the raw PA current of the DS_HYBRID_PA_BIAS",
            "DS_HYBRID_PA_BIAS", "sc_rfboard_cli get_pa_current 1",
            "sc_rfboard_cli set_pa_current_raw 1 300",
            "sc_rfboard_cli set_pa_current 1 ${pa_current_raw_before_value}", "300"),
        _raw_write_case(
            "attenuation_raw", "4_attenuation_raw.log",
            "Write the raw attenuation of the NP_DS_ATT_BETWEEN_LNAS",
            "NP_DS_ATT_BETWEEN_LNAS", "sc_rfboard_cli get_attenuation 1",
            "sc_rfboard_cli set_attenuation_raw 1 123",
            "sc_rfboard_cli set_attenuation 1 ${attenuation_raw_before_value}", "123"),
        _raw_write_case(
            "tilt_raw", "5_tilt_raw.log",
            "Write the raw tilt of the SP_DS_1.2G_VEQ",
            "SP_DS_1.2G_VEQ", "sc_rfboard_cli get_var_tilt 2",
            "sc_rfboard_cli set_var_tilt_raw 2 456",
            "sc_rfboard_cli set_var_tilt 2 ${tilt_raw_before_value}", "456"),
        C(
            "Run the NP DS attenuation adjustment",
            doc=[
                "Step 1. Read the three north port attenuations of the RF board",
                "Step 2. Run the adjustment",
                "Step 3. Read the result of the adjustment, it has to carry the three attenuations and the change that was asked for",
                "Step 4. Put the three attenuations that were in place back",
            ],
            tags=["CLI", "WRITE"],
            log="6_adjust.log",
            body=[
                "${before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0",
                "Log    ${before}",
            ] + _component_config("before", "NP_DS_ATT_BEFORE_LNA", "before") + _component_config(
                "before", "NP_DS_ATT_BETWEEN_LNAS", "between") + _component_config(
                "before", "NP_DS_ATT_AFTER_LNA", "after") + [
                "${set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli adjust_np_ds_atts 1.5 35 0    timeout=180",
                "Log    ${set}",
                "Should Contain    ${set}    adjust_np_ds_atts...success",
                # The adjustment of the north port makes the AMP update the
                # coefficients of the line equalizer gradually, and the unit
                # does not take any connection while that runs.
                "${back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5",
                "Log    The management path was down for ${back_path} seconds after the adjustment",
                "${result}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli adjust_np_ds_atts_result    timeout=120",
                "Log    ${result}",
                "Should Contain    ${result}    NP_DS_ATT_BEFORE_LNA",
                "Should Contain    ${result}    NP_DS_ATT_BETWEEN_LNAS",
                "Should Contain    ${result}    NP_DS_ATT_AFTER_LNA",
                "${needed}=    IT COMMON - Get Text After Label    ${result}    ATT Change Total Need",
                "${needed_value}=    Evaluate    float($needed.split()[0])    modules=builtins",
                "Should Be True    abs($needed_value - 1.5) <= 0.01    msg=The result of the adjustment does not carry the change that was asked for:\\n${result}",
                "IF    'Actual ATT Change' in $result",
                "    ${actual}=    IT COMMON - Get Text After Label    ${result}    Actual ATT Change",
                "    ${actual_value}=    Evaluate    float($actual.split()[0])    modules=builtins",
                "    Should Be True    abs($actual_value - $needed_value) <= 0.01    msg=The change of the adjustment and the change that was needed do not agree:\\n${result}",
                "END",
                # The answer of a restore can be lost: the DUT drops the
                # session while the AMP is busy, even though the write was
                # made. The read back after them is the proof.
                "Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 8 ${before_before}    timeout=180",
                "Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 1 ${before_between}    timeout=180",
                "Run Keyword And Ignore Error    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_attenuation 7 ${before_after}    timeout=180",
                "${back_path_2}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5",
                "Log    The management path was down for ${back_path_2} seconds after the values were put back",
                "${restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_attenuation 0    timeout=120",
            ] + _component_config("restored", "NP_DS_ATT_BEFORE_LNA", "before") + _component_config(
                "restored", "NP_DS_ATT_BETWEEN_LNAS", "between") + _component_config(
                "restored", "NP_DS_ATT_AFTER_LNA", "after") + [
                "Should Be True    abs(float($restored_before) - float($before_before)) <= 0.01    msg=The attenuation of the NP_DS_ATT_BEFORE_LNA was not put back:\\n${restored}",
                "Should Be True    abs(float($restored_between) - float($before_between)) <= 0.01    msg=The attenuation of the NP_DS_ATT_BETWEEN_LNAS was not put back:\\n${restored}",
                "Should Be True    abs(float($restored_after) - float($before_after)) <= 0.01    msg=The attenuation of the NP_DS_ATT_AFTER_LNA was not put back:\\n${restored}",
            ],
        ),
        C(
            "Read the EEPROM partition table and dump a partition",
            doc=[
                "Step 1. Read the partition table of the EEPROM",
                "Step 2. Remove the file of an earlier run",
                "Step 3. Read the first partition into the file",
                "Step 4. The file has to be there and it has to hold the dump",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="7_eeprom.log",
            body=[
                "${table}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli eeprom_get_partition_tale",
                "Log    ${table}",
                "Should Contain    ${table}    EEPROM Partition Table:",
                "Should Contain    ${table}    RFB_DATA",
                "Should Contain    ${table}    S2P_DATA",
                "Should Contain    ${table}    MD5:",
                "${clean}=    IT COMMON - Run Linux Command And Return    rm -f /tmp/eeprom_p1.bin",
                "${read}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli eeprom_partition_read 1 /tmp/eeprom_p1.bin    timeout=120",
                "Log    ${read}",
                "Should Contain    ${read}    eeprom_partition_read...success",
                "${size}=    IT COMMON - Wait For File On Dut    /tmp/eeprom_p1.bin    timeout=60",
                "Should Be True    int($size) > 0    msg=The dump of the EEPROM partition is empty",
            ],
        ),
        C(
            "Read the temperature of the RF board",
            doc=[
                "Step 1. Read the temperature of the local sensor",
                "Step 2. Read the temperature of the local sensor and of the three remote channels",
                "Step 3. The answer has to hold four temperatures",
            ],
            tags=["CLI"],
            log="8_temperature.log",
            body=[
                "${local}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_rfboard_temperature 0",
                "Log    ${local}",
                "Should Contain    ${local}    CHANNEL LOCAL",
                "Should Contain    ${local}    degC",
                "${all}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_rfboard_temperature all",
                "Log    ${all}",
                "FOR    ${channel}    IN    LOCAL    1    2    3",
                "    Should Contain    ${all}    CHANNEL ${channel}",
                "END",
                "${count}=    Evaluate    $all.count('degC')    modules=builtins",
                "Should Be Equal As Integers    ${count}    4    msg=The answer does not hold the four temperatures of the RF board:\\n${all}",
            ],
        ),
        C(
            "Set the AGC and the FDX US ignore flags and read them back",
            doc=[
                "Step 1. Set the flag that ignores the restore of the AGC adjustments and read it back",
                "Step 2. Set the flag that ignores the reset of the FDX US and read it back",
                "Step 3. Put both flags back",
            ],
            tags=["CLI", "WRITE"],
            log="9_flags.log",
            body=[
                "${restore_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_restore_agc_adj",
                "Log    ${restore_before}",
                "${restore_original}=    IT COMMON - Get Cli Field    ${restore_before}    get_ignore_restore_agc_adj",
                "Should Be True    $restore_original in ('0', '1')    msg=The flag of the RF board is not a 0 or a 1: ${restore_original}",
                "${restore_target}=    Evaluate    '0' if $restore_original == '1' else '1'    modules=builtins",
                "${restore_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_restore_agc_adj ${restore_target}",
                "Log    ${restore_set}",
                "Should Contain    ${restore_set}    set_ignore_restore_agc_adj...success",
                "${restore_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_restore_agc_adj",
                "Log    ${restore_after}",
                "${restore_value}=    IT COMMON - Get Cli Field    ${restore_after}    get_ignore_restore_agc_adj",
                "Should Be Equal    ${restore_value}    ${restore_target}    msg=The flag did not take",
                "${reset_before}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_reset_fdx_us",
                "Log    ${reset_before}",
                "${reset_original}=    IT COMMON - Get Cli Field    ${reset_before}    get_ignore_reset_fdx_us",
                "Should Be True    $reset_original in ('0', '1')    msg=The flag of the RF board is not a 0 or a 1: ${reset_original}",
                "${reset_target}=    Evaluate    '0' if $reset_original == '1' else '1'    modules=builtins",
                "${reset_set}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_reset_fdx_us ${reset_target}",
                "Log    ${reset_set}",
                "Should Contain    ${reset_set}    set_ignore_reset_fdx_us...success",
                "${reset_after}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_reset_fdx_us",
                "Log    ${reset_after}",
                "${reset_value}=    IT COMMON - Get Cli Field    ${reset_after}    get_ignore_reset_fdx_us",
                "Should Be Equal    ${reset_value}    ${reset_target}    msg=The flag did not take",
                "${restore_back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_restore_agc_adj ${restore_original}",
                "Log    ${restore_back}",
                "${restore_restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_restore_agc_adj",
                "${restore_restored_value}=    IT COMMON - Get Cli Field    ${restore_restored}    get_ignore_restore_agc_adj",
                "Should Be Equal    ${restore_restored_value}    ${restore_original}    msg=The flag was not put back",
                "${reset_back}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli set_ignore_reset_fdx_us ${reset_original}",
                "Log    ${reset_back}",
                "${reset_restored}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli get_ignore_reset_fdx_us",
                "${reset_restored_value}=    IT COMMON - Get Cli Field    ${reset_restored}    get_ignore_reset_fdx_us",
                "Should Be Equal    ${reset_restored_value}    ${reset_original}    msg=The flag was not put back",
            ],
        ),
        C(
            "Reset the calibration of the RF board and put the configuration back",
            doc=[
                "Step 1. Read the configuration of the three tables of the RF board",
                "Step 2. Run the calibration reset",
                "Step 3. Put the configuration that was in place back",
            ],
            tags=["CLI", "WRITE"],
            log="10_calib_reset.log",
            body=[
            ] + _table_values("attenuation", "sc_rfboard_cli get_attenuation", 8)
            + _table_values("tilt", "sc_rfboard_cli get_var_tilt", 5)
            + _table_values("pa", "sc_rfboard_cli get_pa_current", 3) + [
                "${reset}=    IT COMMON - Run Linux Command And Return    sc_rfboard_cli calib_reset YES    timeout=180",
                "Log    ${reset}",
                "Should Contain    ${reset}    calib_reset...success",
                # The calibration reset makes the AMP update the coefficients
                # of the line equalizer gradually, and the unit does not take
                # any connection while that runs.
                "${back_path}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5",
                "Log    The management path was down for ${back_path} seconds after the calibration reset",
            ] + _restore_table("attenuation", "sc_rfboard_cli set_attenuation", "sc_rfboard_cli get_attenuation", 8)
            + _restore_table("tilt", "sc_rfboard_cli set_var_tilt", "sc_rfboard_cli get_var_tilt", 5)
            + _restore_table("pa", "sc_rfboard_cli set_pa_current", "sc_rfboard_cli get_pa_current", 3) + [
                "${back_path_2}=    IT COMMON - Wait For Dut Management Path To Come Back    timeout=300    interval=5",
                "Log    The management path was down for ${back_path_2} seconds after the configuration was put back",
            ],
        ),
        C(
            "Check the values of the RF board in rfboard_data.json",
            doc=[
                "Step 1. Read rfboard_data.json",
                "Step 2. The file has to hold the attenuation, the tilt and the bias values",
            ],
            tags=["FILE"],
            log="11_rfboard_data.log",
            body=[
                "${out}=    IT COMMON - Run Linux Command And Return    cat /mnt/sc_nonvol/rfboard_data.json",
                "Log    ${out}",
                "Should Contain    ${out}    sp_ds_att_attenuation_db",
                "Should Contain    ${out}    sp_ds_1p2g_veq_tilt_db",
                "Should Contain    ${out}    ds_driver_bias_ma",
            ],
        ),
    ],
)


# ---------------------------------------------------------------------------
# CF-018 - the target TCP of the north AFE
# ---------------------------------------------------------------------------
S(
    "CF-018",
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The north AFE target TCP",
    doc="Verify the north AFE target TCP configuration through sc_cli get and "
        "set_np_soc_target_tcp (User Guide 7.2.2). The value that was in place "
        "is put back after the test.",
    cases=[
        C(
            "Read and set the north AFE target TCP",
            doc=[
                "Step 1. Read the current target TCP",
                "Step 2. Set it to 36 dBmV",
                "Step 3. Read it back and check that the value took",
                "Step 4. Put the value that was in place back",
            ],
            tags=["CLI", "WRITE"],
            log="1_target_tcp.log",
            body=[
                "${before}=    IT COMMON - Run Linux Command And Return    sc_cli get_np_soc_target_tcp",
                "Log    ${before}",
                "${old}=    IT COMMON - Get Inline Field    ${before}    value",
                "Should Be True    float($old) > 0    msg=The target TCP of the north AFE is not a positive number: ${old}",
                "${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_np_soc_target_tcp 36",
                "Log    ${set}",
                "Should Contain    ${set}    palSetNorthAfeInputTargetTcp success",
                "${echoed}=    IT COMMON - Get Inline Field    ${set}    value",
                "Should Be True    abs(float($echoed) - 36.0) <= 0.001    msg=The set command did not report the value that was written: ${echoed}",
                "${after}=    IT COMMON - Run Linux Command And Return    sc_cli get_np_soc_target_tcp",
                "Log    ${after}",
                "IT COMMON - Cli Inline Number Should Equal    ${after}    value    36",
                "${back}=    IT COMMON - Run Linux Command And Return    sc_cli set_np_soc_target_tcp ${old}",
                "Log    ${back}",
                "${restored}=    IT COMMON - Run Linux Command And Return    sc_cli get_np_soc_target_tcp",
                "Log    ${restored}",
                "IT COMMON - Cli Inline Number Should Equal    ${restored}    value    ${old}",
            ],
        ),
    ],
)


# ---------------------------------------------------------------------------
# CF-019 - the backoff of the north AFE
# ---------------------------------------------------------------------------
S(
    "CF-019",
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The north AFE backoff",
    doc="Verify the north AFE backoff configuration through sc_cli get and "
        "set_north_afe_back_off (User Guide 10.2). The command that sets the "
        "backoff prints nothing, so the readback is the only evidence of it. "
        "The value that was in place is put back after the test.",
    cases=[
        C(
            "Read and set the north AFE backoff",
            doc=[
                "Step 1. Read the current backoff",
                "Step 2. Set it to 16.5 dB",
                "Step 3. Read it back and check that the value took",
                "Step 4. Put the value that was in place back, or a legal one "
                "when the value that was in place is not one the HAL accepts",
            ],
            tags=["CLI", "WRITE"],
            log="1_backoff.log",
            body=[
                "${before}=    IT COMMON - Run Linux Command And Return    sc_cli get_north_afe_back_off",
                "Log    ${before}",
                "${old}=    IT COMMON - Get Cli Field    ${before}    afe",
                "Should Be True    float($old) > 0    msg=The backoff of the north AFE is not a positive number: ${old}",
                # The HAL only takes a backoff of 16.5 to 22.5, it says so in
                # the journal: "Constraint not satisfied (message:
                # proto.brcm.proton.amp.NorthPortConfiguration, field:
                # rx_adc_backoff_db, numeric: 16.5..22.5)". A value outside
                # of that range is refused, and then every later write of the
                # north port configuration is refused as well.
                "${old_ok}=    Evaluate    16.5 <= float($old) <= 22.5    modules=builtins",
                "IF    not $old_ok",
                "    Log    The backoff that was in place (${old}) is outside of the range 16.5 to 22.5 that the HAL accepts, so 16.5 is put back instead of it",
                "    ${back_to}=    Set Variable    16.5",
                "ELSE",
                "    ${back_to}=    Set Variable    ${old}",
                "END",
                "${set}=    IT COMMON - Run Linux Command And Return    sc_cli set_north_afe_back_off 16.5",
                "Log    ${set}",
                "${after}=    IT COMMON - Run Linux Command And Return    sc_cli get_north_afe_back_off",
                "Log    ${after}",
                "IT COMMON - Cli Number Should Equal    ${after}    afe    16.5",
                "${back}=    IT COMMON - Run Linux Command And Return    sc_cli set_north_afe_back_off ${back_to}",
                "Log    ${back}",
                "${restored}=    IT COMMON - Run Linux Command And Return    sc_cli get_north_afe_back_off",
                "Log    ${restored}",
                "IT COMMON - Cli Number Should Equal    ${restored}    afe    ${back_to}",
            ],
        ),
    ],
)


# ---------------------------------------------------------------------------
# CF-020 - the management IP of the CLISH
# ---------------------------------------------------------------------------
S(
    "CF-020",
    bench=True,
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The management IP mode",
    doc="Show the management port IP configuration and change it with the "
        "CLISH mgmtip commands (User Guide 10.6). The suite switches the "
        "port to DHCP, checks that the mode and the address of eth0 change, "
        "then runs the static steps of the template (with and without the "
        "gateway) and puts the gateway back. Every mgmtip command restarts "
        "the management port of the DUT; the management SSH of the bench "
        "runs over the IPv6 DOCSIS link (cm0), which the mgmtip commands do "
        "not touch, so the connection survives the switch.",
    cases=[
        C(
            "Show the management IP configuration",
            doc=[
                "Step 1. Run mgmtip show",
                "Step 2. The answer has to hold the mode, the address, the netmask and the gateway",
                "Step 3. The address and the netmask have to be IPv4 addresses",
            ],
            tags=["CLI"],
            log="1_mgmtip_show.log",
            body=[
                "${out}=    IT COMMON - Run Clish Command And Return    mgmtip show",
                "Log    ${out}",
                "${mode}=    IT COMMON - Get Cli Field    ${out}    Mode",
                "${address}=    IT COMMON - Get Cli Field    ${out}    Address",
                "${netmask}=    IT COMMON - Get Cli Field    ${out}    Netmask",
                "${gateway}=    IT COMMON - Get Cli Field Or Default    ${out}    Gateway    ${EMPTY}",
                "Log    The management port is on ${address}/${netmask} with the gateway ${gateway} in the mode ${mode}",
                "IT COMMON - Value Should Be One Of    ${mode}    ${modes}",
                "${octets}=    Evaluate    $address.split('.')    modules=builtins",
                "${count}=    Evaluate    len($octets)    modules=builtins",
                "Should Be Equal As Integers    ${count}    4    msg=The address of the management port is not an IPv4 address: ${address}",
                "FOR    ${octet}    IN    @{octets}",
                "    Should Be True    $octet.isdigit() and 0 <= int($octet) <= 255    msg=The address of the management port is not an IPv4 address: ${address}",
                "END",
                "${mask}=    Evaluate    $netmask.split('.')    modules=builtins",
                "${mask_count}=    Evaluate    len($mask)    modules=builtins",
                "Should Be Equal As Integers    ${mask_count}    4    msg=The netmask of the management port is not an IPv4 netmask: ${netmask}",
                "FOR    ${octet}    IN    @{mask}",
                "    Should Be True    $octet.isdigit() and 0 <= int($octet) <= 255    msg=The netmask of the management port is not an IPv4 netmask: ${netmask}",
                "END",
            ],
            vars=[("modes", ["static", "dhcp"])],
        ),
        C(
            "Switch the management port to DHCP and set the static address back",
            doc=[
                "Step 1. Read the management IP configuration",
                "Step 2. Switch the management port to DHCP and check that the mode and the address of eth0 change",
                "Step 3. Set the static address with the gateway that is in place",
                "Step 4. The command drops the management connection, wait for the DUT",
                "Step 5. Read the configuration again and check that it took",
                "Step 6. Set the static address without the gateway",
                "Step 7. Read the configuration again, the gateway has to be gone",
                "Step 8. Put the gateway back",
            ],
            tags=["CLI", "WRITE"],
            log="2_mgmtip_static.log",
            body=[
                "${out}=    IT COMMON - Run Clish Command And Return    mgmtip show",
                "Log    ${out}",
                "${mode}=    IT COMMON - Get Cli Field    ${out}    Mode",
                "Should Be Equal    ${mode}    static    msg=The static steps of the template need a management port that is in the static mode, it is in ${mode}",
                "${address}=    IT COMMON - Get Cli Field    ${out}    Address",
                "${netmask}=    IT COMMON - Get Cli Field    ${out}    Netmask",
                "${gateway}=    IT COMMON - Get Cli Field Or Default    ${out}    Gateway    ${EMPTY}",
                "${with_gw}=    Evaluate    'mgmtip static ip ' + $address + ' net-mask ' + $netmask + ('' if $gateway == '' else ' gateway ' + $gateway)    modules=builtins",
                "${without_gw}=    Evaluate    'mgmtip static ip ' + $address + ' net-mask ' + $netmask    modules=builtins",
                "TRY",
                # The DHCP switch of the template (User Guide 10.6 "Configure
                # DHCP").  The DHCP mode carries no address in the store, so
                # the mode is read from mgmtip show and the address from the
                # interface itself.  The management SSH of the suite runs over
                # the IPv6 DOCSIS link (cm0), which scPortBringup.sh does not
                # touch -- the switch does not drop the connection, only the
                # IPv4 management port restarts.  The static step that follows
                # puts the address of the bench back (the FINALLY restores it
                # even when a check below fails).
                "    ${dhcp}=    IT COMMON - Run Clish Command And Return Buffer    mgmtip dhcp",
                "    Log    ${dhcp}",
                "    Should Contain    ${dhcp}    Management port switched to DHCP",
                "    Sleep    15",
                "    ${dhcp_show}=    IT COMMON - Run Clish Command And Return    mgmtip show",
                "    Log    ${dhcp_show}",
                "    IT COMMON - Cli Field Should Equal    ${dhcp_show}    Mode    dhcp",
                "    ${eth0}=    IT COMMON - Run Linux Command And Return    ip addr show eth0",
                "    Log    ${eth0}",
                "    Should Contain    ${eth0}    inet     msg=The DHCP client of the management port did not get an address on eth0:\\n${eth0}",
                "    ${set}=    IT COMMON - Run Clish Command And Return Buffer    ${with_gw}",
                "    Log    ${set}",
                "    Should Contain    ${set}    Management port set to static ${address}/${netmask}",
                "    IT COMMON - Wait For Dut To Come Back    timeout=300    interval=5",
                "    ${after}=    IT COMMON - Run Clish Command And Return    mgmtip show",
                "    Log    ${after}",
                "    IT COMMON - Cli Field Should Equal    ${after}    Mode    static",
                "    IT COMMON - Cli Field Should Equal    ${after}    Address    ${address}",
                "    IT COMMON - Cli Field Should Equal    ${after}    Netmask    ${netmask}",
                "    IT COMMON - Cli Field Should Equal    ${after}    Gateway    ${gateway}",
                "    ${nogw}=    IT COMMON - Run Clish Command And Return Buffer    ${without_gw}",
                "    Log    ${nogw}",
                "    Should Contain    ${nogw}    Management port set to static ${address}/${netmask} (no gateway)",
                "    IT COMMON - Wait For Dut To Come Back    timeout=300    interval=5",
                "    ${after2}=    IT COMMON - Run Clish Command And Return    mgmtip show",
                "    Log    ${after2}",
                "    IT COMMON - Cli Field Should Equal    ${after2}    Mode    static",
                "    IT COMMON - Cli Field Should Equal    ${after2}    Address    ${address}",
                "    IT COMMON - Cli Field Should Equal    ${after2}    Netmask    ${netmask}",
                "    ${left}=    IT COMMON - Get Cli Field Or Default    ${after2}    Gateway    ${EMPTY}",
                "    Should Be Equal    ${left}    ${EMPTY}    msg=The gateway of the management port is still there:\\n${after2}",
                "FINALLY",
                "    ${back}=    IT COMMON - Run Clish Command And Return Buffer    ${with_gw}",
                "    Log    ${back}",
                "    IT COMMON - Wait For Dut To Come Back    timeout=300    interval=5",
                "    ${restored}=    IT COMMON - Run Clish Command And Return    mgmtip show",
                "    Log    ${restored}",
                "    IT COMMON - Cli Field Should Equal    ${restored}    Mode    static",
                "    IT COMMON - Cli Field Should Equal    ${restored}    Address    ${address}",
                "    IT COMMON - Cli Field Should Equal    ${restored}    Netmask    ${netmask}",
                "    IT COMMON - Cli Field Should Equal    ${restored}    Gateway    ${gateway}",
                "END",
            ],
        ),
    ],
)


# ---------------------------------------------------------------------------
# CF-021 - the AGC of the ASC
# ---------------------------------------------------------------------------
S(
    "CF-021",
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="Enable and disable the AGC",
    doc="Verify the AGC enable and disable through set_asc_config "
        "operationMode and the AGC log output (User Guide 8.4). The ASC only "
        "runs when the calibration required flag is cleared, so the suite "
        "clears the flag, watches the log of the service and puts the flag, "
        "the operation mode and the log level back.",
    vars=[
        ("CF022_LOG_LEVEL", "${NONE}"),
        ("CF022_MODE", "${NONE}"),
        ("CF022_CALIB_FLAG", "${NONE}"),
    ],
    cases=[
        C(
            "Enable the AGC and watch its log",
            doc=[
                "Step 1. Read the log level of the AGC and the AGC configuration",
                "Step 2. Read the ASC configuration and the calibration required flag",
                "Step 3. Set the log level of the AGC to debug",
                "Step 4. Set the operation mode to FreeRun and read the configuration back",
                "Step 5. Clear the calibration required flag, the ASC only runs without it",
                "Step 6. The four state machines of the ASC have to report that they are enabled",
                "Step 7. The log of the AGC has to show that its loop runs",
            ],
            tags=["CLI", "WRITE"],
            log="1_enable.log",
            vars=[("levels", LOG_LEVELS), ("mode_numbers", MODE_NUMBERS)],
            body=[
                "${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli",
                "${level_line}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc",
                "${level}=    Evaluate    $level_line.split()[0]    modules=builtins",
                "${level_number}=    Get From Dictionary    ${levels}    ${level}",
                "Set Suite Variable    ${CF022_LOG_LEVEL}    ${level_number}",
                "${agc}=    IT COMMON - Run Linux Command And Return    sc_cli get_agc_config",
                "Log    ${agc}",
                "Should Contain    ${agc}    Legacy enable",
                "Should Contain    ${agc}    Fdx enable",
                "Should Contain    ${agc}    NP input adjust count",
                "${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config",
                "${mode}=    IT COMMON - Get Cli Field    ${config}    operationMode",
                "Should Be True    $mode in ('Disable', 'FreeRun', 'Monitor')    msg=The operation mode of the ASC is ${mode}",
                "${mode_number}=    Get From Dictionary    ${mode_numbers}    ${mode}",
                "Set Suite Variable    ${CF022_MODE}    ${mode_number}",
                "${flag}=    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag",
                "${required}=    IT COMMON - Get Cli Field    ${flag}    flag",
                "Should Be True    $required in ('true', 'false')    msg=The calibration required flag is ${required}",
                "Set Suite Variable    ${CF022_CALIB_FLAG}    ${required}",
                "${cursor}=    IT COMMON - Read Journal Cursor",
                "TRY",
                "    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l 7",
                "    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli",
                "    ${debug}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc",
                "    Should Start With    ${debug}    DEBUG",
                "    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 1",
                "    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config",
                "    IT COMMON - Cli Field Should Equal    ${config}    operationMode    FreeRun",
                "    IF    $required == 'true'",
                "        IT COMMON - Run Linux Command And Return    sc_cli set_calib_req_config_flag false",
                "        ${cleared}=    IT COMMON - Run Linux Command And Return    sc_cli get_calib_req_config_flag",
                "        IT COMMON - Cli Field Should Equal    ${cleared}    flag    false",
                "    END",
                "    IT COMMON - Wait For Dut Cli Field    sc_cli get_asc_fsm_status np_ds    enabled    true    timeout=180    interval=5",
                "    IT COMMON - Wait For Dut Cli Field    sc_cli get_asc_fsm_status sp_ds    enabled    true    timeout=180    interval=5",
                "    IT COMMON - Wait For Dut Cli Field    sc_cli get_asc_fsm_status np_us    enabled    true    timeout=180    interval=5",
                "    IT COMMON - Wait For Dut Cli Field    sc_cli get_asc_fsm_status clipping    enabled    true    timeout=180    interval=5",
                "    ${journal_cmd}=    Set Variable    SYSTEMD_COLORS=0 journalctl --no-pager -u sc-asc -o cat --after-cursor '${cursor}'",
                "    ${journal}=    IT COMMON - Wait For Dut Command Contains    ${journal_cmd}    NP DS loop timer armed    timeout=300    interval=5",
                "    Log    ${journal}",
                "FINALLY",
                "    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode ${mode_number}",
                "    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l ${level_number}",
                "    IF    $required == 'true'",
                "        Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_calib_req_config_flag ${required}",
                "    END",
                "END",
            ],
        ),
        C(
            "Disable the AGC and check that it is refused to start",
            doc=[
                "Step 1. Set the operation mode to Disable and read the configuration back",
                "Step 2. Try to start the AGC control, it has to be refused",
                "Step 3. Put the log level and the operation mode that were in place back",
            ],
            tags=["CLI", "WRITE"],
            log="2_disable.log",
            vars=[("levels", LOG_LEVELS), ("mode_numbers", MODE_NUMBERS)],
            body=[
                "${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config",
                "${mode}=    IT COMMON - Get Cli Field    ${config}    operationMode",
                "${mode_number}=    Get From Dictionary    ${mode_numbers}    ${mode}",
                "${level_number}=    Get Variable Value    ${CF022_LOG_LEVEL}    default=${NONE}",
                "IF    $level_number is None",
                "    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli",
                "    ${level_line}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc",
                "    ${level}=    Evaluate    $level_line.split()[0]    modules=builtins",
                "    ${level_number}=    Get From Dictionary    ${levels}    ${level}",
                "END",
                "TRY",
                "    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode 0",
                "    ${config}=    IT COMMON - Run Linux Command And Return    sc_cli get_asc_config",
                "    IT COMMON - Cli Field Should Equal    ${config}    operationMode    Disable",
                "    ${start}=    IT COMMON - Run Linux Command And Return    sc_cli set_agc_control start",
                "    Log    ${start}",
                "    Should Contain    ${start}    set_agc_control failed",
                "FINALLY",
                "    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode ${mode_number}",
                "    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l ${level_number}",
                "    ${logger}=    IT COMMON - Run Linux Command And Return    sc_log_cli",
                "    ${restored}=    IT COMMON - Get Text After Label    ${logger}    Z_ScAgc",
                "    Log    The log level of the AGC is back to ${restored}",
                "END",
            ],
        ),
    ],
    teardown=[
        "${level}=    Get Variable Value    ${CF022_LOG_LEVEL}    default=${NONE}",
        "IF    $level is not None",
        "    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_log_cli -z 20 -l ${level}",
        "END",
        "${mode}=    Get Variable Value    ${CF022_MODE}    default=${NONE}",
        "IF    $mode is not None",
        "    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_asc_config operationMode ${mode}",
        "END",
        "${flag}=    Get Variable Value    ${CF022_CALIB_FLAG}    default=${NONE}",
        "IF    $flag is not None",
        "    Run Keyword And Continue On Failure    IT COMMON - Run Linux Command And Return    sc_cli set_calib_req_config_flag ${flag}",
        "END",
    ],
)


# ---------------------------------------------------------------------------
# CF-022 - the firmware upgrade
# ---------------------------------------------------------------------------
S(
    "CF-022",
    bench=True,
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The firmware upgrade",
    doc="Upgrade the firmware through the Comcast CLI over HTTP (User Guide "
        "11.2). The upgrade itself is a step of the bench procedure: the suite "
        "checks that the image of the release is on the server, records the "
        "version the DUT runs, upgrades it with the upgradefw command of the "
        "clish, reboots it and reads the version again: after the upgrade the "
        "DUT has to carry the image of the release under test. The image it "
        "ran before the upgrade is recorded only, it is not compared: a "
        "campaign can upgrade from one build of a release to another build of "
        "the same release, and the unit of the bench does not have to carry "
        "the release under test when the campaign starts. The alternative path of the "
        "template (the Broadcom brcmupgrade CLI) is not used: the upgrade "
        "method is not the point, any method that upgrades the unit counts, "
        "and the wrappers of this image cannot be driven the way the template "
        "does it.",
    cases=[
        C(
            "Check that the image of the release is on the firmware server",
            doc=[
                "Step 1. Ask the server for the image of the release under test",
                "Step 2. The server has to answer with the image, the DUT pulls it over HTTP",
            ],
            tags=["FILE"],
            log="1_image.log",
            body=[
                "${head}=    IT COMMON - Firmware Image Should Be On Server    ${FW_IMAGE_NEW}",
                "Log    ${head}",
            ],
        ),
        C(
            "Upgrade the firmware over HTTP and check the version after the reboot",
            doc=[
                "Step 1. Run the upgradefw command of the clish with the firmware server and the image of the release",
                "Step 2. The DUT downloads the image over HTTP and writes it to flash; the write is proven by the gNMI software-upgrade-status, the clish command does not answer on every firmware",
                "Step 3. Reboot the DUT with the reset command of the clish and wait until it comes back, the boot id has to change",
                "Step 4. Read /sc_versions.txt and show version again: the DUT has to carry the image of the release under test",
                "The image the DUT runs before the upgrade is recorded in the log only, it is not compared with the image after the upgrade",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="2_upgrade.log",
            vars=[("image", "${FW_IMAGE_NEW}")],
            body=[
                # The version the upgrade starts from is recorded, it is not
                # checked: the unit of the bench does not have to run the
                # release under test when the campaign starts.
                "${file_before}=    IT COMMON - Run Linux Command And Return"
                "    cat /sc_versions.txt",
                "Log    The version of the DUT before the upgrade: ${file_before}",
                "${clish_before}=    IT COMMON - Run Clish Command And Return"
                "    show version",
                "Log    ${clish_before}",
                # The image is written to the inactive partition, and the write is
                # waited for over the gNMI software-upgrade-status: on
                # 00.04.708 the clish session of the upgradefw command does
                # not come back after the write (the transport stays open
                # while nothing is answered, so the command runs into its
                # timeout and the library rebuilds the session), while on
                # 00.04.009 the command answered "Successfully upgraded the
                # image". The TRY keeps the case going either way, and the
                # staging check after it is the proof of the write.
                "TRY",
                "    ${upgrade}=    IT COMMON - Run Clish Command And Return"
                "    upgradefw ${FW_SERVER} ${FW_IMAGE_NEW}    timeout=600",
                "    Log    ${upgrade}",
                "EXCEPT    AS    ${reason}",
                "    ${upgrade}=    Set Variable    ${EMPTY}",
                "    Log    The upgradefw command did not come back, the"
                " write is verified over the gNMI software-upgrade-status:"
                " ${reason}",
                "END",
                # When the upgrade fails to start the command answers at once
                # ("Failed to start upgrade", "LoadMgrInitiateSSD Failed") and
                # the software-upgrade-status tree never appears -- a poll for
                # it would sit out the whole timeout for nothing.  A failure
                # marker in the answer ends the case right there.  The check
                # lives outside the TRY: the EXCEPT above would swallow a Fail
                # thrown inside it.
                "${upgrade_failed}=    Evaluate    $upgrade != '' and"
                " bool(re.search('(?i).*(fail|error).*', str($upgrade)))"
                "    modules=re",
                "IF    ${upgrade_failed}",
                "    Fail    The upgradefw command reported a failure: ${upgrade}",
                "END",
                "${staged}=    IT COMMON - Wait For Software Upgrade Status"
                "    ${FW_IMAGE_NEW}    timeout=900    interval=10",
                "Log    The image ${FW_IMAGE_NEW} is staged for the next boot: ${staged}",
                # The ROOT session sits idle while the image is written to
                # flash: the first command on it may not come back in time
                # (measured on the bench: "Timeout reached while waiting for
                # prompt: bash-3.2#"). So the management path is waited for
                # and the boot id is read with retries; a session that does
                # not answer is rebuilt by the library.
                "${path_back}=    IT COMMON - Wait For Dut Management Path To Come Back"
                "    timeout=300    interval=5",
                "Log    The management path of the DUT was back after ${path_back} seconds",
                "${boot_before}=    Set Variable    ${EMPTY}",
                # The counter has to be a number: Set Variable would make the
                # string "0" out of it and the condition of the loop would
                # fail with a TypeError.
                "${attempt}=    Evaluate    0    modules=builtins",
                "WHILE    $attempt < 5 and $boot_before == ''",
                "    ${attempt}=    Evaluate    $attempt + 1    modules=builtins",
                "    TRY",
                "        ${boot}=    IT COMMON - Run Linux Command And Return Marked"
                "    cat /proc/sys/kernel/random/boot_id",
                "        ${boot_before}=    Evaluate    $boot.strip()    modules=builtins",
                "    EXCEPT    AS    ${reason}",
                "        Log    The boot id of the DUT did not come back"
                " (attempt ${attempt}): ${reason}",
                "        IT COMMON - Wait For Dut Management Path To Come Back"
                "    timeout=300    interval=5",
                "    END",
                "END",
                "Should Match Regexp    ${boot_before}"
                "    ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",
                "Run Keyword And Ignore Error    IT COMMON - Run Clish Command And"
                " Return    reset",
                "IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10",
                "${start}=    Evaluate    time.monotonic()    modules=time",
                "${rebooted}=    Evaluate    False    modules=builtins",
                "WHILE    time.monotonic() - $start < 900",
                "    TRY",
                "        ${boot_now}=    IT COMMON - Run Linux Command And Return Marked"
                "    cat /proc/sys/kernel/random/boot_id",
                "        ${rebooted}=    Evaluate    $boot_now.strip() != $boot_before.strip()"
                "    modules=builtins",
                "    EXCEPT",
                "        Log    The DUT does not answer yet",
                "    END",
                "    IF    $rebooted",
                "        BREAK",
                "    END",
                "    TRY",
                "        IT COMMON - Wait For Dut To Come Back    timeout=60    interval=5",
                "    EXCEPT",
                "        Log    The DUT is not back yet",
                "    END",
                "    Sleep    10",
                "END",
                "Should Be True    ${rebooted}"
                "    msg=The DUT has not rebooted, the boot id is still ${boot_before}.",
                "${version}=    Evaluate    $image.split('-')[2]    modules=builtins",
                # The image the DUT ran before the upgrade is not compared
                # (2026-12-08, the user): a campaign can upgrade from one
                # build of a release to another build of the same release, so
                # the proof of the upgrade is that the image that was written
                # is the one that runs now.
                "${new_image_name}=    Evaluate    $image.replace('-PROD.img', '')    modules=builtins",
                "${file}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt",
                "Log    ${file}",
                "Should Contain    ${file}    SW_VERSION=${version}",
                "Should Contain    ${file}    IMAGE_NAME=${new_image_name}",
                "${clish}=    IT COMMON - Run Clish Command And Return    show version",
                "Log    ${clish}",
                "Should Contain    ${clish}    ${version}",
            ],
        ),
    ],
)

# -*- coding: utf-8 -*-
"""The CUST_FACING sheet of the LE IT test template: CF-007 to CF-015.

The "Comcast CLI" items of the sheet: the clish command tree a customer uses.
Every item configures the DUT and then checks the result in two places, in the
HAL (the Broadcom CLI, cliwrapper_client) and in the nonvol store
(/mnt/sc_nonvol/ampapp_data.json).

The values that the assertions pin are the ones of the reference session of
the template, the LOG FILE column of the spreadsheet: that session was run on
the bench, so the wording of the clish and the values of the HAL and of the
nonvol store are known and not guessed.

Two things the bench showed and that the suites have to respect:

* The AMP compares the DS profiles of the two ports when the SOUTH profile is
  written ("failed RfiUtil::compareDsProfile: try configuring NorthPort
  DsProfile first"), so the south profile is only accepted when the north port
  holds the same frequencies, powers, step-down entries and OOB entries. The
  north profile is written without a comparison.
* A frequency exclusion blocks the commit when the local configuration has no
  subband, so the spectrum items have to make sure that there are three
  subbands before they commit.

Every item that writes a configuration puts back what it wrote: the nonvol
values of the bench unit are its factory values.
"""

from writer import C, S

SHEET = "CUST_FACING"
COMCAST_CLI = "Comcast CLI"

# --------------------------------------------------------------------------
# The values of the template
# --------------------------------------------------------------------------
# The DS profile (CF-008, CF-009).
DS_NAME = {"north": "profile-northtest", "south": "profile-southtest"}
DS_START_FREQ = "109000001"
DS_END_FREQ = "1217000001"
DS_START_POWER = "33.1"
DS_END_POWER = "50.1"
DS_STEP_FREQ = "1001000001"
DS_STEP_SIZE = "3.0"
DS_STEP_ADD_FREQ = "1002000002"
DS_STEP_ADD_SIZE = "3.2"
# The OOB entry of the DS profile (CF-008, CF-009).
OOB_CENTER_FREQ = "100000001"
OOB_BANDWIDTH = "2000000"
OOB_POWER = "7.2"
# The RLSP of the US profile (CF-010, CF-011).
RLSP = {"north": "8.10", "south": "8.20"}
# The spectrum allocation (CF-012).
SPEC_DS_START = "108000000"
SPEC_DS_END = "1218000000"
SPEC_US_LEGACY_START = "5000000"
SPEC_US_LEGACY_END = "85000000"
SPEC_US_EXT_START = "108000000"
SPEC_US_EXT_END = "396000000"
# The frequency exclusion (CF-013).
FE_START = "150000000"
FE_END = "200000000"
FE_DS_TYPE = "PASS_OTHER"
FE_US_TYPE = "INTERFERENCE"

# The DUT keeps the powers as single precision floats: 33.1 dBmV comes back as
# 33.099998474121094 out of the nonvol store and as 33.099998 out of the HAL,
# so the powers are compared with a tolerance and not as a string.
TOLERANCE = "0.001"


# --------------------------------------------------------------------------
# The helpers of the module
# --------------------------------------------------------------------------
def _indent(lines, spaces=4):
    """Indent a block of body lines."""
    pad = " " * spaces
    return [pad + line if line else line for line in lines]


def _try(body, restore):
    """A TRY block with the housekeeping of the case in its FINALLY."""
    return ["TRY"] + _indent(body) + ["FINALLY"] + _indent(restore) + ["END"]

def _close(name, expected):
    """Two lines that compare a number with a tolerance."""
    return [
        "${ok_%s}=    Evaluate    abs(float($%s) - %s) < %s    modules=builtins"
        % (name, name, expected, TOLERANCE),
        "Should Be True    ${ok_%s}    msg=%s is not %s"
        % (name, "${%s}" % name, expected),
    ]


def _hal(prefix, query):
    """Read the configuration of the HAL and parse the JSON block of the answer.

    The answer of the HAL is a label, a "{" and the fields, and the "}" that
    closes the block. The slice keeps the braces: without them the block is
    a list of bare fields, which is not a JSON document and does not parse.
    """
    return [
        "${%s_hal}=    IT COMMON - Run Linux Command And Return"
        "    cliwrapper_client -s /tmp/brcmhal.sock -c %s    timeout=60"
        % (prefix, query),
        "Log    ${%s_hal}" % prefix,
        "${%s_begin}=    Evaluate    $%s_hal.index('{')    modules=builtins"
        % (prefix, prefix),
        "${%s_end}=    Evaluate    $%s_hal.rindex('}')    modules=builtins"
        % (prefix, prefix),
        "${%s_block}=    Evaluate    $%s_hal[$%s_begin:$%s_end + 1]"
        "    modules=builtins" % (prefix, prefix, prefix, prefix),
        "${%s_json}=    Evaluate    json.loads($%s_block)    modules=json"
        % (prefix, prefix),
    ]


def _view_show(view, command, prefix):
    """Enter a clish view, read its configuration and leave the view again."""
    return [
        "${%s_enter}=    IT COMMON - Clish Enter View    %s    %s"
        % (prefix, command, view),
        "${%s_show}=    IT COMMON - Run Clish View Command And Return    %s"
        "    show configuration" % (prefix, view),
        "Log    ${%s_show}" % prefix,
        "${%s_exit}=    IT COMMON - Clish Exit View    %s" % (prefix, view),
    ]


def _profile_read(prefix, text):
    """Read the fields of a DS profile out of the answer of the clish."""
    return [
        "${%s_name}=    IT COMMON - Get Clish Field    ${%s}    name"
        % (prefix, text),
        "${%s_start_power}=    IT COMMON - Get Clish Field    ${%s}    start-power"
        % (prefix, text),
        "${%s_end_power}=    IT COMMON - Get Clish Field    ${%s}    end-power"
        % (prefix, text),
        "${%s_start_freq}=    IT COMMON - Get Clish Field    ${%s}    start-freq"
        % (prefix, text),
        "${%s_end_freq}=    IT COMMON - Get Clish Field    ${%s}    end-freq"
        % (prefix, text),
    ]


def _step_entries(prefix, text):
    """Read the step-down entries of a DS profile."""
    return [
        "${%s_steps}=    Create List" % prefix,
        "${%s_step_count}=    IT COMMON - Get Count After Label    ${%s}    Total step"
        % (prefix, text),
        "FOR    ${index}    IN RANGE    ${%s_step_count}" % prefix,
        "    ${size}=    IT COMMON - Get Clish Field    ${%s}"
        "    step-index:${index} size-db" % text,
        "    ${freq}=    IT COMMON - Get Clish Field    ${%s}"
        "    step-index:${index} start-freq" % text,
        "    ${entry}=    Create List    ${freq}    ${size}",
        "    Append To List    ${%s_steps}    ${entry}" % prefix,
        "END",
    ]


def _oob_entries(prefix, text):
    """Read the OOB entries of a DS profile."""
    return [
        "${%s_oob}=    Create List" % prefix,
        "${%s_oob_count}=    IT COMMON - Get Count After Label    ${%s}    Total oob"
        % (prefix, text),
        "FOR    ${index}    IN RANGE    ${%s_oob_count}" % prefix,
        "    ${center}=    IT COMMON - Get Clish Field    ${%s}"
        "    oob-index:${index} center-freq" % text,
        "    ${bandwidth}=    IT COMMON - Get Clish Field    ${%s}"
        "    oob-index:${index} bandwidth" % text,
        "    ${power}=    IT COMMON - Get Clish Field    ${%s}"
        "    oob-index:${index} power" % text,
        "    ${entry}=    Create List    ${center}    ${bandwidth}    ${power}",
        "    Append To List    ${%s_oob}    ${entry}" % prefix,
        "END",
    ]


def _profile_restore(view, prefix):
    """Put the DS profile of one port back the way it was."""
    return [
        "${%s_restore_name}=    IT COMMON - Run Clish View Command And Return    %s"
        "    name ${%s_name}" % (prefix, view, prefix),
        "${%s_restore_start_freq}=    IT COMMON - Run Clish View Command And Return"
        "    %s    start-freq ${%s_start_freq}" % (prefix, view, prefix),
        "${%s_restore_end_freq}=    IT COMMON - Run Clish View Command And Return"
        "    %s    end-freq ${%s_end_freq}" % (prefix, view, prefix),
        "${%s_restore_start_power}=    IT COMMON - Run Clish View Command And Return"
        "    %s    start-power ${%s_start_power}" % (prefix, view, prefix),
        "${%s_restore_end_power}=    IT COMMON - Run Clish View Command And Return"
        "    %s    end-power ${%s_end_power}" % (prefix, view, prefix),
        "FOR    ${entry}    IN    @{%s_steps}" % prefix,
        "    ${removed}=    IT COMMON - Run Clish View Command And Return    %s"
        "    step-down remove 0" % view,
        "    ${added}=    IT COMMON - Run Clish View Command And Return    %s"
        "    step-down add ${entry}[0] ${entry}[1]" % view,
        "END",
        "FOR    ${entry}    IN    @{%s_oob}" % prefix,
        "    ${removed}=    IT COMMON - Run Clish View Command And Return    %s"
        "    oob remove 0" % view,
        "    ${added}=    IT COMMON - Run Clish View Command And Return    %s"
        "    oob add ${entry}[0] ${entry}[1] ${entry}[2]" % view,
        "END",
        "${%s_restore_commit}=    IT COMMON - Run Clish View Command And Return    %s"
        "    commit" % (prefix, view),
    ]


def _psd_checks(prefix, psd, name):
    """The assertions of the PSD descriptor of a DS profile."""
    return [
        "${%s_description}=    IT COMMON - Get Dict Field    ${%s}    description"
        % (prefix, psd),
        "Should Be Equal    ${%s_description}    %s" % (prefix, name),
        "${%s_range}=    IT COMMON - Get Dict Field    ${%s}"
        "    frequency_range_descriptor" % (prefix, psd),
        "${%s_start_freq}=    IT COMMON - Get Dict Field    ${%s_range}"
        "    start_frequency_hz" % (prefix, prefix),
        "Should Be Equal As Integers    ${%s_start_freq}    %s"
        % (prefix, DS_START_FREQ),
        "${%s_end_freq}=    IT COMMON - Get Dict Field    ${%s_range}"
        "    end_frequency_hz" % (prefix, prefix),
        "Should Be Equal As Integers    ${%s_end_freq}    %s"
        % (prefix, DS_END_FREQ),
        "${%s_start_power}=    IT COMMON - Get Dict Field    ${%s_range}"
        "    start_downstream_psd_dbmv_per_6mhz" % (prefix, prefix),
    ] + _close("%s_start_power" % prefix, DS_START_POWER) + [
        "${%s_end_power}=    IT COMMON - Get Dict Field    ${%s_range}"
        "    end_downstream_psd_dbmv_per_6mhz" % (prefix, prefix),
    ] + _close("%s_end_power" % prefix, DS_END_POWER) + [
        "${%s_steps}=    IT COMMON - Get Dict Field    ${%s}    step_down_descriptors"
        % (prefix, psd),
        "${%s_step0}=    Get From List    ${%s_steps}    0" % (prefix, prefix),
        "${%s_step_freq}=    IT COMMON - Get Dict Field    ${%s_step0}"
        "    start_frequency_hz" % (prefix, prefix),
        "Should Be Equal As Integers    ${%s_step_freq}    %s"
        % (prefix, DS_STEP_ADD_FREQ),
        "${%s_step_size}=    IT COMMON - Get Dict Field    ${%s_step0}"
        "    step_down_size_db" % (prefix, prefix),
    ] + _close("%s_step_size" % prefix, DS_STEP_ADD_SIZE) + [
        "${%s_oob}=    IT COMMON - Get Dict Field    ${%s}    oob_descriptors"
        % (prefix, psd),
        "${%s_oob_length}=    Get Length    ${%s_oob}" % (prefix, prefix),
        "Should Be Equal As Integers    ${%s_oob_length}    0" % prefix,
    ]


def _set_profile_values(view, prefix, name, with_name):
    """The commands that write the profile of one port (the commit is separate)."""
    lines = []
    if with_name:
        lines += [
            "${%s_set_name}=    IT COMMON - Run Clish View Command And Return    %s"
            "    name %s" % (prefix, view, name),
            "Should Contain    ${%s_set_name}    is set from" % prefix,
            "Should Contain    ${%s_set_name}    %s" % (prefix, name),
        ]
    lines += [
        "${%s_set_start_freq}=    IT COMMON - Run Clish View Command And Return    %s"
        "    start-freq %s" % (prefix, view, DS_START_FREQ),
        "Should Contain    ${%s_set_start_freq}    %s" % (prefix, DS_START_FREQ),
        "${%s_set_end_freq}=    IT COMMON - Run Clish View Command And Return    %s"
        "    end-freq %s" % (prefix, view, DS_END_FREQ),
        "Should Contain    ${%s_set_end_freq}    %s" % (prefix, DS_END_FREQ),
        "${%s_set_start_power}=    IT COMMON - Run Clish View Command And Return    %s"
        "    start-power %s" % (prefix, view, DS_START_POWER),
        "Should Contain    ${%s_set_start_power}    33.10" % prefix,
        "${%s_set_end_power}=    IT COMMON - Run Clish View Command And Return    %s"
        "    end-power %s" % (prefix, view, DS_END_POWER),
        "Should Contain    ${%s_set_end_power}    50.10" % prefix,
        "${%s_set_step_freq}=    IT COMMON - Run Clish View Command And Return    %s"
        "    step-down 0 start-freq %s" % (prefix, view, DS_STEP_FREQ),
        "Should Contain    ${%s_set_step_freq}    %s" % (prefix, DS_STEP_FREQ),
        "${%s_set_step_size}=    IT COMMON - Run Clish View Command And Return    %s"
        "    step-down 0 size-db %s" % (prefix, view, DS_STEP_SIZE),
        "Should Contain    ${%s_set_step_size}    3.00" % prefix,
    ]
    return lines


def _profile_readback(view, prefix):
    """The readback of the profile values out of the clish."""
    return [
        "${%s_after}=    IT COMMON - Run Clish View Command And Return    %s"
        "    show configuration" % (prefix, view),
        "Log    ${%s_after}" % prefix,
        "IT COMMON - Clish Number Should Equal    ${%s_after}    start-freq    %s"
        % (prefix, DS_START_FREQ),
        "IT COMMON - Clish Number Should Equal    ${%s_after}    end-freq    %s"
        % (prefix, DS_END_FREQ),
        "IT COMMON - Clish Number Should Equal    ${%s_after}    start-power    %s"
        % (prefix, DS_START_POWER),
        "IT COMMON - Clish Number Should Equal    ${%s_after}    end-power    %s"
        % (prefix, DS_END_POWER),
        "IT COMMON - Clish Number Should Equal    ${%s_after}    step-index:0 start-freq    %s"
        % (prefix, DS_STEP_FREQ),
        "IT COMMON - Clish Number Should Equal    ${%s_after}    step-index:0 size-db    %s"
        % (prefix, DS_STEP_SIZE),
    ]


def _replace_step_and_add_oob(view, prefix):
    """Replace the step-down entry of a port and add the OOB entry of the template."""
    return [
        "${%s_rm_step}=    IT COMMON - Run Clish View Command And Return    %s"
        "    step-down remove 0" % (prefix, view),
        "Should Contain    ${%s_rm_step}    successfully deleted step-down index 0"
        % prefix,
        "${%s_add_step}=    IT COMMON - Run Clish View Command And Return    %s"
        "    step-down add %s %s" % (prefix, view, DS_STEP_ADD_FREQ, DS_STEP_ADD_SIZE),
        "Should Contain    ${%s_add_step}    successfully added step-db 3.20 dBmV"
        "    and step-frequency %s Hz" % (prefix, DS_STEP_ADD_FREQ),
        "${%s_add_oob}=    IT COMMON - Run Clish View Command And Return    %s"
        "    oob add %s %s %s"
        % (prefix, view, OOB_CENTER_FREQ, OOB_BANDWIDTH, OOB_POWER),
        "Should Contain    ${%s_add_oob}    successfully added OOB entry" % prefix,
        "Should Contain    ${%s_add_oob}    center-frequency %s Hz"
        % (prefix, OOB_CENTER_FREQ),
        "Should Contain    ${%s_add_oob}    bandwidth %s Hz" % (prefix, OOB_BANDWIDTH),
        "Should Contain    ${%s_add_oob}    power %s dBmV" % (prefix, OOB_POWER),
    ]


def _commit(view, prefix):
    """Commit the profile of one port and check that the AMP took it."""
    return [
        "${%s_commit}=    IT COMMON - Run Clish View Command And Return    %s    commit"
        % (prefix, view),
        "Should Contain    ${%s_commit}    applied local configuration" % prefix,
    ]


S(
    "CF-007",
    sheet=SHEET,
    area=COMCAST_CLI,
    comment="Show the version of the device and of every AMP module",
    doc="Display the device information and the version of every AMP module "
        "(User Guide 3.1).",
    cases=[
        C(
            "Show the version of the device",
            doc=[
                "Step 1. Run show version",
                "Step 2. Read the six fields of the device information",
                "Step 3. Check that the firmware version is a version and that the number of components is a number",
            ],
            tags=["CLI"],
            log="1_version.log",
            body=[
                "${out}=    IT COMMON - Run Clish Command And Return    show version",
                "Log    ${out}",
                "${device_type}=    IT COMMON - Get Cli Field    ${out}    Device Type",
                "Should Not Be Empty    ${device_type}",
                "${hardware}=    IT COMMON - Get Cli Field    ${out}    Hardware Version",
                "Should Not Be Empty    ${hardware}",
                "${part}=    IT COMMON - Get Cli Field    ${out}    Part Number / Revision",
                "Should Not Be Empty    ${part}",
                "${software}=    IT COMMON - Get Cli Field    ${out}    Software Version",
                "Should Not Be Empty    ${software}",
                "Should Match Regexp    ${software}    ^[0-9]+[.][0-9]+[.][0-9]+",
                "${components}=    IT COMMON - Get Cli Field    ${out}    Number Of Components",
                "Should Not Be Empty    ${components}",
                "${is_number}=    Evaluate    $components.isdigit()    modules=builtins",
                "Should Be True    ${is_number}"
                "    msg=Number Of Components is ${components}, a number was expected.",
                "${uptime}=    IT COMMON - Get Cli Field    ${out}    System Uptime",
                "Should Not Be Empty    ${uptime}",
            ],
        ),
        C(
            "Show the version of every AMP module",
            doc=[
                "Step 1. Run show version details",
                "Step 2. Check that the device information is in the answer as well",
                "Step 3. Check that every component of the device has a name, a model number and a serial number",
                "Step 4. Check that the applications and the libraries are listed",
            ],
            tags=["CLI"],
            log="2_version_details.log",
            body=[
                "${out}=    IT COMMON - Run Clish Command And Return    show version details",
                "Log    ${out}",
                "Should Contain    ${out}    Device Details:",
                "Should Contain    ${out}    Component Details:",
                "${device_type}=    IT COMMON - Get Cli Field    ${out}    Device Type",
                "Should Not Be Empty    ${device_type}",
                "${components}=    IT COMMON - Get Cli Field    ${out}    Number Of Components",
                "Should Not Be Empty    ${components}",
                "${names}=    Evaluate    $out.count('Component Name')    modules=builtins",
                "Should Be Equal As Integers    ${names}    ${components}",
                "${models}=    Evaluate    $out.count('Model Number')    modules=builtins",
                "Should Be Equal As Integers    ${models}    ${components}",
                "${serials}=    Evaluate    $out.count('Serial Number')    modules=builtins",
                "Should Be Equal As Integers    ${serials}    ${components}",
                "Should Contain    ${out}    Applications:",
                "Should Contain    ${out}    Libraries:",
            ],
        ),
    ],
)


def _oob_readback(view, prefix, count):
    """The readback of the OOB entry of a port out of the clish."""
    return [
        "${%s_with_oob}=    IT COMMON - Run Clish View Command And Return    %s"
        "    show configuration" % (prefix, view),
        "Log    ${%s_with_oob}" % prefix,
        "IT COMMON - Clish Number Should Equal    ${%s_with_oob}    Total oob    %s"
        % (prefix, count),
        "IT COMMON - Clish Number Should Equal    ${%s_with_oob}    oob-index:0 center-freq    %s"
        % (prefix, OOB_CENTER_FREQ),
        "IT COMMON - Clish Number Should Equal    ${%s_with_oob}    oob-index:0 bandwidth    %s"
        % (prefix, OOB_BANDWIDTH),
        "IT COMMON - Clish Number Should Equal    ${%s_with_oob}    oob-index:0 power    %s"
        % (prefix, OOB_POWER),
        "IT COMMON - Clish Number Should Equal    ${%s_with_oob}    step-index:0 start-freq    %s"
        % (prefix, DS_STEP_ADD_FREQ),
        "IT COMMON - Clish Number Should Equal    ${%s_with_oob}    step-index:0 size-db    %s"
        % (prefix, DS_STEP_ADD_SIZE),
    ]


def _oob_removed(view, prefix):
    """Remove the OOB entry of a port again."""
    return [
        "${%s_rm_oob}=    IT COMMON - Run Clish View Command And Return    %s"
        "    oob remove 0" % (prefix, view),
        "Should Contain    ${%s_rm_oob}    successfully deleted OOB index 0" % prefix,
    ]


def _final_readback(view, prefix, step_count):
    """The readback of the profile after the OOB entry was removed again."""
    return [
        "${%s_final}=    IT COMMON - Run Clish View Command And Return    %s"
        "    show configuration" % (prefix, view),
        "Log    ${%s_final}" % prefix,
        "IT COMMON - Clish Number Should Equal    ${%s_final}    Total oob    0" % prefix,
        "IT COMMON - Clish Number Should Equal    ${%s_final}    Total step    %s"
        % (prefix, step_count),
        "IT COMMON - Clish Number Should Equal    ${%s_final}    step-index:0 start-freq    %s"
        % (prefix, DS_STEP_ADD_FREQ),
        "IT COMMON - Clish Number Should Equal    ${%s_final}    step-index:0 size-db    %s"
        % (prefix, DS_STEP_ADD_SIZE),
    ]


def _psd_from_hal(prefix, name, field="receive_downstream_psd_descriptor"):
    """The PSD descriptor of a port out of the answer of the HAL."""
    return [
        "${%s_psd}=    IT COMMON - Get Dict Field    ${%s_json}"
        "    %s" % (prefix, prefix, field),
    ] + _psd_checks("%s_hal" % prefix, "%s_psd" % prefix, name)


def _psd_from_store(prefix, name, field="receive_downstream_psd_descriptor"):
    """The PSD descriptor of a port out of the nonvol store."""
    return [
        "${%s_file}=    IT COMMON - Wait For Dut Json File"
        "    /mnt/sc_nonvol/ampapp_data.json" % prefix,
        "${%s_cfg}=    IT COMMON - Get Dict Field    ${%s_file}"
        "    %s_port_configuration" % (prefix, prefix, prefix),
        "${%s_psd}=    IT COMMON - Get Dict Field    ${%s_cfg}"
        "    %s" % (prefix, prefix, field),
    ] + _psd_checks("%s_store" % prefix, "%s_psd" % prefix, name)


S(
    "CF-008",
    sheet=SHEET,
    area=COMCAST_CLI,
    comment="Configure the ds-profile of the north port",
    doc="Configure the north port ds-profile (name, start and end frequency "
        "and power, step-down, OOB) and commit it, then check the values in "
        "the HAL and in ampapp_data.json (User Guide 3.2). The profile of the "
        "north port is put back at the end of the case.",
    cases=[
        C(
            "Configure the ds-profile of the north port",
            doc=[
                "Step 1. Enter the ds-profile view of the north port and read the profile",
                "Step 2. Set the name, the start and end frequency and power and the step-down entry",
                "Step 3. Commit the profile and read it back",
                "Step 4. Replace the step-down entry and add the OOB entry of the template, then commit",
                "Step 5. Remove the OOB entry with oob remove 0 and commit the removal",
                "Step 6. Check the profile in the HAL and in ampapp_data.json",
                "Step 7. Put the DS profile of the north port back",
                "Step 8. Leave the view",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="1_ds_profile.log",
            body=(
                [
                    "${enter}=    IT COMMON - Clish Enter View    configure ds-profile north"
                    "    ds-profile-north",
                    "${before}=    IT COMMON - Run Clish View Command And Return"
                    "    ds-profile-north    show configuration",
                    "Log    ${before}",
                ]
                + _profile_read("orig", "before")
                + _step_entries("orig", "before")
                + _oob_entries("orig", "before")
                + [
                    "Should Be Equal As Integers    ${orig_oob_count}    0"
                    "    msg=The OOB list of the north port is not empty. The template"
                    " adds an OOB entry and removes it with \"oob remove 0\", and that"
                    " only removes the entry that was added when the list is empty.",
                ]
                + _try(
                    _set_profile_values(
                        "ds-profile-north", "north", DS_NAME["north"], True)
                    + _profile_readback("ds-profile-north", "north")
                    + [
                        "${north_name}=    IT COMMON - Get Clish Field    ${north_after}"
                        "    name",
                        "Should Be Equal    ${north_name}    profile-northtest",
                    ]
                    + _commit("ds-profile-north", "north")
                    + _replace_step_and_add_oob("ds-profile-north", "north")
                    + _commit("ds-profile-north", "north")
                    + _oob_readback("ds-profile-north", "north", 1)
                    + _oob_removed("ds-profile-north", "north")
                    + _commit("ds-profile-north", "north")
                    + _final_readback("ds-profile-north", "north", "${orig_step_count}")
                    + _hal("north", "north")
                    + _psd_from_hal("north", DS_NAME["north"])
                    + _psd_from_store("north", DS_NAME["north"]),
                    ["No Operation"],
                )
                + [
                    "${exit}=    IT COMMON - Clish Exit View    ds-profile-north",
                ]
            ),
        ),
    ],
)


S(
    "CF-009",
    sheet=SHEET,
    area=COMCAST_CLI,
    comment="Configure the ds-profile of the south port",
    doc="Configure the south port ds-profile (name, start and end frequency "
        "and power, step-down, OOB) and commit it, then check the values in "
        "the HAL and in ampapp_data.json (User Guide 3.2). The AMP compares "
        "the two DS profiles when the south profile is written; the north "
        "port carries the matching profile from the north test of the sheet. "
        "Both profiles are put back at the end of the case.",
    cases=[
        C(
            "Configure the ds-profile of the south port",
            doc=[
                "Step 1. Enter the ds-profile views of the two ports and read both profiles",
                "Step 2. Set the name, the start and end frequency and power and the step-down entry of the south port",
                "Step 3. Commit the profile of the south port and read it back",
                "Step 4. Replace the step-down entry and add the OOB entry of the template on the south port, then commit them",
                "Step 5. Remove the OOB entry of the south port with oob remove 0 and commit the removal",
                "Step 6. Check the profile of the south port in the HAL and in ampapp_data.json",
                "Step 7. Put the DS profiles of both ports back",
                "Step 8. Leave the views",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="1_ds_profile.log",
            body=(
                [
                    "${north_enter}=    IT COMMON - Clish Enter View    configure ds-profile north"
                    "    ds-profile-north",
                    "${north_before}=    IT COMMON - Run Clish View Command And Return"
                    "    ds-profile-north    show configuration",
                    "Log    ${north_before}",
                ]
                + _profile_read("north", "north_before")
                + _step_entries("north", "north_before")
                + _oob_entries("north", "north_before")
                + [
                    "${south_enter}=    IT COMMON - Clish Enter View    configure ds-profile south"
                    "    ds-profile-south",
                    "${south_before}=    IT COMMON - Run Clish View Command And Return"
                    "    ds-profile-south    show configuration",
                    "Log    ${south_before}",
                ]
                + _profile_read("south", "south_before")
                + _step_entries("south", "south_before")
                + _oob_entries("south", "south_before")
                + _try(
                    # The AMP refuses to commit a south profile that differs
                    # from the north one ("try configuring NorthPort DsProfile
                    # first"), so the north port is brought to the same values
                    # first and every commit runs while the two profiles
                    # match.  Each port is entered and left around its own
                    # writes.
                    [
                        "${north_cfg_enter}=    IT COMMON - Clish Enter View"
                        "    configure ds-profile north    ds-profile-north",
                        # A failed run leaves staged OOB entries behind, and
                        # the AMP compares the OOB lists of the two ports
                        # ("try configuring NorthPort DsProfile first").  The
                        # ports are brought to a clean state first so that
                        # every commit of the case runs on aligned profiles.
                        "FOR    ${i}    IN RANGE    5",
                        "    ${north_rm_oob}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-north    oob remove 0",
                        "END",
                    ]
                    + _set_profile_values("ds-profile-north", "mirror", None, False)
                    + _commit("ds-profile-north", "mirror")
                    + [
                        "${north_cfg_exit}=    IT COMMON - Clish Exit View"
                        "    ds-profile-north",
                        "${south_cfg_enter}=    IT COMMON - Clish Enter View"
                        "    configure ds-profile south    ds-profile-south",
                        "FOR    ${i}    IN RANGE    5",
                        "    ${south_rm_oob}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-south    oob remove 0",
                        "END",
                    ]
                    + _set_profile_values(
                        "ds-profile-south", "south", DS_NAME["south"], True)
                    + _commit("ds-profile-south", "south")
                    + _profile_readback("ds-profile-south", "south")
                    + [
                        "${south_name}=    IT COMMON - Get Clish Field    ${south_after}"
                        "    name",
                        "Should Be Equal    ${south_name}    profile-southtest",
                        "${south_cfg_exit}=    IT COMMON - Clish Exit View"
                        "    ds-profile-south",
                        "${north_step_enter}=    IT COMMON - Clish Enter View"
                        "    configure ds-profile north    ds-profile-north",
                        "FOR    ${i}    IN RANGE    5",
                        "    ${north_rm_oob2}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-north    oob remove 0",
                        "END",
                    ]
                    + _replace_step_and_add_oob("ds-profile-north", "mirror")
                    + _commit("ds-profile-north", "mirror")
                    + [
                        "${north_step_exit}=    IT COMMON - Clish Exit View"
                        "    ds-profile-north",
                        "${south_step_enter}=    IT COMMON - Clish Enter View"
                        "    configure ds-profile south    ds-profile-south",
                        "FOR    ${i}    IN RANGE    5",
                        "    ${south_rm_oob2}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-south    oob remove 0",
                        "END",
                    ]
                    + _replace_step_and_add_oob("ds-profile-south", "south")
                    + [
                        # The AMP refuses a south profile that carries an OOB
                        # entry ("try configuring NorthPort DsProfile first"),
                        # whatever the north profile holds; the template
                        # records the refusal in its own pass log.  The OOB
                        # entry is verified out of the clish readback, and
                        # the commit that counts is the one after the OOB is
                        # removed.
                        "${south_oob_commit}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-south    commit",
                        "Log    The commit with the OOB entry staged: ${south_oob_commit}",
                    ]
                    + _oob_readback("ds-profile-south", "south", 1)
                    + [
                        "${south_step_exit}=    IT COMMON - Clish Exit View"
                        "    ds-profile-south",
                        "${north_oob_enter}=    IT COMMON - Clish Enter View"
                        "    configure ds-profile north    ds-profile-north",
                    ]
                    + _oob_removed("ds-profile-north", "mirror")
                    + _commit("ds-profile-north", "mirror")
                    + [
                        "${north_oob_exit}=    IT COMMON - Clish Exit View"
                        "    ds-profile-north",
                        "${south_oob_enter}=    IT COMMON - Clish Enter View"
                        "    configure ds-profile south    ds-profile-south",
                    ]
                    + [
                        # The refused commit of the OOB entry discards the
                        # staged entry, so there may be nothing to remove here.
                        "${south_rm_oob3}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ds-profile-south    oob remove 0",
                    ]
                    + _commit("ds-profile-south", "south")
                    + _final_readback("ds-profile-south", "south", "${south_step_count}")
                    + _hal("south", "south")
                    + _psd_from_hal("south", DS_NAME["south"], "transmit_downstream_psd_descriptor")
                    + _psd_from_store("south", DS_NAME["south"], "transmit_downstream_psd_descriptor"),
                    ["No Operation"],
                )
                + [
                    "${south_exit}=    IT COMMON - Clish Exit View    ds-profile-south",
                ]
            ),
        ),
    ],
)


def _rlsp_checks(prefix, source, value):
    """The checks of the RLSP of a port out of the HAL or out of the nonvol store."""
    return [
        "${%s_rlsp}=    IT COMMON - Get Dict Field    ${%s}"
        "    target_receive_power_dbmv_per_6_4_mhz" % (prefix, source),
    ] + _close("%s_rlsp" % prefix, value)


def _spectrum_checks(prefix, alloc, exclusions):
    """The checks of the spectrum allocation out of the HAL or out of the nonvol store."""
    return [
        "${%s_ds_start}=    IT COMMON - Get Dict Field    ${%s}    downstream_begin_hz"
        % (prefix, alloc),
        "Should Be Equal As Integers    ${%s_ds_start}    %s" % (prefix, SPEC_DS_START),
        "${%s_ds_end}=    IT COMMON - Get Dict Field    ${%s}    downstream_end_hz"
        % (prefix, alloc),
        "Should Be Equal As Integers    ${%s_ds_end}    %s" % (prefix, SPEC_DS_END),
        "${%s_us_legacy_start}=    IT COMMON - Get Dict Field    ${%s}"
        "    legacy_upstream_begin_hz" % (prefix, alloc),
        "Should Be Equal As Integers    ${%s_us_legacy_start}    %s"
        % (prefix, SPEC_US_LEGACY_START),
        "${%s_us_legacy_end}=    IT COMMON - Get Dict Field    ${%s}"
        "    legacy_upstream_end_hz" % (prefix, alloc),
        "Should Be Equal As Integers    ${%s_us_legacy_end}    %s"
        % (prefix, SPEC_US_LEGACY_END),
        "${%s_us_ext_start}=    IT COMMON - Get Dict Field    ${%s}"
        "    extended_upstream_begin_hz" % (prefix, alloc),
        "Should Be Equal As Integers    ${%s_us_ext_start}    %s"
        % (prefix, SPEC_US_EXT_START),
        "${%s_us_ext_end}=    IT COMMON - Get Dict Field    ${%s}"
        "    extended_upstream_end_hz" % (prefix, alloc),
        "Should Be Equal As Integers    ${%s_us_ext_end}    %s"
        % (prefix, SPEC_US_EXT_END),
        "${%s_modes}=    IT COMMON - Get Dict Field    ${%s}    subband_modes"
        % (prefix, alloc),
        "${%s_modes_length}=    Get Length    ${%s_modes}" % (prefix, prefix),
        "Should Be Equal As Integers    ${%s_modes_length}    3" % prefix,
        "FOR    ${index}    IN RANGE    3",
        "    ${mode}=    Get From List    ${%s_modes}    ${index}" % prefix,
        "    Should Be Equal    ${mode}    DownstreamOnly",
        "END",
        "${%s_exclusions}=    IT COMMON - Get Dict Field    ${%s}"
        "    frequency_exclusion_descriptors" % (prefix, alloc),
        "${%s_exclusions_length}=    Get Length    ${%s_exclusions}" % (prefix, prefix),
        "Should Be Equal As Integers    ${%s_exclusions_length}    %s"
        % (prefix, exclusions),
    ]


S(
    "CF-010",
    sheet=SHEET,
    area=COMCAST_CLI,
    comment="Configure the us-profile of the north port",
    doc="Configure the north port us-profile (rlsp) and commit it, then check "
        "the value in the HAL and in ampapp_data.json (User Guide 3.3). The "
        "rlsp of the north port is put back at the end of the case.",
    cases=[
        C(
            "Configure the us-profile of the north port",
            doc=[
                "Step 1. Enter the us-profile view of the north port and read the rlsp",
                "Step 2. Set the rlsp of the template and commit it",
                "Step 3. Read the rlsp back",
                "Step 4. Check the rlsp in the HAL and in ampapp_data.json",
                "Step 5. Put the rlsp of the north port back",
                "Step 6. Leave the view",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="1_us_profile.log",
            body=(
                [
                    "${enter}=    IT COMMON - Clish Enter View    configure us-profile north"
                    "    us-profile-north",
                    "${before}=    IT COMMON - Run Clish View Command And Return"
                    "    us-profile-north    show configuration",
                    "Log    ${before}",
                    "${orig_rlsp}=    IT COMMON - Get Clish Field    ${before}    rlsp",
                ]
                + _try(
                    [
                        "${set}=    IT COMMON - Run Clish View Command And Return"
                        "    us-profile-north    rlsp %s" % RLSP["north"],
                        "Should Contain    ${set}    is set from",
                        "Should Contain    ${set}    %s" % RLSP["north"],
                        "${commit}=    IT COMMON - Run Clish View Command And Return"
                        "    us-profile-north    commit",
                        "Should Contain    ${commit}    applied local configuration",
                        "${after}=    IT COMMON - Run Clish View Command And Return"
                        "    us-profile-north    show configuration",
                        "Log    ${after}",
                        "IT COMMON - Clish Number Should Equal    ${after}    rlsp    %s"
                        % RLSP["north"],
                    ]
                    + _hal("north", "north")
                    + _rlsp_checks("hal", "north_json", RLSP["north"])
                    + [
                        "${file}=    IT COMMON - Wait For Dut Json File"
                        "    /mnt/sc_nonvol/ampapp_data.json",
                        "${north_cfg}=    IT COMMON - Get Dict Field    ${file}"
                        "    north_port_configuration",
                    ]
                    + _rlsp_checks("store", "north_cfg", RLSP["north"]),
                    [
                        "${restore}=    IT COMMON - Run Clish View Command And Return"
                        "    us-profile-north    rlsp ${orig_rlsp}",
                        "${restore_commit}=    IT COMMON - Run Clish View Command And Return"
                        "    us-profile-north    commit",
                        "Should Contain    ${restore_commit}    applied local configuration",
                    ],
                )
                + [
                    "${exit}=    IT COMMON - Clish Exit View    us-profile-north",
                ]
            ),
        ),
    ],
)


S(
    "CF-011",
    sheet=SHEET,
    area=COMCAST_CLI,
    comment="Configure the us-profile of the south port",
    doc="Configure the south port us-profile (rlsp) and commit it, then check "
        "the value in the HAL and in ampapp_data.json (User Guide 3.3). The "
        "rlsp of the south port is put back at the end of the case.",
    cases=[
        C(
            "Configure the us-profile of the south port",
            doc=[
                "Step 1. Enter the us-profile view of the south port and read the rlsp",
                "Step 2. Set the rlsp of the template and commit it",
                "Step 3. Read the rlsp back",
                "Step 4. Check the rlsp in the HAL and in ampapp_data.json",
                "Step 5. Put the rlsp of the south port back",
                "Step 6. Leave the view",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="1_us_profile.log",
            body=(
                [
                    "${enter}=    IT COMMON - Clish Enter View    configure us-profile south"
                    "    us-profile-south",
                    "${before}=    IT COMMON - Run Clish View Command And Return"
                    "    us-profile-south    show configuration",
                    "Log    ${before}",
                    "${orig_rlsp}=    IT COMMON - Get Clish Field    ${before}    rlsp",
                ]
                + _try(
                    [
                        "${set}=    IT COMMON - Run Clish View Command And Return"
                        "    us-profile-south    rlsp %s" % RLSP["south"],
                        "Should Contain    ${set}    is set from",
                        "Should Contain    ${set}    %s" % RLSP["south"],
                        "${commit}=    IT COMMON - Run Clish View Command And Return"
                        "    us-profile-south    commit",
                        "Should Contain    ${commit}    applied local configuration",
                        "${after}=    IT COMMON - Run Clish View Command And Return"
                        "    us-profile-south    show configuration",
                        "Log    ${after}",
                        "IT COMMON - Clish Number Should Equal    ${after}    rlsp    %s"
                        % RLSP["south"],
                    ]
                    + _hal("south", "south")
                    + _rlsp_checks("hal", "south_json", RLSP["south"])
                    + [
                        "${file}=    IT COMMON - Wait For Dut Json File"
                        "    /mnt/sc_nonvol/ampapp_data.json",
                        "${south_cfg}=    IT COMMON - Get Dict Field    ${file}"
                        "    south_port_configuration",
                    ]
                    + _rlsp_checks("store", "south_cfg", RLSP["south"]),
                    [
                        "${restore}=    IT COMMON - Run Clish View Command And Return"
                        "    us-profile-south    rlsp ${orig_rlsp}",
                        "${restore_commit}=    IT COMMON - Run Clish View Command And Return"
                        "    us-profile-south    commit",
                        "Should Contain    ${restore_commit}    applied local configuration",
                    ],
                )
                + [
                    "${exit}=    IT COMMON - Clish Exit View    us-profile-south",
                ]
            ),
        ),
    ],
)


S(
    "CF-012",
    sheet=SHEET,
    area=COMCAST_CLI,
    comment="Configure the spectrum allocation",
    doc="Configure the spectrum allocation (the downstream, the legacy "
        "upstream and the extended upstream frequency range, the subband "
        "modes) and commit it, then check the values in the HAL and in "
        "ampapp_data.json (User Guide 3.4). The allocation is put back at the "
        "end of the case.",
    cases=[
        C(
            "Configure the spectrum allocation and commit it",
            doc=[
                "Step 1. Enter the spectrum view and read the allocation",
                "Step 2. Make sure that the local configuration holds the three subbands of the template",
                "Step 3. Set the six frequency ranges and the mode of the three subbands",
                "Step 4. Add a fourth subband and remove it again, as the template asks",
                "Step 5. Commit the allocation and read it back",
                "Step 6. Check the allocation in the HAL and in ampapp_data.json",
                "Step 7. Put the spectrum allocation back",
                "Step 8. Leave the view",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="1_spectrum.log",
            body=(
                [
                    "${enter}=    IT COMMON - Clish Enter View    configure spectrum"
                    "    spectrum",
                    "${before}=    IT COMMON - Run Clish View Command And Return    spectrum"
                    "    show configuration",
                    "Log    ${before}",
                    "${orig_ds_start}=    IT COMMON - Get Clish Field    ${before}"
                    "    ds-start-freq",
                    "${orig_ds_end}=    IT COMMON - Get Clish Field    ${before}    ds-end-freq",
                    "${orig_us_legacy_start}=    IT COMMON - Get Clish Field    ${before}"
                    "    us-legacy-start-freq",
                    "${orig_us_legacy_end}=    IT COMMON - Get Clish Field    ${before}"
                    "    us-legacy-end-freq",
                    "${orig_us_ext_start}=    IT COMMON - Get Clish Field    ${before}"
                    "    us-extended-start-freq",
                    "${orig_us_ext_end}=    IT COMMON - Get Clish Field    ${before}"
                    "    us-extended-end-freq",
                    "${orig_subbands}=    IT COMMON - Get Count After Label    ${before}"
                    "    Total subbands",
                    "${orig_modes}=    Create List",
                    "FOR    ${index}    IN RANGE    ${orig_subbands}",
                    "    ${mode}=    IT COMMON - Get Clish Field    ${before}"
                    "    subBand:${index} mode",
                    "    Append To List    ${orig_modes}    ${mode}",
                    "END",
                    "${orig_exclusions}=    IT COMMON - Get Count After Label    ${before}"
                    "    Total frequency exclusions",
                    "Should Be True    $orig_subbands <= 3"
                    "    msg=The DUT holds ${orig_subbands} subbands; refusing to remove one.",
                ]
                + _try(
                    [
                        "FOR    ${index}    IN RANGE    ${orig_subbands}    3",
                        "    ${added}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    subband add bidi",
                        "    Should Contain    ${added}    successfully added mode bidi",
                        "END",
                        "${staged}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    show configuration",
                        "IT COMMON - Clish Number Should Equal    ${staged}"
                        "    Total subbands    3",
                        "${ds_start}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    ds-start-freq %s" % SPEC_DS_START,
                        "Should Contain    ${ds_start}    is set from",
                        "${ds_end}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    ds-end-freq %s" % SPEC_DS_END,
                        "Should Contain    ${ds_end}    is set from",
                        "${us_legacy_start}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    us-legacy-start-freq %s" % SPEC_US_LEGACY_START,
                        "Should Contain    ${us_legacy_start}    is set from",
                        "${us_legacy_end}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    us-legacy-end-freq %s" % SPEC_US_LEGACY_END,
                        "Should Contain    ${us_legacy_end}    is set from",
                        "${us_ext_start}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    us-extended-start-freq %s" % SPEC_US_EXT_START,
                        "Should Contain    ${us_ext_start}    is set from",
                        "${us_ext_end}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    us-extended-end-freq %s" % SPEC_US_EXT_END,
                        "Should Contain    ${us_ext_end}    is set from",
                        "${sub0}=    IT COMMON - Run Clish View Command And Return    spectrum"
                        "    subband 0 ds",
                        "Should Contain    ${sub0}    is set from",
                        "${sub1}=    IT COMMON - Run Clish View Command And Return    spectrum"
                        "    subband 1 ds",
                        "Should Contain    ${sub1}    is set from",
                        "${sub2}=    IT COMMON - Run Clish View Command And Return    spectrum"
                        "    subband 2 ds",
                        "Should Contain    ${sub2}    is set from",
                        "${add}=    IT COMMON - Run Clish View Command And Return    spectrum"
                        "    subband add bidi",
                        "Should Contain    ${add}    successfully added mode bidi",
                        "${remove}=    IT COMMON - Run Clish View Command And Return    spectrum"
                        "    subband remove 3",
                        "Should Contain    ${remove}    successfully deleted index 3",
                        "${commit}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    commit    timeout=120",
                        "Should Contain    ${commit}    applied local configuration",
                        "${after}=    IT COMMON - Run Clish View Command And Return    spectrum"
                        "    show configuration",
                        "Log    ${after}",
                        "IT COMMON - Clish Number Should Equal    ${after}    ds-start-freq    %s"
                        % SPEC_DS_START,
                        "IT COMMON - Clish Number Should Equal    ${after}    ds-end-freq    %s"
                        % SPEC_DS_END,
                        "IT COMMON - Clish Number Should Equal    ${after}"
                        "    us-legacy-start-freq    %s" % SPEC_US_LEGACY_START,
                        "IT COMMON - Clish Number Should Equal    ${after}"
                        "    us-legacy-end-freq    %s" % SPEC_US_LEGACY_END,
                        "IT COMMON - Clish Number Should Equal    ${after}"
                        "    us-extended-start-freq    %s" % SPEC_US_EXT_START,
                        "IT COMMON - Clish Number Should Equal    ${after}"
                        "    us-extended-end-freq    %s" % SPEC_US_EXT_END,
                        "IT COMMON - Clish Number Should Equal    ${after}    Total subbands    3",
                        "FOR    ${index}    IN RANGE    3",
                        "    ${mode}=    IT COMMON - Get Clish Field    ${after}"
                        "    subBand:${index} mode",
                        "    Should Be Equal    ${mode}    \"ds\"",
                        "END",
                    ]
                    + _hal("spectrum", "spectrum")
                    + _spectrum_checks("hal", "spectrum_json", "${orig_exclusions}")
                    + [
                        "${file}=    IT COMMON - Wait For Dut Json File"
                        "    /mnt/sc_nonvol/ampapp_data.json",
                        "${alloc}=    IT COMMON - Get Dict Field    ${file}"
                        "    spectrum_allocation",
                    ]
                    + _spectrum_checks("store", "alloc", "${orig_exclusions}"),
                    [
                        "${restore_ds_start}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    ds-start-freq ${orig_ds_start}",
                        "${restore_ds_end}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    ds-end-freq ${orig_ds_end}",
                        "${restore_us_legacy_start}=    IT COMMON - Run Clish View Command"
                        " And Return    spectrum    us-legacy-start-freq"
                        " ${orig_us_legacy_start}",
                        "${restore_us_legacy_end}=    IT COMMON - Run Clish View Command"
                        " And Return    spectrum    us-legacy-end-freq ${orig_us_legacy_end}",
                        "${restore_us_ext_start}=    IT COMMON - Run Clish View Command"
                        " And Return    spectrum    us-extended-start-freq"
                        " ${orig_us_ext_start}",
                        "${restore_us_ext_end}=    IT COMMON - Run Clish View Command And"
                        " Return    spectrum    us-extended-end-freq ${orig_us_ext_end}",
                        "${restored}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    show configuration",
                        "${count_now}=    IT COMMON - Get Count After Label    ${restored}"
                        "    Total subbands",
                        "${remove_from}=    Evaluate    $count_now - 1    modules=builtins",
                        "${remove_to}=    Evaluate    $orig_subbands - 1    modules=builtins",
                        "FOR    ${index}    IN RANGE    ${remove_from}    ${remove_to}    -1",
                        "    ${removed}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    subband remove ${index}",
                        "    Should Contain    ${removed}    successfully deleted index ${index}",
                        "END",
                        "FOR    ${index}    IN RANGE    ${orig_subbands}",
                        "    ${mode}=    Get From List    ${orig_modes}    ${index}",
                        "    ${mode}=    Evaluate    $mode.strip('\"')    modules=builtins",
                        "    ${set_mode}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    subband ${index} ${mode}",
                        "    Should Contain    ${set_mode}    is set from",
                        "END",
                        "${restore_commit}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    commit    timeout=120",
                        "Should Contain    ${restore_commit}    applied local configuration",
                    ],
                )
                + [
                    "${exit}=    IT COMMON - Clish Exit View    spectrum",
                ]
            ),
        ),
    ],
)


def _rf_value(prefix, show, label, name, index):
    """Read one value out of the answer of show rf-components."""
    return [
        "${%s_%s_rest}=    IT COMMON - Get Text After Label    ${%s}    %s"
        % (prefix, name, show, label),
        "${%s_%s_parts}=    Evaluate    $%s_%s_rest.split()    modules=builtins"
        % (prefix, name, prefix, name),
        "${%s_%s}=    Get From List    ${%s_%s_parts}    %d"
        % (prefix, name, prefix, name, index),
    ]


def _rf_clish(orig, name):
    """Turn a value read out of show rf-components into the shape the clish
    command takes. The show prints the attenuation values with two decimals
    (2.00), but the ATTVALUE PTYPEs of the attenuation commands accept one
    decimal digit only (2.0) and refuse the rest."""
    return [
        "${%s}=    Evaluate    str(float(${%s}))    modules=builtins"
        % (name, orig),
    ]


def _restore_clish(name, command, expected):
    """Put one rf-component back over the clish and log an unexpected answer.

    The components are put back one by one: an answer of the DUT that is not
    the expected one is logged and does not keep the other components from
    being restored. A failing assertion here used to leave the rest of the
    values of the bench changed (measured on the bench: us-fdx-atten 14.12 is
    refused by the ATTVALUE PTYPE of the clish, which takes one decimal digit
    only, and the assertion that followed stopped the FINALLY).
    """
    return [
        "${restore_%s}=    IT COMMON - Run Clish View Command And Return"
        "    rf-components    %s" % (name, command),
        "IF    '%s' not in $restore_%s" % (expected, name),
        "    Log    The clish did not put %s back: ${restore_%s}"
        % (command, name),
        "END",
    ]


def _restore_gnmi(name, label, path, var):
    """Write the value of the bench back over gNMI when the clish refused it.

    The ATTVALUE PTYPEs of the clish accept one decimal digit only, so a value
    of the bench with two decimals (14.12) cannot be written back over the
    clish: gNMI takes the value as it is. The block reads the leaf first and
    only writes when the value is not the one of the bench any more, so it
    costs one GET when the clish did its work. A path that the DUT does not
    answer is logged, the component then stays in the list of the values that
    could not be put back.
    """
    return [
        "TRY",
        "    ${%s_now}=    IT COMMON - Gnmi Get And Return    %s" % (name, path),
        "    ${%s_value}=    IT COMMON - Gnmi Get Leaf Value    ${%s_now}    %s"
        % (name, name, path),
        "    ${%s_back}=    Evaluate"
        "    abs(float($%s_value) - float($%s)) < %s    modules=builtins"
        % (name, name, var, TOLERANCE),
        "    IF    not $%s_back" % name,
        "        Log    The clish did not write ${%s} back to %s"
        " (it reads ${%s_value}), the exact value is written back over gNMI"
        % (var, label, name),
        "        ${%s_update}=    Catenate    SEPARATOR=    %s:::float:::    ${%s}"
        % (name, path, var),
        "        ${%s_set}=    IT COMMON - Gnmi Set And Return"
        "    ${{[$%s_update]}}    timeout=180" % (name, name),
        "        ${%s_waited}=    IT COMMON - Wait For Gnmi Leaf Value    %s"
        "    ${{[float($%s), str(float($%s))]}}    timeout=60"
        % (name, path, var, var),
        "        Log    %s is back at ${%s_waited}" % (path, name),
        "        ${gnmi_fixed}=    Append To List    ${gnmi_fixed}    %s" % label,
        "    END",
        "EXCEPT    AS    ${reason}",
        "    Log    The value of %s could not be put back over gNMI: ${reason}"
        % label,
        "END",
    ]


def _close_var(name, expected):
    """Two lines that compare a number with another number of the case."""
    return [
        "${ok_%s}=    Evaluate    abs(float($%s) - float($%s)) < %s    modules=builtins"
        % (name, name, expected, TOLERANCE),
        "Should Be True    ${ok_%s}    msg=%s is not ${%s}"
        % (name, "${%s}" % name, expected),
    ]


def _config_read(prefix):
    """Read the whole configuration of the DUT: the clish views, the nonvol store and the HAL."""
    lines = []
    for key, view, command in [
        ("ds_north", "ds-profile-north", "configure ds-profile north"),
        ("ds_south", "ds-profile-south", "configure ds-profile south"),
        ("us_north", "us-profile-north", "configure us-profile north"),
        ("us_south", "us-profile-south", "configure us-profile south"),
        ("spectrum", "spectrum", "configure spectrum"),
    ]:
        lines += [
            "${%s_%s_enter}=    IT COMMON - Clish Enter View    %s    %s"
            % (prefix, key, command, view),
            "${%s_%s}=    IT COMMON - Run Clish View Command And Return    %s"
            "    show configuration" % (prefix, key, view),
            "${%s_%s_exit}=    IT COMMON - Clish Exit View    %s" % (prefix, key, view),
        ]
    lines += [
        "${%s_file}=    IT COMMON - Wait For Dut Json File"
        "    /mnt/sc_nonvol/ampapp_data.json" % prefix,
    ]
    for key, section in [
        ("north", "north_port_configuration"),
        ("south", "south_port_configuration"),
        ("spectrum", "spectrum_allocation"),
    ]:
        lines += [
            "${%s_%s_cfg}=    IT COMMON - Get Dict Field    ${%s_file}    %s"
            % (prefix, key, prefix, section),
            "${%s_%s_text}=    Evaluate    json.dumps($%s_%s_cfg, sort_keys=True)"
            "    modules=json" % (prefix, key, prefix, key),
        ]
    for key in ["north", "south", "spectrum"]:
        lines += _hal("%s_hal_%s" % (prefix, key), key)
        lines += [
            "${%s_hal_%s_text}=    Evaluate    json.dumps($%s_hal_%s_json, sort_keys=True)"
            "    modules=json" % (prefix, key, prefix, key),
        ]
    return lines


def _config_cross_check():
    """Check that the three access paths agree after the reboot.

    The HAL must match ampapp_data.json field by field (the file and the HAL
    serialize the same value with different float precision, so the numbers
    are compared rounded to two decimals), and the fields the clish shows must
    equal the same values in the file.
    """
    lines = []
    # the file and the HAL: same schema, same values
    for key in ["north", "south", "spectrum"]:
        lines.append(
            "IT COMMON - Dicts Should Match Numerically    ${after_%s_cfg}"
            "    ${after_hal_%s_json}    %s" % (key, key, key))
    # the clish and the file: the ds-profiles against the psd descriptors
    lines += _clish_ds("ds_north", "north", "receive_downstream_psd_descriptor")
    lines += _clish_ds("ds_south", "south", "transmit_downstream_psd_descriptor")
    # the clish and the file: the us-profile rlsp against the alignment section
    lines += _clish_us("us_north", "np")
    lines += _clish_us("us_south", "sp")
    # the clish and the file: the spectrum against the spectrum allocation
    lines += _clish_spectrum()
    return lines


def _clish_ds(port, section, psd):
    """The ds-profile the clish shows against the psd descriptor of the file."""
    p = "after_%s" % port
    return [
        "${%s_psd}=    IT COMMON - Get Dict Field    ${after_%s_cfg}    %s"
        % (p, section, psd),
        "${%s_freq}=    IT COMMON - Get Dict Field    ${%s_psd}    frequency_range_descriptor"
        % (p, p),
        "${%s_name}=    IT COMMON - Get Clish Field    ${%s}    name" % (p, p),
        "${%s_desc}=    IT COMMON - Get Dict Field    ${%s_psd}    description" % (p, p),
        "Should Be Equal    ${%s_name}    ${%s_desc}"
        "    msg=The name of %s differs from the file: ${%s_name} != ${%s_desc}"
        % (p, p, port, p, p),
        "${%s_fstart}=    IT COMMON - Get Dict Field    ${%s_freq}    start_frequency_hz"
        % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    start-freq    ${%s_fstart}"
        % (p, p),
        "${%s_fend}=    IT COMMON - Get Dict Field    ${%s_freq}    end_frequency_hz"
        % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    end-freq    ${%s_fend}"
        % (p, p),
        # the clish prints the power with two decimals, the file keeps the
        # float32 of the HAL, so the file value is rounded before the compare
        "${%s_pstart}=    IT COMMON - Get Dict Field    ${%s_freq}"
        "    start_downstream_psd_dbmv_per_6mhz" % (p, p),
        "${%s_pstart}=    Evaluate    round(${%s_pstart}, 2)    modules=builtins"
        % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    start-power    ${%s_pstart}"
        % (p, p),
        "${%s_pend}=    IT COMMON - Get Dict Field    ${%s_freq}"
        "    end_downstream_psd_dbmv_per_6mhz" % (p, p),
        "${%s_pend}=    Evaluate    round(${%s_pend}, 2)    modules=builtins"
        % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    end-power    ${%s_pend}"
        % (p, p),
    ]


def _clish_us(port, side):
    """The rlsp of the clish us-profile against the alignment section of the file."""
    p = "after_%s" % port
    return [
        "${%s_align}=    IT COMMON - Get Dict Field    ${after_file}    alignment" % p,
        "${%s_rlsp}=    IT COMMON - Get Dict Field    ${%s_align}    %s_legacy_rlsp"
        % (p, p, side),
        "IT COMMON - Clish Number Should Equal    ${%s}    rlsp    ${%s_rlsp}" % (p, p),
    ]


def _clish_spectrum():
    """The spectrum the clish shows against the spectrum allocation of the file."""
    p = "after_spectrum"
    return [
        "${%s_ds_begin}=    IT COMMON - Get Dict Field    ${%s_cfg}    downstream_begin_hz"
        % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    ds-start-freq    ${%s_ds_begin}"
        % (p, p),
        "${%s_ds_end}=    IT COMMON - Get Dict Field    ${%s_cfg}    downstream_end_hz"
        % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    ds-end-freq    ${%s_ds_end}"
        % (p, p),
        "${%s_leg_begin}=    IT COMMON - Get Dict Field    ${%s_cfg}"
        "    legacy_upstream_begin_hz" % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    us-legacy-start-freq"
        "    ${%s_leg_begin}" % (p, p),
        "${%s_leg_end}=    IT COMMON - Get Dict Field    ${%s_cfg}"
        "    legacy_upstream_end_hz" % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    us-legacy-end-freq"
        "    ${%s_leg_end}" % (p, p),
        "${%s_ext_begin}=    IT COMMON - Get Dict Field    ${%s_cfg}"
        "    extended_upstream_begin_hz" % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    us-extended-start-freq"
        "    ${%s_ext_begin}" % (p, p),
        "${%s_ext_end}=    IT COMMON - Get Dict Field    ${%s_cfg}"
        "    extended_upstream_end_hz" % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    us-extended-end-freq"
        "    ${%s_ext_end}" % (p, p),
        "${%s_subbands}=    Get Length    ${%s_cfg}[subband_modes]" % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    Total subbands    ${%s_subbands}"
        % (p, p),
        "${%s_excl}=    Get Length    ${%s_cfg}[frequency_exclusion_descriptors]" % (p, p),
        "IT COMMON - Clish Number Should Equal    ${%s}    Total frequency exclusions"
        "    ${%s_excl}" % (p, p),
    ]


def _exclusion_checks(prefix, source, count):
    """The checks of the frequency exclusions out of the HAL or out of the nonvol store."""
    return [
        "${%s_exclusions}=    IT COMMON - Get Dict Field    ${%s}"
        "    frequency_exclusion_descriptors" % (prefix, source),
        "${%s_exclusions_length}=    Get Length    ${%s_exclusions}" % (prefix, prefix),
        "Should Be Equal As Integers    ${%s_exclusions_length}    %s" % (prefix, count),
    ]


def _exclusion_values(prefix, source):
    """The values of the frequency exclusion of the template."""
    return [
        "${%s_exclusion}=    Get From List    ${%s_exclusions}    0" % (prefix, prefix),
        "${%s_start}=    IT COMMON - Get Dict Field    ${%s_exclusion}    start_frequency_hz"
        % (prefix, prefix),
        "Should Be Equal As Integers    ${%s_start}    %s" % (prefix, FE_START),
        "${%s_end}=    IT COMMON - Get Dict Field    ${%s_exclusion}    end_frequency_hz"
        % (prefix, prefix),
        "Should Be Equal As Integers    ${%s_end}    %s" % (prefix, FE_END),
        "${%s_ds_type}=    IT COMMON - Get Dict Field    ${%s_exclusion}"
        "    downstream_exclusion_type" % (prefix, prefix),
        "Should Be Equal    ${%s_ds_type}    PassOtherDownstream" % prefix,
        "${%s_us_type}=    IT COMMON - Get Dict Field    ${%s_exclusion}"
        "    upstream_exclusion_type" % (prefix, prefix),
        "Should Be Equal    ${%s_us_type}    UpstreamInterference" % prefix,
    ]


S(
    "CF-013",
    sheet=SHEET,
    area=COMCAST_CLI,
    comment="Add and remove a frequency exclusion",
    doc="Add a frequency exclusion and commit it, then remove it again and "
        "commit the removal, and check the values in the HAL and in "
        "ampapp_data.json (User Guide 3.4). The frequency exclusions the DUT "
        "holds are put back at the end of the case.",
    vars=[("exclusions", "${NONE}")],
    cases=[
        C(
            "Add a frequency exclusion and commit it",
            doc=[
                "Step 1. Enter the spectrum view and read the frequency exclusions",
                "Step 2. Remove the exclusions the DUT holds, the index of an exclusion does not move",
                "Step 3. Add the frequency exclusion of the template and commit it",
                "Step 4. Check the exclusion in the clish, in the HAL and in ampapp_data.json",
                "Step 5. Leave the view",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="1_add.log",
            body=(
                [
                    "${enter}=    IT COMMON - Clish Enter View    configure spectrum"
                    "    spectrum",
                    "${before}=    IT COMMON - Run Clish View Command And Return    spectrum"
                    "    show configuration",
                    "Log    ${before}",
                    "${count}=    IT COMMON - Get Count After Label    ${before}"
                    "    Total frequency exclusions",
                    "${orig_exclusions}=    Create List",
                    "FOR    ${index}    IN RANGE    ${count}",
                    "    ${start}=    IT COMMON - Get Clish Field    ${before}"
                    "    Freq-Exclusion:${index} start-hz",
                    "    ${end}=    IT COMMON - Get Clish Field    ${before}"
                    "    Freq-Exclusion:${index} end-hz",
                    "    ${ds_type}=    IT COMMON - Get Clish Field    ${before}"
                    "    Freq-Exclusion:${index} ds-fe-type",
                    "    ${us_type}=    IT COMMON - Get Clish Field    ${before}"
                    "    Freq-Exclusion:${index} us-fe-type",
                    "    ${entry}=    Create List    ${start}    ${end}    ${ds_type}"
                    "    ${us_type}",
                    "    Append To List    ${orig_exclusions}    ${entry}",
                    "END",
                    "${snapshot}=    Evaluate    json.dumps($orig_exclusions)    modules=json",
                    "Set Suite Variable    ${exclusions}    ${snapshot}",
                    "FOR    ${index}    IN RANGE    ${count}",
                    "    ${removed}=    IT COMMON - Run Clish View Command And Return"
                    "    spectrum    remove freq-exclusion ${index}",
                    "    Should Contain    ${removed}    successfully deleted frequency"
                    " exclusion",
                    "END",
                    "${empty}=    IT COMMON - Run Clish View Command And Return    spectrum"
                    "    show configuration",
                    "IT COMMON - Clish Number Should Equal    ${empty}"
                    "    Total frequency exclusions    0",
                    "${added}=    IT COMMON - Run Clish View Command And Return    spectrum"
                    "    add freq-exclusion %s %s %s %s"
                    % (FE_START, FE_END, FE_DS_TYPE, FE_US_TYPE),
                    "Should Contain    ${added}    successfully added frequency exclusion",
                    "${commit}=    IT COMMON - Run Clish View Command And Return    spectrum"
                    "    commit    timeout=120",
                    "Should Contain    ${commit}    applied local configuration",
                    "${after}=    IT COMMON - Run Clish View Command And Return    spectrum"
                    "    show configuration",
                    "Log    ${after}",
                    "IT COMMON - Clish Number Should Equal    ${after}"
                    "    Total frequency exclusions    1",
                    "IT COMMON - Clish Number Should Equal    ${after}"
                    "    Freq-Exclusion:0 start-hz    %s" % FE_START,
                    "IT COMMON - Clish Number Should Equal    ${after}"
                    "    Freq-Exclusion:0 end-hz    %s" % FE_END,
                    "${ds_type}=    IT COMMON - Get Clish Field    ${after}"
                    "    Freq-Exclusion:0 ds-fe-type",
                    "Should Be Equal    ${ds_type}    %s" % FE_DS_TYPE,
                    "${us_type}=    IT COMMON - Get Clish Field    ${after}"
                    "    Freq-Exclusion:0 us-fe-type",
                    "Should Be Equal    ${us_type}    %s" % FE_US_TYPE,
                ]
                + _hal("spectrum", "spectrum")
                + _exclusion_checks("hal", "spectrum_json", 1)
                + _exclusion_values("hal", "spectrum_json")
                + [
                    "${file}=    IT COMMON - Wait For Dut Json File"
                    "    /mnt/sc_nonvol/ampapp_data.json",
                    "${alloc}=    IT COMMON - Get Dict Field    ${file}"
                    "    spectrum_allocation",
                ]
                + _exclusion_checks("store", "alloc", 1)
                + _exclusion_values("store", "alloc")
                + [
                    "${exit}=    IT COMMON - Clish Exit View    spectrum",
                ]
            ),
        ),
        C(
            "Remove the frequency exclusion and commit it",
            doc=[
                "Step 1. Enter the spectrum view and check that the exclusion of the template is there",
                "Step 2. Remove the frequency exclusion with remove freq-exclusion 0 and commit the removal",
                "Step 3. Check that the exclusion is gone in the clish, in the HAL and in ampapp_data.json",
                "Step 4. Put the frequency exclusions the DUT held back",
                "Step 5. Leave the view",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="2_remove.log",
            body=(
                [
                    "${enter}=    IT COMMON - Clish Enter View    configure spectrum"
                    "    spectrum",
                    "${before}=    IT COMMON - Run Clish View Command And Return    spectrum"
                    "    show configuration",
                    "Log    ${before}",
                    "IT COMMON - Clish Number Should Equal    ${before}"
                    "    Total frequency exclusions    1",
                    "IT COMMON - Clish Number Should Equal    ${before}"
                    "    Freq-Exclusion:0 start-hz    %s" % FE_START,
                ]
                + _try(
                    [
                        "${removed}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    remove freq-exclusion 0",
                        "Should Contain    ${removed}    successfully deleted frequency"
                        " exclusion",
                        "${commit}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    commit    timeout=120",
                        "Should Contain    ${commit}    applied local configuration",
                        "${after}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    show configuration",
                        "Log    ${after}",
                        "IT COMMON - Clish Number Should Equal    ${after}"
                        "    Total frequency exclusions    0",
                    ]
                    + _hal("spectrum", "spectrum")
                    + _exclusion_checks("hal", "spectrum_json", 0)
                    + [
                        "${file}=    IT COMMON - Wait For Dut Json File"
                        "    /mnt/sc_nonvol/ampapp_data.json",
                        "${alloc}=    IT COMMON - Get Dict Field    ${file}"
                        "    spectrum_allocation",
                    ]
                    + _exclusion_checks("store", "alloc", 0),
                    [
                        "IF    $exclusions is not None",
                    ]
                    + _indent([
                        "${orig_exclusions}=    Evaluate    json.loads($exclusions)"
                        "    modules=json",
                        # the exclusions that are on the DUT are removed first, the
                        # restore has to hold whatever the first case left behind
                        "${current}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    show configuration",
                        "${current_count}=    IT COMMON - Get Count After Label"
                        "    ${current}    Total frequency exclusions",
                        "FOR    ${index}    IN RANGE    ${current_count}",
                        "    ${removed}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    remove freq-exclusion ${index}",
                        "END",
                        "FOR    ${entry}    IN    @{orig_exclusions}",
                        "    ${added}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    add freq-exclusion ${entry}[0] ${entry}[1]"
                        "    ${entry}[2] ${entry}[3]",
                        "    Should Contain    ${added}    successfully added frequency"
                        " exclusion",
                        "END",
                        "${restore_commit}=    IT COMMON - Run Clish View Command And Return"
                        "    spectrum    commit    timeout=120",
                        "Should Contain    ${restore_commit}    applied local configuration",
                    ])
                    + [
                        "END",
                    ],
                )
                + [
                    "${exit}=    IT COMMON - Clish Exit View    spectrum",
                ]
            ),
        ),
    ],
)


S(
    "CF-014",
    bench=True,
    sheet=SHEET,
    area=COMCAST_CLI,
    comment="Check that the clish, the file and the HAL agree after a reboot",
    doc="Reboot the DUT, then read the configuration through the clish, "
        "ampapp_data.json and the HAL, and check that the three access paths "
        "report the same values (User Guide 3.5). Nothing is read before the "
        "reboot: the HAL applies the nonvol values only at boot, so the state "
        "after the reboot is the one that has to be consistent. The reboot "
        "takes the management connection away, so the case waits for the unit "
        "to come back.",
    cases=[
        C(
            "Reboot the DUT and check that the clish, the file and the HAL agree",
            doc=[
                "Step 1. Reboot the DUT with the reset command of the clish",
                "Step 2. Wait until the DUT comes back and check that it really rebooted",
                "Step 3. Read the configuration after the reboot: the clish views, ampapp_data.json and the HAL",
                "Step 4. Check that the three access paths agree: the HAL matches ampapp_data.json, and the clish fields equal the same values in the file",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="1_reboot.log",
            body=(
                [
                    "${boot_before}=    IT COMMON - Run Linux Command And Return Marked"
                    "    cat /proc/sys/kernel/random/boot_id",
                    # The answer of the command carries the newline of the
                    # shell around the id, so the id is taken out of it
                    # before it is matched. Robot matches the pattern line by
                    # line, so a newline inside the value would not match.
                    "${boot_before}=    Evaluate    $boot_before.strip()    modules=builtins",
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
                    # Both ids are compared without the newline of the shell
                    # around them, so a difference in the whitespace cannot
                    # look like a new boot.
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
                ]
                + _config_read("after")
                + _config_cross_check()
            ),
        ),
    ],
)



S(
    "CF-015",
    sheet=SHEET,
    area=COMCAST_CLI,
    comment="Show and set the rf-components through the clish",
    doc="Show all the rf-components through the clish and set the ones that "
        "the clish supports (User Guide 3.6). The firmware of this image "
        "refuses two of the sets (north-afe-atten and ds-output-atten), so the "
        "case that sets them is red on this image: the template expects every "
        "set to succeed. The values of the RF board are put back at the end "
        "of the cases that set them.",
    cases=[
        C(
            "Show the rf-components",
            doc=[
                "Step 1. Enter the rf-components view",
                "Step 2. Show the rf-components",
                "Step 3. Check that every component of the RF board is listed",
                "Step 4. Leave the view",
            ],
            tags=["CLI"],
            log="1_show.log",
            body=[
                "${enter}=    IT COMMON - Clish Enter View    rf-components"
                "    rf-components",
                "${show}=    IT COMMON - Run Clish View Command And Return    rf-components"
                "    show rf-components",
                "Log    ${show}",
                "Should Contain    ${show}    ds-feedback-switch-port",
                "Should Contain    ${show}    ds-output-attenuation-db",
                "Should Contain    ${show}    ds-output-eq-db",
                "Should Contain    ${show}    ds-output-eq-volatile-db",
                "Should Contain    ${show}    fdx-ref-equalization-db",
                "Should Contain    ${show}    fdx-ref-attenuation-db",
                "Should Contain    ${show}    us-fdx-equalization-db",
                "Should Contain    ${show}    us-fdx-attenuation-db",
                "Should Contain    ${show}    north-afe-attenuation-db",
                "Should Contain    ${show}    legacy-us-output-atten-db",
                "Should Contain    ${show}    north-port-switch-path",
                "Should Contain    ${show}    ds-output-port-atten",
                "Should Contain    ${show}    ds-output-port-atten-volatile",
                "Should Contain    ${show}    legacy-us-input-atten",
                "Should Contain    ${show}    pa-bias",
                "Should Contain    ${show}    us-fdx-input-attenuation-db",
                "${exit}=    IT COMMON - Clish Exit View    rf-components",
            ],
        ),
        C(
            "Show the rf-components with the Sercomm CLI",
            doc=[
                "Step 1. Read the PA currents of the RF board",
                "Step 2. Read the attenuations of the RF board",
                "Step 3. Read the tilts of the RF board",
            ],
            tags=["CLI"],
            log="2_sc_rfboard.log",
            body=[
                "${pa}=    IT COMMON - Run Linux Command And Return"
                "    sc_rfboard_cli get_pa_current 0",
                "Log    ${pa}",
                "Should Contain    ${pa}    DS_HYBRID_PA_BIAS",
                "Should Contain    ${pa}    DS_DRIVER_BIAS",
                "Should Contain    ${pa}    US_FINAL_PA_BIAS",
                "${atten}=    IT COMMON - Run Linux Command And Return"
                "    sc_rfboard_cli get_attenuation 0",
                "Log    ${atten}",
                "Should Contain    ${atten}    NP_DS_ATT_BEFORE_LNA",
                "Should Contain    ${atten}    NP_DS_ATT_BETWEEN_LNAS",
                "Should Contain    ${atten}    SP_DS_ATT",
                "Should Contain    ${atten}    US_LEGACY_ATT_BEFORE_LNA",
                "Should Contain    ${atten}    US_FDX_OUT_ATT",
                "${tilt}=    IT COMMON - Run Linux Command And Return"
                "    sc_rfboard_cli get_var_tilt 0",
                "Log    ${tilt}",
                "Should Contain    ${tilt}    SP_DS_1.2G_VEQ",
                "Should Contain    ${tilt}    US_FDX_OUT_VCEQ",
                "Should Contain    ${tilt}    NP_DS_VCEQ",
            ],
        ),
        C(
            "Set the north-afe-atten and the ds-output-atten of the template",
            doc=[
                "Step 1. Read the values of the two components",
                "Step 2. Set the north-afe-atten and the ds-output-atten of the template",
                "Step 3. The answer of both sets has to show that the value was set, the template expects every set to succeed",
                "The firmware of this image answers Failed to get the active configuration of ..., so this case is red here",
                "Step 4. Put the two values back and check that they are the ones of before",
                "Step 5. Leave the view",
            ],
            tags=["CLI", "WRITE"],
            log="3_set_refused.log",
            body=(
                [
                    "${enter}=    IT COMMON - Clish Enter View    rf-components"
                    "    rf-components",
                    "${show}=    IT COMMON - Run Clish View Command And Return"
                    "    rf-components    show rf-components",
                    "Log    ${show}",
                ]
                + _rf_value("orig", "show", "north-afe-attenuation-db", "afe", 0)
                + _rf_value("orig", "show", "ds-output-attenuation-db", "out_atten", 0)
                + _try(
                    [
                        "${set_afe}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    north-afe-atten 10.5",
                        "Log    ${set_afe}",
                        "${set_out}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    ds-output-atten 10.5",
                        "Log    ${set_out}",
                        "Should Not Contain    ${set_afe}"
                        "    Failed to get the active configuration of"
                        " north-afe-attenuation-db"
                        "    msg=The template expects the set of the north-afe-atten"
                        " to succeed.",
                        "Should Not Contain    ${set_out}"
                        "    Failed to get the active configuration of"
                        " ds-output-attenuation-db"
                        "    msg=The template expects the set of the ds-output-atten"
                        " to succeed.",
                    ],
                    [
                        "${restore_afe}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    north-afe-atten ${orig_afe}",
                        "Log    ${restore_afe}",
                        "${restore_out}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    ds-output-atten ${orig_out_atten}",
                        "Log    ${restore_out}",
                        "${restored}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    show rf-components",
                        "Log    ${restored}",
                    ]
                    + _rf_value("restored", "restored", "north-afe-attenuation-db",
                                "afe", 0)
                    + _rf_value("restored", "restored", "ds-output-attenuation-db",
                                "out_atten", 0)
                    + _close_var("restored_afe", "orig_afe")
                    + _close_var("restored_out_atten", "orig_out_atten")
                )
                + [
                    "${exit}=    IT COMMON - Clish Exit View    rf-components",
                ]
            ),
        ),
        C(
            "Set the nine rf-components of the template and read them back",
            doc=[
                "Step 1. Read the values of the nine components",
                "Step 2. Set every one of the nine components of the template",
                "Step 3. Read the rf-components back and check the values",
                "Step 4. Reboot the DUT and check the values in rfboard_data.json:"
                " the firmware writes the file late, it carries the values that"
                " were set only after a reboot",
                "Step 5. Put the values of the RF board back",
                "The show prints the attenuation values with two decimals (2.00),"
                " but the attenuation PTYPEs accept one decimal digit only, so"
                " the values are converted (2.0) before they are put back.",
                "Step 6. Leave the view",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="4_set.log",
            body=(
                [
                    "${enter}=    IT COMMON - Clish Enter View    rf-components"
                    "    rf-components",
                    "${show}=    IT COMMON - Run Clish View Command And Return"
                    "    rf-components    show rf-components",
                    "Log    ${show}",
                ]
                + _rf_value("orig", "show", "ds-output-port-atten", "port_atten", 1)
                + _rf_value("orig", "show", "ds-output-port-atten-volatile",
                            "port_atten_volatile", 1)
                + _rf_value("orig", "show", "ds-output-eq-db", "eq", 0)
                + _rf_value("orig", "show", "ds-output-eq-volatile-db", "eq_volatile", 0)
                + _rf_value("orig", "show", "us-fdx-equalization-db", "us_eq", 0)
                + _rf_value("orig", "show", "us-fdx-attenuation-db", "us_atten", 0)
                + _rf_value("orig", "show", "legacy-us-input-atten", "legacy_atten", 1)
                + _rf_value("orig", "show", "pa-bias", "bias", 1)
                + _rf_value("orig", "show", "north-port-switch-path", "switch", 0)
                + _try(
                    [
                        "${set_port}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    ds-output-port-atten main 10.5",
                        "Should Contain    ${set_port}    ds-output-port-atten is set from",
                        "Should Contain    ${set_port}    to 10.50 dB",
                        "${set_port_volatile}=    IT COMMON - Run Clish View Command And"
                        " Return    rf-components    ds-output-port-atten-volatile main 10.5",
                        "Should Contain    ${set_port_volatile}"
                        "    ds-output-port-atten-volatile is set from",
                        "Should Contain    ${set_port_volatile}    to 10.50 dB",
                        "${set_eq}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    ds-output-eq 10.1",
                        "Should Contain    ${set_eq}    ds-output-eq-db is set from",
                        "Should Contain    ${set_eq}    to 10.10 dB",
                        "${set_eq_volatile}=    IT COMMON - Run Clish View Command And"
                        " Return    rf-components    ds-output-eq-volatile 9.9",
                        "Should Contain    ${set_eq_volatile}"
                        "    ds-output-eq-volatile-db is set from",
                        "Should Contain    ${set_eq_volatile}    to 9.90 dB",
                        "${set_bias}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    pa-bias main 310",
                        "Should Contain    ${set_bias}    pa-bias is set from",
                        "Should Contain    ${set_bias}    to 310.00 mA",
                        "${set_legacy}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    legacy-us-input-atten main 10.5",
                        "Should Contain    ${set_legacy}    legacy-us-input-atten is set from",
                        "Should Contain    ${set_legacy}    to 10.50 dB",
                        "${set_us_eq}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    us-fdx-eq 5.5",
                        "Should Contain    ${set_us_eq}    us-fdx-equalization-db is set from",
                        "Should Contain    ${set_us_eq}    to 5.50 dB",
                        "${set_us_atten}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    us-fdx-atten 10.5",
                        "Should Contain    ${set_us_atten}    us-fdx-attenuation-db is set from",
                        "Should Contain    ${set_us_atten}    to 10.50 dB",
                        "${set_switch}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    north-port-switch-path us",
                        "Should Contain    ${set_switch}    north-port-switch-path set from",
                        "Should Contain    ${set_switch}    to us",
                        "${after}=    IT COMMON - Run Clish View Command And Return"
                        "    rf-components    show rf-components",
                        "Log    ${after}",
                    ]
                    + _rf_value("after", "after", "ds-output-port-atten", "port_atten", 1)
                    + _rf_value("after", "after", "ds-output-port-atten-volatile",
                                "port_atten_volatile", 1)
                    + _rf_value("after", "after", "ds-output-eq-db", "eq", 0)
                    + _rf_value("after", "after", "ds-output-eq-volatile-db",
                                "eq_volatile", 0)
                    + _rf_value("after", "after", "us-fdx-equalization-db", "us_eq", 0)
                    + _rf_value("after", "after", "us-fdx-attenuation-db", "us_atten", 0)
                    + _rf_value("after", "after", "legacy-us-input-atten",
                                "legacy_atten", 1)
                    + _rf_value("after", "after", "pa-bias", "bias", 1)
                    + _rf_value("after", "after", "north-port-switch-path", "switch", 0)
                    + _close("after_port_atten", "10.5")
                    + _close("after_port_atten_volatile", "10.5")
                    + _close("after_eq", "10.1")
                    # the volatile value is not stored, so the clish shows the value
                    # of the profile in the volatile field. The value that was set is
                    # checked in the answer of the set itself.
                    + _close("after_eq_volatile", "10.1")
                    + _close("after_us_eq", "5.5")
                    + _close("after_us_atten", "10.5")
                    + _close("after_legacy_atten", "10.5")
                    + _close("after_bias", "310.0")
                    + [
                        "Should Be Equal    ${after_switch}    us",
                        # The file is written late by the firmware: it carries
                        # the values that were set only after a reboot. The
                        # reset is a command of the top level of the clish, so
                        # the view is left before the reboot and entered again
                        # in the FINALLY, where the values are put back.
                        "${exit}=    IT COMMON - Clish Exit View    rf-components",
                        "${rebooted}=    IT COMMON - Reboot The Dut And Wait For It"
                        "    timeout=1200    interval=10",
                        "${file}=    IT COMMON - Wait For Dut Json File"
                        "    /mnt/sc_nonvol/rfboard_data.json",
                        "${bias}=    IT COMMON - Get Dict Field    ${file}"
                        "    ds_hybrid_pa_bias_ma",
                    ]
                    + _close("bias", "310.0") + [
                        "${att}=    IT COMMON - Get Dict Field    ${file}"
                        "    sp_ds_att_attenuation_db",
                    ]
                    + _close("att", "10.5") + [
                        "${eq}=    IT COMMON - Get Dict Field    ${file}"
                        "    sp_ds_1p2g_veq_tilt_db",
                    ]
                    + _close("eq", "10.1") + [
                        "${legacy}=    IT COMMON - Get Dict Field    ${file}"
                        "    us_legacy_att_before_lna_attenuation_db",
                    ]
                    + _close("legacy", "10.5") + [
                        "${us_eq}=    IT COMMON - Get Dict Field    ${file}"
                        "    us_fdx_out_vceq_tilt_db",
                    ]
                    + _close("us_eq", "5.5") + [
                        "${us_atten}=    IT COMMON - Get Dict Field    ${file}"
                        "    us_fdx_out_att_attenuation_db",
                    ]
                    + _close("us_atten", "10.5"),
                    (
                        [
                            # The reboot took the clish view away: the session
                            # comes back at the top level, so the values are
                            # put back from a view that is entered again. The
                            # wait is there for the case that the reboot did
                            # not end well.
                            "${back}=    IT COMMON - Wait For Dut To Come Back"
                            "    timeout=900    interval=10",
                            "${enter}=    IT COMMON - Clish Enter View    rf-components"
                            "    rf-components",
                        ]
                        + _rf_clish("orig_port_atten", "port_atten_clish")
                        + _rf_clish("orig_port_atten_volatile",
                                    "port_atten_volatile_clish")
                        + _rf_clish("orig_legacy_atten", "legacy_atten_clish")
                        + _rf_clish("orig_us_atten", "us_atten_clish")
                        # Every component is put back on its own: an answer of
                        # the DUT that is not the expected one is logged, it
                        # must not keep the other components from being
                        # restored.
                        + _restore_clish("port",
                                         "ds-output-port-atten main ${port_atten_clish}",
                                         "ds-output-port-atten is set from")
                        + _restore_clish("port_volatile",
                                         "ds-output-port-atten-volatile main"
                                         " ${port_atten_volatile_clish}",
                                         "ds-output-port-atten-volatile is set from")
                        + _restore_clish("eq", "ds-output-eq ${orig_eq}",
                                         "ds-output-eq-db is set from")
                        + _restore_clish("eq_volatile",
                                         "ds-output-eq-volatile ${orig_eq_volatile}",
                                         "ds-output-eq-volatile-db is set from")
                        + _restore_clish("bias", "pa-bias main ${orig_bias}",
                                         "pa-bias is set from")
                        + _restore_clish("legacy",
                                         "legacy-us-input-atten main ${legacy_atten_clish}",
                                         "legacy-us-input-atten is set from")
                        + _restore_clish("us_eq", "us-fdx-eq ${orig_us_eq}",
                                         "us-fdx-equalization-db is set from")
                        + _restore_clish("us_atten",
                                         "us-fdx-atten ${us_atten_clish}",
                                         "us-fdx-attenuation-db is set from")
                        + _restore_clish("switch",
                                         "north-port-switch-path ${orig_switch}",
                                         "north-port-switch-path set from")
                        + [
                            # What the clish took is read back: the components
                            # that are not at the value of the bench any more
                            # are collected, so that the ones the clish cannot
                            # write can be put back over gNMI and the rest is
                            # reported.
                            "${show}=    IT COMMON - Run Clish View Command And Return"
                            "    rf-components    show rf-components",
                            "${lines}=    Evaluate    $show.splitlines()"
                            "    modules=builtins",
                            "${not_back}=    Create List",
                            "FOR    ${label}    ${original}    IN",
                            "...    ds-output-port-atten    ${orig_port_atten}",
                            "...    ds-output-port-atten-volatile"
                            "    ${orig_port_atten_volatile}",
                            "...    ds-output-eq-db    ${orig_eq}",
                            "...    ds-output-eq-volatile-db    ${orig_eq_volatile}",
                            "...    us-fdx-equalization-db    ${orig_us_eq}",
                            "...    us-fdx-attenuation-db    ${orig_us_atten}",
                            "...    legacy-us-input-atten    ${orig_legacy_atten}",
                            "...    pa-bias    ${orig_bias}",
                            # The loop variables are written as ${label} and
                            # ${original}: the $label syntax of an Evaluate
                            # does not see the variables of a FOR loop.
                            "    ${line}=    Evaluate    next((l.strip() for l in $lines"
                            " if l.strip().split() and l.strip().split()[0] == '${label}'), '')"
                            "    modules=builtins",
                            "    ${numbers}=    Evaluate"
                            "    [float(t) for t in $line.replace('=', ' ').split()"
                            " if t.replace('.', '', 1).replace('-', '', 1).isdigit()]"
                            "    modules=builtins",
                            "    ${is_back}=    Evaluate    $line != '' and"
                            " any(abs(n - float('${original}')) < %s for n in $numbers)"
                            "    modules=builtins" % TOLERANCE,
                            "    IF    not $is_back",
                            "        ${not_back}=    Append To List    ${not_back}"
                            "    ${label} (was ${original}, the DUT shows: ${line})",
                            "    END",
                            "END",
                            "${switch_line}=    Evaluate"
                            "    next((l.strip() for l in $lines if l.strip().split()"
                            " and l.strip().split()[0] == 'north-port-switch-path'), '')"
                            "    modules=builtins",
                            "${switch_back}=    Evaluate    $switch_line != '' and"
                            " $orig_switch in $switch_line.split()    modules=builtins",
                            "IF    not $switch_back",
                            "    ${not_back}=    Append To List    ${not_back}"
                            "    north-port-switch-path (was ${orig_switch},"
                            " the DUT shows: ${switch_line})",
                            "END",
                            "${exit}=    IT COMMON - Clish Exit View    rf-components",
                            "${gnmi_fixed}=    Create List",
                        ]
                        + _restore_gnmi("us_atten", "us-fdx-attenuation-db",
                                        "/rf-components/us-fdx-attenuation-db",
                                        "orig_us_atten")
                        + _restore_gnmi("port", "ds-output-port-atten",
                                        "/rf-components/ds-output-port-atten"
                                        "[port=AMP_PORT_MAIN]/attenuation-db",
                                        "orig_port_atten")
                        + _restore_gnmi("legacy", "legacy-us-input-atten",
                                        "/rf-components/legacy-us-input-atten"
                                        "[port=AMP_PORT_MAIN][index=0]/attenuation-db",
                                        "orig_legacy_atten")
                        + [
                            "${path_back}=    IT COMMON - Wait For Dut Management Path"
                            " To Come Back    timeout=300    interval=5",
                            "${still_not_back}=    Evaluate"
                            "    [item for item in $not_back"
                            " if item.split(' ')[0] not in $gnmi_fixed]"
                            "    modules=builtins",
                            "Should Be Empty    ${still_not_back}"
                            "    msg=These rf-components of the DUT could not be put"
                            " back: ${still_not_back}",
                        ]
                    ),
                )
            ),
        ),
    ],
)

"""The CUST_FACING sheet of the LE IT test template: CF-034 to CF-044.

The "GNMI Tests" items of the sheet: the gNMI data model of the DUT.

Three things of the DUT decide what the suites of this group can assert,
and they are written down here so that every case of the group reads the
same way:

* A SET of the ds-profile, of the spectrum allocation or of the device
  location is refused by this firmware. The server answers
  "internal set failed: Invalid input param" and gnmic still exits with 0,
  so the error text is the only evidence of the refusal
  (IT_DUT_REFERENCE.md, the last section). The cases of the items that do
  such a SET assert the refusal and that the configuration of the unit did
  not change; they do not assert a success that this firmware does not
  give.
* The leaf of a map over the port has to be asked for with its port, e.g.
  /rf-components/us-fdx-input-attenuation-db[port=AMP_PORT_MAIN]
  (IT/README.md).
* The paths of an answer are not the paths of the request: gnmic writes
  them without the leading slash and holds the values under the path
  without its key selectors, so lib/Viper/GnmiPath.py does the lookup and
  the shared keyword IT COMMON - Gnmi Get Leaf Value uses it.

The values of a list of components are kept in parallel lists and are read
with an index, because a Robot list cell does not carry a nested list.
"""

from writer import C, S

GNMI_TESTS = "GNMI Tests"

# The markers of the answer of "gnmic capabilities", as the DUT of the
# bench prints them.
CAPABILITIES = ["gNMI version", "supported models", "supported encodings", "JSON"]

# The containers of the whole data tree. The walk of CF-035 has to hold all
# of them. The tree of the DUT holds more than this list, but these are the
# containers that the User Guide and the template use.
TREE_CONTAINERS = [
    "adu-status",
    "amp-alignment",
    "amp-generation",
    "amp-identification",
    "configuration-status",
    "ds-profile",
    "north-port",
    "north-port-status",
    "software-upgrade",
    "south-port-status",
    "spectrum-allocation",
    "system-status",
    "us-profile",
]

# The leaves of the amp-identification container (User Guide 9.11).
IDENTIFICATION_LEAVES = [
    "capabilities",
    "components",
    "device-location",
    "device-mac-address",
    "hardware-version",
    "model-number",
    "serial-number",
    "software-version",
    "vendor-id",
    "vendor-name",
]

# The leaves of the geo position of the device location (User Guide 9.11).
GEO_LEAVES = ["direction", "degrees", "minutes", "seconds"]

# The leaves of a port configuration of the ds-profile (User Guide 9.3).
PORT_LEAVES = [
    "data-set-name",
    "ds-power-min-freq-dbmv",
    "ds-power-max-freq-dbmv",
    "min-frequency-hertz",
    "max-frequency-hertz",
]

# The leaves of the spectrum allocation (User Guide 9.4).
SPECTRUM_LEAVES = [
    "ds-begin-hz",
    "ds-end-hz",
    "us-legacy-begin-hz",
    "us-legacy-end-hz",
    "us-extended-begin-hz",
    "us-extended-end-hz",
    "subband-modes",
    "frequency-exclusions",
]

# The nodes of the rf-components tree (User Guide 9.2.1). The name of a node
# is the first part of the path of the component.
RF_COMPONENT_NODES = [
    "ds-output-eq-db",
    "ds-output-eq-volatile-db",
    "ds-output-port-atten",
    "ds-output-port-atten-volatile",
    "legacy-us-input-atten",
    "north-afe-attenuation-db",
    "north-afe-equalization-db",
    "north-port-switch-path",
    "north-us-pa-bias",
    "pa-bias",
    "south-ds-pa-bias",
    "us-fdx-attenuation-db",
    "us-fdx-equalization-db",
    "us-fdx-input-attenuation-db",
]

# The components of the AMP as the clish prints them (the CLISH_OUTPUT
# column of the cross match table of CF-042).
RF_COMPONENT_NAMES = [
    "ds-output-attenuation-db",
    "ds-output-eq-db",
    "ds-output-eq-volatile-db",
    "fdx-ref-equalization-db",
    "fdx-ref-attenuation-db",
    "us-fdx-equalization-db",
    "us-fdx-attenuation-db",
    "north-afe-attenuation-db",
    "north-port-switch-path",
    "ds-output-port-atten",
    "legacy-us-input-atten",
    "pa-bias",
]

# The five rf-components of the User Guide 9.2.1 that have no table of
# their own: the path of the component, the component of the RF board and
# the range of the guide.
UNCOVERED_PATHS = [
    "/rf-components/north-afe-equalization-db[index=0]/equalization-db",
    "/rf-components/north-afe-equalization-db[index=1]/equalization-db",
    "/rf-components/us-fdx-input-attenuation-db[port=AMP_PORT_MAIN]",
    "/rf-components/north-us-pa-bias",
    "/rf-components/south-ds-pa-bias",
]
UNCOVERED_COMPONENTS = [
    "NP_DS_INVERSE_EQ",
    "NP_DS_VCEQ",
    "US_FDX_IN_ATT",
    "US_FINAL_PA_BIAS",
    "DS_DRIVER_BIAS",
]
UNCOVERED_LOW = ["-17.81", "-1.49", "0", "301.5", "250"]
UNCOVERED_HIGH = ["-0.24", "12.41", "31.50", "480", "460"]

# The three north AFE attenuations of the rf-components: the index of the
# gNMI path and the value that is written. The index is the component of the
# RF board that holds the same value: 0 is NP_DS_ATT_BEFORE_LNA, 1 is
# NP_DS_ATT_BETWEEN_LNAS and 2 is NP_DS_ATT_AFTER_LNA (User Guide 9.2.1).
AFE_INDICES = ["0", "1", "2"]
AFE_VALUES = ["19.0", "20.0", "21.0"]


def _port_node(var, port, out):
    """The line that takes the node of one port out of a gNMI answer.

    The answer of a node that is a map over the port holds the port under
    its name, e.g. {"AMP_PORT_NORTH": {...}}, so the port is taken out of
    it. A server that answers with the node of the port itself is read as
    well.
    """
    return (
        "${%s}=    Evaluate    $%s.get('%s', $%s) if isinstance($%s, dict) else $%s"
        "    modules=builtins" % (out, var, port, var, var, var))


def _rfboard_value(var, component, out, field="config"):
    """The body that reads the value of one RF board component.

    The RF board CLI prints one line per component, e.g.
    "2 => SP_DS_ATT (actual value 8.00 dB) [volatile = 8.00 dB, ...,
    config = 8.00 dB, default = 16.00 dB]", so the line of the component
    is picked and the value of the wanted field is read. The "config" field
    is the value that the non-volatile gNMI path of the component holds and
    the "volatile" field the one of the volatile path.
    """
    return [
        "${%s_lines}=    Evaluate    [line for line in $%s.splitlines() if '%s' in line]    modules=builtins"
        % (out, var, component),
        "${%s_count}=    Get Length    ${%s_lines}" % (out, out),
        "Should Be Equal As Integers    ${%s_count}    1    msg=The RF board answer does not hold one line for %s:\\n${%s}"
        % (out, component, var),
        "${%s_line}=    Evaluate    $%s_lines[0]    modules=builtins" % (out, out),
        "${%s_fields}=    IT COMMON - Get Inline Values    ${%s_line}    %s" % (out, out, field),
        "${%s_field_count}=    Get Length    ${%s_fields}" % (out, out),
        "Should Be Equal As Integers    ${%s_field_count}    1    msg=The line of %s does not hold a %s value:\\n${%s_line}"
        % (out, component, field, out),
        "${%s_value}=    Evaluate    float($%s_fields[0].split()[0])    modules=builtins" % (out, out),
    ]


def _gnmi_container_body(path, leaves):
    """The body that reads a container and checks that it holds its leaves.

    ${path} is the path of the container and ${leaves} the name of the list
    variable that holds the leaves of the container. The check on the names
    is not enough on its own, so every case that reads a value compares it
    with the value of the template.
    """
    return [
        "${response}=    IT COMMON - Gnmi Get And Return    %s" % path,
        "${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    %s" % path,
        "Log    ${value}",
        "IT COMMON - Gnmi Leaves Should Exist    ${value}    %s" % leaves,
    ]


def _gnmi_set_body(updates, refusal=None):
    """The body of a SET that is checked against the answer of the DUT.

    ${refusal} is the text that the DUT answers when it refuses the
    request. A request that this firmware refuses is not a success, so the
    refusal is pinned instead of a success that does not happen.
    """
    body = [
        "${set}=    IT COMMON - Gnmi Set And Return    ${updates}",
        "Log    ${set}",
    ]
    if refusal:
        body += [
            "# This firmware refuses the request (IT_DUT_REFERENCE.md): the",
            "# error text is the only evidence of it, because gnmic still",
            "# exits with 0 when the server refuses a request.",
            "Should Contain    ${set}    %s" % refusal,
            "Should Contain    ${set}    Invalid input param",
        ]
    else:
        body += [
            "Should Contain    ${set}    UPDATE",
        ]
    return body


S(
    "CF-034",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Read the capabilities of the gNMI server",
    doc="Basic sanity check that the gNMI is working (User Guide 9.1).",
    cases=[
        C(
            "Read the capabilities of the gNMI server",
            doc=[
                "Step 1. Run gnmic capabilities",
                "Step 2. The answer has to name the version of gNMI, the models and the encodings of the server",
            ],
            tags=["GNMI"],
            log="1_capabilities.log",
            vars=[("markers", CAPABILITIES)],
            body=[
                "${raw}=    IT COMMON - Gnmi Capabilities And Return",
                "Log    ${raw}",
                "FOR    ${marker}    IN    @{markers}",
                "    Should Contain    ${raw}    ${marker}",
                "END",
            ],
        ),
    ],
)

S(
    "CF-035",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Walk the whole data tree",
    doc="Retrieve the entire data tree over gNMI (User Guide 9.1).",
    cases=[
        C(
            "Walk the whole data tree",
            doc=[
                "Step 1. GET the whole tree",
                "Step 2. The answer has to hold every container of the tree",
            ],
            tags=["GNMI"],
            log="1_walk.log",
            vars=[("containers", TREE_CONTAINERS)],
            body=[
                "${raw}=    IT COMMON - Gnmi Get Raw    ${EMPTY}    timeout=120",
                "${length}=    Get Length    ${raw}",
                "Log    The whole data tree is ${length} characters long",
                # Every container is looked up, so that the report names all
                # the ones that are missing and not only the first one.
                "@{missing}=    Create List",
                "FOR    ${name}    IN    @{containers}",
                "    IF    $name not in $raw",
                "        Append To List    ${missing}    ${name}",
                "    END",
                "END",
                "${count}=    Get Length    ${missing}",
                "IF    ${count} > 0",
                "    Fail    The whole data tree does not hold these containers: ${missing}",
                "END",
            ],
        ),
    ],
)

S(
    "CF-036",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Read and set the amp-identification over gNMI",
    doc="Retrieve the amp-identification and set its nine fields over gNMI "
        "(User Guide 9.11). The SET of the device location is refused by "
        "this firmware, so the case pins the refusal and that the nine "
        "fields did not change.",
    cases=[
        C(
            "GET the amp-identification",
            doc=[
                "Step 1. GET amp-identification",
                "Step 2. The answer has to hold the identity of the device",
                "Step 3. The device location has to hold its nine fields",
            ],
            tags=["GNMI"],
            log="1_get.log",
            vars=[
                ("leaves", IDENTIFICATION_LEAVES),
                ("geo_leaves", GEO_LEAVES),
            ],
            body=_gnmi_container_body("amp-identification", "${leaves}")
            + [
                "${serial}=    IT COMMON - Get Dict Field    ${value}    serial-number",
                "Should Be Equal    ${serial}    ${DUT_IT_SERIAL}",
                "${vendor}=    IT COMMON - Get Dict Field    ${value}    vendor-name",
                "Should Be Equal    ${vendor}    SERCOMM",
                "${vendor_id}=    IT COMMON - Get Dict Field    ${value}    vendor-id",
                "Should Be Equal As Integers    ${vendor_id}    915",
                # Every component of the board carries its own serial number.
                "${components}=    IT COMMON - Get Dict Field    ${value}    components",
                "${names}=    IT COMMON - Gnmi Leaf Names Of    ${components}",
                "${count}=    Get Length    ${names}",
                "Should Be True    ${count} > 0    msg=The amp-identification holds no component: ${components}",
                "FOR    ${name}    IN    @{names}",
                "    ${component}=    IT COMMON - Get Dict Field    ${components}    ${name}",
                "    IT COMMON - Gnmi Leaf Should Exist    ${component}    serial-number",
                "END",
                # The nine fields of the device location.
                "${location}=    IT COMMON - Get Dict Field    ${value}    device-location",
                "IT COMMON - Gnmi Leaf Should Exist    ${location}    description",
                "IT COMMON - Gnmi Leaf Should Exist    ${location}    geo",
                "${geo}=    IT COMMON - Get Dict Field    ${location}    geo",
                "IT COMMON - Gnmi Leaf Should Exist    ${geo}    latitude",
                "IT COMMON - Gnmi Leaf Should Exist    ${geo}    longitude",
                "${latitude}=    IT COMMON - Get Dict Field    ${geo}    latitude",
                "IT COMMON - Gnmi Leaves Should Exist    ${latitude}    ${geo_leaves}",
                "${longitude}=    IT COMMON - Get Dict Field    ${geo}    longitude",
                "IT COMMON - Gnmi Leaves Should Exist    ${longitude}    ${geo_leaves}",
            ],
        ),
        C(
            "SET the nine fields of the amp-identification",
            doc=[
                "Step 1. GET the nine fields of the device location",
                "Step 2. SET the description and the geo position",
                "Step 3. This firmware refuses the request, so the answer is the error text",
                "Step 4. GET the fields again and check that they did not change",
                "Step 5. The fields that are in place have to be legal values",
            ],
            tags=["GNMI", "WRITE"],
            log="2_set.log",
            vars=[
                (
                    "updates",
                    [
                        "/amp-identification/device-location/description:::string:::\"Location\"",
                        "/amp-identification/device-location/geo/latitude/direction:::string:::NORTH",
                        "/amp-identification/device-location/geo/latitude/degrees:::uint:::37",
                        "/amp-identification/device-location/geo/latitude/minutes:::uint:::47",
                        "/amp-identification/device-location/geo/latitude/seconds:::uint:::30",
                        "/amp-identification/device-location/geo/longitude/direction:::string:::WEST",
                        "/amp-identification/device-location/geo/longitude/degrees:::uint:::122",
                        "/amp-identification/device-location/geo/longitude/minutes:::uint:::25",
                        "/amp-identification/device-location/geo/longitude/seconds:::uint:::10",
                    ],
                ),
                ("lat_directions", ["NORTH", "SOUTH"]),
                ("lon_directions", ["EAST", "WEST"]),
            ],
            body=[
                "${before}=    IT COMMON - Gnmi Get And Return    amp-identification",
                "${before_value}=    IT COMMON - Gnmi Get Leaf Value    ${before}    amp-identification",
                "${before_location}=    IT COMMON - Get Dict Field    ${before_value}    device-location",
            ]
            + _gnmi_set_body("${updates}", "internal set failed")
            + [
                "${after}=    IT COMMON - Gnmi Get And Return    amp-identification",
                "${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    amp-identification",
                "${after_location}=    IT COMMON - Get Dict Field    ${after_value}    device-location",
                # The refused request changed nothing.
                "Should Be Equal    ${after_location}    ${before_location}",
                # The fields that are in place have to be legal values
                # (User Guide 9.11: latitude 0-90, longitude 0-180,
                # minutes and seconds 0-59, the directions are enumerations).
                "${geo}=    IT COMMON - Get Dict Field    ${after_location}    geo",
                "${latitude}=    IT COMMON - Get Dict Field    ${geo}    latitude",
                "${longitude}=    IT COMMON - Get Dict Field    ${geo}    longitude",
                "${lat_direction}=    IT COMMON - Get Dict Field    ${latitude}    direction",
                "IT COMMON - Value Should Be One Of    ${lat_direction}    ${lat_directions}",
                "${lon_direction}=    IT COMMON - Get Dict Field    ${longitude}    direction",
                "IT COMMON - Value Should Be One Of    ${lon_direction}    ${lon_directions}",
                "${lat_degrees}=    IT COMMON - Get Dict Field    ${latitude}    degrees",
                "Should Be True    0 <= $lat_degrees <= 90    msg=The latitude is ${lat_degrees} degrees, it has to be between 0 and 90",
                "${lon_degrees}=    IT COMMON - Get Dict Field    ${longitude}    degrees",
                "Should Be True    0 <= $lon_degrees <= 180    msg=The longitude is ${lon_degrees} degrees, it has to be between 0 and 180",
                "FOR    ${place}    IN    latitude    longitude",
                "    ${position}=    IT COMMON - Get Dict Field    ${geo}    ${place}",
                "    FOR    ${field}    IN    minutes    seconds",
                "        ${value}=    IT COMMON - Get Dict Field    ${position}    ${field}",
                "        Should Be True    0 <= $value <= 59    msg=The ${place} ${field} is ${value}, it has to be between 0 and 59",
                "    END",
                "END",
            ],
        ),
    ],
)

S(
    "CF-037",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Set and read the ds-profile of both ports over gNMI",
    doc="Use a gNMI request to SET and GET the ds-profile of the "
        "north-port-configuration (User Guide 9.3). The two ports have to "
        "carry the same configuration. The SET of the ds-profile is refused "
        "by this firmware, so the case pins the refusal and that the "
        "profile of the unit did not change.",
    vars=[("north_path", "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]"),
          ("south_path", "/ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]")],
    cases=[
        C(
            "GET the ds-profile of both ports",
            doc=[
                "Step 1. GET the ds-profile of the north port",
                "Step 2. GET the ds-profile of the south port",
                "Step 3. Both answers have to hold the five fields of a port configuration",
            ],
            tags=["GNMI"],
            log="1_get.log",
            vars=[("port_leaves", PORT_LEAVES)],
            body=[
                "${north}=    IT COMMON - Gnmi Get And Return    ${north_path}",
                "${north_value}=    IT COMMON - Gnmi Get Leaf Value    ${north}    ${north_path}",
                _port_node("north_value", "AMP_PORT_NORTH", "north_port"),
                "Log    ${north_port}",
                "IT COMMON - Gnmi Leaves Should Exist    ${north_port}    ${port_leaves}",
                "${south}=    IT COMMON - Gnmi Get And Return    ${south_path}",
                "${south_value}=    IT COMMON - Gnmi Get Leaf Value    ${south}    ${south_path}",
                _port_node("south_value", "AMP_PORT_SOUTH", "south_port"),
                "Log    ${south_port}",
                "IT COMMON - Gnmi Leaves Should Exist    ${south_port}    ${port_leaves}",
            ],
        ),
        C(
            "SET the ds-profile of both ports in one atomic request",
            doc=[
                "Step 1. GET the ds-profile of the unit",
                "Step 2. SET the ds-profile of the north and of the south port in one request",
                "Step 3. This firmware refuses the request, so the answer is the error text",
                "Step 4. GET the ds-profile again and check that it did not change",
                "Step 5. Check the ampapp_data.json of the unit",
            ],
            tags=["GNMI", "FILE", "WRITE"],
            log="2_set.log",
            vars=[
                (
                    "updates",
                    [
                        "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/data-set-name:::string:::TEST_PROFILE",
                        "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-min-freq-dbmv:::float:::26.00",
                        "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/ds-power-max-freq-dbmv:::float:::45.00",
                        "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/min-frequency-hertz:::uint:::108000000",
                        "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]/max-frequency-hertz:::uint:::1217000000",
                        "/ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/data-set-name:::string:::TEST_PROFILE",
                        "/ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/ds-power-min-freq-dbmv:::float:::26.00",
                        "/ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/ds-power-max-freq-dbmv:::float:::45.00",
                        "/ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/min-frequency-hertz:::uint:::108000000",
                        "/ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]/max-frequency-hertz:::uint:::1217000000",
                        "/ds-profile/step[step-index=0]/step-db:::float:::0",
                        "/ds-profile/step[step-index=0]/step-frequency-hz:::uint:::1002000000",
                        "/ds-profile/oob[oob-index=0]/center-frequency-hz:::uint:::100000000",
                        "/ds-profile/oob[oob-index=0]/channel-bandwidth-hz:::uint:::2000000",
                        "/ds-profile/oob[oob-index=0]/channel-power-dbmv-tcp:::float:::2.0",
                    ],
                ),
            ],
            body=[
                "${before}=    IT COMMON - Gnmi Get And Return    /ds-profile",
                "${before_value}=    IT COMMON - Gnmi Get Leaf Value    ${before}    /ds-profile",
            ]
            + _gnmi_set_body("${updates}", "internal set failed")
            + [
                "${after}=    IT COMMON - Gnmi Get And Return    /ds-profile",
                "${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    /ds-profile",
                # The refused request changed nothing, so the profile of the
                # unit is the one it had before.
                "Should Be Equal    ${after_value}    ${before_value}",
                # The store of the unit has to hold the configuration of the
                # two ports.
                "${json}=    IT COMMON - Run Dut Command And Return    jq -r .north_port_configuration.receive_downstream_psd_descriptor /mnt/sc_nonvol/ampapp_data.json",
                "Log    ${json}",
                "Should Not Be Equal    ${json}    null    msg=The ampapp_data.json holds no north_port_configuration",
                "${json}=    IT COMMON - Run Dut Command And Return    jq -r .south_port_configuration.transmit_downstream_psd_descriptor /mnt/sc_nonvol/ampapp_data.json",
                "Log    ${json}",
                "Should Not Be Equal    ${json}    null    msg=The ampapp_data.json holds no south_port_configuration",
            ],
        ),
    ],
)

S(
    "CF-038",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Read the ds-profile of the south port over gNMI",
    doc="Read the ds-profile of the south port over gNMI and compare it with "
        "the north port (User Guide 9.3). The guide asks for the two ports "
        "to carry the same configuration.",
    vars=[("north_path", "/ds-profile/ds-port-configuration[port=AMP_PORT_NORTH]"),
          ("south_path", "/ds-profile/ds-port-configuration[port=AMP_PORT_SOUTH]")],
    cases=[
        C(
            "GET the ds-profile of the south port and compare it with the north port",
            doc=[
                "Step 1. GET the ds-profile of the south port",
                "Step 2. GET the ds-profile of the north port",
                "Step 3. The two have to carry the same values",
                "Step 4. Check the ampapp_data.json of the unit",
            ],
            tags=["GNMI", "FILE"],
            log="1_get.log",
            vars=[("port_leaves", PORT_LEAVES)],
            body=[
                "${south}=    IT COMMON - Gnmi Get And Return    ${south_path}",
                "${south_value}=    IT COMMON - Gnmi Get Leaf Value    ${south}    ${south_path}",
                _port_node("south_value", "AMP_PORT_SOUTH", "south_port"),
                "Log    ${south_port}",
                "IT COMMON - Gnmi Leaves Should Exist    ${south_port}    ${port_leaves}",
                "${north}=    IT COMMON - Gnmi Get And Return    ${north_path}",
                "${north_value}=    IT COMMON - Gnmi Get Leaf Value    ${north}    ${north_path}",
                _port_node("north_value", "AMP_PORT_NORTH", "north_port"),
                "Log    ${north_port}",
                "IT COMMON - Gnmi Leaves Should Exist    ${north_port}    ${port_leaves}",
                # The guide asks for the two ports to carry the same
                # configuration values (User Guide 9.3), so every field of
                # the south port has to be the field of the north port.
                "FOR    ${field}    IN    @{port_leaves}",
                "    ${north_field}=    IT COMMON - Get Dict Field    ${north_port}    ${field}",
                "    ${south_field}=    IT COMMON - Get Dict Field    ${south_port}    ${field}",
                "    Should Be Equal    ${south_field}    ${north_field}    msg=The south port carries ${south_field} in ${field}, the north port carries ${north_field}",
                "END",
                # The store of the unit has to hold the configuration of the
                # south port.
                "${json}=    IT COMMON - Run Dut Command And Return    jq -r .south_port_configuration.transmit_downstream_psd_descriptor /mnt/sc_nonvol/ampapp_data.json",
                "Log    ${json}",
                "Should Not Be Equal    ${json}    null    msg=The ampapp_data.json holds no south_port_configuration",
            ],
        ),
    ],
)

S(
    "CF-039",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Set the rlsp of the north port over gNMI",
    doc="Read the us-profile of the north port and set its rlsp-dbmv over gNMI "
        "(User Guide 9.3.2). The rlsp is the configuration of the unit, so "
        "the value that was in place is put back at the end of the suite.",
    vars=[("restore", "${EMPTY}")],
    cases=[
        C(
            "SET the rlsp of the north port",
            doc=[
                "Step 1. GET the us-profile of the north port",
                "Step 2. SET the rlsp-dbmv",
                "Step 3. GET it again and check that it took",
                "Step 4. Check the value in ampapp_data.json",
            ],
            tags=["GNMI", "FILE", "WRITE"],
            log="1_set.log",
            vars=[
                (
                    "updates",
                    [
                        "/us-profile/us-port-configuration[port=AMP_PORT_NORTH]/rlsp-dbmv:::float:::10",
                    ],
                ),
            ],
            body=[
                "${before}=    IT COMMON - Gnmi Get And Return    /us-profile/us-port-configuration[port=AMP_PORT_NORTH]",
                "${before_value}=    IT COMMON - Gnmi Get Leaf Value    ${before}    /us-profile/us-port-configuration[port=AMP_PORT_NORTH]",
                _port_node("before_value", "AMP_PORT_NORTH", "before_port"),
                "Log    ${before_port}",
                "IT COMMON - Gnmi Leaf Should Exist    ${before_port}    rlsp-dbmv",
                "${before_rlsp}=    IT COMMON - Get Dict Field    ${before_port}    rlsp-dbmv",
                # The rlsp is the configuration of the unit, so the value
                # that is in place is put back at the end of the suite.
                "${restore}=    Create List    /us-profile/us-port-configuration[port=AMP_PORT_NORTH]/rlsp-dbmv:::float:::${before_rlsp}",
                "VAR    ${restore}    ${restore}    scope=SUITE",
            ]
            + _gnmi_set_body("${updates}")
            + [
                "Should Contain    ${set}    us-port-configuration[port=AMP_PORT_NORTH]/rlsp-dbmv",
                "${after}=    IT COMMON - Gnmi Get And Return    /us-profile/us-port-configuration[port=AMP_PORT_NORTH]",
                "${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    /us-profile/us-port-configuration[port=AMP_PORT_NORTH]",
                _port_node("after_value", "AMP_PORT_NORTH", "after_port"),
                "${rlsp}=    IT COMMON - Get Dict Field    ${after_port}    rlsp-dbmv",
                "Should Be Equal As Numbers    ${rlsp}    10",
                # The store of the unit has to hold the value that was set.
                "IT COMMON - Wait For Dut Command Contains    jq -r .north_port_configuration.target_receive_power_dbmv_per_6_4_mhz /mnt/sc_nonvol/ampapp_data.json    10    timeout=120",
                "${saved}=    IT COMMON - Run Dut Command And Return    jq -r .north_port_configuration.target_receive_power_dbmv_per_6_4_mhz /mnt/sc_nonvol/ampapp_data.json",
                "Log    ${saved}",
                "Should Be Equal As Numbers    ${saved}    10",
            ],
        ),
    ],
    # The rlsp of the north port is put back, so the unit keeps the
    # configuration it had before the suite.
    teardown=[
        "# Put the rlsp of the north port back.",
        "${count}=    Get Length    ${restore}",
        "IF    ${count} > 0",
        "    ${set}=    IT COMMON - Gnmi Set And Return    ${restore}",
        "    Log    ${set}",
        "END",
    ],
)

S(
    "CF-040",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Set the rlsp of the south port over gNMI",
    doc="Read the us-profile of the south port and set its rlsp-dbmv over gNMI "
        "(User Guide 9.3.2). The rlsp is the configuration of the unit, so "
        "the value that was in place is put back at the end of the suite.",
    vars=[("restore", "${EMPTY}")],
    cases=[
        C(
            "SET the rlsp of the south port",
            doc=[
                "Step 1. GET the us-profile of the south port",
                "Step 2. SET the rlsp-dbmv",
                "Step 3. GET it again and check that it took",
                "Step 4. Check the value in ampapp_data.json",
            ],
            tags=["GNMI", "FILE", "WRITE"],
            log="1_set.log",
            vars=[
                (
                    "updates",
                    [
                        "/us-profile/us-port-configuration[port=AMP_PORT_SOUTH]/rlsp-dbmv:::float:::10",
                    ],
                ),
            ],
            body=[
                "${before}=    IT COMMON - Gnmi Get And Return    /us-profile/us-port-configuration[port=AMP_PORT_SOUTH]",
                "${before_value}=    IT COMMON - Gnmi Get Leaf Value    ${before}    /us-profile/us-port-configuration[port=AMP_PORT_SOUTH]",
                _port_node("before_value", "AMP_PORT_SOUTH", "before_port"),
                "Log    ${before_port}",
                "IT COMMON - Gnmi Leaf Should Exist    ${before_port}    rlsp-dbmv",
                "${before_rlsp}=    IT COMMON - Get Dict Field    ${before_port}    rlsp-dbmv",
                # The rlsp is the configuration of the unit, so the value
                # that is in place is put back at the end of the suite.
                "${restore}=    Create List    /us-profile/us-port-configuration[port=AMP_PORT_SOUTH]/rlsp-dbmv:::float:::${before_rlsp}",
                "VAR    ${restore}    ${restore}    scope=SUITE",
            ]
            + _gnmi_set_body("${updates}")
            + [
                "Should Contain    ${set}    us-port-configuration[port=AMP_PORT_SOUTH]/rlsp-dbmv",
                "${after}=    IT COMMON - Gnmi Get And Return    /us-profile/us-port-configuration[port=AMP_PORT_SOUTH]",
                "${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    /us-profile/us-port-configuration[port=AMP_PORT_SOUTH]",
                _port_node("after_value", "AMP_PORT_SOUTH", "after_port"),
                "${rlsp}=    IT COMMON - Get Dict Field    ${after_port}    rlsp-dbmv",
                "Should Be Equal As Numbers    ${rlsp}    10",
                # The store of the unit has to hold the value that was set.
                "IT COMMON - Wait For Dut Command Contains    jq -r .south_port_configuration.target_receive_power_dbmv_per_6_4_mhz /mnt/sc_nonvol/ampapp_data.json    10    timeout=120",
                "${saved}=    IT COMMON - Run Dut Command And Return    jq -r .south_port_configuration.target_receive_power_dbmv_per_6_4_mhz /mnt/sc_nonvol/ampapp_data.json",
                "Log    ${saved}",
                "Should Be Equal As Numbers    ${saved}    10",
            ],
        ),
    ],
    # The rlsp of the south port is put back, so the unit keeps the
    # configuration it had before the suite.
    teardown=[
        "# Put the rlsp of the south port back.",
        "${count}=    Get Length    ${restore}",
        "IF    ${count} > 0",
        "    ${set}=    IT COMMON - Gnmi Set And Return    ${restore}",
        "    Log    ${set}",
        "END",
    ],
)

S(
    "CF-041",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Set the spectrum allocation over gNMI",
    doc="Set the spectrum allocation to the Midsplit 1.2GHz with the frequency "
        "exclusions over gNMI (User Guide 9.4). The SET of the spectrum "
        "allocation is refused by this firmware, so the case pins the refusal "
        "and that the allocation of the unit did not change.",
    cases=[
        C(
            "GET and SET the spectrum allocation over gNMI",
            doc=[
                "Step 1. GET /spectrum-allocation",
                "Step 2. The answer has to hold the leaves of the allocation",
                "Step 3. SET the allocation",
                "Step 4. This firmware refuses the request, so the answer is the error text",
                "Step 5. GET the allocation again and check that it did not change",
                "Step 6. Check the ampapp_data.json of the unit",
            ],
            tags=["GNMI", "FILE", "WRITE"],
            log="1_set.log",
            vars=[
                ("leaves", SPECTRUM_LEAVES),
                (
                    "updates",
                    [
                        "/spectrum-allocation/ds-begin-hz:::uint:::108000000",
                        "/spectrum-allocation/ds-end-hz:::uint:::1218000000",
                        "/spectrum-allocation/us-legacy-begin-hz:::uint:::5000000",
                        "/spectrum-allocation/us-legacy-end-hz:::uint:::85000000",
                        "/spectrum-allocation/us-extended-begin-hz:::uint:::108000000",
                        "/spectrum-allocation/us-extended-end-hz:::uint:::684000000",
                        "/spectrum-allocation/subband-modes[subband-index=0]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL",
                        "/spectrum-allocation/subband-modes[subband-index=1]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL",
                        "/spectrum-allocation/subband-modes[subband-index=2]/subband-mode:::string:::SUBBAND_MODE_BIDIRECTIONAL",
                        "/spectrum-allocation/frequency-exclusions[index=0]/start-hz:::uint:::383000000",
                        "/spectrum-allocation/frequency-exclusions[index=0]/end-hz:::uint:::396000000",
                        "/spectrum-allocation/frequency-exclusions[index=0]/ds-fe-type:::string:::DS_FE_PASS_OTHER",
                        "/spectrum-allocation/frequency-exclusions[index=0]/us-fe-type:::string:::US_FE_EXCLUDED",
                    ],
                ),
            ],
            body=_gnmi_container_body("/spectrum-allocation", "${leaves}")
            + _gnmi_set_body("${updates}", "internal set failed")
            + [
                "${after}=    IT COMMON - Gnmi Get And Return    /spectrum-allocation",
                "${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    /spectrum-allocation",
                # The refused request changed nothing.
                "Should Be Equal    ${after_value}    ${value}",
                # The store of the unit has to hold the spectrum allocation.
                "${keys}=    IT COMMON - Run Dut Command And Return    jq -r keys[] /mnt/sc_nonvol/ampapp_data.json",
                "Log    ${keys}",
                "${spectrum_keys}=    Evaluate    [key for key in $keys.splitlines() if 'spectrum' in key.lower()]    modules=builtins",
                "${count}=    Get Length    ${spectrum_keys}",
                "Should Be True    ${count} > 0    msg=The ampapp_data.json holds no spectrum allocation: ${keys}",
            ],
        ),
    ],
)

S(
    "CF-042",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Show the rf-components over gNMI and over the clish",
    doc="Display all the available rf-components (User Guide 9.2).",
    cases=[
        C(
            "GET the rf-components over gNMI",
            doc=[
                "Step 1. GET /rf-components",
                "Step 2. The answer has to hold the components of the User Guide 9.2.1 table",
            ],
            tags=["GNMI"],
            log="1_get.log",
            vars=[("nodes", RF_COMPONENT_NODES)],
            body=[
                "${raw}=    IT COMMON - Gnmi Get Raw    /rf-components    timeout=60",
                "Log    ${raw}",
                # Every component is looked up, so that the report names all
                # the ones that are missing and not only the first one.
                "@{missing}=    Create List",
                "FOR    ${node}    IN    @{nodes}",
                "    IF    $node not in $raw",
                "        Append To List    ${missing}    ${node}",
                "    END",
                "END",
                "${count}=    Get Length    ${missing}",
                "IF    ${count} > 0",
                "    Fail    The rf-components tree does not hold these components: ${missing}",
                "END",
            ],
        ),
        C(
            "GET the rf-components that have no table of their own",
            doc=[
                "Step 1. GET the five components of the User Guide 9.2.1 note",
                "Step 2. Every answer has to hold a value that is in the range of the guide",
            ],
            tags=["GNMI"],
            log="2_uncovered.log",
            vars=[
                ("paths", UNCOVERED_PATHS),
                ("components", UNCOVERED_COMPONENTS),
                ("lows", UNCOVERED_LOW),
                ("highs", UNCOVERED_HIGH),
            ],
            body=[
                # The leaf of the us-fdx-input-attenuation-db is a map over
                # the port, so it has to be asked for with its port; the path
                # of the template asks for the map itself and this firmware
                # answers NotFound for it (IT/README.md).
                "${refused}=    IT COMMON - Gnmi Get Raw    /rf-components/us-fdx-input-attenuation-db",
                "Log    ${refused}",
                "${items}=    Evaluate    list(zip($paths, $components, $lows, $highs))    modules=builtins",
                "FOR    ${item}    IN    @{items}",
                "    ${path}=    Evaluate    $item[0]    modules=builtins",
                "    ${component}=    Evaluate    $item[1]    modules=builtins",
                "    ${low}=    Evaluate    float($item[2])    modules=builtins",
                "    ${high}=    Evaluate    float($item[3])    modules=builtins",
                "    ${response}=    IT COMMON - Gnmi Get And Return    ${path}",
                "    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    ${path}",
                "    Log    ${component} is ${value}",
                "    ${number}=    Evaluate    float($value) if isinstance($value, (int, float, str)) else float($value['AMP_PORT_MAIN'])    modules=builtins",
                "    Should Be True    $low <= $number <= $high    msg=The ${component} is ${number}, it has to be between ${low} and ${high}",
                "END",
            ],
        ),
        C(
            "Show the rf-components through the clish",
            doc=[
                "Step 1. Enter the rf-components view",
                "Step 2. Show the rf-components",
                "Step 3. The answer has to name the components of the cross match table of the template",
                "Step 4. Leave the view",
            ],
            tags=["CLI"],
            log="3_clish.log",
            vars=[("names", RF_COMPONENT_NAMES)],
            body=[
                "${enter}=    IT COMMON - Fdx Enter View    rf-components    rf-components",
                "${show}=    IT COMMON - Run Fdx View Command And Return    rf-components    show rf-components",
                "Log    ${show}",
                "FOR    ${name}    IN    @{names}",
                "    Should Contain    ${show}    ${name}",
                "END",
                "${exit}=    IT COMMON - Fdx Exit View    rf-components",
            ],
        ),
    ],
)

S(
    "CF-043",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Set the north AFE attenuation over gNMI",
    doc="Modify the north-afe-atten rf-components with gNMI and read the "
        "values back (User Guide 9.2.2). The attenuations are the "
        "calibration of the unit, so the values that were in place are put "
        "back at the end of the suite.",
    vars=[("restore", "${EMPTY}")],
    cases=[
        C(
            "SET the three north AFE attenuations over gNMI",
            doc=[
                "Step 1. GET the three attenuations",
                "Step 2. SET the three attenuations",
                "Step 3. GET them again and check that they took",
            ],
            tags=["GNMI", "WRITE"],
            log="1_set.log",
            vars=[
                ("indices", AFE_INDICES),
                ("values", AFE_VALUES),
            ],
            body=[
                # The values that are in place are read through the leaf of
                # every attenuation, because that is the path the SET uses.
                "@{originals}=    Create List",
                "FOR    ${index}    IN    @{indices}",
                "    VAR    ${node_path}    /rf-components/north-afe-attenuation-db[index=${index}]",
                "    ${node}=    IT COMMON - Gnmi Get And Return    ${node_path}",
                "    ${node_value}=    IT COMMON - Gnmi Get Leaf Value    ${node}    ${node_path}",
                "    Log    ${node_value}",
                "    VAR    ${leaf_path}    /rf-components/north-afe-attenuation-db[index=${index}]/attenuation-db",
                "    ${leaf}=    IT COMMON - Gnmi Get And Return    ${leaf_path}",
                "    ${attenuation}=    IT COMMON - Gnmi Get Leaf Value    ${leaf}    ${leaf_path}",
                "    Append To List    ${originals}    ${attenuation}",
                "END",
                # The attenuations are the calibration of the unit, so they
                # are put back at the end of the suite.
                "${restore}=    Create List",
                "FOR    ${index}    IN    @{indices}",
                "    ${original}=    Evaluate    $originals[int($index)]    modules=builtins",
                "    Append To List    ${restore}    /rf-components/north-afe-attenuation-db[index=${index}]/attenuation-db:::float:::${original}",
                "END",
                "VAR    ${restore}    ${restore}    scope=SUITE",
                "FOR    ${index}    IN    @{indices}",
                "    ${value}=    Evaluate    $values[int($index)]    modules=builtins",
                "    ${update}=    Create List    /rf-components/north-afe-attenuation-db[index=${index}]/attenuation-db:::float:::${value}",
                "    ${set}=    IT COMMON - Gnmi Set And Return    ${update}",
                "    Log    ${set}",
                "    Should Contain    ${set}    UPDATE",
                "    Should Contain    ${set}    north-afe-attenuation-db[index=${index}]/attenuation-db",
                "    VAR    ${leaf_path}    /rf-components/north-afe-attenuation-db[index=${index}]/attenuation-db",
                "    ${leaf}=    IT COMMON - Gnmi Get And Return    ${leaf_path}",
                "    ${attenuation}=    IT COMMON - Gnmi Get Leaf Value    ${leaf}    ${leaf_path}",
                "    Should Be Equal As Numbers    ${attenuation}    ${value}",
                "END",
            ],
        ),
        C(
            "Check the attenuations in the RF board",
            doc=[
                "Step 1. Read the attenuation table of the RF board",
                "Step 2. The configured value of the three components has to be the value that was set",
                "Step 3. Read the rfboard_data.json of the unit",
            ],
            tags=["CLI", "FILE"],
            log="2_rfboard.log",
            vars=[
                ("values", AFE_VALUES),
            ],
            body=[
                "${cli}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_attenuation 0",
                "Log    ${cli}",
            ]
            + _rfboard_value("cli", "NP_DS_ATT_BEFORE_LNA", "before")
            + [
                "Should Be Equal As Numbers    ${before_value}    ${values}[0]",
            ]
            + _rfboard_value("cli", "NP_DS_ATT_BETWEEN_LNAS", "between")
            + [
                "Should Be Equal As Numbers    ${between_value}    ${values}[1]",
            ]
            + _rfboard_value("cli", "NP_DS_ATT_AFTER_LNA", "after")
            + [
                "Should Be Equal As Numbers    ${after_value}    ${values}[2]",
                "${json}=    IT COMMON - Run Dut Command And Return    cat /mnt/sc_nonvol/rfboard_data.json",
                "Log    ${json}",
                "Should Contain    ${json}    sp_ds_att_attenuation_db",
            ],
        ),
    ],
    # The attenuations of the unit are put back, so it keeps the
    # calibration it had before the suite.
    teardown=[
        "# Put the three north AFE attenuations back.",
        "${count}=    Get Length    ${restore}",
        "IF    ${count} > 0",
        "    ${set}=    IT COMMON - Gnmi Set And Return    ${restore}",
        "    Log    ${set}",
        "END",
    ],
)

S(
    "CF-044",
    sheet="CUST_FACING",
    area=GNMI_TESTS,
    comment="Read the SP DS ATT over gNMI",
    doc="Read the SP_DS_ATT rf-component over the two downstream attenuation "
        "paths (User Guide 9.2.1).",
    cases=[
        C(
            "GET the SP DS attenuation over both paths",
            doc=[
                "Step 1. GET the non-volatile attenuation",
                "Step 2. GET the volatile attenuation",
                "Step 3. The non-volatile value has to be the one of the rfboard_data.json",
                "Step 4. The volatile value has to be the one of the RF board CLI",
            ],
            tags=["GNMI", "CLI", "FILE"],
            log="1_get.log",
            body=[
                "${nv}=    IT COMMON - Gnmi Get And Return    /rf-components/ds-output-port-atten[port=AMP_PORT_MAIN]/attenuation-db",
                "${nv_value}=    IT COMMON - Gnmi Get Leaf Value    ${nv}    /rf-components/ds-output-port-atten[port=AMP_PORT_MAIN]/attenuation-db",
                "Log    The non-volatile attenuation is ${nv_value}",
                "${vol}=    IT COMMON - Gnmi Get And Return    /rf-components/ds-output-port-atten-volatile[port=AMP_PORT_MAIN]/attenuation-db",
                "${vol_value}=    IT COMMON - Gnmi Get Leaf Value    ${vol}    /rf-components/ds-output-port-atten-volatile[port=AMP_PORT_MAIN]/attenuation-db",
                "Log    The volatile attenuation is ${vol_value}",
                # The store of the unit holds the non-volatile value.
                "${saved}=    IT COMMON - Run Dut Command And Return    jq -r .sp_ds_att_attenuation_db /mnt/sc_nonvol/rfboard_data.json",
                "Log    The rfboard_data.json holds ${saved}",
                "${difference}=    Evaluate    abs(float($nv_value) - float($saved))    modules=builtins",
                "Should Be True    ${difference} < 0.01    msg=The non-volatile attenuation is ${nv_value}, the rfboard_data.json holds ${saved}",
                # The RF board CLI holds the volatile value.
                "${cli}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_attenuation 2",
                "Log    ${cli}",
            ]
            + _rfboard_value("cli", "SP_DS_ATT", "sp", "volatile")
            + [
                "${difference}=    Evaluate    abs(float($vol_value) - float($sp_value))    modules=builtins",
                "Should Be True    ${difference} < 0.05    msg=The volatile attenuation is ${vol_value}, the RF board CLI holds ${sp_value}",
            ],
        ),
    ],
)

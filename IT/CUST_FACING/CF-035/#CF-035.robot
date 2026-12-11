*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Read and set the amp-identification over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Retrieve the amp-identification and set its nine fields over gNMI (User Guide 9.11). The location of the unit is put back at the end of the case that writes it.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-035-1]GET the amp-identification
    [Documentation]
    ...              Step 1. GET amp-identification
    ...              Step 2. The answer has to hold the identity of the device
    ...              Step 3. The device location has to hold its nine fields
    ...              Step 4. GET the nine fields of the device location
    ...              Step 5. SET the description and the geo position
    ...              Step 6. The answer has to carry the update of the location
    ...              Step 7. GET the fields again and check that they carry the values that were written
    ...              Step 8. The fields that are in place have to be legal values
    ...              Step 9. Put the location of the unit back
    [Tags]    GNMI    WRITE
    VAR    ${sc_log}    ${case_name}-1_get.log    scope=TEST
    VAR    @{leaves}    capabilities    components    device-location    device-mac-address    hardware-version    model-number    serial-number    software-version    vendor-id    vendor-name
    VAR    @{geo_leaves}    direction    degrees    minutes    seconds
    VAR    @{updates}    /amp-identification/device-location/description:::string:::"Location"    /amp-identification/device-location/geo/latitude/direction:::string:::NORTH    /amp-identification/device-location/geo/latitude/degrees:::uint:::37    /amp-identification/device-location/geo/latitude/minutes:::uint:::47    /amp-identification/device-location/geo/latitude/seconds:::uint:::30    /amp-identification/device-location/geo/longitude/direction:::string:::WEST    /amp-identification/device-location/geo/longitude/degrees:::uint:::122    /amp-identification/device-location/geo/longitude/minutes:::uint:::25    /amp-identification/device-location/geo/longitude/seconds:::uint:::10
    VAR    @{lat_directions}    NORTH    SOUTH
    VAR    @{lon_directions}    EAST    WEST

    # Step 1. GET amp-identification
    ${response}=    IT COMMON - Gnmi Get And Return    amp-identification

    # Step 2. The answer has to hold the identity of the device
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    amp-identification
    Log    ${value}
    IT COMMON - Gnmi Leaves Should Exist    ${value}    ${leaves}
    ${serial}=    IT COMMON - Get Dict Field    ${value}    serial-number
    Should Be Equal    ${serial}    ${DUT_IT_SERIAL}
    ${vendor}=    IT COMMON - Get Dict Field    ${value}    vendor-name
    Should Be Equal    ${vendor}    SERCOMM
    ${vendor_id}=    IT COMMON - Get Dict Field    ${value}    vendor-id
    Should Be Equal As Integers    ${vendor_id}    915
    ${components}=    IT COMMON - Get Dict Field    ${value}    components
    ${names}=    IT COMMON - Gnmi Leaf Names Of    ${components}
    ${count}=    Get Length    ${names}
    Should Be True    ${count} > 0    msg=The amp-identification holds no component: ${components}
    FOR    ${name}    IN    @{names}
        ${component}=    IT COMMON - Get Dict Field    ${components}    ${name}
        IT COMMON - Gnmi Leaf Should Exist    ${component}    serial-number
    END

    # Step 3. The device location has to hold its nine fields
    ${location}=    IT COMMON - Get Dict Field    ${value}    device-location
    IT COMMON - Gnmi Leaf Should Exist    ${location}    description
    IT COMMON - Gnmi Leaf Should Exist    ${location}    geo
    ${geo}=    IT COMMON - Get Dict Field    ${location}    geo
    IT COMMON - Gnmi Leaf Should Exist    ${geo}    latitude
    IT COMMON - Gnmi Leaf Should Exist    ${geo}    longitude
    ${latitude}=    IT COMMON - Get Dict Field    ${geo}    latitude
    IT COMMON - Gnmi Leaves Should Exist    ${latitude}    ${geo_leaves}
    ${longitude}=    IT COMMON - Get Dict Field    ${geo}    longitude
    IT COMMON - Gnmi Leaves Should Exist    ${longitude}    ${geo_leaves}

    # Step 4. GET the nine fields of the device location
    ${before}=    IT COMMON - Gnmi Get And Return    amp-identification
    ${before_value}=    IT COMMON - Gnmi Get Leaf Value    ${before}    amp-identification
    ${before_location}=    IT COMMON - Get Dict Field    ${before_value}    device-location
    Log    ${before_location}
    TRY

    # Step 5. SET the description and the geo position
    ${set}=    IT COMMON - Gnmi Set And Return    ${updates}
    Log    ${set}

    # Step 6. The answer has to carry the update of the location
    Should Contain    ${set}    UPDATE
    Should Not Contain    ${set}    internal set failed
    Should Not Contain    ${set}    Invalid input param
    Should Contain    ${set}    amp-identification/device-location

    # Step 7. GET the fields again and check that they carry the values that were written
    ${after}=    IT COMMON - Gnmi Get And Return    amp-identification
    ${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    amp-identification
    ${after_location}=    IT COMMON - Get Dict Field    ${after_value}    device-location
    ${description}=    IT COMMON - Get Dict Field    ${after_location}    description
    Should Be Equal    ${description}    Location
    ${geo}=    IT COMMON - Get Dict Field    ${after_location}    geo
    ${latitude}=    IT COMMON - Get Dict Field    ${geo}    latitude
    ${longitude}=    IT COMMON - Get Dict Field    ${geo}    longitude
    ${lat_direction}=    IT COMMON - Get Dict Field    ${latitude}    direction
    Should Be Equal    ${lat_direction}    NORTH
    ${lat_degrees}=    IT COMMON - Get Dict Field    ${latitude}    degrees
    Should Be Equal As Integers    ${lat_degrees}    37
    ${lat_minutes}=    IT COMMON - Get Dict Field    ${latitude}    minutes
    Should Be Equal As Integers    ${lat_minutes}    47
    ${lat_seconds}=    IT COMMON - Get Dict Field    ${latitude}    seconds
    Should Be Equal As Integers    ${lat_seconds}    30
    ${lon_direction}=    IT COMMON - Get Dict Field    ${longitude}    direction
    Should Be Equal    ${lon_direction}    WEST
    ${lon_degrees}=    IT COMMON - Get Dict Field    ${longitude}    degrees
    Should Be Equal As Integers    ${lon_degrees}    122
    ${lon_minutes}=    IT COMMON - Get Dict Field    ${longitude}    minutes
    Should Be Equal As Integers    ${lon_minutes}    25
    ${lon_seconds}=    IT COMMON - Get Dict Field    ${longitude}    seconds
    Should Be Equal As Integers    ${lon_seconds}    10

    # Step 8. The fields that are in place have to be legal values
    IT COMMON - Value Should Be One Of    ${lat_direction}    ${lat_directions}
    IT COMMON - Value Should Be One Of    ${lon_direction}    ${lon_directions}
    Should Be True    0 <= $lat_degrees <= 90    msg=The latitude is ${lat_degrees} degrees, it has to be between 0 and 90
    Should Be True    0 <= $lon_degrees <= 180    msg=The longitude is ${lon_degrees} degrees, it has to be between 0 and 180
    FOR    ${place}    IN    latitude    longitude
        ${position}=    IT COMMON - Get Dict Field    ${geo}    ${place}
        FOR    ${field}    IN    minutes    seconds
            ${value}=    IT COMMON - Get Dict Field    ${position}    ${field}
            Should Be True    0 <= $value <= 59    msg=The ${place} ${field} is ${value}, it has to be between 0 and 59
        END
    END
    FINALLY

    # Step 9. Put the location of the unit back
    ${restore_desc}=    IT COMMON - Get Dict Field    ${before_location}    description
    ${restore_geo}=    IT COMMON - Get Dict Field    ${before_location}    geo
    ${restore_lat}=    IT COMMON - Get Dict Field    ${restore_geo}    latitude
    ${restore_lon}=    IT COMMON - Get Dict Field    ${restore_geo}    longitude
    ${restore_lat_dir}=    IT COMMON - Get Dict Field    ${restore_lat}    direction
    ${restore_lat_deg}=    IT COMMON - Get Dict Field    ${restore_lat}    degrees
    ${restore_lat_min}=    IT COMMON - Get Dict Field    ${restore_lat}    minutes
    ${restore_lat_sec}=    IT COMMON - Get Dict Field    ${restore_lat}    seconds
    ${restore_lon_dir}=    IT COMMON - Get Dict Field    ${restore_lon}    direction
    ${restore_lon_deg}=    IT COMMON - Get Dict Field    ${restore_lon}    degrees
    ${restore_lon_min}=    IT COMMON - Get Dict Field    ${restore_lon}    minutes
    ${restore_lon_sec}=    IT COMMON - Get Dict Field    ${restore_lon}    seconds
    VAR    @{restore}    /amp-identification/device-location/description:::string:::${restore_desc}    /amp-identification/device-location/geo/latitude/direction:::string:::${restore_lat_dir}    /amp-identification/device-location/geo/latitude/degrees:::uint:::${restore_lat_deg}    /amp-identification/device-location/geo/latitude/minutes:::uint:::${restore_lat_min}    /amp-identification/device-location/geo/latitude/seconds:::uint:::${restore_lat_sec}    /amp-identification/device-location/geo/longitude/direction:::string:::${restore_lon_dir}    /amp-identification/device-location/geo/longitude/degrees:::uint:::${restore_lon_deg}    /amp-identification/device-location/geo/longitude/minutes:::uint:::${restore_lon_min}    /amp-identification/device-location/geo/longitude/seconds:::uint:::${restore_lon_sec}
    ${restore_set}=    IT COMMON - Gnmi Set And Return    ${restore}
    Should Contain    ${restore_set}    UPDATE    msg=The location of the unit could not be put back: ${restore_set}
    END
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

*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Read and set the amp-identification over gNMI
Documentation    CUST_FACING | GNMI Tests
...              Retrieve the amp-identification and set its nine fields over gNMI (User Guide 9.11). The SET of the device location is refused by this firmware, so the case pins the refusal and that the nine fields did not change.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-036-1]GET the amp-identification
    [Documentation]
    ...              Step 1. GET amp-identification
    ...              Step 2. The answer has to hold the identity of the device
    ...              Step 3. The device location has to hold its nine fields
    [Tags]    GNMI
    VAR    ${sc_log}    ${case_name}-1_get.log    scope=TEST
    VAR    @{leaves}    capabilities    components    device-location    device-mac-address    hardware-version    model-number    serial-number    software-version    vendor-id    vendor-name
    VAR    @{geo_leaves}    direction    degrees    minutes    seconds
    ${response}=    IT COMMON - Gnmi Get And Return    amp-identification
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

[CF-036-2]SET the nine fields of the amp-identification
    [Documentation]
    ...              Step 1. GET the nine fields of the device location
    ...              Step 2. SET the description and the geo position
    ...              Step 3. This firmware refuses the request, so the answer is the error text
    ...              Step 4. GET the fields again and check that they did not change
    ...              Step 5. The fields that are in place have to be legal values
    [Tags]    GNMI    WRITE
    VAR    ${sc_log}    ${case_name}-2_set.log    scope=TEST
    VAR    @{updates}    /amp-identification/device-location/description:::string:::"Location"    /amp-identification/device-location/geo/latitude/direction:::string:::NORTH    /amp-identification/device-location/geo/latitude/degrees:::uint:::37    /amp-identification/device-location/geo/latitude/minutes:::uint:::47    /amp-identification/device-location/geo/latitude/seconds:::uint:::30    /amp-identification/device-location/geo/longitude/direction:::string:::WEST    /amp-identification/device-location/geo/longitude/degrees:::uint:::122    /amp-identification/device-location/geo/longitude/minutes:::uint:::25    /amp-identification/device-location/geo/longitude/seconds:::uint:::10
    VAR    @{lat_directions}    NORTH    SOUTH
    VAR    @{lon_directions}    EAST    WEST
    ${before}=    IT COMMON - Gnmi Get And Return    amp-identification
    ${before_value}=    IT COMMON - Gnmi Get Leaf Value    ${before}    amp-identification
    ${before_location}=    IT COMMON - Get Dict Field    ${before_value}    device-location
    ${set}=    IT COMMON - Gnmi Set And Return    ${updates}
    Log    ${set}
    # This firmware refuses the request (IT_DUT_REFERENCE.md): the
    # error text is the only evidence of it, because gnmic still
    # exits with 0 when the server refuses a request.
    Should Contain    ${set}    internal set failed
    Should Contain    ${set}    Invalid input param
    ${after}=    IT COMMON - Gnmi Get And Return    amp-identification
    ${after_value}=    IT COMMON - Gnmi Get Leaf Value    ${after}    amp-identification
    ${after_location}=    IT COMMON - Get Dict Field    ${after_value}    device-location
    Should Be Equal    ${after_location}    ${before_location}
    ${geo}=    IT COMMON - Get Dict Field    ${after_location}    geo
    ${latitude}=    IT COMMON - Get Dict Field    ${geo}    latitude
    ${longitude}=    IT COMMON - Get Dict Field    ${geo}    longitude
    ${lat_direction}=    IT COMMON - Get Dict Field    ${latitude}    direction
    IT COMMON - Value Should Be One Of    ${lat_direction}    ${lat_directions}
    ${lon_direction}=    IT COMMON - Get Dict Field    ${longitude}    direction
    IT COMMON - Value Should Be One Of    ${lon_direction}    ${lon_directions}
    ${lat_degrees}=    IT COMMON - Get Dict Field    ${latitude}    degrees
    Should Be True    0 <= $lat_degrees <= 90    msg=The latitude is ${lat_degrees} degrees, it has to be between 0 and 90
    ${lon_degrees}=    IT COMMON - Get Dict Field    ${longitude}    degrees
    Should Be True    0 <= $lon_degrees <= 180    msg=The longitude is ${lon_degrees} degrees, it has to be between 0 and 180
    FOR    ${place}    IN    latitude    longitude
        ${position}=    IT COMMON - Get Dict Field    ${geo}    ${place}
        FOR    ${field}    IN    minutes    seconds
            ${value}=    IT COMMON - Get Dict Field    ${position}    ${field}
            Should Be True    0 <= $value <= 59    msg=The ${place} ${field} is ${value}, it has to be between 0 and 59
        END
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

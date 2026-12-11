*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: Check that the configuration files were migrated
Documentation    CUST_FACING | System & Basic Configuration
...              After a firmware update the configuration files have to be updated according to the latest default configuration (User Guide 10.3). The upgrade itself is a step of the bench: the suite only reads the configuration files and compares their version with the one of the defaults of the firmware. Two groups of files are compared: the RF board configuration (the running one, its default and the RFB_DFT section of the factory configuration) and the AMP application configuration (the running one and its default). The data fields of the files are not compared.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
# the suite carries no variable of its own
*** Test Cases ***
[CF-003-1]Compare the version of the RF board configuration files
    [Documentation]
    ...              Prerequisite of the bench: the DUT was upgraded from a previous firmware version
    ...              Step 1. Read /mnt/sc_nonvol/rfboard_data.json
    ...              Step 2. Read /mnt/sc_nonvol/rfboard_data.json.default
    ...              Step 3. Read the RFB_DFT section of /card0/amp/sc_amp_cfg.json
    ...              Step 4. The three of them have to carry the same version
    ...              Step 5. Read /mnt/sc_nonvol/ampapp_data.json
    ...              Step 6. Read /card0/amp/ampapp_data.json.default
    ...              Step 7. Both of them have to carry the same version
    [Tags]    FILE
    VAR    ${sc_log}    ${case_name}-1_rfboard_version.log    scope=TEST

    # Step 1. Read /mnt/sc_nonvol/rfboard_data.json
    ${current}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json

    # Step 2. Read /mnt/sc_nonvol/rfboard_data.json.default
    ${default}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/rfboard_data.json.default

    # Step 3. Read the RFB_DFT section of /card0/amp/sc_amp_cfg.json
    ${cfg}=    IT COMMON - Wait For Dut Json File    /card0/amp/sc_amp_cfg.json
    ${sections}=    Evaluate    sorted($cfg)    modules=builtins
    Log    The sections of /card0/amp/sc_amp_cfg.json are ${sections}
    ${reference}=    Evaluate    $cfg.get('RFB_DFT')    modules=builtins
    Should Be True    $reference is not None    msg=The file /card0/amp/sc_amp_cfg.json of the DUT has no RFB_DFT section, its sections are in the log above

    # Step 4. The three of them have to carry the same version
    ${current_version}=    Evaluate    $current['header']['version'] if 'version' in $current.get('header', {}) else $current.get('version')    modules=builtins
    Should Be True    $current_version is not None    msg=/mnt/sc_nonvol/rfboard_data.json carries no version
    ${default_version}=    Evaluate    $default['header']['version'] if 'version' in $default.get('header', {}) else $default.get('version')    modules=builtins
    Should Be True    $default_version is not None    msg=/mnt/sc_nonvol/rfboard_data.json.default carries no version
    ${reference_version}=    Evaluate    $reference['header']['version'] if 'version' in $reference.get('header', {}) else $reference.get('version')    modules=builtins
    Should Be True    $reference_version is not None    msg=the RFB_DFT section of /card0/amp/sc_amp_cfg.json carries no version
    Log    The versions are ${current_version} (rfboard_data.json), ${default_version} (rfboard_data.json.default) and ${reference_version} (RFB_DFT)
    Should Be Equal As Integers    ${current_version}    ${reference_version}    msg=The configuration of the RF board was not migrated to the version of the default
    Should Be Equal As Integers    ${default_version}    ${reference_version}    msg=The default of the configuration of the RF board does not carry the version of the firmware

    # Step 5. Read /mnt/sc_nonvol/ampapp_data.json
    ${current}=    IT COMMON - Wait For Dut Json File    /mnt/sc_nonvol/ampapp_data.json

    # Step 6. Read /card0/amp/ampapp_data.json.default
    ${default}=    IT COMMON - Wait For Dut Json File    /card0/amp/ampapp_data.json.default

    # Step 7. Both of them have to carry the same version
    ${current_version}=    Evaluate    $current['header']['version'] if 'version' in $current.get('header', {}) else $current.get('version')    modules=builtins
    Should Be True    $current_version is not None    msg=/mnt/sc_nonvol/ampapp_data.json carries no version
    ${default_version}=    Evaluate    $default['header']['version'] if 'version' in $default.get('header', {}) else $default.get('version')    modules=builtins
    Should Be True    $default_version is not None    msg=/card0/amp/ampapp_data.json.default carries no version
    Log    The versions are ${current_version} (ampapp_data.json) and ${default_version} (ampapp_data.json.default)
    Should Be Equal As Integers    ${current_version}    ${default_version}    msg=The configuration of the AMP application was not migrated to the version of the default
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

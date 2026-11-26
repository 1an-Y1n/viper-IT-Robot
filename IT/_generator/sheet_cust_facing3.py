"""The CUST_FACING sheet of the LE IT test template: CF-017 to CF-023.

The "Sercomm CLI" items of the sheet: sc_cli, sc_rfboard_cli, the firmware upgrade.
"""

from writer import C, S

SERCOMM_CLI = "Sercomm CLI"

S(
    "CF-017",
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The mandatory set and get commands of the Sercomm RF board CLI",
    doc="Verify the mandatory set and get commands of sc_rfboard_cli "
        "(User Guide 3.6). Every set is validated with its get command.",
    cases=[
        C(
            "Set and read the attenuation",
            doc=[
                "Step 1. Read the attenuation of the first entry",
                "Step 2. Set it and read it back",
            ],
            tags=["CLI", "WRITE"],
            log="1_attenuation.log",
            body=[
                "${before}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_attenuation 0",
                "${set}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli set_attenuation 2 8.0",
                "${after}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_attenuation 0",
                "Log    ${after}",
                "Should Contain    ${after}    SP_DS_ATT",
            ],
        ),
        C(
            "Set and read the variable tilt",
            doc=[
                "Step 1. Read the tilt of the second entry",
                "Step 2. Set it and read it back",
            ],
            tags=["CLI", "WRITE"],
            log="2_tilt.log",
            body=[
                "${before}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_var_tilt 0",
                "${set}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli set_var_tilt 2 11.7",
                "${after}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_var_tilt 0",
                "Log    ${after}",
                "Should Contain    ${after}    SP_DS_1.2G_VEQ",
            ],
        ),
        C(
            "Set and read the PA current",
            doc=[
                "Step 1. Read the PA current",
                "Step 2. Set it and read it back",
            ],
            tags=["CLI", "WRITE"],
            log="3_pa_current.log",
            body=[
                "${before}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_pa_current 0",
                "${set}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli set_pa_current 1 498.5",
                "${after}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_pa_current 0",
                "Log    ${after}",
                "Should Contain    ${after}    DS_HYBRID_PA_BIAS",
                "Should Contain    ${after}    US_FINAL_PA_BIAS",
            ],
        ),
        C(
            "Read the JXP tilt and the two calibration flags",
            doc=[
                "Step 1. Read the JXP tilt of the RF board",
                "Step 2. Read the two calibration flags",
                "Step 3. Set the NP monitor input and read it back",
            ],
            tags=["CLI", "WRITE"],
            log="4_flags.log",
            body=[
                "${jxp}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_legacy_up_jxp_tilt",
                "Log    ${jxp}",
                "Should Contain    ${jxp}    get_legacy_up_jxp_tilt =",
                "${ignore}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_ignore_np_ds_calib_adj",
                "Log    ${ignore}",
                "Should Contain    ${ignore}    get_ignore_np_ds_calib_adj =",
                "${auto}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_auto_adj_legacy_vatt",
                "Log    ${auto}",
                "Should Contain    ${auto}    get_auto_adj_legacy_vatt =",
                "${monitor}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli set_np_monitor_input us",
                "${input}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_np_monitor_input",
                "Log    ${input}",
                "${back}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli set_np_monitor_input ds",
                "${restored}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_np_monitor_input",
                "Log    ${restored}",
                "Should Contain    ${restored}    downstream",
            ],
        ),
    ],
)

S(
    "CF-018",
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The secondary commands of the Sercomm RF board CLI",
    doc="Exercise the secondary sc_rfboard_cli commands (the board control, "
        "the RF frequency, the raw PA current / attenuation / tilt, the NP DS "
        "adjustment, the EEPROM read, the RF board temperature, the AGC and "
        "FDX US ignore flags and the calibration reset) (User Guide 3.6, 10.8).",
    cases=[
        C(
            "Read the state of the RF board and its frequency",
            doc=[
                "Step 1. Read the state of the RF board",
                "Step 2. Read the RF frequency",
            ],
            tags=["CLI"],
            log="1_board.log",
            body=[
                "${state}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli board_state",
                "${freq}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_rf_frequency",
                "Log    ${state}",
                "Log    ${freq}",
                "Should Contain    ${state}    RF board state: ACTIVE",
                "Should Contain    ${freq}    RF frequency mode is set to",
            ],
        ),
        C(
            "Read the temperature of the RF board",
            doc=[
                "Step 1. Read the temperature of the local sensor and of the three channels",
            ],
            tags=["CLI"],
            log="2_temperature.log",
            body=[
                "${temp}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_rfboard_temperature all",
                "Log    ${temp}",
                "Should Contain    ${temp}    CHANNEL LOCAL",
                "Should Contain    ${temp}    CHANNEL 1",
                "Should Contain    ${temp}    CHANNEL 2",
                "Should Contain    ${temp}    CHANNEL 3",
            ],
        ),
        C(
            "Read the EEPROM partition table and dump a partition",
            doc=[
                "Step 1. Read the partition table",
                "Step 2. Read the first partition into a file",
                "Step 3. Check that the file is there",
            ],
            tags=["CLI", "FILE", "WRITE"],
            log="3_eeprom.log",
            body=[
                "${table}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli eeprom_get_partition_tale",
                "Log    ${table}",
                "Should Contain    ${table}    RFB_DATA",
                "${read}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli eeprom_partition_read 1 /tmp/eeprom_p1.bin    timeout=60",
                "Log    ${read}",
                "${size}=    IT COMMON - Wait For File On Dut    /tmp/eeprom_p1.bin    timeout=60",
                "Should Not Be Equal    ${size}    0",
            ],
        ),
        C(
            "Set and read the AGC and the FDX US ignore flags",
            doc=[
                "Step 1. Set the two flags and read them back",
                "Step 2. Put them back",
            ],
            tags=["CLI", "WRITE"],
            log="4_flags.log",
            body=[
                "${restore_set}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli set_ignore_restore_agc_adj 1",
                "${restore}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_ignore_restore_agc_adj",
                "Should Contain    ${restore}    get_ignore_restore_agc_adj = 1",
                "${reset_set}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli set_ignore_reset_fdx_us 1",
                "${reset}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli get_ignore_reset_fdx_us",
                "Should Contain    ${reset}    get_ignore_reset_fdx_us = 1",
                "${restore_back}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli set_ignore_restore_agc_adj 0",
                "${reset_back}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli set_ignore_reset_fdx_us 0",
            ],
        ),
        C(
            "Run the NP DS attenuation adjustment",
            doc=[
                "Step 1. Run the adjustment",
                "Step 2. Read the result of the adjustment",
            ],
            tags=["CLI", "WRITE"],
            log="5_adjust.log",
            body=[
                "${adjust}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli adjust_np_ds_atts 1.5 35 0    timeout=60",
                "Log    ${adjust}",
                "${result}=    IT COMMON - Run Dut Command And Return    sc_rfboard_cli adjust_np_ds_atts_result",
                "Log    ${result}",
                "Should Contain    ${result}    NP_DS_ATT_BEFORE_LNA",
                "Should Contain    ${result}    NP_DS_ATT_AFTER_LNA",
            ],
        ),
    ],
)

S(
    "CF-019",
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The north AFE target TCP",
    doc="Verify the north AFE target TCP configuration through sc_cli "
        "get and set_np_soc_target_tcp (User Guide 7.2.2).",
    cases=[
        C(
            "Read and set the north AFE target TCP",
            doc=[
                "Step 1. Read the current target TCP",
                "Step 2. Set it to 36 dBmV",
                "Step 3. Read it back",
                "Step 4. Put the original value back",
            ],
            tags=["CLI", "WRITE"],
            log="1_target_tcp.log",
            body=[
                "${before}=    IT COMMON - Run Dut Command And Return    sc_cli get_np_soc_target_tcp",
                "${old}=    IT COMMON - Get Inline Field    ${before}    value",
                "${set}=    IT COMMON - Run Dut Command And Return    sc_cli set_np_soc_target_tcp 36",
                "${after}=    IT COMMON - Run Dut Command And Return    sc_cli get_np_soc_target_tcp",
                "Log    ${after}",
                "IT COMMON - Cli Inline Number Should Equal    ${after}    value    36",
                "${back}=    IT COMMON - Run Dut Command And Return    sc_cli set_np_soc_target_tcp ${old}",
                "${restored}=    IT COMMON - Run Dut Command And Return    sc_cli get_np_soc_target_tcp",
                "IT COMMON - Cli Inline Number Should Equal    ${restored}    value    ${old}",
            ],
        ),
    ],
)

S(
    "CF-020",
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The north AFE backoff",
    doc="Verify the north AFE backoff configuration through sc_cli get and "
        "set_north_afe_back_off (User Guide 10.2).",
    cases=[
        C(
            "Read and set the north AFE backoff",
            doc=[
                "Step 1. Read the current backoff",
                "Step 2. Set it to 16.5 dB",
                "Step 3. Read it back",
                "Step 4. Put the original value back",
            ],
            tags=["CLI", "WRITE"],
            log="1_backoff.log",
            body=[
                "${before}=    IT COMMON - Run Dut Command And Return    sc_cli get_north_afe_back_off",
                "${old}=    IT COMMON - Get Cli Field    ${before}    afe",
                "${set}=    IT COMMON - Run Dut Command And Return    sc_cli set_north_afe_back_off 16.5",
                "${after}=    IT COMMON - Run Dut Command And Return    sc_cli get_north_afe_back_off",
                "Log    ${after}",
                "IT COMMON - Cli Number Should Equal    ${after}    afe    16.5",
                "${back}=    IT COMMON - Run Dut Command And Return    sc_cli set_north_afe_back_off ${old}",
                "${restored}=    IT COMMON - Run Dut Command And Return    sc_cli get_north_afe_back_off",
                "IT COMMON - Cli Number Should Equal    ${restored}    afe    ${old}",
            ],
        ),
    ],
)

S(
    "CF-021",
    bench=True,
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The management IP mode",
    doc="Show the management port IP configuration (User Guide 10.6). The "
        "switch between DHCP and a static address drops the management "
        "connection, so it is a step of the bench procedure and is not done by "
        "the suite.",
    cases=[
        C(
            "Show the management IP configuration",
            doc=[
                "Step 1. Run mgmtip show",
                "Step 2. The answer has to hold the IP mode and the address",
            ],
            tags=["CLI"],
            log="1_mgmtip.log",
            body=[
                "${out}=    IT COMMON - Run Fdx Command And Return    mgmtip show",
                "Log    ${out}",
                "Should Not Be Equal    ${out}    ${EMPTY}",
            ],
        ),
    ],
)

S(
    "CF-022",
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="Enable and disable the AGC",
    doc="Verify the AGC enable and disable through set_asc_config "
        "operationMode and the AGC log output (User Guide 8.4).",
    cases=[
        C(
            "Enable the AGC and check that it runs",
            doc=[
                "Step 1. Set the log level of the AGC to debug",
                "Step 2. Read the AGC and the ASC configuration",
                "Step 3. Set the operation mode to FreeRun",
                "Step 4. Read the ASC configuration back",
                "Step 5. Clear the calibration required flag so that the AGC runs",
                "Step 6. Read the state of the four state machines",
            ],
            tags=["CLI", "WRITE"],
            log="1_enable.log",
            body=[
                "${log}=    IT COMMON - Run Dut Command And Return    sc_log_cli -z 20 -l 7",
                "Log    ${log}",
                "${agc}=    IT COMMON - Run Dut Command And Return    sc_cli get_agc_config",
                "${asc_before}=    IT COMMON - Run Dut Command And Return    sc_cli get_asc_config",
                "${set}=    IT COMMON - Run Dut Command And Return    sc_cli set_asc_config operationMode 1",
                "${asc}=    IT COMMON - Run Dut Command And Return    sc_cli get_asc_config",
                "Should Contain    ${asc}    operationMode = FreeRun",
                "${flag}=    IT COMMON - Run Dut Command And Return    sc_cli get_calib_req_config_flag",
                "Log    ${flag}",
                "${clear}=    IT COMMON - Run Dut Command And Return    sc_cli set_calib_req_config_flag false",
            ] + [
                "${%s}=    IT COMMON - Run Dut Command And Return    sc_cli get_asc_fsm_status %s" % (fsm, fsm)
                for fsm in ["sp_ds", "np_ds", "clipping", "np_us"]
            ] + [
                "FOR    ${fsm}    IN    @{fsms}",
                "    ${state}=    IT COMMON - Get Cli Field    ${${fsm}}    enabled",
                "    Log    ${state}",
                "END",
            ],
            vars=[("fsms", ["sp_ds", "np_ds", "clipping", "np_us"])],
        ),
        C(
            "Disable the AGC and check that it is refused to start",
            doc=[
                "Step 1. Set the operation mode to Disable",
                "Step 2. Try to start the AGC control, it has to be refused",
                "Step 3. Set the log level of the AGC back to info",
            ],
            tags=["CLI", "WRITE"],
            log="2_disable.log",
            body=[
                "${set}=    IT COMMON - Run Dut Command And Return    sc_cli set_asc_config operationMode 0",
                "${asc}=    IT COMMON - Run Dut Command And Return    sc_cli get_asc_config",
                "Should Contain    ${asc}    operationMode = Disable",
                "${start}=    IT COMMON - Run Dut Command And Return    sc_cli set_agc_control start",
                "Log    ${start}",
                "Should Not Contain    ${start}    Success",
                "${log}=    IT COMMON - Run Dut Command And Return    sc_log_cli -z 20 -l 6",
            ],
        ),
    ],
)

S(
    "CF-023",
    bench=True,
    sheet="CUST_FACING",
    area=SERCOMM_CLI,
    comment="The firmware upgrade",
    doc="Upgrade the firmware through the Comcast CLI over HTTP or through the "
        "Broadcom brcmupgrade CLI (User Guide 11.1, 11.2). The upgrade itself "
        "is a step of the bench procedure, so the suite reads the version that "
        "is in place.",
    cases=[
        C(
            "Read the firmware version of the DUT",
            doc=[
                "Step 1. Read the version file of the DUT",
                "Step 2. Read the version through the clish",
                "Step 3. Both have to carry the same software version",
            ],
            tags=["CLI", "FILE"],
            log="1_version.log",
            body=[
                "${file}=    IT COMMON - Run Dut Command And Return    cat /sc_versions.txt",
                "Log    ${file}",
                "${clish}=    IT COMMON - Run Fdx Command And Return    show version",
                "Log    ${clish}",
                "Should Contain    ${clish}    Software Version",
            ],
        ),
    ],
)

import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

from robot import run
from robot.libraries.BuiltIn import BuiltIn

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "IT" / "_generator"))
sys.path.insert(0, str(ROOT / "lib" / "Viper"))
import writer
import sheet_asc  # noqa: F401
import AscTransient


def fake_asc031_command(command):
    state = BuiltIn().get_variable_value("${state}")
    if command == "sc_msc_cli get_msc_controller":
        return f"MSC controller: {state['controller']}"
    if command == "sc_rfboard_cli get_attenuation 0":
        return f"1 => NP_DS_ATT_BETWEEN_LNAS (actual value {state['rf']:.2f} dB)"
    if command.startswith("sc_rfboard_cli set_attenuation 1 "):
        state["rf"] = float(command.split()[-1])
        state["writes"] += 1
        state["controller"] = "NONE"
        return "Success."
    raise AssertionError(f"Unexpected ASC-031 command: {command}")


def fake_asc035_root(command, timeout=15):
    builtin = BuiltIn()
    state = builtin.get_variable_value("${state}")
    scenario = builtin.get_variable_value("${scenario}")
    if command.startswith("mktemp /tmp/it_asc035_"):
        state["backup"] = True
        return "/tmp/it_asc035_abcdefgh"
    if "cmp -s /mnt/sc_nonvol/agc_data.json" in command:
        return "BACKUP_OK"
    if command.startswith("printf 'invalid json"):
        state["data"] = "invalid"
        return "CORRUPTED"
    if "s=$?" in command:
        return "INVALID_JSON"
    if command.startswith("systemctl restart sc-asc"):
        if scenario != "valid":
            return "restart failed"
        state["data"] = "valid"
        return "SC_ASC_RESTART_OK"
    if command.startswith("jq -e . /mnt/sc_nonvol/agc_data.json"):
        return "VALID_JSON"
    if "journalctl" in command:
        return ("Persisting last-temperature baselines during shutdown\n"
                "WriteToFile: successfully wrote /mnt/sc_nonvol/agc_data.json")
    if command.startswith("systemctl stop sc-asc"):
        if scenario == "restore-fails":
            return "restore failed"
        state["data"] = "valid"
        return "AGC_BACKUP_RESTORED"
    if command.startswith("rm -f -- /tmp/it_asc035_"):
        state["backup"] = False
        return "BACKUP_REMOVED"
    raise AssertionError(f"Unexpected ASC-035 root command: {command}")


def fake_interval_command(command):
    state = BuiltIn().get_variable_value("${state}")
    if command == "sc_cli get_asc_config":
        return (f"operationMode = {state['mode']}\ninputInterval = {state['inputInterval']}"
                f"\noutputInterval = {state['outputInterval']}")
    if command == "sc_log_cli":
        return f"Z_ScAgc: {state['level']}"
    if command.startswith("sc_log_cli -z 20 -l "):
        state["level"] = {"6": "INFO", "7": "DEBUG"}[command.split()[-1]]
        return ""
    if command.startswith("sc_cli set_asc_config "):
        key, value = command.split()[-2:]
        state["mode" if key == "operationMode" else key] = (
            {"0": "Disable", "1": "FreeRun", "2": "Monitor"}[value]
            if key == "operationMode" else int(value)
        )
        return ""
    raise AssertionError(f"Unexpected interval command: {command}")


def fake_telemetry_command(command):
    state = BuiltIn().get_variable_value("${state}")
    if command == "systemctl is-active sc-asc":
        return "failed" if state.get("failed") else "active"
    if command == "sc_cli get_agc_config":
        return f"Telemetry persist interval: {state['interval']}"
    if command.startswith("sc_cli set_agc_config 15 "):
        state["interval"] = int(command.split()[-1])
        return "set_agc_config...success"
    raise AssertionError(f"Unexpected telemetry command: {command}")


def fake_telemetry_root(command, timeout=15):
    builtin = BuiltIn()
    state = builtin.get_variable_value("${state}")
    scenario = builtin.get_variable_value("${scenario}")
    if command.startswith("systemctl restart sc-asc"):
        state["restarts"] += 1
        if scenario == "failed-restart":
            state["failed"] = True
            return "Start request repeated too quickly"
        return "SC_ASC_RESTART_OK"
    if command == "systemctl is-active sc-asc":
        return "failed" if state.get("failed") else "active"
    if command.startswith("systemctl reset-failed sc-asc"):
        state["failed"] = False
        return "SC_ASC_RECOVER_OK"
    if command.startswith("stat -c %Y "):
        state["stats"] += 1
        if scenario == "stale-second" and state["stats"] == 3:
            return "160"
        return str(40 + state["stats"] * 60)
    if "Scheduled telemetry persistence completed" in command:
        second = 166 if scenario == "bad-period" else 160
        return (f"[100.000] INFO OnTelemetryTick - Scheduled telemetry persistence completed\n"
                f"[{second}.000] INFO OnTelemetryTick - Scheduled telemetry persistence completed")
    if "journalctl" in command:
        return "Saving telemetry data during shutdown"
    raise AssertionError(f"Unexpected telemetry root command: {command}")


def fake_rf_notify_command(command):
    state = BuiltIn().get_variable_value("${state}")
    if command == "sc_cli asc_calib_snapshot show":
        return "ds_end_frequency_hz: 1218000000 Hz"
    if command == "sc_cli get_asc_config":
        return f"operationMode: {state['mode']}\ninputInterval: 120"
    if command == "sc_cli get_adu_status":
        return "state=1 name=TRACKING"
    if command == "sc_log_cli":
        return f"Z_ScAgc: {state['level']}"
    if command.startswith("sc_log_cli -z 20 -l "):
        state["level"] = {"6": "INFO", "7": "DEBUG"}[command.split()[-1]]
        return ""
    if command.startswith("sc_cli set_asc_config operationMode "):
        state["mode"] = {"0": "Disable", "1": "FreeRun", "2": "Monitor"}[command.split()[-1]]
        return ""
    if command == "sc_cli get_agc_config":
        return f"Rfboard notify interval: {state['notify']}"
    if command.startswith("sc_cli set_agc_config 11 "):
        state["notify"] = int(command.split()[-1])
        return "set_agc_config...success"
    if command == "sc_rfboard_cli get_attenuation 0":
        return "\n".join(
            f"1 => {name} (actual value 1.00 dB) "
            f"[last_set = {2 if state['signal'] and name == 'NP_DS_ATT_BETWEEN_LNAS' else 1}.00 dB, "
            f"config = {2 if state['committed'] and name == 'NP_DS_ATT_BETWEEN_LNAS' else 1}.00 dB]"
            for name in AscTransient._ATTENUATORS
        )
    raise AssertionError(f"Unexpected RF notify command: {command}")


def fake_asc021_command(command):
    builtin = BuiltIn()
    state = builtin.get_variable_value("${state}")
    scenario = builtin.get_variable_value("${scenario}")
    if command == "sc_cli get_asc_config":
        return "operationMode = FreeRun\ninputInterval = 120"
    if command == "sc_cli get_agc_config":
        return f"Track eCM power enable: {state['track']}"
    if command == "sc_cli get_adu_status":
        return "state=1 name=TRACKING"
    if command == "sc_log_cli":
        return f"Z_ScAgc: {state['level']}"
    if command.startswith("sc_log_cli -z 20 -l "):
        state["level"] = {"6": "INFO", "7": "DEBUG"}[command.split()[-1]]
        return ""
    if command.startswith("sc_cli set_agc_config 8 "):
        state["track"] = "true" if command.split()[-1] == "1" else "false"
        if scenario == "set-fails" and state["track"] == "false":
            return "set_agc_config...failed"
        return "set_agc_config...success"
    raise AssertionError(f"Unexpected ASC-021 command: {command}")


def fake_asc021_logs():
    builtin = BuiltIn()
    state = builtin.get_variable_value("${state}")
    scenario = builtin.get_variable_value("${scenario}")
    summary = "sc_asc: [16596.579] INFO LogAgcSummary - [NpDs][TempComp] AGC T=59.2 dT=0.1"
    calculation = "sc_asc: [16716.567] DEBUG CalculateFdxLegacyAtt - TempComp S16 calc= -0.01, no adjustment"
    include = (state["track"] == "false" and scenario != "disabled-bad") or (
        state["track"] == "true" and scenario == "enabled-bad")
    return "\n".join([summary, calculation if include else "", summary])


ASC012_JOURNAL = "\n".join([
    "1970-01-01T00:54:10.859540+00:00 sc_asc: [NpDs][PilotSample] TRANSIENT delta=3.11/3.21/3.17 threshold=0.50",
    "1970-01-01T00:54:17.212852+00:00 sc_asc: [NpDs][Guardrail] TCP_MON ds_tcp",
    "1970-01-01T00:54:23.540533+00:00 sc_asc: [NpDs][Measure] pathloss",
    "1970-01-01T00:54:30.467153+00:00 sc_asc: [NpDs][Adjust] Unified step-adjust: att5 step -0.50, remaining -2.00",
    "1970-01-01T00:54:30.507118+00:00 sc_asc: [NpDs][Adjust] Unified step-adjust: npd_eq step 0.46, remaining 0.00",
    "1970-01-01T00:55:05.593248+00:00 sc_asc: [NpDs][Measure] End of Transient Event - both delta EQ and ATT below threshold",
])


def fake_asc012_command(command):
    builtin = BuiltIn()
    state = builtin.get_variable_value("${state}")
    if command == "sc_cli get_asc_config":
        return f"operationMode = {state['mode']}\ninputInterval = 120"
    if command == "sc_log_cli":
        return f"Z_ScAgc: {state['level']}"
    if command.startswith("sc_log_cli -z 20 -l "):
        state["level"] = {"6": "INFO", "7": "DEBUG"}[command.rsplit(" ", 1)[-1]]
        return ""
    if command == "sc_cli set_asc_config operationMode 1":
        state["mode"] = "FreeRun"
        return ""
    raise AssertionError(f"Unexpected ASC-012 command: {command}")


def fake_asc012_signal():
    builtin = BuiltIn()
    state = builtin.get_variable_value("${state}")
    state["signal_changed"] = True
    if builtin.get_variable_value("${scenario}") == "signal-fails":
        builtin.fail("Simulated signal adapter failure")


def fake_asc012_journal():
    scenario = BuiltIn().get_variable_value("${scenario}")
    return ASC012_JOURNAL.replace("step -0.50", "step -0.51") if scenario == "bad-step" else ASC012_JOURNAL


def fake_asc012_telemetry():
    builtin = BuiltIn()
    scenario = builtin.get_variable_value("${scenario}")
    changed = builtin.get_variable_value("${state}")["signal_changed"]
    timestamp = "1970-01-01T00:54:10Z" if changed and scenario != "stale-telemetry" else "1970-01-01T00:11:42Z"
    path = "asc-telemetry/np-ds-cable-loss-compensation-telemetry/telemetry"
    return [{"updates": [{"Path": f"{path}[timestamp={timestamp}]",
                          "values": {path: {"timestamp": timestamp}}}]}]


def fake_manual_asc_command(command):
    builtin = BuiltIn()
    state = builtin.get_variable_value("${state}")
    item = builtin.get_variable_value("${item}")
    if command == "sc_cli asc_calib_snapshot show":
        fields = dict(next(s for s in writer.SUITES if s["id"] == "ASC-009")["cases"][0]["vars"])["state_fields"]
        return "ds_end_frequency_hz: 1218000000 Hz\n" + "\n".join(f"{field} 10.00 dB" for field in fields)
    if command == "sc_cli get_asc_config":
        return f"operationMode: {state['mode']}\ninputInterval: 120\noutputInterval: 120"
    if command == "sc_log_cli":
        return f"Z_ScAgc: {state['level']}"
    if command.startswith("sc_log_cli -z 20 -l "):
        state["level"] = {"6": "INFO", "7": "DEBUG"}[command.rsplit(" ", 1)[-1]]
        return ""
    if command == "sc_cli set_asc_config operationMode 1":
        state["mode"] = "FreeRun"
        return ""
    if command == "sc_cli get_adu_status":
        return "state=1 name=TRACKING"
    if command == "sc_cli get_snmp_cm_status":
        return "eCM is OPERATIONAL"
    if command == "sc_cli get_agc_config":
        return f"Legacy enable: {state['legacy']}\nTrack eCM power enable: {state['track']}"
    if command.startswith("sc_cli set_agc_config "):
        index, value = command.split()[-2:]
        state["legacy" if index == "3" else "track"] = "true" if value == "1" else "false"
        return "set_agc_config...success"
    if command.startswith("sc_rfboard_cli set_attenuation 2 "):
        state["att"] = float(command.split()[-1])
        state["config"] = state["att"]
        return "Success."
    if command in ("sc_rfboard_cli get_attenuation 0", "sc_rfboard_cli get_var_tilt 0"):
        names = {
            "sc_rfboard_cli get_attenuation 0": (
                "NP_DS_ATT_AFTER_LNA", "NP_DS_ATT_BEFORE_LNA", "NP_DS_ATT_BETWEEN_LNAS",
                "SP_DS_ATT", "US_FDX_IN_ATT", "US_FDX_OUT_ATT",
                "US_LEGACY_ATT_AFTER_LNA", "US_LEGACY_ATT_BEFORE_LNA"),
            "sc_rfboard_cli get_var_tilt 0": (
                "NP_DS_INVERSE_EQ", "NP_DS_VCEQ", "SP_DS_1.2G_VEQ",
                "SP_DS_1.8G_VEQ", "US_FDX_OUT_VCEQ"),
        }[command]
        lines = []
        for name in names:
            value = state["att"] if name == "SP_DS_ATT" else 10.0
            if item == "ASC-013" and name == "NP_DS_ATT_BETWEEN_LNAS" and state["signal"]:
                value = 9.5
            if item == "ASC-014" and name == "NP_DS_VCEQ" and state["bad"]:
                value = 9.0
            lines.append(f"1 => {name} (actual value {value:.2f} dB) [config = {state['config'] if name == 'SP_DS_ATT' else value:.2f} dB]")
        return "\n".join(lines)
    if command.startswith("SYSTEMD_COLORS=0 journalctl"):
        return fake_manual_asc_journal()
    raise AssertionError(f"Unexpected manual ASC command: {command}")


def fake_manual_asc_journal():
    builtin = BuiltIn()
    state = builtin.get_variable_value("${state}")
    item = builtin.get_variable_value("${item}")
    if item == "ASC-013":
        final = "33.80" if state["bad"] else "34.30"
        return "\n".join(["[NpDs][OutRange] Start 1st OutRange handler process...",
                          "[NpDs][OutRange] current NpD TCP is 30.39 (target 34.39)",
                          "[NpDs][OutRange] Adjust NpDs RfComponent",
                          f"[NpDs][OutRange] current NpD TCP is {final} (target 34.39)",
                          "[NpDs][OutRange] SOC Input is adjusted to near AGC boundary."])
    if item == "ASC-014":
        return "[NpDs][Guardrail] Low power conditon. Back to Calibration state!!\nSet ATT/EQ back to calibration state success!!"
    if item == "ASC-015" and state["att"] != 10.0:
        state["att"] = 9.5 if state["bad"] else 10.0
        state["completed"] = True
        return "\n".join(["[SpDs] MSC controller role held by ASC",
                          "[SpDs][PreCheck] DS_Input_TCP", "[SpDs][Measure] SP_DS_CALC",
                          "[SpDs][Adjust] step", "[SpDs][Adjust] Complete SP DS att=1.00 veq=0.00"])
    if item == "ASC-016":
        actual = "0.26" if state["bad"] else "0.25"
        return ASC012_JOURNAL + "\n" + "\n".join([
            "[NpUs] MSC controller role held by ASC",
            f"[NpUs][EcmTrack] ATT adjustment completed: target=0.00, actual={actual} (ATT3)",
            "[NpUs][EcmTrack] ATT adjustment completed: target=0.00, actual=0.00 (ATT6)",
            "[NpUs] MSC controller role released by ASC",
        ])
    return ASC012_JOURNAL


def fake_manual_asc_telemetry():
    state = BuiltIn().get_variable_value("${state}")
    path = "asc-telemetry/sp-ds-cable-loss-compensation-telemetry/telemetry"
    timestamp = "1970-01-01T00:54:10Z" if state["completed"] else "1970-01-01T00:11:42Z"
    value = {"timestamp": timestamp, "pre": {"att-db": 9.0, "tilt-db": 10.0},
             "post": {"att-db": 10.0, "tilt-db": 10.0},
             "derived-delta-att-db": 1.0, "derived-delta-eq-db": 0.0}
    return [{"updates": [{"Path": f"{path}[timestamp={timestamp}]", "values": {path: value}}]}]


def fake_asc009_command(command, timeout=15):
    case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-009")["cases"][0]
    fields = dict(case["vars"])
    scenario = BuiltIn().get_variable_value("${scenario}")
    if command == "sc_cli get_agc_config":
        return "Fdx enable: " + ("false" if scenario == "empty-fdx-disabled" else "true")
    if command == "sc_cli asc_calib_snapshot show":
        lines = ["ds_end_frequency_hz : 1218000000 Hz"]
        lines.extend(f"{name} : 10.00 dBmV" for name in fields["tcp_fields"])
        lines.append("pilot_goertzel : 1 entries")
        lines.append("  165000000 Hz 10.00 dBmV")
        lines.extend(f"{name} 10.00 dB" for name in fields["state_fields"])
        lines.extend(
            f"{name} : {0 if name == 'fdx_path_gain_cal' and scenario.startswith('empty-fdx') else 3} bins"
            for name in fields["bin_fields"]
        )
        return "\n".join(lines)
    if command.startswith("sc_cli asc_calib_snapshot dump "):
        return f"1 bytes written to {command.split()[-1]}"
    raise AssertionError(f"Unexpected DUT command: {command}")


def fake_asc009_root(command, timeout=15):
    builtin = BuiltIn()
    scenario = builtin.get_variable_value("${scenario}")
    case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-009")["cases"][0]
    fields = dict(case["vars"])
    if command.startswith("mktemp "):
        return "/tmp/it_asc009_test1234"
    if command.startswith("jq "):
        summary = {name: 10.0 for name in fields["tcp_fields"]}
        summary["calibration_state"] = {name: 10.0 for name in fields["state_fields"]}
        summary["pilot_goertzel"] = [{"freq": 165000000, "value": 10.0}]
        summary["counts"] = {name: 3 for name in fields["bin_fields"]}
        if scenario == "wrong-bin-count":
            summary["counts"]["pilot_wbfft"] = 2
        elif scenario == "missing-rf-state":
            del summary["calibration_state"][fields["state_fields"][0]]
        elif scenario == "wrong-pilot":
            summary["pilot_goertzel"][0]["value"] = 11.0
        elif scenario.startswith("empty-fdx"):
            summary["counts"]["fdx_path_gain_cal"] = 0
        return json.dumps(summary)
    if command.startswith("rm -f -- "):
        builtin.set_suite_variable("${cleaned}", True)
        return "REMOVED"
    raise AssertionError(f"Unexpected root command: {command}")


def fake_asc010_calibration(view, command, timeout=15):
    builtin = BuiltIn()
    if view != "calibration" or command != "start-calibration auto":
        raise AssertionError(f"Unexpected calibration command: {view}, {command}")
    if not builtin.get_variable_value("${view_entered}"):
        raise AssertionError("Calibration view was not entered")
    result = "FAILURE" if builtin.get_variable_value("${scenario}") == "calibration-fails" else "SUCCESS"
    return "\n".join(
        [f"Progress: STAGE_{stage}" for stage in ("DS1", "DS2", "DS3", "US1")]
        + [f"Result: {result}"]
    )


def fake_asc010_command(command, timeout=15):
    builtin = BuiltIn()
    scenario = builtin.get_variable_value("${scenario}")
    calls = builtin.get_variable_value("${calls}")
    if not builtin.get_variable_value("${view_exited}"):
        raise AssertionError("Calibration view was not exited")
    calls.append(command)
    if command == "sc_cli asc_calib_snapshot show":
        if calls.count(command) == 1:
            return "ds_end_frequency_hz : 0 (no calibration snapshot)" if scenario == "empty-before" else "ds_end_frequency_hz : 1218000000 Hz"
        if scenario == "missing-after":
            return "snapshot data unavailable"
        return "ds_end_frequency_hz : 1218000000 Hz" if scenario == "nonzero-after" else "ds_end_frequency_hz : 0 (no calibration snapshot)"
    if command == "sc_cli asc_calib_snapshot clear":
        return "clear failed" if scenario == "clear-fails" else "asc_calib_snapshot clear done"
    if command == "ls -l /mnt/sc_nonvol/asc_calib_snapshot.json":
        if scenario == "file-present":
            return "-rw-r--r-- 1 root root 100 asc_calib_snapshot.json"
        return "ls: /mnt/sc_nonvol/asc_calib_snapshot.json: No such file or directory"
    raise AssertionError(f"Unexpected DUT command: {command}")


def fake_restore_command(command):
    builtin = BuiltIn()
    state = builtin.get_variable_value("${state}")
    writes = builtin.get_variable_value("${writes}")
    if command == "sc_cli get_asc_config":
        return "\n".join(f"{key} = {value}" for key, value in state.items())
    prefix, key, value = command.rsplit(" ", 2)
    if prefix != "sc_cli set_asc_config":
        raise AssertionError(f"Unexpected command: {command}")
    writes.append(key)
    if key == "inputPowerTransientThreshold" and builtin.get_variable_value("${scenario}") == "set-fails":
        builtin.fail("Simulated restore failure")
    state[key] = {"0": "Disable", "1": "FreeRun", "2": "Monitor"}[value] if key == "operationMode" else value
    return ""


def fake_np_ds_status(command):
    if command != "sc_cli get_asc_fsm_status np_ds":
        raise AssertionError(f"Unexpected command: {command}")
    scenario = BuiltIn().get_variable_value("${scenario}")
    enabled = "false" if scenario == "disabled" else "true"
    stage = "Idle" if scenario in ("idle", "disabled") else "Measure"
    return f"enabled : {enabled}\ncurrent_stage : {stage}\nloop_count : 0"


def fake_boot_id(command):
    if command != "cat /proc/sys/kernel/random/boot_id":
        raise AssertionError(f"Unexpected command: {command}")
    builtin = BuiltIn()
    calls = builtin.get_variable_value("${calls}")
    if builtin.get_variable_value("${scenario}") == "rebooted" and calls >= 2:
        return "22222222-2222-2222-2222-222222222222"
    return "11111111-1111-1111-1111-111111111111"


def fake_persisted_config(path, timeout=5, poll=1):
    scenario = BuiltIn().get_variable_value("${scenario}")
    config = {
        "public_config": {
            "operation_mode": 1,
            "input_interval": 300,
            "input_power_transient_threshold": 0.2,
        },
        "private_config": {
            "fdx_us_att_threshold": 0.5,
            "fdx_us_eq_threshold": 0.5,
            "rfboard_notify_interval": 3600,
        },
    }
    if scenario == "wrong-eq":
        config["private_config"]["fdx_us_eq_threshold"] = 0.3
    elif scenario == "missing-notify":
        del config["private_config"]["rfboard_notify_interval"]
    elif scenario == "wrong-mode":
        config["public_config"]["operation_mode"] = 0
    return config


def fake_persisted_write(command):
    builtin = BuiltIn()
    writes = builtin.get_variable_value("${writes}")
    writes.append(command)
    if "set_agc_config 1 " in command and builtin.get_variable_value("${scenario}") == "set-fails":
        builtin.fail("Simulated AGC write failure")
    return "set_agc_config...success"


def fake_asc002_command(command):
    builtin = BuiltIn()
    state = builtin.get_variable_value("${state}")
    scenario = builtin.get_variable_value("${scenario}")
    if command == "sc_cli get_pab_status":
        return "Completed : Yes"
    if command == "sc_cli get_calib_req_config_flag":
        return "flag: false"
    if command == "sc_cli get_snmp_cm_status":
        return "eCM is OPERATIONAL"
    if command == "sc_cli get_asc_fsm_status np_us":
        return "fsm : NpUs\nenabled : true\nrunning_status : Idle"
    if command == "sc_cli get_agc_config":
        legacy = state["legacy"]
        track = state["track"]
        if scenario == "stale-readback" and state["factory_resets"] == 0:
            legacy = track = "false"
        return f"Legacy enable: {legacy}\nTrack eCM power enable: {track}"
    if command.startswith("sc_cli set_agc_config "):
        _, _, index, value = command.split()
        state["legacy" if index == "3" else "track"] = value == "1" and "true" or "false"
        return "set_agc_config...success"
    if command == "sc_log_cli":
        return f"Z_ScAgc: {state['log_level']}"
    if command == "sc_log_cli -z 20 -l 7":
        state["log_level"] = "DEBUG"
        return "sc_log_cli...success"
    if command.startswith("sc_log_cli -z 20 -l "):
        state["log_level"] = {
            "0": "EMERG", "1": "ALERT", "2": "CRIT", "3": "ERR",
            "4": "WARN", "5": "NOTE", "6": "INFO", "7": "DEBUG",
        }[command.rsplit(" ", 1)[-1]]
        return "sc_log_cli...success"
    raise AssertionError(f"Unexpected ASC-002 DUT command: {command}")


def fake_asc002_root(command):
    if command.startswith("jq -Mce "):
        return '{"legacy_flag":false,"track_ecm_flag":false}'
    raise AssertionError(f"Unexpected ASC-002 root command: {command}")


def fake_asc002_fdx(command):
    state = BuiltIn().get_variable_value("${state}")
    if command == "reset":
        state["normal_reboots"] += 1
        state["boot_id"] = "22222222-2222-2222-2222-222222222222"
        return ""
    if command == "restore factory config":
        state["factory_resets"] += 1
        state["legacy"] = state["track"] = "false"
        state["boot_id"] = "33333333-3333-3333-3333-333333333333"
        return ""
    raise AssertionError(f"Unexpected ASC-002 FDX command: {command}")


def fake_asc002_boot_id():
    return BuiltIn().get_variable_value("${state}")["boot_id"]


def fake_asc002_journal(command, text, timeout=15, interval=1):
    if "after-cursor 'validated-cursor'" not in command:
        raise AssertionError(f"ASC-002 journal query did not use its cursor: {command}")
    return f"{text} (simulated)"


def fake_asc003_command(command):
    state = BuiltIn().get_variable_value("${state}")
    if command == "sc_cli get_pab_status":
        return (
            f"Running Mode : {state['pab_mode']}\n"
            f"Completed : {state['pab_completed']}\n"
            "Current Stage : IDLE\nEnabled : Yes"
        )
    if command == "sc_cli pab_control free_run":
        state["pab_runs"] = int(state["pab_runs"]) + 1
        state["pab_mode"] = "FREERUN"
        state["pab_completed"] = "Yes"
        return "pab_control free_run Success"
    if command == "sc_amphal_cli get_ecm_status":
        return "eCM status = Operational"
    if command == "sc_cli get_calib_req_config_flag":
        return f"flag: {state['calibration_required']}"
    if command == "sc_cli set_calib_req_config_flag false":
        state["calibration_required"] = "false"
        state["flag_clears"] = int(state["flag_clears"]) + 1
        return ""
    if command == "sc_cli get_asc_config":
        return f"operationMode = {state['asc_mode']}"
    if command == "sc_cli set_asc_config operationMode 1":
        state["asc_mode"] = "FreeRun"
        state["fsm_enabled"] = "true"
        return ""
    if command.startswith("sc_cli get_asc_fsm_status "):
        return f"enabled : {state['fsm_enabled']}"
    raise AssertionError(f"Unexpected ASC-003 DUT command: {command}")


def fake_asc003_fdx(command):
    state = BuiltIn().get_variable_value("${state}")
    if command == "show calibration-status":
        status = "ALIGNED" if state["calibrated"] == "true" else "NOT_ALIGNED"
        return "\n".join(
            [f"Stage: {stage}, Status: {status}" for stage in (
                "STAGE_DS1", "STAGE_DS2", "STAGE_DS3", "STAGE_US1"
            )]
            + ["Calibrating: false"]
        )
    if command == "start-calibration auto":
        state["calibration_runs"] = int(state["calibration_runs"]) + 1
        state["calibrated"] = "true"
        return (
            "Progress: STAGE_DS1\nProgress: STAGE_DS2\n"
            "Progress: STAGE_DS3\nProgress: STAGE_US1\nResult: SUCCESS"
        )
    raise AssertionError(f"Unexpected ASC-003 FDX command: {command}")


def fake_telemetry_config(path, timeout=5, poll=1):
    scenario = BuiltIn().get_variable_value("${scenario}")
    return {"private_config": {"telemetry_persist_interval": 86400 if scenario == "stale-file" else 60}}


def fake_fsm_states(command):
    scenario = BuiltIn().get_variable_value("${scenario}")
    fsm = command.rsplit(" ", 1)[-1]
    enabled = "true" if scenario == "one-enabled" and fsm == "sp_ds" else "false"
    stage = "Measure" if scenario == "one-running" and fsm == "np_us" else "Idle"
    return f"enabled : {enabled}\ncurrent_stage : {stage}"


def fake_grpc_asc():
    scenario = BuiltIn().get_variable_value("${scenario}")
    expected = BuiltIn().get_variable_value("${expected}")
    config = dict(expected)
    if scenario == "wrong-grpc":
        config["outputInterval"] = 900
    elif scenario == "missing-enable":
        del config["enable"]
    return {"success": {"status": "SUCCESS"}, "ascConfig": config}


def fake_cli_asc(command):
    scenario = BuiltIn().get_variable_value("${scenario}")
    expected = BuiltIn().get_variable_value("${expected}")
    lines = ["operationMode = FreeRun"]
    for key, value in expected.items():
        if key != "enable":
            lines.append(f"{key} = {900 if scenario == 'wrong-cli' and key == 'outputInterval' else value}")
    return "\n".join(lines)


def fake_asc038_grpc(proto, method, data=""):
    builtin = BuiltIn()
    writes = builtin.get_variable_value("${writes}")
    original = {"enable": 1, "inputInterval": 120}
    if method.endswith("/GetAscConfiguration"):
        return {"success": {"status": "SUCCESS"}, "ascConfig": original}
    if method.endswith("/SetAscConfiguration"):
        writes.append(json.loads(data))
        if len(writes) == 1 and builtin.get_variable_value("${scenario}") == "set-fails":
            return {"success": {"status": "FAILURE"}}
        return {"success": {"status": "SUCCESS"}}
    raise AssertionError(f"Unexpected method: {method}")


def fake_asc030_command(command):
    builtin = BuiltIn()
    state = builtin.get_variable_value("${state}")
    if command == "sc_cli get_asc_config":
        return f"operationMode = {state['mode']}"
    if command == "sc_cli get_asc_fsm_status np_ds":
        state["reads"] += 1
        count = 2 if state["reads"] == 2 and builtin.get_variable_value("${scenario}") == "accumulates" else 1
        return f"loop_count : {count}"
    if command == "sc_cli set_asc_config operationMode 0":
        state["mode"] = "Disable"
        state["disabled"] = True
        return ""
    raise AssertionError(f"Unexpected command: {command}")


class AscSequenceTest(unittest.TestCase):
    def test_pab_gate_returns_to_freerun_after_failed_stop(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-032")["cases"][0]
        for scenario in ("valid", "stop-fails"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                "Suite Teardown    Check State",
                "*** Test Cases ***",
                "PAB gate",
                f"    VAR    ${{scenario}}    {scenario}    scope=SUITE",
                "    VAR    ${state}    ${{{'mode': 'FREERUN', 'completed': 'Yes'}}}    scope=SUITE",
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    IF    $command == 'sc_cli get_asc_config'",
                "        RETURN    operationMode: FreeRun",
                "    ELSE IF    $command == 'sc_cli get_pab_status'",
                "        RETURN    Enabled: Yes\\nCompleted: ${state}[completed]\\nRunning Mode: ${state}[mode]\\nCurrent Stage: IDLE",
                "    ELSE IF    $command == 'sc_cli pab_control stop'",
                "        Set To Dictionary    ${state}    mode=STOP",
                "        IF    $scenario == 'stop-fails'",
                "            RETURN    Failure",
                "        END",
                "    ELSE IF    $command == 'sc_cli pab_control free_run'",
                "        Set To Dictionary    ${state}    mode=FREERUN    completed=No",
                "    ELSE",
                "        Fail    Unexpected command: ${command}",
                "    END",
                "    RETURN    Success",
                "IT COMMON - Wait For Dut Cli Field",
                "    [Arguments]    ${command}    ${field}    ${expected}    ${timeout}    ${interval}",
                "    Should Be Equal    ${state}[completed]    ${expected}",
                "    RETURN    Enabled: Yes\\nCompleted: ${state}[completed]",
                "IT COMMON - Wait For Dut Cli Fields",
                "    [Arguments]    ${command}    ${fields}    ${timeout}    ${interval}",
                "    Set To Dictionary    ${state}    completed=Yes",
                "IT COMMON - Wait For Dut Management Path To Come Back",
                "    [Arguments]    ${timeout}=600    ${interval}=10",
                "    RETURN    0",
                "IT ASC - All FSMs Should Have State",
                "    [Arguments]    ${enabled}",
                "    Should Be Equal    ${{str($state['completed'] == 'Yes').lower()}}    ${enabled}",
                "Wait Until Keyword Succeeds",
                "    [Arguments]    ${timeout}    ${interval}    ${keyword}    @{args}",
                "    Run Keyword    ${keyword}    @{args}",
                "Check State",
                "    Should Be Equal    ${state}[mode]    FREERUN",
                "    Should Be Equal    ${state}[completed]    Yes",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc032.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None, stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_calibration_gate_leaves_required_flag_set_on_failure(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-033")["cases"][0]
        for scenario in ("valid", "calibration-fails"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                "Suite Teardown    Check State",
                "*** Test Cases ***",
                "Calibration gate",
                f"    VAR    ${{scenario}}    {scenario}    scope=SUITE",
                "    VAR    ${state}    ${{{'flag': 'false', 'snapshot': True}}}    scope=SUITE",
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    IF    $command == 'sc_cli get_calib_req_config_flag'",
                "        RETURN    flag: ${state}[flag]",
                "    ELSE IF    $command == 'sc_cli get_asc_config'",
                "        RETURN    operationMode: FreeRun",
                "    ELSE IF    $command == 'sc_cli set_calib_req_config_flag true'",
                "        Set To Dictionary    ${state}    flag=true    snapshot=${FALSE}",
                "        RETURN    ${EMPTY}",
                "    END",
                "    Fail    Unexpected command: ${command}",
                "IT COMMON - Wait For Dut Cli Field",
                "    [Arguments]    ${command}    ${field}    ${expected}    ${timeout}    ${interval}",
                "    Should Be Equal    ${state}[flag]    ${expected}",
                "IT COMMON - Wait For File On Dut",
                "    [Arguments]    ${path}    ${timeout}",
                "    Should Be Equal    ${state}[snapshot]    ${TRUE}",
                "    RETURN    1",
                "IT ASC - Snapshot Should Be Cleared",
                "    Should Be Equal    ${state}[snapshot]    ${FALSE}",
                "IT ASC - All FSMs Should Have State",
                "    [Arguments]    ${enabled}    ${idle}=${FALSE}",
                "    Should Be Equal    ${{str($state['flag'] == 'false').lower()}}    ${enabled}",
                "IT ASC - ADU State Should Be",
                "    [Arguments]    ${state}",
                "    Should Be Equal    ${state}    TRACKING",
                "IT COMMON - Clish Enter View",
                "    [Arguments]    ${command}    ${view}",
                "    No Operation",
                "IT COMMON - Clish Exit View",
                "    [Arguments]    ${view}",
                "    No Operation",
                "IT COMMON - Run Clish View Command And Return",
                "    [Arguments]    ${view}    ${command}    ${timeout}",
                "    IF    $scenario == 'calibration-fails'",
                "        RETURN    Result: FAILURE",
                "    END",
                "    Set To Dictionary    ${state}    flag=false    snapshot=${TRUE}",
                "    RETURN    Progress: STAGE_DS1\\nProgress: STAGE_DS2\\nProgress: STAGE_DS3\\nProgress: STAGE_US1\\nResult: SUCCESS",
                "Wait Until Keyword Succeeds",
                "    [Arguments]    ${timeout}    ${interval}    ${keyword}    @{args}",
                "    Run Keyword    ${keyword}    @{args}",
                "Check State",
                f"    Should Be Equal    ${{state}}[flag]    {'false' if scenario == 'valid' else 'true'}",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc033.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None, stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_mgc_rf_cleanup_restores_or_refuses_other_controllers(self):
        for controller, rf, expected_ok, writes in (
            ("MGC", 3.0, True, 1),
            ("NONE", 3.0, True, 1),
            ("PAB", 3.0, False, 0),
        ):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Check State",
                "*** Test Cases ***",
                "Restore RF",
                "    VAR    ${state}    ${{" + repr({"controller": controller, "rf": rf, "writes": 0}) + "}}    scope=SUITE",
                "    IT ASC - Restore MGC Attenuation And Wait    1.0    300",
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    ${out}=    Fake.Fake Asc031 Command    ${command}",
                "    RETURN    ${out}",
                "Wait Until Keyword Succeeds",
                "    [Arguments]    ${timeout}    ${interval}    ${keyword}    @{args}",
                "    Run Keyword    ${keyword}    @{args}",
                "Check State",
                f"    Should Be Equal As Integers    ${{state}}[writes]    {writes}",
                f"    Should Be Equal As Numbers    ${{state}}[rf]    {1.0 if expected_ok else rf}",
            ]
            with self.subTest(controller=controller), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc031.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None, stdout=output, stderr=output)
                self.assertEqual(status == 0, expected_ok, output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_asc035_recovers_backup_and_preserves_it_on_restore_failure(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-035")["cases"][0]
        for scenario in ("valid", "restart-fails", "restore-fails"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Check State",
                "*** Test Cases ***",
                "Configuration recovery",
                f"    VAR    ${{scenario}}    {scenario}    scope=SUITE",
                "    VAR    ${state}    ${{{'backup': False, 'data': 'valid'}}}    scope=SUITE",
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return Marked",
                "    [Arguments]    ${command}    ${timeout}=15",
                "    ${out}=    Fake.Fake Asc035 Root    ${command}    ${timeout}",
                "    RETURN    ${out}",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    RETURN    ${command} configuration",
                "IT COMMON - Read Journal Cursor",
                "    RETURN    cursor",
                "IT ASC - Service Should Be Active",
                "    No Operation",
                "Wait Until Keyword Succeeds",
                "    [Arguments]    ${timeout}    ${interval}    ${keyword}    @{args}",
                "    Run Keyword    ${keyword}    @{args}",
                "Check State",
                "    IF    $scenario == 'restore-fails'",
                "        Should Be Equal    ${state}[backup]    ${TRUE}",
                "        Should Be Equal    ${state}[data]    invalid",
                "    ELSE",
                "        Should Be Equal    ${state}[backup]    ${FALSE}",
                "        Should Be Equal    ${state}[data]    valid",
                "    END",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc035.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None, stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_clipping_notices_and_new_telemetry(self):
        start = "NOTE [Clip][Np] Clipping Event. Clipping count at NP_DS_AFE is increasing"
        end = "NOTE [Clip][Np] Clipping event over: clip count at NP_DS_AFE no longer increasing"
        AscTransient.validate_clipping_event(start + "\n" + end)
        for logs in (end + "\n" + start, start + "\n" + start + "\n" + end, start):
            with self.subTest(logs=logs), self.assertRaises(AssertionError):
                AscTransient.validate_clipping_event(logs)

        path = "asc-telemetry/np-ds-clipping-telemetry/telemetry"
        def response(timestamp, count=10, delta=2):
            return [{"updates": [{"values": {path: {
                "timestamp": timestamp, "clipping-count": count,
                "clipping-count-delta": delta,
            }}}]}]

        previous = AscTransient.clipping_telemetry_entries(response("1970-01-01T00:00:01Z"))
        AscTransient.validate_new_clipping_telemetry(response("1970-01-01T00:00:02Z"), previous)
        for value in (response("1970-01-01T00:00:01Z"),
                      response("1970-01-01T00:00:02Z", delta=0)):
            with self.subTest(value=value), self.assertRaises(AssertionError):
                AscTransient.validate_new_clipping_telemetry(value, previous)

    def test_near_clipping_warning_matches_configured_guardrail(self):
        warning = "WARN AnnounceAfe - [Clip][Np] NP_DS_AFE is near clipping, avg_backoff=15.41 threshold=18.50 guardrail=2.00"
        AscTransient.validate_near_clipping_warning(warning, 2)
        for logs, guardrail in ((warning, 1), (warning.replace("18.50", "17.50"), 2),
                                (warning.replace("WARN", "INFO"), 2),
                                (warning.replace("avg_backoff=15.41", "avg_backoff=bad"), 2)):
            with self.subTest(logs=logs, guardrail=guardrail), self.assertRaises(AssertionError):
                AscTransient.validate_near_clipping_warning(logs, guardrail)

    def test_simulation_session_is_unique_and_new(self):
        old = "/tmp/asc_sim/record/session_old"
        new = "/tmp/asc_sim/record/session_new"
        self.assertEqual(AscTransient.new_simulation_session(old, old + "\n" + new), new)
        for after in (old, old + "\n" + new + "\n/tmp/asc_sim/record/session_other",
                      old + "\n/tmp/asc_sim/record/session_../../other"):
            with self.subTest(after=after), self.assertRaises(AssertionError):
                AscTransient.new_simulation_session(old, after)

    def test_near_clipping_restores_signal_and_guardrail_after_failure(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-027")["cases"][0]
        for scenario in ("valid", "second-injection-fails", "set-fails"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                "Suite Teardown    Check Restored",
                "*** Test Cases ***",
                "Near clipping flow",
                f"    VAR    ${{scenario}}    {scenario}    scope=SUITE",
                "    VAR    ${state}    ${{{'guardrail': '2', 'signal': False, 'injections': 0}}}    scope=SUITE",
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    Should Be Equal    ${command}    sc_cli get_agc_config",
                "    RETURN    NP Clipping Guardrail: 2",
                "IT ASC - Read Syslog Cursor",
                "    RETURN    cursor",
                "IT ASC EXTERNAL - Induce NP Near Clipping",
                "    ${count}=    Evaluate    $state['injections'] + 1",
                "    Set To Dictionary    ${state}    injections=${count}    signal=${TRUE}",
                "    IF    $scenario == 'second-injection-fails' and $count == 2",
                "        Fail    simulated signal failure",
                "    END",
                "IT ASC EXTERNAL - Restore North Port Signal",
                "    Set To Dictionary    ${state}    signal=${FALSE}",
                "IT ASC - Set NP Clipping Guardrail",
                "    [Arguments]    ${value}",
                "    Set To Dictionary    ${state}    guardrail=${value}",
                "    IF    $scenario == 'set-fails' and str($value) == '1'",
                "        Fail    simulated set failure",
                "    END",
                "IT ASC - Wait For NP Clip Log",
                "    [Arguments]    ${cursor}    ${text}",
                "    ${threshold}=    Evaluate    16.5 + float($state['guardrail'])",
                "    RETURN    WARN AnnounceAfe - [Clip][Np] NP_DS_AFE is near clipping, avg_backoff=15.41 threshold=${threshold} guardrail=${state}[guardrail]",
                "Check Restored",
                "    Should Be Equal As Numbers    ${state}[guardrail]    2",
                "    Should Be Equal    ${state}[signal]    ${FALSE}",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc027.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None, stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_simulation_cleanup_after_record_or_replay_failure(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-025")["cases"][0]
        for scenario in ("valid", "record-fails", "replay-fails"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                "Suite Teardown    Check Restored",
                "*** Test Cases ***",
                "Simulation flow",
                f"    VAR    ${{scenario}}    {scenario}    scope=SUITE",
                "    VAR    ${state}    ${{{'loops': True, 'signal': False, 'sp': False, 'np': False, 'record': False, 'replay': False, 'record_path': '/tmp/original', 'replay_path': '/tmp/replay'}}}    scope=SUITE",
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}    ${timeout}=15",
                "    IF    $command == 'sc_cli get_asc_config'",
                "        RETURN    operationMode: FreeRun\\noutputInterval: 600",
                "    ELSE IF    $command == 'sc_cli asc_sim_status'",
                "        ${mode}=    Evaluate    'record' if $state['record'] else 'normal'",
                "        ${sp}=    Evaluate    'on' if $state['sp'] else 'off'",
                "        ${np}=    Evaluate    'on' if $state['np'] else 'off'",
                "        RETURN    mode: ${mode}\\nrecord_path: ${state}[record_path]\\nreplay_path: ${state}[replay_path]\\ntrace: sp_ds=${sp} np_ds=${np} np_us=off\\nrounds_recorded: 0",
                "    ELSE IF    $command == 'sc_cli get_north_port_status 0'",
                "        RETURN    tcp: 20",
                "    ELSE IF    $command == 'sc_cli set_agc_control stop'",
                "        Set To Dictionary    ${state}    loops=${FALSE}",
                "    ELSE IF    $command == 'sc_cli set_agc_control start'",
                "        Set To Dictionary    ${state}    loops=${TRUE}",
                "    ELSE",
                "        Fail    Unexpected command ${command}",
                "    END",
                "    RETURN    set_agc_control success",
                "IT ASC - All FSMs Should Have State",
                "    [Arguments]    ${enabled}    ${idle}=${FALSE}",
                "    Should Be Equal    ${{str($state['loops']).lower()}}    ${enabled}",
                "IT ASC - List Simulation Sessions",
                "    IF    $state['record_path'] == '/tmp/original'",
                "        RETURN    ${EMPTY}",
                "    END",
                "    RETURN    /tmp/asc_sim/record/session_new",
                "IT ASC EXTERNAL - Set North Port Input Delta",
                "    [Arguments]    ${value}",
                "    Set To Dictionary    ${state}    signal=${TRUE}",
                "IT ASC EXTERNAL - Restore North Port Signal",
                "    Set To Dictionary    ${state}    signal=${FALSE}",
                "IT ASC - Simulation Path Should Be Set",
                "    [Arguments]    ${kind}    ${path}",
                "    Set To Dictionary    ${state}    ${kind}_path=${path}",
                "IT ASC - Simulation Command Should Succeed",
                "    [Arguments]    ${command}    ${expected}",
                "    IF    'trace sp_ds' in $command",
                "        Set To Dictionary    ${state}    sp=${{ $command.endswith('start') }}",
                "    ELSE IF    'trace np_ds' in $command",
                "        Set To Dictionary    ${state}    np=${{ $command.endswith('start') }}",
                "    ELSE IF    'record' in $command",
                "        Set To Dictionary    ${state}    record=${{ $command.endswith('start') }}",
                "        IF    $scenario == 'record-fails' and $command.endswith('start')",
                "            Fail    simulated record start failure",
                "        END",
                "    ELSE IF    'mode stop' in $command",
                "        Set To Dictionary    ${state}    replay=${FALSE}",
                "    END",
                "IT ASC - SP DS Simulation Round Should Be Recorded",
                "    [Arguments]    ${before}",
                "    RETURN    /tmp/asc_sim/record/session_new",
                "IT ASC - Check SP DS Simulation Scenarios",
                "    [Arguments]    ${session}",
                "    No Operation",
                "IT COMMON - Clish Enter View",
                "    [Arguments]    ${command}    ${view}",
                "    No Operation",
                "IT COMMON - Run Clish View Command And Return",
                "    [Arguments]    ${view}    ${command}    ${timeout}=15",
                "    RETURN    Progress: STAGE_DS1\\nProgress: STAGE_DS2\\nProgress: STAGE_DS3\\nProgress: STAGE_US1\\nResult: SUCCESS",
                "IT COMMON - Clish Exit View",
                "    [Arguments]    ${view}",
                "    No Operation",
                "IT ASC - Replay Simulation Scenario",
                "    [Arguments]    ${session}    ${id}    ${fsm}    ${stage}    ${gate}    ${required}",
                "    Set To Dictionary    ${state}    replay=${TRUE}",
                "    IF    $scenario == 'replay-fails'",
                "        Fail    simulated replay failure",
                "    END",
                "    Set To Dictionary    ${state}    replay=${FALSE}",
                "Wait Until Keyword Succeeds",
                "    [Arguments]    ${timeout}    ${interval}    ${keyword}    @{args}",
                "    ${result}=    Run Keyword    ${keyword}    @{args}",
                "    RETURN    ${result}",
                "Check Restored",
                "    Should Be True    $state['loops'] and not $state['signal'] and not $state['sp'] and not $state['np'] and not $state['record'] and not $state['replay']",
                "    Should Be Equal    ${state}[record_path]    /tmp/original",
                "    Should Be Equal    ${state}[replay_path]    /tmp/replay",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc025.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None, stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_asc_log_summary_keyword_writes_test_status(self):
        asc_directory = ROOT / "IT" / "ASC"
        with tempfile.TemporaryDirectory(dir=asc_directory) as temporary_directory:
            temporary_path = Path(temporary_directory)
            robot_file = temporary_path / "summary.robot"
            robot_file.write_text(
                "\n".join(
                    [
                        "*** Test Cases ***",
                        "ASC Log Summary Inherited Teardown Smoke",
                        "    No Operation",
                        "",
                    ]
                ),
                encoding="utf-8",
            )
            result = run(
                str(asc_directory),
                test="ASC Log Summary Inherited Teardown Smoke",
                output=str(temporary_path / "output.xml"),
                log=str(temporary_path / "log.html"),
                report="NONE",
            )

            self.assertEqual(result, 0)
            log_html = (temporary_path / "log.html").read_text(encoding="utf-8")
            self.assertIn(
                "ASC TEST SUMMARY: ASC Log Summary Inherited Teardown Smoke | Result: PASS",
                log_html,
            )

    def test_asc002_runs_reboot_and_factory_cleanup_after_readback_failure(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-002")["cases"][0]
        for scenario in ("valid", "stale-readback"):
            body = [
                line.replace("1800", "1")
                .replace("900s", "1s")
                .replace("timeout=120", "timeout=1")
                .replace("timeout=20", "timeout=1")
                .replace("interval=10", "interval=0.1")
                .replace("interval=5", "interval=0.1")
                .replace("10s", "0.1s")
                for line in case["body"]
            ]
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Check Cleanup",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Exercise ASC-002",
                "    VAR    ${state}    ${{{'legacy': 'true', 'track': 'false', 'log_level': 'INFO', 'boot_id': '11111111-1111-1111-1111-111111111111', 'normal_reboots': 0, 'factory_resets': 0}}}    scope=SUITE",
                *("    " + writer._var_line(name, value) for name, value in case["vars"]),
                *("    " + line for line in body),
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    ${out}=    Fake.Fake Asc002 Command    ${command}",
                "    RETURN    ${out}",
                "IT COMMON - Run Linux Command And Return Marked",
                "    [Arguments]    ${command}",
                "    ${out}=    Fake.Fake Asc002 Root    ${command}",
                "    RETURN    ${out}",
                "IT COMMON - Run Clish Command And Return",
                "    [Arguments]    ${command}    ${timeout}=15    ${log_name}=${EMPTY}    ${prompt}=${NONE}",
                "    ${out}=    Fake.Fake Asc002 Fdx    ${command}",
                "    RETURN    ${out}",
                "IT COMMON - Wait For Dut Cli Fields",
                "    [Arguments]    ${command}    ${fields}    ${timeout}=5    ${interval}=1",
                "    ${out}=    Fake.Fake Asc002 Command    ${command}",
                "    FOR    ${field}    IN    @{fields}",
                "        ${parts}=    Split String    ${field}    separator==    max_split=1",
                "        ${label}=    Get From List    ${parts}    0",
                "        ${expected}=    Get From List    ${parts}    1",
                "        ${actual}=    IT COMMON - Get Cli Field    ${out}    ${label}",
                "        Should Be Equal    ${actual}    ${expected}",
                "    END",
                "    RETURN    ${out}",
                "IT COMMON - Read Journal Cursor",
                "    RETURN    validated-cursor",
                "IT COMMON - Wait For Dut Command Contains",
                "    [Arguments]    ${command}    ${text}    ${timeout}=5    ${interval}=1",
                "    ${out}=    Fake.Fake Asc002 Journal    ${command}    ${text}    ${timeout}    ${interval}",
                "    RETURN    ${out}",
                "IT COMMON - Wait For Dut To Come Back",
                "    [Arguments]    ${timeout}=900    ${interval}=10",
                "    No Operation",
                "IT ASC - Get DUT Boot ID",
                "    ${boot_id}=    Fake.Fake Asc002 Boot ID",
                "    RETURN    ${boot_id}",
                "IT ASC - Confirm DUT Reboot",
                "    [Arguments]    ${before}",
                "    ${after}=    Fake.Fake Asc002 Boot ID",
                "    Should Not Be Equal    ${after}    ${before}",
                "Check Cleanup",
                "    Should Be Equal As Integers    ${state}[normal_reboots]    1",
                "    Should Be Equal As Integers    ${state}[factory_resets]    1",
                "    Should Be Equal    ${state}[legacy]    false",
                "    Should Be Equal    ${state}[track]    false",
                "    Should Be Equal    ${state}[log_level]    INFO",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc002.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())
                if scenario == "signal-fails":
                    self.assertIn("Simulated signal failure", output.getvalue())
                elif scenario == "bad-output":
                    expected = {
                        "ASC-013": "did not approach the boundary",
                        "ASC-014": "differs from calibration",
                        "ASC-015": "did not return to its original normal value",
                        "ASC-016": "ATT3 adjustment differs from target",
                    }
                    self.assertIn(expected[item], output.getvalue())
                if scenario == "stale-readback":
                    self.assertIn("AGC flags did not read back after setting them", output.getvalue())

    def test_asc003_runs_only_missing_pab_and_calibration_prerequisites(self):
        for scenario, initial, expected in (
            (
                "already-ready",
                {
                    "pab_mode": "FREERUN",
                    "pab_completed": "Yes",
                    "calibration_required": "false",
                    "calibrated": "true",
                    "asc_mode": "FreeRun",
                    "fsm_enabled": "true",
                    "pab_runs": 0,
                    "calibration_runs": 0,
                    "flag_clears": 0,
                },
                (0, 0, 0),
            ),
            (
                "needs-prerequisites",
                {
                    "pab_mode": "STOP",
                    "pab_completed": "Yes",
                    "calibration_required": "true",
                    "calibrated": "false",
                    "asc_mode": "Disable",
                    "fsm_enabled": "false",
                    "pab_runs": 0,
                    "calibration_runs": 0,
                    "flag_clears": 0,
                },
                (1, 1, 1),
            ),
        ):
            state_line = writer._var_line("state", initial) + "    scope=SUITE"
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Ensure readiness",
                f"    {state_line}",
                "    IT ASC - Ensure PAB and Calibration Ready",
                f"    Should Be Equal As Integers    ${{state}}[pab_runs]    {expected[0]}",
                f"    Should Be Equal As Integers    ${{state}}[calibration_runs]    {expected[1]}",
                f"    Should Be Equal As Integers    ${{state}}[flag_clears]    {expected[2]}",
                "    Should Be Equal    ${state}[calibration_required]    false",
                "    Should Be Equal    ${state}[asc_mode]    FreeRun",
                "    Should Be Equal    ${state}[fsm_enabled]    true",
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    ${out}=    Fake.Fake Asc003 Command    ${command}",
                "    RETURN    ${out}",
                "IT COMMON - Wait For Dut Cli Fields",
                "    [Arguments]    ${command}    ${fields}    ${timeout}=5    ${interval}=1",
                "    ${out}=    Fake.Fake Asc003 Command    ${command}",
                "    FOR    ${field}    IN    @{fields}",
                "        ${parts}=    Split String    ${field}    separator==    max_split=1",
                "        ${label}=    Get From List    ${parts}    0",
                "        ${expected}=    Get From List    ${parts}    1",
                "        ${actual}=    IT COMMON - Get Cli Field    ${out}    ${label}",
                "        Should Be Equal    ${actual}    ${expected}",
                "    END",
                "    RETURN    ${out}",
                "IT COMMON - Wait For Dut Command Contains",
                "    [Arguments]    ${command}    ${text}    ${timeout}=5    ${interval}=1",
                "    ${out}=    Fake.Fake Asc003 Command    ${command}",
                "    Should Contain    ${out}    ${text}",
                "    RETURN    ${out}",
                "IT COMMON - Clish Enter View",
                "    [Arguments]    ${parent}    ${view}",
                "    No Operation",
                "IT COMMON - Run Clish View Command And Return",
                "    [Arguments]    ${view}    ${command}    ${timeout}=15",
                "    ${out}=    Fake.Fake Asc003 Fdx    ${command}",
                "    RETURN    ${out}",
                "IT COMMON - Clish Exit View",
                "    [Arguments]    ${view}",
                "    No Operation",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc003.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status, 0, output.getvalue())

    def test_fsm_count_failure_still_checks_disable_and_restores_mode(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-030")["cases"][0]
        for scenario in ("accumulates", "resets"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Check Restore",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Check FSM",
                "    VAR    ${state}    ${{{'mode': 'FreeRun', 'reads': 0, 'disabled': False}}}    scope=SUITE",
                *("    " + writer._var_line(name, value) for name, value in case["vars"]),
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    ${out}=    Fake.Fake Asc030 Command    ${command}",
                "    RETURN    ${out}",
                "IT ASC - FSM Status Should Be Valid",
                "    [Arguments]    @{args}",
                "    No Operation",
                "IT ASC - All FSMs Should Have State",
                "    [Arguments]    @{args}",
                "    No Operation",
                "IT ASC - NP DS Should Be Idle",
                "    No Operation",
                "IT ASC - NP DS Should Be Running",
                "    RETURN    current_stage : Measure",
                "IT ASC - Restore Operation Mode",
                "    [Arguments]    ${mode}",
                "    Set To Dictionary    ${state}    mode=${mode}",
                "Check Restore",
                "    Should Be True    $state['disabled']",
                "    Should Be Equal    ${state}[mode]    FreeRun",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc030.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "accumulates", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_grpc_restore_runs_after_set_failure(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-038")["cases"][0]
        for scenario in ("valid", "set-fails"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Check Restore",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "${proto}    asc_config.proto",
                "${get_method}    gnoi.asc_config.v1.AscConfigService/GetAscConfiguration",
                "${set_method}    gnoi.asc_config.v1.AscConfigService/SetAscConfiguration",
                "*** Test Cases ***",
                "Set config",
                "    VAR    @{writes}    scope=SUITE",
                *("    " + writer._var_line(name, value) for name, value in case["vars"]),
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Grpcurl And Return Json",
                "    [Arguments]    ${proto}    ${method}    ${data}=${EMPTY}",
                "    ${out}=    Fake.Fake Asc038 Grpc    ${proto}    ${method}    ${data}",
                "    RETURN    ${out}",
                "IT ASC - Grpc And CLI Configuration Should Equal",
                "    [Arguments]    ${expected}",
                "    No Operation",
                "Check Restore",
                "    Length Should Be    ${writes}    2",
                "    Should Be Equal    ${writes}[1][ascConfig]    ${{{'enable': 1, 'inputInterval': 120}}}",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc038-restore.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_grpc_and_cli_compare_every_configuration_field(self):
        config = {
            "enable": 1, "inputInterval": 120, "outputInterval": 600,
            "clippingInterval": 1, "inputPowerTransientThreshold": 0.5,
            "deltaPilotDiffThreshold": 0.7, "maxPositiveAdjustment": 4,
            "maxNegativeAdjustment": -4, "firstPilotFrequency": 261000000,
            "secondPilotFrequency": 711000000, "thirdPilotFrequency": 903000000,
        }
        for scenario in ("valid", "wrong-grpc", "wrong-cli", "missing-enable"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Check config",
                f"    VAR    ${{expected}}    ${{{{{config!r}}}}}    scope=TEST",
                "    IT ASC - Grpc And CLI Configuration Should Equal    ${expected}",
                "*** Keywords ***",
                "IT COMMON - Grpcurl And Return Json",
                "    [Arguments]    ${proto}    ${method}",
                "    ${out}=    Fake.Fake Grpc Asc",
                "    RETURN    ${out}",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    ${out}=    Fake.Fake Cli Asc    ${command}",
                "    RETURN    ${out}",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "grpc-asc.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())

    def test_all_fsms_must_stop(self):
        for scenario in ("valid", "one-enabled", "one-running"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Check all loops",
                "    IT ASC - All FSMs Should Have State    false    ${TRUE}",
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    ${out}=    Fake.Fake Fsm States    ${command}",
                "    RETURN    ${out}",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "all-fsms.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())

    def test_telemetry_interval_requires_live_and_saved_values(self):
        for scenario in ("valid", "stale-live", "stale-file"):
            live = 86400 if scenario == "stale-live" else 60
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Check interval",
                "    IT ASC - Telemetry Interval Should Equal    60",
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                f"    RETURN    Telemetry persist interval: {live}",
                "IT COMMON - Wait For Dut Json File",
                "    [Arguments]    ${path}    ${timeout}=5    ${poll}=1",
                "    ${out}=    Fake.Fake Telemetry Config    ${path}    ${timeout}    ${poll}",
                "    RETURN    ${out}",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "telemetry.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())

    def test_persisted_configuration_checks_all_sections(self):
        for scenario in ("valid", "wrong-eq", "missing-notify", "wrong-mode"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Check saved values",
                "    IT ASC - Persisted Configuration Should Equal    FreeRun    300    0.2    0.5    0.5    3600",
                "*** Keywords ***",
                "IT COMMON - Wait For Dut Json File",
                "    [Arguments]    ${path}    ${timeout}=5    ${poll}=1",
                "    ${out}=    Fake.Fake Persisted Config    ${path}    ${timeout}    ${poll}",
                "    RETURN    ${out}",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "persisted.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())

    def test_persisted_restore_attempts_all_writes_after_failure(self):
        for scenario in ("valid", "set-fails"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Length Should Be    ${writes}    6",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Restore",
                "    VAR    @{writes}    scope=SUITE",
                "    IT ASC - Set And Verify Persisted Configuration    FreeRun    120    0.5    0.3    0.3    86400",
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    ${out}=    Fake.Fake Persisted Write    ${command}",
                "    RETURN    ${out}",
                "IT ASC - Live Configuration Should Equal",
                "    [Arguments]    @{args}",
                "    No Operation",
                "IT ASC - Persisted Configuration Should Equal",
                "    [Arguments]    @{args}",
                "    No Operation",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "persisted-restore.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_external_signal_suites_are_skipped_and_resolve_keywords(self):
        for item in ("ASC-004", "ASC-005", "ASC-012", "ASC-013", "ASC-014", "ASC-015", "ASC-016", "ASC-019", "ASC-029"):
            spec = next(spec for spec in writer.SUITES if spec["id"] == item)
            manual_cases = [case for case in spec["cases"]
                            if any("IT ASC EXTERNAL -" in line for line in case["body"])]
            self.assertTrue(manual_cases)
            self.assertTrue(all("robot:skip" in case["tags"] for case in manual_cases))
            text = writer.render(spec).replace(
                "Resource    ../__init_resource.robot",
                f"Resource    {ROOT / 'IT' / 'ASC' / '__init_resource.robot'}",
            ).replace("    robot:skip", "")
            with self.subTest(item=item), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "external.robot"
                path.write_text(text)
                output = io.StringIO()
                status = run(str(path), dryrun=True, output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status, 0, output.getvalue())

    def test_interval_log_periods_and_timer_resets(self):
        def loop(times, timer="ArmNpDsTimer", interval=120):
            return "\n".join(f"[{t}] DEBUG {timer} - NP DS loop timer armed: {interval}s" for t in times)

        self.assertFalse(AscTransient.timer_period_observed(loop([10]), "ArmNpDsTimer", 120))
        self.assertTrue(AscTransient.timer_period_observed(loop([10, 50, 170]), "ArmNpDsTimer", 120))
        for times in ([10, 135], [10, 125]):
            self.assertTrue(AscTransient.timer_period_observed(loop(times), "ArmNpDsTimer", 120))
        with self.assertRaises(AssertionError):
            AscTransient.timer_period_observed(loop([10, 136]), "ArmNpDsTimer", 120)
        telemetry = "[10.0] INFO OnTelemetryTick - Scheduled telemetry persistence completed\n"
        self.assertTrue(AscTransient.timer_period_observed(
            telemetry + telemetry.replace("10.0", "75.0"), "OnTelemetryTick", 60))
        for second in ("64.9", "75.1"):
            with self.subTest(second=second), self.assertRaises(AssertionError):
                AscTransient.timer_period_observed(
                    telemetry + telemetry.replace("10.0", second), "OnTelemetryTick", 60)
        with self.assertRaises(AssertionError):
            AscTransient.timer_period_observed("DEBUG ArmNpDsTimer - NP DS loop timer armed: 120s",
                                               "ArmNpDsTimer", 120)

    def test_rf_notify_uses_boot_aligned_deadlines(self):
        first = "[81419.645] DEBUG ArmRfboardNotifyTimer - RF commit period: next end at 81420 s since boot (in 1 s)"
        second = "[81420.650] DEBUG ArmRfboardNotifyTimer - RF commit period: next end at 81450 s since boot (in 30 s)"
        third = "[81450.654] DEBUG ArmRfboardNotifyTimer - RF commit period: next end at 81480 s since boot (in 30 s)"
        self.assertIsNone(AscTransient.rf_notify_cycle_observed(first, 30))
        self.assertEqual(AscTransient.rf_notify_cycle_observed(first + "\n" + second, 30), 81450)
        self.assertEqual(AscTransient.rf_notify_cycle_observed(
            "\n".join((first, second, third)), 30, target=81450), 81480)
        with self.assertRaises(AssertionError):
            AscTransient.rf_notify_cycle_observed(second + "\n" + third.replace("81450.654", "81456.654"), 30)
        nothing = "[81420.646] INFO TryCommitRf - RF commit (commit period ended): nothing adjusted since the last commit"
        with self.assertRaises(AssertionError):
            AscTransient.validate_rf_commit_at_deadline(nothing, 81420)
        with self.assertRaises(AssertionError):
            AscTransient.validate_rf_commit_at_deadline("", 81420)
        AscTransient.validate_rf_commit_at_deadline(
            "[81420.646] INFO TryCommitRf - RF commit (commit period ended): committed", 81420)

    def test_rf_pending_adjustment_must_be_changed_then_committed(self):
        def rf(last_set, config):
            names = AscTransient._ATTENUATORS
            return "\n".join(
                f"1 => {name} (actual value 1.00 dB) [last_set = {last_set if name == 'US_FDX_OUT_ATT' else 1.00:.2f} dB, "
                f"config = {config if name == 'US_FDX_OUT_ATT' else 1.00:.2f} dB]"
                for name in names
            )
        before, pending_log = rf(1, 1), rf(2, 1)
        pending = AscTransient.pending_rf_adjustment(before, pending_log)
        AscTransient.validate_rf_adjustment_committed(pending, rf(2, 2))
        with self.assertRaises(AssertionError):
            AscTransient.pending_rf_adjustment(before, before)
        with self.assertRaises(AssertionError):
            AscTransient.validate_rf_adjustment_committed(pending, pending_log)

    def test_loop_interval_flows_restore_original_state_on_failure(self):
        for item, field, changed in (("ASC-017", "inputInterval", 300), ("ASC-018", "outputInterval", 900)):
            case = next(spec for spec in writer.SUITES if spec["id"] == item)["cases"][0]
            for scenario in ("valid", "bad-period"):
                lines = [
                    "*** Settings ***",
                    f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                    f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                    "Suite Teardown    Check Restored",
                    "*** Test Cases ***",
                    "Interval flow",
                    "    VAR    ${state}    ${{{'mode': 'Monitor', 'level': 'INFO', 'inputInterval': 77, 'outputInterval': 88}}}    scope=SUITE",
                    *("    " + writer._var_line(name, value) for name, value in case["vars"]),
                    *("    " + line for line in case["body"]),
                    "*** Keywords ***",
                    "IT COMMON - Run Linux Command And Return",
                    "    [Arguments]    ${command}    ${timeout}=15",
                    "    ${out}=    Fake.Fake Interval Command    ${command}",
                    "    RETURN    ${out}",
                    "IT ASC - Read Syslog Cursor",
                    "    RETURN    cursor",
                    "IT ASC - Wait For Loop Timer Period",
                    "    [Arguments]    ${cursor}    ${timer}    ${interval}    ${timeout}",
                    f"    Should Be Equal As Integers    ${{state}}[{field}]    ${{interval}}",
                    f"    IF    '{scenario}' == 'bad-period' and int($interval) == {changed}    Fail    Bad period",
                    "Check Restored",
                    "    Should Be Equal    ${state}[mode]    Monitor",
                    "    Should Be Equal    ${state}[level]    INFO",
                    "    Should Be Equal As Integers    ${state}[inputInterval]    77",
                    "    Should Be Equal As Integers    ${state}[outputInterval]    88",
                ]
                with self.subTest(item=item, scenario=scenario), tempfile.TemporaryDirectory() as directory:
                    path = Path(directory) / "interval.robot"
                    path.write_text("\n".join(lines) + "\n")
                    output = io.StringIO()
                    status = run(str(path), output=None, log=None, report=None, stdout=output, stderr=output)
                    self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                    self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_syslog_cursor_detects_rotation_and_truncation(self):
        for scenario in ("valid", "rotated", "truncated", "rotated-during-read"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                "*** Test Cases ***",
                "Cursor flow",
                "    VAR    ${calls}    ${0}    scope=TEST",
                "    ${cursor}=    Create List    100    100",
                "    ${output}=    IT ASC - Read Syslog Since    ${cursor}    ArmNpDsTimer",
                "    Should Contain    ${output}    ArmNpDsTimer",
                "*** Keywords ***",
                "IT ASC - Read Syslog Cursor",
                "    ${calls}=    Evaluate    $calls + 1",
                "    VAR    ${calls}    ${calls}    scope=TEST",
                f"    IF    '{scenario}' == 'rotated' or ('{scenario}' == 'rotated-during-read' and $calls == 2)",
                "        ${current}=    Create List    101    200",
                "    ELSE IF    '" + scenario + "' == 'truncated'",
                "        ${current}=    Create List    100    99",
                "    ELSE",
                "        ${current}=    Create List    100    200",
                "    END",
                "    RETURN    ${current}",
                "IT COMMON - Run Linux Command And Return Marked",
                "    [Arguments]    ${command}",
                "    Should Contain    ${command}    tail -c +101",
                "    RETURN    [10.0] DEBUG ArmNpDsTimer - NP DS loop timer armed: 120s",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "cursor.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None, stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())

    def test_legacy_us_temp_comp_requires_complete_round_and_expected_log(self):
        summary = "sc_asc: [16596.579] INFO LogAgcSummary - [NpDs][TempComp] AGC T=59.2 dT=0.1"
        calculation = "sc_asc: [16716.567] DEBUG CalculateFdxLegacyAtt - TempComp S16 calc= -0.01, no adjustment"
        self.assertFalse(AscTransient.legacy_us_temp_comp_observed(summary, False))
        self.assertTrue(AscTransient.legacy_us_temp_comp_observed(
            "\n".join([summary, calculation, summary]), False))
        self.assertTrue(AscTransient.legacy_us_temp_comp_observed(
            "\n".join([calculation, summary, summary]), True))
        for enabled, logs in ((False, "\n".join([calculation, summary, summary])),
                              (True, "\n".join([summary, calculation, summary]))):
            with self.subTest(enabled=enabled), self.assertRaises(AssertionError):
                AscTransient.legacy_us_temp_comp_observed(logs, enabled)

    def test_asc021_restores_tracking_and_logging_on_failure(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-021")["cases"][0]
        for scenario in ("valid", "valid-original-false", "disabled-bad", "enabled-bad", "set-fails"):
            original = "false" if scenario == "valid-original-false" else "true"
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Check Restored",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Temperature compensation flow",
                "    VAR    ${state}    ${{" + repr({"track": original, "level": "INFO"}) + "}}    scope=SUITE",
                *("    " + writer._var_line(name, value) for name, value in case["vars"]),
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}    ${timeout}=15",
                "    ${out}=    Fake.Fake Asc021 Command    ${command}",
                "    RETURN    ${out}",
                "IT COMMON - Wait For Dut Cli Field",
                "    [Arguments]    ${command}    ${field}    ${expected}    ${timeout}    ${interval}",
                "    Should Be Equal    ${state}[track]    ${expected}",
                "IT ASC - Read Syslog Cursor",
                "    RETURN    cursor",
                "IT ASC - Read Syslog Since",
                "    [Arguments]    ${cursor}    ${marker}",
                "    ${out}=    Fake.Fake Asc021 Logs",
                "    RETURN    ${out}",
                "IT ASC - NP DS Should Be Idle",
                "    No Operation",
                "Wait Until Keyword Succeeds",
                "    [Arguments]    ${timeout}    ${interval}    ${keyword}    @{args}",
                "    Run Keyword    ${keyword}    @{args}",
                "Sleep",
                "    [Arguments]    ${duration}",
                "    No Operation",
                "Check Restored",
                f"    Should Be Equal    ${{state}}[track]    {original}",
                "    Should Be Equal    ${state}[level]    INFO",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc021.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None, stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario.startswith("valid"), output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_telemetry_period_and_restore_flow(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-020")["cases"][0]
        for scenario in ("valid", "bad-period", "stale-second", "failed-restart"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Check Restored",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Telemetry flow",
                "    VAR    ${state}    ${{{'interval': 86400, 'stats': 0, 'restarts': 0}}}    scope=SUITE",
                "    VAR    ${SSH_DUT_IT}    dummy",
                "    VAR    ${case_name}    ASC-020",
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}    ${timeout}=15",
                "    ${out}=    Fake.Fake Telemetry Command    ${command}",
                "    RETURN    ${out}",
                "IT COMMON - Run Linux Command And Return Marked",
                "    [Arguments]    ${command}    ${timeout}=15",
                "    ${out}=    Fake.Fake Telemetry Root    ${command}    ${timeout}",
                "    RETURN    ${out}",
                "IT COMMON - Read Journal Cursor",
                "    RETURN    cursor",
                "IT COMMON - Wait For Dut Command Contains",
                "    [Arguments]    ${command}    ${text}    ${timeout}    ${interval}",
                "    RETURN    ${text}",
                "IT ASC - Telemetry Interval Should Equal",
                "    [Arguments]    ${expected}",
                "    Should Be Equal As Integers    ${state}[interval]    ${expected}",
                "Wait Until Keyword Succeeds",
                "    [Arguments]    ${timeout}    ${interval}    ${keyword}    @{args}",
                "    Run Keyword    ${keyword}    @{args}",
                "SSH_IT_ROOT.Close",
                "    No Operation",
                "SSH_IT_ROOT.Connect",
                "    [Arguments]    &{kwargs}",
                "    No Operation",
                "Sleep",
                "    [Arguments]    ${duration}",
                "    No Operation",
                "Check Restored",
                "    Should Be Equal As Integers    ${state}[interval]    86400",
                "    Should Be True    not $state.get('failed', False)",
                f"    Should Be Equal As Integers    ${{state}}[restarts]    {2 if scenario == 'valid' else 1}",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "telemetry.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None, stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_rf_notify_flow_restores_state_on_failure(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-019")["cases"][0]
        for scenario in ("valid", "bad-commit", "signal-fails"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC_External.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Check Restored",
                "*** Test Cases ***",
                "RF notify flow",
                "    VAR    ${state}    ${{{'mode': 'Monitor', 'level': 'INFO', 'notify': 86400, 'signal': False, 'committed': False}}}    scope=SUITE",
                *("    " + writer._var_line(name, value) for name, value in case["vars"]),
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}    ${timeout}=15",
                "    ${out}=    Fake.Fake Rf Notify Command    ${command}",
                "    RETURN    ${out}",
                "IT COMMON - Run Linux Command And Return Marked",
                "    [Arguments]    ${command}    ${timeout}=15",
                "    RETURN    1300",
                "IT ASC - Read Syslog Cursor",
                "    RETURN    cursor",
                "IT ASC - Read Syslog Since",
                "    [Arguments]    ${cursor}    ${marker}",
                "    RETURN    [1800.500] INFO TryCommitRf - RF commit (commit period ended): committed",
                "IT ASC - NP DS Should Be Idle",
                "    No Operation",
                "IT ASC - Wait For Transient End In Syslog",
                "    [Arguments]    ${cursor}    ${timeout}",
                "    No Operation",
                "IT ASC - Wait For RF Notify Cycle",
                "    [Arguments]    ${cursor}    ${interval}    ${timeout}    ${target}=${NONE}",
                "    IF    $target is not None",
                f"        Set To Dictionary    ${{state}}    committed=${{{'FALSE' if scenario == 'bad-commit' else 'TRUE'}}}",
                "        RETURN    2700",
                "    END",
                "    RETURN    1800",
                "IT ASC EXTERNAL - Set North Port Input Delta",
                "    [Arguments]    ${delta}",
                "    Set To Dictionary    ${state}    signal=${TRUE}",
                f"    IF    '{scenario}' == 'signal-fails'    Fail    Simulated signal failure",
                "IT ASC EXTERNAL - Restore North Port Signal",
                "    Set To Dictionary    ${state}    signal=${FALSE}",
                "Wait Until Keyword Succeeds",
                "    [Arguments]    ${timeout}    ${interval}    ${keyword}    @{args}",
                "    ${result}=    Run Keyword    ${keyword}    @{args}",
                "    RETURN    ${result}",
                "Check Restored",
                "    Should Be Equal    ${state}[mode]    Monitor",
                "    Should Be Equal    ${state}[level]    INFO",
                "    Should Be Equal As Integers    ${state}[notify]    86400",
                "    Should Be True    not $state['signal']",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "rf-notify.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None, stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_asc013_out_of_range_checks_boundary_and_rf_change(self):
        journal = "\n".join([
            "[NpDs][OutRange] Start 1st OutRange handler process...",
            "[NpDs][OutRange] current NpD TCP is 30.39 (target 34.39)",
            "[NpDs][OutRange] Adjust NpDs RfComponent, delta_att=-0.50 delta_veq=0.50",
            "[NpDs][OutRange] current NpD TCP is 34.30 (target 34.39)",
            "[NpDs][OutRange] SOC Input is adjusted to near AGC boundary.",
        ])
        AscTransient.validate_out_of_range_round(journal)
        for bad in (journal.replace("34.30 (target", "33.80 (target"),
                    journal.replace("Adjust NpDs RfComponent", "no adjustment"),
                    journal.replace("Start 1st OutRange handler process", "no start")):
            with self.subTest(journal=bad), self.assertRaises(AssertionError):
                AscTransient.validate_out_of_range_round(bad)
        att = "\n".join(f"{i} => {name} (actual value 1.00 dB)" for i, name in enumerate(
            ("NP_DS_ATT_AFTER_LNA", "NP_DS_ATT_BEFORE_LNA", "NP_DS_ATT_BETWEEN_LNAS"), 1))
        tilt = "1 => NP_DS_INVERSE_EQ (actual value 1.00 dB)\n2 => NP_DS_VCEQ (actual value 1.00 dB)"
        AscTransient.validate_np_ds_rf_changed(att, tilt, att, tilt.replace("2 => NP_DS_VCEQ (actual value 1.00", "2 => NP_DS_VCEQ (actual value 1.50"))
        with self.assertRaises(AssertionError):
            AscTransient.validate_np_ds_rf_changed(att, tilt, att, tilt)

    def test_asc014_restored_rf_state_matches_calibration(self):
        fields = [
            ("np_ds_att_after_lna_attenuation_db", "NP_DS_ATT_AFTER_LNA", "att"),
            ("np_ds_att_before_lna_attenuation_db", "NP_DS_ATT_BEFORE_LNA", "att"),
            ("np_ds_att_between_lnas_attenuation_db", "NP_DS_ATT_BETWEEN_LNAS", "att"),
            ("sp_ds_att_attenuation_db", "SP_DS_ATT", "att"),
            ("us_fdx_in_att_attenuation_db", "US_FDX_IN_ATT", "att"),
            ("us_fdx_out_att_attenuation_db", "US_FDX_OUT_ATT", "att"),
            ("us_legacy_att_after_lna_attenuation_db", "US_LEGACY_ATT_AFTER_LNA", "att"),
            ("us_legacy_att_before_lna_attenuation_db", "US_LEGACY_ATT_BEFORE_LNA", "att"),
            ("np_ds_inverse_eq_tilt_db", "NP_DS_INVERSE_EQ", "tilt"),
            ("np_ds_vceq_tilt_db", "NP_DS_VCEQ", "tilt"),
            ("sp_ds_1p2g_veq_tilt_db", "SP_DS_1.2G_VEQ", "tilt"),
            ("sp_ds_1p8g_veq_tilt_db", "SP_DS_1.8G_VEQ", "tilt"),
            ("us_fdx_out_vceq_tilt_db", "US_FDX_OUT_VCEQ", "tilt"),
        ]
        snapshot = "\n".join(f"  {field}  10.00 dB" for field, _, _ in fields)
        attenuation = "\n".join(f"1 => {name} (actual value 10.00 dB)" for _, name, kind in fields if kind == "att")
        tilt = "\n".join(f"1 => {name} (actual value 10.00 dB)" for _, name, kind in fields if kind == "tilt")
        AscTransient.validate_calibration_rf_state(snapshot, attenuation, tilt)
        with self.assertRaises(AssertionError):
            AscTransient.validate_calibration_rf_state(snapshot, attenuation.replace("SP_DS_ATT (actual value 10.00", "SP_DS_ATT (actual value 10.50"), tilt)
        with self.assertRaises(AssertionError):
            AscTransient.validate_calibration_rf_state(snapshot.replace("np_ds_vceq_tilt_db", "missing"), attenuation, tilt)

    def test_asc015_sp_ds_round_and_telemetry(self):
        journal = "\n".join([
            "[SpDs] MSC controller role held by ASC",
            "[SpDs][PreCheck] DS_Input_TCP",
            "[SpDs][Measure] SP_DS_CALC att=1.05 veq=0.12",
            "[SpDs][Adjust] dblCurAttAdjNdp = 0.50",
            "[SpDs][Adjust] Complete SP DS att=1.05 veq=0.12",
        ])
        AscTransient.validate_sp_ds_round(journal)
        with self.assertRaises(AssertionError):
            AscTransient.validate_sp_ds_round(journal.replace("[SpDs][Measure]", "[SpDs][Other]"))
        path = "asc-telemetry/sp-ds-cable-loss-compensation-telemetry/telemetry"
        def response(timestamp):
            return [{"updates": [{"Path": f"{path}[timestamp={timestamp}]",
                                  "values": {path: {"timestamp": timestamp,
                                                    "pre": {"att-db": 17.446896, "tilt-db": 11.579827},
                                                    "post": {"att-db": 18.5, "tilt-db": 11.7},
                                                    "derived-delta-att-db": 1.053104,
                                                    "derived-delta-eq-db": 0.120173}}}]}]
        previous = AscTransient.cable_loss_timestamps(response("1970-01-01T02:25:00Z"), "sp-ds")
        AscTransient.validate_new_sp_ds_cable_loss_telemetry(response("1970-01-01T02:26:57Z"), previous)
        with self.assertRaises(AssertionError):
            AscTransient.validate_new_sp_ds_cable_loss_telemetry(response("1970-01-01T02:25:00Z"), previous)
        invalid = response("1970-01-01T02:26:57Z")
        invalid[0]["updates"][0]["values"][path]["derived-delta-att-db"] = 0.0
        with self.assertRaises(AssertionError):
            AscTransient.validate_new_sp_ds_cable_loss_telemetry(invalid, previous)
        output = "2 => SP_DS_ATT (actual value 18.50 dB) [config = 18.50 dB]"
        self.assertEqual(AscTransient.rf_component_value(output, "SP_DS_ATT"), 18.5)
        self.assertEqual(AscTransient.rf_component_value(output, "SP_DS_ATT", "config"), 18.5)

    def test_asc016_np_us_round_tolerance_and_order(self):
        journal = "\n".join([
            "[NpDs][Measure] End of Transient Event",
            "[NpUs] MSC controller role held by ASC",
            "[NpUs][EcmTrack] ATT adjustment completed: target=0.00, actual=0.25 (ATT3)",
            "[NpUs][EcmTrack] ATT adjustment completed: target=1.00, actual=0.75 (ATT6)",
            "[NpUs] MSC controller role released by ASC",
        ])
        AscTransient.validate_np_us_ecm_track(journal)
        for bad in (journal.replace("actual=0.25", "actual=0.26"),
                    journal.replace("(ATT6)", "(ATT5)"),
                    journal.replace("End of Transient Event", "other event"),
                    journal.replace("role released by ASC", "still running")):
            with self.subTest(journal=bad), self.assertRaises(AssertionError):
                AscTransient.validate_np_us_ecm_track(bad)

    def test_manual_asc_flows_restore_state_on_success_and_failure(self):
        for item in ("ASC-013", "ASC-014", "ASC-015", "ASC-016"):
            case = next(spec for spec in writer.SUITES if spec["id"] == item)["cases"][0]
            for scenario in ("valid", "bad-output", "signal-fails"):
                lines = [
                    "*** Settings ***",
                    f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                    f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC_External.resource'}",
                    f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                    "Suite Teardown    Check Restored",
                    "*** Variables ***",
                    f"${{item}}    {item}",
                    f"${{scenario}}    {scenario}",
                    "*** Test Cases ***",
                    "Manual flow",
                    "    VAR    ${state}    ${{" + repr({
                        "mode": "Monitor", "level": "INFO", "legacy": "false", "track": "false",
                        "att": 10.0, "config": 10.0, "signal": False, "ecm": False,
                        "completed": False, "bad": scenario == "bad-output",
                    }) + "}}    scope=SUITE",
                    *("    " + writer._var_line(name, value) for name, value in case["vars"]),
                    *("    " + line for line in case["body"]),
                    "*** Keywords ***",
                    "IT COMMON - Run Linux Command And Return",
                    "    [Arguments]    ${command}    ${timeout}=15",
                    "    ${out}=    Fake.Fake Manual Asc Command    ${command}",
                    "    RETURN    ${out}",
                    "IT COMMON - Read Journal Cursor",
                    "    RETURN    cursor",
                    "IT COMMON - Wait For Dut Command Contains",
                    "    [Arguments]    ${command}    ${text}    ${timeout}    ${interval}",
                    "    IF    $command == 'sc_cli get_adu_status'",
                    "        RETURN    ${text}",
                    "    END",
                    "    ${out}=    Fake.Fake Manual Asc Journal",
                    "    Should Contain    ${out}    ${text}",
                    "    RETURN    ${out}",
                    "IT COMMON - Wait For Dut Cli Fields",
                    "    [Arguments]    ${command}    ${fields}    ${timeout}    ${interval}",
                    "    Should Be Equal    ${state}[legacy]    true",
                    "    Should Be Equal    ${state}[track]    true",
                    "IT COMMON - Wait For Dut Cli Field",
                    "    [Arguments]    ${command}    ${key}    ${expected}    ${timeout}    ${interval}",
                    "    Should Be Equal    ${expected}    Idle",
                    "IT COMMON - Gnmi Get And Return",
                    "    [Arguments]    ${path}",
                    "    ${response}=    Fake.Fake Manual Asc Telemetry",
                    "    RETURN    ${response}",
                    "IT ASC - NP DS Should Be Idle",
                    "    No Operation",
                    "IT ASC - Restore Operation Mode",
                    "    [Arguments]    ${mode}",
                    "    Set To Dictionary    ${state}    mode=${mode}",
                    "IT ASC EXTERNAL - Set North Port Input Delta",
                    "    [Arguments]    ${delta}",
                    "    Set To Dictionary    ${state}    signal=${TRUE}",
                    "    IF    $scenario == 'signal-fails'    Fail    Simulated signal failure",
                    "IT ASC EXTERNAL - Restore North Port Signal",
                    "    Set To Dictionary    ${state}    signal=${FALSE}",
                    "IT ASC EXTERNAL - Deviate ECM TX Power",
                    "    Set To Dictionary    ${state}    ecm=${TRUE}",
                    "IT ASC EXTERNAL - Restore ECM TX Power",
                    "    Set To Dictionary    ${state}    ecm=${FALSE}",
                    "Wait Until Keyword Succeeds",
                    "    [Arguments]    ${timeout}    ${interval}    ${keyword}    @{args}",
                    "    Run Keyword    ${keyword}    @{args}",
                    "Sleep",
                    "    [Arguments]    ${duration}",
                    "    No Operation",
                    "Check Restored",
                    "    Should Be Equal    ${state}[mode]    Monitor",
                    "    Should Be Equal    ${state}[level]    INFO",
                    "    Should Be Equal    ${state}[legacy]    false",
                    "    Should Be Equal    ${state}[track]    false",
                    "    Should Be Equal As Numbers    ${state}[config]    10.0",
                    "    Should Be True    not $state['signal'] and not $state['ecm']",
                ]
                with self.subTest(item=item, scenario=scenario), tempfile.TemporaryDirectory() as directory:
                    path = Path(directory) / "manual-asc.robot"
                    path.write_text("\n".join(lines) + "\n")
                    output = io.StringIO()
                    status = run(str(path), output=None, log=None, report=None,
                                 stdout=output, stderr=output)
                    self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                    self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_asc012_transient_round_validation(self):
        AscTransient.validate_np_ds_transient_round(ASC012_JOURNAL)
        for journal in (
            ASC012_JOURNAL.replace("3.11/3.21/3.17", "0.50/0.49/0.01"),
            ASC012_JOURNAL.replace("[NpDs][Guardrail]", "[Other][Guardrail]"),
            ASC012_JOURNAL.replace("[NpDs][Measure] pathloss", "[NpDs][Adjust] pathloss"),
            ASC012_JOURNAL.replace("step -0.50", "step -0.51"),
            ASC012_JOURNAL.replace("step 0.46", "step invalid"),
            ASC012_JOURNAL.replace("End of Transient Event", "unfinished"),
        ):
            with self.subTest(journal=journal), self.assertRaises(AssertionError):
                AscTransient.validate_np_ds_transient_round(journal)
    def test_asc012_telemetry_requires_a_new_timestamp(self):
        path = "asc-telemetry/np-ds-cable-loss-compensation-telemetry/telemetry"
        def response(*timestamps):
            return [{"updates": [{"Path": f"{path}[timestamp={timestamp}]",
                                  "values": {path: {"timestamp": timestamp}}}
                                 for timestamp in timestamps]}]
        previous = AscTransient.np_ds_cable_loss_timestamps(response("1970-01-01T00:11:42Z"))
        AscTransient.validate_new_np_ds_cable_loss_telemetry(
            response("1970-01-01T00:11:42Z", "1970-01-01T00:54:10Z"), previous
        )
        for value in (response(), response("1970-01-01T00:11:42Z"), "gNMI error",
                      [{"updates": [{"values": {path: {}}}]}]):
            with self.subTest(response=value), self.assertRaises(AssertionError):
                AscTransient.validate_new_np_ds_cable_loss_telemetry(value, previous)

    def test_asc012_simulated_flow_restores_state(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-012")["cases"][0]
        for scenario in ("valid", "bad-step", "stale-telemetry", "signal-fails"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Check Restored",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Transient",
                "    VAR    ${state}    ${{{'mode': 'Monitor', 'level': 'INFO', 'signal_changed': False, 'signal_restored': False}}}    scope=SUITE",
                *("    " + writer._var_line(name, value) for name, value in case["vars"]),
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    ${out}=    Fake.Fake Asc012 Command    ${command}",
                "    RETURN    ${out}",
                "IT ASC - ADU State Should Be",
                "    [Arguments]    ${expected}",
                "    Should Be Equal    ${expected}    TRACKING",
                "IT ASC - NP DS Should Be Idle",
                "    No Operation",
                "IT COMMON - Read Journal Cursor",
                "    RETURN    cursor",
                "IT ASC EXTERNAL - Set North Port Input Delta",
                "    [Arguments]    ${delta}",
                "    Should Be Equal    ${delta}    -3",
                "    Fake.Fake Asc012 Signal",
                "IT ASC EXTERNAL - Restore North Port Signal",
                "    Set To Dictionary    ${state}    signal_restored=${TRUE}",
                "IT ASC - Restore Operation Mode",
                "    [Arguments]    ${mode}",
                "    Set To Dictionary    ${state}    mode=${mode}",
                "IT COMMON - Wait For Dut Command Contains",
                "    [Arguments]    ${command}    ${text}    ${timeout}    ${interval}",
                "    ${out}=    Fake.Fake Asc012 Journal",
                "    Should Contain    ${out}    ${text}",
                "    RETURN    ${out}",
                "IT COMMON - Gnmi Get And Return",
                "    [Arguments]    ${path}",
                "    Should Be Equal    ${path}    asc-telemetry/np-ds-cable-loss-compensation-telemetry/telemetry[timestamp=*]",
                "    ${response}=    Fake.Fake Asc012 Telemetry",
                "    RETURN    ${response}",
                "Wait Until Keyword Succeeds",
                "    [Arguments]    ${timeout}    ${interval}    ${keyword}    @{args}",
                "    Run Keyword    ${keyword}    @{args}",
                "Check Restored",
                "    Should Be Equal    ${state}[mode]    Monitor",
                "    Should Be Equal    ${state}[level]    INFO",
                "    Should Be True    $state['signal_changed'] and $state['signal_restored']",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc012.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_asc005_checks_att0_value_change_after_input_interval(self):
        spec = next(spec for spec in writer.SUITES if spec["id"] == "ASC-005")
        body = "\n".join(spec["cases"][0]["body"])

        self.assertEqual(body.count("sc_rfboard_cli get_attenuation 0"), 2)
        self.assertIn("NP_DS_ATT_BETWEEN_LNAS", body)
        self.assertIn("IT ASC EXTERNAL - Set North Port Input Delta", body)
        self.assertIn("Sleep    ${interval}s", body)
        self.assertIn("Should Not Be Equal As Numbers", body)
        self.assertNotIn("Get Inline Values", body)
        self.assertNotIn("last_set", body)
        self.assertNotIn("journalctl", body)

    def test_asc006_is_automated_and_restores_free_run(self):
        spec = next(spec for spec in writer.SUITES if spec["id"] == "ASC-006")

        for case in spec["cases"]:
            self.assertNotIn("robot:skip", case["tags"])
            self.assertNotIn("MANUAL_BENCH", case["tags"])
            body = "\n".join(case["body"])
            self.assertIn("IT ASC - Restore Operation Mode    FreeRun", body)

        first_body = "\n".join(spec["cases"][0]["body"])
        self.assertIn("operationMode 0", first_body)
        self.assertIn("operationMode 1", first_body)
        self.assertIn("sc_cli get_adu_status", first_body)

        second_body = "\n".join(spec["cases"][1]["body"])
        self.assertIn("operationMode 2", second_body)
        self.assertIn("operationMode 0", second_body)
        self.assertIn("operationMode 1", second_body)

    def run_asc009(self, scenario):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-009")["cases"][0]
        lines = [
            "*** Settings ***",
            f"Resource    {ROOT / 'resource' / 'Common' / 'IT_Common.resource'}",
            f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
            "Suite Teardown    Should Be True    ${cleaned}",
            "*** Variables ***",
            f"${{scenario}}    {scenario}",
            "${cleaned}    ${FALSE}",
            "*** Test Cases ***",
            "Snapshot dump",
            *("    " + writer._var_line(name, value) for name, value in case["vars"]),
            *("    " + line for line in case["body"]),
            "*** Keywords ***",
            "IT COMMON - Run Linux Command And Return",
            "    [Arguments]    ${command}    ${timeout}=15",
            "    ${out}=    Fake.Fake Asc009 Command    ${command}    ${timeout}",
            "    RETURN    ${out}",
            "IT COMMON - Run Linux Command And Return Marked",
            "    [Arguments]    ${command}    ${timeout}=15",
            "    ${out}=    Fake.Fake Asc009 Root    ${command}    ${timeout}",
            "    RETURN    ${out}",
        ]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "asc009.robot"
            path.write_text("\n".join(lines) + "\n")
            output = io.StringIO()
            status = run(str(path), output=None, log=None, report=None,
                         stdout=output, stderr=output)
            return status, output.getvalue()

    def test_snapshot_dump_compares_contents_and_cleans_up(self):
        for scenario in ("valid", "wrong-bin-count", "missing-rf-state", "wrong-pilot",
                         "empty-fdx-disabled", "empty-fdx-enabled"):
            with self.subTest(scenario=scenario):
                status, output = self.run_asc009(scenario)
                self.assertEqual(status == 0, scenario in ("valid", "empty-fdx-disabled"), output)
                self.assertNotIn("Suite teardown failed", output)

    def test_asc010_calibrates_then_checks_snapshot_clear(self):
        case = next(spec for spec in writer.SUITES if spec["id"] == "ASC-010")["cases"][0]
        for scenario in ("valid", "calibration-fails", "empty-before", "clear-fails",
                         "missing-after", "nonzero-after", "file-present"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_Common.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Verify Scenario",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "${view_entered}    ${FALSE}",
                "${view_exited}    ${FALSE}",
                "@{calls}",
                "*** Test Cases ***",
                "Clear snapshot",
                *("    " + line for line in case["body"]),
                "*** Keywords ***",
                "IT COMMON - Clish Enter View",
                "    [Arguments]    ${command}    ${view}",
                "    Should Be Equal    ${command}    configure calibration",
                "    Should Be Equal    ${view}    calibration",
                "    Set Suite Variable    ${view_entered}    ${TRUE}",
                "IT COMMON - Clish Exit View",
                "    [Arguments]    ${view}",
                "    Should Be Equal    ${view}    calibration",
                "    Set Suite Variable    ${view_exited}    ${TRUE}",
                "IT COMMON - Run Clish View Command And Return",
                "    [Arguments]    ${view}    ${command}    ${timeout}=15",
                "    ${out}=    Fake.Fake Asc010 Calibration    ${view}    ${command}    ${timeout}",
                "    RETURN    ${out}",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}    ${timeout}=15",
                "    ${out}=    Fake.Fake Asc010 Command    ${command}    ${timeout}",
                "    RETURN    ${out}",
                "Verify Scenario",
                "    Should Be True    ${view_exited}",
                "    IF    $scenario in ('calibration-fails', 'empty-before')",
                "        Should Not Contain    ${calls}    sc_cli asc_calib_snapshot clear",
                "    END",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "asc010.robot"
                path.write_text("\n".join(lines) + "\n", encoding="utf-8")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_restore_attempts_every_field_even_when_one_write_fails(self):
        for scenario in ("valid", "set-fails"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "Suite Teardown    Length Should Be    ${writes}    4",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Restore",
                "    VAR    &{state}    operationMode=FreeRun    inputInterval=300    inputPowerTransientThreshold=0    thirdPilotFrequency=1095000000    scope=SUITE",
                "    VAR    @{writes}    scope=SUITE",
                "    IT ASC - Restore ASC Configuration    Monitor    120    0.5    903000000",
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}    ${timeout}=15",
                "    ${out}=    Fake.Fake Restore Command    ${command}",
                "    RETURN    ${out}",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "restore.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "valid", output.getvalue())
                self.assertNotIn("Suite teardown failed", output.getvalue())

    def test_np_ds_state_checks_do_not_depend_on_loop_count(self):
        for scenario, keyword, succeeds in (
            ("running", "IT ASC - NP DS Should Be Running", True),
            ("idle", "IT ASC - NP DS Should Be Running", False),
            ("idle", "IT ASC - NP DS Should Be Idle", True),
            ("running", "IT ASC - NP DS Should Be Idle", False),
            ("disabled", "IT ASC - NP DS Should Be Idle", False),
        ):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "*** Test Cases ***",
                "Check state",
                f"    {keyword}",
                "*** Keywords ***",
                "IT COMMON - Run Linux Command And Return",
                "    [Arguments]    ${command}",
                "    ${out}=    Fake.Fake Np Ds Status    ${command}",
                "    RETURN    ${out}",
            ]
            with self.subTest(scenario=scenario, keyword=keyword), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "np_ds.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, succeeds, output.getvalue())

    def test_reboot_wait_rejects_early_ssh_before_boot_id_changes(self):
        for scenario in ("rebooted", "no-reboot"):
            lines = [
                "*** Settings ***",
                f"Resource    {ROOT / 'resource' / 'Common' / 'IT_ASC.resource'}",
                f"Library    {Path(__file__).resolve()}    WITH NAME    Fake",
                "*** Variables ***",
                f"${{scenario}}    {scenario}",
                "${calls}    ${0}",
                "*** Test Cases ***",
                "Wait for reboot",
                "    Wait Until Keyword Succeeds    1s    0.05s    IT ASC - Confirm DUT Reboot    11111111-1111-1111-1111-111111111111",
                "*** Keywords ***",
                "IT COMMON - Wait For Dut To Come Back",
                "    [Arguments]    ${timeout}=20    ${interval}=5",
                "    Set Suite Variable    ${calls}    ${{int($calls) + 1}}",
                "IT COMMON - Run Linux Command And Return Marked",
                "    [Arguments]    ${command}",
                "    ${out}=    Fake.Fake Boot Id    ${command}",
                "    RETURN    ${out}",
            ]
            with self.subTest(scenario=scenario), tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "reboot.robot"
                path.write_text("\n".join(lines) + "\n")
                output = io.StringIO()
                status = run(str(path), output=None, log=None, report=None,
                             stdout=output, stderr=output)
                self.assertEqual(status == 0, scenario == "rebooted", output.getvalue())

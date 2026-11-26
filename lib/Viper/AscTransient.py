"""Checks for ASC control-loop logs, RF state and cable-loss telemetry."""

import math
import re
from datetime import datetime


_NUMBER = r"[+-]?(?:\d+(?:\.\d*)?|\.\d+)"
_TRANSIENT = re.compile(
    rf"\[NpDs\]\[PilotSample\] TRANSIENT delta=({_NUMBER})/({_NUMBER})/({_NUMBER})"
)
_STEP = re.compile(
    rf"\[NpDs\]\[Adjust\] Unified step-adjust: "
    rf"(?:att5|eq3|npd_att|npd_eq) step ({_NUMBER}), remaining ({_NUMBER})(?:\s|$)"
)


def _timestamp(value):
    parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    if parsed.utcoffset() is None:
        raise ValueError(f"Timestamp has no timezone: {value}")
    return parsed


def validate_np_ds_transient_round(journal):
    """Validate one post-trigger transient round."""
    lines = journal.splitlines()
    start = next((i for i, line in enumerate(lines) if _TRANSIENT.search(line)), None)
    if start is None:
        raise AssertionError("NP DS transient classification was not found")
    classification = _TRANSIENT.search(lines[start])
    assert classification is not None
    if not any(abs(float(value)) > 0.5 for value in classification.groups()):
        raise AssertionError("No pilot deviation exceeds 0.5 dB")

    end = next((i for i in range(start + 1, len(lines))
                if "[NpDs]" in lines[i] and "End of Transient Event" in lines[i]), None)
    if end is None:
        raise AssertionError("NP DS transient round did not converge")
    if any(_TRANSIENT.search(line) for line in lines[start + 1:end]):
        raise AssertionError("A second NP DS transient started before the first finished")
    stages = ("[NpDs][Guardrail]", "[NpDs][Measure]", "[NpDs][Adjust]")
    position = start
    for stage in stages:
        position = next((i for i in range(position + 1, end)
                         if stage in lines[i] and "[NpDs]" in lines[i]), None)
        if position is None:
            raise AssertionError(f"NP DS transient round missing or out of order: {stage}")
    steps = [line for line in lines[start:end + 1]
             if "[NpDs][Adjust] Unified step-adjust:" in line]
    if not steps:
        raise AssertionError("No NP DS ATT/EQ adjustment steps were logged")
    for line in steps:
        match = _STEP.search(line)
        if not match:
            raise AssertionError(f"Unrecognized adjustment step: {line}")
        if abs(float(match.group(1))) > 0.5:
            raise AssertionError(f"NP DS adjustment step exceeds 0.5 dB: {line}")


def cable_loss_timestamps(response, loop):
    """Read timestamp keys from an NP DS or SP DS telemetry response."""
    if loop not in ("np-ds", "sp-ds"):
        raise ValueError(f"Unknown cable-loss telemetry loop: {loop}")
    path = f"asc-telemetry/{loop}-cable-loss-compensation-telemetry/telemetry"
    if not isinstance(response, list):
        raise AssertionError(f"Invalid cable-loss telemetry response: {response}")
    timestamps = set()
    for target in response:
        if not isinstance(target, dict) or not isinstance(target.get("updates"), list):
            raise AssertionError(f"Invalid cable-loss telemetry target: {target}")
        for update in target["updates"]:
            if not isinstance(update, dict) or not isinstance(update.get("values"), dict):
                raise AssertionError(f"Invalid cable-loss telemetry update: {update}")
            value = update["values"].get(path)
            if not isinstance(value, dict) or not isinstance(value.get("timestamp"), str):
                raise AssertionError(f"Cable-loss telemetry has no timestamp: {update}")
            timestamps.add(_timestamp(value["timestamp"]))
    return timestamps


def np_ds_cable_loss_timestamps(response):
    """Read the timestamp keys of a wildcard NP DS telemetry response."""
    return cable_loss_timestamps(response, "np-ds")


def validate_new_np_ds_cable_loss_telemetry(response, previous):
    """Require a cable-loss entry whose timestamp was not in the baseline."""
    new = np_ds_cable_loss_timestamps(response) - previous
    if not new:
        raise AssertionError("No new NP DS cable-loss telemetry entry appeared")
    return sorted(new)


def validate_new_sp_ds_cable_loss_telemetry(response, previous):
    """Require a new SP DS entry with consistent pre/post and delta values."""
    new = cable_loss_timestamps(response, "sp-ds") - previous
    if not new:
        raise AssertionError("No new SP DS cable-loss telemetry entry appeared")
    path = "asc-telemetry/sp-ds-cable-loss-compensation-telemetry/telemetry"
    for target in response:
        for update in target["updates"]:
            value = update["values"][path]
            if _timestamp(value["timestamp"]) not in new:
                continue
            for name, delta_field in (("att-db", "derived-delta-att-db"),
                                      ("tilt-db", "derived-delta-eq-db")):
                pre = value.get("pre")
                post = value.get("post")
                if not isinstance(pre, dict) or not isinstance(post, dict):
                    raise AssertionError("SP DS telemetry pre/post values are missing")
                values = (pre.get(name), post.get(name), value.get(delta_field))
                if any(isinstance(v, bool) or not isinstance(v, (int, float))
                       or not math.isfinite(v) for v in values):
                    raise AssertionError(f"Invalid SP DS telemetry {name}: {values}")
                before, after, delta = values
                if abs((after - before) - delta) > 0.010000001:
                    raise AssertionError(f"Inconsistent SP DS telemetry {name}: {values}")
    return sorted(new)


def clipping_telemetry_entries(response):
    """Return NP clipping telemetry keyed by timestamp."""
    path = "asc-telemetry/np-ds-clipping-telemetry/telemetry"
    if not isinstance(response, list):
        raise AssertionError("Invalid clipping telemetry response")
    entries = {}
    for target in response:
        if not isinstance(target, dict) or not isinstance(target.get("updates"), list):
            raise AssertionError(f"Invalid clipping telemetry target: {target}")
        for update in target["updates"]:
            if not isinstance(update, dict) or not isinstance(update.get("values"), dict):
                raise AssertionError(f"Invalid clipping telemetry update: {update}")
            value = update["values"].get(path)
            if not isinstance(value, dict) or not isinstance(value.get("timestamp"), str):
                raise AssertionError(f"Clipping telemetry timestamp missing: {update}")
            timestamp = _timestamp(value["timestamp"])
            if timestamp in entries:
                raise AssertionError(f"Duplicate clipping telemetry timestamp: {timestamp}")
            entries[timestamp] = value
    return entries


def validate_new_clipping_telemetry(response, previous):
    entries = clipping_telemetry_entries(response)
    new = entries.keys() - previous.keys()
    if not new:
        raise AssertionError("No new NP clipping telemetry")
    for timestamp in new:
        entry = entries[timestamp]
        for field in ("clipping-count", "clipping-count-delta"):
            value = entry.get(field)
            if isinstance(value, bool) or not isinstance(value, int) or value <= 0:
                raise AssertionError(f"Invalid {field} in new clipping telemetry: {entry}")
    return sorted(new)


def validate_clipping_event(logs):
    start = "[Clip][Np] Clipping Event. Clipping count at NP_DS_AFE is increasing"
    end = "[Clip][Np] Clipping event over: clip count at NP_DS_AFE no longer increasing"
    if logs.count(start) != 1 or logs.count(end) != 1 or logs.index(start) >= logs.index(end):
        raise AssertionError("Expected exactly one ordered NP clipping start and end notice")


def validate_near_clipping_warning(logs, guardrail):
    marker = "[Clip][Np] NP_DS_AFE is near clipping,"
    lines = [line for line in logs.splitlines()
             if marker in line and re.search(r"(?:^|\s)WARN\s", line)]
    if not lines:
        raise AssertionError("No NP near-clipping warning found")
    pattern = re.compile(
        rf"avg_backoff=({_NUMBER})\s+threshold=({_NUMBER})\s+guardrail=({_NUMBER})"
    )
    for line in lines:
        match = pattern.search(line)
        if not match:
            raise AssertionError(f"Malformed near-clipping warning: {line}")
        backoff, threshold, actual_guardrail = map(float, match.groups())
        if not all(math.isfinite(value) for value in (backoff, threshold, actual_guardrail)):
            raise AssertionError(f"Invalid near-clipping values: {line}")
        if abs(actual_guardrail - float(guardrail)) > 0.011:
            raise AssertionError(f"Near-clipping guardrail does not match configuration: {line}")
        if abs(threshold - (16.5 + float(guardrail))) > 0.011:
            raise AssertionError(f"Near-clipping threshold does not match guardrail: {line}")


def new_simulation_session(before, after):
    new = set(after.splitlines()) - set(before.splitlines())
    if len(new) != 1:
        raise AssertionError(f"Expected exactly one new simulation session, found: {sorted(new)}")
    session = new.pop()
    if not re.fullmatch(r"/tmp/asc_sim/record/session_[A-Za-z0-9_]+", session):
        raise AssertionError(f"Invalid simulation session path: {session}")
    return session


def rf_component_value(output, component, field="actual value"):
    """Read a unique RF attenuation or tilt value from the board output."""
    if field not in ("actual value", "last_set", "config"):
        raise ValueError(f"Unsupported RF field: {field}")
    matches = [line for line in output.splitlines()
               if re.search(rf"=>\s+{re.escape(component)}\s+\(", line)]
    if len(matches) != 1:
        raise AssertionError(f"Expected one RF component {component}, found {len(matches)}")
    match = re.search(rf"{re.escape(field)}\s*(?:=\s*)?({_NUMBER})\s+dB", matches[0])
    if not match:
        raise AssertionError(f"Missing {field} for RF component {component}")
    return float(match.group(1))


def timer_period_observed(journal, timer, interval, tolerance=5):
    """Check two timer events using the device's monotonic log timestamps."""
    interval, tolerance = float(interval), float(tolerance)
    if timer not in ("ArmNpDsTimer", "ArmSpDsTimer", "OnTelemetryTick"):
        raise ValueError(f"Unknown ASC timer: {timer}")
    times = []
    for line in journal.splitlines():
        if timer not in line:
            continue
        if timer == "OnTelemetryTick":
            if "Scheduled telemetry persistence completed" not in line:
                continue
        elif f"loop timer armed: {int(interval)}s" not in line:
            continue
        match = re.search(r"\[(\d+(?:\.\d+)?)\]", line)
        if not match:
            raise AssertionError(f"Timer log has no uptime: {line}")
        times.append(float(match.group(1)))
    for first, second in zip(times, times[1:]):
        elapsed = second - first
        if elapsed < 0:
            raise AssertionError("Timer timestamps are out of order")
        if timer != "OnTelemetryTick" and elapsed < interval - tolerance:
            continue
        if abs(elapsed - interval) > tolerance:
            raise AssertionError(f"{timer} period {elapsed:.3f}s differs from {interval:g}s")
        return True
    return False


def rf_notify_cycle_observed(journal, interval, tolerance=5, target=None):
    """Find an RF notify firing at its boot-aligned deadline and return the next deadline."""
    interval, tolerance = int(interval), float(tolerance)
    records = []
    for line in journal.splitlines():
        if "ArmRfboardNotifyTimer - RF commit period:" not in line:
            continue
        match = re.search(
            r"\[(\d+(?:\.\d+)?)\].*next end at (\d+) s since boot \(in (\d+) s\)",
            line,
        )
        if not match:
            raise AssertionError(f"Unrecognized RF notify timer log: {line}")
        uptime, end, remaining = float(match.group(1)), int(match.group(2)), int(match.group(3))
        if end % interval == 0 and remaining <= interval + tolerance:
            if abs((end - uptime) - remaining) > tolerance:
                raise AssertionError(f"Invalid RF notify deadline: {line}")
            records.append((uptime, end))
    for first, second in zip(records, records[1:]):
        if second[0] < first[0]:
            raise AssertionError("RF notify timestamps are out of order")
        if second[1] == first[1]:
            continue
        if second[1] != first[1] + interval or abs(second[0] - first[1]) > tolerance:
            raise AssertionError(f"RF notify did not fire at its deadline: {first} -> {second}")
        if target is None or first[1] == int(target):
            return second[1]
    return None


def validate_rf_commit_at_deadline(journal, target, tolerance=5):
    """Require a non-empty RF commit at the expected boot-aligned deadline."""
    for line in journal.splitlines():
        if "TryCommitRf - RF commit" not in line:
            continue
        match = re.search(r"\[(\d+(?:\.\d+)?)\]", line)
        if not match:
            raise AssertionError(f"RF commit log has no uptime: {line}")
        if abs(float(match.group(1)) - float(target)) <= float(tolerance):
            if any(text in line.lower() for text in ("nothing adjusted", "failed", "error")):
                raise AssertionError(f"RF commit did not report an adjustment: {line}")
            return
    raise AssertionError(f"No RF commit log at uptime {target}")


def legacy_us_temp_comp_observed(log, tracking_enabled):
    """Check a complete NP DS temperature-compensation round after settling."""
    if not isinstance(tracking_enabled, bool):
        raise ValueError(f"Invalid eCM tracking state: {tracking_enabled}")
    lines = log.splitlines()
    summaries = [i for i, line in enumerate(lines)
                 if "INFO LogAgcSummary - [NpDs][TempComp]" in line]
    if len(summaries) < 2:
        return False
    marker = "DEBUG CalculateFdxLegacyAtt - TempComp S16 "
    if tracking_enabled:
        if any(marker in line for line in lines[summaries[0] + 1:]):
            raise AssertionError("Legacy US temperature compensation ran with eCM tracking enabled")
    elif not any(marker in line for line in lines[summaries[0] + 1:summaries[-1]]):
        raise AssertionError("Legacy US temperature compensation did not run with eCM tracking disabled")
    return True


_ATTENUATORS = (
    "NP_DS_ATT_AFTER_LNA", "NP_DS_ATT_BEFORE_LNA", "NP_DS_ATT_BETWEEN_LNAS",
    "SP_DS_ATT", "US_FDX_IN_ATT", "US_FDX_OUT_ATT",
    "US_LEGACY_ATT_AFTER_LNA", "US_LEGACY_ATT_BEFORE_LNA",
)


def pending_rf_adjustment(before, after):
    """Find an attenuation changed by the test but not yet committed."""
    for component in _ATTENUATORS:
        old = rf_component_value(before, component, "last_set")
        current = rf_component_value(after, component, "last_set")
        config = rf_component_value(after, component, "config")
        if abs(current - old) > 0.01 and abs(current - config) > 0.01:
            return {"component": component, "last_set": current, "config": config}
    raise AssertionError("No changed, uncommitted RF attenuation found")


def validate_rf_adjustment_committed(pending, after):
    """Verify that the pending attenuation is now in the RF configuration."""
    component = pending["component"]
    last_set = rf_component_value(after, component, "last_set")
    config = rf_component_value(after, component, "config")
    if abs(last_set - pending["last_set"]) > 0.01 or abs(config - pending["last_set"]) > 0.01:
        raise AssertionError(f"{component} was not committed unchanged: {pending}, {last_set=}, {config=}")


def validate_calibration_rf_state(snapshot, attenuation, tilt):
    """Compare every calibration ATT/EQ field with the RF board's actual value."""
    fields = (
        ("np_ds_att_after_lna_attenuation_db", "NP_DS_ATT_AFTER_LNA", attenuation),
        ("np_ds_att_before_lna_attenuation_db", "NP_DS_ATT_BEFORE_LNA", attenuation),
        ("np_ds_att_between_lnas_attenuation_db", "NP_DS_ATT_BETWEEN_LNAS", attenuation),
        ("sp_ds_att_attenuation_db", "SP_DS_ATT", attenuation),
        ("us_fdx_in_att_attenuation_db", "US_FDX_IN_ATT", attenuation),
        ("us_fdx_out_att_attenuation_db", "US_FDX_OUT_ATT", attenuation),
        ("us_legacy_att_after_lna_attenuation_db", "US_LEGACY_ATT_AFTER_LNA", attenuation),
        ("us_legacy_att_before_lna_attenuation_db", "US_LEGACY_ATT_BEFORE_LNA", attenuation),
        ("np_ds_inverse_eq_tilt_db", "NP_DS_INVERSE_EQ", tilt),
        ("np_ds_vceq_tilt_db", "NP_DS_VCEQ", tilt),
        ("sp_ds_1p2g_veq_tilt_db", "SP_DS_1.2G_VEQ", tilt),
        ("sp_ds_1p8g_veq_tilt_db", "SP_DS_1.8G_VEQ", tilt),
        ("us_fdx_out_vceq_tilt_db", "US_FDX_OUT_VCEQ", tilt),
    )
    for label, component, output in fields:
        values = re.findall(rf"(?m)^\s*{re.escape(label)}\s+({_NUMBER})\s+dB\s*$", snapshot)
        if len(values) != 1:
            raise AssertionError(f"Expected one calibration field {label}, found {len(values)}")
        expected = float(values[0])
        actual = rf_component_value(output, component)
        if abs(actual - expected) > 0.010000001:
            raise AssertionError(f"{component}: RF {actual} dB differs from calibration {expected} dB")


def validate_out_of_range_round(journal):
    """Check that the out-of-range loop adjusted toward its AGC boundary."""
    start = journal.find("[NpDs][OutRange] Start 1st OutRange handler process")
    end = journal.find("[NpDs][OutRange] SOC Input is adjusted to near AGC boundary", start + 1)
    if start < 0 or end < 0:
        raise AssertionError("Out-of-range start or boundary completion log is missing")
    round_log = journal[start:end]
    if "[NpDs][OutRange] Adjust NpDs RfComponent" not in round_log:
        raise AssertionError("No NP DS RF adjustment was logged")
    measurements = re.findall(
        rf"\[NpDs\]\[OutRange\] current NpD TCP is ({_NUMBER}) \(target ({_NUMBER})\)",
        round_log,
    )
    if len(measurements) < 2:
        raise AssertionError("Out-of-range boundary measurements are missing")
    first, last = measurements[0], measurements[-1]
    initial_error = abs(float(first[0]) - float(first[1]))
    final_error = abs(float(last[0]) - float(last[1]))
    if final_error > 0.500000001 or final_error >= initial_error:
        raise AssertionError(f"Out-of-range input did not approach the boundary: {first} -> {last}")


def validate_np_ds_rf_changed(before_att, before_tilt, after_att, after_tilt):
    """Require an actual NP DS attenuation or EQ change."""
    for component in ("NP_DS_ATT_AFTER_LNA", "NP_DS_ATT_BEFORE_LNA", "NP_DS_ATT_BETWEEN_LNAS"):
        if rf_component_value(before_att, component) != rf_component_value(after_att, component):
            return
    for component in ("NP_DS_INVERSE_EQ", "NP_DS_VCEQ"):
        if rf_component_value(before_tilt, component) != rf_component_value(after_tilt, component):
            return
    raise AssertionError("NP DS RF attenuation and EQ did not change")


def validate_sp_ds_round(journal):
    """Require the SP DS PreCheck, Measure, Adjust and completion in order."""
    start = journal.find("[SpDs] MSC controller role held by ASC")
    end = journal.find("[SpDs][Adjust] Complete SP DS", start + 1)
    if start < 0 or end < 0:
        raise AssertionError("SP DS round start or completion was not found")
    if "[SpDs] MSC controller role held by ASC" in journal[start + 1:end]:
        raise AssertionError("A second SP DS round started before the first completed")
    round_log = journal[start:end + len("[SpDs][Adjust] Complete SP DS")]
    position = -1
    for marker in ("[SpDs][PreCheck]", "[SpDs][Measure]", "[SpDs][Adjust]",
                   "[SpDs][Adjust] Complete SP DS"):
        position = round_log.find(marker, position + 1)
        if position < 0:
            raise AssertionError(f"SP DS round missing or out of order: {marker}")


def validate_np_us_ecm_track(journal):
    """Require an NP US tracking round after NP DS with ATT3/ATT6 within 0.25 dB."""
    np_done = journal.find("[NpDs][Measure] End of Transient Event")
    start = journal.find("[NpUs] MSC controller role held by ASC", np_done + 1)
    end = journal.find("[NpUs] MSC controller role released by ASC", start + 1)
    if np_done < 0 or start < 0 or end < 0:
        raise AssertionError("Completed NP DS and following NP US round were not found")
    round_log = journal[start:end]
    for component in ("ATT3", "ATT6"):
        matches = re.findall(
            rf"\[NpUs\]\[EcmTrack\] ATT adjustment completed: target=({_NUMBER}), actual=({_NUMBER}) \({component}\)",
            round_log,
        )
        if len(matches) != 1:
            raise AssertionError(f"Expected one {component} completion, found {len(matches)}")
        target, actual = map(float, matches[0])
        if abs(target - actual) > 0.250000001:
            raise AssertionError(f"{component} adjustment differs from target: {target} vs {actual}")

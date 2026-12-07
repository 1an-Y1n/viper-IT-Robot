#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""One table for the whole IT campaign: every item, its result and its time.

The times come out of two places and are put together here:

  - result/item_timings_<date>.csv — the items that were run one by one
    (the script tools/run_items.sh writes one row per item)
  - result/run_*/output.xml — the runs of a whole sheet, where the time of
    every suite is read out of the timestamps of the run

The time of an item is its wall clock: the time from the start of its first
keyword to the end of its last one, the setup and the teardown of the suite
included. It is the time the item really took on the bench.

    python3 tools/campaign_report.py                       # everything of today
    python3 tools/campaign_report.py --csv out.csv
"""

import argparse
import csv
import glob
import os
import re
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta

SHEET_DIR = re.compile(r"/IT/([A-Z_]+)/[^/]+/[^/]+\.robot$")
SHEET_ORDER = ["PAB", "ALIGNMENT", "ASC", "CUST_FACING"]


def parse_time(text):
    # Robot writes the fraction of a second, but a run that was cut short can
    # carry a whole second only.
    for fmt in ("%Y-%m-%dT%H:%M:%S.%f", "%Y-%m-%dT%H:%M:%S"):
        try:
            return datetime.strptime(text, fmt)
        except ValueError:
            continue
    raise ValueError("cannot read the timestamp %r" % text)


def wall_clock(suite):
    """The wall clock of a suite: first keyword to last one."""
    starts, ends = [], []
    for status in suite.iter("status"):
        start, elapsed = status.get("start"), status.get("elapsed")
        if not start or elapsed is None:
            continue
        begin = parse_time(start)
        starts.append(begin)
        ends.append(begin + timedelta(seconds=float(elapsed)))
    if not starts:
        return None
    return (max(ends) - min(starts)).total_seconds()


def states_of(suite):
    tests, passed, failed, skipped = [], 0, 0, 0
    for test in suite.findall("test"):
        status = test.find("status")
        state = status.get("status") if status is not None else "FAIL"
        tests.append((test.get("name"), state))
        if state == "PASS":
            passed += 1
        elif state == "FAIL":
            failed += 1
        elif state == "SKIP":
            skipped += 1
    if failed:
        result = "FAIL"
    elif tests and all(state == "SKIP" for _, state in tests):
        result = "SKIP"
    else:
        result = "PASS"
    return result, len(tests), passed, failed, skipped, tests


def paths_of(patterns):
    """The paths that match one of the patterns, in the order of the patterns.

    A pattern list is written with commas, so a campaign that ran over more
    than one day is put together out of the runs of every day.
    """
    found = []
    for pattern in patterns.split(","):
        pattern = pattern.strip()
        if not pattern:
            continue
        for path in sorted(glob.glob(pattern)):
            if path not in found:
                found.append(path)
    return found


def from_output_xml(pattern):
    """The items of the runs that match the pattern, with their wall clock."""
    rows = []
    for path in paths_of(pattern):
        xml = os.path.join(path, "output.xml")
        if not os.path.exists(xml):
            continue
        try:
            root = ET.parse(xml).getroot()
        except ET.ParseError:
            continue
        for suite in root.iter("suite"):
            source = suite.get("source") or ""
            if not source.endswith(".robot"):
                continue
            match = SHEET_DIR.search(source)
            sheet = match.group(1) if match else "-"
            name = suite.get("name") or ""
            item = name.lstrip("#") if name.startswith("#") else name
            elapsed = wall_clock(suite)
            if elapsed is None:
                continue
            result, tests, passed, failed, skipped, _ = states_of(suite)
            rows.append({
                "item": item, "sheet": sheet, "result": result,
                "tests": tests, "pass": passed, "fail": failed, "skip": skipped,
                "elapsed": elapsed, "run": os.path.basename(path),
                "failed_tests": [],
            })
    return rows


def from_timings_csv(pattern):
    """The items of the CSV that the per item runner writes."""
    rows = []
    for path in paths_of(pattern):
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8") as handle:
            for line in csv.DictReader(handle):
                tests = int(line["tests"])
                skipped = int(line["skip"])
                result = line["result"]
                # A suite whose cases are all skipped is not a suite that
                # passed: the runner of the items counts a skipped case as a
                # passed one, because Robot leaves the exit code at zero.
                if result == "PASS" and tests and skipped == tests:
                    result = "SKIP"
                rows.append({
                    "item": line["item"], "sheet": line["sheet"],
                    "result": result, "tests": tests,
                    "pass": int(line["pass"]), "fail": int(line["fail"]),
                    "skip": skipped,
                    "elapsed": float(line["elapsed_seconds"]),
                    "run": line["run"], "failed_tests": [],
                })
    return rows


def failed_tests_of(run):
    """The names of the cases that did not pass in the run of an item, with
    the first line of the reason of every failure."""
    xml = os.path.join("result", run, "output.xml")
    if not os.path.exists(xml):
        return []
    try:
        root = ET.parse(xml).getroot()
    except ET.ParseError:
        return []
    entries = []
    for suite in root.iter("suite"):
        for test in suite.findall("test"):
            status = test.find("status")
            if status is not None and status.get("status") == "FAIL":
                name = test.get("name")
                # The environment checks of IT-ENV-001 are not cases of the
                # item: they fail for the bench, not for the item, and their
                # state is the row of IT-ENV-001 itself.
                if name.startswith("[IT-ENV"):
                    continue
                text = (status.text or "").strip()
                # A Robot assertion message opens with a lone quote ("'..."
                # does not contain '...'"), so a line that is only quotes
                # carries no reason and is skipped.
                lines = [line.strip().strip("'\"") for line in text.splitlines()]
                lines = [line for line in lines if line]
                reason = lines[0] if lines else ""
                entries.append((name, reason))
    return entries


def human(seconds):
    seconds = int(round(seconds))
    if seconds < 60:
        return "%ds" % seconds
    minutes, rest = divmod(seconds, 60)
    if minutes < 60:
        return "%dm%02ds" % (minutes, rest)
    hours, minutes = divmod(minutes, 60)
    return "%dh%02dm%02ds" % (hours, minutes, rest)


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--runs", default="result/run_*",
                    help="the pattern of the run folders, a list with commas "
                         "(default: result/run_*)")
    ap.add_argument("--timings", default="result/item_timings_*.csv",
                    help="the pattern of the timing files, a list with commas "
                         "(default: result/item_timings_*.csv)")
    ap.add_argument("--csv", help="write the rows to this CSV file as well")
    ap.add_argument("--title", default="IT campaign")
    ap.add_argument("--day",
                    help="only the runs and the timings of these days, e.g. "
                         "20261127 or 20261127,20261130")
    args = ap.parse_args()

    if args.day:
        # The report of one campaign: the runs of those days and the timings
        # of those days. Without it the runs of the earlier campaigns and the
        # runs of the sheets that are not part of this campaign are in the
        # table too.
        days = [day.strip() for day in args.day.split(",") if day.strip()]
        args.runs = ",".join("result/run_%s_*" % day for day in days)
        args.timings = ",".join("result/item_timings_%s.csv" % day for day in days)

    # The runs of a whole sheet come first and the timings of the per item
    # runner come second, so that the item that was run on its own wins over
    # the item that was part of a run of a whole sheet: that is the run whose
    # time was measured for the item alone.
    rows = from_output_xml(args.runs) + from_timings_csv(args.timings)

    # An item that was run more than once counts once: the last run wins.
    latest = {}
    for row in rows:
        latest[row["item"]] = row
    items = list(latest.values())

    def sheet_key(row):
        sheet = row["sheet"]
        return (SHEET_ORDER.index(sheet) if sheet in SHEET_ORDER else 99, sheet, row["item"])

    items.sort(key=sheet_key)

    out = []
    out.append("# %s" % args.title)
    out.append("")
    out.append("每个测试项的**实测墙钟耗时**：从该项第一个关键字开始到最后一个关键字结束，"
               "含 suite setup / teardown。单位到秒。")
    out.append("")

    out.append("| 表 | 测试项 | 结果 | 用例 | 通过 | 失败 | 跳过 | 耗时 | 结果目录 |")
    out.append("|:--|:--|:--|--:|--:|--:|--:|--:|:--|")
    for row in items:
        out.append("| %s | %s | %s | %d | %d | %d | %d | **%s** | `%s` |" % (
            row["sheet"], row["item"], row["result"], row["tests"], row["pass"],
            row["fail"], row["skip"], human(row["elapsed"]), row["run"]))
    out.append("")

    failed = [r for r in items if r["result"] != "PASS"]
    out.append("## 汇总")
    out.append("")
    out.append("| 表 | 测试项 | 通过 | 失败 | 跳过 | 累计耗时 |")
    out.append("|:--|--:|--:|--:|--:|--:|")
    by_sheet = {}
    for row in items:
        entry = by_sheet.setdefault(row["sheet"], {"items": 0, "elapsed": 0.0,
                                                   "pass": 0, "fail": 0, "skip": 0})
        entry["items"] += 1
        entry["elapsed"] += row["elapsed"]
        entry["pass"] += row["pass"]
        entry["fail"] += row["fail"]
        entry["skip"] += row["skip"]
    for sheet in sorted(by_sheet, key=lambda s: SHEET_ORDER.index(s) if s in SHEET_ORDER else 99):
        entry = by_sheet[sheet]
        out.append("| %s | %d | %d | %d | %d | **%s** |" % (
            sheet, entry["items"], entry["pass"], entry["fail"], entry["skip"],
            human(entry["elapsed"])))
    out.append("| **合计** | **%d** | **%d** | **%d** | **%d** | **%s** |" % (
        len(items), sum(e["pass"] for e in by_sheet.values()),
        sum(e["fail"] for e in by_sheet.values()),
        sum(e["skip"] for e in by_sheet.values()),
        human(sum(e["elapsed"] for e in by_sheet.values()))))
    out.append("")

    if failed:
        out.append("## 没有通过的测试项（含失败原因）")
        out.append("")
        for row in failed:
            out.append("- **%s** (%s) — %s，用时 %s" % (
                row["item"], row["sheet"], row["result"], human(row["elapsed"])))
            for name, reason in failed_tests_of(row["run"]):
                if reason:
                    out.append("    - %s — %s" % (name, reason[:200]))
                else:
                    out.append("    - %s" % name)
        out.append("")

    out.append("## 最慢的 15 项")
    out.append("")
    out.append("| 测试项 | 表 | 结果 | 耗时 |")
    out.append("|:--|:--|:--|--:|")
    for row in sorted(items, key=lambda r: -r["elapsed"])[:15]:
        out.append("| %s | %s | %s | **%s** |" % (
            row["item"], row["sheet"], row["result"], human(row["elapsed"])))
    out.append("")

    print("\n".join(out))

    if args.csv:
        with open(args.csv, "w", newline="", encoding="utf-8") as handle:
            writer = csv.writer(handle)
            writer.writerow(["item", "sheet", "result", "tests", "pass", "fail",
                             "skip", "elapsed_seconds", "elapsed", "run"])
            for row in items:
                writer.writerow([
                    row["item"], row["sheet"], row["result"], row["tests"],
                    row["pass"], row["fail"], row["skip"],
                    "%.3f" % row["elapsed"], human(row["elapsed"]), row["run"]])
        print("CSV written to %s" % args.csv, file=__import__("sys").stderr)


if __name__ == "__main__":
    main()

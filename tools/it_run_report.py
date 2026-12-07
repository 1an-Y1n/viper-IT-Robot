#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""IT campaign report: every test item with its result and its elapsed time.

**This is the first version of the report and `tools/campaign_report.py` has
replaced it**: that one also reads the timings of the per item runner, adds
the summary per sheet, the list of the items that did not pass and the
slowest items, and takes `--day` so that the runs of the earlier campaigns
stay out of the table. Use that one.

The elapsed time of an item is its wall clock: the time from the start of the
first keyword of the item to the end of the last one, suite setup and suite
teardown included. It is read out of the timestamps of output.xml, so it is
the time the item really took, not the sum of the times of its keywords.

    python3 tools/it_run_report.py result/run_20261126_140000
    python3 tools/it_run_report.py result/run_*_PAB result/run_*_ALIGNMENT --csv out.csv

The report goes to stdout as a markdown table; --csv writes the same rows to
a file for a spreadsheet.
"""

import argparse
import csv
import glob
import os
import re
import sys
import xml.etree.ElementTree as ET
from datetime import datetime

SHEET_DIR = re.compile(r"/IT/([A-Z_]+)/[^/]+/[^/]+\.robot$")


def parse_time(text):
    return datetime.strptime(text, "%Y-%m-%dT%H:%M:%S.%f")


def item_of(suite):
    """The test item of a suite: its id, its sheet and its wall clock."""
    source = suite.get("source") or ""
    match = SHEET_DIR.search(source)
    sheet = match.group(1) if match else "-"
    name = suite.get("name") or ""
    item = name.lstrip("#") if name.startswith("#") else name

    starts, ends = [], []
    tests = []
    for test in suite.findall("test"):
        status = test.find("status")
        state = status.get("status") if status is not None else "FAIL"
        tests.append((test.get("name"), state))
    for status in suite.iter("status"):
        start = status.get("start")
        elapsed = status.get("elapsed")
        if not start or elapsed is None:
            continue
        begin = parse_time(start)
        starts.append(begin)
        ends.append(_plus(begin, float(elapsed)))

    if not starts:
        return None

    first = min(starts)
    last = max(ends)
    wall = (last - first).total_seconds()

    states = [s for _, s in tests]
    if any(s == "FAIL" for s in states):
        result = "FAIL"
    elif states and all(s == "SKIP" for s in states):
        result = "SKIP"
    elif states:
        result = "PASS"
    else:
        result = "PASS"

    return {
        "item": item,
        "sheet": sheet,
        "result": result,
        "elapsed": wall,
        "tests": len(tests),
        "pass": sum(1 for s in states if s == "PASS"),
        "fail": sum(1 for s in states if s == "FAIL"),
        "skip": sum(1 for s in states if s == "SKIP"),
        "start": first,
        "end": last,
    }


def _plus(begin, seconds):
    from datetime import timedelta
    return begin + timedelta(seconds=seconds)


def read_run(path):
    """The items of one run, with the wall clock of the whole run."""
    xml = os.path.join(path, "output.xml")
    if not os.path.exists(xml):
        raise SystemExit("no output.xml in %s" % path)
    root = ET.parse(xml).getroot()

    items = []
    for suite in root.iter("suite"):
        source = suite.get("source") or ""
        if not source.endswith(".robot"):
            continue
        entry = item_of(suite)
        if entry:
            items.append(entry)

    starts, ends = [], []
    for status in root.iter("status"):
        start, elapsed = status.get("start"), status.get("elapsed")
        if not start or elapsed is None:
            continue
        begin = parse_time(start)
        starts.append(begin)
        ends.append(_plus(begin, float(elapsed)))
    total = (max(ends) - min(starts)).total_seconds() if starts else 0.0

    return items, total


def human(seconds):
    seconds = int(round(seconds))
    if seconds < 60:
        return "%ds" % seconds
    minutes, rest = divmod(seconds, 60)
    if minutes < 60:
        return "%dm%02ds" % (minutes, rest)
    hours, minutes = divmod(minutes, 60)
    return "%dh%02dm%02ds" % (hours, minutes, rest)


def render(runs, title):
    out = []
    out.append("# %s" % title)
    out.append("")
    out.append("每个测试项的**实测墙钟耗时**（从该 suite 的第一条关键字到最后一条，"
               "含 suite setup/teardown），单位到秒。")
    out.append("")

    all_items = []
    grand_total = 0.0
    for label, path, items, total in runs:
        all_items.extend(items)
        grand_total += total
        out.append("## %s" % label)
        out.append("")
        out.append("结果目录 `%s`，整轮墙钟 **%s**" % (path, human(total)))
        out.append("")
        out.append("| 测试项 | 表 | 结果 | 用例 | 通过 | 失败 | 跳过 | 耗时 |")
        out.append("|:--|:--|:--|--:|--:|--:|--:|--:|")
        for item in sorted(items, key=lambda i: i["item"]):
            out.append("| %s | %s | %s | %d | %d | %d | %d | **%s** |" % (
                item["item"], item["sheet"], item["result"], item["tests"],
                item["pass"], item["fail"], item["skip"], human(item["elapsed"])))
        out.append("")

    out.append("## 汇总")
    out.append("")
    by_sheet = {}
    for item in all_items:
        entry = by_sheet.setdefault(item["sheet"], {"items": 0, "elapsed": 0.0,
                                                    "pass": 0, "fail": 0, "skip": 0,
                                                    "result": "PASS"})
        entry["items"] += 1
        entry["elapsed"] += item["elapsed"]
        entry["pass"] += item["pass"]
        entry["fail"] += item["fail"]
        entry["skip"] += item["skip"]
        if item["result"] == "FAIL":
            entry["result"] = "FAIL"
    out.append("| 表 | 测试项 | 通过 | 失败 | 跳过 | 累计耗时 |")
    out.append("|:--|--:|--:|--:|--:|--:|")
    for sheet in sorted(by_sheet):
        entry = by_sheet[sheet]
        out.append("| %s | %d | %d | %d | %d | **%s** |" % (
            sheet, entry["items"], entry["pass"], entry["fail"], entry["skip"],
            human(entry["elapsed"])))
    out.append("| **合计** | **%d** | **%d** | **%d** | **%d** | **%s** |" % (
        len(all_items),
        sum(e["pass"] for e in by_sheet.values()),
        sum(e["fail"] for e in by_sheet.values()),
        sum(e["skip"] for e in by_sheet.values()),
        human(sum(e["elapsed"] for e in by_sheet.values()))))
    out.append("")
    out.append("## 最慢的 15 项")
    out.append("")
    out.append("| 测试项 | 表 | 结果 | 耗时 |")
    out.append("|:--|:--|:--|--:|")
    for item in sorted(all_items, key=lambda i: -i["elapsed"])[:15]:
        out.append("| %s | %s | %s | **%s** |" % (
            item["item"], item["sheet"], item["result"], human(item["elapsed"])))
    out.append("")
    return "\n".join(out)


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("runs", nargs="+", help="the result folders of the runs")
    ap.add_argument("--csv", help="write the rows to this CSV file as well")
    ap.add_argument("--title", default="IT campaign report")
    args = ap.parse_args()

    runs = []
    all_items = []
    for pattern in args.runs:
        for path in sorted(glob.glob(pattern)):
            if not os.path.isdir(path):
                continue
            items, total = read_run(path)
            runs.append((os.path.basename(path), path, items, total))
            all_items.extend(items)
    if not runs:
        raise SystemExit("no run found in %s" % ", ".join(args.runs))

    print(render(runs, args.title))

    if args.csv:
        with open(args.csv, "w", newline="", encoding="utf-8") as f:
            writer = csv.writer(f)
            writer.writerow(["item", "sheet", "result", "tests", "pass", "fail",
                             "skip", "elapsed_seconds", "elapsed", "start", "end"])
            for item in sorted(all_items, key=lambda i: (i["sheet"], i["item"])):
                writer.writerow([
                    item["item"], item["sheet"], item["result"], item["tests"],
                    item["pass"], item["fail"], item["skip"],
                    "%.3f" % item["elapsed"], human(item["elapsed"]),
                    item["start"].isoformat(), item["end"].isoformat()])
        print("CSV written to %s" % args.csv, file=sys.stderr)


if __name__ == "__main__":
    main()

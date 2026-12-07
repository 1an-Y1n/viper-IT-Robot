#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Put the verdict of a Robot run back into the IT test template.

The template `Viper_LE-CAMP-00.04.006_IT_20261111.xlsx` carries one row per
test item and a `Result` column.  A Robot run writes its verdict into
`result/<run>/output.xml`, one `<test>` per test case, and the name of the
case carries the id of the item it belongs to:

    [PAB-001-1]Preset the PAB configuration
    [PAB-001-2]Trigger PAB FreeRun and check the status

The verdict of the cases of an item is the verdict of the row of that item:

    every case passed               -> PASS
    some cases passed, some failed  -> PARTIAL PASS
    every case failed               -> FAIL
    every case was skipped          -> BLOCKED

The `LOG FILE` column gets the transcript of the run of that item and the
`COMMENT` column gets the reason of a failure.  A row the run does not cover
keeps the value it has in the template, and the comment the tester wrote
stays above the block the script adds.

The template is patched inside the workbook: the XML of the sheets is edited
and everything else in the file is copied over unchanged, so the dropdowns,
the formulas of the summary sheets and the drawings of the topology sheet stay
what they are.  The result is written to a new file, the template itself is
not touched.

The summary sheets count the results with formulas, so the workbook is marked
to be calculated again when it is opened.  The cells of the template that
hold `#REF!` are reported, not repaired.

    python3 tools/fill_template_results.py --dry-run
    python3 tools/fill_template_results.py
    python3 tools/fill_template_results.py --run result/run_20261204_100112_PAB_ALIGNMENT
    python3 tools/fill_template_results.py --list-runs

Only the standard library is used, so the script runs with any python3.
"""

import argparse
import os
import re
import xml.etree.ElementTree as ET
import zipfile

# --------------------------------------------------------------- the names

MAIN = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
OFFICE_REL = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
PACKAGE_REL = "http://schemas.openxmlformats.org/package/2006/relationships"

# -------------------------------------------------------------- the shapes

# The id of a test item of the template: PAB-001, ALN-001, ASC-001, CF-001,
# CL-001.  A row of the template whose id column holds such a value is a row
# of a test item.
ITEM_ID = re.compile(r"^[A-Za-z][A-Za-z0-9_]*-\d{3}$")

# The name of a Robot test case: the id of the item it belongs to, the step
# inside the item, and what the step does.
CASE_NAME = re.compile(r"^\[([A-Za-z][A-Za-z0-9_]*-\d{3})-(\d+)\]")

# The time stamp every line of a log file of a test case carries.
TIMESTAMP = re.compile(r"^\[\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}:\d{2}(?:\.\d+)?\]\s?")

# The end of a shell prompt.  The line after a prompt is the command that was
# typed, so that is how a command is told from its output.
PROMPT = re.compile(r"[>#]\s*$")

ATTRIBUTE = re.compile(r'([A-Za-z_:][-A-Za-z0-9_:.]*)\s*=\s*"([^"]*)"')

# A cell of Excel holds at most this many characters.
CELL_LIMIT = 32767

# The marker of the block the script puts in the comment column.  Everything
# from the marker on is the block of the script, so a run of the script again
# replaces it instead of piling a second one on top of it.
MARKER = "[robot]"

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DEFAULT_TEMPLATE = os.path.join(ROOT, "..", "..",
                                "Viper_LE-CAMP-00.04.006_IT_20261111.xlsx")
DEFAULT_RESULT_DIR = os.path.join(ROOT, "result")


# ------------------------------------------------------------------- the xml

def parse_attributes(text):
    """The attributes of a start tag as a dict."""
    return dict(ATTRIBUTE.findall(text))


def end_of_start_tag(text, start):
    """The index of the '>' that closes the start tag at `start`."""
    quote = None
    index = start
    while index < len(text):
        char = text[index]
        if quote:
            if char == quote:
                quote = None
        elif char in "\"'":
            quote = char
        elif char == ">":
            return index
        index += 1
    return -1


def elements(xml, name):
    """Every `<name>` element of the text.

    Returns a list of (start, end, start_tag, inner_start, inner_end): the
    span of the whole element, the span of its start tag, and the span of the
    text between the start tag and the end tag.
    """
    found = []
    for match in re.finditer(r"<%s\b" % re.escape(name), xml):
        start = match.start()
        close_of_tag = end_of_start_tag(xml, start)
        if close_of_tag < 0:
            continue
        if xml[close_of_tag - 1] == "/":
            # An element without any content.
            found.append((start, close_of_tag + 1, xml[start:close_of_tag + 1],
                          close_of_tag + 1, close_of_tag + 1))
            continue
        close = "</%s>" % name
        close_at = xml.find(close, close_of_tag)
        if close_at < 0:
            continue
        found.append((start, close_at + len(close), xml[start:close_at + len(close)],
                      close_of_tag + 1, close_at))
    return found


def unescape(text):
    """The text of an XML node with its entities resolved."""
    named = {"amp": "&", "lt": "<", "gt": ">", "quot": '"', "apos": "'"}

    def replace(match):
        name = match.group(1)
        try:
            if name.startswith("#x") or name.startswith("#X"):
                return chr(int(name[2:], 16))
            if name.startswith("#"):
                return chr(int(name[1:]))
        except (ValueError, OverflowError):
            return match.group(0)
        return named.get(name, match.group(0))

    return re.sub(r"&(#x?[0-9A-Fa-f]+|[A-Za-z]+);", replace, text)


def escape(text):
    """The text of an XML node with its entities resolved the other way."""
    text = re.sub(r"[\x00-\x08\x0B\x0C\x0E-\x1F]", "", text)
    return (text.replace("&", "&amp;")
                .replace("<", "&lt;")
                .replace(">", "&gt;"))


def column_of(reference):
    """The number of the column a cell reference points at: A -> 1."""
    letters = re.match(r"([A-Za-z]+)", reference).group(1).upper()
    number = 0
    for char in letters:
        number = number * 26 + (ord(char) - 64)
    return number


def column_name(number):
    """The letter of a column: 1 -> A, 27 -> AA."""
    name = ""
    while number:
        number, rest = divmod(number - 1, 26)
        name = chr(65 + rest) + name
    return name


# ------------------------------------------------------------ the workbook

def shared_strings(zip_file):
    """The string table of the workbook, in the order of the cells."""
    if "xl/sharedStrings.xml" not in zip_file.namelist():
        return []
    root = ET.fromstring(zip_file.read("xl/sharedStrings.xml"))
    strings = []
    for item in root.findall("{%s}si" % MAIN):
        parts = []
        direct = item.find("{%s}t" % MAIN)
        if direct is not None:
            parts.append(direct.text or "")
        for run in item.findall("{%s}r" % MAIN):
            text = run.find("{%s}t" % MAIN)
            if text is not None:
                parts.append(text.text or "")
        strings.append("".join(parts))
    return strings


def sheet_parts(zip_file):
    """The name and the part of every sheet of the workbook."""
    workbook = ET.fromstring(zip_file.read("xl/workbook.xml"))
    rels = ET.fromstring(zip_file.read("xl/_rels/workbook.xml.rels"))
    targets = {}
    for rel in rels.findall("{%s}Relationship" % PACKAGE_REL):
        targets[rel.get("Id")] = rel.get("Target")
    sheets = []
    container = workbook.find("{%s}sheets" % MAIN)
    if container is None:
        return sheets
    for sheet in container.findall("{%s}sheet" % MAIN):
        target = targets.get(sheet.get("{%s}id" % OFFICE_REL), "")
        if not target:
            continue
        if target.startswith("/"):
            part = target.lstrip("/")
        else:
            part = os.path.normpath(os.path.join("xl", target)).replace(os.sep, "/")
        sheets.append((sheet.get("name"), part))
    return sheets


def cell_text(start_tag, inner, strings):
    """The text of a cell of a sheet."""
    kind = parse_attributes(start_tag).get("t")
    if kind == "s":
        found = re.search(r"<v>(.*?)</v>", inner, re.S)
        if not found:
            return ""
        try:
            return strings[int(found.group(1))]
        except (ValueError, IndexError):
            return ""
    if kind == "inlineStr":
        parts = re.findall(r"<t[^>]*>(.*?)</t>", inner, re.S)
        return unescape("".join(parts))
    found = re.search(r"<v>(.*?)</v>", inner, re.S)
    if not found:
        return ""
    text = unescape(found.group(1))
    if kind == "b":
        return "TRUE" if text.strip() in ("1", "true", "TRUE") else "FALSE"
    return text


def row_number_of(row, index):
    """The number of a row: the `r` of the row, or its place in the sheet."""
    number = parse_attributes(row[2]).get("r")
    if number and number.isdigit():
        return int(number)
    return index + 1


def read_sheet(xml, strings):
    """The cells of a sheet: {row number: {column number: text}}."""
    grid = {}
    for index, row in enumerate(elements(xml, "row")):
        inner = xml[row[3]:row[4]]
        cells = {}
        for cell, column in columns_of_row(inner):
            cells[column] = cell_text(cell[2], inner[cell[3]:cell[4]], strings)
        grid[row_number_of(row, index)] = cells
    return grid


def find_tables(grid):
    """The rows of the test items of a sheet.

    A sheet of the template holds several tables, one per module, and every
    table has a header row of its own.  The header row is the one that holds
    an `ID` column and a `Result` column; the rows below it belong to it
    until the next header row comes.

    Returns a list of (row number, header, item id), where header is a tuple
    of the columns of the id, the result, the log file and the comment.
    """
    header = None
    rows = []
    for number in sorted(grid):
        texts = {column: (value or "").strip() for column, value in grid[number].items()}
        upper = {column: text.upper() for column, text in texts.items()}
        if "ID" in upper.values() and "RESULT" in upper.values():
            id_column = next(c for c, t in upper.items() if t == "ID")
            result_column = next(c for c, t in upper.items() if t == "RESULT")
            if id_column >= result_column or len(texts) < 5:
                # Not a table of the template: the id is not before the
                # result, or the row is too small to be a header of one.
                continue
            log_column = next((c for c, t in upper.items()
                               if t.startswith("LOG FILE")), None)
            comment_column = next((c for c, t in upper.items()
                                   if t.startswith("COMMENT")), None)
            header = (id_column, result_column, log_column, comment_column)
            continue
        if header is None:
            continue
        value = texts.get(header[0], "")
        if ITEM_ID.match(value):
            rows.append((number, header, value))
    return rows


# ---------------------------------------------------------- the patch side

def columns_of_row(inner):
    """The cells of a row with the number of their column."""
    cells = []
    column = 0
    for cell in elements(inner, "c"):
        reference = parse_attributes(cell[2]).get("r")
        if reference:
            column = column_of(reference)
        else:
            column += 1
        cells.append((cell, column))
    return cells


def build_cell(column, text, old_tag):
    """A cell that holds `text`, with the style of the cell it replaces."""
    kept = {key: value for key, value in parse_attributes(old_tag).items()
            if key != "t"}
    kept["r"] = column_name(column)
    attributes = " ".join('%s="%s"' % (key, value) for key, value in kept.items())
    return ('<c %s t="inlineStr"><is><t xml:space="preserve">%s</t></is></c>'
            % (attributes, escape(text)))


def style_of_the_column(xml, row_number, column):
    """The start tag of a cell of the same column of the row above.

    A cell that is not in the sheet yet has no style of its own, so it takes
    the style of the cell of the same column above it.
    """
    best = None
    for index, row in enumerate(elements(xml, "row")):
        number = row_number_of(row, index)
        if number >= row_number:
            continue
        for cell, cell_column in columns_of_row(xml[row[3]:row[4]]):
            if cell_column == column:
                if best is None or number > best[0]:
                    best = (number, cell[2])
    if best is None:
        return '<c r="%s"/>' % column_name(column)
    return best[1]


def patch_row(xml, row_number, cells):
    """The XML of a sheet with the cells of one row set.

    `cells` is a list of (column, text), from the last column to the first
    one, so that the offsets of the cells that are not written yet stay the
    same.
    """
    for index, row in enumerate(elements(xml, "row")):
        if row_number_of(row, index) != row_number:
            continue
        inner = xml[row[3]:row[4]]
        for column, text in cells:
            existing = columns_of_row(inner)
            target = None
            for cell, cell_column in existing:
                if cell_column == column:
                    target = cell
                    break
            if target is None:
                new_cell = build_cell(column, text,
                                      style_of_the_column(xml, row_number, column))
                insert_at = len(inner)
                for cell, cell_column in existing:
                    if cell_column > column:
                        insert_at = cell[0]
                        break
                inner = inner[:insert_at] + new_cell + inner[insert_at:]
            else:
                new_cell = build_cell(column, text, target[2])
                inner = inner[:target[0]] + new_cell + inner[target[1]:]
        return xml[:row[3]] + inner + xml[row[4]:]
    raise KeyError("the sheet has no row %d" % row_number)


def patch_sheet(xml, writes):
    """The XML of a sheet with the cells of `writes` set.

    `writes` is a list of (row number, column, text).  The rows are written
    from the last one to the first one, so that the rows that are not written
    yet keep their offsets.
    """
    by_row = {}
    for row_number, column, text in writes:
        by_row.setdefault(row_number, []).append((column, text))
    result = xml
    for row_number in sorted(by_row, reverse=True):
        result = patch_row(result, row_number, sorted(by_row[row_number], reverse=True))
    return result


def read_cell(xml, row_number, column, strings):
    """The text a cell holds at the moment."""
    for index, row in enumerate(elements(xml, "row")):
        if row_number_of(row, index) != row_number:
            continue
        inner = xml[row[3]:row[4]]
        for cell, cell_column in columns_of_row(inner):
            if cell_column == column:
                return cell_text(cell[2], inner[cell[3]:cell[4]], strings)
        return ""
    return ""


CALC_PR = re.compile(r"<calcPr\b[^>]*/>|<calcPr\b[^>]*>")


def force_recalculation(xml):
    """Ask Excel to calculate the formulas of the workbook again.

    The summary sheets count the results of the test items with formulas, and
    a workbook that was written outside of Excel keeps the numbers it had.
    The `fullCalcOnLoad` of the workbook makes Excel calculate them again when
    the file is opened, so that they follow the results that were written.
    """
    def replace(match):
        tag = match.group(0)
        if "fullCalcOnLoad" in tag:
            return re.sub(r'fullCalcOnLoad="[^"]*"', 'fullCalcOnLoad="1"', tag)
        if tag.endswith("/>"):
            return tag[:-2] + ' fullCalcOnLoad="1"/>'
        return tag[:-1] + ' fullCalcOnLoad="1">'

    return CALC_PR.sub(replace, xml, count=1)


def write_workbook(template, output, patches):
    """The template with the patched sheets, everything else copied over."""
    with zipfile.ZipFile(template, "r") as source:
        with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as target:
            for info in source.infolist():
                data = patches.get(info.filename)
                if data is None:
                    data = source.read(info.filename)
                else:
                    data = data.encode("utf-8")
                copy = zipfile.ZipInfo(info.filename, date_time=info.date_time)
                copy.compress_type = info.compress_type
                copy.external_attr = info.external_attr
                copy.internal_attr = info.internal_attr
                copy.create_system = info.create_system
                target.writestr(copy, data)


def verify_workbook(path, patches):
    """The file that was written has to be a workbook that opens.

    Every part of it is read back and every sheet that was patched is parsed
    again, so a file that is broken is caught here and not by Excel.
    """
    with zipfile.ZipFile(path, "r") as zip_file:
        broken = zip_file.testzip()
        if broken is not None:
            raise SystemExit("%s is broken at %s" % (path, broken))
        for name, xml in patches.items():
            try:
                ET.fromstring(zip_file.read(name))
            except ET.ParseError as error:
                raise SystemExit("the sheet %s of %s is not a valid XML (%s)"
                                 % (name, path, error))


# -------------------------------------------------------------- the run

def list_runs(result_dir):
    """The runs of the campaign, the oldest one first."""
    found = []
    for name in sorted(os.listdir(result_dir)):
        path = os.path.join(result_dir, name)
        if os.path.isdir(path) and os.path.exists(os.path.join(path, "output.xml")):
            found.append(path)
    return found


def pick_run(result_dir, wanted):
    """The run folder of the campaign, the newest one that has a result."""
    if wanted:
        if os.path.isabs(wanted):
            path = wanted
        else:
            path = os.path.abspath(wanted)
            if not os.path.isdir(path):
                path = os.path.join(ROOT, wanted)
        if not os.path.isdir(path):
            raise SystemExit("there is no run folder at %s" % wanted)
        return path
    found = list_runs(result_dir)
    if not found:
        raise SystemExit("there is no run with a result in %s" % result_dir)
    return found[-1]


def read_run(run_dir):
    """The verdict of every test item of the run.

    Returns a dict of item id -> {"cases": [(name, status)], "result": str,
    "reasons": [(name, reason)]}, and the times the run was at.
    """
    path = os.path.join(run_dir, "output.xml")
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as error:
        raise SystemExit("%s cannot be read (%s).\n"
                         "The run is probably still going on: try again when it "
                         "is finished." % (path, error))
    items = {}
    for test in root.iter("test"):
        name = test.get("name") or ""
        found = CASE_NAME.match(name)
        if not found:
            continue
        item = found.group(1)
        status = test.find("status")
        if status is None:
            continue
        verdict = status.get("status") or "FAIL"
        entries = items.setdefault(item, {"cases": [], "reasons": []})
        entries["cases"].append((name, verdict))
        if verdict == "FAIL":
            entries["reasons"].append((name, reason_of(status)))
    for item, entries in items.items():
        entries["result"] = result_of(entries["cases"])
    return items, times_of(root)


def times_of(root):
    """The first and the last moment of the run, out of the time stamps."""
    stamps = []
    for status in root.iter("status"):
        moment = status.get("start")
        if moment:
            stamps.append(moment)
    if not stamps:
        return None, None
    return min(stamps), max(stamps)


def reason_of(status):
    """The first line of the message of a failure, in one line."""
    text = (status.text or "").strip()
    for line in text.splitlines():
        line = line.strip().replace("FAIL<>", "").strip()
        if line:
            return line[:300]
    return ""


def result_of(cases):
    """The verdict of the row of an item, from the verdict of its cases."""
    passed = [case for case in cases if case[1] == "PASS"]
    failed = [case for case in cases if case[1] == "FAIL"]
    if failed:
        return "PARTIAL PASS" if passed else "FAIL"
    if passed:
        return "PASS"
    return "BLOCKED"


# ------------------------------------------------------------ the transcript

def log_files_of(run_dir, item):
    """The log files of the cases of an item, in the order of the cases."""
    folder = os.path.join(run_dir, item)
    if not os.path.isdir(folder):
        return []
    names = [name for name in os.listdir(folder) if name.endswith(".log")]

    def order(name):
        found = re.match(re.escape(item) + r"-(\d+)", name)
        if found:
            return (0, int(found.group(1)), name)
        return (1, 0, name)

    return [os.path.join(folder, name) for name in sorted(names, key=order)]


def transcript_of(run_dir, item):
    """What the run wrote down while the cases of an item ran.

    The lines lose their time stamp, and the command of a case is marked with
    `###` the way the template marks it.
    """
    blocks = []
    for path in log_files_of(run_dir, item):
        lines = []
        with open(path, encoding="utf-8", errors="replace") as handle:
            for raw in handle:
                line = TIMESTAMP.sub("", raw.rstrip("\n")).rstrip()
                if not lines and not line:
                    continue
                previous = lines[-1] if lines else ""
                command = not lines or (PROMPT.search(previous) is not None)
                lines.append(("### " + line) if command else line)
        if lines:
            blocks.append("\n".join(lines))
    return "\n\n".join(blocks)


def comment_of(entries, run_name):
    """The block the script adds to the comment column of a row."""
    lines = ["run %s" % run_name]
    if entries["reasons"]:
        for name, reason in entries["reasons"]:
            lines.append("%s: %s" % (name, reason))
    else:
        count = len(entries["cases"])
        lines.append("%d case%s passed" % (count, "" if count == 1 else "s"))
    return "%s\n%s" % (MARKER, "\n".join(lines))


def add_comment(old, block):
    """The comment of a row: what the tester wrote, and then the robot."""
    text = (old or "").strip()
    if MARKER in text:
        text = text.split(MARKER, 1)[0].rstrip()
    if text:
        return "%s\n\n%s" % (text, block)
    return block


def fit(text):
    """The text in the size a cell of Excel can hold."""
    if len(text) <= CELL_LIMIT:
        return text, False
    note = "\n\n... cut off, a cell of Excel holds %d characters." % CELL_LIMIT
    return text[:CELL_LIMIT - len(note)] + note, True


# ----------------------------------------------------------------- the main

def parse_args():
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--template", default=DEFAULT_TEMPLATE,
                        help="the xlsx of the template (default: the one next "
                             "to the project)")
    parser.add_argument("--run",
                        help="the run folder to read, e.g. "
                             "result/run_20261204_100112_PAB_ALIGNMENT "
                             "(default: the newest run with a result)")
    parser.add_argument("--result-dir", default=DEFAULT_RESULT_DIR,
                        help="the folder the runs are in (default: result)")
    parser.add_argument("--out", help="the file to write "
                                      "(default: the template with "
                                      "_robot_results behind its name)")
    parser.add_argument("--dry-run", action="store_true",
                        help="say what would be written, write nothing")
    parser.add_argument("--report", help="write the report to this file as well")
    parser.add_argument("--list-runs", action="store_true",
                        help="list the runs of the campaign and stop")
    return parser.parse_args()


def main():
    args = parse_args()
    result_dir = os.path.abspath(args.result_dir)

    if args.list_runs:
        for path in list_runs(result_dir):
            print(path)
        return

    template = os.path.abspath(args.template)
    if not os.path.exists(template):
        raise SystemExit("there is no template at %s" % template)
    run_dir = pick_run(result_dir, args.run)
    run_name = os.path.basename(run_dir.rstrip("/"))
    results, (started, ended) = read_run(run_dir)

    output = args.out
    if not output:
        stem, extension = os.path.splitext(template)
        output = "%s_robot_results%s" % (stem, extension)
    output = os.path.abspath(output)
    if output == template:
        raise SystemExit("the output file is the template itself.\n"
                         "Give another file with --out, so the template stays "
                         "what it is.")

    patches = {}
    rows = []
    uncovered = {}
    broken = {}
    recalculate = False

    with zipfile.ZipFile(template, "r") as zip_file:
        strings = shared_strings(zip_file)
        for name, part in sheet_parts(zip_file):
            if part not in zip_file.namelist():
                continue
            original = zip_file.read(part).decode("utf-8")
            xml = original
            grid = read_sheet(xml, strings)
            spoiled = sum(1 for cells in grid.values()
                          for value in cells.values() if value == "#REF!")
            if spoiled:
                broken[name] = spoiled
            tables = find_tables(grid)
            if not tables:
                continue
            writes = []
            sheet_rows = []
            for row_number, header, item in tables:
                _, result_column, log_column, comment_column = header
                if item not in results:
                    sheet_rows.append((item, row_number, None, None, None, None))
                    continue
                entries = results[item]
                old_result = ""
                if result_column:
                    old_result = read_cell(xml, row_number, result_column, strings)
                transcript = transcript_of(run_dir, item)
                text, cut = fit(transcript)
                if cut:
                    entries["reasons"].append(
                        ("LOG FILE", "the transcript did not fit in a cell"))
                comment = comment_of(entries, run_name)
                if result_column:
                    writes.append((row_number, result_column, entries["result"]))
                if log_column and transcript:
                    writes.append((row_number, log_column, text))
                if comment_column:
                    old = read_cell(xml, row_number, comment_column, strings)
                    writes.append((row_number, comment_column,
                                   add_comment(old, comment)))
                sheet_rows.append((item, row_number, entries["result"], entries,
                                   transcript, old_result))
            covered = [entry for entry in sheet_rows if entry[2] is not None]
            if covered:
                missing = [entry[0] for entry in sheet_rows if entry[2] is None]
                if missing:
                    uncovered[name] = missing
                for entry in covered:
                    rows.append((name, entry[1], entry))
            if writes:
                try:
                    xml = patch_sheet(xml, writes)
                except KeyError as error:
                    raise SystemExit("the sheet %s does not have the row the "
                                     "template asks for (%s), nothing was "
                                     "written." % (name, error))
            if xml != original:
                patches[part] = xml

        # The summary sheets count the results with formulas, so Excel has to
        # calculate them again when the file is opened.
        workbook_part = "xl/workbook.xml"
        if workbook_part in zip_file.namelist():
            workbook_xml = zip_file.read(workbook_part).decode("utf-8")
            recalculated = force_recalculation(workbook_xml)
            if recalculated != workbook_xml:
                patches[workbook_part] = recalculated
                recalculate = True

    # The XML of a sheet has to stay a XML that a parser takes.
    for part, xml in patches.items():
        try:
            ET.fromstring(xml.encode("utf-8"))
        except ET.ParseError as error:
            raise SystemExit("the sheet %s did not stay a valid XML (%s), "
                             "nothing was written." % (part, error))

    report = build_report(template, output, run_dir, run_name, results, rows,
                          uncovered, args.dry_run, started, ended, broken,
                          recalculate)
    print(report)
    if args.report:
        with open(args.report, "w", encoding="utf-8") as handle:
            handle.write(report + "\n")

    if args.dry_run:
        print("dry run: nothing was written")
        return
    write_workbook(template, output, patches)
    verify_workbook(output, patches)
    print("written: %s" % output)


def build_report(template, output, run_dir, run_name, results, rows, uncovered,
                 dry_run, started, ended, broken, recalculate):
    """The report of what was written."""
    out = []
    out.append("# Robot run -> IT test template")
    out.append("")
    out.append("| | |")
    out.append("| --- | --- |")
    out.append("| Template | `%s` |" % template)
    out.append("| Run | `%s` |" % run_dir)
    if started:
        out.append("| The run was at | %s to %s |" % (started, ended))
    out.append("| Written to | `%s` |" % (output if not dry_run else "nothing (dry run)"))
    out.append("| Items in the run | %d |" % len(results))
    out.append("| Cases in the run | %d |" % sum(len(e["cases"]) for e in results.values()))
    out.append("")

    if recalculate:
        out.append("> Excel is asked to calculate the workbook again when the "
                   "file is opened, so that the summary sheets follow the "
                   "results that were written.  Should they not, select the "
                   "cells and press Ctrl+Alt+F9.")
        out.append("")

    out.append("## The rows of the template")
    out.append("")
    out.append("| ID | Sheet | Row | Cases | Result | Was | LOG FILE |")
    out.append("| --- | --- | ---: | ---: | --- | --- | --- |")
    for name, row_number, entry in rows:
        entries = entry[3]
        out.append("| %s | %s | %d | %d | **%s** | %s | %s |" % (
            entry[0], name, row_number, len(entries["cases"]), entries["result"],
            entry[5] or "-", "yes" if entry[4] else "no"))
    out.append("")

    by_result = {}
    for entries in results.values():
        by_result[entries["result"]] = by_result.get(entries["result"], 0) + 1
    out.append("| Result | Items |")
    out.append("| --- | ---: |")
    for verdict in sorted(by_result):
        out.append("| %s | %d |" % (verdict, by_result[verdict]))
    out.append("")

    failed = [(name, entry) for name, row_number, entry in rows
              if entry[2] != "PASS"]
    if failed:
        out.append("## The items that did not pass")
        out.append("")
        for name, entry in failed:
            out.append("- **%s** (%s, row %d) — %s" % (
                entry[0], name, entry[1], entry[2]))
            for reason in entry[3]["reasons"]:
                out.append("    - %s: %s" % reason)
        out.append("")

    if uncovered:
        out.append("## The rows of the template the run does not cover")
        out.append("")
        out.append("They keep the value they have in the template.")
        out.append("")
        for name in sorted(uncovered):
            items = uncovered[name]
            out.append("- **%s**: %d rows (%s)" % (
                name, len(items), ", ".join(items[:12]) +
                (" ..." if len(items) > 12 else "")))
        out.append("")

    out.append("## The cases of the run that are not a row of the template")
    out.append("")
    known = set(entry[0] for name, row_number, entry in rows)
    unknown = sorted(item for item in results if item not in known)
    out.append(", ".join(unknown) if unknown else "none")
    out.append("")

    if broken:
        out.append("## The cells of the template that are already broken")
        out.append("")
        out.append("They hold `#REF!`: a formula of the template points at "
                   "something that is not there. The script does not repair "
                   "them, it only says where they are.")
        out.append("")
        for name in sorted(broken):
            out.append("- **%s**: %d cells" % (name, broken[name]))
        out.append("")

    return "\n".join(out)


if __name__ == "__main__":
    main()

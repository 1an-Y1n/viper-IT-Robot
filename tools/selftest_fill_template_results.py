#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""A test of `fill_template_results.py` that does not need the real template.

The test builds a small workbook of its own and a small run of its own, runs
the script over them, and looks at what came out.  It covers the parts that
the real template cannot be used for: a run that is still going on, a row
that is not covered, a comment of the tester that has to survive, a formula
of a summary sheet that has to survive, and a transcript that is longer than
a cell of Excel can hold.

    python3 tools/selftest_fill_template_results.py
"""

import contextlib
import os
import shutil
import sys
import tempfile
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import fill_template_results as tool  # noqa: E402

FAILURES = []


def check(name, got, expected):
    """One assertion of the test."""
    if got == expected:
        print("  ok   %s" % name)
    else:
        print("  FAIL %s\n         got:      %r\n         expected: %r"
              % (name, got, expected))
        FAILURES.append(name)


def check_that(name, condition):
    """One assertion of the test that is not a value."""
    if condition:
        print("  ok   %s" % name)
    else:
        print("  FAIL %s" % name)
        FAILURES.append(name)


# ------------------------------------------------------------- the workbook

HEADER = ["ID", "Summary", "Description", "Procedure", "Expected Output",
          "Tester", "Result", "LOG FILE", "COMMENT (Required for PARTIAL PASS)"]

ROWS = [
    ("PAB-001", "PAB", "the first item", "do it", "it works", "Jet",
     "PASS", "the log of the tester", "a note of the tester"),
    ("PAB-002", "PAB", "the second item", "do it", "it works", "Jet",
     "PARTIAL PASS", "", ""),
    ("PAB-003", "PAB", "the third item", "do it", "it works", "Jet",
     "FAIL", "", ""),
]


def build_workbook(path):
    """A workbook with a summary sheet and a sheet of test items."""
    strings = []
    index = {}

    def number(text):
        if text not in index:
            index[text] = len(strings)
            strings.append(text)
        return index[text]

    def cell(reference, text, style=None):
        if text is None:
            return '<c r="%s"/>' % reference
        return '<c r="%s" t="s"><v>%d</v></c>' % (reference, number(text))

    # The sheet of the test items: a title, the header, three rows.
    body = []
    body.append('<row r="1" spans="1:9">%s</row>'
                % cell("A1", "PAB | Sercomm CLI"))
    body.append('<row r="2" spans="1:9">%s</row>'
                % "".join(cell("%s2" % tool.column_name(column + 1), text)
                          for column, text in enumerate(HEADER)))
    for index_row, row in enumerate(ROWS):
        number_row = index_row + 3
        cells = []
        for column, text in enumerate(row):
            letter = tool.column_name(column + 1)
            cells.append(cell("%s%d" % (letter, number_row), text))
        body.append('<row r="%d" spans="1:9">%s</row>' % (number_row, "".join(cells)))
    items = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
             '<worksheet xmlns="%s" xmlns:r="%s">'
             '<dimension ref="A1:I5"/><sheetData>%s</sheetData>'
             '</worksheet>' % (tool.MAIN, tool.OFFICE_REL, "".join(body)))

    # The summary sheet: it counts the results with formulas, and it holds a
    # formula that has to survive the run of the script.
    summary = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
               '<worksheet xmlns="%s" xmlns:r="%s">'
               '<sheetData>'
               '<row r="1" spans="1:3">%s%s%s</row>'
               '<row r="2" spans="1:3">%s%s%s</row>'
               '</sheetData></worksheet>'
               % (tool.MAIN, tool.OFFICE_REL,
                  cell("A1", "Test Suite"), cell("B1", "PASS"), cell("C1", "FAIL"),
                  cell("A2", "PAB"), cell("B2", None), cell("C2", None)))
    summary = summary.replace(
        '<c r="B2"/>', '<c r="B2"><f>COUNTIF(DETAIL!G:G,"PASS")</f><v>0</v></c>')
    summary = summary.replace(
        '<c r="C2"/>', '<c r="C2"><f>COUNTIF(DETAIL!G:G,"FAIL")</f><v>0</v></c>')

    workbook = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
                '<workbook xmlns="%s" xmlns:r="%s"><sheets>'
                '<sheet name="SUMMARY" sheetId="1" r:id="rId1"/>'
                '<sheet name="DETAIL" sheetId="2" r:id="rId2"/>'
                '</sheets><calcPr calcId="191029"/></workbook>'
                % (tool.MAIN, tool.OFFICE_REL))
    rels = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
            '<Relationships xmlns="%s">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/'
            'officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
            '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/'
            'officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>'
            '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/'
            'officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/>'
            '</Relationships>' % tool.PACKAGE_REL)
    root_rels = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
                 '<Relationships xmlns="%s">'
                 '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/'
                 'officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
                 '</Relationships>' % tool.PACKAGE_REL)
    types = ('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
             '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
             '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
             '<Default Extension="xml" ContentType="application/xml"/>'
             '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
             '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
             '<Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
             '<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>'
             '</Types>')

    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("[Content_Types].xml", types)
        archive.writestr("_rels/.rels", root_rels)
        archive.writestr("xl/workbook.xml", workbook)
        archive.writestr("xl/_rels/workbook.xml.rels", rels)
        archive.writestr("xl/worksheets/sheet1.xml", summary)
        archive.writestr("xl/worksheets/sheet2.xml", items)
        archive.writestr("xl/sharedStrings.xml",
                         '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
                         '<sst xmlns="%s" count="%d" uniqueCount="%d">%s</sst>'
                         % (tool.MAIN, len(strings), len(strings),
                            "".join("<si><t>%s</t></si>" % tool.escape(text)
                                    for text in strings)))


# ----------------------------------------------------------------- the run

OUTPUT = """<?xml version="1.0" encoding="UTF-8"?>
<robot generator="Robot 7.4.2" generated="2026-12-04T10:00:00" rpa="false" schemaversion="5">
<suite id="s1" name="IT">
<suite id="s1-s1" name="#PAB-001" source="/tmp/IT/PAB/#PAB-001.robot">
<test id="s1-s1-t1" name="[PAB-001-1]First step" line="10">
<status status="PASS" start="2026-12-04T10:00:01.000000" elapsed="1.0"/>
</test>
<test id="s1-s1-t2" name="[PAB-001-2]Second step" line="20">
<status status="FAIL" start="2026-12-04T10:00:02.000000" elapsed="1.0">FAIL&lt;&gt;The DUT did not come back within 10s</status>
</test>
</suite>
<suite id="s1-s2" name="#PAB-002" source="/tmp/IT/PAB/#PAB-002.robot">
<test id="s1-s2-t1" name="[PAB-002-1]Only step" line="10">
<status status="PASS" start="2026-12-04T10:00:03.000000" elapsed="1.0"/>
</test>
</suite>
<suite id="s1-s3" name="#PAB-009" source="/tmp/IT/PAB/#PAB-009.robot">
<test id="s1-s3-t1" name="[PAB-009-1]An item that is not in the template" line="10">
<status status="PASS" start="2026-12-04T10:00:04.000000" elapsed="1.0"/>
</test>
</suite>
</suite>
</robot>
"""

LOG = ("[2026-12-04 10:00:01.000] sc_cli get_pab_config\n"
       "[2026-12-04 10:00:01.100] PAB Configuration:\n"
       "[2026-12-04 10:00:01.200]   rx adc lna mode      : 2 (FREE_RUNNING)\n"
       "[2026-12-04 10:00:01.300] bash-3.2# \n"
       "[2026-12-04 10:00:01.400] sc_cli get_pab_status\n"
       "[2026-12-04 10:00:01.500] Running Status : IDLE\n")


def build_run(folder):
    """A run with three items, of which one is not in the template."""
    run = os.path.join(folder, "run_20261204_100000")
    os.makedirs(os.path.join(run, "PAB-001"))
    os.makedirs(os.path.join(run, "PAB-002"))
    with open(os.path.join(run, "output.xml"), "w", encoding="utf-8") as handle:
        handle.write(OUTPUT)
    with open(os.path.join(run, "PAB-001", "PAB-001-1_sc_cli.log"), "w",
              encoding="utf-8") as handle:
        handle.write(LOG)
    with open(os.path.join(run, "PAB-002", "PAB-002-1_gnmi.log"), "w",
              encoding="utf-8") as handle:
        handle.write(LOG)
    return run


# ----------------------------------------------------------------- the test

def cells_of(path, part):
    """The cells of a sheet of a workbook: {row: {column: text}}."""
    with zipfile.ZipFile(path, "r") as archive:
        strings = tool.shared_strings(archive)
        xml = archive.read(part).decode("utf-8")
    return tool.read_sheet(xml, strings)


def run_script(template, run, result_dir, output):
    """The script, over the test workbook and the test run.

    The report of the script is swallowed, so that the output of the test
    stays the output of the test.
    """
    argv = sys.argv
    sys.argv = ["fill_template_results.py", "--template", template,
                "--run", run, "--result-dir", result_dir, "--out", output]
    try:
        with open(os.devnull, "w", encoding="utf-8") as sink:
            with contextlib.redirect_stdout(sink):
                tool.main()
    finally:
        sys.argv = argv


def test_the_whole_way(folder):
    template = os.path.join(folder, "template.xlsx")
    output = os.path.join(folder, "out.xlsx")
    build_workbook(template)
    result_dir = os.path.join(folder, "result")
    os.makedirs(result_dir)
    run = build_run(result_dir)

    run_script(template, run, result_dir, output)

    print("\nThe file that was written")
    check_that("the file is there", os.path.exists(output))

    with zipfile.ZipFile(output, "r") as archive:
        check_that("the file is a readable zip", archive.testzip() is None)
        names = archive.namelist()
        check_that("the parts of the workbook are all there",
                   set(["[Content_Types].xml", "xl/workbook.xml",
                        "xl/_rels/workbook.xml.rels", "xl/sharedStrings.xml",
                        "xl/worksheets/sheet1.xml",
                        "xl/worksheets/sheet2.xml"]) <= set(names))
        summary = archive.read("xl/worksheets/sheet1.xml").decode("utf-8")
        workbook = archive.read("xl/workbook.xml").decode("utf-8")

    print("\nThe rows of the sheet of the test items")
    grid = cells_of(output, "xl/worksheets/sheet2.xml")
    check("the result of the first item", grid[3].get(7), "PARTIAL PASS")
    check("the result of the second item", grid[4].get(7), "PASS")
    check("the result of the item the run does not cover", grid[5].get(7), "FAIL")

    print("\nThe transcript of the run")
    log = grid[3].get(8, "")
    check_that("the log file column holds the transcript",
               "sc_cli get_pab_config" in log)
    check_that("the time stamp of the log is gone",
               "2026-12-04 10:00:01.000" not in log)
    check_that("the command of the log is marked",
               "### sc_cli get_pab_config" in log)
    check_that("the answer of the DUT is in the transcript",
               "rx adc lna mode" in log)

    print("\nThe comment of a row")
    comment = grid[3].get(9, "")
    check_that("the note of the tester is still there",
               "a note of the tester" in comment)
    check_that("the block of the robot is there", "[robot]" in comment)
    check_that("the reason of the failure is there",
               "The DUT did not come back within 10s" in comment)
    check_that("the case that failed is named", "[PAB-001-2]" in comment)

    print("\nThe sheet of the summary")
    check_that("the formula of the summary is still there",
               'COUNTIF(DETAIL!G:G,"PASS")' in summary)
    check_that("the summary was not written to", 't="inlineStr"' not in summary)
    check_that("Excel is asked to calculate the workbook again",
               'fullCalcOnLoad="1"' in workbook)

    print("\nThe run of the script again")
    run_script(template, run, result_dir, output)
    grid = cells_of(output, "xl/worksheets/sheet2.xml")
    comment = grid[3].get(9, "")
    check_that("the note of the tester is still there", "a note of the tester" in comment)
    check_that("the block of the robot is there once", comment.count("[robot]") == 1)


def test_a_run_that_is_broken(folder):
    """A run that was cut short cannot be read, and the script says so."""
    template = os.path.join(folder, "template2.xlsx")
    build_workbook(template)
    result_dir = os.path.join(folder, "result2")
    run = os.path.join(result_dir, "run_20261204_110000")
    os.makedirs(run)
    with open(os.path.join(run, "output.xml"), "w", encoding="utf-8") as handle:
        handle.write(OUTPUT[:len(OUTPUT) // 2])

    print("\nA run that was cut short")
    try:
        run_script(template, run, result_dir,
                   os.path.join(folder, "out2.xlsx"))
    except SystemExit as error:
        check_that("the script stops with a clear message",
                   "still going on" in str(error))
    else:
        check_that("the script stops with a clear message", False)


def main():
    folder = tempfile.mkdtemp(prefix="fill_template_results_selftest_")
    try:
        test_the_whole_way(folder)
        test_a_run_that_is_broken(folder)
    finally:
        shutil.rmtree(folder, ignore_errors=True)

    print("")
    if FAILURES:
        print("%d check(s) failed: %s" % (len(FAILURES), ", ".join(FAILURES)))
        return 1
    print("every check passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())

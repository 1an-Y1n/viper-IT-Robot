"""The IT suite generator.

    python3 IT/_generator/build.py [sheet ...]

Since 2026-12-11 all four sheets (PAB / ALIGNMENT / ASC / CUST_FACING) are
handwritten suites: SHEETS is empty, so the generator writes no suite at all
and the sheet_*.py spec modules are kept for reference only. This script only
parses the command line and prints how many suites were written (zero).
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
IT_ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

import writer  # noqa: E402

SHEETS = []
# 2026-12-11 起 PAB / ALIGNMENT / ASC / CUST_FACING 全部转为手写套件；
# 生成器不再写任何套件（sheet_*.py 保留作参考）。MERGE_SHEETS 仍在下面，
# gen_data.py 用它渲染页面。

# The sheets whose suites run as a single test case ("one item, one case").
# The review pass of 2026-12-09 merged every case of these sheets into one;
# ASC stays as it is.
MERGE_SHEETS = ("PAB", "ALIGNMENT", "CUST_FACING")


def main(argv):
    wanted = argv[1:] or [name for name, _ in SHEETS]
    written = []
    for sheet, module in SHEETS:
        if sheet not in wanted:
            continue
        __import__(module)
    for spec in writer.SUITES:
        if spec["sheet"] in MERGE_SHEETS:
            spec = writer.merge_suite_cases(spec)
        folder = os.path.join(IT_ROOT, spec["sheet"])
        written.append(writer.write(folder, spec))
    for path in written:
        print(path)
    print("%d suites written" % len(written))


if __name__ == "__main__":
    main(sys.argv)

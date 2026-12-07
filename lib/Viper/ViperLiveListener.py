# ViperLiveListener -- live run visualization, zero dependencies.
#
# A Robot Framework V3 listener that turns a test run into browsable HTML:
#
#   result/<run>/live/live.html        the live page: statistics, the test and
#                                      keyword that are running right now, the
#                                      recent message feed, the finished tests.
#                                      It reloads itself every second, so a
#                                      browser tab left open on it shows the
#                                      run as it goes.
#   result/<run>/live/sessions/        one transcript per test: every command
#                                      keyword with its arguments, the DUT
#                                      answers (the log messages), the status
#                                      and the elapsed time. This is the CLI
#                                      session of the test, readable on a page.
#   result/<run>/live/index.html       the summary of the run: totals, every
#                                      suite and test, links to the transcripts
#                                      and to the raw session logs.
#
# The raw SSH sessions themselves are recorded by ViperSSH as
# result/<run>/<suite>/_ssh_*.log. On every end_suite this listener renders
# those files to HTML next to them, so a session can be opened in a browser.
#
# Everything is a static file: open result/<run>/live/live.html in a browser
# and the run is visible as it goes (the page reloads itself every second).
#
# The listener never writes into the log.html of the run except one link per
# finished test ("会话转写") that points at the transcript of the test.
#
# Usage:
#
#   robot --listener lib/Viper/ViperLiveListener.py ...
#   ./run_it.sh                        (the campaign enables it by default)
#   ./run_it.sh --no-live              (to turn it off)
#
# Every secret that passes through the keyword arguments (the password of the
# SSH settings, for example) is redacted before it reaches a page.
#
# The listener must never break the run: every file write is wrapped in a
# try/except that only logs to the console.

import html as _html
import os
import re
import time
from datetime import datetime

from robot.api import logger
from robot.libraries.BuiltIn import BuiltIn

ROBOT_LISTENER_API_VERSION = 3

# (key)(separator)(value) -- the value is replaced, the separator kept. Two
# shapes: a quoted value (eaten up to its closing quote, so a password with a
# space is fully hidden) and an unquoted value (stopped at whitespace so the
# rest of a command line survives).
_REDACT = re.compile(
    r"(?i)(?P<key>password|passwd|secret|token|api[_-]?key)"
    r"(?:"
    r"(?P<sep>['\"]?\s*[:=]\s*['\"])(?P<val>[^'\"]*)"
    r"|"
    r"(?P<sep2>['\"]?\s*[:=]\s*)(?P<val2>[^'\",}\s]+)"
    r")")

_LONG_ARG = 220        # keyword arguments longer than this are truncated
_FEED_MAX = 60         # messages kept on the live page
_TEST_MSGS_MAX = 300   # messages kept per test transcript
_KW_MSGS_MAX = 120     # messages kept per keyword
_WRITE_MIN_GAP = 0.25  # seconds between two rewrites of live.html

# Robot's own startup/library-import messages; they flood the live page.
_NOISE = re.compile(
    r"^(Created keyword|Imported library|In library|Adding keyword|"
    r"Removed library|Tests execution ended|Test execution started|"
    r"Test execution finished|Parsing file|Settings:|Arguments: |"
    r"Exited|Exiting)")


def _redact(text):
    def _hide(match):
        sep = match.group("sep") or match.group("sep2")
        return match.group("key") + sep + "<redacted>"
    return _REDACT.sub(_hide, str(text))


def _short(text, limit=_LONG_ARG):
    text = _redact(text)
    if len(text) <= limit:
        return text
    return text[:limit] + " ..."


def _esc(text):
    return _html.escape(_redact(str(text)), quote=True)


def _stamp():
    return datetime.now().strftime("%H:%M:%S")


def _stamp_full():
    return datetime.now().strftime("%Y-%m-%d %H:%M:%S")


def _secs(timedelta):
    return f"{timedelta.total_seconds():.1f}s"


def _resolve(text):
    """Resolve the ${variables} of a keyword argument, so the flow shows the
    real value the command ran with instead of the variable reference. A
    value that cannot be resolved (a ${name} from another scope) stays as it
    is; nothing here may raise.
    """
    if not isinstance(text, str) or "${" not in text:
        return _short(text)
    try:
        text = BuiltIn().replace_variables(text)
    except Exception:
        return _short(text)
    return _short(text)


def _safe_name(name):
    return re.sub(r"[^A-Za-z0-9_.-]", "_", str(name))


_PAGE_CSS = """
body { font-family: -apple-system, "Segoe UI", Roboto, sans-serif; margin: 16px; background: #f6f7f9; color: #222; }
h1 { font-size: 20px; margin: 4px 0 2px; }
h2 { font-size: 16px; margin: 20px 0 6px; }
h3 { font-size: 14px; margin: 14px 0 6px; }
p.sub { color: #666; margin: 2px 0 12px; }
table { border-collapse: collapse; width: 100%; }
th, td { text-align: left; padding: 4px 10px; border-bottom: 1px solid #e0e0e0; font-size: 13px; }
th { background: #eaecef; }
.badge { display: inline-block; padding: 1px 8px; border-radius: 9px; font-size: 12px; font-weight: 600; }
.PASS { background: #d4edda; color: #155724; }
.FAIL { background: #f8d7da; color: #721c24; }
.SKIP { background: #fff3cd; color: #856404; }
.RUN { background: #cce5ff; color: #004085; }
.NOT_RUN { background: #eceff1; color: #607d8b; }
.sicon { font-weight: 700; margin-right: 6px; }
.time { color: #888; font-size: 12px; margin-left: 8px; }
/* the flow: one card per executed step, arrows between them */
.flow { margin: 8px 0; }
.step { border: 1px solid #d8dde3; border-left: 4px solid #8a93a0; border-radius: 8px; background: #fff; margin: 10px 0; padding: 8px 10px 6px; box-shadow: 0 1px 2px rgba(0,0,0,.05); }
.step.PASS { border-left-color: #28a745; }
.step.FAIL { border-left-color: #dc3545; }
.step.SKIP { border-left-color: #e6a700; }
.step.NOT_RUN { border-left-color: #9aa4ad; opacity: .6; }
.step.RUN { border-left-color: #0d6efd; animation: pulse 1.6s infinite; }
@keyframes pulse { 0% { box-shadow: 0 0 0 0 rgba(13,110,253,.28); } 70% { box-shadow: 0 0 0 7px rgba(13,110,253,0); } 100% { box-shadow: 0 0 0 0 rgba(13,110,253,0); } }
.step:not(:last-child)::after { content: "\\2193"; display: block; text-align: center; color: #8a93a0; font-size: 15px; margin: 2px 0 -4px; }
.step-head { margin-bottom: 3px; }
.kn { font-weight: 600; font-family: ui-monospace, "Cascadia Mono", Consolas, monospace; font-size: 13px; }
.cmd { font-family: ui-monospace, "Cascadia Mono", Consolas, monospace; font-size: 12.5px; color: #333; background: #f4f6f8; border-radius: 4px; padding: 3px 7px; margin: 3px 0; word-break: break-all; }
.expect { color: #1a7f37; font-size: 12.5px; margin: 2px 0; }
.actual { color: #333; font-size: 12.5px; margin: 2px 0; }
.out { margin: 4px 0 2px 0; }
.m { font-family: ui-monospace, "Cascadia Mono", Consolas, monospace; font-size: 12px; margin: 1px 0; white-space: pre-wrap; word-break: break-all; }
.m.INFO { color: #333; }
.m.WARN { color: #8a6d1a; }
.m.ERROR, .m.FAIL { color: #a11; font-weight: 600; }
a { color: #0b5cad; }
pre { font-family: ui-monospace, "Cascadia Mono", Consolas, monospace; font-size: 12px; background: #0e1116; color: #d4d4d4; padding: 12px; border-radius: 6px; white-space: pre-wrap; word-break: break-all; }
.docbox { background: #fff; border: 1px dashed #b9c2cb; border-radius: 8px; padding: 8px 14px; margin: 8px 0; }
.docbox ol { margin: 4px 0; padding-left: 20px; }
.docbox li { font-size: 13px; margin: 2px 0; }
.legend { color: #666; font-size: 12px; margin: 6px 0 0; }
.legend span { margin-right: 12px; }
"""


# Status icons: unicode symbols that render on every system (no emoji font).
_STATUS_ICON = {"PASS": "✓", "FAIL": "✗", "SKIP": "⊘", "RUN": "⟳",
                "RUNNING": "⟳", "DONE": "✓", "NOT RUN": "○"}


def _icon(status):
    return _STATUS_ICON.get(status, "?")


def _badge(status, text=None):
    return (f'<span class="badge {status}">{_icon(status)} '
            f'{_esc(text or status)}</span>')


def _legend():
    parts = "".join(
        f'<span>{_icon(s)} {s}</span>' for s in
        ("PASS", "FAIL", "SKIP", "RUN", "NOT RUN"))
    return f'<p class="legend">{parts}</p>'


def _expect_actual(kw):
    """For a standard assertion keyword, split the arguments into the actual
    and the expected value, so the page can show both sides of the check.
    """
    args = [a for a in kw.get("args", [])]
    name = kw.get("kwname", "")
    if not args:
        return None
    if re.match(r"^Should Not Be Equal", name):
        return args[0], "≠ " + str(args[-1])
    if re.match(r"^Should Be Equal", name):
        return args[0], args[-1]
    if re.match(r"^Should Contain", name):
        return args[0], args[-1]
    if re.match(r"^Should (Start With|End With|Match)", name):
        return args[0], args[-1]
    return None


def _page(title, body, live=False):
    reload = ('<script>setTimeout(function(){location.reload();},1000);</script>'
              if live else '')
    return (
        "<!doctype html><html><head><meta charset=\"utf-8\">"
        f"<title>{_esc(title)}</title>"
        f"<style>{_PAGE_CSS}</style>{reload}</head><body>{body}</body></html>")


class ViperLiveListener(object):
    def __init__(self):
        self._root = None            # the output directory of the run
        self._version = None
        self._started = time.time()
        self._done = False
        self._counts = {"PASS": 0, "FAIL": 0, "SKIP": 0}
        self._tests = []             # finished tests, newest last
        self._suites = []            # finished suites
        self._current_suite = None
        self._current_test = None
        self._stack = []             # running keywords
        self._feed = []              # recent messages for the live page
        self._last_write = 0.0

    # ------------------------------------------------------------------ utils

    def _outdir(self):
        # ${OUTPUT DIR} is not set while Robot logs its startup messages (a
        # message event arrives before the first suite starts), so a call that
        # finds nothing must be retried later, not cached as "the working
        # directory". Only close() falls back when the value never appeared.
        if self._root is None:
            try:
                root = BuiltIn().get_variable_value("${OUTPUT DIR}")
            except Exception:
                root = None
            if root:
                self._root = str(root)
        return self._root

    def _live_dir(self):
        root = self._outdir()
        if root is None:
            return None
        path = os.path.join(root, "live")
        try:
            os.makedirs(path, exist_ok=True)
        except OSError:
            pass
        return path

    def _session_dir(self):
        live = self._live_dir()
        if live is None:
            return None
        path = os.path.join(live, "sessions")
        try:
            os.makedirs(path, exist_ok=True)
        except OSError:
            pass
        return path

    def _suite_folder(self, data):
        # ViperSSH writes its session logs into
        # ${RESULT_ROOT_PATH}/<suite name without the '#'>. Mirror that.
        root = self._outdir()
        if root is None:
            return None
        name = str(data.name).rsplit("#", 1)[-1]
        return os.path.join(root, _safe_name(name))

    def _write(self, path, content):
        try:
            with open(path, "w", encoding="utf-8") as handle:
                handle.write(content)
        except OSError as error:
            logger.console(f"\n\tViperLiveListener: cannot write {path}: {error}")

    def _note(self, message, level="INFO"):
        # A live page is open in the browser; the console is the only place a
        # listener problem can be reported without touching the log.
        logger.console(f"\n\tViperLiveListener: {message}")

    def _throttle(self):
        now = time.time()
        if now - self._last_write < _WRITE_MIN_GAP:
            return
        self._last_write = now
        self._render_live()

    # ------------------------------------------------------------ live events

    def start_suite(self, data, result):
        self._current_suite = {
            "name": str(data.name),
            "longname": str(data.longname),
            "tests": [],
        }
        self._render_live()

    def end_suite(self, data, result):
        suite = self._current_suite
        if suite is None:
            suite = {"name": str(data.name), "longname": str(data.longname), "tests": []}
        suite.setdefault("tests", [])
        status = getattr(result, "status", None)
        elapsed = getattr(result, "elapsed_time", None)
        suite["status"] = str(status)
        suite["elapsed"] = _secs(elapsed) if elapsed else ""
        suite["sessions"] = self._render_suite_logs(data)
        self._suites.append(suite)
        self._current_suite = None
        self._render_live()

    def start_test(self, data, result):
        self._current_test = {
            "name": str(data.name),
            "longname": str(data.longname),
            "tags": [str(t) for t in data.tags],
            "keywords": [],
            "messages": [],
            "start": time.time(),
        }
        self._render_live()

    def end_test(self, data, result):
        test = self._current_test
        if test is None:
            test = {"name": str(data.name), "longname": str(data.longname),
                    "tags": [], "keywords": [], "messages": []}
        test["status"] = str(result.status)
        test["elapsed"] = _secs(result.elapsed_time)
        test["message"] = _redact(getattr(result, "message", "") or "")
        test["file"] = self._render_transcript(data, test)
        self._counts[str(result.status)] = self._counts.get(str(result.status), 0) + 1
        self._tests.append(test)
        if self._current_suite is not None:
            self._current_suite["tests"].append(test)
        self._current_test = None
        # One link into log.html per test, pointing at the transcript.
        if test["file"]:
            rel = os.path.join("live", "sessions", test["file"])
            logger.info(
                f'<a href="{_esc(rel)}">会话转写</a> '
                f'({_esc(test["status"])}, {_esc(test["elapsed"])})',
                html=True)
        self._render_live()

    def start_keyword(self, data, result):
        if getattr(data, "type", "KEYWORD") not in ("KEYWORD", "SETUP", "TEARDOWN"):
            return
        self._stack.append({
            "name": str(data.name),
            "kwname": str(getattr(data, "kwname", data.name)),
            "args": [_resolve(a) for a in getattr(data, "args", ())],
            "messages": [],
            "start": time.time(),
            "status": "RUN",
            "elapsed": "",
        })
        self._throttle()

    def end_keyword(self, data, result):
        if not self._stack:
            return
        if getattr(data, "type", "KEYWORD") not in ("KEYWORD", "SETUP", "TEARDOWN"):
            return
        entry = self._stack.pop()
        entry["status"] = str(result.status)
        entry["elapsed"] = _secs(result.elapsed_time)
        parent = self._stack[-1] if self._stack else None
        if self._current_test is not None:
            holder = self._current_test["keywords"]
            if parent is not None:
                # the parent is the current top of the stack; its children
                # hang on the parent's last "sub" slot
                parent.setdefault("sub", []).append(entry)
            else:
                holder.append(entry)
        self._throttle()

    def message(self, data):
        level = str(data.level)
        text = _redact(str(data.message))
        # Robot logs its own housekeeping at the start of a run ("Imported
        # library ...", "Created keyword ...", "Parsing file ..."). It is a
        # wall of noise on the live page and carries no signal, so it is
        # dropped before it reaches the feed or a transcript.
        if _NOISE.match(text):
            return
        # The live feed.
        self._feed.append((_stamp(), level, text))
        del self._feed[:-_FEED_MAX]
        # The transcript of the current test: attach to the running keyword.
        holder = None
        for entry in reversed(self._stack):
            if entry["status"] == "RUN":
                holder = entry
                break
        if holder is None:
            holder = self._current_test
        if holder is not None:
            holder.setdefault("messages", []).append((level, text))
            limit = _KW_MSGS_MAX if holder is not self._current_test else _TEST_MSGS_MAX
            del holder["messages"][:-limit]
        self._throttle()

    def close(self):
        self._done = True
        self._render_live()
        self._render_index()
        live = self._live_dir() or os.path.join(os.getcwd(), "live")
        self._note(f"done in {time.time() - self._started:.1f}s, "
                   f"{self._counts} tests, live pages under "
                   f"{os.path.join(live, 'index.html')}")

    # ----------------------------------------------------------------- render

    def _render_live(self):
        out = self._live_dir()
        if out is None:
            return  # ${OUTPUT DIR} is not set yet; the next event retries
        counts = self._counts
        status = "DONE" if self._done else "RUNNING"
        # The step that is running right now: the command keyword at the top
        # of the stack, rendered as a highlighted RUN node of the flow.
        if self._stack:
            now_node = self._render_step(self._stack[-1], compact=True)
        else:
            now_node = '<p class="sub">no command running</p>'
        # The flow of the running test so far, with the running step on top.
        flow = ""
        if self._current_test is not None:
            steps = [self._render_step(k, compact=True)
                     for k in self._current_test["keywords"]]
            if self._stack:
                steps.append(self._render_step(self._stack[-1], compact=True))
            flow = (f"<h2>current test · {_esc(self._current_test['longname'])}</h2>"
                    f"<div class=\"flow\">{''.join(steps) or '<p class=\"sub\">running</p>'}</div>")
        rows = "".join(
            f"<tr><td>{_esc(t['longname'])}</td>"
            f"<td>{_badge(t['status'])}</td>"
            f"<td>{_esc(t['elapsed'])}</td></tr>"
            for t in self._tests[-25:])
        feed = "".join(
            f"<div class=\"m {level}\">[{stamp}] {_esc(text)}</div>"
            for stamp, level, text in self._feed[-25:])
        body = (
            f"<h1>Viper IT · {_esc(self._version or os.path.dirname(out))}</h1>"
            f"<p class=\"sub\">started {_stamp_full()} · {status} · "
            f"elapsed {time.time() - self._started:.0f}s</p>"
            f"<p>{_badge(status, status)} "
            f"{_badge('PASS', str(counts['PASS']) + ' passed')} "
            f"{_badge('FAIL', str(counts['FAIL']) + ' failed')} "
            f"{_badge('SKIP', str(counts['SKIP']) + ' skipped')}</p>"
            f"<h2>now</h2><div class=\"flow\">{now_node}</div>"
            f"{flow}"
            f"<h2>finished tests (last {len(self._tests[-25:])})</h2>"
            f"<table><tr><th>test</th><th>status</th><th>time</th></tr>{rows}</table>"
            f"<h2>message feed</h2>{feed}"
            f"{_legend()}"
        )
        self._write(os.path.join(out, "live.html"), _page("live", body, live=True))

    def _render_transcript(self, data, test):
        session_dir = self._session_dir()
        if session_dir is None:
            return None
        name = f"{_safe_name(str(data.longname).replace('.', '__'))}.html"
        path = os.path.join(session_dir, name)
        tags = " ".join(f"#{_esc(t)}" for t in test.get("tags", ()))
        # The doc of the test holds the steps of the template ("Step 1. ..."),
        # i.e. the expected flow; render it as a box above the executed flow.
        doc = str(getattr(data, "doc", "") or "")
        docbox = ""
        if doc:
            steps = [line.strip() for line in doc.splitlines() if line.strip()]
            lis = "".join(f"<li>{_esc(s)}</li>" for s in steps)
            docbox = (f"<h2>模板步骤（预期）</h2>"
                      f"<div class=\"docbox\"><ol>{lis}</ol></div>")
        steps = [self._render_step(k) for k in test.get("keywords", [])]
        msgs = self._render_msgs(test.get("messages", []))
        failure = ""
        if test.get("message"):
            failure = (f"<h2>失败详情</h2>"
                       f"<pre>{_esc(test.get('message', ''))}</pre>")
        body = (
            f"<h1>{_esc(data.longname)}</h1>"
            f"<p class=\"sub\">{_badge(test['status'])} · "
            f"{_esc(test['elapsed'])} · {tags}</p>"
            f"<p class=\"sub\"><a href=\"../live.html\">live page</a> · "
            f"<a href=\"../index.html\">run summary</a></p>"
            f"{docbox}{msgs}"
            f"<h2>执行流程</h2>"
            f"<div class=\"flow\">{''.join(steps) or '<p class=\"sub\">no step executed</p>'}</div>"
            f"{failure}{_legend()}"
        )
        self._write(path, _page(f"{data.longname}", body))
        return name

    def _render_step(self, kw, depth=0, compact=False):
        # One node of the execution flow: the command keyword, its arguments
        # (the command line), the expected and the actual value when the
        # keyword is an assertion, and the DUT answers (the log messages).
        args = " &nbsp; ".join(_esc(a) for a in kw.get("args", ())) if kw.get("args") else ""
        lines = [f'<div class="step {kw["status"]}" style="margin-left:{min(depth, 5) * 18}px">']
        lines.append(
            f'<div class="step-head"><span class="sicon">{_icon(kw["status"])}</span>'
            f'<span class="kn">{_esc(kw["kwname"])}</span>'
            f'{_badge(kw["status"])}<span class="time">{_esc(kw["elapsed"])}</span></div>')
        if args:
            lines.append(f'<div class="cmd">{args}</div>')
        if not compact:
            expected_actual = _expect_actual(kw)
            if expected_actual:
                actual, expected = expected_actual
                lines.append(f'<div class="expect">期望: {_esc(expected)}</div>')
                lines.append(f'<div class="actual">实际: {_esc(actual)}</div>')
        messages = kw.get("messages", [])
        if compact:
            messages = [m for m in messages if m[0] in ("FAIL", "ERROR", "WARN")]
        if messages:
            lines.append(f'<div class="out">{self._render_msgs(messages)}</div>')
        lines.append("</div>")
        head = "\n".join(lines)
        subs = "".join(self._render_step(sub, depth + 1, compact)
                       for sub in kw.get("sub", []))
        return head + subs

    def _render_msgs(self, messages):
        return "".join(
            f"<div class=\"m {level}\">{_esc(text)}</div>"
            for level, text in messages)

    def _render_suite_logs(self, data):
        # Render every ViperSSH session log of the suite to HTML, next to it.
        folder = self._suite_folder(data)
        links = []
        if folder is None:
            return links
        try:
            names = sorted(os.listdir(folder))
        except OSError:
            return links
        for name in names:
            if not name.endswith(".log"):
                continue
            source = os.path.join(folder, name)
            target = os.path.join(folder, name[:-4] + ".html")
            try:
                with open(source, "r", encoding="utf-8", errors="replace") as handle:
                    content = handle.read()
                body = (
                    f"<h1>{_esc(data.name)} :: {_esc(name)}</h1>"
                    f"<p class=\"sub\">raw SSH session, recorded by ViperSSH · "
                    f"<a href=\"../live/index.html\">run summary</a></p>"
                    f"<pre>{_esc(content)}</pre>")
                self._write(target, _page(name, body))
                links.append(name)
            except OSError as error:
                self._note(f"cannot render {source}: {error}")
        return links

    def _render_index(self):
        out = self._live_dir()
        if out is None:
            out = os.path.join(os.getcwd(), "live")  # last resort, at close()
        suites_rows = []
        for suite in self._suites:
            # Intermediate container suites (a directory that only groups
            # others) carry no tests and no sessions of their own; the leaves
            # below them already tell the whole story.
            if not suite.get("tests") and not suite.get("sessions"):
                continue
            tests = "".join(
                f"<tr><td>{_esc(t['longname'])}</td>"
                f"<td>{_badge(t['status'])}</td>"
                f"<td>{_esc(t['elapsed'])}</td>"
                f"<td><a href=\"sessions/{_esc(t['file'])}\">会话转写</a></td></tr>"
                for t in suite.get("tests", []))
            logs = " ".join(
                f"<a href=\"../{_safe_name(suite['name'].rsplit('#', 1)[-1])}/"
                f"{_esc(n[:-4])}.html\">{_esc(n)}</a>"
                for n in suite.get("sessions", [])) or "—"
            suites_rows.append(
                f"<h2>{_esc(suite['longname'])}"
                f" {_badge(suite.get('status', ''))} {_esc(suite.get('elapsed', ''))}</h2>"
                f"<p class=\"sub\">SSH sessions: {logs}</p>"
                f"<table><tr><th>test</th><th>status</th><th>time</th>"
                f"<th>transcript</th></tr>{tests}</table>")
        counts = self._counts
        body = (
            f"<h1>Viper IT run summary</h1>"
            f"<p class=\"sub\">started {_stamp_full()} · "
            f"{time.time() - self._started:.0f}s · "
            f"{_badge('PASS', str(counts['PASS']) + ' passed')} "
            f"{_badge('FAIL', str(counts['FAIL']) + ' failed')} "
            f"{_badge('SKIP', str(counts['SKIP']) + ' skipped')} · "
            f"<a href=\"live.html\">live page</a></p>"
            f"{''.join(suites_rows)}{_legend()}")
        self._write(os.path.join(out, "index.html"),
                    _page("run summary", body))
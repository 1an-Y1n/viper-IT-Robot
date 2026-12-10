import base64
import hashlib
import os
import re
import socket
import time
from datetime import datetime

import paramiko

from robot.api import logger
import robot.utils.asserts
from robot.libraries.BuiltIn import BuiltIn

from ViperLogUtils import redact_ssh_setting


# Keep the first KEXINIT small for older DUT SSH servers that may drop large
# initial packets before key exchange negotiation can begin.
DUT_DISABLED_KEX = (
    "mlkem768x25519-sha256",
    "sntrup761x25519-sha512@openssh.com",
)

# The width of one line of the base64 payload that is written to the DUT. Every
# line of a here-document goes through the line discipline of the PTY, which
# cuts a line that is longer than 4095 characters, so the payload is wrapped
# well below that.
WRITE_LINE_WIDTH = 76
# The tag that ends the here-document of a file that is written. It is not a
# word of the base64 alphabet, so no line of a payload can be taken for it.
WRITE_HEREDOC_TAG = "IT_WRITE_EOF"
# One line of base64, used to cut the read back of a file out of the buffer of
# the shell.
BASE64_LINE = re.compile(r'[A-Za-z0-9+/=]+')
# What a terminal may put in front of the output of a command: the escape
# sequences that readline prints when it hands the terminal to the command and
# takes it back (bracketed paste from bash 5.1 on), and a carriage return.
TERMINAL_NOISE = re.compile(r'\x1b\[[0-9;?]*[ -/]*[@-~]|\r')
# The line that ends a script that was sent to the shell. The number comes out
# of $RANDOM, so the line can only be what the command printed: the echo of
# the command line carries "$RANDOM" and never a number, whatever the terminal
# makes of the echo.
SCRIPT_END = re.compile(r'IT_END_[0-9]+')


def _printed_line(text, name):
    """Find the line "<name>=<number>" that a script printed.

    Returns the text in front of the line and the number, or the whole text and
    None when the line is not there. Only a printed line matches: the echo of
    the command line carries the name with "$?" in it, never a number.
    """
    match = re.search(r'%s=(-?[0-9]+)' % re.escape(name), text)
    if match is None:
        return text, None
    return text[:match.start()], int(match.group(1))


class _LineStamper(object):
    """Render received text as timestamped lines: "[YYYY-MM-DD HH:MM:SS.mmm] <line>".

    A line is stamped with the moment the chunk carrying its newline arrived, so
    lines that share a timestamp genuinely arrived together. Chunk boundaries do
    not match line boundaries (the command echo comes back character by
    character), hence the pending buffer: a line is only emitted once its
    newline shows up.
    """

    def __init__(self):
        self._lines = []
        self._pending = ''
        self._last_stamp = None

    @staticmethod
    def _now():
        return datetime.now().strftime('%Y-%m-%d %H:%M:%S.%f')[:-3]

    def feed(self, text):
        stamp = self._now()
        self._last_stamp = stamp
        self._pending += text
        parts = self._pending.split('\n')
        self._pending = parts.pop()          # keep the incomplete tail
        for line in parts:
            self._lines.append(f"[{stamp}] {line.rstrip(chr(13))}")

    def render(self):
        lines = list(self._lines)
        if self._pending:
            # e.g. the trailing prompt, which never carries a newline
            stamp = self._last_stamp if self._last_stamp is not None else self._now()
            lines.append(f"[{stamp}] {self._pending}")
        if not lines:
            return ''
        return "\n".join(lines) + "\n"


class ViperSSH(object):
    # SSH (paramiko) interactive-shell library for Viper management port.
    # Ported from the proven SSHConnection class used in PAB_LongRun, refactored
    # into Robot Framework style (SUITE scope, robot.api.logger, PASS<>/FAIL<>).
    #
    # Three interface levels are supported. FDX is the login default and acts as
    # the hub: every transition goes "back to FDX first, then into the target".
    # One instance = one connection pinned to one level; use "WITH NAME" to open
    # several instances (one per level), or keep a single instance and switch
    # with the "Ensure Level" keyword.
    #
    # The session is opened once by "Connect" and kept for the whole suite. A
    # session that died in between is rebuilt by the keywords themselves and put
    # back on the level this instance was pinned to, so callers never have to
    # check the connection.
    __version__ = 'V1.0.3'
    __date__ = '2026/08/04'
    __author__ = "Jet Qian"
    ROBOT_LIBRARY_SCOPE = 'SUITE'

    # "enter" / "exit" hold the exact string to send (terminator included),
    # because HAL is left with Ctrl+D (EOF) which must NOT carry a newline.
    # FDX has no "exit": sending exit at FDX drops the whole SSH session, so
    # keeping it None structurally prevents navigation from ever doing that.
    LEVELS = {
        "FDX": {"prompt": "FDX-AMP>$ ", "enter": None, "exit": None},
        "ROOT": {"prompt": "bash-3.2# ", "enter": "debug shell\n", "exit": "exit\n"},
        "HAL": {"prompt": "hal> ", "enter": "debug hal\n", "exit": "\x04"},
    }

    def __init__(self):
        self._setting = None
        self._level = "FDX"
        self._connection = None
        self._channel = None
        # Default main log: every buffer lands here unless a log_name is given.
        file_timestamp = datetime.now().strftime("%m%d_%H%M%S")
        self._main_log_name = f"_ssh_{file_timestamp}.log"
        self._var_checked = False
        # True when the DUT closed the session under a running command.
        self._connection_lost = False

    @property
    def _result_root_path(self):
        return BuiltIn().get_variable_value("${RESULT_ROOT_PATH}")

    @property
    def _log_folder(self):
        # Log_Folder = ${RESULT_ROOT_PATH} / ${SUITE NAME}.rsplit('#')[-1]
        suite_full_name = BuiltIn().get_variable_value("${SUITE NAME}")
        suite_name = suite_full_name.rsplit('#')[-1]
        return os.path.join(self._result_root_path, suite_name)

    # Check and Warn if pre-defined variables are not declared in robot framework by user.
    # One-shot on purpose: this must NOT run from __init__, because libdoc instantiates
    # the library outside any Robot execution context and BuiltIn() would raise there.
    def _check_robot_variable(self):
        if self._var_checked:
            return
        #${RESULT_ROOT_PATH}
        rslt = BuiltIn().get_variable_value("${RESULT_ROOT_PATH}")
        if rslt is None:
            robot.utils.asserts.fail("ERROR<>Can NOT find \"$RESULT_ROOT_PATH\" in robot")
        self._var_checked = True

    @property
    def _is_connected(self):
        # 1. object exist
        if self._connection is None:
            return False
        # 2. transport exist and active
        transport = self._connection.get_transport()
        if transport is None or not transport.is_active():
            return False
        return True

    def connect(self, ssh_setting, level="FDX", main_log_name=None):
        """Open an SSH connection, then navigate to the given interface level.

        *Steps*

        1) Open SSH connection and an interactive shell channel

        2) Drain the login banner until the FDX prompt is seen

        3) Navigate to ``level`` if it is not FDX

        *Arguments Detail*

        ``ssh_setting:``    dict with keys host / port / username / password / timeout
                            (the "prompt" key is NOT needed, the level decides the prompt).

        ``level:``          FDX / ROOT / HAL, default is FDX. It is stored as this
                            instance's level and restored automatically on reconnect.

        ``main_log_name:``  file name of the main console log. Real path is
                            ${RESULT_ROOT_PATH}/<suite>/<main_log_name>. Every Send /
                            Send And Return without its own log_name appends here.
                            Default is "_ssh_<MMDD_hhmmss>.log".

        *Examples:*
        | Connect | ssh_setting=${SSH.MNGT} |
        | Connect | ssh_setting=${SSH.MNGT} | level=ROOT | main_log_name=root_ssh.log |
        """
        safe_ssh_setting = redact_ssh_setting(ssh_setting)
        arg_info = f"ssh_setting={safe_ssh_setting}, level={level}, main_log_name={main_log_name}"
        logger.write(f"[Arguments]: {arg_info}", 'INFO')
        logger.console(f"\n\tViperSSH - Connect : {arg_info}")

        self._check_robot_variable()
        self._check_level(level)
        self._setting = ssh_setting
        self._level = level
        if main_log_name is not None:
            self._main_log_name = main_log_name
        # The DUT takes the TCP connection before its sshd can answer, so a
        # connection that is reset while the banner is read is a normal event
        # right after a reboot or while the amplifier is busy with something.
        #
        # The DUT also refuses the login for a while when its clock is behind
        # the date the password of the account was changed: PAM says "account
        # amp_admin has password changed in future" and denies the session.
        # The clock of the DUT jumps around (it starts at 1970 after a
        # reboot), so this happens now and then and lasts a minute or two.
        # The connect is therefore tried for about two minutes.
        attempts = 6
        for attempt in range(1, attempts + 1):
            try:
                self._open_session()
                return
            except AssertionError as error:
                if attempt == attempts:
                    raise
                logger.write(
                    f"the connect failed ({error}), trying again in 20s", 'WARN')
                time.sleep(20)

    def _open_session(self):
        # Build the session from the setting stored by "Connect", then put it back
        # on this instance's level: a freshly built session always lands on FDX.
        # Shared by Connect and by the automatic reconnect in _ensure_connected.
        setting = self._setting
        target = setting.get('name') or setting.get('host')
        try:
            self.close()
            connection = paramiko.SSHClient()
            connection.set_missing_host_key_policy(paramiko.AutoAddPolicy())
            # Robot passes every &{dict} value as a string, but paramiko needs an
            # int port and does arithmetic on timeout (time.time() + timeout).
            connection.connect(
                hostname=setting['host'],
                port=int(setting['port']),
                username=setting['username'],
                password=setting['password'],
                timeout=float(setting['timeout']),
                disabled_algorithms={"kex": DUT_DISABLED_KEX},
            )
            self._connection = connection
            self._invoke()
            # Detect a silently dropped link in tens of seconds instead of
            # waiting for the TCP timeout.
            connection.get_transport().set_keepalive(30)
            msg = "PASS<>Connect to SSH"
        except socket.timeout:
            msg = f"FAIL<>Connect to {target} time out {setting.get('timeout')}."
        except paramiko.SSHException as ssh_exception:
            msg = f"FAIL<>Connect to {target} fail, SSH Error : {ssh_exception}"
        except Exception as e:
            msg = f"FAIL<>Connect to {target} fail, Unexpected error {e}"

        judge_flag, judge_content = self._log_judgement(msg)
        if judge_flag:
            logger.write(judge_content, 'INFO')
        else:
            robot.utils.asserts.fail(judge_content)

        # Consume the login banner so the buffer starts from a clean baseline,
        # otherwise level detection would match against leftover banner text.
        self._drain_to_prompt(self.LEVELS["FDX"]["prompt"])
        if self._level != "FDX":
            self._goto_level(self._level)

    def _ensure_connected(self):
        # Called by every keyword that talks to the channel: the session is kept
        # open across tests (SUITE scope), so it can die between two keywords.
        if self._setting is None:
            robot.utils.asserts.fail("FAIL<>No SSH session, call Connect first")
        if self._is_connected and self._channel is not None:
            return
        logger.write("SSH connection is down, reconnecting.", 'WARN')
        # _open_session navigates back to self._level for us
        self._open_session_with_retry()

    def _open_session_with_retry(self, attempts=6, pause=10):
        """Open the session and wait for the DUT to take the connections again.

        The DUT stops taking new connections for a while when it is busy with
        something on the RF board: a raw write there, or a write of 0.00 dB
        on the attenuation in front of the LNA of the north port, leaves the
        unit unreachable for a minute or two, and the connect gives up after
        the timeout of the setting (10 s). A command that runs into that
        gives up with it, and so does every command after it, because each
        of them finds the DUT just as busy. One busy minute turned the rest
        of a test item into a row of "connect time out".

        So the connect waits for the DUT here: six attempts of 10 s each,
        which covers the outage that was measured (100 s). The attempt that
        succeeds is the one that is used; when none of them succeeds, the
        error of the last one is the error of the command.
        """
        last = None
        for attempt in range(1, attempts + 1):
            try:
                self._open_session()
                return
            except AssertionError as error:
                last = error
                logger.write(
                    f"the DUT does not take the connection yet ({error}),"
                    f" trying again in {pause}s ({attempt}/{attempts})", 'WARN')
                time.sleep(float(pause))
        raise last

    def ensure_level(self, level):
        """Navigate to the given interface level, whichever level we are on now.

        All transitions go through FDX: leave the current level back to FDX first,
        then enter the target level.

        *Arguments Detail*

        ``level:``      FDX / ROOT / HAL. It becomes this instance's level, so a
                        later reconnect restores it.

        *Examples:*
        | Ensure Level | ROOT |
        | Ensure Level | HAL |
        """
        arg_info = f"level={level}"
        logger.write(f"[Arguments]: {arg_info}", 'INFO')
        logger.console(f"\n\tViperSSH - Ensure Level : {arg_info}")

        self._check_level(level)
        self._ensure_connected()
        self._goto_level(level)
        self._level = level
        logger.write(f"PASS<>Now at level {level}", 'INFO')

    def is_alive(self, timeout=5):
        """Say whether the DUT takes a connection right now.

        The answer comes fast on purpose. A keyword that waits for the DUT
        takes a minute, and this one is asked every few seconds while the
        unit is on its way down: the difference between "the DUT is still up"
        and "the DUT is gone" decides whether a reset has to be sent again.

        The connection is opened and closed again, so the session of the suite
        is not touched.

        *Arguments Detail*

        ``timeout:``    how long the connect may take in seconds

        RETURN => True when the DUT takes the connection, False when it does not

        *Examples:*
        | ${alive}= | Is Alive | timeout=5 |
        """
        logger.console("\n\tViperSSH - Is Alive")
        setting = self._setting
        if setting is None:
            logger.write("there is no session setting, the DUT cannot be reached", 'WARN')
            return False
        connection = paramiko.SSHClient()
        connection.set_missing_host_key_policy(paramiko.AutoAddPolicy())
        try:
            connection.connect(
                hostname=setting['host'],
                port=int(setting['port']),
                username=setting['username'],
                password=setting['password'],
                timeout=float(timeout),
                disabled_algorithms={"kex": DUT_DISABLED_KEX},
            )
            logger.write("the DUT takes the connection", 'INFO')
            return True
        except Exception as error:
            logger.write(f"the DUT does not take the connection: {error}", 'INFO')
            return False
        finally:
            try:
                connection.close()
            except Exception:
                pass

    def wait_for_connection(self, timeout=300, interval=10):
        """Wait until the DUT answers on the SSH channel again.

        A reboot takes the session down. The next keyword that talks to the
        channel rebuilds the session by itself, but the connect gives up after
        the connect timeout (10 s), which is much shorter than the boot of the
        DUT. This keyword waits for the DUT to come back instead.

        *Arguments Detail*

        ``timeout:``    how long to wait for the DUT in seconds
        ``interval:``   how long to wait between two attempts in seconds

        *Examples:*
        | Wait For Connection | timeout=300 | interval=10 |
        """
        logger.console("\n\tViperSSH - Wait For Connection")
        logger.write(
            f"[Arguments]: timeout={timeout}, interval={interval}", 'INFO')

        end = time.time() + float(timeout)
        while True:
            try:
                self._open_session()
                logger.write("PASS<>The DUT is back", 'INFO')
                return True
            except Exception as error:
                if time.time() >= end:
                    robot.utils.asserts.fail(
                        f"FAIL<>The DUT did not come back within {timeout}s: {error}")
                logger.write(
                    f"the DUT is not back yet ({error}), waiting {interval}s", 'INFO')
                time.sleep(float(interval))

    def get_current_level(self):
        """Detect and return the interface level the session is currently on.

        RETURN => "FDX" / "ROOT" / "HAL"

        *Examples:*
        | ${level}= | Get Current Level |
        """
        logger.console("\n\tViperSSH - Get Current Level")

        if self._channel is None:
            robot.utils.asserts.fail("FAIL<>SSH channel not established, call Connect first")
        level = self._detect_level()
        logger.write(f"PASS<>Current level is {level}", 'INFO')
        return level

    def send(self, cmd_str, prompt=None, resp_timeout=5, log_name=None):
        """Send a command and wait for prompt, judged as PASS<>/FAIL<>.

        This keyword does NOT check the current level. Call "Ensure Level" first
        when the command belongs to another interface level.

        This keyword is intended for simple CLI operations.
        If your command might trigger a lengthy process on the DUT
        (e.g., "reboot," "load default," or "firmware upgrade" commands),
        make sure you can manage the process flow accordingly.

        *Arguments Detail*

        ``cmd_str:``     command to send over the interactive shell

        ``prompt:``         waiting prompt, default is the prompt of this instance's level

        ``resp_timeout:``   seconds to wait for the prompt (default 5)

        ``log_name:``       file name to append the received buffer to. Real path is
                            ${RESULT_ROOT_PATH}/<suite>/<log_name>. Default is the main
                            log assigned at Connect.

        *Examples:*
        | Send | uptime |
        | Send | debug sc_cli get_pab_status | resp_timeout=10 | log_name=pab.log |
        """
        arg_info = f"cmd_str={cmd_str}, prompt={prompt}, resp_timeout={resp_timeout}, log_name={log_name}"
        logger.write(f"[Arguments]: {arg_info}", 'INFO')
        logger.console(f"\n\tViperSSH - Send : {arg_info}")

        self._ensure_connected()
        flag, buff, stamped = self._cmd_recv_with_retry(cmd_str, prompt, resp_timeout)
        # logger.write(buff, 'DEBUG')
        self._save_log(log_name, stamped)
        judge_flag, judge_content = self._log_judgement(flag)
        if judge_flag:
            logger.write(f"Send \"{cmd_str}\" => {judge_content}", 'INFO')
        else:
            robot.utils.asserts.fail(f"Send \"{cmd_str}\" => {judge_content}")

    def send_and_return(self, cmd_str, prompt=None, resp_timeout=5, log_name=None):
        """Send a command, wait for prompt, and return the received buffer.

        This keyword does NOT check the current level. Call "Ensure Level" first
        when the command belongs to another interface level.

        This keyword is intended for simple CLI operations.
        If your command might trigger a lengthy process on the DUT
        (e.g., "reboot," "load default," or "firmware upgrade" commands),
        make sure you can manage the process flow accordingly.

        *Arguments Detail*

        ``cmd_str:``     command to send over the interactive shell

        ``prompt:``         waiting prompt, default is the prompt of this instance's level

        ``resp_timeout:``   seconds to wait for the prompt (default 5)

        ``log_name:``       file name to append the received buffer to. Real path is
                            ${RESULT_ROOT_PATH}/<suite>/<log_name>. Default is the main
                            log assigned at Connect.

        RETURN => return all received buffer

        *Examples:*
        | ${out}= | Send And Return | uptime |
        | ${out}= | Send And Return | uptime | log_name=uptime.log |
        """
        arg_info = f"cmd_str={cmd_str}, prompt={prompt}, resp_timeout={resp_timeout}, log_name={log_name}"
        logger.write(f"[Arguments]: {arg_info}", 'INFO')
        logger.console(f"\n\tViperSSH - Send And Return : {arg_info}")

        self._ensure_connected()
        flag, buff, stamped = self._cmd_recv_with_retry(cmd_str, prompt, resp_timeout)
        logger.write(buff, 'DEBUG')
        self._save_log(log_name, stamped)
        judge_flag, judge_content = self._log_judgement(flag)
        if judge_flag:
            return buff
        else:
            robot.utils.asserts.fail(f"Send \"{cmd_str}\" => {judge_content}")

    def send_and_return_buffer(self, cmd_str, prompt=None, resp_timeout=5, log_name=None):
        """Send a command, wait for the prompt, and return the received buffer.

        The buffer is returned even when the prompt did not come in time, so a
        caller can look at what the DUT answered instead of getting nothing
        but a timeout. Use "Send And Return" when the prompt has to be there.

        *Arguments Detail*

        ``cmd_str:``     command to send over the interactive shell

        ``prompt:``         waiting prompt, default is the prompt of this instance's level

        ``resp_timeout:``   seconds to wait for the prompt (default 5)

        ``log_name:``       file name to append the received buffer to

        RETURN => return all received buffer
        """
        arg_info = f"cmd_str={cmd_str}, prompt={prompt}, resp_timeout={resp_timeout}, log_name={log_name}"
        logger.write(f"[Arguments]: {arg_info}", 'INFO')
        logger.console(f"\n\tViperSSH - Send And Return Buffer : {arg_info}")

        self._ensure_connected()
        flag, buff, stamped = self._cmd_recv_with_retry(cmd_str, prompt, resp_timeout)
        logger.write(buff, 'DEBUG')
        self._save_log(log_name, stamped)
        logger.write(f"Send \"{cmd_str}\" => {flag}", 'INFO')
        return buff

    def write_file(self, remote_path, data, mode="644", resp_timeout=60, log_name=None):
        """Write bytes on the DUT over the linux shell and prove that they landed.

        The bytes travel as base64 inside a here-document, so nothing in them
        has to be quoted for the shell and the file on the DUT is the data that
        was handed in, byte for byte. The data is decoded under a name of its
        own, read back as base64 and compared with what was sent; only then it
        is moved to ``remote_path``. A transfer that was cut short therefore
        never replaces the file that is in place, and the keyword fails with
        what the DUT answered.

        The DUT needs ``base64`` for it, everything else is a shell builtin.
        The whole payload goes out in one go, so this is for the small files
        of a suite (a few KB), not for a firmware image.

        *Arguments Detail*

        ``remote_path:``   where the file goes on the DUT, an absolute path

        ``data:``          the bytes of the file, a ``str`` is encoded as UTF-8

        ``mode:``          the mode of the file on the DUT, e.g. "755"

        ``resp_timeout:``  seconds to wait for the prompt of each step

        ``log_name:``      file name to append the received buffers to

        RETURN => a line that says what was written, with its size and its SHA-256

        *Examples:*
        | ${report}= | Write File | /data/Sanity_test/test-alignment_fix.sh | ${data} | mode=755 |
        """
        if self._level != "ROOT":
            robot.utils.asserts.fail(
                "FAIL<>A file is written on the linux shell of the DUT,"
                f" this session is pinned to {self._level}")
        try:
            mode_bits = int(str(mode), 8)
        except ValueError:
            robot.utils.asserts.fail(
                f"FAIL<>The mode {mode!r} of {remote_path} is not an octal mode like 755")
        if isinstance(data, str):
            data = data.encode("utf-8")
        payload = base64.b64encode(data).decode("ascii")
        lines = [payload[start:start + WRITE_LINE_WIDTH]
                 for start in range(0, len(payload), WRITE_LINE_WIDTH)] or [""]
        tmp_path = remote_path + ".it_tmp"
        # The markers are written as IT""_BEGIN so that the echo of a command
        # line does not hold the marker text itself (see IT COMMON - Run Linux
        # Command And Return Marked). The echo of a line is not to be trusted
        # though: a terminal may print it without the quotes, so every value
        # that is read out of the buffer is read from a line that only the
        # output of a command can carry.
        body = self._send_script("\n".join(
            ['echo IT""_BEGIN',
             "base64 -d > %s <<'%s'" % (tmp_path, WRITE_HEREDOC_TAG)]
            + lines
            + [WRITE_HEREDOC_TAG,
               'echo IT""_WRITE_RC=$?',
               # The read is on the line of its marker, so the echo of the read
               # comes before the marker and not into the answer.
               'echo IT""_READ_BEGIN; base64 %s' % tmp_path,
               'echo IT""_READ_RC=$?',
               'echo IT""_END_$RANDOM$RANDOM']), resp_timeout, log_name)
        _, write_rc = _printed_line(body, "IT_WRITE_RC")
        before_read_rc, read_rc = _printed_line(body, "IT_READ_RC")
        if write_rc != 0 or read_rc != 0:
            self._remove_quietly(tmp_path)
            robot.utils.asserts.fail(
                f"FAIL<>The DUT did not write {remote_path}: base64 -d answered {write_rc}"
                f" and the read back answered {read_rc}. Received: {body!r}")
        # The read back is the base64 of the file that is on the DUT. Only the
        # lines that carry nothing but base64 characters are kept: the echo of
        # a command line is no part of it, and a line of base64 never carries a
        # blank, a quote or a path.
        read_back = "".join(
            line
            for line in before_read_rc.split("IT_READ_BEGIN")[-1].splitlines()
            if BASE64_LINE.fullmatch(TERMINAL_NOISE.sub("", line)))
        if read_back != payload:
            self._remove_quietly(tmp_path)
            robot.utils.asserts.fail(
                f"FAIL<>The file {remote_path} on the DUT is not the data that was sent:"
                f" {len(read_back)} of {len(payload)} base64 characters came back."
                f" Received: {body!r}")
        # The bytes are on the DUT under the temporary name, so the file is
        # given its mode and moved to its name. The temporary name is already
        # gone when the session died under the move and the library sent it a
        # second time, so the file that is in place is what is checked.
        check = "-x" if mode_bits & 0o100 else "-f"
        body = self._send_script("\n".join([
            'echo IT""_BEGIN',
            "test -f %s && chmod %s %s && mv -f %s %s; test %s %s"
            % (tmp_path, mode, tmp_path, tmp_path, remote_path, check, remote_path),
            'echo IT""_MOVE_RC=$?',
            'echo IT""_END_$RANDOM$RANDOM']), resp_timeout, log_name)
        _, move_rc = _printed_line(body, "IT_MOVE_RC")
        if move_rc != 0:
            robot.utils.asserts.fail(
                f"FAIL<>The file {tmp_path} on the DUT could not be moved to {remote_path}"
                f" as mode {mode}. Received: {body!r}")
        return ("%s: %d bytes written to %s as mode %s, sha256 %s"
                % (os.path.basename(remote_path), len(data), remote_path, mode,
                   hashlib.sha256(data).hexdigest()))

    def write_local_file(self, local_path, remote_path, mode="644", resp_timeout=60,
                         log_name=None):
        """Write a file of the machine that runs the suite on the DUT.

        The file is read as bytes, so the file on the DUT is the file on this
        side whatever its line endings are. See "Write File" for how it is
        transferred and how it is proven.

        *Arguments Detail*

        ``local_path:``    the file on this machine

        ``remote_path:``   where the file goes on the DUT, an absolute path

        ``mode:``          the mode of the file on the DUT, e.g. "755"

        ``resp_timeout:``  seconds to wait for the prompt of each step

        ``log_name:``      file name to append the received buffers to

        RETURN => a line that says what was written, with its size and its SHA-256

        *Examples:*
        | ${report}= | Write Local File | resource/Sanity_test/test-alignment_fix.sh | /data/Sanity_test/test-alignment_fix.sh | mode=755 |
        """
        try:
            with open(local_path, "rb") as handle:
                data = handle.read()
        except OSError as error:
            robot.utils.asserts.fail(f"FAIL<>The file {local_path} cannot be read: {error}")
        return self.write_file(remote_path, data, mode=mode, resp_timeout=resp_timeout,
                               log_name=log_name)

    def _send_script(self, script, resp_timeout, log_name):
        """Send several lines to the shell as they are and return what came back.

        The answer is everything behind the line that opens the script and in
        front of the line that ends it, so the echo of the script is not part
        of it. The shell prints its prompt after every line that ran, so the
        read waits for the end line as well as for the prompt: the prompt of
        the first line must not end it.
        """
        self._ensure_connected()
        flag, buff, stamped = self._cmd_recv_with_retry(
            script, None, resp_timeout, marker=SCRIPT_END, send_all=True)
        self._save_log(log_name, stamped)
        end = SCRIPT_END.search(buff)
        if not flag.startswith("PASS<>") or end is None:
            robot.utils.asserts.fail(
                "FAIL<>Timeout while waiting for the prompt of the shell after sending"
                f" {len(script)} characters. Received: {buff!r}")
        return buff[:end.start()].split("IT_BEGIN")[-1]

    def _remove_quietly(self, path):
        """Remove a file of the DUT without failing when the DUT does not answer."""
        try:
            self._ensure_connected()
            self._cmd_recv("rm -f %s" % path, None, 15)
        except Exception as error:
            logger.write(f"the temporary file {path} was not removed: {error}", 'WARN')

    def connect_and_return_banner(self, ssh_setting, timeout=10):
        """Open an SSH connection and return the login banner of the DUT.

        The banner of a login banner shows up in the banner of a new session,
        e.g. the one that "configure banner login" sets. The server sends it
        as the SSH message USERAUTH_BANNER, and paramiko does not read that
        message on a client connection, so the transport is built by hand here
        and the message is caught in it. The connection is closed again, so
        the session of the suite is not touched.

        *Arguments Detail*

        ``ssh_setting:``    dict with keys host / port / username / password / timeout

        ``timeout:``        seconds to wait for the handshake of the new session

        RETURN => the banner of the new session, an empty text when there is none
        """
        self._check_robot_variable()
        banner = []

        def catch_banner(message):
            banner.append(message.get_string())

        sock = socket.create_connection(
            (ssh_setting['host'], int(ssh_setting['port'])),
            float(ssh_setting['timeout']))
        transport = paramiko.Transport(
            sock, disabled_algorithms={"kex": DUT_DISABLED_KEX})
        transport._handler_table[paramiko.common.MSG_USERAUTH_BANNER] = catch_banner
        try:
            transport.start_client(timeout=float(timeout))
            transport.auth_password(ssh_setting['username'], ssh_setting['password'])
            return "".join(
                item.decode('utf-8', errors='ignore') if isinstance(item, bytes) else item
                for item in banner)
        finally:
            transport.close()

    def close(self):
        """Close the interactive channel then the SSH connection (teardown-safe).

        The instance's level and setting are kept, so the next keyword rebuilds
        the session by itself and lands back on that level.

        *Examples:*
        | Close |
        """
        logger.console("\n\tViperSSH - Close")

        if not self._is_connected:
            logger.write("SSH connection already disconnected or never established.", 'INFO')
            self._channel = None
            self._connection = None
            return

        # 1. close channel (child resource) first
        if self._channel:
            try:
                self._channel.close()
                logger.write("SSH channel closed.", 'INFO')
            except Exception as e:
                logger.write(f"Error while closing channel: {e}", 'WARN')
            finally:
                self._channel = None

        # 2. close connection (parent resource)
        if self._connection:
            try:
                self._connection.close()
                logger.write("SSH connection closed.", 'INFO')
            except Exception as e:
                logger.write(f"Error while closing connection: {e}", 'WARN')
            finally:
                self._connection = None

    def _check_level(self, level):
        if level not in self.LEVELS:
            robot.utils.asserts.fail(f"FAIL<>Unknown level \"{level}\", should be one of {list(self.LEVELS.keys())}")

    def _invoke(self):
        channel = self._connection.invoke_shell()
        channel.settimeout(5)
        self._channel = channel

    @staticmethod
    def _matched_prompt(buff, prompts):
        # Trailing whitespace is ignored on both sides: a prompt written in a
        # .robot file loses its trailing space (Robot strips it from a cell, and
        # even the "\ " escape does not survive), so requiring an exact tail
        # would make every hand written prompt time out for an invisible reason.
        tail = buff.rstrip()
        for one_prompt in prompts:
            if tail.endswith(one_prompt.rstrip()):
                return one_prompt
        return None

    def _read_until(self, prompts, timeout, marker=None):
        # Read until the buffer ends with any prompt in "prompts".
        # Returns (matched_prompt or None, raw_buff, timestamped_text). An EOF
        # means the remote closed the session, so the connection is dropped to
        # force a rebuild next time.
        #
        # When a marker is given, the buffer has to carry the marker as well.
        # A script of several lines is answered with a prompt after every line
        # that ran, and the prompt of the first line must not end the read.
        buff = ''
        stamper = _LineStamper()
        matched = None
        # resp_timeout may arrive from Robot as a string
        self._channel.settimeout(float(timeout))
        try:
            while True:
                if marker is None or marker.search(buff):
                    matched = self._matched_prompt(buff, prompts)
                    if matched is not None:
                        break
                resp = self._channel.recv(2048)
                if not resp:  # remote closed the connection
                    logger.write("SSH remote closed the connection (EOF).", 'WARN')
                    self._connection_lost = True
                    self.close()
                    break
                text = resp.decode('utf-8', errors='ignore')
                buff += text
                stamper.feed(text)
        except socket.timeout:
            # Prompt not seen in time; the connection itself may still be alive.
            pass
        except Exception as e:
            logger.write(f"Unexpected error while reading from SSH channel: {e}", 'ERROR')
            self.close()
        return matched, buff, stamper.render()

    def _send_raw(self, data, expect_prompt, timeout=5):
        # Send "data" exactly as given (no newline appended) and wait for prompt.
        self._channel.send(data)
        matched, buff, _ = self._read_until([expect_prompt], timeout)
        if matched is None:
            # Some sub-shells print their banner but no prompt until they get a
            # newline. "debug hal" is one: it answers "Trying to connect... /
            # Connected. / Press Ctrl-D to exit" and only shows "hal> " after Enter.
            logger.write(f"Prompt \"{expect_prompt}\" not seen yet, nudging with a newline", 'DEBUG')
            self._channel.send("\n")
            matched, more, _ = self._read_until([expect_prompt], timeout)
            buff += more
        if matched is None:
            robot.utils.asserts.fail(
                f"FAIL<>Timeout while waiting for prompt \"{expect_prompt}\" after sending {data!r}. "
                f"Received: {buff!r}")
        return buff

    def _drain_to_prompt(self, prompt, timeout=10):
        matched, buff, _ = self._read_until([prompt], timeout)
        if matched is None:
            robot.utils.asserts.fail(
                f"FAIL<>Can NOT find prompt \"{prompt}\" after login. Received: {buff!r}")
        return buff

    def _detect_level(self, timeout=3):
        prompt_to_level = {info["prompt"]: name for name, info in self.LEVELS.items()}
        self._channel.send("\n")
        matched, buff, _ = self._read_until(list(prompt_to_level.keys()), timeout)
        if matched is None:
            robot.utils.asserts.fail(f"FAIL<>Can NOT detect current level. Received: {buff!r}")
        return prompt_to_level[matched]

    def _goto_level(self, target):
        # FDX is the hub: leave the current level back to FDX, then enter target.
        current = self._detect_level()
        if current == target:
            logger.write(f"Already at level {target}", 'INFO')
            return

        fdx_prompt = self.LEVELS["FDX"]["prompt"]
        if current != "FDX":
            logger.write(f"Leaving level {current} back to FDX", 'INFO')
            self._send_raw(self.LEVELS[current]["exit"], fdx_prompt)
        if target != "FDX":
            logger.write(f"Entering level {target}", 'INFO')
            self._send_raw(self.LEVELS[target]["enter"], self.LEVELS[target]["prompt"])

    def _cmd_recv(self, cmd_str, prompt=None, resp_timeout=5, marker=None, send_all=False):
        if self._channel is None:
            robot.utils.asserts.fail("FAIL<>SSH channel not established, call Connect first")
        if prompt is None:
            prompt = self.LEVELS[self._level]["prompt"]

        logger.write(f"\n\tSend \"{cmd_str}\"\n\tWait for prompt \"{prompt}\"\n\tTimeout : {resp_timeout}", 'DEBUG')
        self._connection_lost = False
        if send_all:
            # send() hands back how much of the data the channel took and drops
            # the rest, so a script of several KB has to be sent with sendall().
            # The whole payload must NOT go out in one write either: the pty
            # input buffer of the DUT is 4096 bytes, a larger paste is
            # swallowed and the shell never sees the closing line of the
            # here-doc, so it waits for the end of the script forever and the
            # write times out waiting for the prompt. Even 2000 byte chunks
            # overflow the buffer before the shell drains it; only a line by
            # line send, with a pause between the lines, keeps the buffer low
            # enough (measured on the bench: one-shot and chunked sends answer
            # nothing, line by line completes the here-doc and the write).
            for line in cmd_str.splitlines():
                self._channel.sendall((line + "\n").encode("utf-8"))
                time.sleep(0.02)
        else:
            self._channel.send(cmd_str + "\n")
        matched, buff, stamped = self._read_until([prompt], resp_timeout, marker=marker)
        if matched is None:
            flag = f"FAIL<>Timeout reached while waiting for prompt: {prompt}"
            logger.write(flag, 'WARN')
        else:
            flag = f"PASS<>Get expected prompt: {prompt}"
        return flag, buff, stamped

    def _cmd_recv_with_retry(self, cmd_str, prompt=None, resp_timeout=5, marker=None,
                             send_all=False):
        """Run a command and run it again when the session died under it.

        The DUT drops the SSH session from time to time, and the command that
        was in flight when it happened never gets its answer. The session is
        rebuilt and the command is sent once more, which is what a person
        would do. The reboot is not repeated: a second "reset" would reboot
        the DUT twice.

        A command that runs into its timeout leaves the session in a state
        that is worse than broken: the transport of a session the DUT dropped
        does not report itself as broken. It stays open while nothing comes
        back, so the next command is written into a channel that nobody
        reads and it reads the leftovers of the command before it. Every
        command after that runs into its timeout as well, so one command that
        the DUT did not answer takes the whole rest of the suite with it.
        The session is therefore rebuilt when a command times out. The
        command is not sent again: it has already failed, and a command that
        changes the state of the DUT must not run twice.
        """
        flag, buff, stamped = self._cmd_recv(cmd_str, prompt, resp_timeout, marker, send_all)
        if cmd_str.strip() == "reset":
            # the reset takes the session down on purpose and it must not be
            # sent a second time, so the session is left alone here
            return flag, buff, stamped
        if self._connection_lost:
            logger.write(
                "the SSH session died during the command, the session is rebuilt"
                " and the command is sent again", 'WARN')
            self._ensure_connected()
            return self._cmd_recv(cmd_str, prompt, resp_timeout, marker, send_all)
        if not flag.startswith("PASS<>"):
            logger.write(
                "the command did not come back in time, the session is rebuilt"
                " so that the next command does not read the leftovers of this one",
                'WARN')
            self._rebuild_session()
        return flag, buff, stamped

    def _rebuild_session(self):
        """Open a new session, whatever the state of the old one is.

        A session whose transport is still open but whose peer is gone cannot
        be repaired, it can only be replaced. The old one is closed and a new
        one is opened, which lands back on the level of this instance.

        A DUT that is still booting refuses the connection, so a failure here
        is not raised over the failure of the command that came before it:
        the caller already has the error of that command and gets a session
        that works on the next try.
        """
        try:
            self._open_session_with_retry()
        except Exception as error:
            logger.write(
                f"the session could not be rebuilt yet: {error}", 'WARN')

    def _save_log(self, log_name, log_content):
        # Append to the given log file, or to the main log when no name is given.
        # An empty name counts as no name, so a caller that has no log file of
        # its own can pass an empty string.
        # log_name may carry a sub-folder (e.g. "run_20261119_1532/fafe_0.log"),
        # the folder is created on demand.
        if not log_name:
            log_path = os.path.join(self._log_folder, self._main_log_name)
        else:
            log_path = os.path.join(self._log_folder, log_name)
        os.makedirs(os.path.dirname(log_path), exist_ok=True)
        with open(log_path, "ab") as file:
            file.write(log_content.encode('utf-8'))

    def _log_judgement(self, content):
        match_obj = re.search(r'PASS<>(.*)', content)
        if match_obj:
            return 1, match_obj.group(0)

        match_obj = re.search(r'FAIL<>(.*)', content)
        if match_obj:
            return 0, match_obj.group(0)

        return 0, "ERROR<>Can NOT find judgement content in log"


def _library_info(job):
    obj = ViperSSH
    md_info = obj.__dict__
    if job == '-v':
        print(md_info["__version__"])
    elif job == '-l':
        print(f"{obj.__name__:30s}: {md_info['__version__']:6s} | {md_info['__date__']:8s} | {md_info['__author__']:10s}")
    elif job == '-h':
        print(f"Library Name : {obj.__name__}")
        print(f"Library Version : {md_info['__version__']}")
        print(f"Library Author : {md_info['__author__']}")
        method_list = [method for method in md_info.keys() if callable(md_info[method])]
        method_list = [method for method in method_list if (method.startswith('__') or method.startswith('_')) is False]
        print("Available Custom Keywords : ")
        for x in method_list:
            print(f"\t{obj.__name__}.{x}")

        print("Supported Interface Levels : ")
        for name, info in obj.LEVELS.items():
            print(f"\t{name:6s}: {info['prompt']!r}")

        property_list = [pro for pro in md_info.keys() if isinstance(md_info[pro], property)]
        if property_list:
            print("Property value :")
            for x in property_list:
                print(f"\t{x}")
        else:
            pass


if __name__ == '__main__':
    import sys
    # Show version only when get -v
    # Show version / date / author when get -l
    # Other situation show full library info
    if len(sys.argv) == 2:
        if sys.argv[1].lower() == "-v":
            _library_info("-v")
        elif sys.argv[1].lower() == "-l":
            _library_info("-l")
        else:
            _library_info("-h")

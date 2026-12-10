*** Settings ***
# @author: Ian Yin
# @version: V1.0.0
# @updated: 2026-11-18
# @comment: shared keywords for the IT suites built from the LE IT test template
#
# ---------------------------------------------------------------------------
# How to write assertions in the IT suites
#
# Robot Framework processes escape sequences in every string literal, and an
# unknown escape loses its backslash: "\s" becomes "s", "\t" becomes a real
# tab. A regex written straight into a test file therefore breaks in a way
# that is invisible until the assertion silently matches the wrong thing.
#
# So the vocabulary below is deliberately regex free: the suites compare
# labelled fields ("key : value") and plain substrings, and every regexp
# lives here in the resource where its escaping is under control.
#
# When a regexp really is needed, write it with character classes only
# ("[ ]*" for blanks, "[0-9]+" for digits) or double the backslash
# ("\\s" reaches Python as "\s").
#
# The DUT side of the automation
# ---------------------------------------------------------------------------
# There are three ways into the DUT and every keyword below uses exactly one
# of them. Which one is decided by the name of the keyword, so a reader does
# not have to open the library to find out.
#
# clish (the FDX-AMP CLI)
#     The login shell of the DUT. Its prompt is "FDX-AMP>$", the prompt of a
#     view of it is "FDX-AMP(<view>)>$". It is a Cisco like shell and the
#     command tree of the product lives in it: show, configure, mgmtip and the
#     rest. The Broadcom HAL is reached from here too, with "debug hal".
#     The library alias is SSH_IT.
#
# linux shell (bash)
#     Reached from the clish with "debug shell". Its prompt is "bash-3.2#".
#     The sc_cli, sc_rfboard_cli, sc_amphal_cli and sc_msc_cli families live
#     here, and it is also where the files of the DUT are read and written.
#     The library alias is SSH_IT_ROOT.
#
# exec (no shell session)
#     A non interactive channel: one command, one channel, the command is run
#     by the login shell of the DUT and the channel is closed when it ends.
#     gnmic and grpcurl are run here, against the loopback gNMI and gRPC
#     servers of the DUT. The library alias is GNMI_IT.
#
# Which keyword uses which channel:
#
#   clish        Run Clish Command And Return           Run Clish Command And Return Raw
#                Run Clish Command And Return Buffer    Run Clish View Command And Return
#                Clish Enter View                       Clish Exit View
#                Clish Enter View And Run               Clish View Command With Retry
#                Run Hal Command And Return    (the HAL is reached from the clish)
#
#   linux shell  Run Linux Command And Return           Run Linux Command And Return Raw
#                Run Linux Command And Return Marked    Run Linux Command And Return Marked Buffer
#                Write Sanity Fix Script On Dut   (a file of the robot is written there)
#
#   exec         Run Exec Command And Return
#
# The names that carry "Dut" without a channel word ("Wait For Dut Cli Field",
# "Get Dut Uptime Seconds", "Dut Command Should Succeed") name the device, not
# a channel. The ones that carry a channel word say where the command goes.
#
# Two facts about the clish decide the rest:
#
#   - the command is echoed back and the prompt comes after the output, so
#     both ends have to be cut out of the buffer (IT COMMON - Strip Command
#     Echo). The exec channel gives a clean output and does not.
#   - the login shell of the DUT is the clish, and the clish wraps a command
#     that comes in over a non interactive channel in "sh -c \"...\"". The
#     buffer of that wrapper is fixed, so a command longer than
#     ${IT_EXEC_MAX_LEN} characters is cut, and a double quote of the command
#     ends the wrapper, so a payload that carries one (the JSON of a gRPC
#     call) is cut apart. The ROOT session is a real bash and takes the whole
#     line, so a long command and a payload with quotes go there.
# ---------------------------------------------------------------------------
Library    OperatingSystem
Library    String
Library    Collections
# The keywords below drive the DUT over its own management SSH, so this
# resource imports the libraries it calls. The path is relative to this file,
# which sits in resource/Common, two levels below the project root.
Library    ../../lib/Viper/ViperSSH.py    WITH NAME    SSH_IT
Library    ../../lib/Viper/ViperSSH.py    WITH NAME    SSH_IT_ROOT
Library    ../../lib/Viper/ViperSSH.py    WITH NAME    SSH_IT_BANNER
Library    ../../lib/Viper/ViperGnmi.py    WITH NAME    GNMI_IT
# The paths of a gNMI answer are not the paths of the request, e.g. gnmic
# writes them without the leading slash and holds the values under the path
# without its key selectors. GnmiPath resolves a path inside an answer.
Library    ../../lib/Viper/GnmiPath.py    WITH NAME    GnmiPath
Library    ../../lib/Viper/GrpcJson.py    WITH NAME    GrpcJson

*** Variables ***
# The gNMI and gRPC servers both listen on the DUT's loopback. gnmic and
# grpcurl run on the DUT as well, so these two are one and the same address.
${GNMI_TARGET}    127.0.0.1:9339
${GRPC_TARGET}    127.0.0.1:9338
# The name of the log file of the test case that is running. Every IT test
# case declares one with "VAR ${sc_log}    <name>", and the keywords below
# write their output into it, so the commands of one case end up in one file
# instead of in the log of the whole suite. An empty name means "no name of
# its own", and the output goes into the log of the session instead.
${sc_log}    ${EMPTY}
# How long a state change is given to land on the DUT.
${IT_WAIT_DEFAULT}    60
${IT_POLL_DEFAULT}    5
# The login shell of the DUT is clish. A command that comes in over a non
# interactive channel is handed over to sh with a fixed buffer, and a command
# longer than this is cut, which the shell then reports as a syntax error.
# Measured on the DUT: 225 characters still work, 226 do not.
${IT_EXEC_MAX_LEN}    220

*** Keywords ***
# ---------------------------------------------------------------------------
# Running commands on the DUT
# ---------------------------------------------------------------------------
IT COMMON - Run Linux Command And Return
    [Documentation]    Run a command on the DUT's linux shell and return its output.

    ...              The command is sent through the ROOT level SSH session, so it
    ...              runs as root on the eAMP: the sc_cli / sc_rfboard_cli /
    ...              sc_amphal_cli / sc_msc_cli family all live there.

    ...              The buffer that comes back carries the echoed command as its
    ...              first line and the shell prompt as its last, so the payload
    ...              is cut out between them. A caller that wants the raw buffer
    ...              should use the SSH keyword directly.

    [Arguments]    ${cmd}    ${timeout}=15    ${log_name}=${sc_log}
    IF    $log_name is None or $log_name == ''
        ${buffer}=    SSH_IT_ROOT.Send And Return    ${cmd}    resp_timeout=${timeout}
    ELSE
        ${buffer}=    SSH_IT_ROOT.Send And Return    ${cmd}    resp_timeout=${timeout}    log_name=${log_name}
    END
    ${text}=    IT COMMON - Strip Command Echo    ${buffer}    ${cmd}
    RETURN    ${text}

IT COMMON - Run Clish Command And Return
    [Documentation]    Run a clish command on the DUT and return its output.

    ...              The clish shell is the FDX level session, its prompt is
    ...              "FDX-AMP>$ ". The echoed command and the prompt are cut out
    ...              of the buffer the same way as on the ROOT session.

    ...              ${prompt} overrides the prompt the answer is waited for.
    ...              A command that enters a clish view answers with the prompt
    ...              of that view, e.g. "FDX-AMP(calibration)>$ ".

    [Arguments]    ${cmd}    ${timeout}=15    ${log_name}=${sc_log}    ${prompt}=${NONE}
    IF    $prompt is None
        IF    $log_name is None or $log_name == ''
            ${buffer}=    SSH_IT.Send And Return    ${cmd}    resp_timeout=${timeout}
        ELSE
            ${buffer}=    SSH_IT.Send And Return    ${cmd}    resp_timeout=${timeout}    log_name=${log_name}
        END
    ELSE
        IF    $log_name is None or $log_name == ''
            ${buffer}=    SSH_IT.Send And Return    ${cmd}    resp_timeout=${timeout}    prompt=${prompt}
        ELSE
            ${buffer}=    SSH_IT.Send And Return    ${cmd}    resp_timeout=${timeout}    log_name=${log_name}    prompt=${prompt}
        END
    END
    ${text}=    IT COMMON - Strip Command Echo    ${buffer}    ${cmd}
    RETURN    ${text}

IT COMMON - Run Hal Command And Return
    [Documentation]    Run a command in the Broadcom HAL of the DUT and return its output.

    ...              The HAL is not a program of its own on the DUT: it is the
    ...              Broadcom CLI that the AMP talks to over /tmp/brcmhal.sock.
    ...              It is reached from clish with "debug hal", and it takes the
    ...              prompt of clish away while it is there.

    ...              The HAL prints its prompt only after it gets a newline, so
    ...              the session has to be nudged with an empty line before the
    ...              prompt shows up. The SSH library does that on its own.

    ...              The HAL is left with Ctrl-D, the EOF that ends it, and the
    ...              prompt of clish comes back. The buffer is taken even when
    ...              the prompt did not come in time, so that a command that
    ...              hangs does not leave the session stuck in the HAL.

    [Arguments]    ${cmd}    ${timeout}=30    ${log_name}=${sc_log}
    SSH_IT.Ensure Level    HAL
    IF    $log_name is None or $log_name == ''
        ${buffer}=    SSH_IT.Send And Return Buffer    ${cmd}    resp_timeout=${timeout}
    ELSE
        ${buffer}=    SSH_IT.Send And Return Buffer    ${cmd}    resp_timeout=${timeout}    log_name=${log_name}
    END
    SSH_IT.Ensure Level    FDX
    ${text}=    IT COMMON - Strip Command Echo    ${buffer}    ${cmd}
    RETURN    ${text}

IT COMMON - Clish Enter View
    [Documentation]    Enter a clish view, e.g. the calibration view.

    ...              The command that enters the view answers with the prompt
    ...              of that view, so the prompt has to be given to the SSH
    ...              keyword, otherwise it waits for the top level prompt and
    ...              times out.

    ...              ${command} is what is sent ("configure ds-profile north")
    ...              and ${view} is the name of the view as it shows up in the
    ...              prompt ("ds-profile-north"). The two differ: the command
    ...              takes the port, the prompt takes it with a dash.

    [Arguments]    ${command}    ${view}    ${timeout}=15    ${log_name}=${sc_log}
    ${prompt}=    Catenate    SEPARATOR=    FDX-AMP(    ${view}    )>$
    ${text}=    IT COMMON - Run Clish Command And Return    ${command}    ${timeout}    ${log_name}    ${prompt}
    RETURN    ${text}

IT COMMON - Clish Exit View
    [Documentation]    Leave the clish view and go back to the top level.

    [Arguments]    ${view}    ${timeout}=15    ${log_name}=${sc_log}
    ${text}=    IT COMMON - Run Clish Command And Return    exit    ${timeout}    ${log_name}    FDX-AMP>$
    RETURN    ${text}

IT COMMON - Run Clish View Command And Return
    [Documentation]    Run a command inside a clish view, e.g. the calibration view.

    ...              ${view} is the name of the view as it shows up in the
    ...              prompt, e.g. "ds-profile-north". The prompt of the view is
    ...              "FDX-AMP(<view)>$ ", so the command has to be sent with
    ...              that prompt.

    [Arguments]    ${view}    ${cmd}    ${timeout}=15    ${log_name}=${sc_log}
    ${prompt}=    Catenate    SEPARATOR=    FDX-AMP(    ${view}    )>$
    ${text}=    IT COMMON - Run Clish Command And Return    ${cmd}    ${timeout}    ${log_name}    ${prompt}
    RETURN    ${text}

IT COMMON - Clish Enter View And Run
    [Documentation]    Enter a clish view and run one command inside it.

    ...              A command that runs into its timeout makes the SSH library
    ...              rebuild the session, and the rebuilt session lands on the top
    ...              level of clish, not inside the view. A second try of a view
    ...              command therefore has to enter the view again first, which is
    ...              what this keyword is for: it is the unit that
    ...              "Clish View Command With Retry" repeats. Only a command that
    ...              may be sent twice belongs here, a read for instance.

    ...              ${command} is what enters the view ("configure calibration")
    ...              and ${view} is the name of the view as it shows up in the
    ...              prompt ("calibration").

    [Arguments]    ${command}    ${view}    ${cmd}    ${timeout}=15    ${log_name}=${sc_log}
    ${enter}=    IT COMMON - Clish Enter View    ${command}    ${view}    ${timeout}    ${log_name}
    ${text}=    IT COMMON - Run Clish View Command And Return    ${view}    ${cmd}    ${timeout}    ${log_name}
    RETURN    ${text}

IT COMMON - Clish View Command With Retry
    [Documentation]    Run a command inside a clish view and try again when the DUT does not answer.

    ...              The DUT does not always answer the command that follows a
    ...              long one: after a calibration pass the clish of the bench unit
    ...              stayed silent for about 30 s, and the default timeout of 15 s
    ...              is not much for a command that prints its output line by line
    ...              (the calibration status takes 6 s on a DUT that answers). The
    ...              command is sent once, and when it does not come back it is
    ...              sent again after the view has been entered again, up to
    ...              ${retries} times ${interval} apart.

    ...              Only a command that may be sent twice belongs here: a command
    ...              that changes the state of the DUT must not run a second time.

    [Arguments]    ${command}    ${view}    ${cmd}    ${timeout}=15    ${retries}=3    ${interval}=10 s    ${log_name}=${sc_log}
    ${status}    ${text}=    Run Keyword And Ignore Error    IT COMMON - Run Clish View Command And Return    ${view}    ${cmd}    ${timeout}    ${log_name}
    IF    $status == 'PASS'
        RETURN    ${text}
    END
    Log    the command did not come back, the view is entered again and the command is sent once more
    ${text}=    Wait Until Keyword Succeeds    ${retries}x    ${interval}    IT COMMON - Clish Enter View And Run    ${command}    ${view}    ${cmd}    ${timeout}    ${log_name}
    RETURN    ${text}

IT COMMON - Run Exec Command And Return
    [Documentation]    Run a command through the non interactive gNMI session.

    ...              ViperGnmi opens an exec channel, so whatever is sent lands
    ...              on the SSH host, which is the DUT itself. This is how
    ...              gnmic and grpcurl are run on the DUT against its loopback
    ...              gNMI / gRPC servers.

    ...              gnmic reports a rejected request on stderr and still exits
    ...              with 0, so the two streams are merged here. A caller that
    ...              wants the error text of a negative case therefore sees it,
    ...              and a positive case is not satisfied by an error message
    ...              because the error text carries no success marker.

    [Arguments]    ${cmd}    ${timeout}=15    ${log_name}=${sc_log}
    ${full}=    Catenate    ${cmd}    2>&1
    ${length}=    Get Length    ${full}
    IF    $length > ${IT_EXEC_MAX_LEN}
        ${raw}=    IT COMMON - Run Linux Command And Return Marked    ${full}    ${timeout}    ${log_name}
    ELSE
        IF    $log_name is None or $log_name == ''
            ${raw}=    GNMI_IT.Raw And Return    ${full}    resp_timeout=${timeout}
        ELSE
            ${raw}=    GNMI_IT.Raw And Return    ${full}    resp_timeout=${timeout}    log_name=${log_name}
        END
    END
    RETURN    ${raw}

IT COMMON - Run Linux Command And Return Marked
    [Documentation]    Run a command on the linux shell of the DUT.

    ...              The login shell of the DUT is clish and it hands a
    ...              non interactive command over to sh with a fixed buffer,
    ...              see ${IT_EXEC_MAX_LEN}. On top of that clish wraps the
    ...              command in "sh -c \"...\"", so a command that carries
    ...              double quotes of its own, e.g. the JSON of a gRPC call,
    ...              is cut apart by the quoting.

    ...              The ROOT session is a real bash and it takes the whole
    ...              line, so a command that is long or that carries quotes is
    ...              sent there.

    ...              The answer is cut out between two markers, because the
    ...              terminal wraps the echo of a long command into several
    ...              lines. The markers are written as IT""_BEGIN so that the
    ...              echo of the command line does not hold the marker text
    ...              itself and a wrap cannot split it.

    [Arguments]    ${cmd}    ${timeout}=15    ${log_name}=${sc_log}
    ${line}=    Catenate    SEPARATOR=;    echo IT""_BEGIN    ${cmd}    echo IT""_END
    IF    $log_name is None or $log_name == ''
        ${buffer}=    SSH_IT_ROOT.Send And Return    ${line}    resp_timeout=${timeout}
    ELSE
        ${buffer}=    SSH_IT_ROOT.Send And Return    ${line}    resp_timeout=${timeout}    log_name=${log_name}
    END
    ${text}=    IT COMMON - Strip Command Echo    ${buffer}    ${line}
    ${parts}=    Evaluate    $text.split('IT_BEGIN')    modules=builtins
    ${body}=    Evaluate    $parts[-1].split('IT_END')[0]    modules=builtins
    RETURN    ${body}

IT COMMON - Run Linux Command And Return Marked Buffer
    [Documentation]    Run a command on the linux shell and return what came
    ...              back, even when the prompt did not come in time.

    ...              A command that is slow on the DUT does not answer within
    ...              the timeout of one poll, e.g. "sc_amphal_cli
    ...              get_ecm_status" while the eCM is ranging. A caller that
    ...              polls for minutes must not lose the whole wait because of
    ...              one slow answer, so the buffer is handed back as it is.

    [Arguments]    ${cmd}    ${timeout}=15    ${log_name}=${sc_log}
    ${line}=    Catenate    SEPARATOR=;    echo IT""_BEGIN    ${cmd}    echo IT""_END
    IF    $log_name is None or $log_name == ''
        ${buffer}=    SSH_IT_ROOT.Send And Return Buffer    ${line}    resp_timeout=${timeout}
    ELSE
        ${buffer}=    SSH_IT_ROOT.Send And Return Buffer    ${line}    resp_timeout=${timeout}    log_name=${log_name}
    END
    ${text}=    IT COMMON - Strip Command Echo    ${buffer}    ${line}
    ${parts}=    Evaluate    $text.split('IT_BEGIN')    modules=builtins
    ${body}=    Evaluate    $parts[-1].split('IT_END')[0]    modules=builtins
    RETURN    ${body}

IT COMMON - Run Linux Command And Return Raw
    [Documentation]    Run a command on the DUT and return the raw buffer.

    ...              The raw buffer carries the echoed command and the prompt,
    ...              which is what a caller needs when it looks for the prompt
    ...              itself, e.g. to check which shell it is in.

    [Arguments]    ${cmd}    ${timeout}=15    ${log_name}=${sc_log}
    IF    $log_name is None or $log_name == ''
        ${buffer}=    SSH_IT_ROOT.Send And Return    ${cmd}    resp_timeout=${timeout}
    ELSE
        ${buffer}=    SSH_IT_ROOT.Send And Return    ${cmd}    resp_timeout=${timeout}    log_name=${log_name}
    END
    RETURN    ${buffer}

IT COMMON - Run Clish Command And Return Raw
    [Documentation]    Run a clish command on the DUT and return the raw buffer.

    [Arguments]    ${cmd}    ${timeout}=15    ${log_name}=${sc_log}    ${prompt}=${NONE}
    IF    $prompt is None
        IF    $log_name is None or $log_name == ''
            ${buffer}=    SSH_IT.Send And Return    ${cmd}    resp_timeout=${timeout}
        ELSE
            ${buffer}=    SSH_IT.Send And Return    ${cmd}    resp_timeout=${timeout}    log_name=${log_name}
        END
    ELSE
        IF    $log_name is None or $log_name == ''
            ${buffer}=    SSH_IT.Send And Return    ${cmd}    resp_timeout=${timeout}    prompt=${prompt}
        ELSE
            ${buffer}=    SSH_IT.Send And Return    ${cmd}    resp_timeout=${timeout}    log_name=${log_name}    prompt=${prompt}
        END
    END
    RETURN    ${buffer}

IT COMMON - Get Dut Uptime Seconds
    [Documentation]    Return how many seconds the DUT has been up.

    ...              /proc/uptime holds the seconds since the boot of the
    ...              kernel, so this is the age of the running system. It is
    ...              the proof that a reboot really happened: after a reboot
    ...              the number is small again, a DUT that never went down
    ...              keeps counting.

    [Arguments]    ${timeout}=15
    ${buffer}=    IT COMMON - Run Linux Command And Return Marked    cat /proc/uptime    ${timeout}
    ${seconds}=    Evaluate    float($buffer.split()[0])    modules=builtins
    RETURN    ${seconds}

IT COMMON - Get DUT Boot ID
    [Documentation]    Return the boot id of the running system.

    ...              /proc/sys/kernel/random/boot_id holds a UUID that the
    ...              kernel generates at every boot. It is a stronger proof
    ...              of a reboot than the age of the system: the id does not
    ...              depend on how long the unit took to answer after the
    ...              reboot, so a slow return does not fool the wait.

    ${out}=    IT COMMON - Run Linux Command And Return Marked    cat /proc/sys/kernel/random/boot_id
    ${boot_id}=    Evaluate    $out.strip()
    Should Match Regexp    ${boot_id}    ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$
    RETURN    ${boot_id}

IT COMMON - Get Count After Label
    [Documentation]    Read the number that follows a label in a clish output.

    ...              The clish prints a count on a line of its own, e.g.
    ...              " Total frequency exclusions         2", so the number is
    ...              the word behind the label.

    [Arguments]    ${text}    ${label}
    ${pattern}=    Evaluate    re.escape($label) + r'[ ]+([0-9]+)'    modules=re
    ${match}=    Evaluate    re.search($pattern, $text)    modules=re
    IF    $match is None
        Fail    Label "${label}" not found in output:\n${text}
    END
    ${count}=    Evaluate    int($match.group(1))    modules=re
    RETURN    ${count}

IT COMMON - Get Clish Field
    [Documentation]    Read exactly one labelled field from a clish configuration table.
    [Arguments]    ${text}    ${key}
    ${pattern}=    Evaluate    '^' + re.escape($key) + '[ ]{2,}([^ ]+)'    modules=re
    ${values}=    Evaluate    [m.group(1) for line in $text.splitlines() for m in [re.match($pattern, line.strip())] if m]    modules=re
    ${count}=    Get Length    ${values}
    Should Be Equal As Integers    ${count}    1    msg=Expected one field "${key}", found ${count}:\n${text}
    RETURN    ${values}[0]

IT COMMON - Clish Number Should Equal
    [Arguments]    ${text}    ${key}    ${expected}
    ${value}=    IT COMMON - Get Clish Field    ${text}    ${key}
    Should Be Equal As Numbers    ${value}    ${expected}    msg=Field "${key}" is "${value}", expected "${expected}".\nOutput:\n${text}

IT COMMON - Restore eCM Factory Offset
    [Arguments]    ${original}
    ${restore}=    IT COMMON - Run Linux Command And Return Marked    echo ${original} > /mnt/sc_factory/ecm_rfb_offset
    ${out}=    IT COMMON - Run Linux Command And Return    cat /mnt/sc_factory/ecm_rfb_offset
    ${read}=    Evaluate    $out.strip()
    Should Be Equal    ${read}    ${original}    msg=eCM offset restoration failed: expected ${original}, read ${read}

IT COMMON - Read Journal Cursor
    [Documentation]    Capture a validated global journal cursor before a device operation.
    ${out}=    IT COMMON - Run Linux Command And Return Marked    SYSTEMD_COLORS=0 journalctl --no-pager -n 1 --show-cursor -o cat | tail -1
    ${line}=    Evaluate    $out.strip()
    Should Start With    ${line}    -- cursor:     msg=Could not read the journal cursor: ${out}
    ${cursor}=    Evaluate    $line[len('-- cursor: '):]
    Should Match Regexp    ${cursor}    ^s=[0-9a-f]+;i=[0-9a-f]+;b=[0-9a-f]+;m=[0-9a-f]+;t=[0-9a-f]+;x=[0-9a-f]+$
    RETURN    ${cursor}

IT COMMON - Read Legacy Calibration Journal
    [Documentation]    Read exactly one legacy calibration record newer than the supplied cursor.
    [Arguments]    ${cursor}
    Should Match Regexp    ${cursor}    ^s=[0-9a-f]+;i=[0-9a-f]+;b=[0-9a-f]+;m=[0-9a-f]+;t=[0-9a-f]+;x=[0-9a-f]+$
    ${raw}=    IT COMMON - Run Linux Command And Return Marked
    ...    SYSTEMD_COLORS=0 journalctl --no-pager -u sc_alignment --after-cursor '${cursor}' -o json --output-fields=MESSAGE    timeout=60
    TRY
        ${records}=    Evaluate    [json.loads(line) for line in $raw.splitlines() if line.strip()]    modules=json
    EXCEPT    *JSONDecodeError*    type=GLOB
        Fail    Cannot parse sc_alignment journal JSON:\n${raw}
    END
    ${matches}=    Evaluate    [record['MESSAGE'] for record in $records if isinstance(record.get('MESSAGE'), str) and 'ExecutePostUs1' in record['MESSAGE'] and 'isCmOperational=' in record['MESSAGE']]
    ${count}=    Get Length    ${matches}
    Should Be Equal As Integers    ${count}    1    msg=Expected one new legacy calibration journal record, found ${count}.
    RETURN    ${matches}[0]

IT COMMON - Get Number After Colon
    [Documentation]    Read the number that follows a label with a colon in a
    ...              command output.

    ...              Some outputs do not use the "key = value" form of the
    ...              clish, e.g. "South Port rlsp: 8.000000 dBmv", so the
    ...              number is read behind the colon instead.

    [Arguments]    ${text}    ${label}
    ${pattern}=    Evaluate    re.escape($label) + r'[ ]*:[ ]*([0-9.]+)'    modules=re
    ${match}=    Evaluate    re.search($pattern, $text)    modules=re
    IF    $match is None
        Fail    Label "${label}" not found in output:\n${text}
    END
    ${number}=    Evaluate    float($match.group(1))    modules=re
    RETURN    ${number}

IT COMMON - Get Text After Label
    [Documentation]    Read the text that follows a label in a command output.

    ...              Some outputs do not use the "key = value" form of the
    ...              clish, e.g. "Result: SUCCESS" or
    ...              " Calibrating                 false", so the text is read
    ...              behind the label. The colon is optional and the text
    ...              ends at the end of the line.

    [Arguments]    ${text}    ${label}
    # The separator of the label is a colon ("Result: SUCCESS") or an equals
    # sign ("IMAGE_NAME=Viper_LE-CAMP-..."); both are part of the label and
    # not part of the value.
    ${pattern}=    Evaluate    re.escape($label) + r'[ ]*[:=]?[ ]*(.+)'    modules=re
    ${match}=    Evaluate    re.search($pattern, $text)    modules=re
    IF    $match is None
        Fail    Label "${label}" not found in output:\n${text}
    END
    ${value}=    Evaluate    $match.group(1).strip()    modules=re
    RETURN    ${value}

IT COMMON - Progress Line Order
    [Documentation]    Check that the progress lines of a calibration output
    ...              show the stages in the expected order.

    ...              The calibration prints one "Progress: STAGE_XX" line per
    ...              stage, and the order of the lines is the order the
    ...              stages ran in.

    [Arguments]    ${text}    @{stages}
    ${positions}=    Evaluate    [$text.find('Progress: STAGE_' + s) for s in $stages]    modules=builtins
    FOR    ${position}    IN    @{positions}
        IF    ${position} < 0
            Fail    A stage of ${stages} is not in the output:\n${text}
        END
    END
    ${ordered}=    Evaluate    $positions == sorted($positions)    modules=builtins
    IF    not $ordered
        Fail    The stages did not run in the expected order, the positions are ${positions}.\n${text}
    END
    RETURN    ${positions}

IT COMMON - Check Calibration Result
    [Documentation]    Check the result line of a calibration command.

    ...              The calibration service ends its answer with either
    ...              "Result: SUCCESS" or with "Result: FAILURE" and the
    ...              stage it gave up on ("Alignment failed for stage: N").
    ...              The stage number of that message is the one of the
    ...              calibration service: US1=0, DS1=1, DS2=2 and DS3=3.

    ...              A stage that is not the first one of the manual chain
    ...              is given up on when the stage before it was not run in
    ...              the manual mode before, that is the sequential stage
    ...              dependency rule of the User Guide.

    [Arguments]    ${text}    ${stage}
    ${result}=    IT COMMON - Get Text After Label    ${text}    Result
    IF    "${result}" == "SUCCESS"
        RETURN    ${result}
    END
    ${number}=    IT COMMON - Get Number After Colon    ${text}    Alignment failed for stage
    ${ok}=    Evaluate    int($number) == int($stage)    modules=builtins
    IF    not $ok
        Fail    The calibration gave up on the stage ${number}, expected ${stage}:\n${text}
    END
    Fail    The calibration gave up on the stage ${number} (the stage before it was not run in the manual mode):\n${text}

IT COMMON - Get Dut Login Banner
    [Documentation]    Return what a new SSH session of the DUT prints before
    ...              its prompt.

    ...              A login banner shows up in the banner of a new session, so
    ...              this keyword opens a session of its own, reads it and
    ...              closes it again. The session of the suite is not touched.

    [Arguments]    ${timeout}=10
    ${banner}=    SSH_IT_BANNER.Connect And Return Banner    ${SSH_DUT_IT}    timeout=${timeout}
    RETURN    ${banner}

IT COMMON - Run Clish Command And Return Buffer
    [Documentation]    Run a clish command and return the raw buffer, even when
    ...              the prompt did not come in time.

    ...              A command that opens a shell of its own, e.g. the Broadcom
    ...              HAL, changes the prompt and does not give it back until
    ...              the shell is left. When the DUT does not answer with the
    ...              prompt at all, the buffer is the only evidence of what it
    ...              did, so this keyword returns it in that case as well.

    [Arguments]    ${cmd}    ${timeout}=15    ${log_name}=${sc_log}    ${prompt}=${NONE}
    IF    $prompt is None
        ${buffer}=    SSH_IT.Send And Return Buffer    ${cmd}    resp_timeout=${timeout}    log_name=${log_name}
    ELSE
        ${buffer}=    SSH_IT.Send And Return Buffer    ${cmd}    resp_timeout=${timeout}    log_name=${log_name}    prompt=${prompt}
    END
    RETURN    ${buffer}

IT COMMON - Strip Command Echo
    [Documentation]    Cut the echoed command and the trailing prompt out of a shell buffer.

    ...              The buffer looks like this:

    ...              | sc_cli get_pab_config
    ...              | PAB Configuration:
    ...              |   rx adc lna mode      : 2 (FREE_RUNNING)
    ...              | bash-3.2#

    ...              The first line is the echo of what was sent and the last line
    ...              is the prompt, so the payload is everything in between.

    [Arguments]    ${buffer}    ${cmd}=${EMPTY}
    ${lines}=    Split To Lines    ${buffer}
    # The echoed command is the first line, but the PTY may have wrapped it,
    # so the echo is matched on its first word rather than on the whole
    # string. A command that is longer than the width of the terminal is
    # echoed over several lines, and only the lines that spell the whole
    # command are the echo: the number of lines the echo takes is the
    # number of lines that together are the command that was sent. The wrap
    # breaks the line in the middle of a word, so the blanks are not part of
    # the command that came back and both sides are compared without them.
    ${first_word}=    Evaluate    $cmd.split()[0] if $cmd else ""    modules=string
    IF    $lines and $first_word and $lines[0].startswith($first_word)
        ${norm_cmd}=    Evaluate    ''.join($cmd.split())    modules=builtins
        ${count}=    Evaluate    len($lines)    modules=builtins
        ${strip_count}=    Evaluate    1    modules=builtins
        ${prefix}=    Set Variable    ${EMPTY}
        FOR    ${index}    IN RANGE    1    ${count}
            ${prefix}=    Catenate    ${prefix}    ${lines}[${index - 1}]
            ${norm_part}=    Evaluate    ''.join($prefix.split())    modules=builtins
            ${is_cmd}=    Evaluate    $norm_part == $norm_cmd    modules=builtins
            IF    ${is_cmd}
                ${strip_count}=    Set Variable    ${index}
                BREAK
            END
        END
        ${lines}=    Evaluate    $lines[$strip_count:]    modules=builtins
    END
    # The prompt is cut off the end of the last line and the line is kept,
    # because the shell does not put a newline between the output and the
    # prompt: the last brace of a JSON file and the prompt of the shell end up
    # in the same line, and cutting the line would take the brace with it.
    # A prompt is a run of non blank characters that ends in "#", ">" or "$"
    # ("bash-3.2#", "root@scamp:~#", "FDX-AMP>$"). The look ahead keeps a
    # brace of the payload from being taken with the prompt.
    ${last}=    Evaluate    $lines[-1] if $lines else ""    modules=builtins
    ${stripped}=    Evaluate
    ...    re.sub(r'(?![^ ]*})[^ ]*[#$>]+[ ]*$', '', $last)
    ...    modules=re
    ${lines}=    Evaluate    $lines[:-1] + [$stripped]    modules=builtins
    ${text}=    Catenate    SEPARATOR=\n    @{lines}
    ${text}=    Evaluate    $text.rstrip()    modules=builtins
    RETURN    ${text}

IT COMMON - Find Key Value
    [Documentation]    Read one labelled field out of a command output, or return None.

    ...              The regexp is built here rather than in the suites, so the
    ...              escaping is under control: the key is escaped literally and
    ...              the blanks are matched with a character class instead of
    ...              "\s", which Robot Framework would eat.

    [Arguments]    ${text}    ${key}
    ${match}=    Evaluate
    ...    re.search('(?m)^[ ]*' + re.escape($key) + '[ ]*[:=][ ]*(.*)$', $text)
    ...    modules=re
    IF    $match is None
        RETURN    ${None}
    END
    ${value}=    Evaluate    $match.group(1).strip()    modules=re
    RETURN    ${value}

IT COMMON - Get Key Value
    [Documentation]    Read one "key : value" or "key = value" line out of a command output.

    ...              The CLI families disagree on the separator: sc_cli get_pab_config
    ...              prints "rx adc lna mode      : 2 (FREE_RUNNING)" while
    ...              sc_cli get_asc_config prints "operationMode = FreeRun". This
    ...              keyword accepts both.

    ...              The key is matched literally, so "target tcp" does not match
    ...              "target tcp power" and "eCM online" does not match "eCM".

    [Arguments]    ${text}    ${key}
    ${value}=    IT COMMON - Find Key Value    ${text}    ${key}
    IF    $value is None
        Fail    Key "${key}" not found in output:\n${text}
    END
    RETURN    ${value}

IT COMMON - Get Cli Field
    [Documentation]    Read one field out of an sc_cli output by its label.

    ...              A thin wrapper over IT COMMON - Get Key Value that keeps the
    ...              call sites short, e.g. "rx adc lna mode" carries spaces so it
    ...              has to be quoted anyway.

    [Arguments]    ${text}    ${key}
    ${value}=    IT COMMON - Get Key Value    ${text}    ${key}
    RETURN    ${value}

IT COMMON - Get Cli Field Or Default
    [Documentation]    Read one field out of a command output, or a fallback value.

    ...              Used where the field is not printed at all in some states, so
    ...              a missing field is not a test failure but an expected value.

    [Arguments]    ${text}    ${key}    ${default}=${EMPTY}
    ${value}=    IT COMMON - Find Key Value    ${text}    ${key}
    IF    $value is None
        RETURN    ${default}
    END
    RETURN    ${value}

IT COMMON - Get Inline Values
    [Documentation]    The value of a label on every line that carries it.

    ...              Used where a command prints a table and every line carries
    ...              the same label, e.g. "config = 21.00 dB" in the
    ...              attenuation table of the RF board.

    [Arguments]    ${text}    ${label}
    ${pattern}=    Evaluate    r'%s[ ]*=[ ]*([^,]+)' % re.escape($label)    modules=re
    ${values}=    Evaluate    [m.group(1).strip().rstrip(']').strip() for m in re.finditer($pattern, $text)]    modules=re
    RETURN    ${values}

IT COMMON - Get Inline Field
    [Documentation]    Read a value out of a line that carries more than one label.

    ...              Some commands print everything on one line, e.g.
    ...              "state=2 name=ON_HOLD" or
    ...              "palGetNorthAfeInputTargetTcp success (value=33.099998 dBmV)".
    ...              The label of such a line is not at the start of it, so the
    ...              line anchored read of IT COMMON - Get Cli Field does not
    ...              find it.

    ...              The value ends at the first blank, and the lines are joined
    ...              with a blank first, so that a value on the last line of an
    ...              output does not run into the line behind it.

    [Arguments]    ${text}    ${key}
    ${flat}=    Evaluate    $text.replace(chr(10), ' ')    modules=builtins
    ${match}=    Evaluate
    ...    re.search(re.escape($key) + '[ ]*=[ ]*([^ ]+)', $flat)
    ...    modules=re
    IF    $match is None
        Fail    Key "${key}" not found in output:\n${text}
    END
    ${value}=    Evaluate    $match.group(1)    modules=re
    RETURN    ${value}

IT COMMON - Cli Inline Number Should Equal
    [Documentation]    Read an inline field out of a command output and compare it as a number.

    [Arguments]    ${text}    ${key}    ${expected}
    ${value}=    IT COMMON - Get Inline Field    ${text}    ${key}
    ${ok}=    Evaluate    abs(float($value) - float($expected)) < 0.001    modules=builtins
    IF    not $ok
        Fail    Field "${key}" is "${value}", expected "${expected}".\nOutput:\n${text}
    END
    RETURN    ${value}

IT COMMON - Read Live Nonvol Number
    [Documentation]    Read a nonvol number at full double precision from the running service.

    [Arguments]    ${path}
    Should Match Regexp    ${path}    ^/[a-z_0-9/]+$
    ${out}=    IT COMMON - Run Linux Command And Return Marked
    ...    python -c 'import ctypes; l=ctypes.CDLL("/usr/lib/libsc_cfg.so.1"); v=ctypes.c_double(); r=l.libsc_nonvol_get_number("${path}",ctypes.byref(v)); assert r == 0, "nonvol get failed: %d" % r; print("value=%.17g" % v.value)'
    ${value}=    IT COMMON - Get Inline Field    ${out}    value
    ${valid}=    Evaluate    math.isfinite(float($value))    modules=math
    Should Be True    ${valid}    Nonvol value is not finite: ${value}
    RETURN    ${value}

IT COMMON - Cli Field Should Equal
    [Documentation]    Read a field out of a command output and compare it.

    ...              On a mismatch the whole output is printed, otherwise a
    ...              failing comparison only says "1 != 2" and the reader has to
    ...              go and look for the command output.

    [Arguments]    ${text}    ${key}    ${expected}
    ${value}=    IT COMMON - Get Cli Field    ${text}    ${key}
    IF    "${value}" != "${expected}"
        Fail    Field "${key}" is "${value}", expected "${expected}".\nOutput:\n${text}
    END
    RETURN    ${value}

IT COMMON - Cli Number Should Equal
    [Documentation]    Read a field out of a command output and compare it as a number.

    ...              The CLI prints the numbers with a unit ("36.00 dBmV") and
    ...              with a fixed number of decimals, so the value is compared
    ...              numerically instead of as a string.

    [Arguments]    ${text}    ${key}    ${expected}
    ${value}=    IT COMMON - Get Cli Field    ${text}    ${key}
    ${number}=    Evaluate    float($value.split()[0])    modules=builtins
    ${ok}=    Evaluate    abs($number - float($expected)) < 0.001    modules=builtins
    IF    not $ok
        Fail    Field "${key}" is "${value}", expected "${expected}".\nOutput:\n${text}
    END
    RETURN    ${number}

# ---------------------------------------------------------------------------
# Assertions on the output of a command
# ---------------------------------------------------------------------------
IT COMMON - Dut Command Should Contain
    [Documentation]    Run a command on the DUT and check that the output contains a text.

    [Arguments]    ${cmd}    ${expected}    ${timeout}=15    ${log_name}=${sc_log}
    ${out}=    IT COMMON - Run Linux Command And Return    ${cmd}    ${timeout}    ${log_name}
    IF    "${expected}" not in $out
        Fail    Output of "${cmd}" does not contain "${expected}".\nOutput:\n${out}
    END
    RETURN    ${out}

IT COMMON - Dut Command Should Not Contain
    [Documentation]    Run a command on the DUT and check that the output does not contain a text.

    [Arguments]    ${cmd}    ${unexpected}    ${timeout}=15    ${log_name}=${sc_log}
    ${out}=    IT COMMON - Run Linux Command And Return    ${cmd}    ${timeout}    ${log_name}
    IF    "${unexpected}" in $out
        Fail    Output of "${cmd}" contains "${unexpected}".\nOutput:\n${out}
    END
    RETURN    ${out}

IT COMMON - Dut Command Should Succeed
    [Documentation]    Run a command on the DUT and check that it reported success.

    ...              The CLI families all print their own wording: sc_cli uses
    ...              "Success: ...", sc_rfboard_cli uses "<command>...success" and
    ...              the gRPC answers carry a "success" object. This keyword
    ...              accepts the sc_cli and sc_rfboard_cli wordings.

    [Arguments]    ${cmd}    ${timeout}=15    ${log_name}=${sc_log}
    ${out}=    IT COMMON - Run Linux Command And Return    ${cmd}    ${timeout}    ${log_name}
    IF    "Success" not in $out and "success" not in $out
        Fail    Command "${cmd}" did not report success.\nOutput:\n${out}
    END
    RETURN    ${out}

IT COMMON - Value Should Be One Of
    [Documentation]    Check that a value is one of a list of allowed values.

    ...              Used for the enumerations of the gNMI and gRPC answers,
    ...              e.g. the alignment status of a stage.

    [Arguments]    ${value}    ${allowed}
    IF    "${value}" not in $allowed
        Fail    Value "${value}" is not one of ${allowed}
    END
    RETURN    ${value}

# ---------------------------------------------------------------------------
# The lifecycle of the DUT
# ---------------------------------------------------------------------------
IT COMMON - Wait For Dut To Come Back
    [Documentation]    Wait until the DUT is back after a reboot.

    ...              A reboot takes the SSH session down. The next keyword
    ...              that talks to the DUT rebuilds the session, but the
    ...              connect gives up after the connect timeout (10 s), which
    ...              is much shorter than the boot of the DUT. This waits.

    ...              The other two sessions died with it as well, and their
    ...              transports do not notice it right away: the first command
    ...              on them would run on a dead channel and fail with an exit
    ...              status of -1. They are rebuilt by hand.

    ...              The AMP services come up after the SSH service, so the
    ...              wait goes on until the gNMI server of the DUT answers.
    ...              That is the same request the suites use, so the wait
    ...              proves the gNMI path works.

    ...              A session that is open proves nothing. The reset is
    ...              asynchronous: the DUT takes the connection a moment after
    ...              the reset, so the wait sees a session right away and the
    ...              command after it hits the DUT that is on its way up and
    ...              dies with a connection reset. So the wait asks the DUT
    ...              something and keeps on asking until the answer comes
    ...              back, and the gNMI check is part of that answer.

    ...              The boot of the bench unit takes about 90 s, but it was
    ...              measured at 10 minutes once, when the DUT came back with a
    ...              new configuration, so the timeout is generous.

    [Arguments]    ${timeout}=900    ${interval}=10
    ${start}=    Evaluate    time.time()    modules=time
    ${end}=    Evaluate    $start + int($timeout)    modules=time
    ${last}=    Set Variable    ${NONE}
    WHILE    True
        TRY
            SSH_IT.Wait For Connection    ${interval}    ${interval}
            SSH_IT_ROOT.Wait For Connection    ${interval}    ${interval}
            GNMI_IT.Wait For Connection    ${interval}    ${interval}
            ${probe}=    IT COMMON - Run Linux Command And Return    echo DUT_UP    timeout=${interval}
            Should Contain    ${probe}    DUT_UP
            ${out}=    IT COMMON - Run Linux Command And Return Marked
            ...    until gnmic -a 127.0.0.1:9339 --insecure get --path configuration-status >/dev/null 2>&1; do sleep ${interval}; done; echo gNMI_UP
            ...    timeout=300
            Should Contain    ${out}    gNMI_UP
            ...    msg=The gNMI server of the DUT did not come up within the timeout. The answer was:\n${out}
            ${uptime}=    IT COMMON - Run Linux Command And Return    uptime
            ${waited}=    Evaluate    int(time.time() - $start)    modules=time
            Log    The DUT is back, it took ${waited} seconds, uptime: ${uptime}
            RETURN    ${waited}
        EXCEPT    AS    ${reason}
            ${last}=    Set Variable    ${reason}
            Log    The DUT is not back yet (${reason})
        END
        IF    $end < time.time()
            Fail    The DUT did not come back within ${timeout}s: ${last}
        END
        Sleep    ${interval}s
    END

IT COMMON - Dut Is Up
    [Documentation]    Say whether the DUT takes a connection right now.

    ...              The answer comes fast on purpose: a keyword that waits
    ...              for the DUT takes a minute, and this one is asked every
    ...              few seconds while the unit is on its way down. The
    ...              difference between "the DUT is still up" and "the DUT is
    ...              gone" decides whether a reset has to be sent again.

    [Arguments]    ${timeout}=5
    ${up}=    SSH_IT.Is Alive    ${timeout}
    RETURN    ${up}

IT COMMON - Wait For Dut To Go Down
    [Documentation]    Wait until the DUT stops answering.

    ...              It says whether the unit went down within the timeout,
    ...              so a caller can send a reset again when the unit did
    ...              not take it.

    [Arguments]    ${timeout}=60    ${interval}=5
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    WHILE    $end > time.time()
        ${up}=    IT COMMON - Dut Is Up
        IF    not $up
            Log    The DUT does not take a connection any more, it is on its way down
            RETURN    ${True}
        END
        Sleep    ${interval}s
    END
    Log    The DUT still takes connections, it did not go down
    RETURN    ${False}

IT COMMON - Reboot The Dut And Wait For It
    [Documentation]    Reboot the DUT with the reset of the clish and wait for it.

    ...              The reset is **asynchronous**, and the DUT does not
    ...              always take it: the command is accepted (it answers with
    ...              the gNMI update of the reset control) and the unit keeps
    ...              running. That was measured on the bench: the uptime kept
    ...              counting for 20 minutes and the reboot came half an hour
    ...              later, with another reset.

    ...              So the reset is sent again while the unit is still up,
    ...              and the wait for the reboot goes on until the **boot id
    ...              of the running system is different** from the one that
    ...              was read before the reset.

    ...              ${attempts} is how many times the reset is sent,
    ...              ${settle} how long the unit is given to go down before
    ...              the reset is sent again.

    [Arguments]    ${timeout}=1200    ${interval}=10    ${attempts}=3    ${settle}=60
    ${before}=    IT COMMON - Get DUT Boot ID
    FOR    ${attempt}    IN RANGE    ${attempts}
        Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    reset
        ${down}=    IT COMMON - Wait For Dut To Go Down    timeout=${settle}    interval=5
        IF    $down
            ${after}=    IT COMMON - Wait For Dut To Have Rebooted    ${before}    timeout=${timeout}    interval=${interval}
            Log    The DUT rebooted, the boot id went from ${before} to ${after}
            IT COMMON - Wait For Dut To Come Back    timeout=900    interval=10
            RETURN    ${after}
        END
        Log    The DUT did not go down after the reset (attempt ${attempt} of ${attempts}), the reset is sent again
    END
    Fail    The DUT did not reboot after ${attempts} resets, the boot id is still ${before}

IT COMMON - Wait For Dut To Have Rebooted
    [Documentation]    Wait until the DUT really rebooted.

    ...              The reset of the clish is asynchronous: the command
    ...              answers with the gNMI update of the reset control, and
    ...              the unit goes down a moment later. A wait that only
    ...              asks the DUT whether it is there is answered while the
    ...              unit is still up and on its way down, so it says "the
    ...              DUT is back" before the reboot happened.

    ...              That is not a matter of a millisecond: the unit answered
    ...              the probe two seconds after the reset and the reboot came
    ...              after that. The check of the boot id right after the wait
    ...              said that the unit had not rebooted, and the four cases
    ...              behind it ran into a unit that was on its way down.

    ...              The boot id of the running system is the proof here. It
    ...              is read before the reset, and the wait goes on until it
    ...              can be read again and it is a different one. The age of
    ...              the system is not used: the unit can answer late after
    ...              the reboot (measured: the new SSH connections stay down
    ...              for minutes while the eCM ranges again), and by then the
    ...              fresh age already exceeds the one that was read before,
    ...              so "smaller than before" never becomes true.

    ...              ${before} is the boot id read before the reset.

    [Arguments]    ${before}    ${timeout}=1200    ${interval}=10
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    WHILE    True
        TRY
            ${after}=    IT COMMON - Get DUT Boot ID
        EXCEPT    AS    ${reason}
            Log    The DUT is not answering (${reason}), the reboot is on its way
        ELSE
            IF    $after != $before
                Log    The DUT rebooted, the boot id went from ${before} to ${after}
                RETURN    ${after}
            END
            Log    The DUT is still on the boot id ${after}, the reboot has not happened yet
        END
        IF    $end < time.time()
            Fail    The DUT did not reboot within ${timeout}s, the boot id is still ${before}
        END
        Sleep    ${interval}s
    END

IT COMMON - Wait For Dut Management Path To Come Back
    [Documentation]    Wait until the management path of the DUT answers again.

    ...              The DUT is reached through the eCM, so the management
    ...              path is the eCM itself. A PAB FreeRun round makes the
    ...              eCM range again, and the SSH sessions go down with it.

    ...              The sessions do not notice it right away: the transport
    ...              stays open while nothing comes back. So the commands that
    ...              follow are written into a channel that nobody reads,
    ...              and every one of them runs into its timeout. That is
    ...              what a PAB case looks like when the eCM is still ranging:
    ...              one failure and then a row of timeouts behind it.

    ...              A session that is open proves nothing here either. The
    ...              eCM takes the management path down and brings it up
    ...              again, and in between the DUT answers the connect and
    ...              then goes quiet. So the wait sends a command and keeps
    ...              on trying until the answer comes back.

    ...              This reports how long it took, because the time the eCM
    ...              needs is a number the report of the campaign should carry.

    [Arguments]    ${timeout}=600    ${interval}=10
    ${start}=    Evaluate    time.time()    modules=time
    ${end}=    Evaluate    $start + int($timeout)    modules=time
    ${last}=    Set Variable    ${NONE}
    WHILE    True
        TRY
            SSH_IT.Wait For Connection    ${interval}    ${interval}
            SSH_IT_ROOT.Wait For Connection    ${interval}    ${interval}
            GNMI_IT.Wait For Connection    ${interval}    ${interval}
            ${probe}=    IT COMMON - Run Linux Command And Return    echo PATH_UP    timeout=${interval}
            Should Contain    ${probe}    PATH_UP
            ${waited}=    Evaluate    int(time.time() - $start)    modules=time
            Log    The management path of the DUT is back, it took ${waited} seconds
            RETURN    ${waited}
        EXCEPT    AS    ${reason}
            ${last}=    Set Variable    ${reason}
            Log    The management path of the DUT is not back yet (${reason})
        END
        IF    $end < time.time()
            Fail    The management path of the DUT did not come back within ${timeout}s: ${last}
        END
        Sleep    ${interval}s
    END

# ---------------------------------------------------------------------------
# The firmware of the campaign
# ---------------------------------------------------------------------------
IT COMMON - Firmware Image Should Be On Server
    [Documentation]    Check that a firmware image is on the firmware server.

    ...              The DUT downloads the image itself over HTTP, so an image
    ...              that was never uploaded makes the upgrade fail with a
    ...              download error. This says it before the upgrade starts.

    ...              The request goes out from the DUT, not from the machine
    ...              that runs the tests, because the DUT is the one that has to
    ...              reach the server: it reaches it over the management port.

    ...              It is a HEAD request on purpose. A GET would pull the
    ...              whole image (288 MB) down the DUT to answer a question.

    ...              There is more than one image server on the bench and they
    ...              do not carry the same images, so the server can be given
    ...              here as well. See images/README.md.

    [Arguments]    ${image}    ${server}=${FW_SERVER}    ${timeout}=25
    ${url}=    IT COMMON - Firmware Http Url    ${server}    ${image}
    ${head}=    IT COMMON - Run Linux Command And Return Marked
    ...    curl -sI --max-time ${timeout} ${url} | head -n 2
    Log    ${head}
    Should Contain    ${head}    200 OK
    ...    msg=The firmware image ${image} is not on the firmware server ${server}. The answer of the server was:\n${head}
    RETURN    ${head}

IT COMMON - Firmware Http Url
    [Documentation]    The URL the DUT pulls an image from.

    ...              An IPv6 address has to be written in brackets in a URL
    ...              (http://[2001:...]/image); an IPv4 address takes no
    ...              brackets. The bench firmware server lives on IPv6.

    [Arguments]    ${server}    ${image}
    IF    ':' in $server
        ${url}=    Catenate    SEPARATOR=    http://[${server}]/    ${image}
    ELSE
        ${url}=    Catenate    SEPARATOR=    http://${server}/    ${image}
    END
    RETURN    ${url}

IT COMMON - Read Local File Or Return None
    [Documentation]    Read a local file, return NONE when it is not there.

    ...              The WBFFT captures of CF-023/CF-024 are pulled to the
    ...              machine that runs the suite, so the capture of the
    ...              reference firmware survives the firmware change between
    ...              the two runs of the suite.

    [Arguments]    ${path}
    ${exists}=    Run Keyword And Ignore Error    File Should Exist    ${path}
    IF    $exists[0] == 'FAIL'
        RETURN    NONE
    END
    ${text}=    Get File    ${path}
    RETURN    ${text}

# ---------------------------------------------------------------------------
# Writing a file on the DUT
# ---------------------------------------------------------------------------
IT COMMON - Write Sanity Fix Script On Dut
    [Documentation]    Put one corrected script of the sanity check on the DUT.

    ...              The checks of the sanity check that ship in the firmware are
    ...              wrong on this firmware, so the corrected ones are part of the
    ...              robot (resource/Sanity_test) and are written to the directory
    ...              of the DUT before the check runs. The library writes the file
    ...              and reads it back, so this keyword only returns when the file
    ...              on the DUT is the file of the robot, byte for byte.

    ...              The name is the name of the script in resource/Sanity_test,
    ...              e.g. "test-alignment_fix.sh". It is written under the directory
    ...              with that name and it is executable: the entry point is run
    ...              as ./<name>.

    ...              The file stays on the DUT, /data/Sanity_test is where the
    ...              sanity check is run from by hand as well.

    [Arguments]    ${name}    ${dir}=/data/Sanity_test    ${timeout}=120
    ${local}=    Normalize Path    ${CURDIR}/../Sanity_test/${name}
    ${report}=    SSH_IT_ROOT.Write Local File    ${local}    ${dir}/${name}    mode=755    resp_timeout=${timeout}    log_name=${sc_log}
    Log    ${report}
    RETURN    ${report}

# ---------------------------------------------------------------------------
# Waiting for a state change on the DUT
# ---------------------------------------------------------------------------
IT COMMON - Wait For Dut Json File
    [Documentation]    Read a JSON file of the DUT and parse it.

    ...              The services of the DUT write their files while they run,
    ...              so a read can catch a file that is half written. The file
    ...              is read again until it parses, at most ${timeout} seconds.

    [Arguments]    ${path}    ${timeout}=60    ${poll}=2
    ${end}=    Evaluate    time.time() + float($timeout)    modules=time
    ${now}=    Evaluate    time.time()    modules=time
    ${parsed}=    Evaluate    None    modules=builtins
    WHILE    $now < $end
        ${text}=    IT COMMON - Run Linux Command And Return Marked Buffer    cat ${path}
        TRY
            ${parsed}=    Evaluate    json.loads($text)    modules=json
        EXCEPT
            Log    ${path} does not hold valid JSON yet
        END
        IF    $parsed is not None
            RETURN    ${parsed}
        END
        Sleep    ${poll}
        ${now}=    Evaluate    time.time()    modules=time
    END
    Fail    The file ${path} did not hold valid JSON within ${timeout}s

IT COMMON - Wait For File On Dut
    [Documentation]    Wait until a file exists on the DUT and return its size in bytes.

    [Arguments]    ${path}    ${timeout}=${IT_WAIT_DEFAULT}    ${interval}=${IT_POLL_DEFAULT}
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    WHILE    $end > time.time()
        ${out}=    IT COMMON - Run Linux Command And Return Marked Buffer    ls -l ${path}
        ${match}=    Evaluate
        ...    re.search(r'(?m)^-[^ ]+[ ]+[^ ]+[ ]+[^ ]+[ ]+[^ ]+[ ]+([0-9]+)', $out)
        ...    modules=re
        IF    $match is not None
            RETURN    ${match.group(1)}
        END
        Sleep    ${interval}
    END
    Fail    File "${path}" did not appear on the DUT within ${timeout}s

IT COMMON - Wait For Dut Command Contains
    [Documentation]    Poll a command on the DUT until its output contains a text.

    ...              The regex free counterpart of IT COMMON - Wait For Dut Command
    ...              Match, and the one the suites should use.

    ...              The answer of the last poll is part of the failure message,
    ...              so a reader sees what the DUT actually said and not only
    ...              that the expected text was missing. That matters for the
    ...              cases that wait for a state the bench may not be in, e.g.
    ...              "eCM status = Operational" while the eCM is ranging.

    [Arguments]    ${cmd}    ${text}    ${timeout}=${IT_WAIT_DEFAULT}    ${interval}=${IT_POLL_DEFAULT}
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    ${last}=    Set Variable    ${EMPTY}
    WHILE    $end > time.time()
        ${out}=    IT COMMON - Run Linux Command And Return Marked Buffer    ${cmd}
        ${last}=    Set Variable    ${out}
        IF    "${text}" in $out
            RETURN    ${out}
        END
        Sleep    ${interval}
    END
    Fail    Command "${cmd}" did not contain "${text}" within ${timeout}s. The last answer was:\n${last}

IT COMMON - Wait For Dut Cli Field Different
    [Documentation]    Poll a command on the DUT until one labelled field has a value that is not the one given.

    ...              The counterpart of IT COMMON - Wait For Dut Cli Field, for the
    ...              cases where the state that tells the test that something
    ...              happened is the absence of a value: e.g. the stage of the
    ...              PAB is not IDLE any more because a round is running.

    [Arguments]    ${cmd}    ${key}    ${unexpected}    ${timeout}=${IT_WAIT_DEFAULT}    ${interval}=${IT_POLL_DEFAULT}
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    WHILE    $end > time.time()
        ${out}=    IT COMMON - Run Linux Command And Return Marked Buffer    ${cmd}
        ${value}=    IT COMMON - Find Key Value    ${out}    ${key}
        IF    $value is not None and $value != $unexpected
            RETURN    ${out}
        END
        Sleep    ${interval}
    END
    Fail    Command "${cmd}" did not leave "${key}" = "${unexpected}" within ${timeout}s

IT COMMON - Run Linux Command Until Not Refused
    [Documentation]    Run a command on the DUT until it is not refused.

    ...              Some commands of the DUT ask the MSC for the amplifier
    ...              before they do their work, e.g. "sc_cli calib_us_legacy"
    ...              asks for the ALN control. The MSC gives the amplifier to
    ...              the PAB service now and then and refuses the request
    ...              while the PAB has it ("Failed to request ALN control from
    ...              MSC, 7"). The refusal is not a fault of the DUT, so the
    ...              command is run again until the amplifier is free.

    [Arguments]    ${cmd}    ${refusal}    ${timeout}=${IT_WAIT_DEFAULT}    ${interval}=${IT_POLL_DEFAULT}    ${cmd_timeout}=60
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    WHILE    $end > time.time()
        ${out}=    IT COMMON - Run Linux Command And Return Marked Buffer    ${cmd}    timeout=${cmd_timeout}
        IF    "${refusal}" not in $out
            RETURN    ${out}
        END
        Log    The command was refused, it is run again: ${out}
        Sleep    ${interval}
    END
    Fail    Command "${cmd}" was still refused with "${refusal}" after ${timeout}s

IT COMMON - Wait For Dut Cli Field
    [Documentation]    Poll a command on the DUT until one labelled field has a value.

    [Arguments]    ${cmd}    ${key}    ${expected}    ${timeout}=${IT_WAIT_DEFAULT}    ${interval}=${IT_POLL_DEFAULT}
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    WHILE    $end > time.time()
        ${out}=    IT COMMON - Run Linux Command And Return Marked Buffer    ${cmd}
        ${value}=    IT COMMON - Find Key Value    ${out}    ${key}
        IF    $value is not None and "${value}" == "${expected}"
            RETURN    ${out}
        END
        Sleep    ${interval}
    END
    Fail    Command "${cmd}" did not reach "${key}" = "${expected}" within ${timeout}s

IT COMMON - Wait For Dut Cli Fields
    [Documentation]    Poll a command on the DUT until every labelled field has its value.

    ...              ${fields} is a list of "label=value" strings, e.g.

    ...              | ${fields}=    Create List    Completed=Yes    Current Stage=IDLE
    ...              | ${out}=    IT COMMON - Wait For Dut Cli Fields    sc_cli get_pab_status    ${fields}

    [Arguments]    ${cmd}    ${fields}    ${timeout}=${IT_WAIT_DEFAULT}    ${interval}=${IT_POLL_DEFAULT}
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    WHILE    $end > time.time()
        ${out}=    IT COMMON - Run Linux Command And Return Marked Buffer    ${cmd}
        ${all_match}=    Evaluate    True    modules=builtins
        FOR    ${field}    IN    @{fields}
            ${parts}=    Split String    ${field}    separator==    max_split=1
            ${label}=    Get From List    ${parts}    0
            ${wanted}=    Get From List    ${parts}    1
            ${value}=    IT COMMON - Find Key Value    ${out}    ${label}
            IF    $value is None or $value != $wanted
                ${all_match}=    Evaluate    False    modules=builtins
                BREAK
            END
        END
        IF    $all_match
            RETURN    ${out}
        END
        Sleep    ${interval}
    END
    Fail    Command "${cmd}" did not reach ${fields} within ${timeout}s

IT COMMON - Wait For Dut Command Match
    [Documentation]    Poll a command on the DUT until its output matches a regexp.

    ...              Used by the cases that wait for a state change to land, e.g.
    ...              the PAB status turning into DONE. Prefer
    ...              IT COMMON - Wait For Dut Command Contains and
    ...              IT COMMON - Wait For Dut Cli Field: a regexp written into a
    ...              suite loses every backslash that Robot Framework does not
    ...              know, so "\s" arrives as "s".

    [Arguments]    ${cmd}    ${pattern}    ${timeout}=${IT_WAIT_DEFAULT}    ${interval}=${IT_POLL_DEFAULT}
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    WHILE    $end > time.time()
        ${out}=    IT COMMON - Run Linux Command And Return Marked Buffer    ${cmd}
        ${match}=    Evaluate    re.search($pattern, $out)    modules=re
        IF    $match is not None
            RETURN    ${out}
        END
        Sleep    ${interval}
    END
    Fail    Command "${cmd}" did not produce a match for "${pattern}" within ${timeout}s

IT COMMON - Wait For Dut Exec Contains
    [Documentation]    Poll a command on the DUT until its output contains a text.

    ...              The same as IT COMMON - Wait For Dut Command Contains but the
    ...              command runs through the non interactive exec channel, which
    ...              is what gnmic and grpcurl need.

    [Arguments]    ${cmd}    ${text}    ${timeout}=${IT_WAIT_DEFAULT}    ${interval}=${IT_POLL_DEFAULT}
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    WHILE    $end > time.time()
        ${out}=    IT COMMON - Run Exec Command And Return    ${cmd}
        IF    "${text}" in $out
            RETURN    ${out}
        END
        Sleep    ${interval}
    END
    Fail    Command "${cmd}" did not contain "${text}" within ${timeout}s

# ---------------------------------------------------------------------------
# gNMI
# ---------------------------------------------------------------------------
IT COMMON - Gnmi Get And Return
    [Documentation]    Read one or more gNMI paths from the DUT and return the parsed response.

    ...              gnmic runs on the DUT (see IT COMMON - Grpcurl And Return Json
    ...              for why), against the loopback gNMI port.

    [Arguments]    ${paths}    ${timeout}=15    ${log_name}=${sc_log}
    ${result}=    GNMI_IT.Get And Return    ${paths}    resp_timeout=${timeout}    log_name=${log_name}
    RETURN    ${result}

IT COMMON - Gnmi Get Raw
    [Documentation]    Read gNMI paths from the DUT and return the raw answer.

    ...              Used where the answer is not a JSON object, e.g. the
    ...              capabilities of the server or the whole data tree.

    [Arguments]    ${paths}    ${timeout}=30    ${log_name}=${sc_log}
    ${cmd}=    Catenate
    ...    SEPARATOR=${SPACE}
    ...    gnmic -u gnmi -p sercommgnmi -a 127.0.0.1:9339 --insecure get --path '${paths}'
    ${raw}=    IT COMMON - Run Exec Command And Return    ${cmd}    ${timeout}    ${log_name}
    RETURN    ${raw}

IT COMMON - Gnmi Set And Return
    [Documentation]    Send a gNMI SET request to the DUT and return the raw answer.

    ...              ${updates} is a list of the --update arguments, e.g.
    ...              "/amp-identification/device-location/description:::string:::Lab".

    ...              Every update has to carry its own --update flag: gnmic
    ...              reads only the repeated --update option and silently
    ...              drops a bare path argument, so a SET written with one
    ...              --update followed by the paths sends a single update and
    ...              the server answers "Invalid input param" when the model
    ...              needs all of them (measured on CF-035, 2026-12-02).

    [Arguments]    ${updates}    ${deletes}=${EMPTY}    ${timeout}=30    ${log_name}=${sc_log}
    # An empty deletes may arrive as ${EMPTY}, as an empty list or as the
    # text of an empty list, depending on how the caller passes it; whatever
    # it is, the loop below needs a list.
    ${deletes}=    Evaluate    $deletes if isinstance($deletes, list) else []    modules=builtins
    ${cmd}=    Catenate
    ...    SEPARATOR=${SPACE}
    ...    gnmic -u gnmi -p sercommgnmi -a 127.0.0.1:9339 --insecure set
    FOR    ${update}    IN    @{updates}
        ${cmd}=    Catenate    ${cmd}    --update    ${update}
    END
    FOR    ${delete}    IN    @{deletes}
        ${cmd}=    Catenate    ${cmd}    --delete    ${delete}
    END
    ${raw}=    IT COMMON - Run Exec Command And Return    ${cmd}    ${timeout}    ${log_name}
    RETURN    ${raw}

IT COMMON - Gnmi Capabilities And Return
    [Documentation]    Read the capabilities of the gNMI server of the DUT.

    [Arguments]    ${timeout}=30    ${log_name}=${sc_log}
    ${cmd}=    Catenate
    ...    SEPARATOR=${SPACE}
    ...    gnmic -u gnmi -p sercommgnmi -a 127.0.0.1:9339 --insecure capabilities
    ${raw}=    IT COMMON - Run Exec Command And Return    ${cmd}    ${timeout}    ${log_name}
    RETURN    ${raw}

IT COMMON - Gnmi Get Updates
    [Documentation]    Return the update list of a gnmic answer.

    ...              gnmic answers with a JSON array that holds one object per
    ...              target, so the updates live under the first element.

    ...              A request the DUT refuses is answered with text and not
    ...              with JSON, so the answer is checked before it is read.

    [Arguments]    ${response}
    ${updates}=    GnmiPath.Updates Of    ${response}
    RETURN    ${updates}

IT COMMON - Gnmi Get Leaf Value
    [Documentation]    Read one leaf out of a gNMI response.

    ...              The gnmic answer nests the values three levels deep, under
    ...              updates -> values -> <path>, so every caller would otherwise
    ...              repeat the same three index operations.

    [Arguments]    ${response}    ${path}
    ${value}=    GnmiPath.Resolve    ${response}    ${path}
    IF    $value is None
        ${text}=    Evaluate    str($response)[:400]    modules=builtins
        Fail    Path "${path}" not found in the gNMI response: ${text}
    END
    RETURN    ${value}

IT COMMON - Gnmi Leaf Names
    [Documentation]    Return the leaf names of one gNMI path.

    [Arguments]    ${response}    ${path}
    ${value}=    IT COMMON - Gnmi Get Leaf Value    ${response}    ${path}
    ${names}=    Evaluate    list($value.keys())    modules=builtins
    RETURN    ${names}

IT COMMON - Gnmi Get All Values
    [Documentation]    Return the values of every update of a gNMI answer.

    ...              A GET with a wildcard path answers with one update per
    ...              matched instance, and the values of such an update are
    ...              held under the path without its key selectors, so the
    ...              values have to be collected instead of looked up by the
    ...              path of the request.

    [Arguments]    ${response}
    ${values}=    GnmiPath.All Values    ${response}
    RETURN    ${values}

IT COMMON - Gnmi Get Leaf Value Or Default
    [Documentation]    Read one leaf out of a gNMI response, or a fallback value.

    ...              The answer of the DUT can lag the request: right after a
    ...              SET the answer of a GET can still carry the leaf of the
    ...              state before the request. A caller that polls for a
    ...              change uses this, so a missing leaf is not a failure but
    ...              "not yet".

    [Arguments]    ${response}    ${path}    ${default}=${EMPTY}
    ${value}=    GnmiPath.Resolve    ${response}    ${path}
    IF    $value is None
        RETURN    ${default}
    END
    RETURN    ${value}

IT COMMON - Wait For Software Upgrade Status
    [Documentation]    Poll the software-upgrade-status of one image until it
    ...              is staged for the next boot.

    ...              The upgradefw command writes the image to the inactive
    ...              partition, and the write is done when the status of the
    ...              image carries is-next-active=true and status=VALID. On
    ...              00.04.708 the clish session of the upgradefw command does
    ...              not come back after the write (the transport stays open
    ...              while nothing is answered, so the command runs into its
    ...              timeout and the library rebuilds the session), so the
    ...              staging is polled over gNMI instead of the answer of the
    ...              command. The answer of the last poll is part of the
    ...              failure message.

    [Arguments]    ${image}    ${timeout}=900    ${interval}=10
    ${path}=    Evaluate    'software-upgrade-status[file-name=' + $image + ']'    modules=builtins
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    ${last}=    Set Variable    ${EMPTY}
    WHILE    $end > time.time()
        ${response}=    IT COMMON - Gnmi Get And Return    ${path}
        ${value}=    IT COMMON - Gnmi Get Leaf Value Or Default    ${response}    ${path}    default=${NONE}
        ${last}=    Set Variable    ${value}
        IF    $value is not None
            ${next}=    IT COMMON - Get Dict Field    ${value}    is-next-active
            ${status}=    IT COMMON - Get Dict Field    ${value}    status
            IF    $next == True and "${status}" == "VALID"
                RETURN    ${value}
            END
            # A failed write marks the status (INVALID / FAILED / ERROR /
            # ...FAIL...) and the tree stays up -- the wait must end at once
            # instead of polling out the whole timeout.
            ${failed}=    Evaluate    $status is not None and bool(re.search('(?i).*(FAIL|ERROR|INVALID).*', str($status)))    modules=re
            IF    ${failed}
                Fail    The image ${image} failed to stage: status="${status}", last answer:\n${value}
            END
        END
        Sleep    ${interval}
    END
    Fail    The image ${image} did not become the next active image within ${timeout}s. The last answer was:\n${last}

IT COMMON - Gnmi Instances With
    [Documentation]    The instances of a wildcard answer whose leaf holds a value.

    ...              Used to ask whether the DUT is busy, e.g. whether any
    ...              alignment stage still reports ALIGN_STATUS_IN_PROGRESS.

    [Arguments]    ${response}    ${leaf}    ${value}
    ${instances}=    GnmiPath.Instances With    ${response}    ${leaf}    ${value}
    RETURN    ${instances}

IT COMMON - Wait For Gnmi Leaf Value
    [Documentation]    Wait until the leaf of a gNMI path holds a wanted value.

    ...              The answer of the GET is polled every ${poll} seconds
    ...              until the leaf holds one of ${accepted}, at most
    ...              ${timeout} seconds.

    [Arguments]    ${path}    ${accepted}    ${timeout}=300    ${poll}=5
    ${end}=    Evaluate    time.time() + float($timeout)    modules=time
    ${now}=    Evaluate    time.time()    modules=time
    VAR    ${value}    ${NONE}
    WHILE    $now < $end
        ${response}=    IT COMMON - Gnmi Get And Return    ${path}
        ${value}=    IT COMMON - Gnmi Get Leaf Value Or Default    ${response}    ${path}
        IF    $value in $accepted
            RETURN    ${value}
        END
        Sleep    ${poll}
        ${now}=    Evaluate    time.time()    modules=time
    END
    Fail    The leaf "${path}" did not reach ${accepted} within ${timeout}s, it reads "${value}"

IT COMMON - Wait For Gnmi Leaf Value Changed
    [Documentation]    Wait until the leaf of a gNMI path holds a new value.

    ...              Used to wait until the DUT has reacted to a request: a
    ...              leaf that carries a timestamp changes every time the DUT
    ...              answers differently, so it tells a fresh answer from the
    ...              one that was already there before the request.

    [Arguments]    ${path}    ${previous}    ${timeout}=120    ${poll}=2
    ${end}=    Evaluate    time.time() + float($timeout)    modules=time
    ${now}=    Evaluate    time.time()    modules=time
    VAR    ${value}    ${NONE}
    WHILE    $now < $end
        ${response}=    IT COMMON - Gnmi Get And Return    ${path}
        ${value}=    IT COMMON - Gnmi Get Leaf Value Or Default    ${response}    ${path}
        IF    $value != $previous
            RETURN    ${value}
        END
        Sleep    ${poll}
        ${now}=    Evaluate    time.time()    modules=time
    END
    Fail    The leaf "${path}" did not change within ${timeout}s, it still reads "${value}"

IT COMMON - Wait For No Gnmi Instance With
    [Documentation]    Wait until no instance of a wildcard path holds a value.

    ...              The answer of the GET is polled every ${poll} seconds
    ...              until no instance holds ${value} in its ${leaf}, at most
    ...              ${timeout} seconds. The DUT refuses a request while it
    ...              is busy, so a suite has to wait for the DUT to be free
    ...              before it sends one.

    [Arguments]    ${path}    ${leaf}    ${value}    ${timeout}=300    ${poll}=5
    ${end}=    Evaluate    time.time() + float($timeout)    modules=time
    ${now}=    Evaluate    time.time()    modules=time
    VAR    ${busy}    ${NONE}
    WHILE    $now < $end
        ${response}=    IT COMMON - Gnmi Get And Return    ${path}
        ${busy}=    IT COMMON - Gnmi Instances With    ${response}    ${leaf}    ${value}
        IF    $busy == []
            RETURN    ${busy}
        END
        Sleep    ${poll}
        ${now}=    Evaluate    time.time()    modules=time
    END
    Fail    The path "${path}" still holds ${value} in ${leaf} after ${timeout}s: ${busy}

IT COMMON - Wait For Software Upgrade To Settle
    [Documentation]    Wait until the software upgrade of the DUT is over.

    ...              A SET of software-upgrade/update-type starts a download, a
    ...              flash or a reboot. A second SET while the first one is still
    ...              running is refused with "LoadMgrInitiateSSD Failed", so the
    ...              next request has to wait until the upgrade is over. That was
    ...              measured on the bench: the SET of UPDATE_NOW was followed by
    ...              a SET of UPDATE_PUSH_ONLY six seconds later, the status of
    ...              the image was DOWNLOADING, and the second SET was refused.

    ...              The status of an image of software-upgrade-status is
    ...              DOWNLOADING while the image is fetched and WRITING while it
    ...              is written to flash (measured on this bench: about 60 s and
    ...              85 s). The wait is over when no entry holds one of the two
    ...              and the DUT has answered for ${quiet} seconds in a row: a
    ...              type that reboots the unit takes it away a moment after the
    ...              status has reached its final value.

    ...              The DUT goes away while it reboots, so a poll that is not
    ...              answered is no failure: the sessions are rebuilt and the
    ...              wait goes on.

    [Arguments]    ${timeout}=1800    ${interval}=10    ${quiet}=120
    ${start}=    Evaluate    time.time()    modules=time
    ${end}=    Evaluate    $start + int($timeout)    modules=time
    ${quiet_since}=    Set Variable    ${NONE}
    ${last}=    Set Variable    ${NONE}
    WHILE    True
        TRY
            ${response}=    IT COMMON - Gnmi Get And Return    software-upgrade-status[file-name=*]
            ${entries}=    IT COMMON - Gnmi Get All Values    ${response}
            ${busy}=    Evaluate
            ...    [e for e in $entries if str(e.get('status', '')).upper() in ('DOWNLOADING', 'WRITING')]
            ...    modules=builtins
            ${is_busy}=    Evaluate    len($busy) > 0    modules=builtins
            IF    $is_busy
                ${quiet_since}=    Set Variable    ${NONE}
                ${last}=    Set Variable    ${busy}
                Log    The software upgrade of the DUT is still running: ${busy}
            ELSE IF    $quiet_since is None
                ${quiet_since}=    Evaluate    time.time()    modules=time
                Log    No image is downloading or writing any more: ${entries}
            ELSE
                ${enough}=    Evaluate    time.time() - $quiet_since >= int($quiet)    modules=time
                IF    $enough
                    ${waited}=    Evaluate    int(time.time() - $start)    modules=time
                    Log    The software upgrade of the DUT has settled, it took ${waited} seconds: ${entries}
                    RETURN    ${waited}
                END
            END
        EXCEPT    AS    ${reason}
            ${quiet_since}=    Set Variable    ${NONE}
            ${last}=    Set Variable    ${reason}
            Log    The DUT does not answer (${reason}), the upgrade is on its way
            TRY
                IT COMMON - Wait For Dut To Come Back    timeout=1800    interval=10
            EXCEPT    AS    ${back_reason}
                Log    The DUT is not back yet (${back_reason})
            END
        END
        IF    $end < time.time()
            Fail    The software upgrade of the DUT did not settle within ${timeout}s: ${last}
        END
        Sleep    ${interval}s
    END

IT COMMON - Gnmi Leaf Names Of
    [Documentation]    Return the leaf names of a value that is already a dict.

    [Arguments]    ${value}
    ${names}=    Evaluate    list($value.keys())    modules=builtins
    RETURN    ${names}

IT COMMON - Get Dict Field
    [Documentation]    Read one field out of a dictionary.

    ...              Used for the nested answers of gNMI and gRPC, e.g. the
    ...              stage objects of the PAB result container.

    [Arguments]    ${data}    ${field}
    IF    $field not in $data
        Fail    Field "${field}" not found in: ${data}
    END
    RETURN    ${data}[${field}]

IT COMMON - Dicts Should Match Numerically
    [Documentation]    Compare two dicts field by field, recursively.

    ...              The file and the HAL serialize the same value with
    ...              different float precision (the file keeps 31.8 where the
    ...              HAL keeps 31.799999237060547), so every number of the two
    ...              sides is compared rounded to two decimals. Nested dicts
    ...              and lists are compared element by element; strings,
    ...              booleans and the rest are compared exactly. The two sides
    ...              must carry the same keys, otherwise the check fails.

    [Arguments]    ${expected}    ${actual}    ${path}=<root>
    ${expected_keys}=    Evaluate    sorted($expected.keys())    modules=builtins
    ${actual_keys}=    Evaluate    sorted($actual.keys())    modules=builtins
    Should Be Equal    ${expected_keys}    ${actual_keys}
    ...    msg=The keys differ at ${path}: ${expected_keys} != ${actual_keys}
    FOR    ${key}    IN    @{expected_keys}
        ${child}=    Evaluate    "${path}" + "." + "${key}"    modules=builtins
        ${left}=    Set Variable    ${expected}[${key}]
        ${right}=    Set Variable    ${actual}[${key}]
        IT COMMON - Value Should Match    ${left}    ${right}    ${child}
    END

IT COMMON - Value Should Match
    [Documentation]    Compare one value with another: a dict or a list
    ...              recursively, a number rounded to two decimals, anything
    ...              else exactly. The path names the field in the failure
    ...              message, so the report says which value of which side
    ...              disagrees.

    [Arguments]    ${expected}    ${actual}    ${path}
    ${ftype}=    Evaluate    $expected.__class__.__name__    modules=builtins
    IF    "${ftype}" == "dict"
        IT COMMON - Dicts Should Match Numerically    ${expected}    ${actual}    ${path}
    ELSE IF    "${ftype}" == "list"
        ${expected_len}=    Get Length    ${expected}
        ${actual_len}=    Get Length    ${actual}
        Should Be Equal As Integers    ${expected_len}    ${actual_len}
        ...    msg=The list length differs at ${path}: ${expected_len} != ${actual_len}
        FOR    ${i}    IN RANGE    ${expected_len}
            ${child}=    Evaluate    "${path}" + "[" + "${i}" + "]"    modules=builtins
            ${left}=    Get From List    ${expected}    ${i}
            ${right}=    Get From List    ${actual}    ${i}
            IT COMMON - Value Should Match    ${left}    ${right}    ${child}
        END
    ELSE IF    "${ftype}" in ("int", "float")
        ${expected_round}=    Evaluate    round($expected, 2)    modules=builtins
        ${actual_round}=    Evaluate    round($actual, 2)    modules=builtins
        Should Be Equal As Numbers    ${expected_round}    ${actual_round}
        ...    msg=The value differs at ${path}: ${expected} != ${actual}
    ELSE
        Should Be Equal    ${expected}    ${actual}
        ...    msg=The value differs at ${path}: ${expected} != ${actual}
    END

IT COMMON - Gnmi Stage Leaves Should Exist
    [Documentation]    Check that a gNMI container holds a stage and that the stage holds its leaves.

    ...              The PAB result container holds the seven stages, and every
    ...              stage holds the leaves of that stage.

    ...              ${leaves} is the list of the wanted leaf names as a JSON
    ...              array, e.g. ["status", "message"]. The dictionary syntax of
    ...              Robot Framework carries strings only, so a list of leaves
    ...              travels as JSON.

    [Arguments]    ${container}    ${stage}    ${leaves}
    ${wanted}=    Evaluate    json.loads($leaves)    modules=json
    ${stage_value}=    IT COMMON - Get Dict Field    ${container}    ${stage}
    ${names}=    IT COMMON - Gnmi Leaf Names Of    ${stage_value}
    IT COMMON - Gnmi Leaves Should Exist    ${names}    ${wanted}
    RETURN    ${names}

IT COMMON - Gnmi Leaf Should Exist
    [Documentation]    Check that a leaf is present in the value of a gNMI path.

    ...              The IT template asks for "every leaf defined for the stage is
    ...              present", so the check is on the name, not on the value.

    [Arguments]    ${value}    ${leaf}
    IF    $leaf not in $value
        Fail    Leaf "${leaf}" is missing. Present leaves: ${value}
    END
    RETURN    ${leaf}

IT COMMON - Gnmi Leaves Should Exist
    [Documentation]    Check that every leaf of a list is present in a gNMI value.

    [Arguments]    ${value}    ${leaves}
    FOR    ${leaf}    IN    @{leaves}
        IT COMMON - Gnmi Leaf Should Exist    ${value}    ${leaf}
    END
    RETURN    ${leaves}

# ---------------------------------------------------------------------------
# gRPC
# ---------------------------------------------------------------------------
IT COMMON - Grpcurl And Return Raw
    [Documentation]    Call a gRPC method on the DUT and return the answer as it is.

    ...              grpcurl runs on the DUT through the same SSH session that
    ...              ViperGnmi uses, because that library opens a non interactive
    ...              exec channel: whatever the command is, it lands on the SSH
    ...              host, and the SSH host here is the DUT.

    [Arguments]    ${proto}    ${method}    ${data}=${EMPTY}    ${timeout}=15
    ${cmd}=    Catenate
    ...    SEPARATOR=${SPACE}
    ...    grpcurl -plaintext
    ...    -import-path ${GRPC_PROTO_PATH.path}
    ...    -proto ${proto}
    IF    $data == ""
        ${cmd}=    Catenate    ${cmd}    -d '{}'    ${GRPC_TARGET}    ${method}
    ELSE
        ${cmd}=    Catenate    ${cmd}    -d '${data}'    ${GRPC_TARGET}    ${method}
    END
    # The payload of a gRPC call is a JSON with double quotes, and clish
    # wraps the command of the exec channel in "sh -c \"...\"", which cuts
    # the payload apart. The call goes over the ROOT session of the DUT.
    ${raw}=    IT COMMON - Run Linux Command And Return Marked    ${cmd}    ${timeout}
    RETURN    ${raw}

IT COMMON - Grpcurl And Return Json
    [Documentation]    Call a gRPC method on the DUT and return the parsed response.

    ...              An answer that holds one JSON document gives that document,
    ...              an answer of a streaming call holds one document per
    ...              message and gives the list of them.

    [Arguments]    ${proto}    ${method}    ${data}=${EMPTY}    ${timeout}=15
    ${raw}=    IT COMMON - Grpcurl And Return Raw    ${proto}    ${method}    ${data}    ${timeout}
    ${documents}=    GrpcJson.Parse Documents    ${raw}
    IF    not $documents
        Fail    The gRPC call ${method} did not answer with JSON: ${raw}
    END
    IF    len($documents) == 1
        RETURN    ${documents[0]}
    END
    RETURN    ${documents}

IT COMMON - Grpcurl And Return Json List
    [Documentation]    Call a gRPC method on the DUT and return every JSON
    ...              document of the answer.

    ...              A streaming call answers with one document per message,
    ...              e.g. the progress of the calibration stages of
    ...              StartCalibration and the failure at the end of it.

    [Arguments]    ${proto}    ${method}    ${data}=${EMPTY}    ${timeout}=15
    ${raw}=    IT COMMON - Grpcurl And Return Raw    ${proto}    ${method}    ${data}    ${timeout}
    ${documents}=    GrpcJson.Parse Documents    ${raw}
    IF    not $documents
        Fail    The gRPC call ${method} did not answer with JSON: ${raw}
    END
    RETURN    ${documents}

IT COMMON - Grpc Should Succeed
    [Documentation]    Check that a gRPC answer carries success.status = SUCCESS.

    [Arguments]    ${response}
    ${success}=    IT COMMON - Grpc Get Field    ${response}    success
    ${status}=    IT COMMON - Grpc Get Field    ${success}    status
    IF    "${status}" != "SUCCESS"
        Fail    gRPC call did not succeed: ${response}
    END
    RETURN    ${response}

IT COMMON - Grpc Get Field
    [Documentation]    Read one field out of a parsed gRPC response.

    [Arguments]    ${response}    ${field}
    IF    $field not in $response
        Fail    Field "${field}" not found in the gRPC response: ${response}
    END
    RETURN    ${response}[${field}]

IT COMMON - Grpc Get Nested
    [Documentation]    Read a field out of a nested gRPC response object.

    ...              ${path} is a list of keys, e.g. ["pabConfig", "pabTargetTcp"].

    [Arguments]    ${response}    ${path}
    ${value}=    Evaluate
    ...    __import__('functools').reduce(lambda o, k: o[k], $path, $response)
    ...    modules=builtins
    RETURN    ${value}

IT COMMON - Grpc Field Should Exist
    [Documentation]    Check that a field is present in a gRPC answer object.

    [Arguments]    ${response}    ${field}
    IF    $field not in $response
        Fail    Field "${field}" not found in the gRPC response: ${response}
    END
    RETURN    ${response}[${field}]

IT COMMON - Grpc Should Not Have Field
    [Documentation]    Check that a field is not present in a gRPC answer object.

    ...              A failed call carries a "failure" object instead of a
    ...              "success" one, so the absence of the failure object is
    ...              what tells the two apart.

    [Arguments]    ${response}    ${field}
    IF    $field in $response
        Fail    Field "${field}" is present in the gRPC response: ${response}
    END
    RETURN    ${response}

IT COMMON - Grpc Number Should Equal
    [Documentation]    Read a field out of a gRPC answer and compare it as a number.

    ...              gRPC answers carry the numbers as JSON numbers, so the
    ...              comparison has to be numeric: "36" and "36.0" are the same
    ...              value but not the same string.

    [Arguments]    ${response}    ${path}    ${expected}
    ${value}=    IT COMMON - Grpc Get Nested    ${response}    ${path}
    ${ok}=    Evaluate    abs(float($value) - float($expected)) < 0.001    modules=builtins
    IF    not $ok
        Fail    Field ${path} is "${value}", expected "${expected}".\nResponse: ${response}
    END
    RETURN    ${value}

IT COMMON - Grpc Enum Should Match Cli
    [Documentation]    Compare an enum of a gRPC answer with the text of the CLI.

    ...              The gRPC answer carries the full name of the enum, e.g.
    ...              "ALIGN_PAB_STAGE_2", while the CLI prints the short name,
    ...              e.g. "STAGE2". The underscores are taken out of both
    ...              before they are compared: the CLI has none in the stage
    ...              names, but the gRPC answer has one between the word and
    ...              the number. Without that the two answers only match while
    ...              the PAB is idle, and a PAB that is in the middle of a round
    ...              would report a mismatch that is not there.

    [Arguments]    ${grpc_value}    ${cli_value}
    ${grpc_short}=    Evaluate    $grpc_value.replace('_', '')    modules=builtins
    ${cli_short}=    Evaluate    $cli_value.replace('_', '')    modules=builtins
    IF    not $grpc_short.endswith($cli_short)
        Fail    The gRPC value "${grpc_value}" does not match the CLI value "${cli_value}"
    END
    RETURN    ${grpc_value}

IT COMMON - Grpc Get Nested Or Default
    [Documentation]    Read a field out of a nested gRPC response object, or a fallback value.

    ...              Used where the answer of the DUT does not carry every
    ...              field in every state, e.g. a boolean that protobuf leaves
    ...              out while it is false.

    [Arguments]    ${response}    ${path}    ${default}=${NONE}
    ${value}=    Evaluate
    ...    __import__('functools').reduce(lambda o, k: o.get(k, None), $path, $response)
    ...    modules=builtins
    IF    $value is None
        RETURN    ${default}
    END
    RETURN    ${value}

IT COMMON - Restore Grpc Configuration
    [Documentation]    Put a configuration back over gRPC and check that it took.

    ...              ${payload} is the JSON payload of the SET call, e.g.
    ...              {"pabConfig": {...}}, ${method} is the SET call and
    ...              ${get_method} is the call that reads the configuration
    ...              back. An empty payload means that nothing was set, so
    ...              there is nothing to restore.

    ...              ${path} is the path of the field that is checked after
    ...              the SET, e.g. ["pabConfig", "rpdPwrdThreshold"]. The
    ...              value of that field in the payload is the value it has
    ...              to carry afterwards.

    [Arguments]    ${proto}    ${method}    ${get_method}    ${payload}    ${path}=${EMPTY}
    # The payload is a JSON with double quotes in it, so it must not be put
    # into the condition as text.
    IF    $payload is None or $payload == ''
        Log    Nothing was set, so there is nothing to restore
        RETURN
    END
    ${response}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${method}    ${payload}
    IT COMMON - Grpc Should Succeed    ${response}
    IF    $path
        ${after}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${get_method}
        ${wanted}=    Evaluate    json.loads($payload)    modules=json
        ${value}=    IT COMMON - Grpc Get Nested Or Default    ${after}    ${path}
        ${expected}=    IT COMMON - Grpc Get Nested Or Default    ${wanted}    ${path}
        ${ok}=    Evaluate    abs(float($value) - float($expected)) < 0.001    modules=builtins
        IF    not $ok
            Fail    The configuration was not restored: ${path} is "${value}", expected "${expected}".\nAnswer: ${after}
        END
    END
    RETURN    ${response}

IT COMMON - Wait For Grpc Nested Field Value
    [Documentation]    Poll a gRPC call until a field of the answer has a value.

    ...              ${proto} and ${method} are the call, ${path} is the path
    ...              of the field inside the answer, e.g.
    ...              ["pabStatus", "isCompleted"], and ${expected} is the value
    ...              the field has to reach. The answer of the last poll is
    ...              part of the failure message.

    [Arguments]    ${proto}    ${method}    ${path}    ${expected}    ${timeout}=${IT_WAIT_DEFAULT}    ${interval}=${IT_POLL_DEFAULT}
    ${end}=    Evaluate    time.time() + int($timeout)    modules=time
    ${last}=    Set Variable    ${EMPTY}
    WHILE    $end > time.time()
        ${response}=    IT COMMON - Grpcurl And Return Json    ${proto}    ${method}
        ${value}=    IT COMMON - Grpc Get Nested Or Default    ${response}    ${path}    default=${NONE}
        ${last}=    Set Variable    ${response}
        IF    $value is not None and "${value}" == "${expected}"
            RETURN    ${response}
        END
        Sleep    ${interval}
    END
    Fail    The gRPC call ${method} did not reach ${path} = "${expected}" within ${timeout}s. The last answer was:\n${last}

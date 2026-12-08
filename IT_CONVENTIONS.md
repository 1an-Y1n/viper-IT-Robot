# IT suite conventions (DZ300-1757)

These are the rules the IT suites under `IT/` follow. They exist because the
suites are generated from a test template and have to stay readable and
consistent with the rest of the project.

## Layout

```
IT/
  __init_resource.robot          what every IT suite imports
  <SHEET>/
    __init_resource.robot        what the suites of this sheet import
    <ID>/
      #<ID>.robot                the suite of that one test item
```

One folder per test item, one file per test item, the file named `#<ID>.robot`.
The `#` prefix keeps the file ahead of the other files of the folder in a
directory listing (`IT/PAB/PAB-016/#PAB-016.robot`).

A suite imports its sheet's `__init_resource.robot` with
`Resource    ../__init_resource.robot`, because the suite sits one level below
the sheet folder.

## File header

Every suite carries the header block right under `*** Settings ***`:

```robotframework
*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: what this suite checks
Documentation    <Sheet> | <area>
...              one or two lines on what the case does
Resource    ../__init_resource.robot
```

`*** Variables ***` and `*** Test Cases ***` follow, then `*** Keywords ***`.

## Test case naming

`[<ID>-<n>]<what the step does>`, for example `[PAB-001-1]Preset the PAB
configuration`. The number is the step order inside the test item, so a reader
can follow the template's procedure step by step.

Every test case carries `[Tags]`. The first tag is the sheet name (`PAB`,
`ALIGNMENT`, `ASC`, `CUST_FACING`), then the area (`CLI`,
`GNMI`, `GRPC`, `FILE`), then `WRITE` when the case changes the state of the
DUT.

## Variables

Use `VAR`, never `Set Variable`, and declare the log names at the start of the
test case:

```robotframework
    VAR    ${sc_log}    ${case_name}-1_sc_cli.log
```

`${case_name}` comes from the suite variables
(`${SUITE NAME.rsplit('#')[-1]}`) and is the test item id, so the log file of a
case is named after the item it belongs to.

## Assertions: no regexes in the suites

Robot Framework processes escape sequences in every string literal, and an
unknown escape loses its backslash. `"\s"` becomes `"s"` and `"\t"` becomes a
real tab, so a regex written straight into a test file breaks in a way that is
invisible until it silently matches the wrong thing.

So the suites never write a regex. They use the shared keywords of
`resource/Common/IT_Common.resource` instead:

| What is checked | Keyword |
| --- | --- |
| a labelled field of a command output | `IT COMMON - Get Cli Field`, `IT COMMON - Cli Field Should Equal` |
| a labelled field, with a fallback when absent | `IT COMMON - Get Cli Field Or Default` |
| a plain substring of a command output | `IT COMMON - Dut Command Should Contain` |
| a command that reported success | `IT COMMON - Dut Command Should Succeed` |
| a state change to land | `IT COMMON - Wait For Dut Cli Field`, `IT COMMON - Wait For Dut Cli Fields`, `IT COMMON - Wait For Dut Command Contains` |
| a leaf of a gNMI path | `IT COMMON - Gnmi Get Leaf Value`, `IT COMMON - Gnmi Leaves Should Exist` |
| a field of a gRPC answer | `IT COMMON - Grpc Get Field`, `IT COMMON - Grpc Get Nested`, `IT COMMON - Grpc Should Succeed` |

If a regex really is unavoidable, use character classes only (`[ ]*` for
blanks, `[0-9]+` for digits) or double the backslash (`\\s` reaches Python as
`\s`).

## The four Robot Framework traps

All of them cost a whole run of the suites before they were found, so they
are written down here.

### A variable of a test case is not visible in the keywords it calls

`VAR    ${x}    value` makes a **local** variable of the test case, and a
keyword that the test calls does not see it. The scope has to be named:

```robotframework
    VAR    ${x}    value                  # local: the keyword never sees it
    VAR    ${x}    value    scope=TEST    # test scope: the keyword sees it
```

This is why the log file of a test case is declared with `scope=TEST`: the
common keywords read `${sc_log}` as the name of the log file of the case that
is running, and a keyword only sees a variable of the test scope.

The call site of a keyword sees the local variable either way, so a value
that is passed to a keyword as an argument does not need the scope.

### A condition is Python, not Robot

An `IF` condition is evaluated as a Python expression, so:

| Wrong | Right | Why |
| --- | --- | --- |
| `IF    ${field} NOT IN @{data}` | `IF    $field not in $data` | `NOT IN` is not a Python operator, and `${field}` is put into the expression as text |
| `IF    ${update}[Path] == ${path}` | `IF    $update['Path'] == $path` | `${path}` is put into the expression as text, so a path like `pab-result/stage-1` is read as a division |
| `IF    "${value}" != "${expected}"` | keep it | the quotes are what make it safe |

`$name` hands the value over as an object, `${name}` hands it over as text.
The bare `$` form is the one to use in a condition.

### A `$name` inside quotes is not replaced

`Evaluate` and `IF` replace `$name` only when the variable stands alone in the
expression. Inside a quoted string the single-dollar form stays **literal**,
so the expression compares the text `$name` itself; the braced `${name}` form
is replaced everywhere:

```robotframework
${child}=    Evaluate    "$path" + "." + "$key"    # "$path" stays literal
${child}=    Evaluate    "${path}" + "." + "${key}"    # replaced
IF    "$ftype" == "dict"    # $ftype stays literal, the branch is never taken
IF    "${ftype}" == "dict"    # replaced
```

Measured on CF-014 (2026-12-02): `IT COMMON - Dicts Should Match Numerically`
first reported every failure at the literal path `$path.$key` and took the
wrong branch, because the variables inside the quotes were never replaced. The
bare form is fine outside quotes (`$expected.keys()`, `$field not in $data`).

### A `$name` is not resolved inside a generator expression

A generator expression or a comprehension is a scope of its own, and `Evaluate`
does not replace `$name` inside one: `Robot Framework variable '$label' is
used in a scope where it cannot be seen`. Outside of a comprehension `$name`
works as usual, also for a variable that was set inside the body of a `FOR` or
a `WHILE` loop. So a comprehension is written with the braced `${name}` form,
or it is avoided:

```robotframework
${line}=    Evaluate    next((l for l in $lines if l.split()[0] == '${label}'), '')    # works
${line}=    Evaluate    next((l for l in $lines if l.split()[0] == $label), '')    # fails
${ok}=    Evaluate    $ok_1 and $ok_2 and $ok_3    # works, no comprehension
${ok}=    Evaluate    all(x for x in $flags)    # fails
```

Measured on CF-015 and CF-056 (2026-12-07): the read-back of the restore of
CF-015 compared the label of the loop with `$label` and failed; CF-056 polled
`all($stages[s].get('last-stage-status') for s in [...])` and
`all(('Cached DS telemetry stage:%s' % s) in $syslog for s in [...])` and both
failed with the same message. The braced form is replaced with the text of the
value, so a string needs its quotes (`float('${original}')`) and an item of a
variable cannot be read with `${var}[key]` (Robot reads that as its own item
access).

### An empty list default is not `@EMPTY`

`[Arguments]    ${items}=@EMPTY` hands the keyword a value that a
`FOR    ${item}    IN    @{items}` loop refuses (`Value of variable
'@{items}' is not list or list-like`). The default of a scalar argument has
to be `${EMPTY}` and the keyword has to normalize the value before the loop:

```robotframework
[Arguments]    ${items}=${EMPTY}
${items}=    Evaluate    $items if isinstance($items, list) else []    modules=builtins
FOR    ${item}    IN    @{items}
```

Measured on CF-036 (2026-12-02): `IT COMMON - Gnmi Set And Return` grew an
optional `${deletes}` argument with an `@EMPTY` default, and every call that
did not pass `deletes` failed in the loop, whether or not the SET itself was
fine.

### A variable is not a list just because it has commas

`VAR    ${x}    a, b, c` makes the **string** `a, b, c`, and
`VAR    ${x}    a    b    c` makes the string `a b c`. A list needs the `@`
sigil:

```robotframework
    VAR    @{names}    stage-1    stage-2    stage-3
    VAR    &{config}    key=value    other=thing
```

The `*** Variables ***` table does not know the `VAR` syntax at all, so there
the sigil of the name carries the kind of the variable:

```robotframework
*** Variables ***
@{names}    stage-1    stage-2    stage-3
&{config}    key=value    other=thing
```

### A list in a FOR loop is taken apart by `@`, not `${}`

`FOR    ${item}    IN    ${items}` runs **once**, with the whole list as the
item. The loop takes the list apart only when it is named with `@`:

```robotframework
FOR    ${stage}    IN    @{stage_values}    # iterates the items
FOR    ${stage}    IN    ${stage_values}    # one run, ${stage} is the whole list
```

Measured on CF-052: the four list-valued containers
(`ds-monitor-stage-status`, `segments`, `ec-convergence`, `ec-measurement`)
all failed on the first iteration until their `IN ${list}` became
`IN @{list}`.

### A bare variable is never the value of an assignment

`${x}=    ${y}` is **not** an assignment in Robot Framework 7.4.2, not even
when `${y}` is an ordinary variable. Robot Framework reads the cell as a call
of a keyword without a name and answers `Keyword name cannot be empty.`,
which is a long way from the real cause. The same goes for `${NONE}` and
`${EMPTY}`, the two built-ins that are easy to hit by accident.

```robotframework
    ${value}=    ${other}                     # wrong
    ${value}=    Set Variable    ${other}     # right
    ${value}=    ${NONE}                      # wrong
    VAR    ${value}    ${NONE}                 # right
```

The value of an assignment has to be a literal, a list, a dictionary, or the
result of a keyword call. A variable that holds nothing is written with `VAR`,
or it is not written at all.

A value that comes out of a loop survives the loop in 7.4.2, so a keyword can
keep the last answer it saw and put it into its failure message.

## The cases that need the bench

A suite that reboots the DUT, changes the firmware, wipes the configuration or
takes the management connection away carries the `BENCH` tag, so that a run on
a shared bench can leave it out:

```bash
.venv/bin/robotcode robot -e BENCH IT
```

`IT/README.md` lists the eighteen suites that carry it and says why.

## Talking to the DUT

| Session | Keyword | What runs there |
| --- | --- | --- |
| linux shell | `IT COMMON - Run Linux Command And Return` | `sc_cli`, `sc_rfboard_cli`, `sc_amphal_cli`, `sc_msc_cli` |
| clish | `IT COMMON - Run Clish Command And Return` | the clish command tree |
| exec channel | `IT COMMON - Run Exec Command And Return` | `gnmic` and `grpcurl` against the DUT's own loopback servers |

The gNMI and gRPC servers listen on the DUT's loopback, and `gnmic` / `grpcurl`
run on the DUT as well, so the target address is always `127.0.0.1`.

Three things about the exec channel are worth knowing, because a suite that
writes a gNMI call by hand has to follow them:

- **A long command does not fit.** The login shell of the DUT is clish, and it
  hands a non interactive command over to `sh` with a fixed buffer: 225
  characters still work, 226 are cut. `IT COMMON - Run Dut Exec Command And
  Return` sends a command that is too long over the ROOT session instead, so a
  suite does not have to care.
- **A refused request says so on stderr, and the exit status is 0.** The
  keyword merges the two streams, so the error text of a negative case is
  visible to the assertion.
- **A command with double quotes of its own does not fit either.** clish wraps
  the command in `sh -c "..."`, so the quotes of a JSON payload end the
  wrapper and the shell hands a broken JSON to the program. The gRPC calls
  carry a JSON payload, so they go over the ROOT session
  (`IT COMMON - Run Linux Command And Return Marked`), which is a real bash.

### A reset is asynchronous: "the DUT is there" does not mean "the DUT rebooted"

The `reset` of the clish answers with the gNMI update of the reset control and
the unit goes down a moment later. A wait that asks the DUT whether it is
there is therefore answered while the unit is still up and on its way down.

So a case that reboots the DUT does not check the reboot by asking the DUT
whether it answers. It reads the **age of the system** before the reset and
waits until it can be read again and it is **smaller**:

```
${before}=    IT COMMON - Get Dut Uptime Seconds
Run Keyword And Ignore Error    IT COMMON - Run Clish Command And Return    reset
${after}=    IT COMMON - Wait For Dut To Have Rebooted    ${before}    timeout=1200
IT COMMON - Wait For Dut To Come Back    timeout=900
```

The second wait is still needed: it proves that the AMP services are up again
and not only that the SSH service answers.

### The management path of the DUT is the eCM, and a session that is open proves nothing

The DUT is reached through the interface of the eCM (the cable modem), so the
management path of the DUT **is** the eCM. When the eCM ranges again — a PAB
FreeRun round, a reboot, a calibration reset — the management path goes down
and the SSH sessions go with it.

The sessions do not notice it right away. The transport of a session the DUT
dropped stays open while nothing comes back, so:

- a command that follows is written into a channel that nobody reads and it
  runs into its timeout;
- the **next** command reads the leftovers of the one before it, so the
  answers of the suite are shifted by one command;
- and every command after that times out as well, so one command the DUT did
  not answer takes the whole rest of the test item with it.

Two rules follow, and both are in the common keywords now:

- **After a command that changes the state of the DUT** (a FreeRun, a
  calibration reset, a write on the RF board) wait for the DUT to answer
  again before the next command: `IT COMMON - Wait For Dut Management Path To
  Come Back`. It rebuilds the three sessions and then **asks the DUT
  something**, because a session that is open proves nothing — the DUT takes
  the connection a moment before it goes down, and the reset of the clish is
  asynchronous for the same reason.
- **A command that times out rebuilds the session** (the library does it), so
  the next command starts with a clean buffer and does not read the leftovers
  of the one before it. The command itself is not sent again: it has already
  failed, and a command that changes the state of the DUT must not run twice.
  A command that only reads may be sent again, and the ones that restore a
  value after a write are sent with `Run Keyword And Ignore Error`, because
  the read back after them is the proof that the write went through.

The DUT also stops taking connections for **about 100 seconds** when the AMP
updates the coefficients of the line equalizer ("Update gradually the DS
north line EQ coefficients table" in its journal). The connect therefore waits
for the DUT instead of giving up after the timeout of the setting.

### `resp_timeout` is an idle timeout, and a rebuilt session is on the top level of clish

The timeout of the SSH keywords bounds **the wait for the next chunk** of the
answer, not the command as a whole: the library sets the timeout of the channel
and reads until a prompt ends the buffer, so an answer that trickles in never
trips it. `show calibration-status` prints its four lines about 1.1 s apart and
needs 6 s in total, and it comes back even with `resp_timeout=2`; a DUT that
goes silent, as the bench unit did on 2026-12-07 for about 30 s after a
calibration pass, trips the 15 s of the default.

So a timeout says "the DUT went silent", not "the DUT is slow". Two things
follow:

- A command that only reads may be sent again, and the command that follows a
  long operation is worth a retry: the DUT does not always answer the first
  command after a calibration pass. A command that changes the state of the DUT
  is still never retried.
- The session that the library rebuilds after a timeout lands on the **top
  level** of clish (`FDX-AMP>$`), not inside the view it was in. A retry of a
  view command therefore has to enter the view again first, and that is what
  `IT COMMON - Clish View Command With Retry` does:

```
${cal_status}=    IT COMMON - Clish View Command With Retry    configure calibration    calibration    show calibration-status
```

  It sends the command once, and when it does not come back it repeats
  `IT COMMON - Clish Enter View And Run` (enter the view, run the command) with
  `Wait Until Keyword Succeeds`, three times ten seconds apart by default. On
  the top level the same command is answered with the top level prompt, which
  the read of the view does not accept, so the retry enters the view first.
  For a command on the linux shell a plain
  `Wait Until Keyword Succeeds    3x    10 s    IT COMMON - Run Linux Command
  And Return    <read>` is enough: a rebuilt root session is a root session.

## Where the logs go

The raw traffic of every command is written into a log file of its own, one
file per test case:

```
${RESULT_ROOT_PATH}/<suite>/<case>-<n>_<what>.log
```

`${RESULT_ROOT_PATH}` is `result/${VERSION}` (`variables/env_variables.robot`),
and `${VERSION}` can be set on the command line. The name of the file comes
from `${sc_log}`, which every test case declares with `scope=TEST`, so the
common keywords write into the log of the case that is running.

The logs are **appended**, so two runs of the same suite end up in the same
file. A run that has to be kept therefore gets a folder of its own, and the
same name for the version and for the output directory keeps everything of
that run together:

```bash
.venv/bin/robotcode robot --variable VERSION:run_20261119_1059 -d result/run_20261119_1059 IT
```

```
result/run_20261119_1059/
  output.xml  log.html  report.html      <- the report of that run
  PAB-002/PAB-002-1_gnmi.log              <- the commands of that one case
```

For ASC suites, `log.html` also contains a one-line test name and final-status
summary. The test documentation remains available in the test entry, and the
per-test `.log` files remain the unmodified raw command transcripts for
troubleshooting.

## Suite setup and teardown

The pattern is the one of `IT/PAB/PAB-001/#PAB-001.robot`: a `Suite Setup`
that opens the three sessions, and a `Suite Teardown` that closes them. The
suite variables carry the case name, and `Suite Initialization` / `Suite
Teardown` are the keyword names the project already uses.

## What the suites must not do

- No raw `ssh`. The DUT is reached through the `SSH_IT*` / `GNMI_IT` libraries.
- No `sleep` where a wait on a state change works: a wait has a timeout and a
  message that says what was being waited for.
- No test that depends on the order of another test item. Each suite sets up
  the state it needs and, where it changes the DUT, puts back what it changed.

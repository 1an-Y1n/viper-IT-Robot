*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The downstream spectrum capture before and after a firmware upgrade
Documentation    CUST_FACING | DS Output Spectrum Before and After FW Upgrade
...              Capture the downstream spectrum with the WBFFT capture of the template before and after a firmware upgrade and compare the two captures (User Guide 9.5). The firmware upgrade is a step of the bench procedure, so the suite is run once before the upgrade and once after it: the first run takes the capture of the reference firmware and writes the firmware version next to it, the second run takes the capture of the firmware in place and compares the two captures. The gNMI tree of this image carries no wbfft data at all (GET /wbfft-capture answers NotFound and the feature wbfft-capture-v1 is only advertised in the capabilities), so the capture is taken with the CLI of the template, which writes a dump file. The four metrics of the template (total power, noise floor, linear tilt, flatness) and the deviation between the two captures are computed by the bench script from the two dump files: the format of the dump is not documented in the User Guide, so the suite does not parse it.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${local_dir}    ${EXECDIR}/wbfft_captures
${capture_before}    /mnt/nonvol_active/wbfft_capture_before_fw_upgrade.txt
${capture_after}    /mnt/nonvol_active/wbfft_capture_after_fw_upgrade.txt
${version_before}    /mnt/nonvol_active/wbfft_capture_before_fw_upgrade.version
${version_after}    /mnt/nonvol_active/wbfft_capture_after_fw_upgrade.version
${threshold_total_power_db}    1.0
${threshold_noise_floor_db}    2.0
${threshold_slope_db_per_mhz}    0.02
${threshold_flatness_db}    3.0
*** Test Cases ***
[CF-023-1]Capture the downstream spectrum of the reference firmware
    [Documentation]
    ...              Step 1. Read the firmware version that is in place
    ...              Step 2. Run the WBFFT capture of the template and write it to the file of the template
    ...              Step 3. Check that the file holds a spectrum and not an error
    ...              Step 4. Write the firmware version next to the capture
    ...              Step 5. Read the firmware version that is in place
    ...              Step 6. Check that the firmware in place is not the reference firmware any more
    ...              Step 7. Run the WBFFT capture of the template and write it to the file of the template
    ...              Step 8. Check that the file holds a spectrum and not an error
    ...              Step 9. Write the firmware version next to the capture
    ...              Step 10. Read the firmware version of both captures
    ...              Step 11. The two captures have to come from two different firmware versions
    ...              Step 12. The two captures have to hold the same number of bins, so that they can be compared
    ...              Step 13. Report the two versions, the number of bins and the deviation limits of the template
    [Tags]    CLI    FILE    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_capture_before.log    scope=TEST
    VAR    ${capture_file}    ${capture_before}
    VAR    ${stamp_file}    ${version_before}

    # Step 1. Read the firmware version that is in place
    ${version_text}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt
    ${label}=    IT COMMON - Get Text After Label    ${version_text}    IMAGE_NAME
    Log    The firmware in place is ${label}

    # Step 2. Run the WBFFT capture of the template and write it to the file of the template
    ${stamp_local}=    Evaluate    os.path.join($local_dir, $version_before.rsplit('/', 1)[1])    modules=os
    ${stamp}=    IT COMMON - Read Local File Or Return None    ${stamp_local}
    IF    $stamp != 'NONE' and $stamp != $label
        Skip    The reference capture is already there and was taken with ${stamp}. It must not be overwritten: the firmware change happens between the two runs of this suite.
    END
    ${capture}=    IT COMMON - Run Linux Command And Return    sc_cli wbfft_capture 0 1218000000 32768 1647000000 FreqDomainPower None Time 6 200 Dp0 false 0 1 1000 > ${capture_file}    timeout=300
    Log    ${capture}

    # Step 3. Check that the file holds a spectrum and not an error
    ${listing}=    IT COMMON - Run Linux Command And Return    ls -l ${capture_file}
    IF    'No such file' in $listing
        Fail    The WBFFT capture did not write ${capture_file}. The answer of the capture command was: ${capture}
    END
    ${size}=    IT COMMON - Wait For File On Dut    ${capture_file}    timeout=60
    ${lines}=    IT COMMON - Run Linux Command And Return    wc -l < ${capture_file}
    ${count}=    Evaluate    int($lines.split()[0])    modules=builtins
    ${spectrum}=    Evaluate    int($size) > 0 and $count > 1000    modules=builtins
    IF    not $spectrum
        Fail    The WBFFT capture did not produce a spectrum: ${capture_file} holds ${count} lines and ${size} bytes. The answer of the capture command was: ${capture}
    END

    # Step 4. Write the firmware version next to the capture
    ${written}=    IT COMMON - Run Linux Command And Return    echo ${label} > ${stamp_file}
    Log    The capture of ${label} is in ${capture_file}, it holds ${count} lines
    ${b64}=    IT COMMON - Run Linux Command And Return    cat ${capture_file} | base64
    ${local_capture}=    Evaluate    os.path.join($local_dir, $capture_file.rsplit('/', 1)[1])    modules=os
    ${local_stamp}=    Evaluate    os.path.join($local_dir, $stamp_file.rsplit('/', 1)[1])    modules=os
    ${content}=    Evaluate    base64.b64decode($b64)    modules=base64
    Create File    ${local_capture}    ${content}
    Create File    ${local_stamp}    ${label}
    Log    The capture is pulled to ${local_capture}

    # Step 5. Read the firmware version that is in place
    ${version_text}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt
    ${label}=    IT COMMON - Get Text After Label    ${version_text}    IMAGE_NAME
    Log    The firmware in place is ${label}
    ${stamp_local}=    Evaluate    os.path.join($local_dir, $version_before.rsplit('/', 1)[1])    modules=os
    ${stamp}=    IT COMMON - Read Local File Or Return None    ${stamp_local}

    # Step 6. Check that the firmware in place is not the reference firmware any more
    IF    $stamp == 'NONE'
        Skip    The reference capture is not there yet: run this suite once before the firmware change, so that the capture of the reference firmware exists.
    END
    IF    $stamp == $label
        Skip    The firmware in place is still ${label}: the firmware upgrade is a step of the bench procedure, it has to be done between the two runs of this suite.
    END

    # Step 7. Run the WBFFT capture of the template and write it to the file of the template
    ${capture}=    IT COMMON - Run Linux Command And Return    sc_cli wbfft_capture 0 1218000000 32768 1647000000 FreqDomainPower None Time 6 200 Dp0 false 0 1 1000 > ${capture_file}    timeout=300
    Log    ${capture}

    # Step 8. Check that the file holds a spectrum and not an error
    ${listing}=    IT COMMON - Run Linux Command And Return    ls -l ${capture_file}
    IF    'No such file' in $listing
        Fail    The WBFFT capture did not write ${capture_file}. The answer of the capture command was: ${capture}
    END
    ${size}=    IT COMMON - Wait For File On Dut    ${capture_file}    timeout=60
    ${lines}=    IT COMMON - Run Linux Command And Return    wc -l < ${capture_file}
    ${count}=    Evaluate    int($lines.split()[0])    modules=builtins
    ${spectrum}=    Evaluate    int($size) > 0 and $count > 1000    modules=builtins
    IF    not $spectrum
        Fail    The WBFFT capture did not produce a spectrum: ${capture_file} holds ${count} lines and ${size} bytes. The answer of the capture command was: ${capture}
    END

    # Step 9. Write the firmware version next to the capture
    ${written}=    IT COMMON - Run Linux Command And Return    echo ${label} > ${stamp_file}
    Log    The capture of ${label} is in ${capture_file}, it holds ${count} lines
    ${b64}=    IT COMMON - Run Linux Command And Return    cat ${capture_file} | base64
    ${local_capture}=    Evaluate    os.path.join($local_dir, $capture_file.rsplit('/', 1)[1])    modules=os
    ${local_stamp}=    Evaluate    os.path.join($local_dir, $stamp_file.rsplit('/', 1)[1])    modules=os
    ${content}=    Evaluate    base64.b64decode($b64)    modules=base64
    Create File    ${local_capture}    ${content}
    Create File    ${local_stamp}    ${label}
    Log    The capture is pulled to ${local_capture}

    # Step 10. Read the firmware version of both captures
    ${stamp_a_local}=    Evaluate    os.path.join($local_dir, $version_before.rsplit('/', 1)[1])    modules=os
    ${stamp_a}=    IT COMMON - Read Local File Or Return None    ${stamp_a_local}
    ${stamp_b_local}=    Evaluate    os.path.join($local_dir, $version_after.rsplit('/', 1)[1])    modules=os
    ${stamp_b}=    IT COMMON - Read Local File Or Return None    ${stamp_b_local}
    IF    $stamp_b == 'NONE'
        Skip    The capture of the firmware in place is not there yet: run this suite once more after the firmware change.
    END

    # Step 11. The two captures have to come from two different firmware versions
    ${different}=    Evaluate    $stamp_a != $stamp_b    modules=builtins
    IF    not $different
        Fail    The two captures come from the same firmware (${stamp_a}): the firmware upgrade was not done between the two runs of this suite.
    END

    # Step 12. The two captures have to hold the same number of bins, so that they can be compared
    ${capture_a_local}=    Evaluate    os.path.join($local_dir, $capture_before.rsplit('/', 1)[1])    modules=os
    ${capture_b_local}=    Evaluate    os.path.join($local_dir, $capture_after.rsplit('/', 1)[1])    modules=os
    ${listing_a}=    IT COMMON - Read Local File Or Return None    ${capture_a_local}
    IF    $listing_a == 'NONE'
        Fail    The reference capture is not there: ${capture_a_local}
    END
    ${listing_b}=    IT COMMON - Read Local File Or Return None    ${capture_b_local}
    IF    $listing_b == 'NONE'
        Fail    The capture of the firmware in place is not there: ${capture_b_local}
    END
    ${bins_a}=    Evaluate    len($listing_a.splitlines())    modules=builtins
    ${bins_b}=    Evaluate    len($listing_b.splitlines())    modules=builtins
    Should Be Equal As Integers    ${bins_b}    ${bins_a}    msg=The two captures do not hold the same number of bins, so they cannot be compared.

    # Step 13. Report the two versions, the number of bins and the deviation limits of the template
    Log    FW_A: ${stamp_a}
    Log    FW_B: ${stamp_b}
    Log    The two captures hold ${bins_a} bins each
    Log    The deviation limits of the template: total power ${threshold_total_power_db} dB, noise floor ${threshold_noise_floor_db} dB, slope ${threshold_slope_db_per_mhz} dB/MHz, flatness ${threshold_flatness_db} dB
    Log    The four metrics of the template and their deviation are computed by the bench script from the two dump files: ${capture_before} and ${capture_after}
*** Keywords ***
Suite Initialization
    log to console  \n\t=== Suite Initialization START ===
    AutomationFlow.automation initial
    SSH_IT_ROOT.Connect    ssh_setting=${SSH_DUT_IT}    level=ROOT    main_log_name=${case_name}-ssh_root.log
    SSH_IT.Connect    ssh_setting=${SSH_DUT_IT}    level=FDX    main_log_name=${case_name}-ssh_fdx.log
    GNMI_IT.Connect    ssh_setting=${SSH_DUT_IT}    gnmi_setting=${GNMI_DUT_IT}    main_log_name=${case_name}-gnmi.log
    log to console  \n\t=== Suite Initialization STOP ===

Suite Teardown
    log to console  \n\t=== Suite Teardown START ===
    # the suite has nothing to clean up
    # SSH Close can only put in Suite Teardown
    SSH_IT.Close
    SSH_IT_ROOT.Close
    GNMI_IT.Close
    log to console  \n\t=== Suite Teardown STOP ===

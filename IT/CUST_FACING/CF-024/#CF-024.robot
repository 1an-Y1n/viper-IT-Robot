*** Settings ***
# @author: Ian Yin
# @updated: 2026-11-18
# @comment: The downstream spectrum capture after a firmware downgrade
Documentation    CUST_FACING | DS Output Spectrum Before and After FW Upgrade
...              Capture the downstream spectrum with the WBFFT capture of the template after a firmware downgrade and compare it with the capture of the reference firmware (User Guide 9.5, 11). The downgrade is a step of the bench procedure, so the suite is run once after it. The gNMI tree of this image carries no wbfft data at all (GET /wbfft-capture answers NotFound and the feature wbfft-capture-v1 is only advertised in the capabilities), so the capture is taken with the CLI of the template, which writes a dump file. The four metrics of the template (total power, noise floor, linear tilt, flatness) and the deviation between the two captures are computed by the bench script from the two dump files: the format of the dump is not documented in the User Guide, so the suite does not parse it.
Resource    ../__init_resource.robot
# Global Variables
Suite Setup    Suite Initialization
Suite Teardown   Suite Teardown

*** Variables ***
${case_name}    ${SUITE NAME.rsplit('#')[-1]}
${local_dir}    ${EXECDIR}/wbfft_captures
${capture_before}    /mnt/nonvol_active/wbfft_capture_before_fw_upgrade.txt
${capture_after}    /mnt/nonvol_active/wbfft_capture_after_fw_downgrade.txt
${version_before}    /mnt/nonvol_active/wbfft_capture_before_fw_upgrade.version
${version_after}    /mnt/nonvol_active/wbfft_capture_after_fw_downgrade.version
${version_upgrade}    /mnt/nonvol_active/wbfft_capture_after_fw_upgrade.version
${threshold_total_power_db}    1.0
${threshold_noise_floor_db}    2.0
${threshold_slope_db_per_mhz}    0.02
${threshold_flatness_db}    3.0
*** Test Cases ***
[CF-024-1]Check the pre-check of the downgrade
    [Documentation]
    ...              Step 1. The DS Tracker application has to be deleted before the firmware goes back to a version before Viper_LE-CAMP-00.04.004MR2 (User Guide 11, known issue DZ300-1654)
    ...              Step 2. Read the firmware version that is in place
    ...              Step 3. Read the firmware version that is in place
    ...              Step 4. Check that the firmware in place is the reference firmware again
    ...              Step 5. Run the WBFFT capture of the template and write it to the file of the template
    ...              Step 6. Check that the file holds a spectrum and not an error
    ...              Step 7. Write the firmware version next to the capture
    ...              Step 8. Read the firmware version of both captures
    ...              Step 9. Both captures have to come from the reference firmware
    ...              Step 10. The two captures have to hold the same number of bins, so that they can be compared
    ...              Step 11. Report the two versions, the number of bins and the deviation limits of the template
    [Tags]    CLI    FILE    WRITE    BENCH
    VAR    ${sc_log}    ${case_name}-1_precheck.log    scope=TEST
    VAR    ${capture_file}    ${capture_after}
    VAR    ${stamp_file}    ${version_after}

    # Step 1. The DS Tracker application has to be deleted before the firmware goes back to a version before Viper_LE-CAMP-00.04.004MR2 (User Guide 11, known issue DZ300-1654)
    ${app}=    IT COMMON - Run Linux Command And Return    test -d /images/ds-tracker/app && echo PRESENT || echo ABSENT
    Log    The DS Tracker application is ${app}
    IF    $app == 'PRESENT'
        Skip    The DS Tracker application is still on the DUT. It has to be deleted before the downgrade (User Guide 11): rm -rf /images/ds-tracker/app/ and sync.
    END

    # Step 2. Read the firmware version that is in place
    ${version_text}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt
    ${label}=    IT COMMON - Get Text After Label    ${version_text}    IMAGE_NAME
    Log    The firmware in place is ${label}

    # Step 3. Read the firmware version that is in place
    ${version_text}=    IT COMMON - Run Linux Command And Return    cat /sc_versions.txt
    ${label}=    IT COMMON - Get Text After Label    ${version_text}    IMAGE_NAME
    Log    The firmware in place is ${label}

    # Step 4. Check that the firmware in place is the reference firmware again
    ${stamp_reference_local}=    Evaluate    os.path.join($local_dir, $version_before.rsplit('/', 1)[1])    modules=os
    ${stamp_reference}=    IT COMMON - Read Local File Or Return None    ${stamp_reference_local}
    IF    $stamp_reference == 'NONE'
        Skip    The capture of the reference firmware is not there yet: CF-023 has to run before the downgrade, so that the capture of the reference firmware exists.
    END
    ${stamp_upgrade_local}=    Evaluate    os.path.join($local_dir, $version_upgrade.rsplit('/', 1)[1])    modules=os
    ${stamp_upgrade}=    IT COMMON - Read Local File Or Return None    ${stamp_upgrade_local}
    IF    $stamp_upgrade == 'NONE'
        Skip    The capture of the upgraded firmware is not there yet: CF-023 has to run before the downgrade, so that the suite can tell that the unit was upgraded.
    END
    IF    $stamp_upgrade == $label
        Skip    The firmware in place is ${label}, the same version as the capture of the upgraded firmware: the downgrade was not done yet.
    END
    IF    $label != $stamp_reference
        Skip    The firmware in place is ${label} and not the reference firmware ${stamp_reference}: the downgrade has to bring the unit back to the reference firmware.
    END

    # Step 5. Run the WBFFT capture of the template and write it to the file of the template
    ${capture}=    IT COMMON - Run Linux Command And Return    sc_cli wbfft_capture 0 1218000000 32768 1647000000 FreqDomainPower None Time 6 200 Dp0 false 0 1 1000 > ${capture_file}    timeout=300
    Log    ${capture}

    # Step 6. Check that the file holds a spectrum and not an error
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

    # Step 7. Write the firmware version next to the capture
    ${written}=    IT COMMON - Run Linux Command And Return    echo ${label} > ${stamp_file}
    Log    The capture of ${label} is in ${capture_file}, it holds ${count} lines
    ${b64}=    IT COMMON - Run Linux Command And Return    cat ${capture_file} | base64
    ${local_capture}=    Evaluate    os.path.join($local_dir, $capture_file.rsplit('/', 1)[1])    modules=os
    ${local_stamp}=    Evaluate    os.path.join($local_dir, $stamp_file.rsplit('/', 1)[1])    modules=os
    ${content}=    Evaluate    base64.b64decode($b64)    modules=base64
    Create File    ${local_capture}    ${content}
    Create File    ${local_stamp}    ${label}
    Log    The capture is pulled to ${local_capture}

    # Step 8. Read the firmware version of both captures
    ${stamp_a_local}=    Evaluate    os.path.join($local_dir, $version_before.rsplit('/', 1)[1])    modules=os
    ${stamp_a}=    IT COMMON - Read Local File Or Return None    ${stamp_a_local}
    ${stamp_b_local}=    Evaluate    os.path.join($local_dir, $version_after.rsplit('/', 1)[1])    modules=os
    ${stamp_b}=    IT COMMON - Read Local File Or Return None    ${stamp_b_local}
    IF    $stamp_b == 'NONE'
        Skip    The capture of the downgraded firmware is not there yet: run this suite once more after the downgrade.
    END

    # Step 9. Both captures have to come from the reference firmware
    ${same}=    Evaluate    $stamp_a == $stamp_b    modules=builtins
    IF    not $same
        Fail    The capture of the downgraded firmware is of ${stamp_b} and not of the reference firmware ${stamp_a}.
    END

    # Step 10. The two captures have to hold the same number of bins, so that they can be compared
    ${capture_a_local}=    Evaluate    os.path.join($local_dir, $capture_before.rsplit('/', 1)[1])    modules=os
    ${capture_b_local}=    Evaluate    os.path.join($local_dir, $capture_after.rsplit('/', 1)[1])    modules=os
    ${listing_a}=    IT COMMON - Read Local File Or Return None    ${capture_a_local}
    IF    $listing_a == 'NONE'
        Fail    The capture of the reference firmware is not there: ${capture_a_local}
    END
    ${listing_b}=    IT COMMON - Read Local File Or Return None    ${capture_b_local}
    IF    $listing_b == 'NONE'
        Fail    The capture of the downgraded firmware is not there: ${capture_b_local}
    END
    ${bins_a}=    Evaluate    len($listing_a.splitlines())    modules=builtins
    ${bins_b}=    Evaluate    len($listing_b.splitlines())    modules=builtins
    Should Be Equal As Integers    ${bins_b}    ${bins_a}    msg=The two captures do not hold the same number of bins, so they cannot be compared.

    # Step 11. Report the two versions, the number of bins and the deviation limits of the template
    Log    FW_A: ${stamp_a} (the reference capture)
    Log    FW_B: ${stamp_b} (the capture after the downgrade)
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

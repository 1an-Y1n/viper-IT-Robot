*** Keywords ***
IT ASC EXTERNAL - Set North Port Input Delta
    [Documentation]    Set the north port input level relative to the calibration baseline, in dB.
    ...    Use external signal equipment, not RF board commands; save the original state for restoration.
    [Arguments]    ${delta_db}
    Fail    North port signal control API is not implemented; connect the bench adapter first.

IT ASC EXTERNAL - Restore North Port Signal
    [Documentation]    Restore the input signal state saved by the north port adjustment API.
    Fail    North port signal restoration API is not implemented; connect the bench adapter first.

IT ASC EXTERNAL - Induce NP Clipping
    [Documentation]    Save the original bench state and induce a growing NP AFE clip counter.
    Fail    NP clipping signal control API is not implemented; connect the bench adapter first.

IT ASC EXTERNAL - Induce NP Near Clipping
    [Documentation]    Save the original bench state and induce an NP near-clipping warning.
    Fail    NP near-clipping signal control API is not implemented; connect the bench adapter first.

IT ASC EXTERNAL - Deviate ECM TX Power
    [Documentation]    Make eCM TX power deviate from its target and save the original bench state.
    Fail    eCM TX power control API is not implemented; connect the bench adapter first.

IT ASC EXTERNAL - Restore ECM TX Power
    [Documentation]    Restore the bench state saved by the eCM TX power control API.
    Fail    eCM TX power restoration API is not implemented; connect the bench adapter first.

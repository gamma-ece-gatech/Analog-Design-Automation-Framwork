# SCOTAEquivalent On Miller OTA Family

This guide documents
[SC_miller_ota_equivalent_experiment.m](../../examples/experiments/SC_miller_ota_equivalent_experiment.m).

Use it when you want to answer a practical question:

Does `SCOTAEquivalent` preserve the behavior of the more complicated
Miller and nested-Miller OTA family models when those OTAs are reused in
the switched-capacitor event-driven shells?

## What The Script Tests

The script starts from the same four OTA families documented in
[miller-ota-family.md](miller-ota-family.md):

1. `GmClass -> integIVzClass`
2. `GmClass -> RCFBShuntShuntClass -> GmClass -> TheveninClass`
3. `GmClass -> RCFBShuntShuntClass -> GmClass -> integIVzClass`
4. `GmClass -> RCFBShuntShuntClass -> GmClass -> RCFBShuntShuntClass -> GmClass -> TheveninClass`

For each OTA family, the experiment builds two switched-capacitor OTA
specifications:

- an explicit `struct` carrying `tf_ota`
- an `SCOTAEquivalent` created with `SCOTAEquivalent.from_tf(...)`

It then compares those two specifications in three ways:

- AC magnitude and phase response of the OTA transfer function itself
- `SCFBSumClass` sample-and-hold event-mode outputs
- `SCMdacClass` MDAC event-mode outputs

## Why This Matters

`SCOTAEquivalent` originally entered the repository through
`IdealGmClass`-based sampled-data examples.

That was enough to validate the compact SC event flow on simple OTA
closures, but it did not say whether the same abstraction layer remained
lossless once the OTA came from a deeper Miller-family composition.

This experiment answers that narrower question directly.

It also now serves as a reminder of the current `SCOTAEquivalent`
interface split:

- `from_tf(...)` is for already-materialized transfer functions
- `from_script(...)` is for pre-build MATLAB scripts where the OTA model is
  created in script workspace and should be extracted by reference

## Assumptions

This flow assumes:

- MATLAB is available
- Simulink is available
- the Miller OTA family routing flow is already working locally
- you want behavioral equivalence checking, not transistor-level SC
  netlisting

## Outputs

The script writes artifacts under:

- [dump/sc_miller_ota_equivalent_experiment](../../dump/sc_miller_ota_equivalent_experiment)

Main outputs:

- `sc_miller_ota_equivalent_summary.csv`
- `sc_miller_ota_equivalent_summary.png`
- one frequency-response comparison CSV per OTA family
- one SHA output comparison CSV per OTA family
- one MDAC output comparison CSV per OTA family

## Script-Extraction Usage

When an OTA model is built inside a MATLAB script rather than returned as a
ready-made `tf`, `SCOTAEquivalent` can now extract it directly from that
script.

Examples:

```matlab
ota_eq = SCOTAEquivalent.from_script( ...
    fullfile(repo_root, "Amplifier_two_stage_sample_script.m"), ...
    'ExecutionMode', 'prefix_until_marker', ...
    'StopAtMarkers', "%% NETLIST GENERATION", ...
    'TfVariable', 'H', ...
    'Vocm', vcm);
```

```matlab
ota_eq = SCOTAEquivalent.from_script( ...
    fullfile(repo_root, "Amplifier_miller_ota_family_sample_script.m"), ...
    'ExecutionMode', 'full_script', ...
    'TfVariable', 'results(2).H', ...
    'Description', "Design 2 extracted from Miller OTA family script", ...
    'Vocm', vcm);
```

Use `prefix_until_marker` when the script is a straight-line build flow and
you want to stop before netlisting, remote execution, or other side
effects.

Use `full_script` when the script depends on local helper functions or when
the desired OTA model only exists after the whole script completes.

## Recommended Reading Order

If this is your first time in this part of the repository:

1. read [miller-ota-family.md](miller-ota-family.md)
2. read [../switched-capacitor-modeling.md](../switched-capacitor-modeling.md)
3. open [SC_miller_ota_equivalent_experiment.m](../../examples/experiments/SC_miller_ota_equivalent_experiment.m)
4. inspect [SCOTAEquivalent.m](../../analog_auto_functions/class_constructors/SCOTAEquivalent.m)
5. inspect [SCFBSumClass.m](../../analog_auto_functions/class_constructors/SCFBSumClass.m) and [SCMdacClass.m](../../analog_auto_functions/class_constructors/SCMdacClass.m)

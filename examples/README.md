# Examples

This folder collects repository examples that are useful to keep around
but do not need to live at the repository root.

## Layout

- `experiments/`:
  focused behavioral or architecture experiments, often paired with
  checked-in Simulink model artifacts
  current active examples here now also include the
  `SC_miller_ota_equivalent_experiment.m` check that compares explicit
  Miller-family OTA transfer functions against the `SCOTAEquivalent`
  wrapper in switched-capacitor event mode
- `testbenches/`:
  dated reference scripts and exploratory runs that are still useful, but
  are not primary entry points
- `sketches/`:
  Simulink sketch-first example models used by the importer workflow
- `switched-capacitor/`:
  switched-capacitor and quantizer sample scripts paired with their
  Simulink models

## Root vs. Examples

The repository root is intentionally reserved for the most active
user-facing entry scripts:

- `Amplifier_two_stage_sample_script.m`
- `Amplifier_miller_ota_family_sample_script.m`
- `Analog_filter_sample_script.m`
- `CTMOD1_sample_script.m`

Everything else in this folder is still available, but it is no longer
presented as a first-stop onboarding artifact.

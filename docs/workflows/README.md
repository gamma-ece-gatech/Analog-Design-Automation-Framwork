# Workflow Guides

This section documents how a designer moves through the framework in
practice.

Use these pages when you want to understand:

- how to choose and assemble soft cells
- where behavioral modeling ends and circuit creation begins
- what artifacts are expected at each major stage
- how circuit results return to the behavioral model

## Start Here

- [Framework Workflow](framework-workflow.md):
  the generic designer-centered workflow across preparation, behavioral
  modeling, circuit creation, and back-annotation
- [Sketch-First Mode](sketch-first-mode.md):
  optional Simulink-first entry path that imports a sketch into a MATLAB
  script scaffold
- [Two-Stage Amplifier Workflow](two-stage-amplifier.md):
  a worked example showing how the current two-stage OTA sample flow maps
  onto that workflow
- [Miller OTA Family Workflow](miller-ota-family.md):
  a behavioral comparison flow for two-stage and three-stage
  Miller-compensated OTA variants built from the current soft-cell library
- [SCOTAEquivalent On Miller OTA Family](sc-miller-ota-equivalent.md):
  a focused equivalence check that reuses the Miller OTA family as the
  OTA source for switched-capacitor SHA and MDAC event-mode shells
- [DT CIFF DSM Workflow](dt-ciff-dsm.md):
  a second-order discrete-time CIFF delta-sigma modulator flow using
  `SCMdacClass`, `SCFBSumClass`, and `IdealQuantizerClass`
- [DT DSM Modeling Pitfalls](dt-dsm-modeling-pitfalls.md):
  a debug checklist for DT-DSM timing, sign, state, loading, waveform, and
  FFT issues found during CIFF model bring-up
- [First-Order Error-Feedback NS-SAR Workflow](first-order-ns-sar.md):
  an 8-bit first-order error-feedback noise-shaping SAR ADC model using
  `SCSARDACClass`, `SARLogicClass`, `SCLVShift1Class`, and `ClockedAvClass`
- [SAR And NS-SAR Modeling Pitfalls](ns-sar-modeling-pitfalls.md):
  a debug checklist for the timing, residue-feedback, LVShift, and FFT
  extraction issues found during SAR and NS-SAR model bring-up
- [../switched-capacitor-modeling.md](../switched-capacitor-modeling.md):
  the current switched-capacitor event-driven and sketch-first modeling direction

## How To Use This Section

If you are new to the repository:

1. read [architecture.md](../architecture.md) for the big-picture structure
2. read [soft-cells.md](../soft-cells.md) to see what blocks exist
3. read [framework-workflow.md](framework-workflow.md) to understand the stage-based process
4. if you care about sampled-data work, read [../switched-capacitor-modeling.md](../switched-capacitor-modeling.md)
5. read [two-stage-amplifier.md](two-stage-amplifier.md) for a concrete example
6. read [miller-ota-family.md](miller-ota-family.md) when you want the
   current architecture-comparison flow for Miller and nested-Miller OTA variants
7. read [sc-miller-ota-equivalent.md](sc-miller-ota-equivalent.md) when
   you want to verify that those OTA families collapse cleanly into the
   sampled-data `SCOTAEquivalent` abstraction
8. read [dt-ciff-dsm.md](dt-ciff-dsm.md) when you want a complete
   second-order DT-DSM example assembled from switched-capacitor shells
9. read [dt-dsm-modeling-pitfalls.md](dt-dsm-modeling-pitfalls.md) when
   the DTDSM waveform, signs, loading, or FFT behavior is surprising
10. read [first-order-ns-sar.md](first-order-ns-sar.md) when you want the
   active first-order error-feedback noise-shaping SAR example
11. read [ns-sar-modeling-pitfalls.md](ns-sar-modeling-pitfalls.md) when
    that example behaves unexpectedly and you need the known debug checks

## Scope

These workflow guides focus on:

- active flows
- stage boundaries and breakpoints
- expected inputs and outputs
- practical assumptions that affect usability

They should not try to duplicate the full soft-cell catalog or the full
architecture overview.

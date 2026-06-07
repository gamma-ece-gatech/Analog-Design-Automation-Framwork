# Soft-Cell One-Pagers

This folder contains one-page guides for the user-facing soft cells in the framework.
Use [../soft-cells.md](../soft-cells.md) as the high-level catalog, then use these pages when you want a more visual, example-driven explanation of a specific block.
For the math-first reference for how the library's behavioral transfer
functions are defined,
see [../soft-cell-transfer-functions.md](../soft-cell-transfer-functions.md).

Most of the active one-pagers now include:

- constructor syntax
- the most important post-construction API functions
- short usage snippets for the helper methods users are most likely to call

## Sources And Probes

- [SineSource](SineSource.md)
- [PulseSource](PulseSource.md)
- [ImpulseSource](ImpulseSource.md)
- [ConstSource](ConstSource.md)
- [IVSink](IVSink.md)

## Gain And Integrator Cells

- [GmClass](GmClass.md)
- [IdealGmClass](IdealGmClass.md)
- [ActiveAvClass](ActiveAvClass.md)
- [ClockedAvClass](ClockedAvClass.md)
- [IdealAvClass](IdealAvClass.md)
- [PassiveAvClass](PassiveAvClass.md)
- [IdealintegIVClass](IdealintegIVClass.md)
- [integIVzClass](integIVzClass.md)
- [integIVoClass](integIVoClass.md)
- [integVVClass](integVVClass.md)
- [diffVVClass](diffVVClass.md)
- [RmClass](RmClass.md)
- [TheveninClass](TheveninClass.md)
- [NortonClass](NortonClass.md)

## Summing And Feedback Cells

- [CurrentSumClass](CurrentSumClass.md)
- [RCnetSumFBClass](RCnetSumFBClass.md)
- [RCFBShuntShuntClass](RCFBShuntShuntClass.md)
- [SCFBSumClass](SCFBSumClass.md)
- [SCMdacClass](SCMdacClass.md)
- [SCSARDACClass](SCSARDACClass.md)
- [RCFBVoltageGainShellClass](RCFBVoltageGainShellClass.md)
- [RCnetNSumClass](RCnetNSumClass.md)
- [MvClass](MvClass.md)

## Comparison And Data Conversion Cells

- [CompClass](CompClass.md)
- [ClkCompClass](ClkCompClass.md)
- [IdealQuantizerClass](IdealQuantizerClass.md)
- [RdacClass](RdacClass.md)
- [SARLogicClass](SARLogicClass.md)
- [SCSARAdcClass](SCSARAdcClass.md)

## Specialty Pass-Element Cells

- [SpClass](SpClass.md)
- [GpClass](GpClass.md)
- [RpvClass](RpvClass.md)
- [integCoClass](integCoClass.md)

## Hierarchy And Organization Cells

- [HierarchyCellClass](HierarchyCellClass.md)

## Switched-Capacitor Cells

- [ClockPhaseClass](ClockPhaseClass.md)
- [SampleCapClass](SampleCapClass.md)
- [TrackSourceLinkClass](TrackSourceLinkClass.md)
- [SwitchedCapLinkClass](SwitchedCapLinkClass.md)
- [SCLVShiftClass](SCLVShiftClass.md)
- [SCLVShift1Class](SCLVShift1Class.md)

## Suggested Reading Order

If you are new to the framework, start with these first:

1. [GmClass](GmClass.md)
2. [integIVzClass](integIVzClass.md)
3. [ActiveAvClass](ActiveAvClass.md)
4. [integVVClass](integVVClass.md)
5. [RCnetSumFBClass](RCnetSumFBClass.md)
6. [CurrentSumClass](CurrentSumClass.md)
7. [ClkCompClass](ClkCompClass.md)
8. [RdacClass](RdacClass.md)

If you are specifically exploring sampled-data behavior, read:

1. [ClockPhaseClass](ClockPhaseClass.md)
2. [SampleCapClass](SampleCapClass.md)
3. [TrackSourceLinkClass](TrackSourceLinkClass.md)
4. [SwitchedCapLinkClass](SwitchedCapLinkClass.md)
5. [SCLVShiftClass](SCLVShiftClass.md)
6. [SCLVShift1Class](SCLVShift1Class.md)
7. [SCFBSumClass](SCFBSumClass.md)
8. [SCMdacClass](SCMdacClass.md)
9. [SCSARDACClass](SCSARDACClass.md)
10. [SARLogicClass](SARLogicClass.md)
11. [SCSARAdcClass](SCSARAdcClass.md)

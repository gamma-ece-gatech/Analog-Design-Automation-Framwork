# Development Log

This page records the major changes made in the local git repository since
the repository was created.

Scope notes:

- this log is based on local git history through `2026-05-23`, plus
  important working-tree documentation and structure changes through
  `2026-06-01`
- it focuses on major project changes, not every intermediate commit
- merge commits are generally omitted unless they mark a visible milestone

## Timeline Summary

### 2026-06-10: Repository file-organization cleanup

The repository root and version-control hygiene were tightened so generated
artifacts no longer clutter navigation or `git status`.

Main themes:

- generated Simulink models now write to a git-ignored `models/` directory
  (see [models/README.md](../models/README.md)); every example script's
  `save_system(...)` target was redirected there instead of the repo root
- generated trees are git-ignored and untracked: `slprj/` build cache,
  `*.slxc`, `dump/` scratch outputs, and `models/` model files
- the eight committed `SC_*`/`DTDSM_*` reference models were moved from the
  repository root into [examples/switched-capacitor](../examples/switched-capacitor)
  so each model sits beside its generating script; doc links updated
- removed stray duplicates and a temporary `*_scotaextract_tmp_*.m` file
- the repository root is now limited to the four primary `.m` example
  scripts plus project/config files

### 2026-06-08: SC DAC dummy unit-cap index convention

The switched-capacitor DAC family now makes the trailing dummy unit-cap
position explicit in the physical capacitor order.

Main themes:

- `SCDacClass` defaults an omitted dummy capacitor to one LSB capacitor and
  exposes `get_physical_cap_array()`
- `SCSARDACClass` still keeps `bit_caps` code-controlled, while
  `get_physical_cap_array()` reports arrays such as `[8 4 2 1 1] * unit_cap`
- `SCMdacClass.binary_weighted_caps(...)` now returns the dummy-at-end
  physical order, and MDAC decode holds that trailing dummy slot at `VCM`
- code-only regressions cover SAR DAC, SAR ADC, and MDAC dummy-cap indexing

### 2026-06-07: First-order error-feedback NS-SAR workflow

The switched-capacitor SAR examples now include an 8-bit first-order
error-feedback noise-shaping SAR ADC workflow.

Main themes:

- 19-phase SAR frame with five sampling phases, eight conversion phases,
  and five reserved residue-sampling phases
- `SCLVShift1Class` inserted between the CDAC and comparator input for the
  residue-injection path
- `ClockedAvClass` added for eventful residue gain without direct
  feedthrough
- residue feedback uses `Cfly:CL = 15:1`, `Vcla = -16 * VB_final`, and
  `Vclb = 0`
- direct 1024-sample coherent FFT script added for output-code spectrum
  checks
- workflow documentation now records the timing boundaries that keep
  current-frame `VB` isolated while the next-frame residue is sampled

### 2026-06-07: Load-aware SC level-shift variant

The switched-capacitor level-shift family now includes `SCLVShift1Class`.

Main themes:

- `Cfly` stores the level-shift voltage during its own `phi1_fly` pulse
- `CL` samples `Vclb - Vcla` during its own `phi1_cl` pulse
- phi2 output is computed from capacitor-weighted charge sharing:
  `(Cfly*fly_delta + CL*cl_delta) / (Cfly + CL)`
- current status is behavioral-only and event-mode only

### 2026-06-06: Switched-capacitor level-shift primitive

The switched-capacitor behavioral library now has an initial
`SCLVShiftClass` contract for capacitor level shifting.

Main themes:

- phi1 stores `VB_set - VA_set`, or `VB_set - VA` when `VA_set` is omitted
- phi2 produces `VB = VA + stored_delta`
- intended uses are auto-zeroing, correlated double sampling,
  noise/offset cancellation, and charge-pump modeling
- current status is behavioral-only and event-mode only

### 2026-06-01: Project-root sample cleanup

The working tree now keeps the repository root focused on the four most
active top-level example scripts.

Main themes:

- moved switched-capacitor and ideal-quantizer sample artifacts into
  `examples/switched-capacitor/`
- updated onboarding and soft-cell docs to point to the new sample
  location
- reduced root-level clutter so active entry points are easier to spot

### 2025-05-13: Initial local repository

The local repository was created on `2025-05-13` with the initial
soft-cell framework:

- MATLAB class-based soft cells
- gm/ID sizing helpers
- netlist generation and OCEAN extraction helpers
- routing and assembly utilities

This is the baseline commit:

- `a340646` on `2025-05-13`: `Initial commit`

### 2025-06 to 2025-09: Early architecture expansion and refactoring

Between `2025-06-19` and `2025-09-08`, the framework expanded from the
initial base into a broader analog building-block library.

Main themes:

- introduction and rework of active and passive gain/integrator cells
- iterations on pass-element and mixer-related blocks
- refinement of gm/ID sizing scripts
- early restructuring of netlisting scripts into more specialized helpers

Representative commits:

- `8abd952` on `2025-06-19`: `May 2025`
- `f5ecad6` on `2025-08-21`: `LDO model update`
- `bbf45e9` on `2025-08-26`: `8/26 update`
- `08f419e` on `2025-08-29`: `8.28 update`
- `1e1deb4` on `2025-09-07`: `Last summer update`
- `31022f3` on `2025-09-08`: `9/8`

### 2025-11 to 2026-01: PDK and flow growth

Between `2025-11-04` and `2026-01-27`, the repository continued evolving
through periodic local updates.

Main themes:

- continued framework cleanup
- broader process support
- explicit `65nm` support added into the active codebase

Representative commits:

- `c7027a0` on `2025-11-04`: `October update`
- `a22a6ac` on `2026-01-01`: `12/31 commit`
- `af60fee` on `2026-01-02`: `1/1 update`
- `787157e` on `2026-01-27`: `65nm added`

### 2026-02 to 2026-04: Comparator and CT-DSM work

Between `2026-02-25` and `2026-04-16`, development shifted toward
comparator behavior, signal-flow corrections, and continuous-time
delta-sigma work.

Main themes:

- comparator AC-model fixes
- signal-flow changes for CT-DSM work
- `ClkCompClass`, `CompClass`, `RdacClass`, and related sizing/netlisting
  updates
- restructuring of current-summing and RC-summing cells

Representative commits:

- `a0f8305` on `2026-02-25`: `Before compclass to phase shift`
- `d5f3362` on `2026-03-01`: `Fixed CompClass AC model`
- `bc28020` on `2026-03-09`: `3/9`
- `c9df40c` on `2026-04-06`: `Modified CT-DSM signal flow`
- `c092ed8` on `2026-04-08`: `First version CT-MODs`
- `86e79e2` on `2026-04-14`: `4/14`
- `f55c9fd` on `2026-04-16`: `4/16`

### 2026-04-21 to 2026-05-03: Active top-level examples

Between `2026-04-21` and `2026-05-03`, the repository gained the main
worked examples that are now the clearest active entry points.

Main themes:

- continuous-time delta-sigma sample script
- two-stage amplifier sample script
- analog filter sample script
- cleanup and stabilization around those active flows

Representative commits:

- `eea92c4` on `2026-04-21`: `ct-mod1 sample`
- `559efd7` on `2026-04-22`: `amplifier sample`
- `cea8d25` on `2026-04-29`: `analog filter example update`
- `ed8154e` on `2026-05-03`: `5/3 update`

### 2026-05-07 to 2026-05-10: Documentation and onboarding push

Between `2026-05-07` and `2026-05-10`, the project gained a substantial
documentation layer aimed at usability and onboarding.

Main themes:

- architecture overview
- soft-cell catalog
- one-page soft-cell docs
- workflow guides

### 2026-05-12: Sketch-first flow and project naming

The framework gained an optional sketch-first path and a dedicated project
name: `GAMMA-Flow`.

Main themes:

- Simulink sketch import into MATLAB script scaffolds
- validated flat and hierarchical OTA sketch-first examples
- optional push-back sync from resolved script objects into the original sketch
- documentation updates positioning the project as `GAMMA-Flow`
- entry-point guidance
- repository README

Representative commits:

- `5344bd1` on `2026-05-07`: `docs: add beginner soft-cell catalog`
- `73252a4` on `2026-05-07`: `docs: add soft-cell one-pagers and sample links`
- `3d6040b` on `2026-05-09`: `Add workflow and entry-point documentation`
- `a429f10` on `2026-05-09`: `Add initial project documentation`
- `d7c09af` on `2026-05-10`: `Add repository README`

### 2026-05-10 to 2026-05-11: Hierarchy, SPICE export, and config layer

The most recent development phase focused on making the active flow more
structured and portable.

Main themes:

- hierarchical soft-cell container experiment
- Spectre-to-SPICE export helpers
- explicit project config layer for environment and default PDK selection

Representative commits:

- `f6ab31c` on `2026-05-10`: `Add hierarchical soft-cell container experiment`
- `710db9c` on `2026-05-11`: `Add SPICE netlist export helpers`
- `ce9ba21` on `2026-05-11`: `Add SPICE export to hierarchy experiment`
- `96d2ca3` on `2026-05-11`: `Add project config layer for PDK and environment setup`

### 2026-05-11: Sketch-first import mode

The next workflow-oriented step added an optional sketch-first entry path.

Main themes:

- Simulink sketch import helpers
- sketch-to-script scaffold generation
- explicit documentation that this mode augments, rather than replaces,
  the existing script-first flow

### 2026-05-14: Interstage loading convention clarified

The working tree now documents an explicit soft-cell modeling convention
for interstage loading:

- voltage-node loading effects should be modeled in the upstream block
- current-type loading effects should be modeled in the downstream block

This gives the routing and behavioral-model layers a clearer rule for
deciding where gain, attenuation, and current-splitting effects belong.

### 2026-05-18: RC feedback shell experiment added

The working tree now includes a dedicated behavioral reduction experiment
for RC feedback wrapped around a voltage-gain chain.

Main themes:

- detect `RCnetSumFBClass` plus downstream `AvClass` feedback motifs in a routed model
- collapse that loop into a new `RCFBVoltageGainShellClass`
- approximate the loop with a Miller-based RC input transfer function,
  chain DC gain, and a second pole at the detected chain GBW
- keep the shell input unloaded and the shell output idealized for now

### 2026-05-23: Miller OTA family sample flow and exported feedback impedance

The working tree now includes a broader OTA architecture sample flow and a
clearer impedance-export convention for closed-loop blocks.

Main themes:

- `get_export_Rout()` and `get_export_Cout()` support on soft cells
- `queries_upstream_output_impedance` routing flag for blocks such as
  `TheveninClass`, `NortonClass`, and `RCFBShuntShuntClass`
- annotation-only feedback metadata during `connect_route(...)`
- a new Miller OTA family sample script spanning:
  - two-stage `Gm -> integIVz`
  - two-stage explicit shunt-shunt RC feedback
  - three-stage `Gm -> shell -> Gm -> integIVz`
  - three-stage nested-shell `Gm` chain
- a detailed workflow guide for the new sample family

### 2026-05-23: Soft-cell transfer-function math audit

The working tree now documents how the soft-cell library actually defines
behavioral transfer functions across the active class families.

Main themes:
- per-cell transfer-function math added to the soft-cell one-pagers
- a shared transfer-function reference added for cross-library behavior

### 2026-05-24: Nested Miller loop-gain tracing behavior documented

The working tree now documents how the current loop-gain tracer behaves in
the active nested-Miller `3 GM + 2 RCFB` workflow.

Main themes:

- explicit note that the tracer can identify separate inner and outer loop
  closures when they terminate at different `SumFBClass` shells
- clarification that the inner-loop gain is traced locally around its own
  closure
- clarification that the outer-loop gain is traced with the inner loop
  still embedded in the forward path
- documentation positioning this as a practical design-oriented convention,
  not a formal multiloop return-ratio extraction

- explicit formulas for SISO gain and integrator cells, multi-arm RC and
  DAC cells, and delay-driven comparator models
- documented distinction between constructor-level transfer functions and
  the later load-dependent poles and zeros introduced during routing
- clearer docs for multi-input transfer-function families such as
  `CurrentSumClass` and `RdacClass`
- a dedicated transfer-function reference page linked from the catalog and
  architecture docs

### 2026-05-25: Initial switched-capacitor soft-cell experiment

The working tree now includes the first compact switched-capacitor
behavioral scaffolding aimed at sketch-first and event-driven modeling.

Main themes:

- `ClockPhaseClass` added as reusable clock-phase metadata for sampled-data cells
- `TrackHoldClass` extended to support:
  - condensed event-driven mode for end-of-track state updates
  - waveform mode for more explicit within-phase evolution
- back-to-back track/hold charge-sharing experiment added as a compact
  event-driven sample flow
- `SwitchedCapLinkClass` added as a first event-driven soft-cell boundary
  for phase-controlled charge redistribution between storage nodes
- `analog_soft_cells.slx` augmented with an initial compact `Switched Cap Link`
  block for sketch-first placement and future Simulink-based SC topology capture
- active note: the Simulink-facing link block is now instantiable and smoke-tested,
  but its standalone block-test plot export still needs cleanup

Later in the same experiment, the switched-capacitor structure was
refined toward a more composable option-2 primitive split:

- `SampleCapClass` added as the single storage-state owner for sampled
  capacitor voltage
- `TrackSourceLinkClass` added as a pure source-to-capacitor acquisition
  predictor for phase-end updates
- `SwitchedCapLinkClass` narrowed to a pure charge-sharing candidate
  predictor rather than a second state owner
- `analog_soft_cells.slx` refreshed with compact `Sample Cap`,
  `Track Source Link`, and updated `Switched Cap Link` blocks
- a complete two-cap sketch-first sample now exists that combines:
  - one source-track link
  - two sample-cap state cells
  - one switched-cap sharing link
  - external phase gates for `phi1` and `phi2`

### 2026-05-26: Switched-capacitor docs and one-pagers added

The working tree now includes the first documentation layer dedicated to
the sampled-data and switched-capacitor experiments.

Main themes:

- a dedicated `switched-capacitor-modeling.md` guide
- soft-cell one-pagers added for:
  - `ClockPhaseClass`
  - `TrackHoldClass`
  - `SampleCapClass`
  - `TrackSourceLinkClass`
  - `SwitchedCapLinkClass`
- the main soft-cell catalog now includes a sampled-data and
  switched-capacitor section
- entry-point and workflow index pages now link the switched-capacitor
  docs and sample scripts directly

Later in the same work, `TrackHoldClass` was retired from the active
switched-capacitor path:

- existing SC examples were migrated to the option-2 primitive split
- `TrackHoldClass` was left in place only as a deprecated compatibility shim
- active docs now point new users to:
  - `SampleCapClass`
  - `TrackSourceLinkClass`
  - `SwitchedCapLinkClass`

### 2026-05-29: First switched-capacitor feedback shell landed

The switched-capacitor work now includes a first event-driven feedback
shell for amplifier-style sampled-data stages.

Main themes:

- `SCFBSumClass` added as a compact sample-and-hold / SC integrator shell
- the class models:
  - `phi1` input sampling on `Cs`
  - `phi2` charge transfer into `Cf`
  - ideal OTA closure around a virtual node
- `Cf` reset in `phi1` is now an explicit mode switch:
  - reset enabled for sample-and-hold or residue-amplifier behavior
  - reset disabled for integrator-style accumulation
- `IdealGmClass` was relaxed so it can be created without a Simulink path,
  which lets it act as lightweight OTA metadata for higher-level SC shells
- `analog_soft_cells.slx` now includes a compact `SC FB Sum` block
- a new reference sample script was added:
  - `SC_sha_sample_script.m`

### 2026-05-30: OTA-aware SC amplifier and summing-shell modeling extended

The switched-capacitor amplifier work now includes a transfer-function-aware
OTA abstraction plus the first summing-amplifier extension of the feedback
shell.

Main themes:

- `SCOTAEquivalent` added as the first OTA abstraction layer for sampled-data
  shells
- the single-`IdealGmClass` path now exports:
  - OTA transfer function during `phi2`
  - finite DC gain
  - loop-oriented metadata for later settling and stability analysis
- `SCFBSumClass` now supports two settling modes:
  - `dominant_pole` for lightweight first-order evaluation
  - `tf` for transfer-function-based settling evaluation during `phi2`
- the charge-transfer shell now separates:
  - final `phi2` target from charge conservation plus finite `A0`
  - actual end-of-phase output from incomplete settling toward that target
- `SCFBSumClass` was extended from a single sampling capacitor into a
  multi-input shell:
  - `Cs` can now be a vector
  - `input_signs` defines signed capacitor-weighted summation
  - the shell can now behave like an SC summing amplifier
- `SCFBSumClass` now also records sampling topology explicitly:
  - `top_plate` keeps the original behavior
  - `bottom_plate` is now available as a first-class configuration
- new sample coverage now includes:
  - `SC_sha_sample_script.m` for SHA behavior with finite settling
  - `SC_sum_amp_sample_script.m` for multi-cap summing-amplifier behavior

### 2026-05-31: Bottom-plate SHA sign convention corrected and validated

The switched-capacitor feedback shell now distinguishes the sign of the
sampled-data gain between top-plate and bottom-plate SHA operation.

Main themes:

- `SCFBSumClass` now applies topology-dependent gain polarity:
  - `top_plate` remains inverting
  - `bottom_plate` is now noninverting
- the `SC FB Sum` Simulink soft cell was updated to match the MATLAB class
  sign convention
- `SC_sha_sample_script.m` now exercises `bottom_plate` mode directly and
  checks it against a top-plate reference with the expected sign inversion
- MATLAB validation confirmed:
  - bottom-plate SHA closed-loop gain is positive
  - top-plate SHA closed-loop gain is negative
  - the two references match as sign-inverted counterparts

### 2026-05-31: First MDAC residue-amplifier shell added

The switched-capacitor modeling path now includes a compact behavioral
MDAC shell for pipelined ADC residue-stage experiments.

Main themes:

- `SCMdacClass` added as an event-driven MDAC / residue-amplifier model
- the shell combines:
  - bottom-plate input sampling in `phi1`
  - code-driven top-plate DAC switching in `phi2`
  - OTA-closed charge transfer into `Cf`
- the ideal residue relation is modeled as:
  - `G * (Vin - VDAC)`
  - with `G = sum(Cs) / Cf`
- finite OTA DC gain introduces static residue-gain error
- finite `phi2` settling introduces dynamic residue error
- `analog_soft_cells.slx` now includes a compact `SC MDAC` block
- new sample coverage now includes:
  - `SC_mdac_sample_script.m`

### 2026-05-31: Ideal clocked quantizer added

The sampled-data modeling path now includes a simple ideal quantizer that
acts like a clock-triggered ADC.

Main themes:

- `IdealQuantizerClass` added as a behavioral clocked ADC / quantizer
- the block:
  - samples an analog input using `ClockPhaseClass`
  - quantizes ideally between `VrefN` and `VrefP`
  - latches and holds a scalar digital code
- `analog_soft_cells.slx` now includes a compact `Ideal Quantizer` block
- new sample coverage now includes:
  - `ideal_quantizer_sample_script.m`

### 2026-06-03: SCFBSum non-delayed phi2 mode added

The switched-capacitor feedback shell now supports a live-input phi2 mode
for stages that should produce output during the same phi2 window that the
input is applied.

Main themes:

- `SCFBSumClass` now accepts `operation_mode`:
  - `delayed` keeps the existing sampled-in-phi1 behavior
  - `non_delayed` resets `Cs` in `phi1` and drives the OTA/Cf loop from
    the live input during `phi2`
- the shell now exposes `predict_phi2_output_at_time(...)` for evaluating
  the within-phi2 output trajectory directly
- the `SC FB Sum` Simulink soft cell now carries an explicit mode code and
  a phi2 settling time constant so `non_delayed` mode can show a
  continuous behavioral response while `phi2` is high
- `SCFBSumClass` now also accepts one operation-mode entry per `Cs`, so
  delayed and non-delayed sampling capacitors can coexist in the same
  summing shell
- new sample coverage now includes:
  - `SC_sha_non_delayed_sample_script.m`
  - `SC_sum_mixed_delay_modes_sample_script.m`

### 2026-05-31: MDAC shell prepared for prebuilt-OTA reuse

The MDAC shell now distinguishes between the OTA abstraction used for
behavioral prediction and the OTA object intended for explicit netlisting.

Main themes:

- `SCMdacClass` now stores:
  - a behavioral OTA specification
  - an optional prebuilt OTA implementation handle
- the class can now declare whether explicit netlisting should reuse the
  attached OTA object directly
- if explicit MDAC netlisting is requested without a prebuilt OTA
  implementation attached, the class now stops with a clear
  implementation-missing error
- `export_netlist_implementation_spec()` now provides a structured handoff
  for future MDAC netlist assembly

### 2026-05-31: SC feedback shell prepared for prebuilt-OTA reuse

The switched-capacitor feedback shell now mirrors the MDAC shell’s OTA
handoff contract for future explicit netlisting.

Main themes:

- `SCFBSumClass` now stores:
  - a behavioral OTA specification
  - an optional prebuilt OTA implementation handle
- the class can now declare whether explicit netlisting should reuse the
  attached OTA object directly
- if explicit `SCFBSumClass` netlisting is requested without a prebuilt OTA
  implementation attached, the class now stops with a clear
  implementation-missing error
- `export_netlist_implementation_spec()` now provides a structured handoff
  for future switched-cap feedback-shell netlist assembly

### 2026-06-02: SC shells now model `CL` reconnect droop

The event-driven switched-capacitor shells now include a compact passive
droop step for retained-`Cf` operation when `CL` is disconnected/reset
during sampling and then reconnected at the start of charge transfer.

Main themes:

- `SCFBSumClass` and `SCMdacClass` now compute a phi2 reconnect voltage
  before OTA settling
- the reconnect kick uses a `Cs`-`Cf` series-equivalent charge-sharing
  model against a reset `CL`
- finite-settling prediction now starts from that reconnect voltage instead
  of directly from the previous cycle output
- the new behavior is documented in the switched-cap soft-cell one-pagers

### 2026-06-02: SC shells now absorb downstream sampled loading

The switched-capacitor feedback and MDAC shells now treat next-stage
sampling capacitance as part of their own effective output loading, in
line with the repository’s voltage-node loading convention.

Main themes:

- `SCFBSumClass` and `SCMdacClass` now expose a downstream sampled-load
  term in addition to explicit `CL`
- both shells use `CL_effective = CL + downstream_sampling_load` for output
  loading effects
- the reconnect-droop calculation now uses that effective load
- when the OTA abstraction comes from `IdealGmClass` or an
  `SCOTAEquivalent` derived from it, the settling model also uses the
  effective output load
- `series_route(...)` now adds downstream sampled-cap loading
  automatically when an SC shell drives another SC shell

### 2026-06-02: SC shells now support opt-in slew-aware settling

The switched-capacitor feedback and MDAC shells can now switch from a
purely linear `phi2` settling model to a two-piece slew-plus-linear model.

Main themes:

- both shells now expose an `include_slew_effects` flag
- the model estimates an initial OTA-input jump from the switched-cap
  charge step and the `Cs`-`Cf`-`CL_effective` network
- if that jump exceeds the OTA slew boundary, the output first moves at
  the slew-rate while the OTA input collapses at `beta * SR`
- once the input error falls back below the slew boundary, the remaining
  phase time uses the existing small-signal settling model
- `SCFBSumClass` and `SCMdacClass` now also accept `simulation_mode =
  "waveform"` and expose analytical waveform helpers:
  `predict_phi2_waveform(...)` and `predict_cycle_waveform(...)`
- the waveform path uses piecewise closed-form equations:
  optional retain-mode reconnect droop, optional slew-limited output ramp,
  and an effective exponential small-signal tail chosen to match the
  existing phase-end settling fraction

### 2026-06-04: DT CIFF DSM gained waveform and code-only flows

The second-order DT CIFF DSM workflow now supports both continuous
within-phase Simulink settling and a pure MATLAB phase scheduler.

Main themes:

- `SCFBSumClass` and `SCMdacClass` now expose continuous transfer-phase
  settling in Simulink waveform mode while preserving event-mode behavior
- a waveform-mode DTDSM entry point builds the same CIFF loop with
  TF-derived settling
- a code-only entry point creates no Simulink model and reuses the soft-cell
  prediction APIs for phase-end state updates and dense settling traces
- the code-only scheduler matches the event-mode Simulink quantizer output
  sample-for-sample for the documented 1024-cycle setup

### 2026-06-04: SC shells gained phi2 loop-gain and phase-margin reporting

The switched-capacitor feedback and MDAC behavioral shells now expose the
small-signal OTA loop used during `phi2` transfer.

Main themes:

- `SCFBSumClass` and `SCMdacClass` now provide
  `get_phi2_loopgain_frequency_response(...)`
- both shells now provide `get_phi2_phase_margin()` for direct unity-gain
  and phase-margin extraction from the stored OTA transfer function and SC
  feedback factor
- both shells now provide `report_phi2_loopgain(...)` as a compact console
  summary plus returned data struct for plotting or regression scripts

### 2026-06-04: Three-state SAR CDAC soft cell added

`SCSARDACClass` now provides an SAR-oriented variation of `SCDacClass`.

Main themes:

- binary-weighted unit-cap arrays by default, with APIs for custom per-bit
  weights and unit-cap scaling
- independent MSB-first `1`, `x`, and `0` bit states selecting `VrefP`,
  `VCM`, and `VrefN`
- a matching `SC SAR DAC` Simulink library block using `[1 NaN 0]` numeric
  state encoding and live per-bit updates during the conversion phase
- a code-only API regression example

### 2026-06-04: Three-layer behavioral SAR logic added

`SARLogicClass` now coordinates phase generation, SAR phase roles, and
comparator-decision feedback for `SCSARDACClass`.

Main themes:

- `N` one-hot nonoverlapping phase clocks with per-phase repetition at `Fs/N`
- configurable sampling duration, one all-`x` redistribution phase, and `B`
  MSB-to-LSB bit-trial phases
- named customizable phases in remaining slots, with strict overlap and
  phase-count validation while allowing unused phases
- comparator decision capture, tentative-`1` DAC trials, result registration,
  and a matching `SAR Logic` Simulink block

### 2026-06-05: Complete behavioral SAR ADC loop added

`SCSARAdcClass` now closes `SARLogicClass` and `SCSARDACClass` with an ideal
single-ended comparator.

Main themes:

- code-only full-conversion prediction for scalar or vector input samples
- ideal comparator polarity matched to the repository's SC top-plate DAC convention
- a complete Simulink example that wires the `SAR Logic` and `SC SAR DAC`
  blocks into a closed conversion loop
- regression coverage for the top-level ADC behavior

## Milestone Table

| Date | Commit | Milestone |
| --- | --- | --- |
| `2025-05-13` | `a340646` | initial local repository and base soft-cell/netlisting framework |
| `2025-08-21` | `f5ecad6` | major LDO-related and active/passive cell update |
| `2025-09-07` | `1e1deb4` | netlisting helpers reorganized into specialized script folders |
| `2026-01-27` | `787157e` | `65nm` support added |
| `2026-03-01` | `d5f3362` | comparator AC-model fix |
| `2026-04-06` | `c9df40c` | CT-DSM signal-flow modification |
| `2026-04-08` | `c092ed8` | first CT-MOD flow landed |
| `2026-04-21` | `eea92c4` | CT-MOD1 sample script added |
| `2026-04-22` | `559efd7` | two-stage amplifier sample script added |
| `2026-04-29` | `cea8d25` | analog filter sample script added |
| `2026-05-07` | `5344bd1` | architecture and soft-cell onboarding docs added |
| `2026-05-09` | `3d6040b` | workflow and entry-point documentation added |
| `2026-05-10` | `f6ab31c` | hierarchical soft-cell container experiment added |
| `2026-05-11` | `710db9c` | SPICE export helpers added |
| `2026-05-11` | `96d2ca3` | project config layer and explicit PDK/environment setup added |
| `2026-05-11` | `working tree` | sketch-first Simulink import mode added |
| `2026-05-14` | `working tree` | interstage loading convention documented |
| `2026-05-18` | `working tree` | RC feedback shell experiment and wrapper class added |
| `2026-05-23` | `working tree` | Miller OTA family sample flow and exported feedback impedance routing added |
| `2026-05-23` | `working tree` | soft-cell transfer-function math audited and documented |
| `2026-05-25` | `working tree` | initial switched-capacitor event-driven T/H and switched-cap link experiment added |
| `2026-05-26` | `working tree` | switched-capacitor docs, catalog entries, and one-pagers added |
| `2026-06-02` | `working tree` | SC feedback shell and MDAC shell gained analytical waveform-mode settling prediction |
| `2026-06-02` | `working tree` | `SCOTAEquivalent` gained generic transfer-function wrapping and the Miller-family SC equivalence experiment was added |
| `2026-06-04` | `working tree` | DT CIFF DSM gained continuous waveform-mode Simulink and code-only MATLAB workflows |
| `2026-06-04` | `working tree` | `SCFBSumClass` and `SCMdacClass` gained `phi2` loop-gain frequency-response and phase-margin reporting |
| `2026-06-04` | `working tree` | `SCSARDACClass` added independent three-state SAR CDAC bit control and custom weights |
| `2026-06-04` | `working tree` | `SARLogicClass` added N-phase scheduling, custom phases, and SAR decision feedback |
| `2026-06-05` | `working tree` | `SCSARAdcClass` added a complete behavioral SAR ADC loop and Simulink example |
| `2026-06-10` | `working tree` | consolidated LaTeX user manual added under `docs/manual/` (hand-written tutorial/concept chapters, TikZ figures, appendices generated from the markdown one-pagers) |

## How To Maintain This Log

For future updates, prefer adding entries when one of these happens:

- a new active workflow becomes the recommended entry point
- a new architecture layer or major subsystem is introduced
- a major refactor changes how users should understand the codebase
- documentation or environment handling changes onboarding materially

If a future change is small or highly local, it usually does not need a new
development-log milestone entry.

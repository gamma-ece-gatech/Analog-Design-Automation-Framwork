# Soft-Cell Catalog

This guide explains the soft cells that currently exist in the framework in plain language.
It is meant for someone who is new to the repository and wants to answer questions like:

- What does this soft cell represent?
- When should I use it?
- What signal type does it expect?
- Does it only help with behavioral modeling, or can it also generate a netlist?

If you are new to the framework, read [architecture.md](architecture.md) first, then come back here.
For diagram-heavy one-pagers, see [soft-cells/README.md](soft-cells/README.md).
For the math-first reference for how each soft cell's behavioral transfer
function is defined, see
[soft-cell-transfer-functions.md](soft-cell-transfer-functions.md).
For the current switched-capacitor modeling direction, see
[switched-capacitor-modeling.md](switched-capacitor-modeling.md).

## How To Read This Page

Each soft cell is described using the same ideas:

- `Role`: what job the block performs in a system
- `Signal flow`: input type to output type
- `Use it when`: the practical situation where this cell is a good fit
- `Avoid it when`: the practical situation where another cell is usually better
- `Behavioral model`: whether it participates in MATLAB/Simulink prediction
- `Netlisting`: whether `netlist_soft_cell_gen` currently supports transistor-level generation

For the one-pager docs under [soft-cells/](soft-cells/README.md), the
active blocks also expose the most relevant constructor and helper-method
API so users do not need to open the class file just to find basic usage.

## Transfer-Function Contract

At the framework level, every soft cell carries a behavioral model, but
the mathematical form is not the same for every class.

- many analog blocks are straightforward SISO gain, pole, zero, or
  integrator models
- sum-family blocks are multi-input weighted sums with one transfer path
  per arm
- sources, sinks, and hierarchy helpers are usually modeled as unity
  placeholders for AC assembly
- comparator families are modeled mainly through input summation plus
  propagation delay

That distinction matters when you are auditing or extending the library.
Use the dedicated reference page for the actual formulas:
[soft-cell-transfer-functions.md](soft-cell-transfer-functions.md).

## Quick Status Guide

### Most established soft cells

These are the easiest places to start because they appear in the sample flows and are supported by the main framework path:

- `SineSource`
- `ConstSource`
- `ImpulseSource`
- `IVSink`
- `GmClass`
- `integIVzClass`
- `ActiveAvClass`
- `integVVClass`
- `RCnetSumFBClass`
- `RCFBShuntShuntClass`
- `RCFBVoltageGainShellClass`
- `RCnetNSumClass`
- `CurrentSumClass`
- `ClkCompClass`
- `RdacClass`
- `HierarchyCellClass`

### Netlist-supported design cells

These currently have direct dispatch in `netlist_soft_cell_gen`:

- `GmClass`
- `integIVzClass`
- `PassiveAvClass`
- `ActiveAvClass`
- `MvClass`
- `integVVClass`
- `diffVVClass`
- `CompClass`
- `ClkCompClass`
- `RdacClass`
- `RCnetSumFBClass`
- `RCnetNSumClass`
- `CurrentSumClass`
- `integCoClass`
- `SpClass`
- `GpClass`
- `RpvClass`

### Important base classes that are not meant to be instantiated directly

- `SoftCellClass`
- `SISOCellClass`
- `SourceClass`
- `IVSource`
- `SinkClass`
- `SumClass`
- `SumFBClass`
- `AvClass`
- `integIVClass`
- `DacClass`

Those base classes are framework plumbing. Most users should instantiate the subclasses described below instead.

### Behavioral-only soft cells

These are useful for system modeling, but they are intentionally excluded from transistor-level netlisting:

- `IdealGmClass`
- `IdealAvClass`
- `ClockedAvClass`
- `IdealintegIVClass`
- `ClockPhaseClass`
- `SampleCapClass`
- `TrackSourceLinkClass`
- `SwitchedCapLinkClass`
- `SCLVShiftClass`
- `SCLVShift1Class`
- `SCFBSumClass`
- `SCMdacClass`
- `SCSARDACClass`
- `SARLogicClass`
- `SCSARAdcClass`

### Active switched-capacitor experimental cells

These are the current sampled-data and switched-capacitor modeling blocks:

- `ClockPhaseClass`
- `SampleCapClass`
- `TrackSourceLinkClass`
- `SwitchedCapLinkClass`
- `SCLVShiftClass`
- `SCLVShift1Class`
- `SCFBSumClass`
- `SCMdacClass`
- `SCSARDACClass`
- `SARLogicClass`
- `SCSARAdcClass`

They are currently:

- behavioral only
- focused on event-driven phase-end updates
- useful for sketch-first SC topology experiments
- not yet part of the normal transistor-level netlisting path

## Hierarchy And Organization Cells

### `HierarchyCellClass`

- `Role`: subsystem-style container for a related group of soft cells
- `Signal flow`: container only
- `Use it when`: you want multiple connected soft cells to live inside one named Simulink subsystem so a larger design can be built hierarchically
- `Avoid it when`: you need the object itself to represent an analog transfer function or transistor-level circuit
- `Behavioral model`: no direct transfer behavior; it organizes child cells that carry the actual behavior
- `Netlisting`: no; `netlist_soft_cell_gen` skips hierarchy containers and expects you to netlist the child soft cells instead

Constructor:

```matlab
HierarchyCellClass(name, model_path, description)
```

Typical pattern:

```matlab
front_end = HierarchyCellClass("front_end", mymodel, "input gm plus integrator");
gm1 = GmClass("gm1", Gm_min, Av_min, BW_min, expected_CL, front_end.get_child_path());
integ1 = integIVzClass("integ1", GBW_min, DCgain_min, Pm_min, CL, front_end.get_child_path());
front_end.register_children({gm1, integ1});
```

What it adds to every soft cell:

- `hierarchy_group`: logical hierarchy label such as `front_end/gm1`
- `is_hierarchy_container`: marks container objects
- `is_netlistable`: lets framework code distinguish virtual containers from circuit-backed cells

Important limitation:
This first version is intentionally conservative. It creates a real Simulink `Subsystem` for hierarchical placement and metadata tracking, but it does not automatically regroup already-created top-level blocks into that subsystem. The intended workflow is to create the hierarchy container first, then instantiate child soft cells using `get_child_path()`.

## Sampled-Data And Switched-Capacitor Cells

For the conceptual guide that ties these blocks together, see
[switched-capacitor-modeling.md](switched-capacitor-modeling.md).

### `ClockPhaseClass`

- `Role`: shared phase-timing metadata for sampled-data blocks
- `Signal flow`: timing only
- `Use it when`: multiple switched-capacitor blocks should share the same clock-phase definition
- `Avoid it when`: you need a standalone analog transfer block
- `Behavioral model`: timing support only
- `Netlisting`: no

Constructor:

```matlab
ClockPhaseClass(name, Fs, duty_cycle, phase_offset, nonoverlap)
```

See also:

- [soft-cells/ClockPhaseClass.md](soft-cells/ClockPhaseClass.md)

### `SampleCapClass`

- `Role`: sampled capacitor state owner
- `Signal flow`: candidate voltage inputs to sampled capacitor voltage output
- `Use it when`: you want capacitor storage to be explicit and composable
- `Avoid it when`: you are not working with sampled-capacitor state explicitly
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
SampleCapClass(name, Csample, initial_voltage, model)
```

What makes it special:

- owns the sampled state in the newer option-2 SC architecture
- latches phase-end candidate values produced by source or sharing links

See also:

- [soft-cells/SampleCapClass.md](soft-cells/SampleCapClass.md)

### `TrackSourceLinkClass`

- `Role`: source-to-capacitor acquisition predictor
- `Signal flow`: `voltage + previous sampled state -> candidate sampled voltage`
- `Use it when`: a capacitor samples a source during a phase
- `Avoid it when`: you need a continuously visible within-phase waveform rather than a phase-end update
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
TrackSourceLinkClass(name, clock_phase, Ron, Rsrc, model, simulation_mode)
```

What makes it special:

- computes finite acquisition using `tau = (Ron + Rsrc) * C`
- is meant to feed `SampleCapClass`, not replace it

See also:

- [soft-cells/TrackSourceLinkClass.md](soft-cells/TrackSourceLinkClass.md)

### `SwitchedCapLinkClass`

- `Role`: capacitor-to-capacitor sharing predictor
- `Signal flow`: `sampled voltage, sampled voltage -> candidate next voltages`
- `Use it when`: two capacitors connect during a phase and charge share
- `Avoid it when`: you are not modeling capacitor-to-capacitor sharing
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
SwitchedCapLinkClass(name, clock_phase, Ron_share, model, simulation_mode)
```

What makes it special:

- uses capacitor-weighted sharing behavior
- supports finite equalization over the enabled share interval
- pairs naturally with `SampleCapClass`

See also:

- [soft-cells/SwitchedCapLinkClass.md](soft-cells/SwitchedCapLinkClass.md)

### `SCLVShiftClass`

- `Role`: switched-capacitor level shifter
- `Signal flow`: `VA`, optional `VA_set`, and `VB_set` to shifted output `VB`
- `Use it when`: you want auto-zeroing, correlated double sampling, noise-cancellation, or charge-pump style behavior at the sampled-data level
- `Avoid it when`: switch-level effects such as charge injection, feedthrough, leakage, or finite-resistance acquisition must be modeled explicitly
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
SCLVShiftClass(name, Cshift, phi1, phi2, model_path, initial_delta, simulation_mode)
```

What makes it special:

- stores `VB_set - VA_set` across the capacitor in `phi1`
- uses the live `VA` value as `VA_set` when the `VA_set` input is omitted
- produces `VB = VA + VB_set - VA_set` in `phi2`
- creates the paired `analog_soft_cells/SC LV Shift` Simulink block when a
  model path is supplied

See also:

- [soft-cells/SCLVShiftClass.md](soft-cells/SCLVShiftClass.md)

### `SCLVShift1Class`

- `Role`: switched-capacitor level shifter with explicit load-cap charge sharing
- `Signal flow`: `VA`, optional `VA_set`, `VB_set`, `Vcla`, and `Vclb` to shifted output `VB`
- `Use it when`: the level-shift result should include charge sharing between a flying capacitor and a load capacitor with independently timed sampling phases
- `Avoid it when`: the load capacitor can be treated as an ideal high-impedance observation node
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
SCLVShift1Class(name, Cfly, CL, phi1_fly, phi1_cl, phi2, model_path, initial_fly_delta, initial_cl_delta, simulation_mode)
```

What makes it special:

- stores `fly_delta = VB_set - VA_set` on `Cfly` during `phi1_fly`
- samples `cl_delta = Vclb - Vcla` on `CL` during `phi1_cl`
- computes `shared_delta = (Cfly*fly_delta + CL*cl_delta) / (Cfly + CL)`
- produces `VB = VA + shared_delta`
- allows `phi2` to overlap `phi1_cl`, but rejects overlap between `phi2`
  and `phi1_fly`
- creates the paired `analog_soft_cells/LV Shift 1` Simulink block when a
  model path is supplied

See also:

- [soft-cells/SCLVShift1Class.md](soft-cells/SCLVShift1Class.md)

### `SCFBSumClass`

- `Role`: switched-capacitor feedback shell for sample-and-hold amplifier
  and integrator experiments
- `Signal flow`: sampled input voltage to output voltage
- `Use it when`: you want `Cs`, `Cf`, `phi1`, and `phi2` behavior wrapped
  into one compact SC gain shell
- `Avoid it when`: you need explicit transistor-level OTA behavior or
  full within-phase analog waveform simulation
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
SCFBSumClass(name, ota_spec, Cs, Cf, CL, phi1, phi2, vcm, reset_feedback_each_phi1, mymodel, "event", "tf", input_signs, "bottom_plate", "non_delayed")
```

What makes it special:

- models `phi1` sampling and `phi2` charge transfer in one block
- can also run in `non_delayed` mode where `phi1` resets `Cs` and the live
  input is applied during `phi2`
- accepts either one operation mode for all `Cs` or one mode per `Cs`
  entry for mixed delayed/live-input shells
- can declare either `top_plate` or `bottom_plate` sampling topology
- supports both:
  - resettable `Cf` for sample-and-hold or residue-amplifier behavior
  - retained `Cf` for integrator behavior
- uses ideal OTA closure in the first version, but leaves room for later
  finite-settling extensions

See also:

- [soft-cells/SCFBSumClass.md](soft-cells/SCFBSumClass.md)

### `SCMdacClass`

- `Role`: switched-capacitor MDAC / residue-amplifier shell for pipelined
  ADC stage modeling
- `Signal flow`: sampled input voltage plus digital code to residue output
  voltage
- `Use it when`: you want `Vin` sampling, code-dependent DAC switching, and
  finite-gain / finite-settling residue behavior wrapped into one compact
  behavioral block
- `Avoid it when`: you need explicit comparator timing, sub-ADC decision
  modeling, or transistor-level switched-cap implementation detail
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
SCMdacClass(name, ota_spec, sample_caps, Cf, CL, phi1, phi2, vrefp, vrefn, vcm, Cpar_in, initial_sampled_input, mymodel, "event", "tf")
```

What makes it special:

- defaults to bottom-plate-sampling MDAC behavior
- applies code-dependent reference switching on the opposite plates during
  `phi2`
- `binary_weighted_caps(4, unit_cap)` returns the physical order
  `[8 4 2 1 1] * unit_cap`; the trailing dummy cap is held at `VCM`
- targets the residue relation `G*(Vin - VDAC)`
- includes both finite OTA DC gain error and incomplete `phi2` settling

See also:

- [soft-cells/SCMdacClass.md](soft-cells/SCMdacClass.md)

### `SCSARDACClass`

- `Role`: three-state sampled-capacitor DAC for SAR ADC conversion loops
- `Signal flow`: sampled input voltage plus one independent state per bit to
  top-plate output voltage
- `Use it when`: SAR logic must trial or resolve each capacitor separately
- `Avoid it when`: one integer code driving only `VrefP` and `VrefN` is enough
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
SCSARDACClass(name, nbits, unit_cap, phi_sample, phi_convert, vrefp, vrefn, vcm)
```

What makes it special:

- creates binary MSB-first weights by default
- exposes the physical cap order with a trailing dummy unit cap, for example
  `[8 4 2 1 1] * unit_cap` for 4 bits
- accepts custom positive per-bit weights through `set_bit_weights(...)`
- accepts `1`, `x`, and `0` states for `VrefP`, `VCM`, and `VrefN`
- exposes `[1 NaN 0]` as the matching numeric Simulink state encoding

See also:

- [soft-cells/SCSARDACClass.md](soft-cells/SCSARDACClass.md)

### `SARLogicClass`

- `Role`: N-phase behavioral timing and decision controller for SAR ADCs
- `Signal flow`: comparator decision to DAC states, result code, and clocks
- `Use it when`: coordinating sampling, redistribution, sequential bit trials,
  and custom end-of-frame phases
- `Avoid it when`: an externally supplied SAR controller already defines timing
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
SARLogicClass(name, B, N, Fs, sample_phase_count, custom_phases, mymodel, phase_nonoverlap)
```

What makes it special:

- creates `N` nonoverlapping phase clocks, each repeating at `Fs/N`
- reserves sampling, all-`x` redistribution, and `B` MSB-to-LSB trial phases
- captures comparator decisions and emits `SCSARDACClass`-compatible states
- validates custom phases while allowing remaining phases to stay unused

See also:

- [soft-cells/SARLogicClass.md](soft-cells/SARLogicClass.md)

### `SCSARAdcClass`

- `Role`: complete behavioral single-ended SAR ADC loop
- `Signal flow`: sampled analog input to final SAR code
- `Use it when`: you want SAR logic, SAR DAC, and an ideal comparator closed together
- `Avoid it when`: you need transistor-level comparator effects or differential CDAC behavior
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
SCSARAdcClass(name, nbits, unit_cap, Fs, sample_phase_count, N, vrefp, vrefn, vcm, dummy_cap, parasitic_cap, custom_phases, phase_nonoverlap, comparator_offset, mymodel)
```

What makes it special:

- reuses `SARLogicClass` for phase scheduling and result registration
- reuses `SCSARDACClass` for three-state MSB-first switching
- uses an ideal comparator with the repository's single-ended top-plate polarity
- supports both code-only conversion prediction and full Simulink closed-loop assembly

See also:

- [soft-cells/SCSARAdcClass.md](soft-cells/SCSARAdcClass.md)

### Legacy SC Compatibility Block

`TrackHoldClass` still exists in the codebase as a deprecated compatibility
shim for older switched-capacitor experiments, but it is no longer part of
the recommended active path for new work.

## Before You Pick A Soft Cell

The fastest way to choose the right block is to answer two questions:

1. What type of signal comes in: `voltage`, `current`, or `digital`?
2. What type of signal should come out: `voltage`, `current`, or `digital`?

That usually narrows the search immediately.

## Sources And Probes

### `SineSource`

- `Role`: sinusoidal stimulus source
- `Signal flow`: source only
- `Use it when`: you want AC or transient excitation with a single tone
- `Avoid it when`: you need a pulse, impulse, or DC level instead
- `Behavioral model`: yes
- `Netlisting`: top-level source support exists

Constructor:

```matlab
SineSource(name, frequency, phase, amplitude, VOCM, signal_type, differential, model)
```

What to care about:

- `frequency`: tone frequency in Hz
- `phase`: phase in degrees
- `amplitude`: amplitude in volts or amps
- `VOCM`: common-mode level
- `signal_type`: `"voltage"` or `"current"`

Beginner tip:
If the next block expects a current input, it is normal in this framework to scale the source amplitude so the current seen by the receiving block matches your intended voltage-domain test stimulus.

### `PulseSource`

- `Role`: pulsed or clock-like analog source
- `Signal flow`: source only
- `Use it when`: you want large-signal switching or pulsed transient tests
- `Avoid it when`: a sine wave or ideal impulse is enough
- `Behavioral model`: yes
- `Netlisting`: top-level source support exists

Constructor:

```matlab
PulseSource(name, frequency, delay, amplitude, duty_cycle, rise_fall_time, VOCM, signal_type, differential, model)
```

Best use:
This is the more practical choice when you want edge-based transient behavior instead of sinusoidal response.

### `ImpulseSource`

- `Role`: ideal discrete-style impulse generator for impulse-response experiments
- `Signal flow`: source only
- `Use it when`: you want to estimate loop-filter impulse response, STF, or NTF behavior
- `Avoid it when`: you want a physically realistic pulse shape
- `Behavioral model`: yes
- `Netlisting`: top-level source support exists

Constructor:

```matlab
ImpulseSource(name, Fs, N, VOCM, signal_type, differential, model)
```

Best use:
This is used in the CT delta-sigma example after the sine source is removed and replaced with an impulse.

### `ConstSource`

- `Role`: constant reference or bias source
- `Signal flow`: source only
- `Use it when`: you need a DC reference such as a comparator threshold ladder entry
- `Avoid it when`: you need time-varying stimulus
- `Behavioral model`: yes
- `Netlisting`: top-level source support exists

Constructor:

```matlab
ConstSource(name, VOCM, signal_type, differential, model)
```

Typical use:
Reference generation for flash ADC style structures.

### `IVSink`

- `Role`: probe plus intentional load
- `Signal flow`: sink only
- `Use it when`: you want to observe a node and optionally attach resistive or capacitive loading
- `Avoid it when`: the node should stay completely ideal and unloaded
- `Behavioral model`: yes
- `Netlisting`: top-level sink support exists

Constructor:

```matlab
IVSink(name, signal_type, Rload, Cload, differential, model)
```

What makes it important:
This is more than a waveform probe. In this framework it is also the normal way to tell upstream blocks what final load they must drive.

## Core Gain And Integrator Cells

### `GmClass`

- `Role`: transconductance stage, usually the first stage of an OTA-like chain
- `Signal flow`: `voltage -> current`
- `Use it when`: you need a V-to-I gain element, especially as a front stage before a current-input integrator
- `Avoid it when`: you need voltage output directly
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
GmClass(name, Gm_min, Av_min, BW_min, expected_CL, model)
```

What the arguments really mean:

- `Gm_min`: minimum transconductance you need
- `Av_min`: minimum DC gain target
- `BW_min`: only matters when gain is not the main sizing target
- `expected_CL`: the load you expect the stage to see

How it chooses hardware:
It tries a `5T OTA`, then `telescopic OTA`, then `folded cascode OTA`, and keeps the simplest one that satisfies the request.

Use this first if:
You are building a two-stage amplifier where the first stage should convert a small differential voltage into a current.

### `IdealGmClass`

- `Role`: ideal behavioral transconductance block with explicit output loading
- `Signal flow`: `voltage -> current`
- `Use it when`: you want a fixed `Gm` placeholder without synthesis
- `Avoid it when`: you need a realizable OTA implementation or transistor-level netlist
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
IdealGmClass(name, Gm, Rout, CL, model)
```

What it assumes:

- `Rin = Inf`
- `Cin = 0`
- `Rout` is the assigned output impedance facing downstream
- `Cout = CL`
- transfer function is `Gm`, with an output pole derived from `Rout * CL` when both are finite

Why it matters:
This is the cleanest way to place an ideal transconductor into a larger behavioral model when you want explicit output loading but do not want the sizing flow or OTA topology selection involved.

### `ActiveAvClass`

- `Role`: active voltage gain block
- `Signal flow`: `voltage -> voltage`
- `Use it when`: you need an op-amp-like gain stage or buffer
- `Avoid it when`: a passive divider is enough
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
ActiveAvClass(name, Av_min, GBW_min, Cs, expected_CL, NP, differential, model)
```

What to think about:

- `Av_min`: requested gain magnitude
- `GBW_min`: requested speed
- `Cs`: compensation capacitor target for two-stage solutions
- `expected_CL`: expected output load
- `NP`: picks NMOS or PMOS flavor for the gain device family

How it chooses hardware:

- First it tries a simple common-drain style buffer
- If that cannot meet the request, it falls back to an OTA plus output buffer

Use this when:
You need a general-purpose voltage amplifier in a filter or feedback loop.

### `IdealAvClass`

- `Role`: ideal behavioral voltage gain block with explicit output loading
- `Signal flow`: `voltage -> voltage`
- `Use it when`: you want a fixed-gain amplifier placeholder without synthesis
- `Avoid it when`: you need a realizable active implementation or transistor-level netlist
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
IdealAvClass(name, gain, Rout, CL, differential, model)
```

What it assumes:

- `Rin = Inf`
- `Cin = 0`
- `Rout` is the assigned output impedance facing downstream
- `Cout = CL`
- transfer function is just the constant gain

Why it matters:
This is the cleanest way to drop an op-amp abstraction into a larger system model when you already know the gain and output loading assumptions and do not want the sizing flow involved.

### `ClockedAvClass`

- `Role`: clocked behavioral voltage gain with held output
- `Signal flow`: `voltage, clock -> voltage`
- `Use it when`: a sampled-data feedback path needs an eventful gain block
- `Avoid it when`: the gain should be continuous or transistor-level
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
ClockedAvClass(name, gain, Rout, CL, differential, clock_phase, model, initial_output, trigger_edge)
```

What it assumes:

- `Rin = Inf`
- `Cin = 0`
- `Rout` is the assigned output impedance facing downstream
- `Cout = CL`
- output updates on the selected clock edge and holds between updates

Why it matters:
This is useful in sampled residue feedback loops where a continuous
`IdealAvClass` would create direct feedthrough.

### `IdealintegIVClass`

- `Role`: ideal behavioral current-input integrator with explicit output loading
- `Signal flow`: `current -> voltage`
- `Use it when`: you want a fixed integrator placeholder without synthesis
- `Avoid it when`: you need a realizable active integrator or transistor-level netlist
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
IdealintegIVClass(name, Cint, Rout, CL, differential, model)
```

What it assumes:

- `K = 1 / Cint`
- `Rin = Inf`
- `Cin = 0`
- `Rout` is the assigned output impedance facing downstream
- `Cout = CL`
- transfer function is `K / s`, with an output pole derived from `Rout * CL` when both are finite

Why it matters:
This is the cleanest way to place an ideal current-input integrator into a larger behavioral model when you want no upstream loading, a simple mock integration capacitor, and explicit output loading assumptions.

### `PassiveAvClass`

- `Role`: passive voltage gain or attenuation block
- `Signal flow`: `voltage -> voltage`
- `Use it when`: you want a divider, attenuator, or passive gain-shaping block
- `Avoid it when`: you need active gain greater than what a passive network can provide
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
PassiveAvClass(name, Av_min, vocm, iQ, GBW, C_ideal, expected_CL, differential, model)
```

Practical interpretation:

- If `iQ > 0`, the class treats the block as resistive
- If `iQ == 0`, it treats the block as capacitive

Why it matters:
This is the simplest way to express passive attenuation without manually building every resistor or capacitor interaction yourself.

### `integIVzClass`

- `Role`: current-input, voltage-output integrator with high output impedance
- `Signal flow`: `current -> voltage`
- `Use it when`: the next thing is mainly a capacitive load, or when you want the classic second stage in a Miller-style amplifier
- `Avoid it when`: you specifically need low output impedance
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
integIVzClass(name, K, Av_min, fnd_min, expected_CL, differential, model)
```

What the arguments mean:

- `K`: integrator constant in `K/s`
- `Av_min`: low-frequency gain target used for sizing
- `fnd_min`: minimum non-dominant pole target
- `expected_CL`: expected load

How it chooses hardware:
It tries a common-source active integrator first, then a cascode active integrator.

Use this when:
You want the most established current-to-voltage integrator path in the repository.

### `integIVoClass`

- `Role`: current-input, voltage-output integrator with low output impedance
- `Signal flow`: `current -> voltage`
- `Use it when`: the output must drive something less ideal than a pure capacitor
- `Avoid it when`: the simpler `integIVzClass` is enough
- `Behavioral model`: yes
- `Netlisting`: no direct dispatch today

Constructor:

```matlab
integIVoClass(name, K, Av_min, GBW_min, Cs, expected_CL, differential, model)
```

Practical note:
The code comments explicitly position this as the “stronger driver” version of the IV integrator.

### `integVVClass`

- `Role`: op-amp RC integrator
- `Signal flow`: `voltage -> voltage`
- `Use it when`: you want a closed-loop voltage-domain integrator, especially for filters
- `Avoid it when`: the signal naturally lives as current between stages
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
integVVClass(name, K, C_ideal, Av_min, GBW_min, Cs, expected_CL, differential, model)
```

What to care about:

- `K`: desired integrator scaling
- `C_ideal`: target integrating capacitor value
- `Av_min` and `GBW_min`: internal op-amp requirements
- `Cs`: compensation hint

Use this when:
You are building active filters in a voltage-domain style.

### `diffVVClass`

- `Role`: differentiator implemented with a voltage-domain active network
- `Signal flow`: `voltage -> voltage`
- `Use it when`: you need differentiating behavior rather than integration
- `Avoid it when`: noise amplification from differentiation is undesirable
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
diffVVClass(name, K, C_ideal, Av_min, GBW_min, Cs, CL, differential, model)
```

Practical note:
This is a specialty block. It is useful, but it is not as central to the current sample flows as `GmClass`, `ActiveAvClass`, `integIVzClass`, or `integVVClass`.

### `RmClass`

- `Role`: transimpedance amplifier
- `Signal flow`: `current -> voltage`
- `Use it when`: you want current sensing or current-to-voltage conversion with active feedback
- `Avoid it when`: a pure integrator or simple resistor is enough
- `Behavioral model`: yes
- `Netlisting`: no direct dispatch today

Constructor:

```matlab
RmClass(name, Rm_min, Av_min, BW_min, Cs, expected_CL, differential, model)
```

Important gotcha:
This class only supports negative transimpedance. The constructor rejects positive `Rm_min`.

### `TheveninClass`

- `Role`: Norton-to-Thevenin behavioral adapter
- `Signal flow`: `current -> voltage`
- `Use it when`: you want to reinterpret a current-output stage as a voltage-output stage by reusing the preceding stage's `Rout` as the conversion resistance
- `Avoid it when`: you need a sized active transimpedance circuit with its own topology and internal poles
- `Behavioral model`: yes
- `Netlisting`: no direct support today

Constructor:

```matlab
TheveninClass(name, model)
```

What it does:

- Leaves the previous current-output stage effectively unloaded on the input side
- Copies the previous stage's output resistance into its own transimpedance gain and output resistance
- Forms the output pole from that propagated resistance and the next stage's `Cin`

### `NortonClass`

- `Role`: Thevenin-to-Norton behavioral adapter
- `Signal flow`: `voltage -> current`
- `Use it when`: you want to reinterpret a voltage-output stage as a current-output stage by reusing the preceding stage's `Rout` as the Norton shunt resistance
- `Avoid it when`: you need a sized transconductor or a block that explicitly models downstream current splitting internally
- `Behavioral model`: yes
- `Netlisting`: no direct support today

Constructor:

```matlab
NortonClass(name, model)
```

What it does:

- Leaves voltage-node loading to the upstream stage
- Copies the previous stage's output resistance into its own Norton resistance and output resistance
- Converts the incoming voltage to current with `Gm = 1 / Rn`

## Summing, Mixing, And Feedback Network Cells

### `CurrentSumClass`

- `Role`: current summer or current subtractor
- `Signal flow`: `current + current -> current`
- `Use it when`: you need to add an input current and a feedback current at a loop summing node
- `Avoid it when`: your summation is naturally voltage-domain
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
CurrentSumClass(name, R1, R2, differential, model)
```

Best example:
This is the summing block used in the CT-MOD1 loop where the input and DAC feedback are combined.

### `RCnetSumFBClass`

- `Role`: two-input RC summing network meant for direct feedback
- `Signal flow`: usually `voltage + voltage -> voltage` or `current`
- `Use it when`: you want a compact block for a two-arm active-filter feedback network
- `Avoid it when`: you need more than two input arms
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
RCnetSumFBClass(name, op_array, R_array, C_array, RL, CL, output_type, differential, model)
```

What makes it special:

- Each input arm can have its own `R` and `C`
- It is explicitly meant for direct feedback paths
- It can create feed-forward zeros and output poles automatically

Use this when:
You are synthesizing Rauch-style or similar feedback filters.

### `RCFBShuntShuntClass`

- `Role`: behavioral two-input shunt-shunt RC feedback shell
- `Signal flow`: `voltage + voltage -> voltage`
- `Use it when`: you want port 1 to inherit the previous stage's `Rout` as a series source resistance while port 2 remains a real shunt-loaded feedback arm
- `Avoid it when`: you need explicit downstream output loading or transistor-level netlisting
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
RCFBShuntShuntClass(name, op_array, R_array, C_array, RL, CL, "voltage", differential, model)
```

What makes it special:

- Port 1 is intentionally open at the interface, so it does not shunt-load the upstream block.
- Port 1 still uses the propagated upstream `Rout` inside the shell transfer function.
- Port 2 loads its source with `R2 || C2`.
- The shell implements `Vout/V1 = Zx/Zs` and `Vout/V2 = Zx/Z2`.
- In nested-shell topologies, the current loop tracer can report both inner and outer loop gains, but the outer-loop trace keeps the inner shell embedded in the forward path.

### `RCFBVoltageGainShellClass`

- `Role`: behavioral shell that collapses an `RCnetSumFBClass` loop around a downstream voltage-gain chain
- `Signal flow`: `voltage -> voltage`
- `Use it when`: you want a compact approximation of an RC feedback loop whose output drives one or more voltage gain blocks before feeding back into RC arm 2
- `Avoid it when`: you need the original internal soft cells to remain explicit for detailed loading, routing, or netlisting
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
RCFBVoltageGainShellClass(name, upstream_Rout, R_array, C_array, chain_dc_gain, chain_gbw, model)
```

What makes it special:

- It keeps the shell input open so it does not load the upstream block.
- It uses a Miller-style approximation on RC arm 2 using the negative-feedback factor `1 + |A0|`.
- It multiplies the RC input transfer function by the downstream chain DC gain.
- It adds a second pole at the detected gain-chain GBW.

See also:

- [soft-cells/RCFBVoltageGainShellClass.md](soft-cells/RCFBVoltageGainShellClass.md)

### `RCnetNSumClass`

- `Role`: N-input RC summing network for direct feedback
- `Signal flow`: multi-input `voltage -> voltage` or `current`
- `Use it when`: you need the same idea as `RCnetSumFBClass` but with three or more arms
- `Avoid it when`: only two arms are needed and a simpler specialized model is enough
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
RCnetNSumClass(name, op_array, R_array, C_array, output_type, differential, model)
```

Best example:
This is the natural fit for Tow-Thomas style summing nodes with more than two feedback or feedforward paths.

### `MvClass`

- `Role`: differential-to-single-ended voltage mixer
- `Signal flow`: `voltage, voltage -> voltage`
- `Use it when`: you want differential subtraction plus active gain in one block
- `Avoid it when`: a plain comparator or summer is a better conceptual match
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
MvClass(name, Av_min, GBW_min, fnd_min, expected_CL, model)
```

Practical note:
This is a more specialized gain/mixing block. It includes mirror pole/zero behavior on one side of the signal path.

## Data Conversion And Comparison Cells

### `CompClass`

- `Role`: continuous-time comparator
- `Signal flow`: differential `voltage, voltage -> voltage`
- `Use it when`: you need analog comparison behavior without explicit clocked regeneration
- `Avoid it when`: the architecture is sampled and should use a clocked comparator
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
CompClass(name, tp_min, Av_min, max_offset, expected_CL, model)
```

What it optimizes:
It tries several comparator topologies and chooses the one with the best internal figure of merit, currently based mainly on quiescent current.

### `ClkCompClass`

- `Role`: clocked comparator, typically for flash or sampled-data front ends
- `Signal flow`: differential `voltage, voltage -> digital`
- `Use it when`: the comparator should reset and decide on clock edges
- `Avoid it when`: you need a continuous-time comparator
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
ClkCompClass(name, tp_min, max_offset, expected_CL, differential, model)
```

One extra step:
After construction, call:

```matlab
comp.set_Fs(Fs);
```

Best example:
This is what `generate_nbit_flash` uses to build the flash ADC in the CT-MOD1 flow.

### `IdealQuantizerClass`

- `Role`: ideal clocked ADC / quantizer that latches a digital code on a
  clock edge
- `Signal flow`: analog input voltage to held digital output code
- `Use it when`: you want a perfect sampled-data quantizer without
  comparator offset, kickback, or sub-ADC circuit detail
- `Avoid it when`: you need explicit comparator topology, regeneration
  delay physics, or flash ADC assembly detail
- `Behavioral model`: yes
- `Netlisting`: no

Constructor:

```matlab
IdealQuantizerClass(name, nbits, sample_phase, vrefp, vrefn, initial_code, mymodel, "event")
```

What makes it special:

- uses `ClockPhaseClass` timing directly
- updates code only at the sampling-phase boundary
- clips to the ideal code range `0 ... 2^N - 1`

### `RdacClass`

- `Role`: resistor-string style DAC with thermometer-coded inputs
- `Signal flow`: `digital -> current`
- `Use it when`: you need a simple feedback DAC for a modulator or quantizer loop
- `Avoid it when`: you need a binary-weighted or capacitor-based DAC model
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
RdacClass(name, B, FSR, Rout_total, differential, model)
```

What to care about:

- `B`: bit count
- `FSR`: full-scale range
- `Rout_total`: target total output resistance

Best example:
This is the DAC block used in the CT-MOD1 example.

## Specialty Conductance And Pass-Element Cells

These are useful, but they are more specialized than the core amplifier, filter, and modulator blocks above.

### `SpClass`

- `Role`: tunable PMOS conductance or divider primitive
- `Signal flow`: two-input voltage-controlled element
- `Use it when`: you want a compact PMOS pass-device behavioral abstraction
- `Avoid it when`: a clearer high-level block already matches your design intent
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
SpClass(name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, model)
```

Plain-language view:
This is the base “PMOS pass device as a soft cell” model. Most end users will prefer one of its more specific subclasses.

### `GpClass`

- `Role`: tunable conductance cell
- `Signal flow`: `voltage, voltage -> current`
- `Use it when`: you want a controllable conductance contribution at the output
- `Avoid it when`: you need a plain resistor-like divider output instead
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
GpClass(name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, model)
```

Best mental model:
This is the current-output version of the PMOS pass-element family.

### `RpvClass`

- `Role`: tunable impedance divider cell
- `Signal flow`: `voltage, voltage -> voltage`
- `Use it when`: you want pass-device-based voltage division with loading awareness
- `Avoid it when`: a simpler passive divider or active gain block is more readable
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
RpvClass(name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, model)
```

Best mental model:
This is the voltage-output version of the same PMOS pass-element family.

## Output-Load Modeling Cell

### `integCoClass`

- `Role`: output capacitor plus ESR model
- `Signal flow`: final-stage load element
- `Use it when`: you want the output capacitor itself to be an explicit soft cell
- `Avoid it when`: a simple `IVSink` capacitive load is enough
- `Behavioral model`: yes
- `Netlisting`: yes

Constructor:

```matlab
integCoClass(name, Co, Resr, input_type, model)
```

Why it exists:
This is not a general integrator in the usual sense. It is a special output-load model for a capacitor with ESR, intended to live at the very end of a chain.

## Which Soft Cell Should I Start With?

### If you are building a two-stage amplifier

Start with:

- `SineSource`
- `GmClass`
- `integIVzClass`
- `IVSink`

That is the cleanest end-to-end reference flow in the repository today.

### If you are building an active filter

Start with:

- `SineSource`
- `ActiveAvClass` or `integVVClass`
- `RCnetSumFBClass` or `RCnetNSumClass`
- `IVSink`

### If you are building a CT delta-sigma loop

Start with:

- `SineSource`
- `CurrentSumClass`
- `integIVzClass`
- `ClkCompClass`
- `RdacClass`
- `IVSink`

## Common Beginner Mistakes

- Mixing signal types accidentally. Check whether the block expects `voltage`, `current`, or `digital`.
- Forgetting that `IVSink` also defines loading, not just measurement.
- Picking `integIVoClass` when `integIVzClass` would be simpler and closer to the current sample flow.
- Using `CompClass` in a sampled-data loop when `ClkCompClass` is the better conceptual match.
- Expecting every behavioral block to have a mature netlisting path. Some do; some are better treated as modeling-only for now.
- Instantiating base classes like `SISOCellClass` or `AvClass` directly. Those are framework scaffolding, not normal user entry points.

## Related Files

- Main constructors: `analog_auto_functions/class_constructors/`
- Routing helpers: `analog_auto_functions/soft_cell_routers/`
- Netlisting dispatch: `analog_auto_functions/netlist_automation/netlisting_scripts/netlist_soft_cell_gen.m`
- Sample flows:
  - `Amplifier_two_stage_sample_script.m`
  - `Analog_filter_sample_script.m`
  - `CTMOD1_sample_script.m`

## Suggested Next Docs

This catalog is the soft-cell reference.
The next most useful companion docs would be:

- a signal-type guide explaining `voltage`, `current`, and `digital` conventions
- a routing guide for `series_route` and `connect_route`
- a netlisting guide that explains which soft cells are safe for transistor-level generation today

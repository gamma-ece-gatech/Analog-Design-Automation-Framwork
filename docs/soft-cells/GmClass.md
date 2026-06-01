# `GmClass`

## What It Is

`GmClass` is the framework’s main transconductance stage.
It converts an input voltage into an output current and is one of the core building blocks for OTA-like systems.

The documentation uses two different views of the block:

- Behavioral view: `GmClass` is exposed as a single voltage-input, single current-output soft cell so it fits the framework's SISO routing and transfer-function model.
- Circuit implementation view: the sized and netlisted OTA topologies are fully differential, with differential input and differential output nodes plus common-mode-related biasing.

## Signal Picture

```mermaid
flowchart LR
    A["Voltage Input"] --> B["GmClass"]
    B --> C["Current Output"]
```

This diagram is the behavioral abstraction used by the framework.
It is not claiming the transistor-level implementation is single-ended.

## When To Use It

- You need a front stage for a two-stage amplifier.
- You want a voltage-to-current gain block before a current-input integrator.

## Constructor

```matlab
Gm1 = GmClass("Gm1", Gm_min, Av1_min, 0, integ1.Cout, mymodel);
```

Arguments:

- `Gm_min`: minimum transconductance target.
- `Av_min`: minimum DC gain target. If this is nonzero, `BW_min` is ignored.
- `BW_min`: minimum bandwidth target, used only when `Av_min == 0`.
- `expected_CL`: expected capacitive load used during sizing.
- `model`: Simulink parent path or hierarchy path where the block is created.

## Typical Example

```matlab
Gm1 = GmClass("Gm1", Gm_min, Av1_min, 0, integ1.Cout, mymodel);
series_route(sine1, 1, Gm1, 1, mymodel);
series_route(Gm1, 1, integ1, 1, mymodel);
```

## API Functions

Common functions you are likely to call after construction:

```matlab
Gm1.set_Gm(new_gm)
Gm1.set_BW(new_bw_hz)
Gm1.set_VICM(vicm)
Gm1.backannotate_Gm(measured_gm)
Gm1.modify_Rout(new_rout)
Gm1.modify_Cout(new_cout)
Gm1.load_Cout(extra_cout)
Gm1.unload_Cout()
```

What they are for:

- `set_Gm(...)`: directly update the behavioral transconductance and the Simulink block mask value.
- `set_BW(...)`: set the loaded output-pole bandwidth when a finite output pole should exist.
- `set_VICM(...)`: provide input common-mode so topology-dependent headroom values such as `VOL` can finalize.
- `backannotate_Gm(...)`: replace the predicted `gm` with measured or extracted `gm`.
- `modify_Rout(...)` and `modify_Cout(...)`: update output impedance assumptions and recompute the pole.
- `load_Cout(...)`: add downstream capacitive loading and insert the output pole when needed.
- `unload_Cout()`: remove the loaded output pole, typically before handing the stage into an integrator-style interpretation.

## Transfer Function

Constructor-level model:

```text
H(s) = gm
```

If output loading creates a finite output pole, the model becomes:

```text
H(s) = gm / (1 + s/omega_p)
omega_p = 1 / (Rout * Cout)
```

So `GmClass` is a transconductance with an optional first-order output
pole set by the resolved output loading.

## Implementation Idea

```mermaid
flowchart LR
    A["Input Voltage"] --> B["Selected OTA Topology"]
    B --> C["Output Current"]
```

The constructor tries simpler candidate topologies first and only moves to a more complex one if needed.

## Design Assumptions

- `GmClass` uses a fully differential OTA implementation underneath its soft-cell abstraction.
- At the framework level, the block is intentionally collapsed into a SISO abstraction: one voltage input and one current output.
- Gain polarity must be consistent: `Gm_min` and `Av_min` must have the same sign if both are specified.
- The sizing flow is minimum-spec driven. It looks for the simplest topology that can satisfy the request rather than optimizing across all topologies.
- `Av_min` takes priority over `BW_min`. In practice, a nonzero `Av_min` switches the constructor into gain-driven sizing and ignores the bandwidth target.
- `expected_CL` is part of the sizing assumptions and affects topology feasibility, estimated capacitances, and output pole behavior.
- Device sizing depends on the active PDK data returned by `get_PDK_info(...)` and the gm/ID characterization tables under `gmID_automation`.
- The current implementation fixes the input pair choice to `N_type = 1` inside the sizing evaluators, so the active path assumes an NMOS input transconductor with PMOS-style load devices for the 5T and telescopic options.
- The constructor intentionally overshoots the requested `Gm_min` by about 10 percent during sizing before back-annotating the resulting small-signal model.
- `Rin` is treated as effectively infinite in the returned sizing charts for all currently supported `GmClass` topologies.
- Output swing limits are topology-dependent. For 5T and telescopic OTAs, the lower swing limit is finalized after `VICM` is known. For folded cascode, both `VOH` and `VOL` are determined directly by the sizing result.

## Differential vs. SISO View

`GmClass` can be confusing unless we separate the modeling layer from the implementation layer:

- In MATLAB transfer-function form and Simulink soft-cell routing, `GmClass` behaves like a single-input, single-output transconductor block.
- In sizing and netlisting, the candidate circuits are fully differential OTAs, not differential-input/single-ended-output stages.
- The generated netlists use differential ports such as `vin1p`, `vin1m`, `vout1p`, and `vout1m`, along with common-mode-related bias pins for the chosen topology.

In short: `GmClass` is behaviorally SISO, but physically and structurally fully differential.

## Available Topologies

`GmClass` currently auto-selects from these hardware topologies, in this order:

1. `5T OTA`
2. `telescopic OTA`
3. `folded cascode OTA`

Selection behavior:

- The constructor first tries `evaluate_Gm_5T_OTA(...)`.
- If that sizing fails, it falls back to `evaluate_Gm_telescopic_OTA(...)`.
- If that also fails, it falls back to `evaluate_Gm_folded_cascode_OTA(...)`.
- The first topology that satisfies the requested constraints becomes `Gm.chart.topology` and drives the Simulink block plus small-signal properties such as `Rout`, `Cin`, `Cout`, `VOH`, and `VOL`.

Topology notes:

- `5T OTA`: simplest and lowest-complexity option; preferred when gain, load, and headroom constraints are modest enough to fit.
- `telescopic OTA`: higher-gain cascode option that is still preferred over folded cascode when its extra headroom cost is acceptable.
- `folded cascode OTA`: last fallback for tougher gain or loading requirements; it drops the `VOL = f(VICM)` assumption used by the earlier two options and returns an explicit `VOL`.

## Good Match

- Two-stage OTA examples
- Front ends that naturally hand off current to the next block

## See It In A Sample Flow

- [Amplifier_two_stage_sample_script.m](../../Amplifier_two_stage_sample_script.m)

## Watch Out For

- The behavioral model shows a current output, but the generated circuit implementation is still fully differential.
- Topology choice is automatic today; the constructor does not yet expose a way to force one specific OTA architecture.
- `BW_min` is only meaningful when `Av_min` is zero.
- If you need a voltage-output stage, look at `ActiveAvClass` instead.

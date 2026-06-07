# `SCLVShift1Class`

## What It Is

`SCLVShift1Class` is a behavioral switched-capacitor level shifter with an
additional load capacitor `CL`.

It extends `SCLVShiftClass` by giving the flying capacitor and load
capacitor separate sampling phases. The final level-shift voltage is then
created during `phi2` by charge sharing between the flying capacitor
`Cfly` and the load capacitor `CL`.

## Signal Picture

```mermaid
flowchart LR
    A["VA"] --> C["SCLVShift1Class"]
    B["VA_set, optional"] --> C
    D["VB_set"] --> C
    E["Vcla"] --> C
    F["Vclb"] --> C
    G["phi1_fly, phi1_cl, phi2"] --> C
    C --> H["VB"]
```

## Constructor

```matlab
lv = SCLVShift1Class("lv1", Cfly, CL, phi1_fly, phi1_cl, phi2, "");
```

With optional initial states and mode:

```matlab
lv = SCLVShift1Class("lv1", Cfly, CL, phi1_fly, phi1_cl, phi2, "", initial_fly_delta, initial_cl_delta, "event");
```

Pass a model name in the seventh argument to create the paired
`analog_soft_cells/LV Shift 1` block.

## Core Behavior

During `phi1_fly`, the flying capacitor stores:

```text
fly_delta = VB_set - VA_set
```

If `VA_set` is omitted in the code API, the live `VA` value is used:

```text
fly_delta = VB_set - VA_phi1
```

During `phi1_cl`, the load capacitor samples:

```text
cl_delta_pending = Vclb - Vcla
```

At the rising edge of `phi2`, the pending load-capacitor sample becomes
the active value for that charge-sharing interval:

```text
cl_delta_active = cl_delta_pending
```

During `phi2`, `Cfly` and `CL` merge by charge sharing using the active
load-capacitor value:

```text
shared_delta = (Cfly*fly_delta + CL*cl_delta_active) / (Cfly + CL)
```

The output level is:

```text
VB = VA_phi2 + shared_delta
```

Timing rule:

- `phi2` may overlap `phi1_cl`.
- If `phi1_cl` ends while `phi2` is already high, that newly sampled `CL`
  voltage is staged for the next `phi2`, not applied to the current one.
- `phi2` must not overlap `phi1_fly`, because the flying capacitor cannot
  be sampled and charge-shared at the same time.

## Typical Example

```matlab
phi1_fly = ClockPhaseClass("phi1_fly", Fs, 0.25, 0.0, 0.02);
phi1_cl = ClockPhaseClass("phi1_cl", Fs, 0.25, 0.25, 0.02);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.5, 0.02);

lv = SCLVShift1Class("lv1", 1e-12, 0.5e-12, phi1_fly, phi1_cl, phi2, "");
[VB, fly_delta, cl_delta, shared_delta] = ...
    lv.predict_cycle(VA_phi1_fly, VB_set, VA_phi2, Vcla, Vclb, VA_set);
```

## API Functions

Common helper functions:

```matlab
lv.set_Cfly(Cfly)
lv.set_CL(CL)
lv.set_initial_fly_delta(initial_fly_delta)
lv.set_initial_cl_delta(initial_cl_delta)
fly_delta = lv.predict_phi1_fly_delta(VA_phi1_fly, VB_set, VA_set);
cl_delta = lv.predict_phi1_cl_delta(Vcla, Vclb);
shared_delta = lv.predict_phi2_shared_delta(fly_delta, cl_delta);
[VB, shared_delta] = lv.predict_phi2_output(VA_phi2, fly_delta, cl_delta);
[VB, fly_delta, cl_delta, shared_delta] = lv.predict_cycle(VA_phi1_fly, VB_set, VA_phi2, Vcla, Vclb, VA_set);
```

## Good Match

- Level-shift cells with explicit output/load capacitance
- Charge-sharing charge-pump sketches
- Auto-zeroing or CDS paths where the output/load capacitor has a prior
  sampled voltage

## Watch Out For

- This is currently behavioral-only and event-mode only.
- `CL = 0` reduces the charge-sharing result to the original flying-cap
  level shift.
- The constructor rejects `phi1_fly`/`phi2` overlap.
- In Simulink, connect `VA_set` to `VA` when you want the omitted
  `VA_set` behavior from the code API.

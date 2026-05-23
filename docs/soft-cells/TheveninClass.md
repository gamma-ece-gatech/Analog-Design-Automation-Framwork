# `TheveninClass`

## What It Is

`TheveninClass` is a behavioral Norton-to-Thevenin adapter.
It takes a current-domain output from the preceding soft cell and exposes the same signal as a voltage-domain output.

## Signal Picture

```mermaid
flowchart LR
    A["Current Input"] --> B["TheveninClass"]
    B --> C["Voltage Output"]
```

## When To Use It

- You have a current-output stage and want the next block to see a voltage-domain source.
- You want the upstream stage's `Rout` to become the voltage conversion factor and output resistance.
- You want the output pole to be set by the next stage's `Cin` instead of loading the previous current-output stage directly.

## Constructor

```matlab
th1 = TheveninClass("th1", mymodel);
```

## Typical Example

```matlab
gm1 = GmClass("gm1", Gm_min, Av1_min, 0, 0, mymodel);
th1 = TheveninClass("th1", mymodel);
load1 = ActiveAvClass("load1", -10, 10e6, 100e-15, 0, "N", 1, mymodel);

series_route(gm1, 1, th1, 1, mymodel);
series_route(th1, 1, load1, 1, mymodel);
```

## Behavior In Series Routing

- `TheveninClass` presents `Rin = inf`, so it does not shunt the preceding current-output stage.
- During `series_route`, the preceding stage's `Rout` is copied into `TheveninClass` and used as both:
  - the current-to-voltage conversion gain
  - the output resistance seen by the next stage
- When the next stage contributes `Cin`, `TheveninClass` uses that capacitance with the propagated output resistance to create its output pole:
  `BW = 1 / (2*pi*Rout*Cout)`

## Transfer Function

The current-to-voltage gain is the propagated effective Thevenin
resistance:

```text
H(s) = Rth_eff
```

If output loading creates a pole, the model becomes:

```text
H(s) = Rth_eff / (1 + s/omega_p)
omega_p = 1 / (Rth_eff * Cout)
```

The key point is that `Rth_eff` is not a fixed constructor argument. It is
resolved from the upstream stage's exported `Rout` and any parallel output
loading seen after the adapter.

## Good Match

- Current-output OTA stages that need to hand off into a voltage-input block
- Lightweight behavioral exploration of Norton/Thevenin transformations

## Watch Out For

- This is a behavioral adapter, not a sized active transimpedance topology like `RmClass`.
- It intentionally ignores input-side `Cin` loading so the pole is modeled on the Thevenin output side.
- The current-to-voltage gain follows the propagated upstream resistance, so load-dependent changes in effective output resistance also change the effective transimpedance.

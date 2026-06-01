# `ClkCompClass`

## What It Is

`ClkCompClass` is the framework’s clocked comparator.
It is the main comparator block for flash ADCs and sampled-data loops.

## Signal Picture

```mermaid
flowchart LR
    A["Positive Input"] --> C["ClkCompClass"]
    B["Negative Input"] --> C
    C --> D["Digital Output"]
```

## When To Use It

- The comparison should happen on a clock.
- You want reset behavior and sampled decision timing.

## Constructor

```matlab
comp = ClkCompClass(name, tp_min, max_offset, expected_CL, differential, mymodel);
comp.set_Fs(Fs);
```

## Typical Example

```matlab
comp{i} = ClkCompClass(sprintf("comp%d", i), comp_tp, comp_offset, CL, 1, mymodel);
comp{i}.set_Fs(Fs);
```

## API Functions

The public API is intentionally small:

```matlab
comp.set_Fs(fs_hz)
comp.set_tp(tp_seconds)
```

What they are for:

- `set_Fs(...)`: set the comparison clock rate used by the clocked timing model.
- `set_tp(...)`: override the propagation delay directly when you want an explicit behavioral timing value.

## Transfer Function

`ClkCompClass` is modeled mainly as a comparison interface plus a delay:

```text
IODelay = tp
```

So the key mathematical quantity is propagation delay, not a standalone
small-signal gain formula.

## Good Match

- Flash ADC synthesis
- Quantizers in sampled loops
- CT delta-sigma examples

## See It In A Sample Flow

- [CTMOD1_sample_script.m](../../CTMOD1_sample_script.m) via `generate_nbit_flash`

## Watch Out For

- Remember to set the sampling frequency with `set_Fs`.
- The output type is `digital`, not `voltage`.

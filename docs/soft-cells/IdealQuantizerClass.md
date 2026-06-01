# `IdealQuantizerClass`

## What It Is

`IdealQuantizerClass` is a behavioral ideal ADC / quantizer triggered by a
clock phase.

It models:

- ideal amplitude quantization between `VrefN` and `VrefP`
- code clipping to `0 ... 2^N - 1`
- clocked code updates at the end of the sampling phase
- held digital output between sample events

## Signal Picture

```mermaid
flowchart LR
    A["Analog input"] --> C["IdealQuantizerClass"]
    B["ClockPhaseClass"] --> C
    C --> D["Held digital code"]
```

## Constructor

```matlab
q = IdealQuantizerClass(name, nbits, sample_phase, vrefp, vrefn, initial_code, mymodel, "event");
```

## When To Use It

- You want an ideal clocked ADC surrogate in a sampled-data loop.
- You want quantization behavior without comparator implementation detail.
- You want the digital output to update only on a clock event.

## Core Behavior

The quantizer uses:

```text
LSB = (VrefP - VrefN) / 2^N
code = floor((Vin - VrefN) / LSB)
```

with clipping:

```text
code = min(max(code, 0), 2^N - 1)
```

That code is latched on the sampling-phase boundary and held until the next
sampling event.

## API Functions

Common functions you are likely to call after construction:

```matlab
nlevels = q.get_nlevels();
lsb = q.get_lsb();
code = q.predict_code(vin);
code = q.predict_output(vin);
```

What they are for:

- `get_nlevels()`: return the number of codes, `2^N`.
- `get_lsb()`: return the quantizer step size from the configured reference range.
- `predict_code(...)`: compute the clipped quantized code for a given input.
- `predict_output(...)`: same behavioral quantizer evaluation in the output-style calling convention used by some framework paths.

## Watch Out For

- The current version is event-driven only.
- There is no comparator offset, noise, metastability, or aperture error.
- The output is a scalar numeric code, not a bit vector.
- `IdealQuantizerClass` is behavioral only and does not netlist.

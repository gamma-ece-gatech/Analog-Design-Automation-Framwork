# `SCSARDACClass`

`SCSARDACClass` is the SAR-oriented variation of `SCDacClass`. It models a
single-ended sampled-capacitor array whose bits are driven independently to
`VrefP`, `VCM`, or `VrefN`.

The behavioral output is the redistributed top-plate residual relative to
`VCM`. After sampling, the array stores `Vin - VCM`; with all bits left at
`x`, the first redistribution state is therefore exactly that sampled
residual.

## Constructor

```matlab
dac = SCSARDACClass(name, nbits, unit_cap, phi_sample, phi_convert, ...
    vrefp, vrefn, vcm, dummy_cap, parasitic_cap, initial_input, model);
```

The default bit weights are binary and MSB first:

```matlab
SCSARDACClass.binary_weights(4)   % [8 4 2 1]
```

By default the class also adds a unit dummy / common-mode capacitor, so a
4-bit binary array behaves like a `16C` SAR DAC and produces the expected
trial steps of `1/2`, `1/4`, `1/8`, and `1/16` full scale.

The code-controlled caps remain `bit_caps = [8 4 2 1] * unit_cap`, while
the physical cap order exposed by `get_physical_cap_array()` is:

```matlab
[8 4 2 1 1] * unit_cap
```

The final `1C` slot is the dummy/common-mode cap and is not a fifth SAR bit.

## Three-State Bit Input

Code-only APIs accept readable MSB-first states:

```matlab
vin_sampled = dac.predict_sampled_input(vin);
dac.predict_output(vin_sampled, "1x00")
dac.decode_bit_states(["1", "x", "0", "0"])
```

- `1`: connect the bit capacitor to `VrefP`
- `x`: leave the bit capacitor at `VCM`
- `0`: connect the bit capacitor to `VrefN`

The `SC SAR DAC` Simulink block uses a numeric vector with `NaN` for `x`:

```matlab
states = SCSARDACClass.simulink_states("1x00", 4);  % [1 NaN 0 0]
```

During `phi_convert`, the block reevaluates the top-plate output whenever the
bit-state vector changes so SAR logic can trial and resolve bits sequentially.
It holds the final conversion value after `phi_convert`.

## Custom Weights

Weights are positive unit-cap multipliers with one entry per bit:

```matlab
dac.set_bit_weights([6 3 2 1]);
dac.set_unit_cap(2e-12);
```

Useful inspection and prediction APIs:

```matlab
dac.get_nbits()
dac.get_total_cap()
dac.get_physical_cap_array()
dac.get_normalized_weights()
dac.predict_reference_shift("1xxx")
```

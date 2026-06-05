# `SCSARAdcClass`

`SCSARAdcClass` is a complete single-ended behavioral SAR ADC built from
`SARLogicClass`, `SCSARDACClass`, and an ideal comparator.

## Constructor

```matlab
adc = SCSARAdcClass(name, nbits, unit_cap, Fs, sample_phase_count, N, ...
    vrefp, vrefn, vcm, dummy_cap, parasitic_cap, custom_phases, ...
    phase_nonoverlap, comparator_offset, mymodel);
```

## Internal Structure

- `SARLogicClass` generates the N-phase schedule and bit trial order.
- `SCSARDACClass` applies MSB-first `1`, `x`, and `0` states to the capacitor array.
- the default DAC setup includes a unit dummy capacitor, so binary trial steps
  follow the usual `1/2`, `1/4`, `1/8`, ... SAR sequence
- the DAC node is modeled as a residual around `VCM`, so the all-`x`
  redistribution state is `Vin - VCM`
- after each comparison, the next bit trial uses the polarity that moves the
  residual back toward zero (`1` adds the next weight, `0` subtracts it)
- The ideal comparator resolves:

```text
decision = (vtop >= comparator_offset)
```

That polarity matches the residual-node convention used by this behavioral SAR loop.

## Prediction APIs

```matlab
decision = adc.compare(vtop);
result = adc.predict_conversion(vin);
codes = adc.predict_codes(vin_values);
```

`predict_conversion(...)` returns:

- per-trial top-plate voltages
- the redistribution voltage before the first bit trial
- comparator decisions
- final DAC bit states
- result bits and integer result code
- per-phase state and result traces from the SAR scheduler

## Use It When

- You want a complete behavioral SAR ADC loop without transistor-level comparator detail.
- You want to verify SAR timing and DAC behavior together.
- You want a code-only conversion reference before building larger Simulink experiments.

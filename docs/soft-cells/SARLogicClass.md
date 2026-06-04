# `SARLogicClass`

`SARLogicClass` is the behavioral digital controller for
`SCSARDACClass`. It combines an N-phase clock bank, phase-role decoding,
and MSB-to-LSB SAR decision feedback.

## Constructor

```matlab
logic = SARLogicClass(name, B, N, Fs, sample_phase_count, ...
    custom_phases, model, phase_nonoverlap);
```

`Fs` is the phase-slot rate. Each one-hot phase repeats at `Fs/N`, which is
also the SAR frame rate. `N` must be greater than `B + 4`.

## Three Layers

1. The first layer creates `N` one-hot nonoverlapping clock phases.
2. The second layer assigns phases to sampling, redistribution, bit trials,
   and optional named custom outputs.
3. The third layer trials each bit at `1`, captures the comparator decision,
   and feeds resolved `1` or `0` states back to the DAC.

For `sample_phase_count = k`, phase assignment is:

| Phase indices | Role |
| --- | --- |
| `1:k` | combined sampling clock `phi_s` |
| `k+1` | initial redistribution with all DAC states at `x` |
| `k+2:k+B+1` | MSB-to-LSB trials and `phi_comp` |
| remaining | named custom phases or unused |

## Custom Phases

Custom phases are a struct whose fields become ordered custom outputs:

```matlab
custom = struct('phi_a', [9 10], 'phi_b', 11);
logic = SARLogicClass("sar_logic", 4, 12, 120e6, 2, custom);
```

Custom phases may be noncontiguous, but they cannot overlap reserved phases,
fall outside `1:N`, or be assigned to more than one custom output. Remaining
unassigned phases are allowed and reported by `get_unused_phase_indices()`.

## Prediction APIs

```matlab
logic.get_frame_rate()
logic.get_phase_clocks()
logic.get_phase_outputs(phase_index)
logic.get_custom_phase_names()
logic.get_unused_phase_indices()
frame = logic.predict_frame([1 0 1 1]);
```

`predict_frame(...)` accepts MSB-first comparator decisions and returns the
per-phase DAC states, partial result words, final state vector, and result code.

## Simulink Outputs

The `SAR Logic` block accepts `cmp_decision` and outputs:

- full `phase_bank`
- `phi_s`, `phi_redistribute`, and `phi_comp`
- MSB-first `bit_states` using `1`, `NaN`, and `0`
- `result_bits`, `result_code`, `busy`, `done`, and `trial_bit`
- ordered `custom_phases`, matching `get_custom_phase_names()`

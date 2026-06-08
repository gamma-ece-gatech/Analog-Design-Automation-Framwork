# Switched-Capacitor Samples

This folder collects switched-capacitor and quantizer sample artifacts
that were previously cluttering the repository root.

## What Is Here

- paired MATLAB script plus Simulink model examples for:
  - track-and-hold
  - SHA and MDAC behavior
  - switched-capacitor DAC assembly
  - dual-phase sampling and charge sharing
  - second-order DT CIFF DSM assembly
  - ideal quantizer response
- one focused switched-capacitor link block testbench

## Recommended Starting Points

- `SC_two_th_option2_sample_script.m`:
  current switched-capacitor option-2 example
- `SC_phi1_dual_sample_phi2_share_sample_script.m`:
  simultaneous sampling followed by charge sharing
- `SC_track_hold_sample_script.m`:
  compact track-and-hold reference
- `SC_sha_non_delayed_sample_script.m`:
  SCFBSum live-input `phi2` mode with continuous output during `phi2`
- `SC_sum_mixed_delay_modes_sample_script.m`:
  multi-`Cs` SCFBSum with mixed delayed and non-delayed capacitor roles
- `SC_lvshift_voltage_doubler_sample_script.m`:
  flying-capacitor voltage doubler using `SCLVShiftClass`
- `DTDSM_2nd_order_CIFF_sample_script.m`:
  second-order DT-DSM using SCMdac, SCFBSum, and IdealQuantizerClass
- `DTDSM_2nd_order_CIFF_code_sample_script.m`:
  code-only second-order DT-DSM using the same soft-cell prediction APIs
  without creating or running a Simulink model
- `SC_mdac_api_test.m`:
  code-only regression for MDAC physical cap order and dummy-at-end decoding
- `SC_sar_dac_api_test.m`:
  code-only regression for three-state SAR bit control and custom CDAC weights
- `SAR_logic_api_test.m`:
  code-only regression for N-phase scheduling, custom phases, and SAR decisions
- `SC_sar_adc_api_test.m`:
  code-only regression for the complete SAR ADC loop
- `SC_sar_adc_sample_script.m`:
  full Simulink closed-loop behavioral SAR ADC example using SAR logic, SC SAR DAC, and an ideal comparator
- `SC_sar_adc_diff_sample_script.m`:
  full Simulink closed-loop fully differential behavioral SAR ADC example
  using one SAR logic block, complementary SC SAR DAC halves, and an ideal
  differential comparator
- `SC_sar_adc_8bit_5sample_5reserve_sample_script.m`:
  8-bit first-order error-feedback noise-shaping SAR ADC model, with five
  sampling phases, eight conversion phases, and five reserved
  post-conversion residue-sampling phases
- `SC_sar_adc_8bit_lvshift_fft_1024_direct_script.m`:
  standalone 1024-sample FFT run for the first-order error-feedback
  noise-shaping SAR model using a coherent bin-23 sine input

Use the paired `.slx` files when you want the original Simulink model for
the same sample flow.

For the workflow and timing assumptions behind the noise-shaping SAR model,
see [../../docs/workflows/first-order-ns-sar.md](../../docs/workflows/first-order-ns-sar.md).

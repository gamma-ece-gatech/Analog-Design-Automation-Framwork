%% DT second-order CIFF DSM switched-capacitor sample
% This script builds a second-order discrete-time delta-sigma modulator
% using the repo's switched-capacitor behavioral shells:
%
% - integrator 1: SCMdacClass, non-reset Cf, phi1 sample, phi2 transfer
% - integrator 2: SCFBSumClass, non-reset Cf, phi2 sample, phi1 transfer
% - CIFF summer: SCFBSumClass, reset Cf, phi2-sampled delayed int1 path
%   plus phi1-live int2 path
% - quantizer: IdealQuantizerClass, triggered by phi1 falling edge
%
% Assumptions used to make the loop concrete:
% - 4-bit ideal quantizer
% - bottom-plate sampling for SCFBSum-based stages
% - unit capacitor ratios chosen so both integrator gains are 1 and the
%   two feedforward coefficients into the quantizer summer are also 1
% - a Simulink Memory block is inserted only in the quantizer feedback path
%   to break algebraic-loop formation during model execution
% - the non-reset Cf behavior of SCMdacClass and SCFBSumClass is held
%   internally by the library blocks' persistent state

% Optional wrapper scripts can predefine dtdsm_run_configuration to run the
% same topology in different SC simulation modes or settling models. When no
% wrapper is present, this script uses the event-mode CIFF sample settings.
if exist('dtdsm_run_configuration', 'var')
    run_cfg = dtdsm_run_configuration;
else
    run_cfg = struct( ...
        'simulation_mode', "event", ...
        'settling_method', "tf", ...
        'model_name', "DTDSM_2nd_order_CIFF_sample", ...
        'artifact_prefix', "dtdsm_2nd_order_ciff");
end
clearvars -except run_cfg;
clc; fclose('all');

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
addpath(genpath(fullfile(repo_root, 'analog_soft_cell_library')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
% The modulator is clocked by two nonoverlapping phases at Fs. Each loop
% iteration samples the input/feedback in one phase and transfers charge in
% the other, so all state updates are tied to phi1/phi2 edge events.
Fs = 10e6;
N_cycles = 1024;
nbits = 4;
quantizer_initial_code = 2^(nbits - 1);
unit_cap = 1e-12;
vcm = 0.0;
vrefp = 0.5;
vrefn = -0.5;

% Use a modest coherent sine so the behavioral loop stays well inside the
% quantizer range for a first architecture-level shakeout. The 11/1024 bin
% choice also makes the sampled-code FFT easier to interpret.
fin = Fs * 11 / 1024;
vin_amp = 0.18;
vin_offset = vcm;

% Integrator 1: MDAC-like SC integrator with gain = sum(Cs)/Cf = 1.
% For an N-bit quantizer, the feedback DAC in int1 must expose N weighted
% capacitors so the full code word is actually used.
% This stage performs input sampling and feedback-DAC subtraction in one
% shell: Vin is sampled during phi1, the previous quantizer code switches
% the cap array during phi2, and the non-reset feedback capacitor integrates
% the residue.
int1_sample_caps = SCMdacClass.binary_weighted_caps(nbits, unit_cap);
int1_Cf = sum(int1_sample_caps);
int1_CL = 0;
int1_Cpar_in = 0;
int1_reset_feedback_each_phi1 = false;

% Integrator 2: SCFBSum integrator with gain = Cs/Cf = 1.
% It samples int1 during phi2 and transfers/integrates during phi1. This
% opposite phase ordering avoids direct feedthrough through both integrators
% in the same half-cycle.
int2_Cs = unit_cap;
int2_Cf = unit_cap;
int2_CL = 0;
int2_reset_feedback_each_phi1 = false;
int2_sampling_topology = "bottom_plate";
int2_operation_mode = "delayed";

% CIFF feedforward summer: phi2 samples the int1 output in delayed mode,
% then phi1 passes the int2 output in non-delayed mode while transferring
% charge. The non-delayed path is inherently inverting in SCFBSumClass, so
% we apply an explicit second flip on the int2 branch to realize int1+int2.
% The quantizer therefore sees a feedforward sum of the first and second
% loop-filter states, which is the "FF" part of CIFF.
sum_Cs = [unit_cap unit_cap];
sum_Cf = unit_cap;
sum_CL = 0;
sum_reset_feedback_each_phi1 = true;
sum_input_signs = [1 -1];
sum_sampling_topology = "bottom_plate";
sum_operation_modes = ["delayed" "non_delayed"];

% Use explicit IdealGm OTA abstractions for the integrators and size them
% for near-complete settling over the active clock windows.
% The large gm/rout values make this script mostly about loop topology and
% SC timing. Lower values can be used later to study finite-settling effects.
integ_ota_gm = 10e-3;
integ_ota_rout = 1e9;
sum_ota_gm = 10e-3;
sum_ota_rout = 1e9;

phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.05);
Ts = phi1.get_period();
Tstop = N_cycles * Ts;
pts_per_cycle = 80;
t_sim = 0:Ts/pts_per_cycle:Tstop;

vin_plot = vin_offset + vin_amp * sin(2 * pi * fin * t_sim);
vin_ts = timeseries(vin_plot(:), t_sim(:));
vin_ts = setinterpmethod(vin_ts, 'linear');

%% BUILD SIMULINK MODEL
% Rebuild the library before instantiating blocks so the generated MATLAB
% Function internals match the current class definitions.
update_sc_soft_cell_library();

mymodel = run_cfg.model_name;
try
    open_system(new_system(mymodel));
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

set_param(mymodel, 'Solver', 'ode45');
set_param(mymodel, 'StopTime', num2str(Tstop));
set_param(mymodel, 'MaxStep', num2str(Ts / pts_per_cycle));

int1_ota = IdealGmClass("ota_int1_ideal", integ_ota_gm, integ_ota_rout, int1_CL, "");
int2_ota = IdealGmClass("ota_int2_ideal", integ_ota_gm, integ_ota_rout, int2_CL, "");
sum_ota = IdealGmClass("ota_sum_ideal", sum_ota_gm, sum_ota_rout, sum_CL, "");

add_block('simulink/Sources/From Workspace', mymodel + "/vin_src");
set_param(mymodel + "/vin_src", 'VariableName', 'vin_ts');
set_param(mymodel + "/vin_src", 'Position', [30 92 145 118]);

sc_add_phase_pulse(mymodel, "phi1_gate", phi1, [30 262 140 292]);
sc_add_phase_pulse(mymodel, "phi2_gate", phi2, [30 322 140 352]);

add_block('simulink/Signal Routing/Mux', mymodel + "/sum_mux");
set_param(mymodel + "/sum_mux", 'Inputs', '2');
set_param(mymodel + "/sum_mux", 'Position', [610 137 635 223]);

add_block('simulink/Discrete/Memory', mymodel + "/code_fb_memory");
set_param(mymodel + "/code_fb_memory", 'X0', num2str(quantizer_initial_code));
set_param(mymodel + "/code_fb_memory", 'Position', [930 92 980 118]);

% int1 is the input/feedback-DAC integrator. Its code input is driven by the
% delayed quantizer output below, so it subtracts the previous conversion's
% DAC value from the current input sample.
int1 = SCMdacClass("int1", int1_ota, int1_sample_caps, int1_Cf, int1_CL, ...
    phi1, phi2, vrefp, vrefn, vcm, int1_Cpar_in, vcm, mymodel, ...
    run_cfg.simulation_mode, run_cfg.settling_method, int1_reset_feedback_each_phi1);
set_param(int1.get_block_path(), 'Position', [220 62 450 202]);

% int2 is a plain SC integrator. It receives int1 through series_route so
% upstream/downstream loading metadata remains consistent.
int2 = SCFBSumClass("int2", int2_ota, int2_Cs, int2_Cf, int2_CL, ...
    phi2, phi1, vcm, int2_reset_feedback_each_phi1, mymodel, ...
    run_cfg.simulation_mode, run_cfg.settling_method, 1, int2_sampling_topology, int2_operation_mode);
set_param(int2.get_block_path(), 'Position', [480 232 700 362]);

% sumff is the CIFF feedforward summer. Input 1 is a delayed sample of int1;
% input 2 is the live int2 path with sign correction, so the quantizer input
% approximates int1 + int2 at the decision instant.
sumff = SCFBSumClass("sumff", sum_ota, sum_Cs, sum_Cf, sum_CL, ...
    phi2, phi1, vcm, sum_reset_feedback_each_phi1, mymodel, ...
    run_cfg.simulation_mode, run_cfg.settling_method, sum_input_signs, sum_sampling_topology, sum_operation_modes);
set_param(sumff.get_block_path(), 'Position', [690 82 920 282]);

% The CIFF summer uses one vector input through a Mux, so those two
% per-cap branches cannot use direct series_route calls. Register only
% their branch-specific sampling loads explicitly.
int1.set_downstream_sampling_load_contribution("sumff_delayed_cs", sumff.Cs(1));
int2.set_downstream_sampling_load_contribution("sumff_live_cs", sumff.Cs(2));

adc1 = IdealQuantizerClass("adc1", nbits, phi1, vrefp, vrefn, quantizer_initial_code, mymodel, "event");
set_param(adc1.get_block_path(), 'Position', [1010 82 1210 182]);

% Workspace monitors are placed on every architectural state: input,
% integrator states, feedforward sum, quantizer output, feedback code, and
% both clock phases.
sc_add_toworkspace(mymodel, "vin_mon", "vin_mon", [165 32 275 62]);
sc_add_toworkspace(mymodel, "int1_mon", "int1_mon", [480 32 590 62]);
sc_add_toworkspace(mymodel, "int2_mon", "int2_mon", [730 232 840 262]);
sc_add_toworkspace(mymodel, "sum_mon", "sum_mon", [940 222 1050 252]);
sc_add_toworkspace(mymodel, "code_mon", "code_mon", [1245 102 1355 132]);
sc_add_toworkspace(mymodel, "code_fb_mon", "code_fb_mon", [1010 32 1120 62]);
sc_add_toworkspace(mymodel, "phi1_mon", "phi1_mon", [165 262 275 292]);
sc_add_toworkspace(mymodel, "phi2_mon", "phi2_mon", [165 322 275 352]);

add_line(mymodel, 'vin_src/1', 'vin_mon/1');
add_line(mymodel, 'vin_src/1', 'int1/1');
add_line(mymodel, 'phi1_gate/1', 'int1/3');
add_line(mymodel, 'phi2_gate/1', 'int1/4');

add_line(mymodel, 'int1/1', 'int1_mon/1');
series_route(int1, 1, int2, 1, mymodel);
add_line(mymodel, 'int1/1', 'sum_mux/1');

add_line(mymodel, 'phi2_gate/1', 'int2/2');
add_line(mymodel, 'phi1_gate/1', 'int2/3');
add_line(mymodel, 'int2/1', 'int2_mon/1');
add_line(mymodel, 'int2/1', 'sum_mux/2');

add_line(mymodel, 'sum_mux/1', 'sumff/1');
add_line(mymodel, 'phi2_gate/1', 'sumff/2');
add_line(mymodel, 'phi1_gate/1', 'sumff/3');
add_line(mymodel, 'sumff/1', 'sum_mon/1');
series_route(sumff, 1, adc1, 1, mymodel);

% The quantizer samples on phi1. Its output is both monitored directly and
% delayed by one Memory block before feeding int1's DAC code input.
add_line(mymodel, 'phi1_gate/1', 'adc1/2');
add_line(mymodel, 'adc1/1', 'code_mon/1');
add_line(mymodel, 'adc1/1', 'code_fb_memory/1');
add_line(mymodel, 'code_fb_memory/1', 'code_fb_mon/1');
add_line(mymodel, 'code_fb_memory/1', 'int1/2');

add_line(mymodel, 'phi1_gate/1', 'phi1_mon/1');
add_line(mymodel, 'phi2_gate/1', 'phi2_mon/1');

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel, fullfile(repo_root, "models", mymodel + ".slx"));

%% RUN
% Request output on the dense t_sim grid so the plotted waveforms show both
% phase activity and event-driven state updates.
simout = sim(mymodel, ...
    'StopTime', num2str(Tstop), ...
    'OutputOption', 'SpecifiedOutputTimes', ...
    'OutputTimes', 't_sim');

vin_data = simout.get('vin_mon');
int1_data = simout.get('int1_mon');
int2_data = simout.get('int2_mon');
sum_data = simout.get('sum_mon');
code_data = simout.get('code_mon');
code_fb_data = simout.get('code_fb_mon');
phi1_data = simout.get('phi1_mon');
phi2_data = simout.get('phi2_mon');

t_out = vin_data.time;
vin_sim = vin_data.signals.values;
int1_sim = int1_data.signals.values;
int2_sim = int2_data.signals.values;
sum_sim = sum_data.signals.values;
code_sim = code_data.signals.values;
code_fb_sim = code_fb_data.signals.values;
phi1_sim = phi1_data.signals.values;
phi2_sim = phi2_data.signals.values;

phi1_prev = [phi1_sim(1); phi1_sim(1:end-1)];
sample_idx = find((phi1_prev > 0.5) & (phi1_sim <= 0.5));
sample_idx = sample_idx(:);
sample_count = min(N_cycles, numel(sample_idx));
sample_idx = sample_idx(1:sample_count);
sample_numbers = (0:(sample_count - 1)).';
sampled_code = code_sim(sample_idx);
sampled_sum = sum_sim(sample_idx);
sampled_code_centered = sampled_code - mean(sampled_code);

%% PLOT
% The first figure is a time-domain sanity check: integrator states should
% remain bounded, the feedforward sum should drive the quantizer, and the
% feedback code should lag the quantizer output by one Memory state.
fig = figure('Visible', 'on');
tiledlayout(5, 1);

nexttile;
plot(t_out, vin_sim, 'LineWidth', 1.2);
ylabel('Vin (V)');
title('DT Second-Order CIFF DSM');
grid on;

nexttile;
plot(t_out, int1_sim, 'LineWidth', 1.2);
ylabel('Int1 (V)');
grid on;

nexttile;
plot(t_out, int2_sim, 'LineWidth', 1.2);
ylabel('Int2 (V)');
grid on;

nexttile;
hold on;
plot(t_out, sum_sim, 'LineWidth', 1.2);
stairs(t_out, code_sim, '--', 'LineWidth', 1.0);
stairs(t_out, code_fb_sim, ':', 'LineWidth', 1.0);
ylabel('Sum / Code');
legend('Quantizer input', 'ADC code', 'Feedback code', 'Location', 'best');
grid on;
hold off;

nexttile;
stairs(t_out, phi1_sim, '-.', 'LineWidth', 1.0);
hold on;
stairs(t_out, phi2_sim, '-', 'LineWidth', 1.0);
ylabel('Phase');
xlabel('Time (s)');
ylim([-0.05 1.05]);
legend('phi1', 'phi2', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, run_cfg.artifact_prefix + "_response.png");
fig_path = fullfile(cfg.paths.dump_dir, run_cfg.artifact_prefix + "_response.fig");
drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "models", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
fprintf('SC simulation mode = %s\n', run_cfg.simulation_mode);
fprintf('SC settling method = %s\n', run_cfg.settling_method);
fprintf('Integrator 1 ideal gain = %0.4f V/V\n', int1.get_ideal_residue_gain());
fprintf('Integrator 2 ideal gain = %0.4f V/V\n', int2.get_closed_loop_gain());
fprintf('Feedforward gains = [%0.4f, %0.4f] V/V\n', sumff.get_closed_loop_gain());
fprintf('Quantizer levels = %d\n', adc1.get_nlevels());
fprintf('Quantizer LSB = %0.4f V\n', adc1.get_lsb());
fprintf('Integrator 1 phi2 settling tau = %0.3e s\n', int1.estimate_phi2_settling_tau());
fprintf('Integrator 2 transfer-phase settling tau = %0.3e s\n', int2.estimate_phi2_settling_tau());
fprintf('Integrator 1 downstream sampling load = %0.3e F\n', int1.get_downstream_sampling_load());
fprintf('Integrator 2 downstream sampling load = %0.3e F\n', int2.get_downstream_sampling_load());
fprintf('Sampled output points captured = %d\n', sample_count);

% Extract the true output sequence at the quantizer decision edge. This is
% the sequence used for the sampled-code plot and FFT, rather than every
% dense solver output point.
sampled_fig = figure('Visible', 'on');
tiledlayout(2, 1);

nexttile;
stem(sample_numbers, sampled_code, '.', 'MarkerSize', 8);
xlabel('Sample index');
ylabel('ADC code');
title(sprintf('DT DSM Sampled Output (%d points)', sample_count));
grid on;

nexttile;
plot(sample_numbers, sampled_sum, 'LineWidth', 1.0);
xlabel('Sample index');
ylabel('Summer output (V)');
grid on;

sampled_plot_path = fullfile(cfg.paths.dump_dir, run_cfg.artifact_prefix + "_sampled_output_1024.png");
sampled_fig_path = fullfile(cfg.paths.dump_dir, run_cfg.artifact_prefix + "_sampled_output_1024.fig");
drawnow;
saveas(sampled_fig, sampled_plot_path);
savefig(sampled_fig, sampled_fig_path);
if ~isfile(sampled_plot_path)
    print(sampled_fig, sampled_plot_path, '-dpng', '-r150');
end

fprintf('Saved sampled-output plot to %s\n', sampled_plot_path);
fprintf('Saved sampled-output MATLAB figure to %s\n', sampled_fig_path);

fft_len = sample_count;

% Window the centered output code before the FFT. This script uses a
% coherent input, but the Hann window keeps the diagnostic robust if the
% run configuration is later changed to a non-coherent tone or shorter run.
window = hann(fft_len);
windowed_code = sampled_code_centered(:) .* window(:);
fft_mag = abs(fft(windowed_code));
half_bins = floor(fft_len / 2);
fft_freq_hz = (0:(half_bins - 1)).' * (Fs / fft_len);

% Normalize to the largest plotted FFT bin. This is a quick dBFS-like view
% for architecture debugging, not a calibrated SNR/ENOB measurement.
fft_mag_db = 20 * log10(max(fft_mag(1:half_bins), 1e-12) / max(max(fft_mag(1:half_bins)), 1e-12));

fft_fig = figure('Visible', 'on');
semilogx(fft_freq_hz / 1e6, fft_mag_db, 'LineWidth', 1.2);
xlabel('Frequency (MHz)');
ylabel('Magnitude (dBFS-like)');
title(sprintf('DT DSM Output FFT (%d-point, fin = Fs*11/1024)', fft_len));
grid on;

fft_plot_path = fullfile(cfg.paths.dump_dir, run_cfg.artifact_prefix + "_output_fft_1024.png");
fft_fig_path = fullfile(cfg.paths.dump_dir, run_cfg.artifact_prefix + "_output_fft_1024.fig");
drawnow;
saveas(fft_fig, fft_plot_path);
savefig(fft_fig, fft_fig_path);
if ~isfile(fft_plot_path)
    print(fft_fig, fft_plot_path, '-dpng', '-r150');
end

fprintf('Saved output FFT plot to %s\n', fft_plot_path);
fprintf('Saved output FFT MATLAB figure to %s\n', fft_fig_path);

clear run_cfg;

%% SC DAC event-driven sample
% This script builds a compact sampled-capacitor DAC test using the SAR
% CDAC convention:
%   - during phi1, the top plate is reset to vcm while the capacitor
%     bottom plates sample vin
%   - during phi2, the bit-cap bottom plates switch to vrefp/vrefn based
%     on the code and the dummy capacitor remains at vcm

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
addpath(genpath(fullfile(repo_root, 'analog_soft_cell_library')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 10e6;
N_samples = 24;
Vin_const = 0.60;
nbits = 3;
unit_cap = 1e-12;
bit_caps = SCDacClass.binary_weighted_caps(nbits, unit_cap);
dummy_cap = unit_cap;
vrefp = 1.0;
vrefn = -1.0;
vcm = 0.0;
parasitic_cap = 0.0;

phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.05);

Ts = phi1.get_period();
Tstop = N_samples * Ts;
pts_per_sample = 30;
t_sim = 0:Ts/pts_per_sample:Tstop;

vin_samples = Vin_const * ones(1, N_samples);
code_samples = mod(0:(N_samples - 1), 2^nbits);

vin_plot = zeros(size(t_sim));
code_plot = zeros(size(t_sim));
for k = 1:length(t_sim)
    idx = min(floor(t_sim(k) / Ts) + 1, N_samples);
    vin_plot(k) = vin_samples(idx);
    code_plot(k) = code_samples(idx);
end

vin_ts = timeseries(vin_plot(:), t_sim(:));
vin_ts = setinterpmethod(vin_ts, 'zoh');
code_ts = timeseries(code_plot(:), t_sim(:));
code_ts = setinterpmethod(code_ts, 'zoh');

%% EVENT-DRIVEN REFERENCE
dac_ref = SCDacClass("cdac_ref", bit_caps, phi1, phi2, vrefp, vrefn, ...
    vcm, dummy_cap, parasitic_cap, Vin_const, "", "event");
t_sample = phi1.get_track_time();
t_convert = phi2.get_track_time();

vout_after_sample = zeros(1, N_samples);
vout_after_convert = zeros(1, N_samples);

for n = 1:N_samples
    vout_after_sample(n) = dac_ref.predict_sampled_input(vin_samples(n));
    vout_after_convert(n) = dac_ref.predict_output(vout_after_sample(n), code_samples(n));
end

phi1_plot = zeros(size(t_sim));
phi2_plot = zeros(size(t_sim));
vout_ref_plot = zeros(size(t_sim));
code_norm_plot = code_plot / max(1, (2^nbits - 1));

for k = 1:length(t_sim)
    t_now = t_sim(k);
    cycle_idx = min(floor(t_now / Ts) + 1, N_samples);
    t_local = t_now - (cycle_idx - 1) * Ts;

    phi1_plot(k) = double((t_local >= phi1.phase_offset * Ts) && ...
                          (t_local < phi1.phase_offset * Ts + t_sample));
    phi2_plot(k) = double((t_local >= phi2.phase_offset * Ts) && ...
                          (t_local < phi2.phase_offset * Ts + t_convert));

    if t_local < phi2.phase_offset * Ts
        vout_ref_plot(k) = vcm;
    elseif t_local < phi2.phase_offset * Ts + t_convert
        vout_ref_plot(k) = vout_after_convert(cycle_idx);
    else
        vout_ref_plot(k) = vout_after_convert(cycle_idx);
    end
end

%% BUILD SIMULINK MODEL
update_sc_soft_cell_library();

mymodel = "SC_dac_sample";
try
    open_system(new_system(mymodel));
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

set_param(mymodel, 'Solver', 'ode45');
set_param(mymodel, 'StopTime', num2str(Tstop));
set_param(mymodel, 'MaxStep', num2str(Ts / pts_per_sample));

add_block('simulink/Sources/From Workspace', mymodel + "/vin_src");
set_param(mymodel + "/vin_src", 'VariableName', 'vin_ts');
set_param(mymodel + "/vin_src", 'Position', [40 82 155 108]);

add_block('simulink/Sources/From Workspace', mymodel + "/code_src");
set_param(mymodel + "/code_src", 'VariableName', 'code_ts');
set_param(mymodel + "/code_src", 'Position', [40 142 155 168]);

sc_add_phase_pulse(mymodel, "phi1_gate", phi1, [40 222 150 252]);
sc_add_phase_pulse(mymodel, "phi2_gate", phi2, [40 282 150 312]);

dac1 = SCDacClass("dac1", bit_caps, phi1, phi2, vrefp, vrefn, ...
    vcm, dummy_cap, parasitic_cap, Vin_const, mymodel, "event");
set_param(dac1.get_block_path(), 'Position', [260 102 455 232]);

sc_add_toworkspace(mymodel, "vin_mon", "vin_mon", [210 32 320 62]);
sc_add_toworkspace(mymodel, "code_mon", "code_mon", [210 142 320 172]);
sc_add_toworkspace(mymodel, "vout_mon", "vout_mon", [520 142 635 172]);
sc_add_toworkspace(mymodel, "phi1_mon", "phi1_mon", [210 222 320 252]);
sc_add_toworkspace(mymodel, "phi2_mon", "phi2_mon", [210 282 320 312]);

add_line(mymodel, 'vin_src/1', 'vin_mon/1');
add_line(mymodel, 'code_src/1', 'code_mon/1');
add_line(mymodel, 'vin_src/1', 'dac1/1');
add_line(mymodel, 'code_src/1', 'dac1/2');
add_line(mymodel, 'phi1_gate/1', 'dac1/3');
add_line(mymodel, 'phi2_gate/1', 'dac1/4');
add_line(mymodel, 'dac1/1', 'vout_mon/1');
add_line(mymodel, 'phi1_gate/1', 'phi1_mon/1');
add_line(mymodel, 'phi2_gate/1', 'phi2_mon/1');

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel, fullfile(repo_root, "models", mymodel + ".slx"));

%% RUN
simout = sim(mymodel, ...
    'StopTime', num2str(Tstop), ...
    'OutputOption', 'SpecifiedOutputTimes', ...
    'OutputTimes', 't_sim');

vout_data = simout.get('vout_mon');
phi1_data = simout.get('phi1_mon');
phi2_data = simout.get('phi2_mon');
t_out = vout_data.time;
vout_sim = vout_data.signals.values;
phi1_sim = phi1_data.signals.values;
phi2_sim = phi2_data.signals.values;

%% PLOT
fig = figure('Visible', 'on');
yyaxis left;
hold on;
stairs(t_sim, vin_plot, 'LineWidth', 1.2);
plot(t_sim, vout_ref_plot, '--', 'LineWidth', 1.2);
plot(t_out, vout_sim, 'LineWidth', 1.5);
xlabel('Time (s)');
ylabel('Voltage (V)');

yyaxis right;
stairs(t_sim, code_norm_plot, ':', 'LineWidth', 1.0);
stairs(t_out, phi1_sim, '-.', 'LineWidth', 1.0);
stairs(t_out, phi2_sim, '-', 'LineWidth', 1.0);
ylabel('Normalized code / phase');
ylim([-0.05 1.05]);

title('SAR-Convention SC DAC Sample with Constant Input and Code Ramp');
legend('Input constant', 'DAC reference', 'DAC Simulink', 'Code / full-scale', 'phi1', 'phi2', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_dac_sample_response.png');
fig_path = fullfile(cfg.paths.dump_dir, 'sc_dac_sample_response.fig');
drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "models", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
fprintf('DAC total cap = %0.3e F\n', dac_ref.get_total_cap());
fprintf('DAC normalized weights = %s\n', mat2str(dac_ref.get_normalized_weights(), 4));
fprintf('Dummy cap = %0.3e F\n', dummy_cap);

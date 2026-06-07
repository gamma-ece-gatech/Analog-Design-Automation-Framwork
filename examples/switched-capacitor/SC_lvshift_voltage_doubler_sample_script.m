%% Switched-capacitor voltage doubler using SCLVShiftClass
% This sample uses SCLVShiftClass as an ideal flying-capacitor level
% shifter:
%   - phi1 stores Vin across the capacitor using VA_set = 0 and VB_set = Vin
%   - phi2 connects terminal A to Vin and predicts VB = Vin + Vin
%
% The script builds:
%   1. a code-level event-driven reference trajectory
%   2. a compact Simulink sketch using the same SCLVShiftClass block

clear; clc; fclose('all');

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
addpath(genpath(fullfile(repo_root, 'analog_soft_cell_library')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 5e6;
N_cycles = 28;
Cfly = 1.0e-12;
VA_set = 0.0;

Vin_start = 0.35;
Vin_stop = 0.90;
pts_per_cycle = 80;

phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.04);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.04);

Ts = phi1.get_period();
Tstop = N_cycles * Ts;
t_step = Ts / pts_per_cycle;
t_sim = 0:t_step:(Tstop - t_step);

vin_cycle_values = linspace(Vin_start, Vin_stop, N_cycles);

%% EVENT-DRIVEN VOLTAGE DOUBLER MODEL
lv = SCLVShiftClass("lv_doubler", Cfly, phi1, phi2, "");

stored_delta = zeros(1, N_cycles);
vout_cycle = zeros(1, N_cycles);

for n = 1:N_cycles
    Vin = vin_cycle_values(n);

    VA_phi1 = VA_set;
    VB_set = Vin;
    VA_phi2 = Vin;

    [vout_cycle(n), stored_delta(n)] = ...
        lv.predict_cycle(VA_phi1, VB_set, VA_phi2, VA_set);
end

vin_plot = zeros(size(t_sim));
vout_plot = zeros(size(t_sim));
vcap_plot = zeros(size(t_sim));
phi1_plot = zeros(size(t_sim));
phi2_plot = zeros(size(t_sim));

t_phi1 = phi1.get_track_time();
t_phi2 = phi2.get_track_time();
phi1_start = phi1.phase_offset * Ts;
phi2_start = phi2.phase_offset * Ts;
phi1_end = phi1_start + t_phi1;
phi2_end = phi2_start + t_phi2;
edge_tol = t_step / 1000;

for k = 1:length(t_sim)
    cycle_idx = min(floor(t_sim(k) / Ts) + 1, N_cycles);
    t_local = t_sim(k) - (cycle_idx - 1) * Ts;

    Vin = vin_cycle_values(cycle_idx);
    vin_plot(k) = Vin;

    phi1_plot(k) = double((t_local >= phi1_start - edge_tol) && (t_local < phi1_end - edge_tol));
    phi2_plot(k) = double((t_local >= phi2_start - edge_tol) && (t_local < phi2_end - edge_tol));

    if t_local < phi1_end - edge_tol
        vcap_plot(k) = stored_delta(cycle_idx);
        vout_plot(k) = Vin;
    elseif t_local < phi2_start - edge_tol
        vcap_plot(k) = stored_delta(cycle_idx);
        vout_plot(k) = Vin;
    elseif t_local < phi2_end - edge_tol
        vcap_plot(k) = stored_delta(cycle_idx);
        vout_plot(k) = vout_cycle(cycle_idx);
    else
        vcap_plot(k) = stored_delta(cycle_idx);
        vout_plot(k) = vout_cycle(cycle_idx);
    end
end

ideal_doubling_error = vout_cycle - 2 * vin_cycle_values;
max_abs_error = max(abs(ideal_doubling_error));

vin_ts = timeseries(vin_plot(:), t_sim(:));
vin_ts = setinterpmethod(vin_ts, 'zoh');

%% BUILD SIMULINK MODEL
update_sc_soft_cell_library();

mymodel = "SC_lvshift_voltage_doubler_sample";
try
    open_system(new_system(mymodel));
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

set_param(mymodel, 'Solver', 'ode45');
set_param(mymodel, 'StopTime', num2str(Tstop));
set_param(mymodel, 'MaxStep', num2str(Ts / pts_per_cycle));

add_block('simulink/Sources/From Workspace', mymodel + "/vin_src");
set_param(mymodel + "/vin_src", 'VariableName', 'vin_ts');
set_param(mymodel + "/vin_src", 'Position', [45 80 160 110]);

add_block('simulink/Sources/Constant', mymodel + "/zero_src");
set_param(mymodel + "/zero_src", 'Value', num2str(VA_set));
set_param(mymodel + "/zero_src", 'Position', [45 150 95 180]);

sc_add_phase_pulse(mymodel, "phi1_gate", phi1, [45 225 155 255]);
sc_add_phase_pulse(mymodel, "phi2_gate", phi2, [45 285 155 315]);

lv_sim = SCLVShiftClass("lv_doubler", Cfly, phi1, phi2, mymodel);
set_param(lv_sim.get_block_path(), 'Position', [290 105 520 280]);

sc_add_toworkspace(mymodel, "vin_mon", "vin_mon", [610 65 720 95]);
sc_add_toworkspace(mymodel, "vout_mon", "vout_mon", [610 125 720 155]);
sc_add_toworkspace(mymodel, "stored_delta_mon", "stored_delta_mon", [610 185 750 215]);
sc_add_toworkspace(mymodel, "phi1_mon", "phi1_mon", [210 225 320 255]);
sc_add_toworkspace(mymodel, "phi2_mon", "phi2_mon", [210 285 320 315]);

add_line(mymodel, 'vin_src/1', 'lv_doubler/1');
add_line(mymodel, 'zero_src/1', 'lv_doubler/2');
add_line(mymodel, 'vin_src/1', 'lv_doubler/3');
add_line(mymodel, 'phi1_gate/1', 'lv_doubler/4');
add_line(mymodel, 'phi2_gate/1', 'lv_doubler/5');

add_line(mymodel, 'vin_src/1', 'vin_mon/1');
add_line(mymodel, 'lv_doubler/1', 'vout_mon/1');
add_line(mymodel, 'lv_doubler/2', 'stored_delta_mon/1');
add_line(mymodel, 'phi1_gate/1', 'phi1_mon/1');
add_line(mymodel, 'phi2_gate/1', 'phi2_mon/1');

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel, fullfile(repo_root, "examples", "switched-capacitor", mymodel + ".slx"));

%% RUN SIMULINK MODEL
simout = sim(mymodel, ...
    'StopTime', num2str(Tstop), ...
    'OutputOption', 'SpecifiedOutputTimes', ...
    'OutputTimes', 't_sim');

vout_data = simout.get('vout_mon');
stored_delta_data = simout.get('stored_delta_mon');
phi1_data = simout.get('phi1_mon');
phi2_data = simout.get('phi2_mon');

t_out = vout_data.time;
vout_sim = vout_data.signals.values;
stored_delta_sim = stored_delta_data.signals.values;
phi1_sim = phi1_data.signals.values;
phi2_sim = phi2_data.signals.values;

vout_ref_at_sim = interp1(t_sim(:), vout_plot(:), t_out(:), 'nearest', 'extrap');
t_local_out = t_out(:) - floor(t_out(:) / Ts) * Ts;
boundary_distance = min([ ...
    abs(t_local_out), ...
    abs(t_local_out - phi1_end), ...
    abs(t_local_out - phi2_start), ...
    abs(t_local_out - phi2_end), ...
    abs(t_local_out - Ts)], [], 2);
stable_error_mask = (t_out(:) <= t_sim(end) + edge_tol) & (boundary_distance > t_step / 2);
max_abs_sim_error = max(abs(vout_sim(stable_error_mask) - vout_ref_at_sim(stable_error_mask)));

%% PLOT
fig = figure('Visible', 'on');
tiledlayout(3, 1);

nexttile;
stairs(t_sim, vin_plot, 'LineWidth', 1.3);
ylabel('Vin (V)');
title('SCLVShiftClass Voltage Doubler');
grid on;

nexttile;
hold on;
stairs(t_sim, vcap_plot, 'LineWidth', 1.3);
stairs(t_out, stored_delta_sim, '--', 'LineWidth', 1.1);
ylabel('Stored \DeltaV (V)');
legend('Reference', 'Simulink', 'Location', 'best');
grid on;
hold off;

nexttile;
yyaxis left;
hold on;
stairs(t_sim, vout_plot, 'LineWidth', 1.5);
stairs(t_sim, 2 * vin_plot, '--', 'LineWidth', 1.1);
plot(t_out, vout_sim, ':', 'LineWidth', 1.8);
ylabel('Vout (V)');

yyaxis right;
stairs(t_out, phi1_sim, ':', 'LineWidth', 1.0);
stairs(t_out, phi2_sim, '-.', 'LineWidth', 1.0);
ylabel('Clock Phase');
ylim([-0.05 1.05]);
xlabel('Time (s)');
legend('Reference output', '2*Vin reference', 'Simulink output', 'phi1', 'phi2', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_lvshift_voltage_doubler_response.png');
fig_path = fullfile(cfg.paths.dump_dir, 'sc_lvshift_voltage_doubler_response.fig');
results_path = fullfile(cfg.paths.dump_dir, 'sc_lvshift_voltage_doubler_results.mat');

drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

save(results_path, ...
    'Fs', 'N_cycles', 'Cfly', 'VA_set', 'vin_cycle_values', ...
    'stored_delta', 'vout_cycle', 'ideal_doubling_error', 'max_abs_error', ...
    't_out', 'vout_sim', 'stored_delta_sim', 'max_abs_sim_error');

fprintf('SCLVShiftClass voltage doubler max absolute error vs 2*Vin = %.3g V\n', max_abs_error);
fprintf('Simulink max absolute error vs event reference = %.3g V\n', max_abs_sim_error);
fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "examples", "switched-capacitor", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
fprintf('Saved results to %s\n', results_path);

%% SC mixed delayed/non-delayed summing stage sample
% This script exercises SCFBSumClass with multiple Cs where one capacitor
% samples in phi1 and another is reset in phi1 then driven live in phi2.

clear; clc; fclose('all');

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
addpath(genpath(fullfile(repo_root, 'analog_soft_cell_library')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 10e6;
N_cycles = 18;
Cs = [1.0 0.8] * 1e-12;
Cf = 2.2e-12;
CL = 1.8e-12;
vcm = 0.0;
input_signs = [1 1];
operation_modes = ["delayed" "non_delayed"];
sampling_topology = "bottom_plate";
reset_feedback_each_phi1 = true;
ota_gm = 100e-6;
ota_rout = 100e3;

phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.05);
Ts = phi1.get_period();
Tstop = N_cycles * Ts;
pts_per_cycle = 80;
t_sim = 0:Ts/pts_per_cycle:Tstop;

delayed_cycle_values = linspace(-0.22, 0.30, N_cycles);
vin_delayed = zeros(size(t_sim));
for k = 1:length(t_sim)
    idx = min(floor(t_sim(k) / Ts) + 1, N_cycles);
    vin_delayed(k) = delayed_cycle_values(idx);
end
vin_live = 0.40 * sin(2 * pi * (Fs / 11) * t_sim) + 0.05;
vin_matrix = [vin_delayed(:) vin_live(:)];
vin_ts = timeseries(vin_matrix, t_sim(:));
vin_ts = setinterpmethod(vin_ts, 'linear');

%% REFERENCE
ota_ref = IdealGmClass("ota_scfb_mixed_ideal", ota_gm, ota_rout, CL, "");
ota_eq = SCOTAEquivalent.from_ideal_gm(ota_ref, vcm);
scfb_ref = SCFBSumClass("scfb_ref_mixed", ota_eq, Cs, Cf, CL, phi1, phi2, ...
    vcm, reset_feedback_each_phi1, "", "event", "tf", input_signs, sampling_topology, operation_modes);

t_phi1 = phi1.get_track_time();
t_phi2 = phi2.get_track_time();
phi1_start = phi1.phase_offset * Ts;
phi2_start = phi2.phase_offset * Ts;
phi1_end = phi1_start + t_phi1;
phi2_end = phi2_start + t_phi2;

phi1_plot = zeros(size(t_sim));
phi2_plot = zeros(size(t_sim));
vout_ref_plot = zeros(size(t_sim));
sampled_delayed_value = vin_delayed(1);
vprev = vcm;
last_cycle_idx = 1;

for k = 1:length(t_sim)
    t_now = t_sim(k);
    cycle_idx = min(floor(t_now / Ts) + 1, N_cycles);
    t_local = t_now - (cycle_idx - 1) * Ts;

    if cycle_idx ~= last_cycle_idx
        vprev = vout_ref_plot(k - 1);
        last_cycle_idx = cycle_idx;
    end

    phi1_plot(k) = double((t_local >= phi1_start) && (t_local < phi1_end));
    phi2_plot(k) = double((t_local >= phi2_start) && (t_local < phi2_end));

    if t_local < phi1_end
        sampled_delayed_value = vin_delayed(k);
        vout_ref_plot(k) = scfb_ref.predict_phi1_output(vprev);
    elseif t_local < phi2_start
        vout_ref_plot(k) = scfb_ref.predict_phi1_output(vprev);
    elseif t_local < phi2_end
        vin_spec = struct( ...
            'phi1_sampled', [sampled_delayed_value vcm], ...
            'phi2_live', [sampled_delayed_value vin_live(k)]);
        vout_ref_plot(k) = scfb_ref.predict_phi2_output_at_time(vin_spec, vprev, t_local - phi2_start);
    else
        vin_spec = struct( ...
            'phi1_sampled', [sampled_delayed_value vcm], ...
            'phi2_live', [sampled_delayed_value vin_live(k)]);
        vout_ref_plot(k) = scfb_ref.predict_phi2_output(vin_spec, vprev);
    end
end

%% BUILD SIMULINK MODEL
update_sc_soft_cell_library();

mymodel = "SC_sum_mixed_delay_modes_sample";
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
set_param(mymodel + "/vin_src", 'Position', [40 82 155 108]);

sc_add_phase_pulse(mymodel, "phi1_gate", phi1, [40 182 150 212]);
sc_add_phase_pulse(mymodel, "phi2_gate", phi2, [40 242 150 272]);

scfb1 = SCFBSumClass("scfb1", ota_eq, Cs, Cf, CL, phi1, phi2, ...
    vcm, reset_feedback_each_phi1, mymodel, "event", "tf", input_signs, sampling_topology, operation_modes);
set_param(scfb1.get_block_path(), 'Position', [260 102 500 232]);

sc_add_toworkspace(mymodel, "vin_mon", "vin_mon", [210 42 320 72]);
sc_add_toworkspace(mymodel, "vout_mon", "vout_mon", [560 142 675 172]);
sc_add_toworkspace(mymodel, "phi1_mon", "phi1_mon", [210 182 320 212]);
sc_add_toworkspace(mymodel, "phi2_mon", "phi2_mon", [210 242 320 272]);

add_line(mymodel, 'vin_src/1', 'vin_mon/1');
add_line(mymodel, 'vin_src/1', 'scfb1/1');
add_line(mymodel, 'phi1_gate/1', 'scfb1/2');
add_line(mymodel, 'phi2_gate/1', 'scfb1/3');
add_line(mymodel, 'scfb1/1', 'vout_mon/1');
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
tiledlayout(3, 1);

nexttile;
plot(t_sim, vin_delayed, 'LineWidth', 1.2);
ylabel('V delayed (V)');
title('Mixed Delayed / Non-Delayed SCFBSum Inputs');
grid on;

nexttile;
plot(t_sim, vin_live, 'LineWidth', 1.2);
ylabel('V live (V)');
grid on;

nexttile;
yyaxis left;
hold on;
plot(t_sim, vout_ref_plot, '--', 'LineWidth', 1.2);
plot(t_out, vout_sim, 'LineWidth', 1.5);
ylabel('Vout (V)');
yyaxis right;
stairs(t_out, phi1_sim, '-.', 'LineWidth', 1.0);
stairs(t_out, phi2_sim, '-', 'LineWidth', 1.0);
ylabel('Phase');
ylim([-0.05 1.05]);
xlabel('Time (s)');
legend('Analytical reference', 'SCFBSum Simulink', 'phi1', 'phi2', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_sum_mixed_delay_modes_response.png');
fig_path = fullfile(cfg.paths.dump_dir, 'sc_sum_mixed_delay_modes_response.fig');
drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "models", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
fprintf('Operation modes = [%s, %s]\n', operation_modes(1), operation_modes(2));
fprintf('Closed-loop gains = [%0.4f, %0.4f] V/V\n', scfb_ref.get_closed_loop_gain());

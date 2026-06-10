%% SC non-delayed switched-capacitor gain stage sample
% This script exercises SCFBSumClass in non-delayed mode. phi1 resets Cs,
% then phi2 connects the live input to the OTA/Cf loop so the output
% evolves continuously during phi2 instead of only updating at the phase end.

clear; clc; fclose('all');

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
addpath(genpath(fullfile(repo_root, 'analog_soft_cell_library')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 10e6;
N_cycles = 20;
Cs = 1e-12;
Cf = 2e-12;
CL = 1.8e-12;
vcm = 0.0;
reset_feedback_each_phi1 = true;
sampling_topology = "bottom_plate";
operation_mode = "non_delayed";
ota_gm = 100e-6;
ota_rout = 100e3;

phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.05);
Ts = phi1.get_period();
Tstop = N_cycles * Ts;
pts_per_cycle = 80;
t_sim = 0:Ts/pts_per_cycle:Tstop;

fin = Fs / 11;
vin_plot = 0.45 * sin(2 * pi * fin * t_sim) + 0.10;
vin_ts = timeseries(vin_plot(:), t_sim(:));
vin_ts = setinterpmethod(vin_ts, 'linear');

%% REFERENCE
ota_ref = IdealGmClass("ota_sha_nd_ideal", ota_gm, ota_rout, CL, "");
ota_eq = SCOTAEquivalent.from_ideal_gm(ota_ref, vcm);
sha_ref = SCFBSumClass("sha_ref_non_delayed", ota_eq, Cs, Cf, CL, phi1, phi2, ...
    vcm, reset_feedback_each_phi1, "", "event", "tf", 1, sampling_topology, operation_mode);

t_phi1 = phi1.get_track_time();
t_phi2 = phi2.get_track_time();
phi1_start = phi1.phase_offset * Ts;
phi2_start = phi2.phase_offset * Ts;
phi1_end = phi1_start + t_phi1;
phi2_end = phi2_start + t_phi2;

phi1_plot = zeros(size(t_sim));
phi2_plot = zeros(size(t_sim));
vout_ref_plot = zeros(size(t_sim));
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
        vout_ref_plot(k) = sha_ref.predict_phi1_output(vprev);
    elseif t_local < phi2_start
        vout_ref_plot(k) = sha_ref.predict_phi1_output(vprev);
    elseif t_local < phi2_end
        vout_ref_plot(k) = sha_ref.predict_phi2_output_at_time(vin_plot(k), vprev, t_local - phi2_start);
    else
        vout_ref_plot(k) = sha_ref.predict_phi2_output(vin_plot(k), vprev);
    end
end

%% BUILD SIMULINK MODEL
update_sc_soft_cell_library();

mymodel = "SC_sha_non_delayed_sample";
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

sha1 = SCFBSumClass("sha1", ota_eq, Cs, Cf, CL, phi1, phi2, ...
    vcm, reset_feedback_each_phi1, mymodel, "event", "tf", 1, sampling_topology, operation_mode);
set_param(sha1.get_block_path(), 'Position', [260 102 470 232]);

sc_add_toworkspace(mymodel, "vin_mon", "vin_mon", [210 42 320 72]);
sc_add_toworkspace(mymodel, "vout_mon", "vout_mon", [530 142 645 172]);
sc_add_toworkspace(mymodel, "phi1_mon", "phi1_mon", [210 182 320 212]);
sc_add_toworkspace(mymodel, "phi2_mon", "phi2_mon", [210 242 320 272]);

add_line(mymodel, 'vin_src/1', 'vin_mon/1');
add_line(mymodel, 'vin_src/1', 'sha1/1');
add_line(mymodel, 'phi1_gate/1', 'sha1/2');
add_line(mymodel, 'phi2_gate/1', 'sha1/3');
add_line(mymodel, 'sha1/1', 'vout_mon/1');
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
plot(t_sim, vin_plot, 'LineWidth', 1.2);
plot(t_sim, vout_ref_plot, '--', 'LineWidth', 1.2);
plot(t_out, vout_sim, 'LineWidth', 1.5);
xlabel('Time (s)');
ylabel('Voltage (V)');

yyaxis right;
stairs(t_out, phi1_sim, '-.', 'LineWidth', 1.0);
stairs(t_out, phi2_sim, '-', 'LineWidth', 1.0);
ylabel('Phase');
ylim([-0.05 1.05]);

title('SC Non-Delayed Gain Stage with Continuous Phi2 Output');
legend('Input', 'Analytical reference', 'SCFBSum Simulink', 'phi1', 'phi2', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_sha_non_delayed_response.png');
fig_path = fullfile(cfg.paths.dump_dir, 'sc_sha_non_delayed_response.fig');
drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "models", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
fprintf('Operation mode = %s\n', operation_mode);
fprintf('Sampling topology = %s\n', sampling_topology);
fprintf('Phi2 settling tau = %0.3e s\n', sha_ref.estimate_phi2_settling_tau());
fprintf('Ideal closed-loop gain = %0.4f V/V\n', sha_ref.get_closed_loop_gain());

%% SC sample-and-hold amplifier event-driven sample
% This script builds a compact switched-capacitor sample-and-hold amplifier
% using SCFBSumClass. phi1 samples the input on Cs while resetting Cf, and
% phi2 transfers the sampled charge to Cf around an ideal OTA virtual node.

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
addpath(genpath(fullfile(repo_root, 'analog_soft_cell_library')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 10e6;
N_samples = 20;
Vin_start = 0.10;
Vin_stop = 0.80;
Cs = 1e-12;
Cf = 2e-12;
CL = 1.8e-12;
vcm = 0.0;
reset_feedback_each_phi1 = true;
sampling_topology = "bottom_plate";
ota_gm = 100e-6;
ota_rout = 100e3;

phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.05);
Ts = phi1.get_period();
Tstop = N_samples * Ts;
pts_per_sample = 30;
t_sim = 0:Ts/pts_per_sample:Tstop;

vin_samples = linspace(Vin_start, Vin_stop, N_samples);
vin_plot = zeros(size(t_sim));
for k = 1:length(t_sim)
    idx = min(floor(t_sim(k) / Ts) + 1, N_samples);
    vin_plot(k) = vin_samples(idx);
end

vin_ts = timeseries(vin_plot(:), t_sim(:));
vin_ts = setinterpmethod(vin_ts, 'zoh');

%% EVENT-DRIVEN REFERENCE
ota_ref = IdealGmClass("ota_sha_ideal", ota_gm, ota_rout, CL, "");
ota_eq = SCOTAEquivalent.from_ideal_gm(ota_ref, vcm);
sha_ref_top = SCFBSumClass("sha_ref_top", ota_eq, Cs, Cf, CL, phi1, phi2, ...
    vcm, reset_feedback_each_phi1, "", "event", "tf", 1, "top_plate");
sha_ref_dom = SCFBSumClass("sha_ref_dom", ota_eq, Cs, Cf, CL, phi1, phi2, ...
    vcm, reset_feedback_each_phi1, "", "event", "dominant_pole", 1, sampling_topology);
sha_ref_tf = SCFBSumClass("sha_ref_tf", ota_eq, Cs, Cf, CL, phi1, phi2, ...
    vcm, reset_feedback_each_phi1, "", "event", "tf", 1, sampling_topology);

vphi1 = zeros(1, N_samples);
vphi2_target = zeros(1, N_samples);
vphi2_dom = zeros(1, N_samples);
vphi2_tf = zeros(1, N_samples);
vphi2_top_tf = zeros(1, N_samples);
vprev = vcm;
vprev_tf = vcm;
vprev_top_tf = vcm;
for n = 1:N_samples
    vphi1(n) = sha_ref_dom.predict_phi1_output(vprev);
    vphi2_target(n) = sha_ref_dom.predict_phi2_target_output(vin_samples(n), vprev);
    vphi2_dom(n) = sha_ref_dom.predict_phi2_output(vin_samples(n), vprev);
    vphi2_tf(n) = sha_ref_tf.predict_phi2_output(vin_samples(n), vprev_tf);
    vphi2_top_tf(n) = sha_ref_top.predict_phi2_output(vin_samples(n), vprev_top_tf);
    vprev = vphi2_dom(n);
    vprev_tf = vphi2_tf(n);
    vprev_top_tf = vphi2_top_tf(n);
end

max_top_bottom_sum_error = max(abs(vphi2_tf + vphi2_top_tf));
assert(max_top_bottom_sum_error < 1e-12, ...
    'SC SHA bottom-plate mode did not produce the expected sign inversion; max summed error = %g V.', ...
    max_top_bottom_sum_error);

t_phi1 = phi1.get_track_time();
t_phi2 = phi2.get_track_time();
phi1_plot = zeros(size(t_sim));
phi2_plot = zeros(size(t_sim));
vout_dom_plot = zeros(size(t_sim));
vout_target_plot = zeros(size(t_sim));
vout_tf_plot = zeros(size(t_sim));

for k = 1:length(t_sim)
    t_now = t_sim(k);
    cycle_idx = min(floor(t_now / Ts) + 1, N_samples);
    t_local = t_now - (cycle_idx - 1) * Ts;

    phi1_plot(k) = double((t_local >= phi1.phase_offset * Ts) && ...
                          (t_local < phi1.phase_offset * Ts + t_phi1));
    phi2_plot(k) = double((t_local >= phi2.phase_offset * Ts) && ...
                          (t_local < phi2.phase_offset * Ts + t_phi2));

    if t_local < phi1.phase_offset * Ts + t_phi1
        if cycle_idx == 1
            vout_dom_plot(k) = vcm;
            vout_target_plot(k) = vcm;
            vout_tf_plot(k) = vcm;
        else
            vout_dom_plot(k) = vphi2_dom(cycle_idx - 1);
            vout_target_plot(k) = vphi2_target(cycle_idx - 1);
            vout_tf_plot(k) = vphi2_tf(cycle_idx - 1);
        end
    elseif t_local < phi2.phase_offset * Ts + t_phi2
        vout_dom_plot(k) = vphi1(cycle_idx);
        vout_target_plot(k) = vphi2_target(cycle_idx);
        vout_tf_plot(k) = vphi1(cycle_idx);
    else
        vout_dom_plot(k) = vphi2_dom(cycle_idx);
        vout_target_plot(k) = vphi2_target(cycle_idx);
        vout_tf_plot(k) = vphi2_tf(cycle_idx);
    end
end

%% BUILD SIMULINK MODEL
update_sc_soft_cell_library();

mymodel = "SC_sha_sample";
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

sc_add_phase_pulse(mymodel, "phi1_gate", phi1, [40 182 150 212]);
sc_add_phase_pulse(mymodel, "phi2_gate", phi2, [40 242 150 272]);

sha1 = SCFBSumClass("sha1", ota_eq, Cs, Cf, CL, phi1, phi2, ...
    vcm, reset_feedback_each_phi1, mymodel, "event", "tf", 1, sampling_topology);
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
stairs(t_sim, vin_plot, 'LineWidth', 1.2);
plot(t_sim, vout_target_plot, '-.', 'LineWidth', 1.1);
plot(t_sim, vout_dom_plot, '--', 'LineWidth', 1.1);
plot(t_sim, vout_tf_plot, '--', 'LineWidth', 1.2);
plot(t_out, vout_sim, 'LineWidth', 1.5);
xlabel('Time (s)');
ylabel('Voltage (V)');

yyaxis right;
stairs(t_out, phi1_sim, '-.', 'LineWidth', 1.0);
stairs(t_out, phi2_sim, '-', 'LineWidth', 1.0);
ylabel('Phase');
ylim([-0.05 1.05]);

title('SC Sample-and-Hold Amplifier with Finite Phi2 Settling');
legend('Input staircase', 'Phi2 target', 'Dominant-pole reference', 'TF-based reference', 'SHA Simulink', 'phi1', 'phi2', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_sha_sample_response.png');
fig_path = fullfile(cfg.paths.dump_dir, 'sc_sha_sample_response.fig');
drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "models", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
fprintf('OTA DC gain = %0.4f V/V\n', sha_ref_tf.get_ota_dc_gain());
fprintf('Phi2 feedback factor = %0.4f\n', sha_ref_tf.get_phi2_feedback_factor());
fprintf('Phi2 settling tau = %0.3e s\n', sha_ref_tf.estimate_phi2_settling_tau());
fprintf('Dominant-pole settling alpha = %0.4f\n', sha_ref_dom.estimate_phi2_settling_alpha());
fprintf('TF-based settling alpha = %0.4f\n', sha_ref_tf.estimate_phi2_settling_alpha());
fprintf('Ideal SHA closed-loop gain = %0.4f V/V\n', sha_ref_tf.get_closed_loop_gain());
fprintf('Top-plate SHA closed-loop gain = %0.4f V/V\n', sha_ref_top.get_closed_loop_gain());
fprintf('Feedback reset each phi1 = %d\n', reset_feedback_each_phi1);
fprintf('Sampling topology under test = %s\n', sampling_topology);
fprintf('Max top-plus-bottom TF reference error = %0.3e V\n', max_top_bottom_sum_error);

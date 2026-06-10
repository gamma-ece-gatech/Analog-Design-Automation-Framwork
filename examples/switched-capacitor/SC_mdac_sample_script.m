%% SC MDAC residue-amplifier event-driven sample
% This script builds a compact switched-capacitor MDAC using SCMdacClass.
% phi1 bottom-plate samples the input onto the capacitor array, then phi2
% drives the opposite plates with a digital code to generate the residue:
%
%   Vout_ideal = G * (Vin - VDAC)
%
% Finite OTA DC gain creates static gain error, and finite phi2 settling
% creates dynamic residue-settling error.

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
Vin_start = -0.30;
Vin_stop = 0.75;
nbits = 2;
unit_cap = 1e-12;
sample_caps = SCMdacClass.binary_weighted_caps(nbits, unit_cap);
Cf = sum(sample_caps) / 2; % ideal residue gain of 2 V/V
CL = 1.8e-12;
Cpar_in = 0;
vrefp = 0.5;
vrefn = -0.5;
vcm = 0.0;
reset_feedback_each_phi1 = true;
ota_gm = 100e-6;
ota_rout = 100e3;

phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.05);
Ts = phi1.get_period();
Tstop = N_samples * Ts;
pts_per_sample = 30;
t_sim = 0:Ts/pts_per_sample:Tstop;

vin_samples = linspace(Vin_start, Vin_stop, N_samples);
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
ota_ref = IdealGmClass("ota_mdac_ideal", ota_gm, ota_rout, CL, "");
ota_eq = SCOTAEquivalent.from_ideal_gm(ota_ref, vcm);
mdac_ref_dom = SCMdacClass("mdac_ref_dom", ota_eq, sample_caps, Cf, CL, ...
    phi1, phi2, vrefp, vrefn, vcm, Cpar_in, vcm, "", "event", "dominant_pole", reset_feedback_each_phi1);
mdac_ref_tf = SCMdacClass("mdac_ref_tf", ota_eq, sample_caps, Cf, CL, ...
    phi1, phi2, vrefp, vrefn, vcm, Cpar_in, vcm, "", "event", "tf", reset_feedback_each_phi1);

vphi1 = zeros(1, N_samples);
vdac_ref = zeros(1, N_samples);
vres_ideal = zeros(1, N_samples);
vphi2_target = zeros(1, N_samples);
vphi2_dom = zeros(1, N_samples);
vphi2_tf = zeros(1, N_samples);
vprev = vcm;
vprev_tf = vcm;
for n = 1:N_samples
    vphi1(n) = mdac_ref_dom.predict_phi1_output(vprev);
    vdac_ref(n) = mdac_ref_dom.predict_vdac(code_samples(n));
    vres_ideal(n) = mdac_ref_dom.predict_ideal_residue(vin_samples(n), code_samples(n));
    vphi2_target(n) = mdac_ref_dom.predict_phi2_target_output(vin_samples(n), code_samples(n), vprev);
    vphi2_dom(n) = mdac_ref_dom.predict_phi2_output(vin_samples(n), code_samples(n), vprev);
    vphi2_tf(n) = mdac_ref_tf.predict_phi2_output(vin_samples(n), code_samples(n), vprev_tf);
    vprev = vphi2_dom(n);
    vprev_tf = vphi2_tf(n);
end

t_phi1 = phi1.get_track_time();
t_phi2 = phi2.get_track_time();
phi1_plot = zeros(size(t_sim));
phi2_plot = zeros(size(t_sim));
vout_dom_plot = zeros(size(t_sim));
vout_target_plot = zeros(size(t_sim));
vout_tf_plot = zeros(size(t_sim));
vdac_plot = zeros(size(t_sim));
vres_ideal_plot = zeros(size(t_sim));

for k = 1:length(t_sim)
    t_now = t_sim(k);
    cycle_idx = min(floor(t_now / Ts) + 1, N_samples);
    t_local = t_now - (cycle_idx - 1) * Ts;

    phi1_plot(k) = double((t_local >= phi1.phase_offset * Ts) && ...
                          (t_local < phi1.phase_offset * Ts + t_phi1));
    phi2_plot(k) = double((t_local >= phi2.phase_offset * Ts) && ...
                          (t_local < phi2.phase_offset * Ts + t_phi2));
    vdac_plot(k) = vdac_ref(cycle_idx);
    vres_ideal_plot(k) = vres_ideal(cycle_idx);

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

mymodel = "SC_mdac_sample";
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

sc_add_phase_pulse(mymodel, "phi1_gate", phi1, [40 232 150 262]);
sc_add_phase_pulse(mymodel, "phi2_gate", phi2, [40 292 150 322]);

mdac1 = SCMdacClass("mdac1", ota_eq, sample_caps, Cf, CL, ...
    phi1, phi2, vrefp, vrefn, vcm, Cpar_in, vcm, mymodel, "event", "tf", reset_feedback_each_phi1);
set_param(mdac1.get_block_path(), 'Position', [260 92 500 272]);

sc_add_toworkspace(mymodel, "vin_mon", "vin_mon", [210 32 320 62]);
sc_add_toworkspace(mymodel, "code_mon", "code_mon", [210 142 320 172]);
sc_add_toworkspace(mymodel, "vout_mon", "vout_mon", [560 152 675 182]);
sc_add_toworkspace(mymodel, "phi1_mon", "phi1_mon", [210 232 320 262]);
sc_add_toworkspace(mymodel, "phi2_mon", "phi2_mon", [210 292 320 322]);

add_line(mymodel, 'vin_src/1', 'vin_mon/1');
add_line(mymodel, 'code_src/1', 'code_mon/1');
add_line(mymodel, 'vin_src/1', 'mdac1/1');
add_line(mymodel, 'code_src/1', 'mdac1/2');
add_line(mymodel, 'phi1_gate/1', 'mdac1/3');
add_line(mymodel, 'phi2_gate/1', 'mdac1/4');
add_line(mymodel, 'mdac1/1', 'vout_mon/1');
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
stairs(t_sim, vin_plot, 'LineWidth', 1.1);
stairs(t_sim, vdac_plot, ':', 'LineWidth', 1.1);
plot(t_sim, vres_ideal_plot, '-.', 'LineWidth', 1.1);
plot(t_sim, vout_target_plot, '-', 'LineWidth', 1.1);
plot(t_sim, vout_tf_plot, '--', 'LineWidth', 1.2);
plot(t_out, vout_sim, 'LineWidth', 1.5);
xlabel('Time (s)');
ylabel('Voltage (V)');

yyaxis right;
stairs(t_sim, code_plot / max(1, 2^nbits - 1), ':', 'LineWidth', 1.0);
stairs(t_out, phi1_sim, '-.', 'LineWidth', 1.0);
stairs(t_out, phi2_sim, '-', 'LineWidth', 1.0);
ylabel('Normalized code / phase');
ylim([-0.05 1.05]);

title('SC MDAC Residue Amplifier with Static and Dynamic Error');
legend('Input staircase', 'VDAC', 'Ideal residue', 'Static-gain target', 'TF reference', 'MDAC Simulink', 'Code / full-scale', 'phi1', 'phi2', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_mdac_sample_response.png');
fig_path = fullfile(cfg.paths.dump_dir, 'sc_mdac_sample_response.fig');
drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "models", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
fprintf('Ideal residue gain G = %0.4f V/V\n', mdac_ref_tf.get_ideal_residue_gain());
fprintf('Total sample cap = %0.3e F\n', mdac_ref_tf.get_total_sample_cap());
fprintf('MDAC normalized weights = %s\n', mat2str(mdac_ref_tf.get_normalized_weights(), 4));
fprintf('OTA DC gain = %0.4f V/V\n', mdac_ref_tf.get_ota_dc_gain());
fprintf('Phi2 feedback factor = %0.4f\n', mdac_ref_tf.get_phi2_feedback_factor());
fprintf('Phi2 settling tau = %0.3e s\n', mdac_ref_tf.estimate_phi2_settling_tau());
fprintf('Dominant-pole settling alpha = %0.4f\n', mdac_ref_dom.estimate_phi2_settling_alpha());
fprintf('TF-based settling alpha = %0.4f\n', mdac_ref_tf.estimate_phi2_settling_alpha());
fprintf('First-sample ideal residue = %0.4f V\n', vres_ideal(1));
fprintf('First-sample static-gain target = %0.4f V\n', vphi2_target(1));

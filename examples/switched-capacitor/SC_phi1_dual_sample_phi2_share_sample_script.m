%% Dual phi1 sampling followed by phi2 charge sharing
% This variant uses the option-2 switched-capacitor primitives:
%   - TH1 path: sample a quasi-static input during phi1
%   - TH2 path: sample 0 V during the same phi1
%   - phi2: connect the two sampled capacitors and redistribute charge
%
% The script builds both an event-driven reference trajectory and a
% concise Simulink sketch using the same primitive cells.

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
addpath(genpath(fullfile(repo_root, 'analog_soft_cell_library')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 10e6;
N_samples = 32;
Vstart = 0.30;
Vend = 1.50;

C1 = 2e-12;
C2 = 1e-12;
Ron1 = 500;
Rsrc1 = 0;
Ron2 = 1e3;
Rsrc2 = 0;
Ron_share = 10e3;
Vzero = 0;

phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.05);

Ts = phi1.get_period();
Tstop = N_samples * Ts;
pts_per_sample = 30;
t_sim = 0:Ts/pts_per_sample:Tstop;

step_values = linspace(Vstart, Vend, N_samples + 1);
vin_samples = step_values(1:N_samples);
vin_plot = zeros(size(t_sim));
for k = 1:length(t_sim)
    vin_plot(k) = vin_samples(min(floor(t_sim(k) / Ts) + 1, N_samples));
end
vin_ts = timeseries(vin_plot(:), t_sim(:));
vin_ts = setinterpmethod(vin_ts, 'zoh');

%% EVENT-DRIVEN REFERENCE
cap1_ref = SampleCapClass("cap1_ref", C1, Vstart, "");
cap2_ref = SampleCapClass("cap2_ref", C2, 0, "");
track1_ref = TrackSourceLinkClass("track1_ref", phi1, Ron1, Rsrc1, "", "event");
track2_ref = TrackSourceLinkClass("track2_ref", phi1, Ron2, Rsrc2, "", "event");
track1_ref.configure_from_cap(cap1_ref);
track2_ref.configure_from_cap(cap2_ref);
link12_ref = SwitchedCapLinkClass("link12_ref", phi2, Ron_share, "", "event");
link12_ref.configure_from_cells(cap1_ref, cap2_ref);

t_track = track1_ref.get_track_time();
t_share = link12_ref.get_share_time();
tau1 = track1_ref.get_acquisition_tau(cap1_ref);
tau2 = track2_ref.get_acquisition_tau(cap2_ref);
tau_share = link12_ref.get_equalization_tau(cap1_ref, cap2_ref);

v1_state = Vstart;
v2_state = 0;
v1_end_track = zeros(1, N_samples);
v2_end_track = zeros(1, N_samples);
v1_after_share = zeros(1, N_samples);
v2_after_share = zeros(1, N_samples);

for n = 1:N_samples
    v1_end_track(n) = track1_ref.predict_track(cap1_ref, v1_state, vin_samples(n), t_track);
    v2_end_track(n) = track2_ref.predict_track(cap2_ref, v2_state, Vzero, t_track);
    [v1_after_share(n), v2_after_share(n)] = ...
        link12_ref.predict_share(cap1_ref, v1_end_track(n), cap2_ref, v2_end_track(n), t_share);

    v1_state = v1_after_share(n);
    v2_state = v2_after_share(n);
end

phi1_plot = zeros(size(t_sim));
phi2_plot = zeros(size(t_sim));
v1_ref_plot = zeros(size(t_sim));
v2_ref_plot = zeros(size(t_sim));

for k = 1:length(t_sim)
    t_now = t_sim(k);
    cycle_idx = min(floor(t_now / Ts) + 1, N_samples);
    t_local = t_now - (cycle_idx - 1) * Ts;

    phi1_plot(k) = double((t_local >= phi1.phase_offset * Ts) && ...
                          (t_local < phi1.phase_offset * Ts + t_track));
    phi2_plot(k) = double((t_local >= phi2.phase_offset * Ts) && ...
                          (t_local < phi2.phase_offset * Ts + t_share));

    if cycle_idx == 1
        v1_prev_share = Vstart;
        v2_prev_share = 0;
    else
        v1_prev_share = v1_after_share(cycle_idx - 1);
        v2_prev_share = v2_after_share(cycle_idx - 1);
    end

    if t_local < phi1.phase_offset * Ts + t_track
        v1_ref_plot(k) = v1_prev_share;
        v2_ref_plot(k) = v2_prev_share;
    elseif t_local < phi2.phase_offset * Ts + t_share
        v1_ref_plot(k) = v1_end_track(cycle_idx);
        v2_ref_plot(k) = v2_end_track(cycle_idx);
    else
        v1_ref_plot(k) = v1_after_share(cycle_idx);
        v2_ref_plot(k) = v2_after_share(cycle_idx);
    end
end

%% REFRESH LIBRARY
update_sc_soft_cell_library();

%% BUILD SIMULINK MODEL
mymodel = "SC_phi1_dual_sample_phi2_share_sample";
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
set_param(mymodel + "/vin_src", 'Position', [40 90 155 116]);

add_block('simulink/Sources/Constant', mymodel + "/zero_src");
set_param(mymodel + "/zero_src", 'Value', '0');
set_param(mymodel + "/zero_src", 'Position', [40 220 90 250]);

sc_add_phase_pulse(mymodel, "phi1_gate", phi1, [40 310 150 340]);
sc_add_phase_pulse(mymodel, "phi2_gate", phi2, [40 380 150 410]);

cap1 = SampleCapClass("cap1", C1, Vstart, mymodel);
cap2 = SampleCapClass("cap2", C2, 0, mymodel);
track1 = TrackSourceLinkClass("track1", phi1, Ron1, Rsrc1, mymodel, "event");
track2 = TrackSourceLinkClass("track2", phi1, Ron2, Rsrc2, mymodel, "event");
track1.configure_from_cap(cap1);
track2.configure_from_cap(cap2);
link12 = SwitchedCapLinkClass("link12", phi2, Ron_share, mymodel, "event");
link12.configure_from_cells(cap1, cap2);

set_param(track1.get_block_path(), 'Position', [235 55 395 125]);
set_param(track2.get_block_path(), 'Position', [235 185 395 255]);
set_param(cap1.get_block_path(), 'Position', [495 60 670 180]);
set_param(cap2.get_block_path(), 'Position', [495 220 670 340]);
set_param(link12.get_block_path(), 'Position', [765 135 945 225]);

sc_add_toworkspace(mymodel, "vin_mon", "vin_mon", [190 15 300 45]);
sc_add_toworkspace(mymodel, "cap1_mon", "cap1_mon", [1015 140 1130 170]);
sc_add_toworkspace(mymodel, "cap2_mon", "cap2_mon", [1015 200 1130 230]);
sc_add_toworkspace(mymodel, "phi1_mon", "phi1_mon", [190 310 300 340]);
sc_add_toworkspace(mymodel, "phi2_mon", "phi2_mon", [190 380 300 410]);

add_line(mymodel, 'vin_src/1', 'vin_mon/1');
sc_route_track_link(mymodel, "vin_src", 1, track1, cap1, "phi1_gate", ...
    'MemoryBlockName', "cap1_state_fb", ...
    'MemoryPosition', [715 88 755 122]);
sc_route_track_link(mymodel, "zero_src", 1, track2, cap2, "phi1_gate", ...
    'MemoryBlockName', "cap2_state_fb", ...
    'MemoryPosition', [715 248 755 282]);
sc_route_share_link(mymodel, cap1, cap2, link12, "phi2_gate", ...
    'MemoryBlockName1', "cap1_state_fb", ...
    'MemoryBlockName2', "cap2_state_fb", ...
    'MemoryPosition1', [715 88 755 122], ...
    'MemoryPosition2', [715 248 755 282]);

add_line(mymodel, 'cap1/1', 'cap1_mon/1');
add_line(mymodel, 'cap2/1', 'cap2_mon/1');
add_line(mymodel, 'phi1_gate/1', 'phi1_mon/1');
add_line(mymodel, 'phi2_gate/1', 'phi2_mon/1');

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel, fullfile(repo_root, "models", mymodel + ".slx"));

%% RUN
simout = sim(mymodel, ...
    'StopTime', num2str(Tstop), ...
    'OutputOption', 'SpecifiedOutputTimes', ...
    'OutputTimes', 't_sim');

cap1_data = simout.get('cap1_mon');
cap2_data = simout.get('cap2_mon');
phi1_data = simout.get('phi1_mon');
phi2_data = simout.get('phi2_mon');

t_out = cap1_data.time;
v1_sim = cap1_data.signals.values;
v2_sim = cap2_data.signals.values;
phi1_sim = phi1_data.signals.values;
phi2_sim = phi2_data.signals.values;

%% PLOT
fig = figure('Visible', 'on');
yyaxis left;
hold on;
stairs(t_sim, vin_plot, 'LineWidth', 1.2);
plot(t_sim, v1_ref_plot, '--', 'LineWidth', 1.2);
plot(t_sim, v2_ref_plot, '--', 'LineWidth', 1.2);
plot(t_out, v1_sim, 'LineWidth', 1.5);
plot(t_out, v2_sim, 'LineWidth', 1.5);
xlabel('Time (s)');
ylabel('Voltage (V)');

yyaxis right;
stairs(t_out, phi1_sim, ':', 'LineWidth', 1.0);
stairs(t_out, phi2_sim, '-.', 'LineWidth', 1.0);
ylabel('Clock Phase');
ylim([-0.05 1.05]);

title('Dual phi1 Sampling Followed by phi2 Charge Sharing');
legend('Input staircase', 'V1 reference', 'V2 reference', 'V1 Simulink', 'V2 Simulink', 'phi1', 'phi2', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_phi1_dual_sample_phi2_share_response.png');
fig_path = fullfile(cfg.paths.dump_dir, 'sc_phi1_dual_sample_phi2_share_response.fig');
drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

if usejava('desktop')
    figure(fig);
    drawnow;
else
    fprintf('Interactive figure window is unavailable in this MATLAB session. Use the saved files instead.\n');
end

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "models", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
fprintf('tau1 = %0.3e s\n', tau1);
fprintf('tau2 = %0.3e s\n', tau2);
fprintf('tau_share = %0.3e s\n', tau_share);

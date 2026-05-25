%% Switched-capacitor link compact block test
% This script builds a concise Simulink test for the Switched Cap Link
% library block itself. The two inputs represent pre-link capacitor-node
% voltages coming from upstream sampled-data blocks.
%
% Note:
% This validates the compact Simulink block behavior of the event-driven
% charge-sharing link. It is not yet a fully closed-loop two-TH physical
% composition, because TrackHoldClass and SwitchedCapLinkClass currently
% each own internal state.

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 10e6;
N_samples = 24;
Vstart = 0.30;
Vend = 1.20;

C1 = 2e-12;
C2 = 1e-12;
Ron_share = 10e3;

phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.05);
Ts = phi2.get_period();
Tstop = N_samples * Ts;
pts_per_sample = 30;
t_sim = 0:Ts/pts_per_sample:Tstop;

% Build two piecewise-held node waveforms that emulate the two capacitor
% values immediately before the link phase becomes active.
v1_step = linspace(Vstart, Vend, N_samples + 1);
v2_step = linspace(0.05, 0.85, N_samples + 1);
v1_in = zeros(size(t_sim));
v2_in = zeros(size(t_sim));
for k = 1:length(t_sim)
    idx = min(floor(t_sim(k) / Ts) + 1, N_samples);
    v1_in(k) = v1_step(idx);
    v2_in(k) = v2_step(idx);
end

v1_ts = timeseries(v1_in(:), t_sim(:));
v1_ts = setinterpmethod(v1_ts, 'zoh');
v2_ts = timeseries(v2_in(:), t_sim(:));
v2_ts = setinterpmethod(v2_ts, 'zoh');

%% CREATE MODEL
mymodel = "SC_switched_cap_link_block_test";
try
    open_system(new_system(mymodel));
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

set_param(mymodel, 'Solver', 'ode45');
set_param(mymodel, 'StopTime', num2str(Tstop));
set_param(mymodel, 'MaxStep', num2str(Ts / pts_per_sample));

src1 = mymodel + "/v1_src";
src2 = mymodel + "/v2_src";
mon1 = mymodel + "/v1_out_mon";
mon2 = mymodel + "/v2_out_mon";

add_block('simulink/Sources/From Workspace', src1);
set_param(src1, 'VariableName', 'v1_ts');
set_param(src1, 'Position', [45 90 165 120]);

add_block('simulink/Sources/From Workspace', src2);
set_param(src2, 'VariableName', 'v2_ts');
set_param(src2, 'Position', [45 160 165 190]);

add_block('simulink/Sinks/To Workspace', mon1);
set_param(mon1, 'VariableName', 'v1_out_mon');
set_param(mon1, 'SaveFormat', 'Structure With Time');
set_param(mon1, 'Position', [515 90 625 120]);

add_block('simulink/Sinks/To Workspace', mon2);
set_param(mon2, 'VariableName', 'v2_out_mon');
set_param(mon2, 'SaveFormat', 'Structure With Time');
set_param(mon2, 'Position', [515 160 625 190]);

link12 = SwitchedCapLinkClass("link12", phi2, Ron_share, mymodel, "event");
link12.C1 = C1;
link12.C2 = C2;
link12.chart.C1 = C1;
link12.chart.C2 = C2;
link12.configure_from_cells(TrackHoldClass("th1_cfg", phi2, C1, 1, 0, 0, "", "event"), ...
                            TrackHoldClass("th2_cfg", phi2, C2, 1, 0, 0, "", "event"));
set_param(link12.get_block_path(), 'Position', [255 108 410 178]);

add_line(mymodel, 'v1_src/1', 'link12/1');
add_line(mymodel, 'v2_src/1', 'link12/2');
add_line(mymodel, 'link12/1', 'v1_out_mon/1');
add_line(mymodel, 'link12/2', 'v2_out_mon/1');

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel, fullfile(repo_root, mymodel + ".slx"));

%% RUN
simout = sim(mymodel, ...
    'StopTime', num2str(Tstop), ...
    'OutputOption', 'SpecifiedOutputTimes', ...
    'OutputTimes', 't_sim');

v1_out_data = simout.get('v1_out_mon');
v2_out_data = simout.get('v2_out_mon');
t_out = v1_out_data.time;
v1_out = v1_out_data.signals.values;
v2_out = v2_out_data.signals.values;

phi2_plot = zeros(size(t_sim));
t_share = phi2.get_track_time();
for k = 1:length(t_sim)
    t_local = t_sim(k) - floor(t_sim(k) / Ts) * Ts;
    phi2_plot(k) = double((t_local >= phi2.phase_offset * Ts) && ...
                          (t_local < phi2.phase_offset * Ts + t_share));
end

%% PLOT
figure();
yyaxis left;
hold on;
stairs(t_sim, v1_in, 'LineWidth', 1.2);
stairs(t_sim, v2_in, 'LineWidth', 1.2);
plot(t_out, v1_out, 'LineWidth', 1.5);
plot(t_out, v2_out, 'LineWidth', 1.5);
xlabel('Time (s)');
ylabel('Voltage (V)');

yyaxis right;
stairs(t_sim, phi2_plot, ':', 'LineWidth', 1.0);
ylabel('phi2');
ylim([-0.05 1.05]);

title('Compact Switched Cap Link Block Test');
legend('V1 input', 'V2 input', 'V1 output', 'V2 output', 'phi2', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_switched_cap_link_block_test.png');
drawnow;
saveas(gcf, plot_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);

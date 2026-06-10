%% Sample script for switched-capacitor track-and-hold exploration
% This script uses the option-2 switched-capacitor primitives to build a
% single-capacitor track-and-hold equivalent:
%   - SampleCapClass owns the held state
%   - TrackSourceLinkClass predicts the end-of-track value
%
% The input is a quasi-static staircase ramp so the sampled output is easy
% to inspect in time domain.

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
addpath(genpath(fullfile(repo_root, 'analog_soft_cell_library')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 10e6; % track/hold sampling clock
N_samples = 32; % number of held samples to observe
Vstart = 0.30;
Vend = 1.50;
VOCM = Vstart;
Chold = 2e-12;
Ron = 20e3;
Rsrc = 10e3;

clk_phi = ClockPhaseClass("phi_track", Fs, 0.45, 0, 0.05);
Ts = clk_phi.get_period();
Tstop = N_samples * Ts;

% Use a finer continuous-time grid than the sample clock so the model runs
% like a real transient simulation, while the input stays quasi-static.
pts_per_sample = 20;
t_sim = 0:Ts/pts_per_sample:Tstop;

% Build a staircase ramp that updates every sampling period. This makes
% finite acquisition lag easy to see.
samples_per_step = 1;
N_steps = ceil((N_samples + 1)/samples_per_step);
step_values = linspace(Vstart, Vend, N_steps);
vin = zeros(size(t_sim));
for k = 1:length(t_sim)
    sample_index = min(floor(t_sim(k)/Ts), N_samples) + 1;
    step_index = min(floor((sample_index - 1)/samples_per_step) + 1, N_steps);
    vin(k) = step_values(step_index);
end
input_ts = timeseries(vin(:), t_sim(:));
input_ts = setinterpmethod(input_ts, 'zoh');

%% CREATE SOFT CELL MODEL
mymodel = "SC_track_hold_sample";
try
    open_system(new_system(mymodel));
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

set_param(mymodel, 'Solver', 'ode45');
set_param(mymodel, 'StopTime', num2str(Tstop));
set_param(mymodel, 'MaxStep', num2str(Ts/pts_per_sample));

update_sc_soft_cell_library();

cap1 = SampleCapClass("cap1", Chold, VOCM, mymodel);
track1 = TrackSourceLinkClass("track1", clk_phi, Ron, Rsrc, mymodel, "event");
track1.configure_from_cap(cap1);

src_block = mymodel + "/vin_src";
src_mon_block = mymodel + "/vin_mon";
gate_block = mymodel + "/track_gate";
gate_mon_block = mymodel + "/track_gate_mon";
out_mon_block = mymodel + "/vout_mon";
cap_state_fb = mymodel + "/cap_state_fb";

add_block('simulink/Sources/From Workspace', src_block);
set_param(src_block, 'VariableName', 'input_ts');
set_param(src_block, 'Position', [60 95 190 125]);

add_block('simulink/Sinks/To Workspace', src_mon_block);
set_param(src_mon_block, 'VariableName', 'vin_mon');
set_param(src_mon_block, 'SaveFormat', 'Structure With Time');
set_param(src_mon_block, 'Position', [310 40 430 70]);

sc_add_phase_pulse(mymodel, "track_gate", clk_phi, [120 155 230 185]);

add_block('simulink/Sinks/To Workspace', gate_mon_block);
set_param(gate_mon_block, 'VariableName', 'track_gate_mon');
set_param(gate_mon_block, 'SaveFormat', 'Structure With Time');
set_param(gate_mon_block, 'Position', [260 155 375 185]);

add_block('simulink/Sinks/To Workspace', out_mon_block);
set_param(out_mon_block, 'VariableName', 'vout_mon');
set_param(out_mon_block, 'SaveFormat', 'Structure With Time');
set_param(out_mon_block, 'Position', [510 95 630 125]);

add_block('simulink/Sources/Constant', mymodel + "/share_zero");
set_param(mymodel + "/share_zero", 'Value', '0');
set_param(mymodel + "/share_zero", 'Position', [250 180 300 210]);

add_block('simulink/Sources/Constant', mymodel + "/phi_zero");
set_param(mymodel + "/phi_zero", 'Value', '0');
set_param(mymodel + "/phi_zero", 'Position', [250 230 300 260]);

add_block('simulink/Discrete/Memory', cap_state_fb);
set_param(cap_state_fb, 'Position', [475 92 515 126]);

set_param(track1.get_block_path(), 'Position', [290 85 430 135]);
set_param(cap1.get_block_path(), 'Position', [540 70 715 190]);

add_line(mymodel, 'vin_src/1', 'vin_mon/1');
sc_route_track_link(mymodel, "vin_src", 1, track1, cap1, "track_gate", ...
    'MemoryBlockName', "cap_state_fb", ...
    'MemoryPosition', [475 92 515 126], ...
    'ShareInputBlock', "share_zero", ...
    'SharePhaseBlock', "phi_zero");

add_line(mymodel, 'cap1/1', 'vout_mon/1');
add_line(mymodel, 'track_gate/1', 'track_gate_mon/1');

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel, fullfile(repo_root, "models", mymodel + ".slx"));

%% SIMULATE TRANSIENT RESPONSE
simout = sim(mymodel, ...
    'StopTime', num2str(Tstop), ...
    'OutputOption', 'SpecifiedOutputTimes', ...
    'OutputTimes', 't_sim');

vin_data = simout.get('vin_mon');
vout_data = simout.get('vout_mon');
gate_data = simout.get('track_gate_mon');

t_in = vin_data.time;
u_in = vin_data.signals.values;
t_out = vout_data.time;
u_out = vout_data.signals.values;
t_gate = gate_data.time;
u_gate = gate_data.signals.values;

%% PLOT RESULTS
figure();
yyaxis left;
hold on;
stairs(t_in, u_in, 'LineWidth', 1.5);
stairs(t_out, u_out, 'LineWidth', 1.5);
xlabel('Time (s)');
ylabel('Voltage (V)');
yyaxis right;
stairs(t_gate, u_gate, ':', 'LineWidth', 1.2);
ylabel('Track Gate');
ylim([-0.05 1.05]);
title('Event-Driven Track-and-Hold Output with Track Gate');
legend('Input staircase', 'Held output', 'Track gate', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_track_hold_staircase_response.png');
saveas(gcf, plot_path);

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "models", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Track time = %0.3e s\n', track1.get_track_time());
fprintf('Acquisition tau = %0.3e s\n', track1.get_acquisition_tau(cap1));
fprintf('Residual settling factor exp(-ttrack/tau) = %0.3f\n', track1.get_track_settling_alpha(cap1));
fprintf('Predicted end-of-track value for Vin = 1 V from 0 V start = %0.3f V\n', ...
    track1.predict_track(cap1, 0, 1));

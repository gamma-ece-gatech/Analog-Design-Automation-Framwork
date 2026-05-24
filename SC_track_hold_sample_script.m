%% Sample script for switched-capacitor track-and-hold exploration
% This script creates a lightweight sampled-data testbench around the new
% ClockPhaseClass and TrackHoldClass. The input is a quasi-static
% staircase ramp so the sampled output is easy to inspect in time domain.

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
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

th1 = TrackHoldClass("th1", clk_phi, Chold, Ron, Rsrc, VOCM, mymodel);

src_block = mymodel + "/vin_src";
src_mon_block = mymodel + "/vin_mon";
gate_mon_block = th1.get_block_path() + "/track_gate_mon";
state_mon_block = th1.get_block_path() + "/state_mon";
out_mon_block = mymodel + "/vout_mon";

add_block('simulink/Sources/From Workspace', src_block);
set_param(src_block, 'VariableName', 'input_ts');
set_param(src_block, 'Position', [60 95 190 125]);

add_block('simulink/Sinks/To Workspace', src_mon_block);
set_param(src_mon_block, 'VariableName', 'vin_mon');
set_param(src_mon_block, 'SaveFormat', 'Structure With Time');
set_param(src_mon_block, 'Position', [310 40 430 70]);

add_block('simulink/Sinks/To Workspace', gate_mon_block);
set_param(gate_mon_block, 'VariableName', 'track_gate_mon');
set_param(gate_mon_block, 'SaveFormat', 'Structure With Time');
set_param(gate_mon_block, 'Position', [120 155 235 185]);

add_block('simulink/Sinks/To Workspace', state_mon_block);
set_param(state_mon_block, 'VariableName', 'vstate_mon');
set_param(state_mon_block, 'SaveFormat', 'Structure With Time');
set_param(state_mon_block, 'Position', [290 120 405 150]);

add_block('simulink/Sinks/To Workspace', out_mon_block);
set_param(out_mon_block, 'VariableName', 'vout_mon');
set_param(out_mon_block, 'SaveFormat', 'Structure With Time');
set_param(out_mon_block, 'Position', [510 95 630 125]);

set_param(th1.get_block_path(), 'Position', [290 95 410 125]);

add_line(mymodel, 'vin_src/1', 'vin_mon/1');
add_line(mymodel, 'vin_src/1', 'th1/1');
add_line(mymodel, 'th1/1', 'vout_mon/1');
add_line(th1.get_block_path(), 'Track Gate/1', 'track_gate_mon/1');
add_line(th1.get_block_path(), 'State/1', 'state_mon/1');

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel, fullfile(repo_root, mymodel + ".slx"));

%% SIMULATE TRANSIENT RESPONSE
simout = sim(mymodel, ...
    'StopTime', num2str(Tstop), ...
    'OutputOption', 'SpecifiedOutputTimes', ...
    'OutputTimes', 't_sim');

vin_data = simout.get('vin_mon');
vout_data = simout.get('vout_mon');
vstate_data = simout.get('vstate_mon');
gate_data = simout.get('track_gate_mon');

t_in = vin_data.time;
u_in = vin_data.signals.values;
t_state = vstate_data.time;
u_state = vstate_data.signals.values;
t_out = vout_data.time;
u_out = vout_data.signals.values;
t_gate = gate_data.time;
u_gate = gate_data.signals.values;

%% PLOT RESULTS
figure();
yyaxis left;
hold on;
stairs(t_in, u_in, 'LineWidth', 1.5);
plot(t_state, u_state, 'LineWidth', 1.5);
stairs(t_out, u_out, '--', 'LineWidth', 1.2);
xlabel('Time (s)');
ylabel('Voltage (V)');
yyaxis right;
stairs(t_gate, u_gate, ':', 'LineWidth', 1.2);
ylabel('Track Gate');
ylim([-0.05 1.05]);
title('Top-Plate Track-and-Hold Output Node with Track Gate');
legend('Input staircase', 'Top-plate/output node', 'Exported output', 'Track gate', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_track_hold_staircase_response.png');
saveas(gcf, plot_path);

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Track time = %0.3e s\n', th1.get_track_time());
fprintf('Acquisition tau = %0.3e s\n', th1.get_acquisition_tau());
fprintf('Residual settling factor exp(-ttrack/tau) = %0.3f\n', th1.get_track_settling_alpha());

%% Ideal quantizer event-driven sample
% This script exercises IdealQuantizerClass as a clocked ideal ADC.
% The analog input is sampled on the clock phase and the output code is
% updated only at the end of that phase.

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
addpath(genpath(fullfile(repo_root, 'analog_soft_cell_library')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 5e6;
N_samples = 18;
nbits = 3;
vrefp = 0.8;
vrefn = -0.8;
initial_code = 0;

phi_sample = ClockPhaseClass("phi_sample", Fs, 0.45, 0.00, 0.05);
Ts = phi_sample.get_period();
Tstop = N_samples * Ts;
pts_per_sample = 30;
t_sim = 0:Ts/pts_per_sample:Tstop;

vin_samples = linspace(vrefn - 0.1, vrefp + 0.1, N_samples);
vin_plot = zeros(size(t_sim));
for k = 1:length(t_sim)
    idx = min(floor(t_sim(k) / Ts) + 1, N_samples);
    vin_plot(k) = vin_samples(idx);
end

vin_ts = timeseries(vin_plot(:), t_sim(:));
vin_ts = setinterpmethod(vin_ts, 'zoh');

%% EVENT-DRIVEN REFERENCE
q_ref = IdealQuantizerClass("q_ref", nbits, phi_sample, vrefp, vrefn, initial_code, "", "event");
t_track = phi_sample.get_track_time();
phi_plot = zeros(size(t_sim));
code_ref = zeros(1, N_samples);
for n = 1:N_samples
    code_ref(n) = q_ref.predict_code(vin_samples(n));
end

code_ref_plot = zeros(size(t_sim));
for k = 1:length(t_sim)
    t_now = t_sim(k);
    cycle_idx = min(floor(t_now / Ts) + 1, N_samples);
    t_local = t_now - (cycle_idx - 1) * Ts;
    phi_plot(k) = double((t_local >= phi_sample.phase_offset * Ts) && ...
                         (t_local < phi_sample.phase_offset * Ts + t_track));

    if cycle_idx == 1 && (t_local < phi_sample.phase_offset * Ts + t_track)
        code_ref_plot(k) = initial_code;
    elseif t_local < phi_sample.phase_offset * Ts + t_track
        code_ref_plot(k) = code_ref(max(cycle_idx - 1, 1));
    else
        code_ref_plot(k) = code_ref(cycle_idx);
    end
end

%% BUILD SIMULINK MODEL
update_sc_soft_cell_library();

mymodel = "ideal_quantizer_sample";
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

sc_add_phase_pulse(mymodel, "phi_gate", phi_sample, [40 182 150 212]);

q1 = IdealQuantizerClass("q1", nbits, phi_sample, vrefp, vrefn, initial_code, mymodel, "event");
set_param(q1.get_block_path(), 'Position', [250 92 470 222]);

sc_add_toworkspace(mymodel, "vin_mon", "vin_mon", [190 32 300 62]);
sc_add_toworkspace(mymodel, "code_mon", "code_mon", [530 132 640 162]);
sc_add_toworkspace(mymodel, "phi_mon", "phi_mon", [190 182 300 212]);

add_line(mymodel, 'vin_src/1', 'vin_mon/1');
add_line(mymodel, 'vin_src/1', 'q1/1');
add_line(mymodel, 'phi_gate/1', 'q1/2');
add_line(mymodel, 'q1/1', 'code_mon/1');
add_line(mymodel, 'phi_gate/1', 'phi_mon/1');

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel, fullfile(repo_root, "models", mymodel + ".slx"));

%% RUN
simout = sim(mymodel, ...
    'StopTime', num2str(Tstop), ...
    'OutputOption', 'SpecifiedOutputTimes', ...
    'OutputTimes', 't_sim');

code_data = simout.get('code_mon');
phi_data = simout.get('phi_mon');
t_out = code_data.time;
code_sim = code_data.signals.values;
phi_sim = phi_data.signals.values;

%% PLOT
fig = figure('Visible', 'on');
yyaxis left;
hold on;
stairs(t_sim, vin_plot, 'LineWidth', 1.2);
stairs(t_sim, code_ref_plot, '--', 'LineWidth', 1.2);
stairs(t_out, code_sim, 'LineWidth', 1.5);
xlabel('Time (s)');
ylabel('Voltage / code');

yyaxis right;
stairs(t_out, phi_sim, '-.', 'LineWidth', 1.0);
ylabel('Sample phase');
ylim([-0.05 1.05]);

title('Clocked Ideal Quantizer Output');
legend('Input staircase', 'Reference code', 'Simulink code', 'sample phase', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'ideal_quantizer_sample_response.png');
fig_path = fullfile(cfg.paths.dump_dir, 'ideal_quantizer_sample_response.fig');
drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "models", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
fprintf('Quantizer levels = %d\n', q_ref.get_nlevels());
fprintf('Quantizer LSB = %0.4f V\n', q_ref.get_lsb());
fprintf('First reference code = %d\n', code_ref(1));
fprintf('Last reference code = %d\n', code_ref(end));

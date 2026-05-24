%% Behavioral experiment: IdealDDAvClass with PassiveAvClass feedback divider
% Closed-loop testbench:
%   IdealDDAvClass gain = 100
%   amplifier Rout = 100 Ohm
%   PassiveAvClass = 1/2 resistive divider
%   divider uses 10 kOhm internal resistor target (no external 10 kOhm load)
%   divider output is fed back to the negative input of the DD amplifier

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root); %#ok<NASGU>

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fin = 10e3;
amplitude = 10e-3;
VCM = 0.9;

Av_open = 100;
Rout_amp = 100;
CL_amp = 0;

beta_target = 0.5;
R_div = 10e3;
iQ_div = VCM / R_div; % chooses R2 = 10 kOhm when unloaded

dump_dir = fullfile(repo_root, "dump", "ideal_ddav_passive_feedback_experiment");
if ~isfolder(dump_dir)
    mkdir(dump_dir);
end

%% CREATE SOFT-CELL MODEL
mymodel = "IdealDDAv_passive_feedback_experiment";
try
    open_system(new_system(mymodel));
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

vin = SineSource("vin", Fin, 0, amplitude, VCM, "voltage", 1, mymodel);
av1 = IdealDDAvClass("av1", Av_open, Rout_amp, CL_amp, 1, mymodel);
beta = PassiveAvClass("beta", beta_target, VCM, iQ_div, NaN, 0, 0, 1, mymodel);
vout_probe = IVSink("vout_probe", "voltage", Inf, 0, 1, mymodel);
vfb_probe = IVSink("vfb_probe", "voltage", Inf, 0, 1, mymodel);

%% ROUTE THE MODEL
series_route(vin, 1, av1, 1, mymodel);
series_route(av1, 1, beta, 1, mymodel);
series_route(beta, 1, av1, 2, mymodel);
series_route(av1, 1, vout_probe, 1, mymodel);
series_route(beta, 1, vfb_probe, 1, mymodel);

cell_array = {av1, beta};
H_vout = connect_route(cell_array, av1, 1, av1, 1);
H_vfb = connect_route(cell_array, av1, 1, beta, 1);

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel);

%% PLOT CLOSED-LOOP FREQUENCY RESPONSE
fig = figure('Visible', 'off', 'Name', 'IdealDDAv closed-loop frequency response');
ac = bodeplot(H_vout, H_vfb);
setoptions(ac, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
legend('Amplifier output', 'Divider output / feedback node', 'Location', 'best');
grid on
title('IdealDDAvClass with 1/2 PassiveAvClass feedback divider')
plot_path = fullfile(dump_dir, "ideal_ddav_passive_feedback_frequency_response.png");
saveas(fig, plot_path);
close(fig);

%% REPORT
dc_gain_vout = dcgain(H_vout);
dc_gain_vfb = dcgain(H_vfb);
bw_vout = bandwidth(H_vout) / 2 / pi;
bw_vfb = bandwidth(H_vfb) / 2 / pi;

fprintf("Closed-loop experiment complete.\n");
fprintf("Amplifier open-loop gain target = %g V/V\n", Av_open);
fprintf("Amplifier output resistance     = %sOhm\n", num2spectre(Rout_amp));
fprintf("Feedback divider target         = %0.3f V/V\n", beta_target);
fprintf("Divider internal resistor target= %sOhm\n\n", num2spectre(R_div));

fprintf("Predicted closed-loop response to amplifier output:\n");
fprintf("DC gain = %0.6f V/V (%sdB)\n", dc_gain_vout, num2spectre(20*log10(abs(dc_gain_vout))));
if isfinite(bw_vout)
    fprintf("BW      = %sHz\n\n", num2spectre(bw_vout));
else
    fprintf("BW      = no finite bandwidth in this ideal frequency-independent setup\n\n");
end

fprintf("Predicted closed-loop response to divider output / feedback node:\n");
fprintf("DC gain = %0.6f V/V (%sdB)\n", dc_gain_vfb, num2spectre(20*log10(abs(dc_gain_vfb))));
if isfinite(bw_vfb)
    fprintf("BW      = %sHz\n\n", num2spectre(bw_vfb));
else
    fprintf("BW      = no finite bandwidth in this ideal frequency-independent setup\n\n");
end

fprintf("Saved model: %s.slx\n", mymodel);
fprintf("Saved plot : %s\n", plot_path);

%% Behavioral experiment: GmClass followed by TheveninClass with 1 pF load
% This script reuses the effective gm1 target from the canonical two-stage
% OTA example, then builds a minimal Gm -> Thevenin chain and plots the
% loaded frequency response.

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root); %#ok<NASGU>

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
amplitude = 0.9;
Fin = 10e3;
VCM = 0.9;
CL = 1e-12;

GBW = 10e6;
Cc = 1e-12;
Gm_min = GBW*2*pi*Cc;
Av1_min = 10;
K = 1/Cc;
Av2_min = 10;
fnd_min = 3*GBW;

dump_dir = fullfile(repo_root, "dump", "gm_thevenin_1pf_experiment");
if ~isfolder(dump_dir)
    mkdir(dump_dir);
end

%% EXTRACT REFERENCE gm1 TARGET FROM THE TWO-STAGE OTA EXAMPLE
ref_model = "gm_thevenin_reference_tmp";
try
    open_system(new_system(ref_model));
catch
    close_system(ref_model, 0);
    open_system(new_system(ref_model));
end

integ_ref = integIVzClass("integ_ref", K, Av2_min, fnd_min, 10e-12, 1, ref_model);
gm1_ref = GmClass("gm1_ref", Gm_min, Av1_min, 0, integ_ref.Cout, ref_model);

gm1_target = gm1_ref.Gm;
gm1_rout_target = gm1_ref.Rout;
gm1_cin_target = gm1_ref.inherent_Cin;
gm1_cout_target = gm1_ref.inherent_Cout;

close_system(ref_model, 0);

%% CREATE SOFT CELL MODEL
mymodel = "Amplifier_gm_thevenin_1pf_experiment";
try
    open_system(new_system(mymodel));
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

sine1 = SineSource("sine1", Fin, 0, amplitude, VCM, "voltage", 1, mymodel);
Gm1 = GmClass("Gm1", gm1_target, 0, 0, 0, mymodel);
Gm1.backannotate_Gm(gm1_target);
Gm1.backannotate_Rout(gm1_rout_target);
Gm1.backannotate_inherent_Cin(gm1_cin_target);
Gm1.backannotate_inherent_Cout(gm1_cout_target);

vout = TheveninClass("vout", mymodel);
out_sink = IVSink("out_sink", "voltage", Inf, CL, 1, mymodel);

%% ROUTE THE MODEL
series_route(sine1, 1, Gm1, 1, mymodel);
series_route(Gm1, 1, vout, 1, mymodel);
series_route(vout, 1, out_sink, 1, mymodel);

H = connect_route({Gm1, vout}, Gm1, 1, vout, 1);

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel);

%% PLOT AC RESPONSE
fig = figure('Visible', 'off', 'Name', 'Gm1 + Thevenin frequency response');
ac = bodeplot(H);
setoptions(ac, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
grid on
title('Gm1 followed by TheveninClass loaded by 1 pF')
saveas(fig, fullfile(dump_dir, "gm_thevenin_1pf_frequency_response.png"));
close(fig);

ac_BW = bandwidth(H)/2/pi;
ac_GBW = getGainCrossover(H, 1)/2/pi;
ac_Av = dcgain(H);

fprintf("Reference gm1 target from two-stage OTA example:\n");
fprintf("gm1 = %sS\n\n", num2spectre(gm1_target));

fprintf("Predicted AC response of Gm1 + Thevenin + 1 pF load:\n");
fprintf("Bandwidth = %sHz\n", num2spectre(ac_BW));
if isfinite(ac_GBW)
    fprintf("GBW = %sHz\n", num2spectre(ac_GBW));
else
    fprintf("GBW = no unity-gain crossover found\n");
end
fprintf("DC Gain = %sdB\n\n", num2spectre(20*log10(ac_Av)));

fprintf("Saved model: %s.slx\n", mymodel);
fprintf("Saved plot : %s\n", fullfile(dump_dir, "gm_thevenin_1pf_frequency_response.png"));

%% Hierarchical experiment for two-stage Miller-compensated amplifier
% This script is a sandbox version of the two-stage OTA flow used to test
% hierarchy containers without modifying the canonical sample script.

clear; clc; fclose('all');

script_dir = fileparts(mfilename('fullpath'));
cd(script_dir);

addpath(genpath('analog_auto_functions'));
addpath('analog_soft_cell_library');

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
amplitude = 0.9;
Fin = 10e3;
VCM = 0.9;
CL = 10e-12;

Av_total = 100; %#ok<NASGU>
GBW = 10e6;
Cc = 1e-12;

Gm_min = GBW*2*pi*Cc;
Av1_min = 10;
K = 1/Cc;
Av2_min = 10;
fnd_min = 3*GBW;

%% CREATE SOFT CELL MODEL
mymodel = "OTA_hierarchy_experiment";
try
    open_system(new_system(mymodel));
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

sine1 = SineSource("sine1", Fin, 0, amplitude, VCM, "voltage", 1, mymodel);
in_sink = IVSink("in_sink", "voltage", Inf, 0, 1, mymodel);
out_sink = IVSink("out_sink", "voltage", Inf, CL, 1, mymodel);

front_end = HierarchyCellClass("front_end", mymodel, "First-stage Gm plus Miller integrator");
integ1 = integIVzClass("integ1", K, Av2_min, fnd_min, CL, 1, front_end.get_child_path());
Gm1 = GmClass("Gm1", Gm_min, Av1_min, 0, integ1.Cout, front_end.get_child_path());
front_end.register_children({Gm1, integ1});

series_route(sine1, 1, in_sink, 1, mymodel);
series_route(Gm1, 1, integ1, 1, front_end.get_child_path());
front_end.configure_siso_interface(Gm1, 1, integ1, 1);
series_route(sine1, 1, front_end, 1, mymodel);
series_route(front_end, 1, out_sink, 1, mymodel);

H = connect_route({integ1, Gm1}, Gm1, 1, integ1, 1);
Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel);

figure()
ac = bodeplot(H);
setoptions(ac, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
grid on

ac_BW = bandwidth(H)/2/pi;
ac_GBW = getGainCrossover(H, 1)/2/pi;
ac_Av = dcgain(H);
fprintf("Predicted AC response:\nBandwidth = %sHz\nGBW = %sHz\nDC Gain = %sdB\n\n", ...
    num2spectre(ac_BW), num2spectre(ac_GBW), num2spectre(20*log10(ac_Av)));

%% NETLIST GENERATION
% Hierarchy containers are visualization-only today, so we netlist the
% child soft cells they contain. The mirrored hierarchy-boundary routing on
% front_end keeps the generated top-level nets consistent.
dump = fullfile(script_dir, "dump", "hierarchy_experiment");
if ~isfolder(dump)
    mkdir(dump);
end

delete(fullfile(dump, "*.txt"));
delete(fullfile(dump, "*.scs"));
delete(fullfile(dump, "*.sp"));
delete(fullfile(dump, "*.ocn"));

netlist_top = netlist_top_level_gen(sine1.VDD, sine1.VSS, dump, sine1.PDK);
netlist_sine1 = netlist_soft_cell_gen(sine1, netlist_top, dump); %#ok<NASGU>
netlist_Gm1 = netlist_soft_cell_gen(Gm1, netlist_top, dump);
netlist_integ1 = netlist_soft_cell_gen(integ1, netlist_top, dump);
netlist_out_sink = netlist_soft_cell_gen(out_sink, netlist_top, dump); %#ok<NASGU>
netlist_cmfb = netlist_cmfb_gen(netlist_top, Gm1, integ1.tf.OutputName{1}, -1, dump); %#ok<NASGU>

[spice_top, spice_netlists] = convert_spectre_netlist_set_to_spice(netlist_top, dump);
fprintf("Generated Spectre top-level netlist:\n%s\n\n", netlist_top);
fprintf("Generated SPICE top-level netlist:\n%s\n\n", spice_top);
fprintf("Generated SPICE hierarchy files:\n");
disp(spice_netlists);

close_system(mymodel, 0);

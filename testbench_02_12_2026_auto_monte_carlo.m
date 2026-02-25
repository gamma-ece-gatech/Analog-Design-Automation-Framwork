%% 2/12/2026
% Automated monte-carlo simulations

clear; clc;
cd 'C:\Users\sandr\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'comp_model';
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% simulation parameters
Fs = 10000; % number of samples
fin = 1e7;
amplitude = 0.1;
t_start = 0;
t_stop = 20/fin;
t = linspace(t_start, t_stop, Fs); % time interval
t_step = t(2) - t(1);
netlist_only = 1;

%% comparator specifications
CL = 0.5e-12;
tp_min = 10e-9;
Av_min = 10;
max_offset = 1e-3;

%% create system
% create soft cells
vinp = PulseSource("vinp", fin, 0, amplitude/2, 0.5, 10e-12, 0.9, "voltage", 0, mymodel);
vinm = PulseSource("vinm", fin, 1/fin/2, amplitude/2, 0.5, 10e-12, 0.9, "voltage", 0, mymodel);
% vinp = SineSource("vinp", fin, 0, amplitude/2, 0.9, "voltage", 0, mymodel);
% vinm = SineSource("vinm", fin, 90, -amplitude/2, 0.9, "voltage", 0, mymodel);
vinp_probe = IVSink("vinp_probe", "voltage", 0, 0, 0, mymodel);
vinm_probe = IVSink("vinm_probe", "voltage", 0, 0, 0, mymodel);
vout_probe = IVSink("vout_probe", "voltage", Inf, CL, 0, mymodel);

comp = CompClass("comp", tp_min, Av_min, max_offset, CL, mymodel);
vout_cross = (comp.VOH + comp.VOL)/2;
total_area = comp.chart.total_area;
IQ = comp.chart.IQ;

% soft cell routing
series_route(vinp, 1, comp, 1, mymodel);
series_route(vinm, 1, comp, 2, mymodel);
series_route(comp, 1, vout_probe, 1, mymodel);
series_route(vinp, 1, vinp_probe, 1, mymodel);
series_route(vinm, 1, vinm_probe, 1, mymodel);

% complete tf routing
H = connect_route({comp}, comp, 1, comp, 1);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);

%% netlist automation
% if we're creating new netlists, delete old folder contents
if netlist_only 
    delete(fullfile(dump, "*.txt"));
    delete(fullfile(dump, "*.scs"));
    delete(fullfile(dump, "*.ocn"));
end

% generate netlists
netlist_top = netlist_top_level_gen(comp.VDD, comp.VSS, dump, comp.PDK);
netlist_vinp = netlist_soft_cell_gen(vinp, netlist_top, dump);
netlist_vinm = netlist_soft_cell_gen(vinm, netlist_top, dump); 
netlist_vout_probe = netlist_soft_cell_gen(vout_probe, netlist_top, dump);
netlist_1 = netlist_soft_cell_gen(comp, netlist_top, dump);
subckts = {netlist_1};

% generate simulations
[ocn0, net0, data0] = ocean_extract_offset(vinp, comp.dst_blocks{1}.net, 1234, 200, comp, netlist_top, dump);
% [ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase_d2s(comp.src_blocks{1}.net, comp.src_blocks{2}.net, comp.dst_blocks{1}.net, netlist_top, dump);
% [ocn2, net2, data2] = ocn_plot_net_tran_response(t_step, t_stop, comp.src_blocks{1}.net, 0, netlist_top, dump);
% [ocn3, net3, data3] = ocn_plot_net_tran_response(t_step, t_stop, comp.src_blocks{2}.net, 0, netlist_top, dump);
% [ocn4, net4, data4] = ocn_plot_net_tran_response(t_step, t_stop, comp.dst_blocks{1}.net, 0, netlist_top, dump);
% [ocn5, net5, data5] = ocn_plot_node_tran_response(t_step, t_stop, "inst_comp.vout1", netlist_top, dump);
% [ocn6, net6, data6p, data6z] = ocn_extract_pole_zero(comp.dst_blocks{1}.net, vinp, 0, netlist_top, dump);
[ocn7, net7, data7r, data7f] = ocn_extract_crossings(t_step, t_stop, comp.dst_blocks{1}.net, 0, netlist_top, dump);
[ocn8, net8, data8r, data8f] = ocn_extract_crossings_diff(t_step, t_stop, vinp.dst_blocks{1}.net, vinm.dst_blocks{1}.net, netlist_top, dump);

% produce shellscript
netlist_cell = {net0; net7; net8}; % {net0; net1; net2; net3; net4; net5; net6; net7; net8};
ocn_cell = {ocn0; ocn7; ocn8}; % {ocn0; ocn1; ocn2; ocn3; ocn4; ocn5; ocn6; ocn7; net8};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, "", dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
if netlist_only
    files_cell = [subckts; unique(string(netlist_cell)); unique(string(ocn_cell)); {myshellscript}];
    ssh_upload(files_cell, "gamma2", "~/analog_automation/netlist");
    close_system(mymodel, 0); 
    return; 
end

try
    % download files from server (requires password-less SSH)
    system("scp gamma2:~/analog_automation/netlist/*.txt " + dump);
catch
    fprintf("Downloading files from SSH failed!\n")
end

%% plotting comparison
offset = post_extract_offset(fullfile(dump, data0));
[tpp, tpm] = post_extract_tp(fullfile(dump, data8r), fullfile(dump, data8f), fullfile(dump, data7r), fullfile(dump, data7f));
tpp_avg = mean(tpp(2:end));
tpm_avg = mean(tpm);

fprintf("Offset is %0.3fmV.\n", offset*1000);
fprintf("Area is %0.3f(um)^2.\n", comp.chart.total_area*(1e6)^2);
fprintf("IQ is %sA.\n", num2spectre(comp.chart.IQ));
fprintf("tpp is %ss.\n", num2spectre(tpp_avg));
fprintf("tpm is %ss.\n", num2spectre(tpm_avg));

%% close simulink model
close_system(mymodel, 0);
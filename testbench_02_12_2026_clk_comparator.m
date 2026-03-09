%% 3/1/2026
% Automated monte-carlo simulations

clear; clc; fclose('all');
cd 'C:\Users\sandr\Dropbox\brick\Documents\MATLAB\analog_automation_project';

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
fclk = 1e7;
fin = fclk*12/149;
amplitude = 0.1;
t_start = 0;
t_stop = 20/fin;
t = linspace(t_start, t_stop, Fs); % time interval
t_step = t(2) - t(1);
netlist_only = 1;

%% comparator specifications
CL = 0.5e-12;
tp_min = 10e-9;
max_offset = 5e-3;

%% create system
% create soft cells
vinp = PulseSource("vinp", fin, 0, amplitude, 0.5, 10e-12, 0.9, "voltage", 0, mymodel);
vinm = PulseSource("vinm", fin, 0, 0, 0.5, 10e-12, 0.9, "voltage", 0, mymodel); % zero transient
vinp_probe = IVSink("vinp_probe", "voltage", 0, 0, 0, mymodel);
vinm_probe = IVSink("vinm_probe", "voltage", 0, 0, 0, mymodel);
vout_probe = IVSink("vout_probe", "voltage", Inf, CL, 0, mymodel);

comp = ClkCompClass("comp", tp_min, max_offset, CL, mymodel);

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

% add clock (turn into subroutine later? that accounts for parasitics?) 
vclk = PulseSource("vclk", fclk, 0, 1.8, 0.5, 10e-12, 0, "voltage", 0, mymodel);
vclk.dst_blocks{1}.block = comp;
vclk.dst_blocks{1}.port = "ENABLE";
vclk.tf.OutputName = "vCLK";
add_line(mymodel, "vclk/out1(t)", "comp/Enable");
% and give comp 3 src blocks?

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
netlist_vclk = netlist_soft_cell_gen(vclk, netlist_top, dump); 
netlist_vout_probe = netlist_soft_cell_gen(vout_probe, netlist_top, dump);
netlist_1 = netlist_soft_cell_gen(comp, netlist_top, dump);
subckts = {netlist_1};

% generate simulations
[ocn0, net0, data0] = ocean_extract_offset_tran(vinp, comp.dst_blocks{1}.net, 500e-6, 1234, 100, comp, netlist_top, dump);
[ocn7, net7, data7r, data7f] = ocn_extract_crossings(t_step, t_stop, comp.dst_blocks{1}.net, 0, netlist_top, dump);
[ocn8, net8, data8r, data8f] = ocn_extract_crossings_diff(t_step, t_stop, vinp.dst_blocks{1}.net, vinm.dst_blocks{1}.net, netlist_top, dump);

% produce shellscript
netlist_cell = {net0; net7; net8};
ocn_cell = {ocn0; ocn7; ocn8};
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

%% close simulink model
close_system(mymodel, 0);
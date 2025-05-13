%% 08.28.2024
% Testing sumblk implementation in feedback loop

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% initializing testbench
% specify time-domain input signal
input_freq = 1e3; % transient input frequency in Hz
Fs = 5000; % number of samples
t_start = 0;
t_stop = 3/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

%% closed loop:
% assign sources and sinks
sine1 = SineSource('sine1', input_freq, 1e-3, 2.5, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
sig_out.set_VICM(2.5); % set VOCM

% create soft cells
Gm1 = GmClass("Gm1", 0.0013, 20, -1, 0, mymodel);
Gm1.set_VICM(2.5);
integ1 = integClass("integ1", 1/(3e-12), 20, 3e7, 10e-12, mymodel);

% route input & output ports
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(Gm1, 1, integ1, 1, mymodel);
series_route(integ1, 1, sig_out, 1, mymodel);

% route feedback
loop_cells = {Gm1, integ1};
voltsum = feedback_route_voltage("voltsum", "-", 1, 1, sine1, 1, integ1, 1, Gm1, 1, integ1, 1, loop_cells, mymodel);

% complete tf routing
[H, L] = connect_route_with_openloop({Gm1, integ1, voltsum}, voltsum, 1, integ1, 1);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);

%% plotting responses
% % view frequency-domain response using bode plots
% figure()
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h,'FreqUnits','Hz');
% 
% % run Simulink time-domain simulation & retrieve results
% out = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't'); 
% 
% % plot time-domain response
% figure();
% hold on;
% % plot(out.tout, out.sig_inO);
% % plot(out.tout, out.sig_outO);
% plot(out.tout, out.sig_in);
% plot(out.tout, out.sig_out);
% legend('Input (CL)', 'Output (CL)');
% xlabel('Time (s)'); 
% ylabel('Signal Amplitude');
% title('Time Domain Response');
% xlim([t_start t_stop]);
% hold off;

% close simulink environment
close_system(mymodel, 0);

%% netlist automation
dump = dump + "\closed_loop";

% create netlist
netlist_top = netlist_top_level_gen(1e5, 0.01, 5, 0, 10e-12, dump);
netlist_Gm1 = netlist_soft_cell_gen(Gm1, netlist_top, dump);
netlist_integ1 = netlist_soft_cell_gen(integ1, netlist_top, dump);
netlist_voltsum = netlist_soft_cell_gen(voltsum, netlist_top, dump);
netlist_series_route(netlist_top, "Gm1", "integ1");
netlist_sumblk_route(netlist_top, "voltsum", "input", "output", "Gm1");
netlist_cmfb = netlist_cmfb_gen(netlist_top, Gm1.chart, -1, dump);

% for now to bias the input of Gm1, add the following lines to netlist_top:
fid = fopen(netlist_top, 'a+');
fprintf(fid, '\n// temp DC bias to Gm1 input\n');
fprintf(fid, 'Rbias_p (voltsum_voutp VCM) resistor r=1T c=0\n');
fprintf(fid, 'Rbias_m (voltsum_voutm VCM) resistor r=1T c=0\n');
fclose('all');

% specify simulation type
[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase("vin", "vout", netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_loopgain_mag_phase("voltsum", netlist_top, dump);

% produce shellscript
myshellscript = generate_shellscript("myshellscript", {net1, net2}, {ocn1, ocn2}, 0, dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...

%% post-processing
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data1_mag), fullfile(dump, data1_phase));
[loopgain_mag, loopgain_phase, ls] = post_plot_gain_mag_phase(fullfile(dump, data2_mag), fullfile(dump, data2_phase));

schematic_mag = fullfile(dump + "\schematic_data", 'dB_ACL_mag.txt');
schematic_phase = fullfile(dump + "\schematic_data", 'dB_ACL_phase.txt');
fid_mag = fopen(schematic_mag);
fid_phase = fopen(schematic_phase);
Cmag = textscan(fid_mag, "%s %s");
Cphase = textscan(fid_phase, "%s %s");
fclose('all');

freq_cell = Cmag{1}; gain_cell = Cmag{2}; phase_cell = Cphase{2};
array_ln = length(freq_cell);
freq1 = zeros(array_ln, 1);
gain1 = freq1; phase1 = freq1;

for i = 1:1:array_ln
    % convert spectre string to number
    freq1(i) = spectre2num(freq_cell{i});
    gain1(i) = spectre2num(gain_cell{i});
    phase1(i) = spectre2num(phase_cell{i});
end

schematic_mag = fullfile(dump + "\schematic_data", 'dB_LG_mag.txt');
schematic_phase = fullfile(dump + "\schematic_data", 'dB_LG_phase.txt');
fid_mag = fopen(schematic_mag);
fid_phase = fopen(schematic_phase);
Cmag = textscan(fid_mag, "%s %s");
Cphase = textscan(fid_phase, "%s %s");
fclose('all');

freq_cell = Cmag{1}; gain_cell = Cmag{2}; phase_cell = Cphase{2};
array_ln = length(freq_cell);
freq2 = zeros(array_ln, 1);
gain2 = freq2; phase2 = freq2;

for i = 1:1:array_ln
    % convert spectre string to number
    freq2(i) = spectre2num(freq_cell{i});
    gain2(i) = spectre2num(gain_cell{i});
    phase2(i) = spectre2num(phase_cell{i});
end

figure()
title("Netlist vs. Schematic Simulations (Closed-Loop)")
hold on
yyaxis left
plot(log10(s), gain_mag);
plot(log10(freq1), gain1);
ylabel("Magnitude (dB)");
yyaxis right
plot(log10(s), gain_phase);
plot(log10(freq1), phase1);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Schematic Gain', 'Netlist Phase', 'Schematic Phase');
hold off

figure()
title("Netlist vs. Schematic Simulations (Loop Gain)")
hold on
yyaxis left
plot(log10(ls), loopgain_mag);
plot(log10(freq2), gain2);
ylabel("Magnitude (dB)");
yyaxis right
plot(log10(ls), loopgain_phase);
plot(log10(freq2), phase2);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Schematic Gain', 'Netlist Phase', 'Schematic Phase');
hold off
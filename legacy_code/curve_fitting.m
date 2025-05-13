% 12.10.2024
% Fitting gain curve into closed-form equation

cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project'

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

cd C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\timedomain\triode_backannotation
textfile = "source1_out_to_Av1_out_DC_gain_vs_vid.txt";

% reading OCEAN data file:
% open textfile and extract strings
fid = fopen(textfile);
C = textscan(fid, '%s %s', 'headerlines', 3);
% C: time (s)     waveform (V)
fclose(fid);

% extract data from textfile
vid_cell = C{1};
gain_cell = C{2};

num_matrix = size(vid_cell);
num = num_matrix(1);
vid = zeros(num, 1);
gain = zeros(num, 1);

for i = 1:1:num
    % convert cell array of spectre strings to numerical array
    vid(i) = spectre2num(vid_cell{i});
    gain(i) = spectre2num(gain_cell{i});
end

% remove all NaN rows from arrays
index = isnan(gain);
gain(index) = []; vid(index) = [];

% fitting gain curve into 1/(x^n) form
% p = polyfit(vid, (1./gain), 7);
% gain_fit = 1./(polyval(p, vid));
% % gain_fit(1) = gain(1);
gain_fit = 21.5.*sqrt(1.8 - abs(vid));

% plot gain vs. vid curve
figure()
title("DC Gain vs. vid Curve")
hold on
plot(vid, gain);
plot(vid, gain_fit);
legend('Simulation', 'Polyfit');
ylabel("DC Gain");
xlabel("Differential Input Voltage (V)");
hold off


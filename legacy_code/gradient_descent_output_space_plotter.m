% 8.15.2024
% Testing gradient descent algorithm for VCASN/VCASP optimization
% Plotting DC gain output space for debugging algorithm

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

mypath = 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\code_study';
myfile = 'grid_search_Gm1.log';
logfile = fullfile(mypath, myfile);

% open textfile and extract data
fid = fopen(logfile, 'r');
C = textscan(fid, '%s %s %s', 'headerlines', 4);
% C: VCASN (V)    VCASP (V)    DC Gain (dB)
fclose(fid);

step_size = 0.1;
VCASN = 0:step_size:5;
VCASP = 0:step_size:5;

% convert data to numbers
data_len = length(C{1});
gain_array = zeros(data_len, 1);
VCASN_array = zeros(data_len, 1);
VCASP_array = zeros(data_len, 1);

for i = 1:1:data_len
    VCASN_array(i) = spectre2num(C{1}{i});
    VCASP_array(i) = spectre2num(C{2}{i});
    gain_array(i) = spectre2num(C{3}{i});
end

% convert data to matrix form
side_len = length(VCASN);
gain_matrix = zeros(side_len, side_len);
for k = 1:1:data_len
    y_coord = round(VCASN_array(k)/step_size + 1);
    x_coord = round(VCASP_array(k)/step_size + 1);
    gain_matrix(y_coord, x_coord) = gain_array(k);
end

min_gain = min(gain_array); max_gain = max(gain_array);

% plot data in 3D
figure()
surf(VCASP, VCASN, -gain_matrix);
colormap lines
ylabel('VCASN (V)');
xlabel('VCASP (V)');
zlabel('Inverted DC Gain (dB)');

% plot data in 3D
figure()
surf(VCASP, VCASN, -gain_matrix);
colormap jet
ylabel('VCASN (V)');
xlabel('VCASP (V)');
zlabel('Inverted DC Gain (dB)');


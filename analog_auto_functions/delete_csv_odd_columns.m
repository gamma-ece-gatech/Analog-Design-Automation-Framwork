% 8.14.2025
% Deletes odd columns (starting from 1st column) of a .csv file specified.
% After exporting data from Cadence into .csv format, the odd rows are
% repeated as the X-values of the graph. Removing the odd rows (when the
% x-axis values are already known) can halve the size of the spreadsheet.

% find csv files
clear; clc;
path = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\gmID_automation\gmID_charts_FreePDK_45nm_VTG_0.3V";
files = {
    "pmos_cgs_vs_W.csv";
    "pmos_cgd_vs_W.csv"
};

% loop through all .csv files
for i = 1:1:length(files)
    % read old .csv file
    old_csv = fullfile(path, files{i});
    old_matrix = readmatrix(old_csv);
    
    % remove every odd column
    new_matrix = old_matrix;
    new_matrix(:, 1:2:end) = [];

    % write to new .csv file
    new_csv = fullfile(path, "compressed_" + files{i});
    writematrix(new_matrix, new_csv);
end

fclose('all');
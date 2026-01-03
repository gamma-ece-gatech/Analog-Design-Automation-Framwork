function [poles_array, zeros_array] = post_extract_pole_zero(textfile_poles, textfile_zeros)
    % Extract pole and zero arrays from simulation data
    % produced via OCEAN script.

    % Inputs:
    %   textfile_poles [str]: path to .txt file storing poles information
    %   textfile_zeros [str]: path to. txt file storing zeros information

    % Outputs:
    %   poles [num array]: poles array (Hz)
    %   zeros [num array]: zeros array (Hz)

    % open textfile and extract strings
    fid_poles = fopen(textfile_poles);
    poles_cell = textscan(fid_poles, '%s %s', 'headerlines', 3);
    % C: qfactor    poles
    fclose(fid_poles);

    fid_zeros = fopen(textfile_zeros);
    zeros_cell = textscan(fid_zeros, '%s %s', 'headerlines', 3);
    % C: qfactor    zeros
    fclose(fid_zeros);

    %% extract data from textfile
    poles_cell = poles_cell{2};
    zeros_cell = zeros_cell{2};
    num_matrix = size(poles_cell);
    pnum = num_matrix(1);
    num_matrix = size(zeros_cell);
    znum = num_matrix(1);
    poles_array = zeros(pnum, 1);
    zeros_array = zeros(znum, 1);

    for i = 1:1:pnum
        % convert cell array of spectre strings to numerical array
        poles_array(i) = spectre2num(poles_cell{i});
    end
    for i = 1:1:znum
        % convert cell array of spectre strings to numerical array
        zeros_array(i) = spectre2num(zeros_cell{i});
    end
end
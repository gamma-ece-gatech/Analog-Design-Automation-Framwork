function crossing_times = post_extract_crossings(textfile)
    % Extract crossing times per cycle from simulation data
    % produced via OCEAN script.

    % Inputs:
    %   textfile [str]: path to .txt file storing crossings transient
    %       simulation results

    % Outputs:
    %   crossing_times [num array]: crossings times across cycles (s)

    % open textfile and extract strings
    fid = fopen(textfile);
    times_cell = textscan(fid, '%s %s', 'headerlines', 3);
    % C: cycles    crossings (s)
    fclose(fid);

    %% extract data from textfile
    % cycles_cell = times_cell{1};
    crossing_cell = times_cell{2};
    num_matrix = size(crossing_cell);
    num = num_matrix(1);
    crossing_times = zeros(num, 1);

    for i = 1:1:num
        % convert cell array of spectre strings to numerical array
        crossing_times(i) = spectre2num(crossing_cell{i});
    end
end
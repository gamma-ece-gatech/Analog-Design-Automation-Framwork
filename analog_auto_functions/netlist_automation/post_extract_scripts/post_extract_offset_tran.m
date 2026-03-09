function [offset_rise, offset_fall] = post_extract_offset_tran(textfile)
    % Extract rising and falling transient offsets (1 sigma standard 
    % deviation) from simulation data produced via OCEAN script.

    % Inputs:
    %   textfile [str]: path to .txt file storing monte carlo offset
    %       results

    % Outputs:
    %   offset_rise [num]: input-referred rising-edge offset (V)
    %   offset_fall [num]: input-referred falling-edge offset (V)

    % open textfile and extract strings
    fid = fopen(textfile);
    offsets_cell = textscan(fid, '%s %s', 'headerlines', 2);
    fclose(fid);

    %% extract data from textfile
    rise_cell = offsets_cell{1};
    fall_cell = offsets_cell{2};
    num = length(rise_cell);
    rising_offsets = zeros(num, 1);
    falling_offsets = zeros(num, 1);
    for i = 1:1:num
        % convert cell array of spectre strings to numerical array
        rising_offsets(i) = spectre2num(rise_cell{i});
        falling_offsets(i) = spectre2num(fall_cell{i});
    end
    offset_rise = std(rising_offsets);
    offset_fall = std(falling_offsets);
end
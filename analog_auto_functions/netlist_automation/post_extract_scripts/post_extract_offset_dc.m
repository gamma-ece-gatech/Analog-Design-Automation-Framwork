function offset = post_extract_offset_dc(textfile)
    % Extract offset (1 sigma standard deviation) from simulation data
    % produced via OCEAN script.

    % Inputs:
    %   textfile [str]: path to .txt file storing monte carlo offset
    %       results

    % Outputs:
    %   offset [num]: input-referred offset (V)

    % open textfile and extract strings
    fid = fopen(textfile);
    offsets_cell = textscan(fid, '%s', 'headerlines', 2);
    % C: cycles    crossings (s)
    fclose(fid);

    %% extract data from textfile
    offsets_cell = offsets_cell{1};
    num = length(offsets_cell);
    offsets = zeros(num, 1);
    for i = 1:1:num
        % convert cell array of spectre strings to numerical array
        offsets(i) = spectre2num(offsets_cell{i});
    end
    offset = std(offsets);
end
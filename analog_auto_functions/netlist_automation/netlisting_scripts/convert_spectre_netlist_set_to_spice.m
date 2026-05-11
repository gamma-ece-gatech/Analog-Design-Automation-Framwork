function [top_level_spice, spice_netlists] = convert_spectre_netlist_set_to_spice(top_level_netlist, output_dir)
    % Converts a Spectre netlist and its local include tree to SPICE.
    %
    % Inputs:
    %   top_level_netlist [str]: path to the top-level Spectre netlist
    %   output_dir [str, optional]: directory to write .sp files into.
    %       Defaults to the same directory as top_level_netlist.
    %
    % Outputs:
    %   top_level_spice [str]: path to converted top-level SPICE netlist
    %   spice_netlists [cell array]: paths to all converted SPICE netlists

    if nargin < 2 || matches(string(output_dir), "")
        output_dir = fileparts(top_level_netlist);
    end

    top_level_netlist = string(top_level_netlist);
    output_dir = string(output_dir);

    converted = containers.Map('KeyType', 'char', 'ValueType', 'char');
    spice_netlists = convert_recursive(top_level_netlist);
    top_level_spice = string(converted(char(top_level_netlist)));

    function converted_list = convert_recursive(curr_netlist)
        curr_netlist = string(curr_netlist);
        key = char(curr_netlist);
        if isKey(converted, key)
            converted_list = string(converted(key));
            return
        end

        include_paths = find_local_includes(curr_netlist);
        converted_list = strings(0, 1);
        for idx = 1:1:length(include_paths)
            converted_list = [converted_list; convert_recursive(include_paths{idx})]; %#ok<AGROW>
        end

        [~, name, ~] = fileparts(curr_netlist);
        spice_path = fullfile(output_dir, name + ".sp");
        convert_spectre_netlist_to_spice(curr_netlist, spice_path, include_paths);
        converted(key) = char(spice_path);
        converted_list = unique([converted_list; string(spice_path)], 'stable');
    end
end

function include_paths = find_local_includes(netlist_path)
    % Collect includes that live alongside the current netlist.

    fid = fopen(netlist_path, 'r');
    include_paths = {};
    netlist_dir = string(fileparts(netlist_path));

    while true
        tline = fgetl(fid);
        if ~ischar(tline)
            break
        end

        token = regexp(strtrim(tline), '^include\s+"([^"]+)"', 'tokens', 'once');
        if isempty(token)
            continue
        end

        include_name = string(token{1});
        if contains(include_name, filesep)
            continue
        end

        candidate = fullfile(netlist_dir, include_name);
        if isfile(candidate)
            include_paths{end+1, 1} = string(candidate); %#ok<AGROW>
        end
    end

    fclose(fid);
end

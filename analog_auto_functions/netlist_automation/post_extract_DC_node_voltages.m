function node_voltage = post_extract_DC_node_voltages(net_name, spectre_dc)
    % Extract the top-level DC node voltage of a given netname from 
    % spectre.dc.

    % Inputs:
    %   net_name [str]: name of the net whose DC node voltage we want
    %   spectre_dc [str]: path to spectre.dc

    % Outputs:
    %   node_voltage [num]: numerical value of desired DC node voltage

    % open textfile and extract strings (should be singular string)
    fid = fopen(spectre_dc, 'r');
    while true
        tline = fgetl(fid);
        if ~ischar(tline)
            error(2, 'ERROR: Net "%s" not found in spectre.dc!\n', net_name);
        end

        % search for net_name in spectre.dc
        if contains(tline, net_name) 
            C = textscan(tline, '%s %s');
            break
        end
    end
    fclose('all');

    % extract node voltage from cell array
    node_voltage = C{2}{1};

    % convert spectre string to numerical voltage
    node_voltage = spectre2num(node_voltage);
end
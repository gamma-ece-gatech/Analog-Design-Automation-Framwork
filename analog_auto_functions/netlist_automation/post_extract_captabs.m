function cap = post_extract_captabs(net, soft_cell, textfile)
    % Extracts node capacitance at specified net from captab dc simulation.
    % If the node is internal to a soft cell / subcircuit, specify the soft
    % cell / subcircuit name.

    % Inputs:
    %   net [str]: name of the net at which we wish to extract the node capacitance
    %   soft_cell [str]: name of soft cell/subcircuit containing the net
    %       *if net is at the top-level, set soft_cell = "none"
    %   textfile [str]: path to .txt file storing output impedance data

    % Outputs:
    %   Cin [num]: input capacitance
    %   Cout [num]: output capacitance
    %   Cs [num]: compensation capacitance (0 if it doesn't exist)

    % open textfile and extract data
    fid = fopen(textfile);
    
    % determine node name
    if matches(soft_cell, "none")
        node_name = net;
    else
        node_name = sprintf('inst_%s.%s', soft_cell, net);
    end

    % search textfile for inst_soft_cell.net
    found_node = 0; data_line = '';
    while true
        tline = fgetl(fid);
        if ~ischar(tline)
            break
        end
        
        % find section containing the node we want
        if contains(tline, node_name + " : " + node_name)
            found_node = 1;
        end

        % print out data line of appropriate section
        if found_node && contains(tline, "Total")
            data_line = tline;
            break
        end
    end
    fclose(fid);

    if isempty(data_line) % no data matching node name found
        error('ERROR: Data cannot be found! %s does not seem to be a valid net in the top-level netlist.\n', node_name);
    else
        % return total capacitance from node
        cap_spectre = extractAfter(data_line, "Total    = ");
        cap = spectre2num(cap_spectre);
    end
end
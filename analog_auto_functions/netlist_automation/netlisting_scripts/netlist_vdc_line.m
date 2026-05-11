function line = netlist_vdc_line(instance_name, node_pos, node_neg, dc_value, simulator)
    % Returns a simulator-specific DC voltage source line.

    arguments
        instance_name {mustBeTextScalar}
        node_pos {mustBeTextScalar}
        node_neg {mustBeTextScalar}
        dc_value {mustBeTextScalar}
        simulator {mustBeTextScalar}
    end

    simulator = lower(string(simulator));
    instance_name = string(instance_name);
    node_pos = string(node_pos);
    node_neg = string(node_neg);
    dc_value = string(dc_value);

    if matches(simulator, "spectre")
        line = sprintf('%s (%s %s) vsource dc=%s type=dc', instance_name, node_pos, node_neg, dc_value);
    elseif matches(simulator, "spice")
        line = sprintf('%s %s %s DC %s', ensure_prefix(instance_name, "V"), node_pos, node_neg, dc_value);
    else
        error('ERROR: Unsupported simulator "%s".', simulator);
    end
end

function name_out = ensure_prefix(name_in, prefix)
    if startsWith(upper(string(name_in)), upper(string(prefix)))
        name_out = string(name_in);
    else
        name_out = string(prefix) + string(name_in);
    end
end

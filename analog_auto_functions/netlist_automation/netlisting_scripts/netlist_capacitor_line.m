function line = netlist_capacitor_line(instance_name, node_pos, node_neg, value, simulator)
    % Returns a simulator-specific capacitor line.

    arguments
        instance_name {mustBeTextScalar}
        node_pos {mustBeTextScalar}
        node_neg {mustBeTextScalar}
        value {mustBeTextScalar}
        simulator {mustBeTextScalar}
    end

    simulator = lower(string(simulator));
    instance_name = string(instance_name);
    node_pos = string(node_pos);
    node_neg = string(node_neg);
    value = string(value);

    if matches(simulator, "spectre")
        line = sprintf('%s (%s %s) capacitor c=%s', instance_name, node_pos, node_neg, value);
    elseif matches(simulator, "spice")
        line = sprintf('%s %s %s %s', ensure_prefix(instance_name, "C"), node_pos, node_neg, value);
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

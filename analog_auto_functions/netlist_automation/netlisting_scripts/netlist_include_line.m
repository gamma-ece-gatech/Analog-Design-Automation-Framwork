function line = netlist_include_line(filepath, simulator)
    % Returns a simulator-specific include line.

    arguments
        filepath {mustBeTextScalar}
        simulator {mustBeTextScalar}
    end

    filepath = string(filepath);
    simulator = lower(string(simulator));

    if matches(simulator, "spectre")
        line = sprintf('include "%s"', filepath);
    elseif matches(simulator, "spice")
        line = sprintf('.include "%s"', filepath);
    else
        error('ERROR: Unsupported simulator "%s".', simulator);
    end
end

function line = netlist_comment(text, simulator)
    % Returns a simulator-specific comment line.

    arguments
        text {mustBeTextScalar}
        simulator {mustBeTextScalar}
    end

    simulator = lower(string(simulator));
    text = string(text);

    if matches(simulator, "spectre")
        line = "// " + text;
    elseif matches(simulator, "spice")
        line = "* " + text;
    else
        error('ERROR: Unsupported simulator "%s".', simulator);
    end
end

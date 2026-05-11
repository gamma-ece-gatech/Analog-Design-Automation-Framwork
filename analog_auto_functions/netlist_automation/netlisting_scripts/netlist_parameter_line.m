function line = netlist_parameter_line(parameter_text, simulator)
    % Returns a simulator-specific parameter declaration line.

    arguments
        parameter_text {mustBeTextScalar}
        simulator {mustBeTextScalar}
    end

    simulator = lower(string(simulator));
    parameter_text = string(parameter_text);

    if matches(simulator, "spectre")
        line = "parameters " + parameter_text;
    elseif matches(simulator, "spice")
        line = ".param " + parameter_text;
    else
        error('ERROR: Unsupported simulator "%s".', simulator);
    end
end

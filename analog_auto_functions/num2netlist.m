function formatted_num = num2netlist(num, simulator)
    % Converts a number to a simulator-specific netlist string.
    % Supported simulators: spectre, spice.

    arguments
        num
        simulator {mustBeTextScalar}
    end

    simulator = lower(string(simulator));
    if matches(simulator, "spectre")
        formatted_num = num2spectre(num);
    elseif matches(simulator, "spice")
        formatted_num = num2spice(num);
    else
        error('ERROR: Unsupported simulator "%s".', simulator);
    end
end

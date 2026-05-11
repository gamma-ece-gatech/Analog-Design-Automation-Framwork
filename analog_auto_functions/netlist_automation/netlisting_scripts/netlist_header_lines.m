function lines = netlist_header_lines(description, simulator)
    % Returns generic header lines for a simulator netlist.

    arguments
        description {mustBeTextScalar}
        simulator {mustBeTextScalar}
    end

    simulator = lower(string(simulator));
    curr_time = string(datetime("now"));

    if matches(simulator, "spectre")
        comment = "//";
        lines = [
            comment + " Netlist generated on: " + curr_time
            comment + " Generated for: spectre"
            comment + " " + description
            ""
            "simulator lang=spectre"
            "global 0"
        ];
    elseif matches(simulator, "spice")
        comment = "*";
        lines = [
            comment + " Netlist generated on: " + curr_time
            comment + " Generated for: spice"
            comment + " " + description
            ""
            ".global 0"
        ];
    else
        error('ERROR: Unsupported simulator "%s".', simulator);
    end
end

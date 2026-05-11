function spice_netlist = convert_spectre_netlist_to_spice(spectre_netlist, spice_netlist, local_include_paths)
    % Converts one Spectre-format netlist file into a SPICE-format netlist.
    %
    % Inputs:
    %   spectre_netlist [str]: input Spectre netlist path
    %   spice_netlist [str, optional]: output SPICE path
    %   local_include_paths [cell array, optional]: local includes to
    %       rewrite from .scs to .sp in the emitted file
    %
    % Outputs:
    %   spice_netlist [str]: output SPICE path

    if nargin < 2 || matches(string(spice_netlist), "")
        [folder, name, ~] = fileparts(spectre_netlist);
        spice_netlist = fullfile(folder, name + ".sp");
    end
    if nargin < 3
        local_include_paths = {};
    end

    spectre_netlist = string(spectre_netlist);
    spice_netlist = string(spice_netlist);

    include_map = containers.Map('KeyType', 'char', 'ValueType', 'char');
    for idx = 1:1:length(local_include_paths)
        include_path = string(local_include_paths{idx});
        [~, include_name, include_ext] = fileparts(include_path);
        include_map(char(include_name + include_ext)) = char(include_name + ".sp");
    end

    fid_in = fopen(spectre_netlist, 'r');
    fid_out = fopen(spice_netlist, 'wt+');

    while true
        tline = fgetl(fid_in);
        if ~ischar(tline)
            break
        end

        converted_lines = convert_line(string(tline), include_map);
        for line_idx = 1:1:length(converted_lines)
            fprintf(fid_out, '%s\n', converted_lines(line_idx));
        end
    end

    fclose(fid_in);
    fclose(fid_out);
end

function converted_lines = convert_line(tline, include_map)
    line = strtrim(tline);
    converted_lines = string.empty(0, 1);

    if strlength(line) == 0
        converted_lines = "";
        return
    end

    if startsWith(line, "//")
        converted_lines = "* " + extractAfter(line, 2);
        return
    end

    if matches(line, "simulator lang=spectre")
        converted_lines = "* simulator lang=spectre";
        return
    end

    if startsWith(line, "global ")
        converted_lines = "." + line;
        return
    end

    if startsWith(line, "include ")
        converted_lines = rewrite_include(line, include_map);
        return
    end

    if startsWith(line, "parameters ")
        converted_lines = ".param " + extractAfter(line, "parameters ");
        return
    end

    subckt = regexp(line, '^subckt\s+(\S+)\s+\(([^)]*)\)\s*$', 'tokens', 'once');
    if ~isempty(subckt)
        converted_lines = ".subckt " + string(subckt{1}) + " " + normalize_nodes(subckt{2});
        return
    end

    ends_line = regexp(line, '^ends\s+(\S+)\s*$', 'tokens', 'once');
    if ~isempty(ends_line)
        converted_lines = ".ends " + string(ends_line{1});
        return
    end

    vdc = regexp(line, '^(\S+)\s+\(([^)]*)\)\s+vsource\s+dc=([^\s]+)\s+type=dc\s*$', 'tokens', 'once');
    if ~isempty(vdc)
        nodes = split_nodes(vdc{2});
        converted_lines = string(sprintf('%s %s %s DC %s', prefix_if_needed(vdc{1}, "V"), nodes(1), nodes(2), vdc{3}));
        return
    end

    idc = regexp(line, '^(\S+)\s+\(([^)]*)\)\s+isource\s+dc=([^\s]+)\s+type=dc\s*$', 'tokens', 'once');
    if ~isempty(idc)
        nodes = split_nodes(idc{2});
        converted_lines = string(sprintf('%s %s %s DC %s', prefix_if_needed(idc{1}, "I"), nodes(1), nodes(2), idc{3}));
        return
    end

    sine_src = regexp(line, '^(\S+)\s+\(([^)]*)\)\s+vsource\s+(.*type=sine.*)$', 'tokens', 'once');
    if ~isempty(sine_src)
        converted_lines = convert_sine_source(string(sine_src{1}), string(sine_src{2}), string(sine_src{3}));
        return
    end

    pulse_src = regexp(line, '^(\S+)\s+\(([^)]*)\)\s+vsource\s+(.*type=pulse.*)$', 'tokens', 'once');
    if ~isempty(pulse_src)
        converted_lines = convert_pulse_source(string(pulse_src{1}), string(pulse_src{2}), string(pulse_src{3}));
        return
    end

    resistor = regexp(line, '^(\S+)\s+\(([^)]*)\)\s+resistor\s+r=([^\s]+)(?:\s+c=([^\s]+))?\s*$', 'tokens', 'once');
    if ~isempty(resistor)
        nodes = split_nodes(resistor{2});
        converted_lines = string(sprintf('%s %s %s %s', prefix_if_needed(resistor{1}, "R"), nodes(1), nodes(2), resistor{3}));
        return
    end

    capacitor = regexp(line, '^(\S+)\s+\(([^)]*)\)\s+capacitor\s+c=([^\s]+)\s*$', 'tokens', 'once');
    if ~isempty(capacitor)
        nodes = split_nodes(capacitor{2});
        converted_lines = string(sprintf('%s %s %s %s', prefix_if_needed(capacitor{1}, "C"), nodes(1), nodes(2), capacitor{3}));
        return
    end

    mosfet = regexp(line, '^(\S+)\s+\(([^)]*)\)\s+(\S+)\s+(.*)$', 'tokens', 'once');
    if ~isempty(mosfet) && any(startsWith(string(mosfet{1}), ["M", "B"]))
        nodes = normalize_nodes(mosfet{2});
        converted_lines = string(sprintf('%s %s %s %s', prefix_if_needed(mosfet{1}, "M"), nodes, mosfet{3}, mosfet{4}));
        return
    end

    subckt_inst = regexp(line, '^(\S+)\s+\(([^)]*)\)\s+(\S+)\s*$', 'tokens', 'once');
    if ~isempty(subckt_inst)
        nodes = normalize_nodes(subckt_inst{2});
        converted_lines = string(sprintf('%s %s %s', prefix_if_needed(subckt_inst{1}, "X"), nodes, subckt_inst{3}));
        return
    end

    converted_lines = line;
end

function line = rewrite_include(include_line, include_map)
    token = regexp(include_line, '^include\s+"([^"]+)"', 'tokens', 'once');
    include_name = string(token{1});
    rewritten_name = include_name;
    if isKey(include_map, char(include_name))
        rewritten_name = string(include_map(char(include_name)));
    end
    line = '.include "' + rewritten_name + '"';
end

function line = convert_sine_source(instance_name, node_text, attr_text)
    nodes = split_nodes(node_text);
    dc_value = extract_attr(attr_text, "dc");
    ampl = extract_attr(attr_text, "ampl");
    freq = extract_attr(attr_text, "freq");
    phase = extract_attr(attr_text, "sinephase");

    if strlength(phase) == 0
        phase = "0";
    end

    % Spectre "ampl" is the sine amplitude around the DC offset.
    line = string(sprintf('%s %s %s SIN(%s %s %s 0 0 %s)', prefix_if_needed(instance_name, "V"), ...
        nodes(1), nodes(2), dc_value, ampl, freq, phase));
end

function line = convert_pulse_source(instance_name, node_text, attr_text)
    nodes = split_nodes(node_text);
    val0 = extract_attr(attr_text, "val0");
    val1 = extract_attr(attr_text, "val1");
    delay = extract_attr(attr_text, "delay");
    rise = extract_attr(attr_text, "rise");
    fall = extract_attr(attr_text, "fall");
    width = extract_attr(attr_text, "width");
    period = extract_attr(attr_text, "period");

    if strlength(delay) == 0
        delay = "0";
    end

    line = string(sprintf('%s %s %s PULSE(%s %s %s %s %s %s %s)', prefix_if_needed(instance_name, "V"), ...
        nodes(1), nodes(2), val0, val1, delay, rise, fall, width, period));
end

function value = extract_attr(attr_text, attr_name)
    token = regexp(attr_text, attr_name + "=([^\s]+)", 'tokens', 'once');
    if isempty(token)
        value = "";
    else
        value = string(token{1});
    end
end

function nodes = split_nodes(node_text)
    nodes = regexp(strtrim(node_text), '\s+', 'split');
    nodes = string(nodes);
end

function node_string = normalize_nodes(node_text)
    node_string = strjoin(split_nodes(node_text), " ");
end

function name_out = prefix_if_needed(name_in, prefix)
    name_in = string(name_in);
    prefix = string(prefix);
    if startsWith(upper(name_in), upper(prefix))
        name_out = name_in;
    else
        name_out = prefix + name_in;
    end
end

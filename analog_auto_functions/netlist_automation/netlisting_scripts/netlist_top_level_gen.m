function netlist = netlist_top_level_gen(VDD, VSS, path, PDK, simulator)
    % This netlist initializes a top-level netlist for a system and creates
    % sources & loads. It will be populated by series_route_netlist,
    % create_CMFB_netlist, etc.

    % Inputs:
    %   VDD [num]: numerical value of system top supply
    %   VSS [num]: numerical value of system bottom supply
    %   path [str]: directory to create top-level netlist in
    %   PDK [str]: name of PDK used to model the system
    %   simulator [str]: netlist syntax to generate ("spectre" default,
    %       or "spice")

    % Outputs:
    %   netlist [str]: path to top-level netlist
    
    if nargin < 5
        simulator = "spectre";
    end

    simulator = lower(string(simulator));
    if matches(simulator, "spectre")
        filename = "top_level_netlist.scs";
    elseif matches(simulator, "spice")
        filename = "top_level_netlist.sp";
    else
        error('ERROR: Unsupported simulator "%s".', simulator);
    end

    netlist = fullfile(path, filename);
    fid = fopen(netlist, 'wt+');

    % write header
    header_lines = netlist_header_lines("Programmatically created top-level netlist.", simulator);
    write_lines(fid, header_lines);

    % initialize simulation / includes
    include_lines = resolve_model_include_lines(PDK, simulator);
    for k = 1:1:numel(include_lines)
        fprintf(fid, '%s\n', include_lines(k));
    end
    if isempty(include_lines) && matches(simulator, "spice")
        warning('SPICE model include is not configured for PDK "%s". Top-level netlist was generated without model includes.', PDK);
    end
    fprintf(fid, '%s\n\n', netlist_parameter_line("temperature=27 VDD=" + num2netlist(VDD, simulator) + " VSS=" + num2netlist(VSS, simulator), simulator));

    % create sources & sinks
    write_lines(fid, [netlist_comment("instantiate sources and sinks", simulator)]);
    fprintf(fid, '%s\n', netlist_vdc_line("V0", "VDD", "0", "VDD", simulator));
    fprintf(fid, '%s\n', netlist_vdc_line("V1", "VSS", "0", "VSS", simulator));
    fprintf(fid, '%s\n', netlist_vdc_line("V2", "VCM", "0", "0.5*VDD", simulator));
    fprintf(fid, '\n');

    write_lines(fid, [netlist_comment("instantiate soft cells", simulator)]);
    fclose(fid);
end

function write_lines(fid, lines)
    for k = 1:1:length(lines)
        fprintf(fid, '%s\n', lines(k));
    end
end

function include_lines = resolve_model_include_lines(PDK, simulator)
    include_lines = strings(0, 1);

    if ~matches(simulator, "spectre")
        return
    end

    cfg = get_project_config();
    include_lines = project_config_model_include(cfg, PDK, simulator);
end

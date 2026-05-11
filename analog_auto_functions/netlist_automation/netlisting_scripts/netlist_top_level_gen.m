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
    if matches(PDK, "3400_180nm") && matches(simulator, "spectre")
        fprintf(fid, '%s\n', netlist_include_line("/nethome/sli741/automation_proj/Modelfile_180n.scs", simulator));
    elseif matches(PDK, "FreePDK_45nm_VTG")
        fprintf(fid, '%s\n', netlist_include_line("/nethome/sli741/freepdk/FreePDK45/ncsu_basekit/models/hspice/tran_models/models_nom/PMOS_VTG.inc", simulator));
        fprintf(fid, '%s\n', netlist_include_line("/nethome/sli741/freepdk/FreePDK45/ncsu_basekit/models/hspice/tran_models/models_nom/NMOS_VTG.inc", simulator));
    elseif matches(PDK, "TSMC_65nmLP_lvt") && matches(simulator, "spectre")
        fprintf(fid, 'include "/tools/tsmc/shared/tsmc65ic61/tsmcN65/../models/spectre/toplevel.scs" section=tt_lib"\n');
    elseif matches(simulator, "spice")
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

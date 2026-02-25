function netlist = netlist_top_level_gen(VDD, VSS, path, PDK)
    % This netlist initializes a top-level netlist for a system and creates
    % sources & loads. It will be populated by series_route_netlist,
    % create_CMFB_netlist, etc.

    % Inputs:
    %   VDD [num]: numerical value of system top supply
    %   VSS [num]: numerical value of system bottom supply
    %   path [str]: directory to create top-level netlist in
    %   PDK [str]: name of PDK used to model the system

    % Outputs:
    %   netlist [str]: path to top-level netlist
    
    % create .scs file storing netlist
    filename = "top_level_netlist.scs";
    netlist = fullfile(path, filename);
    % edit(netlist);
    fid = fopen(netlist, 'wt+');

    % write header
    curr_time = string(datetime("now"));
    fprintf(fid, '// Netlist generated on: %s\n', curr_time);
    fprintf(fid, '// Generated for: spectre\n');
    fprintf(fid, "// Programmatically created top-level netlist.\n");
    fprintf(fid, '\n');

    % initalize simulation
    fprintf(fid, 'simulator lang=spectre\n');
    fprintf(fid, 'global 0\n');
    if matches(PDK, "3400_180nm")
        fprintf(fid, 'include "/nethome/sli741/automation_proj/Modelfile_180n.scs"\n');
    elseif matches(PDK, "FreePDK_45nm_VTG")
        fprintf(fid, 'include "/nethome/sli741/freepdk/FreePDK45/ncsu_basekit/models/hspice/tran_models/models_nom/PMOS_VTG.inc"\n');
        fprintf(fid, 'include "/nethome/sli741/freepdk/FreePDK45/ncsu_basekit/models/hspice/tran_models/models_nom/NMOS_VTG.inc"\n');
    elseif matches(PDK, "TSMC_65nmLP_lvt")
        fprintf(fid, 'include "/tools/tsmc/shared/tsmc65ic61/tsmcN65/../models/spectre/toplevel.scs" section=tt_lib"\n');
    end
    parameters_string = "parameters temperature=27 VDD=" + num2spectre(VDD) + " VSS=" + num2spectre(VSS) + "\n\n";
    fprintf(fid, parameters_string);

    % create sources & sinks
    fprintf(fid, '// instantiate sources and sinks\n');
    fprintf(fid, 'V0 (VDD 0) vsource dc=VDD type=dc\n');
    fprintf(fid, 'V1 (VSS 0) vsource dc=VSS type=dc\n');
    fprintf(fid, 'V2 (VCM 0) vsource dc=0.5*VDD type=dc\n');
    fprintf(fid, '\n');

    fprintf(fid, '// instantiate soft cells\n');
    fclose(fid);
  
end
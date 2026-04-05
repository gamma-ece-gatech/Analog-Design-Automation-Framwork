function [ocn, new_netlist, data_out] = ocean_extract_offset_tran(input_cell, out_net, t_ramp, seed, run_num, soft_cell, netlist, path)
    % This function prepares a complete netlist that runs a process
    % variation Monte Carlo simulation in order to extract the
    % input-referred offset of the specified soft cell (or subcircuit)
    % within the netlist. This is accomplished through a transient ramping
    % simulation. An OCEAN script will be produced that will complete the
    % Monte Carlo run and extract results for post-processing.

    % NOTE: Assume the flip point of out_net is VCM (VDD/2).

    % Inputs:
    %   input_cell: SoftCellClass obj source taken as referred input
    %       For differential inputs, pick one side of the input.
    %   out_net [str]: output port for detecting crossing point
    %   t_ramp [num]: duration of transient ramp in seconds
    %   run_num [int]: number of monte carlo simulations to run
    %   seed [int]: random seed for monte carlo simulations
    %   soft_cell: SoftCellClass obj we want the oppoint of
    %   netlist [str]: path of the netlist file to add spectre simulation to
    %   path [str]: netlist path

    % Outputs:
    %   ocn [str]: full file path of the resulting OCEAN script
    %   new_netlist [str]: a copy of netlist with additional spectre simulation
    %       code appended
    %       ** If we are modifying an existing simulation netlist, return that
    %       netlist name instead.
    %   data_out [str]: path to file in which OCEAN will print data to


    %% modifying netlist
    % create a new netlist for the monte carlo simulation
    t_full = num2spectre(2*t_ramp);
    t_ramp = num2spectre(t_ramp);
  
    % create new netlist
    new_netlist_name = "sim_process_mc_tr";
    new_netlist = fullfile(path, new_netlist_name + ".scs");
    fid_new = fopen(new_netlist, 'wt+');
    fid_old  = fopen(netlist, 'r');

    % copy netlist --> new netlist
    while true
        tline = fgetl(fid_old);
        if ~ischar(tline)
            break
        end
        
        % replace the input source with a VPWL ramping transient source
        % if contains(tline, "P_" + input_cell.unique_name)
        %     tline = sprintf("Vramp (%sp 0) vsource type=pwl wave=[ 0 0.3*VDD %s 0.7*VDD 2*(%s) 0.3*VDD ]", ...
        %         input_cell.dst_blocks{1}.net, t_ramp, t_ramp);
        % 
        % elseif contains(tline, "M_" + input_cell.unique_name)
        %     tline = sprintf("Vnull (%sm 0) vsource type=pwl wave=[ 0 0 2*(%s) 0 ]", input_cell.dst_blocks{1}.net, t_ramp);
        if contains(tline, "V_" + input_cell.unique_name)
            tline = sprintf("Vramp (%s 0) vsource type=pwl wave=[0 (0.3*VDD) (%s) (0.7*VDD) (2*%s) (0.3*VDD)]", ...
                input_cell.dst_blocks{1}.net, t_ramp, t_ramp);
        end
        
        % use mismatch model files
        tline = strrep(tline, "section=tt_lib", "section=mismatch_lib");

        % copy each line into new_netlist
        fprintf(fid_new, "%s\n", tline);
        
        % add header line
        if contains(tline, "// Programmatically created top-level netlist.")
            fprintf(fid_new, '// Simulate to extract input-referred offset for %s using transient sim.\n', soft_cell.unique_name);
        end
    end
    fclose(fid_old);

    % append simulation script to netlist
    mc_file = sprintf("%s.mcdata", soft_cell.unique_name);
    fprintf(fid_new, '\n');
    fprintf(fid_new, '// tran ramp sim for monte-carlo analysis\n');
    fprintf(fid_new, 'simulatorOptions options psfversion="1.4.0" reltol=1e-3 vabstol=1e-6 \\\n');
    fprintf(fid_new, '\tiabstol=1e-12 temp=27 tnom=27 scalem=1.0 scale=1.0 gmin=1e-12 rforce=1 \\\n');
    fprintf(fid_new, '\tmaxnotes=5 maxwarns=5 digits=5 cols=80 pivrel=1e-3\n');
    fprintf(fid_new, 'mc montecarlo variations=mismatch seed=%d numruns=%d annotate=status scalarfile=%s {\n', seed, run_num, mc_file);
    fprintf(fid_new, '\ttran tran stop=%s write="spectre.ic" writefinal="spectre.fc" \n', t_full);
    fprintf(fid_new, '\texport x_time_rise=oceanEval("cross(VT(\\"%s\\") %s 1 \\"rising\\")") \n', out_net, num2spectre(input_cell.VDD/2));
    fprintf(fid_new, '\texport x_time_fall=oceanEval("cross(VT(\\"%s\\") %s 1 \\"falling\\")") \n', out_net, num2spectre(input_cell.VDD/2));
    fprintf(fid_new, '\texport x_val_rise=oceanEval("value(VT(\\"%s\\") x_time_rise)") \n', input_cell.dst_blocks{1}.net);
    fprintf(fid_new, '\texport x_val_fall=oceanEval("value(VT(\\"%s\\") x_time_fall)") \n', input_cell.dst_blocks{1}.net);
    fprintf(fid_new, '}\n');
    fprintf(fid_new, '\n');
    fprintf(fid_new, '// print results to rawfile\n');
    fprintf(fid_new, 'modelParameter info what=models where=rawfile\n');
    fprintf(fid_new, 'element info what=inst where=rawfile\n');
    fprintf(fid_new, 'outputParameter info what=output where=rawfile\n');
    fprintf(fid_new, 'designParamVals info what=parameters where=rawfile\n');
    fprintf(fid_new, 'primitives info what=primitives where=rawfile\n');
    fprintf(fid_new, 'subckts info what=subckts where=rawfile\n');
    fprintf(fid_new, '\n');
    fprintf(fid_new, '// save options\n');
    fprintf(fid_new, 'saveOptions options save=allpub\n');
    fprintf(fid_new, '\n');
    fclose(fid_new);

    %% creating OCEAN script
    % create .ocn file storing OCEAN script
    filename = strrep(new_netlist_name, "sim", "ocean") + ".ocn";
    ocn = fullfile(path, filename);

    % determine rawfile path (where simulation results are stored)
    rawfile = new_netlist_name + ".raw";
    data_out = sprintf("mc_offsets_risefall_%s_result.txt", soft_cell.unique_name);
    
    % create a new OCEAN script for this new spectre simulation
    fid = fopen(ocn, 'wt+');
    fprintf(fid, '; OCEAN script for extracting both rising and falling offset of %s\n', soft_cell.unique_name);

    % print OCEAN script
    fprintf(fid, 'offset_rise = nil\n');
    fprintf(fid, 'offset_fall = nil\n');
    fprintf(fid, 'a = nil\n');
    fprintf(fid, 'b = nil\n');
    fprintf(fid, 'c = nil\n');
    fprintf(fid, 'd = nil\n');
    fprintf(fid, 'fid = infile("%s/%s")\n', rawfile, mc_file);
    fprintf(fid, 'while( fscanf(fid "%%f %%f %%f %%f" a b c d)\n');
    fprintf(fid, "\tprogn(\n");
    fprintf(fid, '\t\toffset_rise = cons(c offset_rise)\n');
    fprintf(fid, '\t\toffset_fall = cons(d offset_fall)\n');
    fprintf(fid, '\t)\n');
    fprintf(fid, ')\n');
    fprintf(fid, 'close(fid)\n');
    fprintf(fid, 'ocnPrint(?output "%s" offset_rise offset_fall)\n', data_out);
    fprintf(fid, '\n; exit OCEAN environment\n');
    fprintf(fid, 'exit\n');

    % send back to MATLAB for post-processing...
    fclose(fid);

end
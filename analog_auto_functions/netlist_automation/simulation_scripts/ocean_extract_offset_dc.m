function [ocn, new_netlist, data_out] = ocean_extract_offset_dc(input_cell, out_net, seed, run_num, soft_cell, netlist, path)
    % This function prepares a complete netlist that runs a process
    % variation Monte Carlo simulation in order to extract the
    % input-referred offset of the specified soft cell (or subcircuit)
    % within the netlist. This is accomplished through a ramping DC 
    % simulation. An OCEAN script will be produced that will complete the
    % Monte Carlo run and extract results for post-processing.

    % NOTE: Assume the flip point of out_net can be calculated as the
    % average of ymin(out_net) and ymax(out_net) (as opposed to,
    % say, VCM of the system).

    % NOTE: Clocked comparators cannot use this script, as they are not
    % static. Use ocean_extract_offset_tran instead.

    % Inputs:
    %   input_cell: SoftCellClass obj source taken as referred input
    %       For differential inputs, pick one side of the input.
    %   out_net [str]: output port for detecting crossing point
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
  
    % create new netlist
    new_netlist_name = "sim_process_mc_dc";
    new_netlist = fullfile(path, new_netlist_name + ".scs");
    fid_new = fopen(new_netlist, 'wt+');
    fid_old  = fopen(netlist, 'r');

    % copy netlist --> new netlist
    while true
        tline = fgetl(fid_old);
        if ~ischar(tline)
            break
        end

        % add vid as a top-level netlist parameter
        if contains(tline, "parameters")
            tline = tline + " vramp=0";
        end
        
        if (contains(tline, "P_" + input_cell.unique_name) || contains(tline, "V_" + input_cell.unique_name)) && ~contains(tline, "vramp")
            % replace dc=* with dc=vramp for (positive) source side
            tline = regexprep(tline, 'dc=\S+', 'dc=vramp');
        end

        % use mismatch model files
        tline = strrep(tline, "section=tt_lib", "section=mismatch_lib");

        % copy each line into new_netlist
        fprintf(fid_new, "%s\n", tline);
        
        % add header line
        if contains(tline, "// Programmatically created top-level netlist.")
            fprintf(fid_new, '// Simulate to extract input-referred offset for %s using DC sim.\n', soft_cell.unique_name);
        end
    end
    fclose(fid_old);

    % append simulation script to netlist
    mc_file = sprintf("%s.mcdata", soft_cell.unique_name);
    fprintf(fid_new, '\n');
    fprintf(fid_new, '// DC ramp sweep for monte-carlo analysis\n');
    fprintf(fid_new, 'simulatorOptions options psfversion="1.4.0" reltol=1e-3 vabstol=1e-6 \\\n');
    fprintf(fid_new, '\tiabstol=1e-12 temp=27 tnom=27 scalem=1.0 scale=1.0 gmin=1e-12 rforce=1 \\\n');
    fprintf(fid_new, '\tmaxnotes=5 maxwarns=5 digits=5 cols=80 pivrel=1e-3\n');
    % fprintf(fid_new, 'mc montecarlo variations=mismatch seed=%d numruns=%d annotate=status \\\n', seed, run_num);
    % fprintf(fid_new, '\tsavefamilyplots=yes savedatainseparateddir=yes scalarfile=%s {\n', mc_file);
    fprintf(fid_new, 'mc montecarlo variations=mismatch seed=%d numruns=%d annotate=status scalarfile=%s {\n', seed, run_num, mc_file);
    % fprintf(fid_new, '\tdc dc param=vramp start=%0.2f stop=%0.2f step=0.0001 maxiters=150 oppoint=rawfile\n', ...
    fprintf(fid_new, '\tdc dc param=vramp start=%0.2f stop=%0.2f step=0.0001 maxiters=150\n', ...
        0.2*soft_cell.VDD, 0.8*soft_cell.VDD); % sweep from 20% to 80% VDD to avoid unnecessary simulation
    fprintf(fid_new, '\texport x_val_out=oceanEval("(ymax(VS(\\"%s\\")) - ymin(VS(\\"%s\\"))) / 2") \n', out_net, out_net);
    fprintf(fid_new, '\texport vid_x=oceanEval("value(cross(VS(\\"%s\\") x_val_out 1 \\"either\\") 0)")\n', out_net);
    fprintf(fid_new, '\texport x_val=oceanEval("vid_x - %0.2f") \n', soft_cell.VDD/2);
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
    fprintf(fid_new, 'save %s %s\n', out_net);
    fprintf(fid_new, 'saveOptions options save=allpub\n');
    fprintf(fid_new, '\n');
    fclose(fid_new);


    %% creating OCEAN script
    % create .ocn file storing OCEAN script
    filename = strrep(new_netlist_name, "sim", "ocean") + ".ocn";
    ocn = fullfile(path, filename);

    % determine rawfile path (where simulation results are stored)
    rawfile = new_netlist_name + ".raw";
    data_out = sprintf("mc_offsets_%s_result.txt", soft_cell.unique_name);
    
    % create a new OCEAN script for this new spectre simulation
    fid = fopen(ocn, 'wt+');
    fprintf(fid, '; OCEAN script for extracting DC offset of %s\n', soft_cell.unique_name);

    % print OCEAN script
    fprintf(fid, 'offsets = nil\n');
    fprintf(fid, 'a = nil\n');
    fprintf(fid, 'b = nil\n');
    fprintf(fid, 'c = nil\n');
    fprintf(fid, 'fid = infile("%s/%s")\n', rawfile, mc_file);
    fprintf(fid, 'while( fscanf(fid "%%f %%f %%f" a b c)\n');
    fprintf(fid, '\toffsets = cons(b offsets)\n');
    fprintf(fid, ')\n');
    fprintf(fid, 'close(fid)\n');
    fprintf(fid, 'ocnPrint(?output "%s" offsets)\n', data_out);
    fprintf(fid, '\n; exit OCEAN environment\n');
    fprintf(fid, 'exit\n');

    % print OCEAN script
    % fprintf(fid, 'simulator( ''spectre )\n');
    % fprintf(fid, 'design( "%s" )\n', new_scs_name);
    % fprintf(fid, 'srandom( %d )\n', seed);
    % fprintf(fid, 'monteCarlo( ?numIters "%d" ?startIter "1" ?analysisVariation "Process Only" ?saveData t )\n', run_num);
    % fprintf(fid, 'monteExpr( "cross_val" "(ymax(VS(\\"/%s\\")) - ymin(VS(\\"/%s\\"))) / 2" ) \n', out_net, out_net);
    % fprintf(fid, 'monteExpr( "vid_cross" "value(cross(VS(\\"/%s\\") cross_val 2 \\"rising\\" 0 0 0.05) 0)" ) \n', out_net);
    % fprintf(fid, 'monteExpr( "offset" "vid_cross - VAR(\\"VDD\\") / 2" ) \n');
    % fprintf(fid, 'monteRun()\n');
    % fprintf(fid, 'monteResults()\n');
    % fprintf(fid, 'selectResult( ''analysis )\n');
    % fprintf(fid, 'histogram( "offset" ?numBins 10)\n');
    % fprintf(fid, '\n; exit OCEAN environment\n');
    % fprintf(fid, 'exit\n');
    
    % send back to MATLAB for post-processing...
    fclose(fid);

end
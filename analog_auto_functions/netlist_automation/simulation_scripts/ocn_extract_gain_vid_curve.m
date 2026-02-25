function [ocn, new_netlist, data_out] = ocn_extract_gain_vid_curve(soft_cell, in_net, out_net, source_cell, vid_start, vid_step, vid_stop, differential, netlist, path)
    % This function prepares a complete netlist to simulate how the
    % system's DC gain changes with input voltage vid. An OCEAN script will
    % be produced that will automatically extract the desired results 
    % post-simulation.

    % Inputs:
    %   soft_cell: SoftCellClass obj whose gain we are sweeping
    %   in_net [str]: net name of system input (used to define gain)
    %   out_net [str]: net name of system output (used to define gain)
    %   source_cell: SoftCellClass obj source whose vid we will step
    %       if source_cell = 0, we will detach the input net of the soft
    %       cell from all other in_nets and add dummy sources at the input
    %       of soft_cell
    %   vid_start [num]: starting value for differential input voltage sweep
    %   vid_step [num]: step value for vid sweep
    %   vid_stop [num]: stopping value for differential input voltage sweep
    %   differential [bool]: boolean that marks if soft cell has a
    %       differential implementation or not
    %   netlist [str]: path of the netlist file to add spectre simulation to
    %   path [str]: netlist path

    % Outputs:
    %   ocn [str]: full file path of the resulting OCEAN script
    %   new_netlist [str]: a copy of netlist with additional spectre simulation
    %       code appended
    %       ** If we are modifying an existing simulation netlist, return that
    %       netlist name instead.
    %   data_out [str]: path to file in which OCEAN will print transient waveform


    %% modifying netlist    
    % search the netlist directory to see if we already have a netlist that
    % runs transient simulations

    % each dc param simulation needs its own spectre netlist
    % create new netlist
    new_netlist_name = sprintf("sim_dc_param_%s_vid", soft_cell.unique_name);
    new_netlist = fullfile(path, new_netlist_name + ".scs");
    fid_new = fopen(new_netlist, 'wt+');
    fid_old = fopen(netlist, 'r');
    
    while true
        tline = fgetl(fid_old);
        if ~ischar(tline)
            break
        end

        % add vid as a top-level netlist parameter
        if contains(tline, "parameters")
            tline = tline + " vid=0";
        end
        
        if (source_cell == 0)
            if contains(tline, "inst_" + soft_cell.unique_name)
                tline = strrep(tline, in_net, "vdummy");
            end
        else
            if differential
                if contains(tline, "M_" + source_cell.unique_name) && ~contains(tline, "vid")
                    % replace dc=0 with dc=-vid/2 for negative source side
                    tline = strrep(tline, "dc=0", "dc=-vid/2");
                elseif contains(tline, "P_" + source_cell.unique_name) && ~contains(tline, "vid")
                    % replace dc=0 with dc=vid/2 for positive source side
                    tline = strrep(tline, "dc=0", "dc=vid/2");    
                end
            else
                if contains(tline, "V_" + source_cell.unique_name) && ~contains(tline, "vid")
                    % replace dc=0 with dc=-vid/2 for negative source side
                    tline = strrep(tline, "dc=0", "dc=vid");
                end
            end
        end

        % copy each line into new_netlist
        fprintf(fid_new, "%s\n", tline);

        % add header line
        if contains(tline, "// Programmatically created top-level netlist.")
            fprintf(fid_new, '// Simulate DC gain vs. differential input voltage of %s.\n', soft_cell.unique_name);
        end
    end
    fclose(fid_old);

    if (source_cell == 0)
        % add dummy source for vid
        fprintf(fid_new, '\n//dummy dc sources for vid sweep\n');
        if differential
            fprintf(fid_new, 'pdummy (vdummyp 0) vsource dc=(%0.3f + vid/2) mag=0\n', soft_cell.VICM);
            fprintf(fid_new, 'mdummy (mdummyp 0) vsource dc=(%0.3f - vid/2) mag=0\n', soft_cell.VICM);
        else
            fprintf(fid_new, 'sdummy (vdummy 0) vsource dc=(%0.3f + vid) mag=0\n', soft_cell.VICM);
        end
        in_net = "vdummy";
    end

    % append simulation script to netlist
    fprintf(fid_new, '\n');
    fprintf(fid_new, '// dc simulation to extract gain vs vid curve\n');
    fprintf(fid_new, 'simulatorOptions options psfversion="1.4.0" reltol=1e-3 vabstol=1e-6 \\\n');
    fprintf(fid_new, '\tiabstol=1e-12 temp=27 tnom=27 scalem=1.0 scale=1.0 gmin=1e-12 rforce=1 \\\n');
    fprintf(fid_new, '\tmaxnotes=5 maxwarns=5 digits=5 cols=80 pivrel=1e-3\n');
    fprintf(fid_new, '\n');
    fprintf(fid_new, 'dcOp dc write="spectre.dc" maxiters=150 maxsteps=10000 annotate=status\n');
    fprintf(fid_new, '\n');
    fprintf(fid_new, 'dc dc param=vid start=%s stop=%s step=%s oppoint=rawfile maxiters=150 \\\n', ...
        num2str(vid_start), num2str(vid_stop), num2str(vid_step));
    fprintf(fid_new, '\tmaxsteps=10000 annotate=status\n');
    fprintf(fid_new, '\n');
    fprintf(fid_new, '// print results to rawfile\n');
    fprintf(fid_new, 'dcOpInfo info what=oppoint where=rawfile\n');
    fprintf(fid_new, 'modelParameter info what=models where=rawfile\n');
    fprintf(fid_new, 'element info what=inst where=rawfile\n');
    fprintf(fid_new, 'outputParameter info what=output where=rawfile\n');
    fprintf(fid_new, 'designParamVals info what=parameters where=rawfile\n');
    fprintf(fid_new, 'primitives info what=primitives where=rawfile\n');
    fprintf(fid_new, 'subckts info what=subckts where=rawfile\n');
    fprintf(fid_new, '\n');
    fprintf(fid_new, '// save options\n');
    if differential
        fprintf(fid_new, 'save %sp %sm %sp %sm\n', in_net, in_net, out_net, out_net);
    else
        fprintf(fid_new, 'save %s %s\n', in_net, out_net);
    end
    fprintf(fid_new, 'saveOptions options save=allpub\n');
    fprintf(fid_new, '\n');
    fclose(fid_new);


    %% creating OCEAN script
    % create .ocn file storing OCEAN script
    filename = strrep(new_netlist_name, "sim", "ocean") + ".ocn";
    ocn = fullfile(path, filename);

    % determine rawfile path (where simulation results are stored)
    rawfile = new_netlist_name + ".raw";
    data_out = sprintf("%s_DC_gain_vs_vid.txt", soft_cell.unique_name);
    
    % create a new OCEAN script for this new spectre simulation
    % edit(ocn);
    fid = fopen(ocn, 'wt+');
    fprintf(fid, '; OCEAN script for extracting DC gain curve vs. vid of %s\n', soft_cell.unique_name);
    fprintf(fid, 'openResults("%s")\n', rawfile);

    % print OCEAN script
    fprintf(fid, 'selectResult( ''dc )\n');
    if differential
        fprintf(fid, 'vout_dc = VS("%sp") - VS("%sm")\n', out_net, out_net);
        fprintf(fid, 'vin_dc = VS("%sp") - VS("%sm")\n', in_net, in_net);
    else
        fprintf(fid, 'vout_dc = VS("%s")\n', out_net);
        fprintf(fid, 'vin_dc = VS("%s")\n', in_net);
    end
    fprintf(fid, 'DC_gain = vout_dc/vin_dc\n');
    fprintf(fid, 'ocnPrint(?output "%s" DC_gain)\n', data_out);
    fprintf(fid, '\n; exit OCEAN environment\n');
    fprintf(fid, 'exit\n');

    % send back to MATLAB for post-processing...
    fclose(fid);

end
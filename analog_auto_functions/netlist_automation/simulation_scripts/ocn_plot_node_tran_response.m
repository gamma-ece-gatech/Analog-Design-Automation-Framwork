function [ocn, new_netlist, data_out] = ocn_plot_node_tran_response(max_step, end_time, out_node, netlist, path)
    % This function prepares a complete netlist to simulate the transient
    % response of current at node 'out_node'. An OCEAN script will be 
    % produced that will automatically extract the desired results 
    % post-simulation.

    % Note: If there is already an existing transient simulation embedded in
    % another netlist, then we just modify and return that netlist to save
    % on the # of simulations that must be run. The OCEAN script remains
    % unique, however.

    % Inputs:
    %   max_step [num]: max step time
    %   end_time [num]: duration of transient simulation
    %   out_node [str]: name of the node to measure the transient response of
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

    % get all spectre netlists in directory with an ac gain sim
    spectre_netlists = dir(fullfile(path, 'sim*tran*'));
    if ~isempty(spectre_netlists)
        % if such a netlist exists, pick 1st one
        spectre_netlist = spectre_netlists(1).name;
        new_netlist_name = erase(spectre_netlist, ".scs");
        tempName = "temp.scs";
        new_netlist = fullfile(path, spectre_netlist);
        temp_netlist = fullfile(path, tempName);
        fid_new = fopen(temp_netlist, 'wt+');
        fid_old  = fopen(new_netlist, 'r');

        % copy netlist --> new netlist
        while true
            tline = fgetl(fid_old);
            if ~ischar(tline)
                break
            end

            if contains(tline, "save ") && ~contains(tline, "// save options") && ~contains(tline, out_node)
                % save output nets (if they aren't already saved)
                tline = strrep(tline, " ports=yes", "");
                tline = tline + " " + out_node + " ports=yes";
            elseif contains(tline, "tran stop=")
                % if the new simulation end time exceeds the existing one,
                % update the tran simulation stop time
                newstr = extractAfter(tline, "stop=");
                newstr = extractBefore(newstr, "maxstep=");
                stoptime = spectre2num(newstr);
                if (end_time > stoptime)
                    tline = strrep(tline, newstr, num2spectre(end_time) + " ");
                end
                
                % if the new maxstep is less than the existing one,
                % update the tran simulation maxstep
                newstr = extractAfter(tline, "maxstep=");
                newstr = extractBefore(newstr, "write=");
                old_maxstep = spectre2num(newstr);
                if (old_maxstep > max_step)
                    tline = strrep(tline, newstr, num2spectre(max_step) + " ");
                end
            end

            % copy old netlist into new netlist
            fprintf(fid_new, "%s\n", tline);

            % add additional header line
            if contains(tline, "// Programmatically created top-level netlist.")
                fprintf(fid_new, '// Simulate transient response at node %s.\n', out_node);
            end
        end
        fclose('all');

        % replace previous simulation netlist with new netlist
        delete(new_netlist);
        movefile(temp_netlist, new_netlist);

    else
        % create new netlist
        new_netlist_name = "sim_tran_dc";
        new_netlist = fullfile(path, new_netlist_name + ".scs");
        fid_new = fopen(new_netlist, 'wt+');
        fid_old = fopen(netlist, 'r');
        
        while true
            tline = fgetl(fid_old);
            if ~ischar(tline)
                break
            end
            % copy each line into new_netlist
            fprintf(fid_new, "%s\n", tline);
            % add header line
            if contains(tline, "// Programmatically created top-level netlist.")
                fprintf(fid_new, '// Simulate transient response at node %s.\n', out_node);
            end
        end
        fclose(fid_old);
    
        % append simulation script to netlist
        fprintf(fid_new, '\n');
        fprintf(fid_new, '// tran simulation to extract gain\n');
        fprintf(fid_new, 'simulatorOptions options psfversion="1.4.0" reltol=1e-3 vabstol=1e-6 \\\n');
        fprintf(fid_new, '\tiabstol=1e-12 temp=27 tnom=27 scalem=1.0 scale=1.0 gmin=1e-12 rforce=1 \\\n');
        fprintf(fid_new, '\tmaxnotes=5 maxwarns=5 digits=5 cols=80 pivrel=1e-3\n');
        fprintf(fid_new, '\n');
        fprintf(fid_new, 'dcOp dc write="spectre.dc" maxiters=150 maxsteps=10000 annotate=status\n');
        fprintf(fid_new, '\n');
        fprintf(fid_new, 'tran tran stop=%s maxstep=%s write="spectre.ic" writefinal="spectre.fc" \\\n', num2spectre(end_time), num2spectre(max_step));
        fprintf(fid_new, '\tannotate=status maxiters=5\n');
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
        fprintf(fid_new, 'save %s ports=yes\n', out_node);
        fprintf(fid_new, 'saveOptions options save=allpub\n');
        fprintf(fid_new, '\n');
        fclose(fid_new);
    end


    %% creating OCEAN script
    % create .ocn file storing OCEAN script
    filename = strrep(new_netlist_name, "sim", "ocean") + ".ocn";
    ocn = fullfile(path, filename);

    % determine rawfile path (where simulation results are stored)
    rawfile = new_netlist_name + ".raw";
    out_node_name = strrep(out_node, ".", "_");
    out_node_name = strrep(out_node_name, ":", "_");
    data_out = sprintf("tran_%s_%s.txt", out_node_name, strrep(num2spectre(end_time), ".", "p"));
    
    if ~isempty(spectre_netlists)
        % add to the existing OCEAN script for this spectre simulation
        temp_ocn = fullfile(path, "temp_ocn.ocn");
        fid_new = fopen(temp_ocn, 'wt+');
        fid_old  = fopen(ocn, 'r');

        % copy netlist --> new netlist
        while true
            tline = fgetl(fid_old);
            if ~ischar(tline)
                break
            end

            % remove the exit statement 
            if ~contains(tline, "exit")
                % copy old netlist into new netlist
                fprintf(fid_new, "%s\n", tline);
            end
        end
        fclose('all');

        % replace previous simulation netlist with new netlist
        delete(ocn);
        movefile(temp_ocn, ocn);

        % open new netlist for appending new OCEAN script
        fid  = fopen(ocn, 'at+');
        fprintf(fid, '; OCEAN script for extracting transient waveform at %s\n', out_node);
    else
        % create a new OCEAN script for this new spectre simulation
        
        % edit(ocn);
        fid = fopen(ocn, 'wt+');
        fprintf(fid, '; OCEAN script for extracting transient waveform at %s\n', out_node);
        fprintf(fid, 'openResults("%s")\n', rawfile);
    end

    % print OCEAN script
    fprintf(fid, 'selectResult( ''tran )\n');
    fprintf(fid, 'iout = IT("%s")\n', out_node);
    % fprintf(fid, 'plot(dB_gain gain_phase)\n');
    fprintf(fid, 'ocnPrint(?output "%s" iout ?numberNotation ''none)\n', data_out);
    fprintf(fid, '\n; exit OCEAN environment\n');
    fprintf(fid, 'exit\n');

    % send back to MATLAB for post-processing...
    fclose(fid);

end
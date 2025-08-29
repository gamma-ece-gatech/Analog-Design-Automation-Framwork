function [ocn, new_netlist, data_out] = ocn_extract_oppoint(oppoint, soft_cell, netlist, path)
    % This function prepares a complete netlist to extract an operating
    % point of the specified soft cell (or subcircuit) within the netlist.
    % This isaccomplished through DC simulation. An OCEAN script will be 
    % produced that will automatically extract the desired results 
    % post-simulation.

    % Note: If there is already an existing DC simulation embedded in
    % another netlist, then we just modify and return that netlist to save
    % on the # of simulations that must be run. The OCEAN script remains
    % unique, however.

    % Currently supports the oppoints "gm" and "gm_buffer".

    % Inputs:
    %   oppoint [str]: name of operating point we want to extract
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
    % search the netlist directory to see if we already have a netlist that
    % runs dc simulations

    % get all spectre netlists in directory with a dc sim 
    spectre_netlists = dir(fullfile(path, 'sim*dc*'));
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

            if contains(tline, "save ") && ~contains(tline, "// save options") && ~contains(tline, "inst_" +  soft_cell.unique_name)
                % add oppoints of soft_cell to existing save options
                tline = tline + " inst_" + soft_cell.unique_name;
                fprintf(fid_new, "%s\n", tline);
            else
                % copy each line into new_netlist
                fprintf(fid_new, "%s\n", tline);
            end

            % add additional header line
            if contains(tline, "// Programmatically created top-level netlist.")
                fprintf(fid_new, '// Simulate to extract %s from %s subcircuit.\n', oppoint, soft_cell.unique_name);
            end
        end
        fclose('all');

        % replace previous simulation netlist with new netlist
        delete(new_netlist);
        movefile(temp_netlist, new_netlist);

    else
        % create new netlist
        new_netlist_name = "sim_oppoint_dc";
        new_netlist = fullfile(path, new_netlist_name + ".scs");
        fid_new = fopen(new_netlist, 'wt+');
        fid_old  = fopen(netlist, 'r');

        % copy netlist --> new netlist
        while true
            tline = fgetl(fid_old);
            if ~ischar(tline)
                break
            end
            % copy each line into new_netlist
            fprintf(fid_new, "%s\n", tline);
            % add header line
            if contains(tline, "// Programmatically created top-level netlist.")
                fprintf(fid_new, '// Simulate to extract %s from %s subcircuit.\n', oppoint, soft_cell.unique_name);
            end
        end
        fclose(fid_old);
    
        % append simulation script to netlist
        fprintf(fid_new, '\n');
        fprintf(fid_new, '// dc simulation to extract operating points\n');
        fprintf(fid_new, 'simulatorOptions options psfversion="1.4.0" reltol=1e-3 vabstol=1e-6 \\\n');
        fprintf(fid_new, '\tiabstol=1e-12 temp=27 tnom=27 scalem=1.0 scale=1.0 gmin=1e-12 rforce=1 \\\n');
        fprintf(fid_new, '\tmaxnotes=5 maxwarns=5 digits=5 cols=80 pivrel=1e-3\n');
        fprintf(fid_new, '\n');
        fprintf(fid_new, 'dcOp dc write="spectre.dc" maxiters=150 maxsteps=10000 annotate=status\n');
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
        fprintf(fid_new, 'save inst_%s\n', soft_cell.unique_name);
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
    data_out = sprintf("oppoint_%s_%s_result.txt", oppoint, soft_cell.unique_name);
    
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
        fprintf(fid, '; OCEAN script for extracting %s of %s\n', oppoint, soft_cell.unique_name);
    else
        % create a new OCEAN script for this new spectre simulation
        
        % edit(ocn);
        fid = fopen(ocn, 'wt+');
        fprintf(fid, '; OCEAN script for extracting %s of %s\n', oppoint, soft_cell.unique_name);
        fprintf(fid, 'openResults("%s")\n', rawfile);
    end

    %% TBF: add more oppoints later
    if matches(oppoint, "gm")
        % assume that the transconductor is 'M0'
        % for two-stage Av, this will select the gm of the OTA stage
        spectre_oppoint = "gm"; % match input opppoint with spectre oppoint
        device = "M0";
    elseif matches(oppoint, "gm_buffer")
        % if we want to find the transconductance of the buffer stage of a
        % 2-stage Av cell, then this selects one of the buffer input
        % transistors. this transistor only exists in a 2-stage Av cell
        spectre_oppoint = "gm"; % match input opppoint with spectre oppoint
        device = "B0";
    elseif matches(oppoint, "gds_gm")
        spectre_oppoint = "gds"; % match input opppoint with spectre oppoint
        device = "M0";
    else
        fprintf(2, 'ERROR: Invalid oppoint specified! Terminating...\n');
        return
    end

    % print OCEAN script
    fprintf(fid, 'selectResult( ''dcOp )\n');
    fprintf(fid, 'opvar = OP("inst_%s.%s" "%s")\n', soft_cell.unique_name, device, spectre_oppoint);
    fprintf(fid, 'ocnPrint(?output "%s" opvar)\n', data_out);
    fprintf(fid, '\n; exit OCEAN environment\n');
    fprintf(fid, 'exit\n');
    % no need for additional post-simulation extraction

    % send back to MATLAB for post-processing...
    fclose(fid);

end
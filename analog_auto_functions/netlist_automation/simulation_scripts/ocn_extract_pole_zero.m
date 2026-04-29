function [ocn, new_netlist, data_out_poles, data_out_zeros] = ocn_extract_pole_zero(out_net, source_cell, differential, netlist, path)
    % This function prepares a complete netlist to run a pole-zero
    % simulation. The pole-zero simulation is ran at low frequency. 
    % An OCEAN script will be produced that will automatically extract 
    % the desired results post-simulation.

    % NOTE: If the input and output are differential, for the input net
    % pair "vinp" and "vinm" for example, in_net = "vin".

    % Note: If there is already an existing dc simulation embedded in
    % another netlist, then we just modify and return that netlist to save
    % on the # of simulations that must be run. The OCEAN script remains
    % unique, however.

    % Inputs:
    %   out_net [str]: name of output port for the pole-zero simulation
    %   source_cell: SoftCellClass object of input source for the pole-zero simulation
    %   differential [bool]: boolean that indicates if in_net & out_net are
    %       a differential pair
    %   netlist [str]: path of the netlist file to add spectre simulation to
    %   path [str]: netlist path

    % Outputs:
    %   ocn [str]: full file path of the resulting OCEAN script
    %   new_netlist [str]: a copy of netlist with additional spectre simulation
    %       code appended
    %       ** If we are modifying an existing simulation netlist, return that
    %       netlist name instead.
    %   data_out_zeros [str]: path to file in which OCEAN will print zeros
    %   data_out_poles [str]: path to file in which OCEAN will print poles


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

            % copy over every line
            fprintf(fid_new, '%s\n', tline);

            % print pz simulation after dcOp simulation
            if contains(tline, "dcOp dc")
                if source_cell.differential
                    source_name = sprintf("VP_%s", source_cell.unique_name);
                else
                    source_name = sprintf("V_%s", source_cell.unique_name);
                end
                if differential
                    fprintf(fid_new, '\npz_%s (%sp %sm) pz iprobe=%s freq=10 \n\n', out_net, out_net, out_net, source_name);
                else
                    fprintf(fid_new, '\npz_%s (%s 0) pz iprobe=%s freq=10 \n\n', out_net, out_net, source_name);
                end
            end

             % add additional header line
            if contains(tline, "// Programmatically created top-level netlist.")
                fprintf(fid_new, '// Simulate to extract poles and zeros from linearized system.\n');
            end
        end
        fclose('all');

        % replace previous simulation netlist with new netlist
        delete(new_netlist);
        movefile(temp_netlist, new_netlist);

    else
        % create new netlist
        new_netlist_name = "sim_oppoint_dc_pz";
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
                fprintf(fid_new, '// Simulate to extract poles and zeros from linearized system.\n');
            end
        end
        fclose(fid_old);

        % select source name for pz simulation
        if source.differential
            source_name = sprintf("VP_%s", source_cell.unique_name);
        else
            source_name = sprintf("V_%s", source_cell.unique_name);
        end
    
        % append simulation script to netlist
        fprintf(fid_new, '\n');
        fprintf(fid_new, '// dc simulation to extract operating points\n');
        fprintf(fid_new, 'simulatorOptions options psfversion="1.4.0" reltol=1e-3 vabstol=1e-6 \\\n');
        fprintf(fid_new, '\tiabstol=1e-12 temp=27 tnom=27 scalem=1.0 scale=1.0 gmin=1e-12 rforce=1 \\\n');
        fprintf(fid_new, '\tmaxnotes=5 maxwarns=5 digits=5 cols=80 pivrel=1e-3\n');
        fprintf(fid_new, '\n');
        fprintf(fid_new, 'dcOp dc write="spectre.dc" maxiters=150 maxsteps=10000 annotate=status\n');
        fprintf(fid_new, '\n');
        if differential
            fprintf(fid_new, 'pz (%sp %sm) pz iprobe=%s freq=10 \n\n', out_net, out_net, source_name);
        else
            fprintf(fid_new, 'pz (%s 0) pz iprobe=%s freq=10 \n\n', out_net, source_name);
        end
        fprintf(fid_new, '// print results to rawfile\n');
        fprintf(fid_new, 'dcOpInfo info what=oppoint where=rawfile\n');
        fprintf(fid_new, 'modelParameter info what=models where=rawfile\n');
        fprintf(fid_new, 'element info what=inst where=rawfile\n');
        fprintf(fid_new, 'outputParameter info what=output where=rawfile\n');
        fprintf(fid_new, 'designParamVals info what=parameters where=rawfile\n');
        fprintf(fid_new, 'primitives info what=primitives where=rawfile\n');
        fprintf(fid_new, 'subckts info what=subckts where=rawfile\n');
        fprintf(fid_new, 'capInfo_dc info what=captab where=rawfile threshold=1f detail=node \\\n');
        fprintf(fid_new, '\tintrinsic_cap_merge=yes\n');
        fprintf(fid_new, '\n');
        fprintf(fid_new, '// save options\n');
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
    data_out_poles = sprintf("poles_result.txt");
    data_out_zeros = sprintf("zeros_result.txt");
    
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
        fprintf(fid, '; OCEAN script for extracting pz\n');
    else
        % create a new OCEAN script for this new spectre simulation
        
        % edit(ocn);
        fid = fopen(ocn, 'wt+');

        fprintf(fid, '; OCEAN script for extracting pz\n');
        fprintf(fid, 'openResults("%s")\n', rawfile);
    end

    % print OCEAN script
    fprintf(fid, 'selectResult( ''pz )\n');
    fprintf(fid, 'poles = pzFrequencyAndRealFilter(getData("poles" ?result "pz"))\n');
    fprintf(fid, 'zeros = pzFrequencyAndRealFilter(getData("zeros" ?result "pz"))\n');
    % fprintf(fid, 'pz = pzSummary(?result ''pz)\n');
    fprintf(fid, 'ocnPrint(?output "%s" poles)\n', data_out_poles);
    fprintf(fid, 'ocnPrint(?output "%s" zeros)\n', data_out_zeros);
    fprintf(fid, '\n; exit OCEAN environment\n');
    fprintf(fid, 'exit\n');
    % no need for additional post-simulation extraction

    % send back to MATLAB for post-processing...
    fclose(fid);

end
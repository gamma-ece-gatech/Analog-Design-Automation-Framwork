function [ocn, new_netlist, data_out] = ocn_extract_captabs(netlist, path)
    % This function prepares a complete netlist to simulate the 'captabs' 
    % dc operating point of a specified top-level netlist. An OCEAN script 
    % will be produced that will automatically extract the desired results 
    % post-simulation.

    % Inputs:
    %   netlist [str]: path of the top-level netlist to run captabs dc sim on
    %   path [str]: netlist path

    % Outputs:
    %   ocn [str]: full file path of the resulting OCEAN script
    %   new_netlist [str]: a copy of netlist with additional spectre simulation
    %       code appended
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
        capflag = 0; addflag = 0;
        while true
            tline = fgetl(fid_old);
            if ~ischar(tline)
                break
            end

            if contains(tline, "capInfo_dc") 
                capflag = 1;
            end

            % copy over every line
            fprintf(fid_new, '%s\n', tline);

            % save captab info if not done already
            if addflag && contains(tline, "subckts info")
                fprintf(fid_new, 'capInfo_dc info what=captab where=rawfile threshold=1f detail=node \\\n');
                fprintf(fid_new, '\tintrinsic_cap_merge=yes\n');
                capflag = 1;
            end

            % add additional header line
            if contains(tline, "// Programmatically created top-level netlist.")
                fprintf(fid_new, '// Simulating dc operating point captabs of the top-level netlist.\n');
            end

            if contains(tline, "// save options") && ~capflag
                addflag = 1;
                fclose(fid_new);
                fid_new = fopen(temp_netlist, 'wt+');
                frewind(fid_old);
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
                fprintf(fid_new, '// Simulating dc operating point captabs of the top-level netlist.\n');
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
    data_out = sprintf("captabs_result.txt");
    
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
        fprintf(fid, '; OCEAN script for extracting captabs\n');
    else
        % create a new OCEAN script for this new spectre simulation
        
        % edit(ocn);
        fid = fopen(ocn, 'wt+');

        fprintf(fid, '; OCEAN script for extracting captabs\n');
        fprintf(fid, 'openResults("%s")\n', rawfile);
    end

    % print OCEAN script
    fprintf(fid, 'selectResult( ''captab )\n');
    fprintf(fid, 'report(?output "%s")\n', data_out);
    fprintf(fid, '\n; exit OCEAN environment\n');
    fprintf(fid, 'exit\n');
    % no need for additional post-simulation extraction

    % send back to MATLAB for post-processing...
    fclose(fid);

end
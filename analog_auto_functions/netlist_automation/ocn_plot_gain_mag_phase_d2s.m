function [ocn, new_netlist, data_out_mag, data_out_phase] = ocn_plot_gain_mag_phase_d2s(inp_net, inm_net, out_net, netlist, path)
    % This function prepares a complete netlist to simulate the voltage
    % gain from point 'in_net' to point 'out_net'. Magnitude and phase info
    % will both be extracted. An OCEAN script will be produced that will
    % automatically extract the desired results post-simulation.

    % This function supports differential-to-single ended gain extraction.

    % Note: If there is already an existing gain simulation embedded in
    % another netlist, then we just modify and return that netlist to save
    % on the # of simulations that must be run. The OCEAN script remains
    % unique, however.

    % Inputs:
    %   inp_net [str]: net name of + system input (used to define gain)
    %   inm_net [str]: net name of - system input (used to define gain)
    %   out_net [str]: shared name of the "output" terminals for finding gain
    %   netlist [str]: path of the netlist file to add spectre simulation to
    %   path [str]: netlist path

    % Outputs:
    %   ocn [str]: full file path of the resulting OCEAN script
    %   new_netlist [str]: a copy of netlist with additional spectre simulation
    %       code appended
    %       ** If we are modifying an existing simulation netlist, return that
    %       netlist name instead.
    %   data_out_mag [str]: path to file in which OCEAN will print magnitude data
    %   data_out_phase [str]: path to file in which OCEAN will print phase data


    %% modifying netlist    
    % search the netlist directory to see if we already have a netlist that
    % runs gain simulations

    % get all spectre netlists in directory with an ac gain sim
    spectre_netlists = dir(fullfile(path, 'sim_gain*'));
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

            % save input and output nets (if they aren't already saved)
            if contains(tline, "save ") && ~contains(tline, "// save options")
                if ~contains(tline, inp_net)
                    tline = tline + " " + inp_net;
                end
                if ~contains(tline, inm_net)
                    tline = tline + " " + inm_net;
                end
                if ~contains(tline, out_net)
                    tline = tline + " " + out_net;
                end
            end

            % % disable all ac sources not on inp_net
            % if contains(tline, "mag=1") && ~contains(tline, inp_net)
            %     tline = strrep(tline, "mag=1", "mag=0");
            % end

            % copy old netlist into new netlist
            fprintf(fid_new, "%s\n", tline);

            % add additional header line
            if contains(tline, "// Programmatically created top-level netlist.")
                fprintf(fid_new, '// Simulate gain phase and magnitude from nets %s and %s to %s.\n', inp_net, inm_net, out_net);
            end
        end
        fclose('all');

        % replace previous simulation netlist with new netlist
        delete(new_netlist);
        movefile(temp_netlist, new_netlist);

    else
        % create new netlist
        new_netlist_name = "sim_gain_ac_dc";
        new_netlist = fullfile(path, new_netlist_name + ".scs");
        fid_new = fopen(new_netlist, 'wt+');
        fid_old = fopen(netlist, 'r');
        
        while true
            tline = fgetl(fid_old);
            if ~ischar(tline)
                break
            end

            % % disable all ac sources not on inp_net
            % if contains(tline, "mag=1") && ~contains(tline, inp_net)
            %     tline = strrep(tline, "mag=1", "mag=0");
            % end

            % copy each line into new_netlist
            fprintf(fid_new, "%s\n", tline);
            
            % add header line
            if contains(tline, "// Programmatically created top-level netlist.")
                fprintf(fid_new, '// Simulate gain phase and magnitude from nets %s and %s to %s.\n', inp_net, inm_net, out_net);
            end
        end
        fclose(fid_old);
    
        % append simulation script to netlist
        fprintf(fid_new, '\n');
        fprintf(fid_new, '// ac simulation to extract gain\n');
        fprintf(fid_new, 'simulatorOptions options psfversion="1.4.0" reltol=1e-3 vabstol=1e-6 \\\n');
        fprintf(fid_new, '\tiabstol=1e-12 temp=27 tnom=27 scalem=1.0 scale=1.0 gmin=1e-12 rforce=1 \\\n');
        fprintf(fid_new, '\tmaxnotes=5 maxwarns=5 digits=5 cols=80 pivrel=1e-3\n');
        fprintf(fid_new, '\n');
        fprintf(fid_new, 'dcOp dc write="spectre.dc" maxiters=150 maxsteps=10000 annotate=status\n');
        fprintf(fid_new, '\n');
        fprintf(fid_new, 'ac ac start=10 stop=10G dec=10 annotate=status\n');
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
        fprintf(fid_new, 'save %s %s %s\n', inp_net, inm_net, out_net);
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
    data_out_mag = sprintf("gain_%s_minus_%s_to_%s_mag.txt", inp_net, inm_net, out_net);
    data_out_phase = sprintf("gain_%s_minus_%s_to_%s_phase.txt", inp_net, inm_net, out_net);
    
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
        fprintf(fid, '; OCEAN script for extracting phase and mag of gain from %s and %s to %s\n', inp_net, inm_net, out_net);
    else
        % create a new OCEAN script for this new spectre simulation
        
        % edit(ocn);
        fid = fopen(ocn, 'wt+');
        fprintf(fid, '; OCEAN script for extracting phase and mag of gain from %s and %s to %s\n', inp_net, inm_net, out_net);
        fprintf(fid, 'openResults("%s")\n', rawfile);
    end

    % print OCEAN script
    fprintf(fid, 'selectResult( ''ac )\n');
    fprintf(fid, 'gain = VF("%s")/(VF("%s") - VF("%s"))\n', out_net, inp_net, inm_net);
    fprintf(fid, 'dB_gain = dB20(gain)\n');
    fprintf(fid, 'gain_phase = phase(gain)\n');
    fprintf(fid, 'ocnPrint(?output "%s" dB_gain)\n', data_out_mag);
    fprintf(fid, 'ocnPrint(?output "%s" gain_phase)\n', data_out_phase);
    fprintf(fid, '\n; exit OCEAN environment\n');
    fprintf(fid, 'exit\n');

    % send back to MATLAB for post-processing...
    fclose(fid);

end
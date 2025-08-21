function [ocn, new_netlist, data_out] = ocn_extract_loop_BW_fnd_GBW(sumblk, netlist, path)
    % This function prepares a complete netlist to simulate the bandwidth,
    % non-dominant pole, and gain-bandwidth product of the open-loop
    % response. This assumes that the top-level netlist is in feedback and
    % its frequency response can be approximated by a two-pole system.

    % NOTE: We require the sumblk subcircuit to contain the cmdm probe.
    % This can only happen currently if the sumblk subcircuit is a
    % SumFBClass. Thus, the loop will be broken at the output of the
    % summation block. 

    % Inputs:
    %   sumblk [str]: name of subcircuit containing cmdm probe
    %   netlist [str]: path of the netlist file to add spectre simulation to
    %   path [str]: netlist path

    % Outputs:
    %   ocn [str]: full file path of the resulting OCEAN script
    %   new_netlist [str]: a copy of netlist with additional spectre simulation
    %       code appended
    %       ** If we are modifying an existing simulation netlist, return that
    %       netlist name instead.
    %   data_out [str]: path to file in which OCEAN will print data


    %% modifying netlist    
    % search the netlist directory to see if we already have a netlist that
    % runs gain simulations

    % get all spectre netlists in directory with a dc operating point sim
    spectre_netlists = dir(fullfile(path, 'sim*stb*'));
    if ~isempty(spectre_netlists) 
        spectre_netlist = spectre_netlists(1).name;
        new_netlist = fullfile(path, spectre_netlist);
        new_netlist_name = erase(spectre_netlist, ".scs");
    else
        % create new netlist
        new_netlist_name = "sim_stb_dc";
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
                fprintf(fid_new, '// Simulating loop gain.\n');
            end
        end
        fclose(fid_old);
    
        % append simulation script to netlist
        fprintf(fid_new, '\n');
        fprintf(fid_new, '// stb simulation to extract loop gain\n');
        fprintf(fid_new, 'simulatorOptions options psfversion="1.4.0" reltol=1e-3 vabstol=1e-6 \\\n');
        fprintf(fid_new, '\tiabstol=1e-12 temp=27 tnom=27 scalem=1.0 scale=1.0 gmin=1e-12 rforce=1 \\\n');
        fprintf(fid_new, '\tmaxnotes=5 maxwarns=5 digits=5 cols=80 pivrel=1e-3\n');
        fprintf(fid_new, '\n');
        fprintf(fid_new, 'dcOp dc write="spectre.dc" maxiters=150 maxsteps=10000 annotate=status\n');
        fprintf(fid_new, '\n');
        fprintf(fid_new, 'stb stb start=10 stop=10G probe=inst_%s.diff_iprobe.vinj localgnd=0 annotate=status\n', sumblk.unique_name);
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
    data_out = "stb_loop_BW_GBW_fnd_results.txt";
    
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
        fprintf(fid, '; OCEAN script for extracting BW, GBW, and fnd from stb response\n');
    else
        % create a new OCEAN script for this new spectre simulation
        
        % edit(ocn);
        fid = fopen(ocn, 'wt+');

        fprintf(fid, '; OCEAN script for extracting BW, GBW, and fnd from stb response\n');
        fprintf(fid, 'openResults("%s")\n', rawfile);
    end

    % print OCEAN script
    fprintf(fid, 'selectResult( ''stb )\n');
    fprintf(fid, 'loop_gain = getData("loopGain" ?result "stb")\n');
    fprintf(fid, 'loop_gain_phase = phaseDegUnwrapped(loop_gain)\n');
    fprintf(fid, 'loop_gain_mag = dB20(mag(loop_gain))\n');
    fprintf(fid, 'loop_BW = bandwidth(loop_gain 3 "low")\n');
    fprintf(fid, 'loop_GBW = cross(loop_gain_mag 0 1 ''falling)\n');
    fprintf(fid, 'init_phase = value(loop_gain_phase ''freq 10)\n');
    fprintf(fid, 'fnd_phase = init_phase - 135\n');
    fprintf(fid, 'loop_fnd = cross(loop_gain_phase fnd_phase 1 ''falling)\n');
    fprintf(fid, 'ocnPrint(?output "%s" loop_BW loop_fnd loop_GBW)\n', data_out);
    fprintf(fid, '\n; exit OCEAN environment\n');
    fprintf(fid, 'exit\n');

    % send back to MATLAB for post-processing...
    fclose(fid);

end
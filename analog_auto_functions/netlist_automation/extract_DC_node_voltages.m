function [new_netlist, data_out] = extract_DC_node_voltages(netlist, path)
    % This function prepares a complete netlist to extract all DC node
    % voltages of the top-level netlist. This is accomplished through DC 
    % simulation. This extraction requires no ocean scripts!

    % Note: If there is already an existing DC simulation embedded in
    % another netlist, then we just modify and return that netlist to save
    % on the # of simulations that must be run.

    % Inputs:
    %   soft_cell: soft cell / subcircuit we want the Gm of
    %   netlist: path of the netlist file to add spectre simulation to
    %   path: netlist path

    % Outputs:
    %   new_netlist: a copy of netlist with additional spectre simulation
    %       code appended
    %       ** If we are modifying an existing simulation netlist, return that
    %       netlist name instead.
    %   data_out: path to file in which OCEAN will print data to

    %% modifying netlist
    % search the netlist directory to see if we already have a netlist that
    % runs dc simulations

    % get all spectre netlists in directory with a dc sim 
    spectre_netlists = dir(fullfile(path, 'sim*dc*'));
    if ~isempty(spectre_netlists)
        % if such a netlist exists, pick 1st one
        spectre_netlist = spectre_netlists(1).name;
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

            if contains(tline, "save ") && ~contains(tline, "// save options")
                % add all top-level nets to save options
                tline = "save *";
                fprintf(fid_new, "%s\n", tline);
            else
                % copy each line into new_netlist
                fprintf(fid_new, "%s\n", tline);
            end

            % add additional header line
            if contains(tline, "// Programmatically created top-level netlist.")
                fprintf(fid_new, '// Simulate to extract all DC node voltages.\n');
            end
        end
        fclose('all');

        % replace previous simulation netlist with new netlist
        delete(new_netlist);
        movefile(temp_netlist, new_netlist);

    else
        % create new netlist
        new_netlist_name = "sim_all_nodes_dc";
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
                fprintf(fid_new, '// Simulate to extract all DC node voltages.\n');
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
        fprintf(fid_new, 'save *\n');
        fprintf(fid_new, 'saveOptions options save=allpub\n');
        fprintf(fid_new, '\n');
        fclose(fid_new);
    end

    % DC operating points automatically stored in spectre.dc
    data_out = "spectre.dc";
end
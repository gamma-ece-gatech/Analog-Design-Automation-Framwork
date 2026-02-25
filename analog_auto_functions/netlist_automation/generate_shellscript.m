function tcsh = generate_shellscript(filename, netlist_cell, ocn_cell, netlist_path, path)
    % Generates a tcsh shellscript that will handle running spectre & OCEAN
    % automatically in the terminal. 

    % NOTE: If we want to place the shellscript in the same directory as
    % the netlist & other scripts, then set netlist_path = "".

    % Inputs:
    %   name [str]: name of shellscript to generate
    %   netlist_cell [cell array]: array containing name or path of spectre netlist(s) 
    %       to simulate
    %   ocn [cell array]: array containing name or path of OCEAN script(s) that will 
    %       process spectre sim
    %   netlist_path [str]: path that netlist & ocn are in; can be specified
    %       relative to 'path'
    %   path [str]: path to write tcsh script into

    % Outputs:
    %   tcsh [str]: path of generated shellscript

    % % create source.me
    % source = fullfile(path, "source.me");
    % % edit(tcsh);
    % fid_source = fopen(source, 'wt+');
    % fprintf(fid_source, 'source /tools/software/cadence/ic/cshrc.latest\n');
    % fclose(fid_source);cat

    % initalize shellscript
    tcsh = fullfile(path, filename + ".tcsh");
    fid = fopen(tcsh, 'wt+');
    
    % extract script names
    num_netlist = length(netlist_cell);
    netlist = cell(num_netlist, 1);
    for i = 1:1:num_netlist
        [~, netlist_name, netlist_ext] = fileparts(netlist_cell{i});
        netlist{i} = netlist_name + netlist_ext;
    end

    num_ocn = length(ocn_cell);
    ocn = cell(num_ocn, 1);
    for i = 1:1:num_ocn
        [~, ocn_name, ocn_ext] = fileparts(ocn_cell{i});
        ocn{i} = ocn_name + ocn_ext;
    end

    % remove any duplicates
    netlist = unique(string(netlist));
    num_netlist = length(netlist);
    ocn = unique(string(ocn));
    num_ocn = length(ocn);

    % print shellscript
    fprintf(fid, '#!/bin/tcsh\n\n');
    
    % for some reason, needs ASSURAHOME to run spectre in the command line
    fprintf(fid, 'setenv ASSURAHOME /tools/software/cadence/assura/618/latest\n');
    fprintf(fid, 'source /tools/software/cadence/ic/cshrc.latest\n');

    if ~matches(netlist_path, "") % if netlist_path is specified
        fprintf(fid, 'cd %s\n', netlist_path);
    end

    fprintf(fid, '\n# run spectre simulation(s)\n');
    for i = 1:1:num_netlist
        % skip this simulation if the .scs file is named "netlist" --> it's for monte carlo and must be run in OCEAN
        if ~matches(netlist(i), "netlist") 
            fprintf(fid, 'spectre %s\n', netlist(i));
            fprintf(fid, '# check if simulation failed\n');
            fprintf(fid, 'set fatal_flag = `grep -c "fatal error" %s.log`\n', erase(netlist(i), ".scs"));
            fprintf(fid, 'if ( `echo "$fatal_flag > 0" | bc -l` ) then\n');
            fprintf(fid, '\techo "Fatal spectre error encountered in run of %s. Exiting shellscript..."\n', netlist(i));
            fprintf(fid, '\texit\n');
            fprintf(fid, 'endif\n\n');
        end
    end
    fprintf(fid, '# run ocean script(s)\n');
    for i = 1:1:num_ocn
        fprintf(fid, 'ocean -restore %s\n', ocn(i));
    end
    fprintf(fid, '\n# exit shell\n');
    fprintf(fid, 'exit\n');
    fclose(fid);

    fprintf(2, "IMPORTANT!! Before running %s.tcsh, you must call ""dos2unix %s.tcsh"" in the terminal.\n", filename, filename);
    fprintf("To run %s.tcsh, call ""system('tcsh %s.tcsh')""!\n", filename, filename);

    % edit(tcsh);
end
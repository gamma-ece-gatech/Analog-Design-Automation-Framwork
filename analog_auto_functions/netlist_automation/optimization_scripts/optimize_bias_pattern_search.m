function [tcsh, spectre, ocn] = optimize_bias_pattern_search(init_VCASN, init_VCASP, wingspan, wingstep, soft_cell, in_net, out_net, soft_cell_netlist, top_level_netlist, path)
    % Finds the optimal DC bias point of the given soft cell through 
    % guessing and iteration. We will generate a shellscript that will
    % iterate the soft_cell_netlist's bias & resimulate the top-level 
    % netlist until we find the bias point that maximizes DC gain. We also
    % generate the necessary spectre netlist & OCEAN script used in
    % simulation by the shellscript. 

    % NOTE: Currently programmed to optimize VCASN & VCASP if they exist in
    % the soft cell's topology.

    % NOTE: Optimization performed using pattern search, with the search.
    % The search pattern is a cross with equal arm lengths of 'wingspan'.
    % A built in momentum effect will speed up the shortening of the
    % wingspan if the search position remains stagnant for multiple steps.

    % Inputs:
    %   init_VCASN [num]: initial guess for VCASN
    %   init_VCASP [num]: initial guess for VCASP
    %   wingspan [num]: initial wingspan of pattern search
    %   wingstep [num]: amount to decrement wingspan by per unsuccessful
    %       iteration
    %   soft_cell: SoftCellClass obj whose bias we wish to optimize
    %   in_net [str]: input net to evaluate gain from
    %   out_net [str]: output net to evaluate gain from
    %   soft_cell_netlist [str]: path to the netlist of the soft cell whose bias
    %       we wish to optimize
    %   top_level_netlist [str]: path to top-level netlist that contains the soft
    %       cell. we will optimize for this system's overall DC gain
    %   path [str]: path to write new scripts into

    % Outputs:
    %   tcsh [str]: path of generated shellscript
    %   spectre [str]: path of generated spectre netlist used in optimization sims
    %   ocn [str]: path of generated OCEAN script used to process optimization sims

    % initalize file names
    sim_name = sprintf('optimize_%s_bias', soft_cell.unique_name);
    tcsh = fullfile(path, sim_name + ".tcsh");
    spectre = fullfile(path, sim_name + ".scs");
    ocn = fullfile(path, sim_name + ".ocn");

    % check soft cell to see if bias points to optimize
    topology = soft_cell.chart.topology;
    if ~(contains(topology, "telescopic") || contains(topology, "cascode"))
        % no VCASN / VCASP to optimize for
        warning('SoftCells:general', 'WARNING: %s has no DC bias points to optimize! No additional scripts generated for %s.', topology, soft_cell.unique_name);
        return
    end

    %% generate spectre netlist for optimization simulation
    fid_scs = fopen(spectre, 'wt+');

    % copy top_level_netlist into new optimization netlist
    fid_top = fopen(top_level_netlist, 'r');
    while true
        tline = fgetl(fid_top);
        if ~ischar(tline)
            break
        end
        % copy each line into new_netlist
        fprintf(fid_scs, "%s\n", tline);
        % add header line
        if contains(tline, "// Programmatically created top-level netlist.")
            fprintf(fid_scs, '// Simulating to optimize DC bias point.\n');
        end
    end
    fclose(fid_top);

    % append simulation script to netlist
    fprintf(fid_scs, '\n');
    fprintf(fid_scs, '// ac simulation to extract overall gain\n');
    fprintf(fid_scs, 'simulatorOptions options psfversion="1.4.0" reltol=1e-3 vabstol=1e-6 \\\n');
    fprintf(fid_scs, '\tiabstol=1e-12 temp=27 tnom=27 scalem=1.0 scale=1.0 gmin=1e-12 rforce=1 \\\n');
    fprintf(fid_scs, '\tmaxnotes=5 maxwarns=5 digits=5 cols=80 pivrel=1e-3\n');
    fprintf(fid_scs, '\n');
    fprintf(fid_scs, 'ac ac start=10 stop=10G dec=10\n');
    fprintf(fid_scs, '\n');
    fprintf(fid_scs, '// print results to rawfile\n');
    fprintf(fid_scs, 'dcOpInfo info what=oppoint where=rawfile\n');
    fprintf(fid_scs, 'modelParameter info what=models where=rawfile\n');
    fprintf(fid_scs, 'element info what=inst where=rawfile\n');
    fprintf(fid_scs, 'outputParameter info what=output where=rawfile\n');
    fprintf(fid_scs, 'designParamVals info what=parameters where=rawfile\n');
    fprintf(fid_scs, 'primitives info what=primitives where=rawfile\n');
    fprintf(fid_scs, 'subckts info what=subckts where=rawfile\n');
    fprintf(fid_scs, '\n');
    fprintf(fid_scs, '// save options\n');
    if soft_cell.differential
        fprintf(fid_scs, 'save %sp %sm %sp %sm\n', in_net, in_net, out_net, out_net);
    else
        fprintf(fid_scs, 'save %s %s\n', in_net, out_net);
    end
    fprintf(fid_scs, 'saveOptions options save=allpub\n');
    fprintf(fid_scs, '\n');
    fclose(fid_scs);

    %% generate ocean script for optimization simulation
    fid_ocn = fopen(ocn, 'wt+');
    
    % determine rawfile path (where simulation results are stored)
    rawfile = sim_name + ".raw";
    data_out = "temp";

    % print OCEAN script
    fprintf(fid_ocn, '; OCEAN script for extracting top-level DC gain for bias optimization\n');
    fprintf(fid_ocn, 'openResults("%s")\n', rawfile);
    fprintf(fid_ocn, 'selectResult( ''ac )\n');
    if soft_cell.differential
        fprintf(fid_ocn, 'gain = (VF("%sp") - VF("%sm"))/(VF("%sp") - VF("%sm"))\n', out_net, out_net, in_net, in_net);
    else
        fprintf(fid_ocn, 'gain = VF("%s")/VF("%s")\n', out_net, in_net);
    end
    fprintf(fid_ocn, 'dB_gain = dB20(gain)\n');
    fprintf(fid_ocn, 'DC_gain = value(dB_gain ''freq 10)\n');
    fprintf(fid_ocn, 'ocnPrint(?output "%s" DC_gain)\n', data_out);
    % can't access parent shell from child shell --> just print to file
    % sprintf(DC_gain_str "%L" DC_gain)
    % setShellEnvVar(strcat("MYVAR=" DC_gain_str))
    fprintf(fid_ocn, '\n; exit OCEAN environment\n');
    fprintf(fid_ocn, 'exit\n');
    fclose(fid_ocn);

    %% generate shellscript that will optimize DC bias points
    fid_tcsh = fopen(tcsh, 'wt+');
    
    % specify simulation variables
    VDD = soft_cell.VDD; VSS = soft_cell.VSS;
    [~, soft_cell_name, soft_cell_ext] = fileparts(soft_cell_netlist);
    netlist_name = soft_cell_name + soft_cell_ext;
    logfile_name = "pattern_search_" + soft_cell.unique_name + "_bias.log";
    
    fprintf(fid_tcsh, '#!/bin/tcsh\n');
    fprintf(fid_tcsh, '# shellscript that iterates for optimal DC bias\n');
    fprintf(fid_tcsh, '# pattern search to get DC gain global maximum of %s...\n', netlist_name);
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, 'source /tools/software/cadence/ic/cshrc.latest\n');
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, '# initialize variables\n');
    fprintf(fid_tcsh, 'setenv steps 1\n');
    fprintf(fid_tcsh, 'setenv wingspan %0.3f\n', wingspan);
    fprintf(fid_tcsh, 'setenv wingstep %0.3f\n', wingstep);
    fprintf(fid_tcsh, 'setenv VCASN %0.2f\n', init_VCASN);
    fprintf(fid_tcsh, 'setenv VCASP %0.2f\n', init_VCASP);
    fprintf(fid_tcsh, 'setenv VDD %0.1f\n', VDD);
    fprintf(fid_tcsh, 'setenv VSS %0.1f\n', VSS);
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, '# create log file\n');
    fprintf(fid_tcsh, 'touch %s\n', logfile_name);
    fprintf(fid_tcsh, 'echo "Log file for %s.scs:\\n" >> %s\n', sim_name, logfile_name);
    fprintf(fid_tcsh, 'echo "Initial simulation results:" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, '# run initial simulations to calculate gradient (VCASN)\n');
    fprintf(fid_tcsh, 'sed -i "s/Vcasn (VCASN VSS) vsource dc=.*type=dc/Vcasn (VCASN VSS) vsource dc=$VCASN type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, 'sed -i "s/Vcasp (VCASP VSS) vsource dc=.*type=dc/Vcasp (VCASP VSS) vsource dc=$VCASP type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, 'spectre %s.scs\n', sim_name);
    fprintf(fid_tcsh, '# check if simulation failed\n');
    fprintf(fid_tcsh, 'set fatal_flag = `grep -c "fatal error" %s.log`\n', sim_name);
    fprintf(fid_tcsh, 'if ( `echo "$fatal_flag > 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\techo "Fatal spectre error in spectre simulation occured at step $steps with VCASN = $VCASN V. Terminating program..."\n');
    fprintf(fid_tcsh, '\techo "\\nFatal error in spectre simulation occured at step $steps with VCASN = $VCASN V. Terminating program..." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\tbreak\n');
    fprintf(fid_tcsh, 'endif\n');
    fprintf(fid_tcsh, 'ocean -restore %s.ocn\n', sim_name);
    fprintf(fid_tcsh, 'if ( `grep -c m temp` ) then\n');
    fprintf(fid_tcsh, '\t# convert milli-dB cadence notation to numerical dB\n');
    fprintf(fid_tcsh, '\tsed -i "s/m//g" temp\n');
    fprintf(fid_tcsh, '\tset center_gain = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\tset center_gain = `echo "scale=5; $prev_DC_gain_n/1000" | bc`\n');
    fprintf(fid_tcsh, 'else\n');
    fprintf(fid_tcsh, '\t# no conversion needed\n');
    fprintf(fid_tcsh, '\tset center_gain = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, 'endif\n');
    fprintf(fid_tcsh, 'echo "VCASN:\\t$VCASN\\tVCASP:\\t$VCASP\\tDC Gain:\\t$center_gain" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, '# enter pattern search algorithm\n');
    fprintf(fid_tcsh, 'echo "\\n\\nPattern Search Steps:\\n" >> %s\n', logfile_name);
    fprintf(fid_tcsh, 'set center_count = 1\n');
    fprintf(fid_tcsh, 'while (1)\n');
    fprintf(fid_tcsh, '\techo "Simulating step $steps with wingspan $wingspan..." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t# calculate wingspan\n');
    fprintf(fid_tcsh, '\tset north_VCASN = `echo "scale=3; $VCASN + $wingspan" | bc`\n');
    fprintf(fid_tcsh, '\tset south_VCASN = `echo "scale=3; $VCASN - $wingspan" | bc`\n');
    fprintf(fid_tcsh, '\tset east_VCASP = `echo "scale=3; $VCASP + $wingspan" | bc`\n');
    fprintf(fid_tcsh, '\tset west_VCASP = `echo "scale=3; $VCASP - $wingspan" | bc`\n');
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# limit wingspan to bounds [VSS, VDD] if they are exceeded\n');
    fprintf(fid_tcsh, '\tif ( `echo "$north_VCASN > $VDD" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t# north_VCASN should always be greater than the center point\n');
    fprintf(fid_tcsh, '\t\tset north_VCASN = `echo $VDD`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tif ( `echo "$south_VCASN < $VSS" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t# south_VCASN should always be less than the center point\n');
    fprintf(fid_tcsh, '\t\tset south_VCASN = `echo $VSS`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tif ( `echo "$east_VCASP > $VDD" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t# east_VCASP should always be greater than the center point\n');
    fprintf(fid_tcsh, '\t\tset east_VCASP = `echo $VDD`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tif ( `echo "$west_VCASP < $VSS" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t# set west_VCASP should always be less than the center point\n');
    fprintf(fid_tcsh, '\t\tset west_VCASP = `echo $VSS`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# run spectre simulation at different wingspan points\n');
    fprintf(fid_tcsh, '\t# NORTH POINT\n');
    fprintf(fid_tcsh, '\tsed -i "s/Vcasn (VCASN VSS) vsource dc=.*type=dc/Vcasn (VCASN VSS) vsource dc=$north_VCASN type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, '\tsed -i "s/Vcasp (VCASP VSS) vsource dc=.*type=dc/Vcasp (VCASP VSS) vsource dc=$VCASP type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, '\tspectre %s.scs\n', sim_name);
    fprintf(fid_tcsh, '\t# check if simulation failed\n');
    fprintf(fid_tcsh, '\tset fatal_flag = `grep -c "fatal error" %s.log`\n', sim_name);
    fprintf(fid_tcsh, '\tif ( `echo "$fatal_flag > 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\techo "Fatal spectre error in spectre simulation occured at step $steps with VCASN = $VCASN V. Terminating program..."\n');
    fprintf(fid_tcsh, '\t\techo "\\nFatal error in spectre simulation occured at step $steps with VCASN = $VCASN V. Terminating program..." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\tbreak\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tocean -restore %s.ocn\n', sim_name);
    fprintf(fid_tcsh, '\tif ( `grep -c m temp` ) then\n');
    fprintf(fid_tcsh, '\t\t# convert milli-dB cadence notation to numerical dB\n');
    fprintf(fid_tcsh, '\t\tsed -i "s/m//g" temp\n');
    fprintf(fid_tcsh, '\t\tset north_gain = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\t\tset north_gain = `scale=5; echo "$DC_gain_n/1000" | bc\n');
    fprintf(fid_tcsh, '\telse\n');
    fprintf(fid_tcsh, '\t\t# no conversion needed\n');
    fprintf(fid_tcsh, '\t\tset north_gain = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\techo "North Point:\\tVCASN:\\t$north_VCASN\\tVCASP:\\t$VCASP\\tDC Gain:\\t$north_gain" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# SOUTH POINT\n');
    fprintf(fid_tcsh, '\tsed -i "s/Vcasn (VCASN VSS) vsource dc=.*type=dc/Vcasn (VCASN VSS) vsource dc=$south_VCASN type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, '\tsed -i "s/Vcasp (VCASP VSS) vsource dc=.*type=dc/Vcasp (VCASP VSS) vsource dc=$VCASP type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, '\tspectre %s.scs\n', sim_name);
    fprintf(fid_tcsh, '\t# check if simulation failed\n');
    fprintf(fid_tcsh, '\tset fatal_flag = `grep -c "fatal error" %s.log`\n', sim_name);
    fprintf(fid_tcsh, '\tif ( `echo "$fatal_flag > 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\techo "Fatal spectre error in spectre simulation occured at step $steps with VCASN = $VCASN V. Terminating program..."\n');
    fprintf(fid_tcsh, '\t\techo "\\nFatal error in spectre simulation occured at step $steps with VCASN = $VCASN V. Terminating program..." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\tbreak\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tocean -restore %s.ocn\n', sim_name);
    fprintf(fid_tcsh, '\tif ( `grep -c m temp` ) then\n');
    fprintf(fid_tcsh, '\t\t# convert milli-dB cadence notation to numerical dB\n');
    fprintf(fid_tcsh, '\t\tsed -i "s/m//g" temp\n');
    fprintf(fid_tcsh, '\t\tset south_gain = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\t\tset south_gain = `scale=5; echo "$DC_gain_n/1000" | bc`\n');
    fprintf(fid_tcsh, '\telse\n');
    fprintf(fid_tcsh, '\t\t# no conversion needed\n');
    fprintf(fid_tcsh, '\t\tset south_gain = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\techo "South Point:\\tVCASN:\\t$south_VCASN\\tVCASP:\\t$VCASP\\tDC Gain:\\t$south_gain" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# EAST POINT\n');
    fprintf(fid_tcsh, '\tsed -i "s/Vcasn (VCASN VSS) vsource dc=.*type=dc/Vcasn (VCASN VSS) vsource dc=$VCASN type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, '\tsed -i "s/Vcasp (VCASP VSS) vsource dc=.*type=dc/Vcasp (VCASP VSS) vsource dc=$east_VCASP type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, '\tspectre %s.scs\n', sim_name);
    fprintf(fid_tcsh, '\t# check if simulation failed\n');
    fprintf(fid_tcsh, '\tset fatal_flag = `grep -c "fatal error" %s.log`\n', sim_name);
    fprintf(fid_tcsh, '\tif ( `echo "$fatal_flag > 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\techo "Fatal spectre error in spectre simulation occured at step $steps with VCASN = $VCASN V. Terminating program..."\n');
    fprintf(fid_tcsh, '\t\techo "\\nFatal error in spectre simulation occured at step $steps with VCASN = $VCASN V. Terminating program..." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\tbreak\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tocean -restore %s.ocn\n', sim_name);
    fprintf(fid_tcsh, '\tif ( `grep -c m temp` ) then\n');
    fprintf(fid_tcsh, '\t\t# convert milli-dB cadence notation to numerical dB\n');
    fprintf(fid_tcsh, '\t\tsed -i "s/m//g" temp\n');
    fprintf(fid_tcsh, '\t\tset east_gain = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\t\tset east_gain = `scale=5; echo "$DC_gain_n/1000" | bc`\n');
    fprintf(fid_tcsh, '\telse\n');
    fprintf(fid_tcsh, '\t\t# no conversion needed\n');
    fprintf(fid_tcsh, '\t\tset east_gain = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\techo "East Point:\\tVCASN:\\t$VCASN\\tVCASP:\\t$east_VCASP\\tDC Gain:\\t$east_gain" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# WEST POINT\n');
    fprintf(fid_tcsh, '\tsed -i "s/Vcasn (VCASN VSS) vsource dc=.*type=dc/Vcasn (VCASN VSS) vsource dc=$VCASN type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, '\tsed -i "s/Vcasp (VCASP VSS) vsource dc=.*type=dc/Vcasp (VCASP VSS) vsource dc=$west_VCASP type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, '\tspectre %s.scs\n', sim_name);
    fprintf(fid_tcsh, '\t# check if simulation failed\n');
    fprintf(fid_tcsh, '\tset fatal_flag = `grep -c "fatal error" %s`\n', logfile_name);
    fprintf(fid_tcsh, '\tif ( `echo "$fatal_flag > 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\techo "Fatal spectre error in spectre simulation occured at step $steps with VCASN = $VCASN V. Terminating program..."\n');
    fprintf(fid_tcsh, '\t\techo "\\nFatal error in spectre simulation occured at step $steps with VCASN = $VCASN V. Terminating program..." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\tbreak\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tocean -restore %s.ocn\n', sim_name);
    fprintf(fid_tcsh, '\tif ( `grep -c m temp` ) then\n');
    fprintf(fid_tcsh, '\t\t# convert milli-dB cadence notation to numerical dB\n');
    fprintf(fid_tcsh, '\t\tsed -i "s/m//g" temp\n');
    fprintf(fid_tcsh, '\t\tset west_gain = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\t\tset west_gain = `scale=5; echo "$DC_gain_n/1000" | bc`\n');
    fprintf(fid_tcsh, '\telse\n');
    fprintf(fid_tcsh, '\t\t# no conversion needed\n');
    fprintf(fid_tcsh, '\t\tset west_gain = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\techo "West Point:\\tVCASN:\\t$VCASN\\tVCASP:\\t$west_VCASP\\tDC Gain:\\t$west_gain" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# find maximum gain\n');
    fprintf(fid_tcsh, '\tset max_gain = `echo $center_gain`\n');
    fprintf(fid_tcsh, '\tset next_point = 0\n');
    fprintf(fid_tcsh, '\tif ( `echo "$north_gain > $max_gain" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tset max_gain = `echo $north_gain`\n');
    fprintf(fid_tcsh, '\t\tset next_point = 1\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tif ( `echo "$south_gain > $max_gain" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tset max_gain = `echo $south_gain`\n');
    fprintf(fid_tcsh, '\t\tset next_point = 2\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tif ( `echo "$east_gain > $max_gain" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tset max_gain = `echo $east_gain`\n');
    fprintf(fid_tcsh, '\t\tset next_point = 3\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tif ( `echo "$west_gain > $max_gain" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tset max_gain = `echo $west_gain`\n');
    fprintf(fid_tcsh, '\t\tset next_point = 4\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# determine next point\n');
    fprintf(fid_tcsh, '\tif ( `echo "$next_point == 1" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tif ( `echo "$VCASN == $north_VCASN" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t\t# not actually moving\n');
    fprintf(fid_tcsh, '\t\t\tset next_point = 0\n');
    fprintf(fid_tcsh, '\t\telse\n');
    fprintf(fid_tcsh, '\t\t\tset VCASN = `echo $north_VCASN`\n');
    fprintf(fid_tcsh, '\t\t\tset center_gain = `echo $north_gain`\n');
    fprintf(fid_tcsh, '\t\t\tset center_count = 0\n');
    fprintf(fid_tcsh, '\t\t\techo "Maximum gain is $max_gain. Heading north to VCASN = $VCASN V and VCASP = $VCASP V...\\n" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\tendif\n');
    fprintf(fid_tcsh, '\telse if ( `echo "$next_point == 2" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tif ( `echo "$VCASN == $south_VCASN" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t\t# not actually moving\n');
    fprintf(fid_tcsh, '\t\t\tset next_point = 0\n');
    fprintf(fid_tcsh, '\t\telse\n');
    fprintf(fid_tcsh, '\t\t\tset VCASN = `echo $south_VCASN`\n');
    fprintf(fid_tcsh, '\t\t\tset center_gain = `echo $south_gain`\n');
    fprintf(fid_tcsh, '\t\t\tset center_count = 0\n');
    fprintf(fid_tcsh, '\t\t\techo "Maximum gain is $max_gain. Heading south to VCASN = $VCASN V and VCASP = $VCASP V...\\n" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\tendif\n');
    fprintf(fid_tcsh, '\telse if ( `echo "$next_point == 3" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tif ( `echo "$VCASP == $east_VCASP" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t\t# not actually moving\n');
    fprintf(fid_tcsh, '\t\t\tset next_point = 0\n');
    fprintf(fid_tcsh, '\t\telse\n');
    fprintf(fid_tcsh, '\t\t\tset VCASP = `echo $east_VCASP`\n');
    fprintf(fid_tcsh, '\t\t\tset center_gain = `echo $east_gain`\n');
    fprintf(fid_tcsh, '\t\t\tset center_count = 0\n');
    fprintf(fid_tcsh, '\t\t\techo "Maximum gain is $max_gain. Heading east to VCASN = $VCASN V and VCASP = $VCASP V...\\n" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\tendif\n');
    fprintf(fid_tcsh, '\telse if ( `echo "$next_point == 4" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tif ( `echo "$VCASP == $west_VCASP" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t\t# not actually moving\n');
    fprintf(fid_tcsh, '\t\t\tset next_point = 0\n');
    fprintf(fid_tcsh, '\t\telse\n');
    fprintf(fid_tcsh, '\t\t\tset VCASP = `echo $west_VCASP`\n');
    fprintf(fid_tcsh, '\t\t\tset center_gain = `echo $west_gain`\n');
    fprintf(fid_tcsh, '\t\t\tset center_count = 0\n');
    fprintf(fid_tcsh, '\t\t\techo "Maximum gain is $max_gain. Heading west to VCASN = $VCASN V and VCASP = $VCASP V...\\n" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\tendif\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tif ( `echo "$next_point == 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t# shrink wingspan\n');
    fprintf(fid_tcsh, '\t\tset center_count = `echo "$center_count + 1" | bc`\n');
    fprintf(fid_tcsh, '\t\tset wingspan = `echo "scale=2; $wingspan - ($wingstep*$center_count)" | bc`\n');
    fprintf(fid_tcsh, '\t\techo "Maximum gain is $max_gain. Staying center at VCASN = $VCASN V and VCASP = $VCASP V. Shrinking wingspan to $wingspan...\\n" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# test for convergence\n');
    fprintf(fid_tcsh, '\tif ( `echo "$wingspan <= 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tsed -i "s/Vcasn (VCASN VSS) vsource dc=.*type=dc/Vcasn (VCASN VSS) vsource dc=$VCASN type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, '\t\tsed -i "s/Vcasp (VCASP VSS) vsource dc=.*type=dc/Vcasp (VCASP VSS) vsource dc=$VCASP type=dc/g" %s\n', netlist_name); 
    fprintf(fid_tcsh, '\t\techo "Zero wingspan reached. Pattern search took $steps steps taken to reach convergence."\n');
    fprintf(fid_tcsh, '\t\techo "Maximum gain of $max_gain found at VCASN = $VCASN V and VCASP = $VCASP V. Exiting program..."\n');
    fprintf(fid_tcsh, '\t\techo "Zero wingspan reached. Pattern search took $steps steps taken to reach convergence." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\techo "Maximum gain of $max_gain found at VCASN = $VCASN V and VCASP = $VCASP V. Exiting program..." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\tbreak\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# increment step\n');
    fprintf(fid_tcsh, '\tset steps = `echo "$steps + 1" | bc`\n');
    fprintf(fid_tcsh, 'end\n');
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, 'rm temp\n');
    fclose(fid_tcsh);
    
end
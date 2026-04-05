function [tcsh, spectre, ocn] = optimize_bias_gradient_descent(init_VCASN, init_VCASP, gamma, soft_cell, in_net, out_net, soft_cell_netlist, top_level_netlist, path)
    % Finds the optimal DC bias point of the given soft cell through 
    % guessing and iteration. We will generate a shellscript that will
    % iterate the soft_cell_netlist's bias & resimulate the top-level 
    % netlist until we find the bias point that maximizes DC gain. We also
    % generate the necessary spectre netlist & OCEAN script used in
    % simulation by the shellscript. 

    % NOTE: Currently programmed to optimize VCASN & VCASP if they exist in
    % the soft cell's topology.

    % NOTE: Optimization performed using gradient descent.

    % Inputs:
    %   init_VCASN [num]: initial guess for VCASN
    %   init_VCASP [num]: initial guess for VCASP
    %   gamma [num]: learning rate for gradient descent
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
    max_steps = 50; min_step_size = 0.01; max_step_size = 1;
    VDD = soft_cell.VDD; VSS = soft_cell.VSS;
    [~, soft_cell_name, soft_cell_ext] = fileparts(soft_cell_netlist);
    netlist_name = soft_cell_name + soft_cell_ext;
    logfile_name = "gradient_descent_" + soft_cell.unique_name + "_bias.log";
    
    fprintf(fid_tcsh, '#!/bin/tcsh\n');
    fprintf(fid_tcsh, '# shellscript that iterates for optimal DC bias\n');
    fprintf(fid_tcsh, '# gradient descent to get DC gain local maximum of %s...\n', netlist_name);
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, 'source /tools/software/cadence/ic/cshrc.latest\n');
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, '# initialize variables\n');
    fprintf(fid_tcsh, 'setenv max_steps %d\n', max_steps);
    fprintf(fid_tcsh, 'setenv max_step_size %d\n', max_step_size);
    fprintf(fid_tcsh, 'setenv steps 1\n');
    fprintf(fid_tcsh, 'setenv min_step_size %0.3f\n', min_step_size);
    fprintf(fid_tcsh, 'setenv init_step_n -0.25\n');
    fprintf(fid_tcsh, 'setenv init_step_p 0.25\n');
    fprintf(fid_tcsh, 'setenv gamma %0.2f\n', gamma);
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
    fprintf(fid_tcsh, '\tset prev_DC_gain_n = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\tset prev_DC_gain_n = `echo "scale=5; $prev_DC_gain_n/1000" | bc`\n');
    fprintf(fid_tcsh, 'else\n');
    fprintf(fid_tcsh, '\t# no conversion needed\n');
    fprintf(fid_tcsh, 'set prev_DC_gain_n = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, 'endif\n');
    fprintf(fid_tcsh, 'echo "VCASN:\\t$VCASN\\tVCASP:\\t$VCASP\\tDC Gain:\\t$prev_DC_gain_n" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, '# update VCASN in netlist with initial step\n');
    fprintf(fid_tcsh, 'set prev_VCASN = `echo $VCASN`\n');
    fprintf(fid_tcsh, 'set VCASN = `echo "scale=2; $VCASN + $init_step_n" | bc`\n');
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, '# re-run simulation to calculate "gradient" w.r.t. VCASN\n');
    fprintf(fid_tcsh, 'sed -i "s/Vcasn (VCASN VSS) vsource dc=.*type=dc/Vcasn (VCASN VSS) vsource dc=$VCASN type=dc/g" %s\n', netlist_name);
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
    fprintf(fid_tcsh, '\tset DC_gain_n = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\tset DC_gain_n = `scale=5; echo "$DC_gain_n/1000" | bc`\n');
    fprintf(fid_tcsh, 'else\n');
    fprintf(fid_tcsh, '\t# no conversion needed\n');
    fprintf(fid_tcsh, '\tset DC_gain_n = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, 'endif\n');
    fprintf(fid_tcsh, 'set prev_DC_gain_p = `echo $DC_gain_n`\n');
    fprintf(fid_tcsh, 'echo "VCASN:\\t$VCASN\\tVCASP:\\t$VCASP\\tDC Gain:\\t$DC_gain_n" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, '# update VCASP in netlist with initial step\n');
    fprintf(fid_tcsh, 'set prev_VCASP = `echo $VCASP`\n');
    fprintf(fid_tcsh, 'set VCASP = `echo "scale=2; $VCASP + $init_step_p" | bc`\n');
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, '# re-run simulation to calculate "gradient" w.r.t. VCASP\n');
    fprintf(fid_tcsh, 'sed -i "s/Vcasp (VCASP VSS) vsource dc=.*type=dc/Vcasp (VCASP VSS) vsource dc=$VCASP type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, 'spectre %s.scs\n', sim_name);
    fprintf(fid_tcsh, '# check if simulation failed\n');
    fprintf(fid_tcsh, 'set fatal_flag = `grep -c "fatal error" %s.log`\n', sim_name);
    fprintf(fid_tcsh, 'if ( `echo "$fatal_flag > 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\techo "Fatal spectre error in spectre simulation occured at step $steps with VCASP = $VCASP V. Terminating program..."\n');
    fprintf(fid_tcsh, '\techo "\\nFatal error in spectre simulation occured at step $steps with VCASP = $VCASP V. Terminating program..." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\tbreak\n');
    fprintf(fid_tcsh, 'endif\n');
    fprintf(fid_tcsh, 'ocean -restore %s.ocn\n', sim_name);
    fprintf(fid_tcsh, 'if ( `grep -c m temp` ) then\n');
    fprintf(fid_tcsh, '\t# convert milli-dB cadence notation to numerical dB\n');
    fprintf(fid_tcsh, '\tsed -i "s/m//g" temp\n');
    fprintf(fid_tcsh, '\tset DC_gain_p = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\tset DC_gain_p = `scale=5; echo "$DC_gain_p/1000" | bc`\n');
    fprintf(fid_tcsh, 'else\n');
    fprintf(fid_tcsh, '\t# no conversion needed\n');
    fprintf(fid_tcsh, '\tset DC_gain_p = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, 'endif\n');
    fprintf(fid_tcsh, 'echo "VCASN:\\t$VCASN\\tVCASP:\\t$VCASP\\tDC Gain:\\t$DC_gain_p" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, '# search for optimal DC bias point with gradient descent\n');
    fprintf(fid_tcsh, 'echo "\\nGradient Descent Steps:" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, 'while ($steps < $max_steps)\n');
    fprintf(fid_tcsh, '\t# calculate next VCASN step\n');
    fprintf(fid_tcsh, '\tif ( `echo "$VCASN == $prev_VCASN" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tset gradient_n = 0\n');
    fprintf(fid_tcsh, '\telse\n');
    fprintf(fid_tcsh, '\t\tset gradient_n = `echo "scale=5; ($DC_gain_n - $prev_DC_gain_n)/($VCASN - $prev_VCASN)" | bc`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tset step_size_n = `echo "scale=5; $gradient_n * $gamma" | bc`\n');
    fprintf(fid_tcsh, '\t# limit max step size\n');
    fprintf(fid_tcsh, '\tif ( `echo "$step_size_n > 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tif ( `echo "$step_size_n > $max_step_size" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t\tset step_size_n = `echo $max_step_size`\n');
    fprintf(fid_tcsh, '\t\tendif\n');
    fprintf(fid_tcsh, '\telse if ( `echo "$step_size_n < 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tif ( `echo "($step_size_n)*(-1) > $max_step_size" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t\tset step_size_n = `echo "($max_step_size)*(-1)" | bc -l`\n');
    fprintf(fid_tcsh, '\t\tendif\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\techo "Step Number:\\t$steps\\tDC_gain_n=$DC_gain_n\\tprev_DC_gain_n=$prev_DC_gain_n\\tVCASN=$VCASN\\tprev_VCASN=$prev_VCASN" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# calculate next VCASP step\n');
    fprintf(fid_tcsh, '\tif ( `echo "$VCASP == $prev_VCASP" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tset gradient_p = 0\n');
    fprintf(fid_tcsh, '\telse\n');
    fprintf(fid_tcsh, '\t\tset gradient_p = `echo "scale=5; ($DC_gain_p - $prev_DC_gain_p)/($VCASP - $prev_VCASP)" | bc`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tset step_size_p = `echo "scale=5; $gradient_p * $gamma" | bc`\n');
    fprintf(fid_tcsh, '\t# limit max step size\n');
    fprintf(fid_tcsh, '\tif ( `echo "$step_size_p > 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tif ( `echo "$step_size_p > $max_step_size" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t\tset step_size_p = `echo $max_step_size`\n');
    fprintf(fid_tcsh, '\t\tendif\n');
    fprintf(fid_tcsh, '\telse if ( `echo "$step_size_p < 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tif ( `echo "($step_size_p)*(-1) > $max_step_size" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\t\tset step_size_p = `echo "($max_step_size)*(-1)" | bc -l`\n');
    fprintf(fid_tcsh, '\t\tendif\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\techo "Step Number:\\t$steps\\tDC_gain_p=$DC_gain_p\\tprev_DC_gain_p=$prev_DC_gain_p\\tVCASP=$VCASP\\tprev_VCASP=$prev_VCASP" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# update VCASN parameters\n');
    fprintf(fid_tcsh, '\tset prev_DC_gain_n = `echo $DC_gain_n`\n');
    fprintf(fid_tcsh, '\tset prev_VCASN = `echo $VCASN`\n');
    fprintf(fid_tcsh, '\tset VCASN = `scale=3; echo "$VCASN + $step_size_n" | bc`\n');
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# re-run simulation to calculate "gradient" w.r.t. VCASN\n');
    fprintf(fid_tcsh, '\tsed -i "s/Vcasn (VCASN VSS) vsource dc=.*type=dc/Vcasn (VCASN VSS) vsource dc=$VCASN type=dc/g" %s\n', netlist_name);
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
    fprintf(fid_tcsh, '\t\tset DC_gain_n = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\t\tset DC_gain_n = `scale=5; echo "$DC_gain_n/1000" | bc`\n');
    fprintf(fid_tcsh, '\telse\n');
    fprintf(fid_tcsh, '\t\t# no conversion needed\n');
    fprintf(fid_tcsh, '\t\tset DC_gain_n = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tset prev_DC_gain_p = `echo $DC_gain_n`\n');
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# update VCASP parameters\n');
    fprintf(fid_tcsh, '\t# set prev_DC_gain_p = `echo $DC_gain_p`\n');
    fprintf(fid_tcsh, '\tset prev_VCASP = `echo $VCASP`\n');
    fprintf(fid_tcsh, '\tset VCASP = `scale=3; echo "$VCASP + $step_size_p" | bc`\n');
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# re-run simulation to calculate "gradient" w.r.t. VCASP\n');
    fprintf(fid_tcsh, '\tsed -i "s/Vcasp (VCASP VSS) vsource dc=.*type=dc/Vcasp (VCASP VSS) vsource dc=$VCASP type=dc/g" %s\n', netlist_name);
    fprintf(fid_tcsh, '\tspectre %s.scs\n', sim_name);
    fprintf(fid_tcsh, '\t# check if simulation failed\n');
    fprintf(fid_tcsh, '\tset fatal_flag = `grep -c "fatal error" %s.log`\n', sim_name);
    fprintf(fid_tcsh, '\tif ( `echo "$fatal_flag > 0" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\techo "Fatal spectre error in spectre simulation occured at step $steps with VCASP = $VCASP V. Terminating program..."\n');
    fprintf(fid_tcsh, '\t\techo "\\nFatal error in spectre simulation occured at step $steps with VCASP = $VCASP V. Terminating program..." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\tbreak\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\tocean -restore %s.ocn\n', sim_name);
    fprintf(fid_tcsh, '\tif ( `grep -c m temp` ) then\n');
    fprintf(fid_tcsh, '\t\t# convert milli-dB cadence notation to numerical dB\n');
    fprintf(fid_tcsh, '\t\tsed -i "s/m//g" temp\n');
    fprintf(fid_tcsh, '\t\tset DC_gain_p = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\t\tset DC_gain_p = `scale=5; echo "$DC_gain_p/1000" | bc`\n');
    fprintf(fid_tcsh, '\telse\n');
    fprintf(fid_tcsh, '\t\t# no conversion needed\n');
    fprintf(fid_tcsh, '\t\tset DC_gain_p = `cat temp | grep -v ''^$''`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# bound VCASN to [VSS, VDD] by putting up barrier in DC gain space\n');
    fprintf(fid_tcsh, '\tif ( `echo "$VCASN > $VDD" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tset VCASN = `echo $VDD`\n');
    fprintf(fid_tcsh, '\telse if ( `echo "$VCASN < $VSS" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tset VCASN = `echo $VSS`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\t# bound VCASP to [VSS, VDD] by putting up barrier in DC gain space\n');
    fprintf(fid_tcsh, '\tif ( `echo "$VCASP > $VDD" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tset VCASP = `echo $VDD`\n');
    fprintf(fid_tcsh, '\telse if ( `echo "$VCASP < $VSS" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\tset VCASP = `echo $VSS`\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\techo "Step Number:\\t$steps\\tVCASN:\\t$VCASN\\tVCASP:\\t$prev_VCASP\\tDC Gain:\\t$DC_gain_n\\tDelta VCASN:\\t$step_size_n\\tDelta VCASP:\\t0" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\techo "Step Number:\\t$steps\\tVCASN:\\t$VCASN\\tVCASP:\\t$VCASP\\tDC Gain:\\t$DC_gain_p\\tDelta VCASN:\\t0\\tDelta VCASP:\\t$step_size_p\\n" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# test for convergence\n');
    fprintf(fid_tcsh, '\tset hypotenuse = `echo "sqrt(($step_size_n)^2 + ($step_size_p)^2)" | bc -l`\n');
    fprintf(fid_tcsh, '\techo "Hypotenuse:\\t$hypotenuse" >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\tif ( `echo "$hypotenuse < $min_step_size" | bc -l` ) then\n');
    fprintf(fid_tcsh, '\t\techo "Exiting gradient descent with VCASN = $VCASN, VCASP = $VCASP, and DC gain of $DC_gain_p."\n');
    fprintf(fid_tcsh, '\t\techo "$steps steps taken to reach convergence. Delta VCASN = $step_size_n. Delta VCASP = $step_size_p."\n');
    fprintf(fid_tcsh, '\t\techo "\\nExiting gradient descent with VCASN = $VCASN, VCASP = $VCASP, and DC gain of $DC_gain_p." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\techo "$steps steps taken to reach convergence. Delta VCASN = $step_size_n. Delta VCASP = $step_size_p." >> %s\n', logfile_name);
    fprintf(fid_tcsh, '\t\tbreak\n');
    fprintf(fid_tcsh, '\tendif\n');
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, '\t# increment step\n');
    fprintf(fid_tcsh, '\tset steps = `echo "$steps + 1" | bc`\n');
    fprintf(fid_tcsh, '\t\n');
    fprintf(fid_tcsh, 'end\n');
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, 'if ( `echo "$steps == $max_steps" | bc` ) then\n');
    fprintf(fid_tcsh, '\techo "Maximum number of steps exceeded. No optimal VCASN/VCASP found!"\n');
    fprintf(fid_tcsh, '\techo "\\nMaximum number of steps exceeded. No optimal VCASN/VCASP found!" >> %s\n', logfile_name);
    fprintf(fid_tcsh, 'endif\n');
    fprintf(fid_tcsh, '\n');
    fprintf(fid_tcsh, 'rm temp\n');
    fclose(fid_tcsh);
    
end
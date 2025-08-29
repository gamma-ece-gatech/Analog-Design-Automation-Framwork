function netlist = netlist_soft_cell_gen(soft_cell, top_level_netlist, path)
    % This function generates the spectre netlist for the topology
    % specified by the input chart.

    % The netlist is automatically placed into a subckt with the name of
    % the soft cell itself. This subckt will be automatically added to the
    % specified top-level netlist.

    % Inputs:
    %   soft_cell: SoftCellClass obj of interest
    %   top_level_netlist [str]: path of top-level netlist to place subcircuit in
    %   path [str]: netlist path

    % Outputs:
    %   netlist [str]: returns path to netlist

    if isa(soft_cell, "SineSource")
        % directly add ac source to top-level netlist
        fid_toplvl = fopen(top_level_netlist, 'at+');
        fprintf(fid_toplvl, '// ac source\n');
        if soft_cell.amplitude > 0
            mag_str = "1";
        else
            mag_str = "0";
        end

        if soft_cell.differential
            fprintf(fid_toplvl, 'p%s (%sp VSS) vsource dc=%s mag=%s phase=0 type=sine ampl=%s/2 freq=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, num2spectre(soft_cell.VOCM), mag_str, ...
                num2spectre(soft_cell.amplitude), num2spectre(soft_cell.frequency));
            fprintf(fid_toplvl, 'm%s (%sm VSS) vsource dc=%s phase=0 type=sine ampl=-%s/2 freq=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, num2spectre(soft_cell.VOCM), num2spectre(soft_cell.amplitude), num2spectre(soft_cell.frequency));
        else
            fprintf(fid_toplvl, 's%s (%s VSS) vsource dc=%s mag=%s phase=0 type=sine ampl=%s freq=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, num2spectre(soft_cell.VOCM), mag_str, ...
                num2spectre(soft_cell.amplitude), num2spectre(soft_cell.frequency));
        end
        fprintf(fid_toplvl, '\n');
        fclose(fid_toplvl);
        netlist = top_level_netlist;

        % add net to soft cell
        soft_cell.dst_blocks{1}.net = soft_cell.tf.OutputName{1};

    elseif isa(soft_cell, "PulseSource")
        % directly add ac source to top-level netlist
        fid_toplvl = fopen(top_level_netlist, 'at+');
        fprintf(fid_toplvl, '// pulse source\n');      
        if soft_cell.differential
            fprintf(fid_toplvl, 'p%s (%sp VSS) vsource type=pulse dc=%s mag=1 val0=%s val1=(%s+%s/2) period=1/(%s) width=(%s/%s) rise=%s fall=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, num2spectre(soft_cell.VOCM), num2spectre(soft_cell.VOCM), ...
                num2spectre(soft_cell.VOCM), num2spectre(soft_cell.amplitude), ...
                num2spectre(soft_cell.frequency), num2spectre(soft_cell.duty_cycle), num2spectre(soft_cell.frequency),...
                num2spectre(soft_cell.rise_fall_time), num2spectre(soft_cell.rise_fall_time));
            fprintf(fid_toplvl, 'm%s (%sm VSS) vsource type=pulse dc=%s val0=%ss val1=(%s-%s/2) period=1/(%s) width=(%s/%s) rise=%s fall=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, num2spectre(soft_cell.VOCM), num2spectre(soft_cell.VOCM), ...
                num2spectre(soft_cell.VOCM), num2spectre(soft_cell.amplitude), ...
                num2spectre(soft_cell.frequency), num2spectre(soft_cell.duty_cycle), num2spectre(soft_cell.frequency),...
                num2spectre(soft_cell.rise_fall_time), num2spectre(soft_cell.rise_fall_time));
        else
            fprintf(fid_toplvl, 's%s (%s VSS) vsource type=pulse dc=%s mag=1 val0=%s val1=(%s+%s) period=1/(%s) width=(%s/%s) rise=%s fall=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, num2spectre(soft_cell.VOCM), num2spectre(soft_cell.VOCM), ...
                num2spectre(soft_cell.amplitude), num2spectre(soft_cell.VOCM),...
                num2spectre(soft_cell.frequency), num2spectre(soft_cell.duty_cycle), num2spectre(soft_cell.frequency),...
                num2spectre(soft_cell.rise_fall_time), num2spectre(soft_cell.rise_fall_time));
        end
        fprintf(fid_toplvl, '\n');
        fclose(fid_toplvl);
        netlist = top_level_netlist;

        % add net to soft cell
        soft_cell.dst_blocks{1}.net = soft_cell.tf.OutputName{1};

    elseif isa(soft_cell, "IVSink")
        % directly add load to top-level netlist
        fid_toplvl = fopen(top_level_netlist, 'at+');
        fprintf(fid_toplvl, '// load\n');
        if soft_cell.differential
            fprintf(fid_toplvl, 'CLp (%sp VSS) capacitor c=%s\n', soft_cell.tf.InputName{1}, num2spectre(soft_cell.CL));
            fprintf(fid_toplvl, 'CLm (%sm VSS) capacitor c=%s\n', soft_cell.tf.InputName{1}, num2spectre(soft_cell.CL));
            if isfinite(soft_cell.RL)
                fprintf(fid_toplvl, 'RLp (%sp VSS) resistor r=%s c=0\n', soft_cell.tf.InputName{1}, num2spectre(soft_cell.RL));
                fprintf(fid_toplvl, 'RLm (%sm VSS) resistor r=%s c=0\n', soft_cell.tf.InputName{1}, num2spectre(soft_cell.RL));
            end
        else
            fprintf(fid_toplvl, 'CL (%s VSS) capacitor c=%s\n', soft_cell.tf.InputName{1}, num2spectre(soft_cell.CL));
            if isfinite(soft_cell.RL)
                fprintf(fid_toplvl, 'RL (%s VSS) resistor r=%s c=0\n', soft_cell.tf.InputName{1}, num2spectre(soft_cell.RL));
            end
        end
        fprintf(fid_toplvl, '\n');
        fclose(fid_toplvl);
        netlist = top_level_netlist;

        % add net name to soft cell
        soft_cell.src_blocks{1}.net = soft_cell.tf.InputName{1};

    else
        % extract information from soft cell of interest
        chart = num2spectre_chart(soft_cell.chart);
        topology = chart.topology;
        if matches(soft_cell.PDK, "3400_180nm")
            nch = "nch";
            pch = "pch";
            folded_VCASN = "2.5/5";
            folded_VCASP = "4/5";
            telescopic_VCASN = "3/5";
            telescopic_VCASP = "3.9/5";
            integ_VCASN = "2/5";
            integ_VCASP = "3/5";
        elseif matches(soft_cell.PDK, "FreePDK_45nm_VTG")
            nch = "NMOS_VTG";
            pch = "PMOS_VTG";
            folded_VCASN = "0.7/1.8";
            folded_VCASP = "1.1/1.8";
            telescopic_VCASN = "1.4/1.8";
            telescopic_VCASP = "0.9/1.8";
            integ_VCASN = "1.1/1.8";
            integ_VCASP = "0.5/1.8";
        else
            error("ERROR: Soft cell %s has an invalid PDK specification! Netlisting aborted.\n", soft_cell.unique_name);
        end
    
        % create .scs file storing netlist
        filename = soft_cell.unique_name + "_netlist.scs";
        netlist = fullfile(path, filename);
        % edit(netlist);
        fid = fopen(netlist, 'wt+');
    
        % write header
        curr_time = string(datetime("now"));
        fprintf(fid, '// Netlist generated on: %s\n', curr_time);
        fprintf(fid, '// Generated for: spectre\n');
        fprintf(fid, "// Automatically generated netlist for " + topology + ".\n");
        fprintf(fid, '\n');
    
        % write netlist based on topology
        if matches(topology, "5T OTA") % N type
            % instantiate subckt
            port_string = "(vin1p vin1m vout1p vout1m VCMFB VDD VSS)";
            fprintf(fid, 'subckt %s %s \n', soft_cell.unique_name, port_string);
    
            % add parameters
            parameters_string = "\tparameters Wn=" + chart.W_gm + " Ln=" + chart.L_gm + ...
                " Wp=" + chart.W_load + " Lp=" + chart.L_load + " ID1=" + chart.ID + "\n\n";
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t//5T OTA netlist\n');
            if soft_cell.Gm > 0 % positive gain
                fprintf(fid, '\tM0 (vout1m vin1p net1 net1) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM1 (vout1p vin1m net1 net1) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM2 (vout1m VCMFB VDD VDD) %s w=Wp l=Lp\n', pch);
                fprintf(fid, '\tM3 (vout1p VCMFB VDD VDD) %s w=Wp l=Lp\n', pch);
            else % negative gain
                fprintf(fid, '\tM0 (vout1p vin1p net1 net1) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM1 (vout1m vin1m net1 net1) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM2 (vout1p VCMFB VDD VDD) %s w=Wp l=Lp\n', pch);
                fprintf(fid, '\tM3 (vout1m VCMFB VDD VDD) %s w=Wp l=Lp\n', pch);            
            end
            fprintf(fid, '\tItail (net1 VSS) isource dc=2*ID1 type=dc\n');
            fprintf(fid, '\n');
    
        elseif matches(topology, "telescopic OTA") % N-type
            % instantiate subckt
            port_string = "(vin1p vin1m vout1p vout1m VCASN VCASP VCMFB VDD VSS)";
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
    
            % add parameters
            parameters_string = "\tparameters Wn=" + chart.W_gm + " Ln=" + chart.L_gm + ...
                " Wp=" + chart.W_load + " Lp=" + chart.L_load + " ID1=" + chart.ID + "\n\n";
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// telescopic OTA netlist\n');
            fprintf(fid, '\tM0 (net1 vin1p net2 net2) %s w=Wn l=Ln\n', nch);
            fprintf(fid, '\tM1 (net3 vin1m net2 net2) %s w=Wn l=Ln\n', nch);
            if soft_cell.Gm > 0 % positive gain
                fprintf(fid, '\tM2 (vout1m VCASN net1 net1) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM3 (vout1p VCASN net3 net3) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM4 (vout1m VCASP net4 net4) %s w=Wp l=Lp\n', pch);
                fprintf(fid, '\tM5 (vout1p VCASP net5 net5) %s w=Wp l=Lp\n', pch);
            else % negative gain
                fprintf(fid, '\tM2 (vout1p VCASN net1 net1) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM3 (vout1m VCASN net3 net3) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM4 (vout1p VCASP net4 net4) %s w=Wp l=Lp\n', pch);
                fprintf(fid, '\tM5 (vout1m VCASP net5 net5) %s w=Wp l=Lp\n', pch);
            end
            fprintf(fid, '\tM6 (net5 VCMFB VDD VDD) %s w=Wp l=Lp\n', pch);
            fprintf(fid, '\tM7 (net4 VCMFB VDD VDD) %s w=Wp l=Lp\n', pch);
            fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', telescopic_VCASN);
            fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', telescopic_VCASP);
            fprintf(fid, '\tItail (net2 VSS) isource dc=2*ID1 type=dc\n');
            fprintf(fid, '\n');
            
        elseif matches(topology, "folded cascode OTA") % N type
            % instantiate subckt
            port_string = "(vin1p vin1m vout1p vout1m VCASN VCASP VCMFB VDD VSS)";
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
    
            % add parameters
            parameters_string = "\tparameters Wn=" + chart.W_nload + " Ln=" + chart.L_nload + ...
                " Wp=" + chart.W_pload + " Lp=" + chart.L_pload + " Wg=" + chart.W_gm + ...
                " Lg=" + chart.L_gm + " ID1=" + chart.ID + " ID1_load=" + chart.ID_load + "\n\n";
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// folded cascode OTA netlist\n');
            fprintf(fid, '\tM0 (net1 vin1p net2 net2) %s w=Wg l=Lg\n', nch);
            fprintf(fid, '\tM1 (net3 vin1m net2 net2) %s w=Wg l=Lg\n', nch);
            fprintf(fid, '\tM2 (net4 net4 VSS VSS) %s w=Wn l=Ln\n', nch);
            fprintf(fid, '\tM3 (net5 net4 VSS VSS) %s w=Wn l=Ln\n', nch);
            fprintf(fid, '\tM4 (net6 net4 VSS VSS) %s w=Wn l=Ln\n', nch);
            if soft_cell.Gm > 0 % positive gain
                fprintf(fid, '\tM5 (vout1m VCASN net5 net5) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM6 (vout1p VCASN net6 net6) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM7 (vout1m VCASP net1 net1) %s w=Wp l=Lp\n', pch);
                fprintf(fid, '\tM8 (vout1p VCASP net3 net3) %s w=Wp l=Lp\n', pch);
            else % negative gain
                fprintf(fid, '\tM5 (vout1p VCASN net5 net5) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM6 (vout1m VCASN net6 net6) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM7 (vout1p VCASP net1 net1) %s w=Wp l=Lp\n', pch);
                fprintf(fid, '\tM8 (vout1m VCASP net3 net3) %s w=Wp l=Lp\n', pch);
            end
            fprintf(fid, '\tM9 (net1 VCMFB VDD VDD) %s w=Wp l=Lp\n', pch);
            fprintf(fid, '\tM10 (net3 VCMFB VDD VDD) %s w=Wp l=Lp\n', pch);
            fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', folded_VCASP);
            fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', folded_VCASN);
            fprintf(fid, '\tItail (net2 VSS) isource dc=2*ID1 type=dc\n');
            fprintf(fid, '\tIload (VDD net4) isource dc=ID1_load type=dc\n');
            fprintf(fid, '\n');
            
        elseif matches(topology, "common source active integrator") % P type
            % add parameters
            parameters_string = "\tparameters Wn=" + chart.W_load + " Ln=" + chart.L_load + ...
                " Wp=" + chart.W_gm + " Lp=" + chart.L_gm + " ID1=" + chart.ID + ...
                " Cc=" + chart.Cc + " Rz=" + chart.Rz + "\n\n";

            if soft_cell.differential
                % instantiate subckt
                port_string = "(vin1p vin1m vout1p vout1m VDD VSS)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
        
                % generate netlist
                fprintf(fid, '\t// common source active integrator netlist\n');
                if soft_cell.K > 0 % positive gain
                    fprintf(fid, '\tM0 (vout1m vin1p VDD VDD) %s w=Wp l=Lp\n', pch);
                    fprintf(fid, '\tM1 (vout1p vin1m VDD VDD) %s w=Wp l=Lp\n', pch);
                    fprintf(fid, '\tM2 (vout1m vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tM3 (vout1p vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tMbias (vbias vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tRz1 (vout1m net1) resistor r=Rz c=0\n');
                    fprintf(fid, '\tRz2 (vout1p net2) resistor r=Rz c=0\n');
                else % negative gain
                    fprintf(fid, '\tM0 (vout1p vin1p VDD VDD) %s w=Wp l=Lp\n', pch);
                    fprintf(fid, '\tM1 (vout1m vin1m VDD VDD) %s w=Wp l=Lp\n', pch);
                    fprintf(fid, '\tM2 (vout1p vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tM3 (vout1m vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tMbias (vbias vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tRz1 (vout1p net1) resistor r=Rz c=0\n');
                    fprintf(fid, '\tRz2 (vout1m net2) resistor r=Rz c=0\n');
                end
                fprintf(fid, '\tCc1 (net1 vin1p) capacitor c=Cc\n');
                fprintf(fid, '\tCc2 (net2 vin1m) capacitor c=Cc\n');
                fprintf(fid, '\tIbias (VDD vbias) isource dc=ID1 type=dc\n');
                fprintf(fid, '\n');
            else
                if soft_cell.K > 0 % positive gain
                    error('ERROR: Only fully differential active integrators can have positive gain! %s netlisting canceled.\n', soft_cell.unique_name);
                end

                % instantiate subckt
                port_string = "(vin1 vout1 VDD VSS)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
                % generate netlist
                fprintf(fid, '\t// common source active integrator netlist\n');
                fprintf(fid, '\tM0 (vout1 vin1 VDD VDD) %s w=Wp l=Lp\n', pch);
                fprintf(fid, '\tM2 (vout1 vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tMbias (vbias vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tRz (vout1 net1) resistor r=Rz c=0\n');
                fprintf(fid, '\tCc (net1 vin1) capacitor c=Cc\n');
                fprintf(fid, '\tIbias (VDD vbias) isource dc=ID1 type=dc\n');
                fprintf(fid, '\n');
            end
    
        elseif matches(topology, "cascode active integrator") % P type
            % add parameters
            parameters_string = "\tparameters Wn=" + chart.W_load + " Ln=" + chart.L_load + ...
                " Wp=" + chart.W_gm + " Lp=" + chart.L_gm + " ID1=" + chart.ID + ...
                " Cc=" + chart.Cc + " Rz=" + chart.Rz + "\n\n";

            if soft_cell.differential
                % instantiate subckt
                port_string = "(vin1p vin1m vout1p vout1m VCASN VCASP VDD VSS)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
        
                % generate netlist
                fprintf(fid, '\t// cascode active integrator netlist\n');
                fprintf(fid, '\tM0 (net1 vin1p VDD VDD) %s w=Wp l=Lp\n', pch);
                fprintf(fid, '\tM1 (net2 vin1m VDD VDD) %s w=Wp l=Lp\n', pch);
                if soft_cell.K > 0 % positive gain
                    fprintf(fid, '\tM2 (vout1m VCASP net1 net1) %s w=Wp l=Lp\n', pch);
                    fprintf(fid, '\tM3 (vout1p VCASP net2 net2) %s w=Wp l=Lp\n', pch);
                    fprintf(fid, '\tM4 (vout1m VCASN net3 net3) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tM5 (vout1p VCASN net4 net4) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tM6 (net3 vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tM7 (net4 vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tMbias (vbias vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tRz1 (vout1m net1) resistor r=Rz c=0\n');
                    fprintf(fid, '\tRz2 (vout1p net2) resistor r=Rz c=0\n');
                else % negative gain
                    fprintf(fid, '\tM2 (vout1p VCASP net1 net1) %s w=Wp l=Lp\n', pch);
                    fprintf(fid, '\tM3 (vout1m VCASP net2 net2) %s w=Wp l=Lp\n', pch);
                    fprintf(fid, '\tM4 (vout1p VCASN net3 net3) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tM5 (vout1m VCASN net4 net4) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tM6 (net3 vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tM7 (net4 vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tMbias (vbias vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                    fprintf(fid, '\tRz1 (vout1p net1) resistor r=Rz c=0\n');
                    fprintf(fid, '\tRz2 (vout1m net2) resistor r=Rz c=0\n');
                end
                fprintf(fid, '\tCc1 (net1 vin1p) capacitor c=Cc\n');
                fprintf(fid, '\tCc2 (net2 vin1m) capacitor c=Cc\n');
                fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', integ_VCASP);
                fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', integ_VCASN);
                fprintf(fid, '\tIbias (VDD vbias) isource dc=ID1 type=dc\n');
                fprintf(fid, '\n');
            else
                if soft_cell.K > 0 % positive gain
                    error('ERROR: Only fully differential active integrators can have positive gain! %s netlisting canceled.\n', soft_cell.unique_name);
                end

                % instantiate subckt
                port_string = "(vin1 vout1 VCASN VCASP VDD VSS)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
        
                % generate netlist
                fprintf(fid, '\t// cascode active integrator netlist\n');
                fprintf(fid, '\tM0 (net1 vin1 VDD VDD) %s w=Wp l=Lp\n', pch);
                fprintf(fid, '\tM2 (vout1 VCASP net1 net1) %s w=Wp l=Lp\n', pch);
                fprintf(fid, '\tM4 (vout1 VCASN net2 net2) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tM6 (net2 vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tMbias (vbias vbias VSS VSS) %s w=Wn l=Ln\n', nch);
                fprintf(fid, '\tRz (vout1 net1) resistor r=Rz c=0\n');
                fprintf(fid, '\tCc (net1 vin1) capacitor c=Cc\n');
                fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', integ_VCASP);
                fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', integ_VCASN);
                fprintf(fid, '\tIbias (VDD vbias) isource dc=ID1 type=dc\n');
                fprintf(fid, '\n');
            end
    
        elseif matches(topology, "capacitive divider")
            % add parameters
            parameters_string = "\tparameters C1=" + chart.C1 + " C2=" + chart.C2 + "\n\n";

            if soft_cell.differential 
                % instantiate subckt
                port_string = "(vin1p vin1m vout1p vout1m VSS)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
        
                % generate netlist
                fprintf(fid, '\t// capacitive divider netlist\n');
                if soft_cell.Av > 0 % positive gain
                    fprintf(fid, '\tC1p (vin1p vout1p) capacitor c=C1\n');
                    fprintf(fid, '\tC1m (vin1m vout1m) capacitor c=C1\n');
                    fprintf(fid, '\tC2p (vout1p VSS) capacitor c=C2\n');
                    fprintf(fid, '\tC2m (vout1m VSS) capacitor c=C2\n');
                else % negative gain
                    fprintf(fid, '\tC1p (vin1p vout1m) capacitor c=C1\n');
                    fprintf(fid, '\tC1m (vin1m vout1p) capacitor c=C1\n');
                    fprintf(fid, '\tC2p (vout1m VSS) capacitor c=C2\n');
                    fprintf(fid, '\tC2m (vout1p VSS) capacitor c=C2\n');
                end
                fprintf(fid, '\n');
            else
                if soft_cell.Av < 0 % negative gain
                    error('ERROR: Only fully differential passive Av cells can have negative gain! %s netlisting canceled.\n', soft_cell.unique_name);
                end

                % instantiate subckt
                port_string = "(vin1 vout1 VSS)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
        
                % generate netlist
                fprintf(fid, '\t// capacitive divider netlist\n');
                fprintf(fid, '\tC1 (vin1 vout1) capacitor c=C1\n');
                fprintf(fid, '\tC2 (vout1 VSS) capacitor c=C2\n');
                fprintf(fid, '\n');
            end

        elseif contains(topology, "resistive divider")
            % add parameters
            if isfield(chart, 'Cs')
                parameters_string = "\tparameters R1=" + chart.R1 + " R2=" + chart.R2 + " Cs=" + chart.Cs + "\n\n";
                Cs_flag = 1;
            else
                parameters_string = "\tparameters R1=" + chart.R1 + " R2=" + chart.R2 + "\n\n";
                Cs_flag = 0;
            end

            if soft_cell.differential 
                % instantiate subckt
                port_string = "(vin1p vin1m vout1p vout1m VSS)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
        
                % generate netlist
                fprintf(fid, '\t// resistive divider netlist\n');
                if soft_cell.Av > 0 % positive gain
                    fprintf(fid, '\tR1p (vin1p vout1p) resistor r=R1 c=0\n');
                    fprintf(fid, '\tR1m (vin1m vout1m) resistor r=R1 c=0\n');
                    fprintf(fid, '\tR2p (vout1p VSS) resistor r=R2 c=0\n');
                    fprintf(fid, '\tR2m (vout1m VSS) resistor r=R2 c=0\n');
                    if Cs_flag
                        fprintf(fid, '\tCsp (vin1p vout1p) capacitor c=Cs\n');
                        fprintf(fid, '\tCsm (vin1m vout1m) capacitor c=Cs\n');
                    end
                else % negative gain
                    fprintf(fid, '\tR1p (vin1p vout1m) resistor r=R1 c=0\n');
                    fprintf(fid, '\tR1m (vin1m vout1p) resistor r=R1 c=0\n');
                    fprintf(fid, '\tR2p (vout1m VSS) resistor r=R2 c=0\n');
                    fprintf(fid, '\tR2m (vout1p VSS) resistor r=R2 c=0\n');
                    if Cs_flag
                        fprintf(fid, '\tCsp (vin1p vout1m) capacitor c=Cs\n');
                        fprintf(fid, '\tCsm (vin1m vout1p) capacitor c=Cs\n');
                    end
                end
                fprintf(fid, '\n');
            else
                if soft_cell.Av < 0 % negative gain
                    error('ERROR: Only fully differential passive Av cells can have negative gain! %s netlisting canceled.\n', soft_cell.unique_name);
                end

                % instantiate subckt
                port_string = "(vin1 vout1 VSS)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
        
                % generate netlist
                fprintf(fid, '\t// resistive divider netlist\n');
                fprintf(fid, '\tR1 (vin1 vout1) resistor r=R1 c=0\n');
                fprintf(fid, '\tR2 (vout1 VSS) resistor r=R2 c=0\n');
                if Cs_flag
                    fprintf(fid, '\tCs (vin1 vout1) capacitor c=Cs\n');
                end
                fprintf(fid, '\n');
            end
    
        elseif matches(topology, "common drain buffer") % N type
            % add parameters
            parameters_string = "\tparameters Wg=" + chart.W_gm + " Lg=" + chart.L_gm + ...
                " Wload=" + chart.W_load + " Lload=" + chart.L_load + " ID1=" + chart.ID + "\n\n";
            
            if soft_cell.differential
                % instantiate subckt
                port_string = "(vin1p vin1m vout1p vout1m VDD VSS)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);

                % determine N-type or P-type
                if soft_cell.Ntype
                    top = "VDD"; bot = "VSS";
                    device = nch;
                else
                    top = "VSS"; bot = "VDD";
                    device = pch;
                end
        
                % generate netlist
                fprintf(fid, '\t// common drain buffer netlist\n');
                if soft_cell.Av > 0 % positive gain
                    fprintf(fid, '\tM0 (%s vin1p vout1p vout1p) %s w=Wg l=Lg\n', top, device);
                    fprintf(fid, '\tM1 (%s vin1m vout1m vout1m) %s w=Wg l=Lg\n', top, device);
                    fprintf(fid, '\tM2 (vout1p vbias %s %s) %s w=Wload l=Lload\n', bot, bot, device);
                    fprintf(fid, '\tM3 (vout1m vbias %s %s) %s w=Wload l=Lload\n', bot, bot, device);
                else % negative gain
                    fprintf(fid, '\tM0 (%s vin1p vout1m vout1m) %s w=Wg l=Lg\n', top, device);
                    fprintf(fid, '\tM1 (%s vin1m vout1p vout1p) %s w=Wg l=Lg\n', top, device);
                    fprintf(fid, '\tM2 (vout1m vbias %s %s) %s w=Wload l=Lload\n', bot, bot, device);
                    fprintf(fid, '\tM3 (vout1p vbias %s %s) %s w=Wload l=Lload\n', bot, bot, device);
                end
                fprintf(fid, '\tMbias (vbias vbias %s %s) %s w=Wload l=Lload\n', bot, bot, device);
                if soft_cell.Ntype
                    fprintf(fid, '\tIbias (VDD vbias) isource dc=ID1 type=dc\n');
                else
                    fprintf(fid, '\tIbias (vbias VSS) isource dc=ID1 type=dc\n');
                end
                % fprintf(fid, '\tIAC (vout1p VSS) isource mag=0 type=sine\n');
                fprintf(fid, '\n');
            else
                if soft_cell.Av < 0 % negative gain
                    error('ERROR: Only fully differential common drain buffers can have negative gain! %s netlisting canceled.\n', soft_cell.unique_name);
                end

                % instantiate subckt
                port_string = "(vin1 vout1 VDD VSS)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);

                % determine N-type or P-type
                if soft_cell.Ntype
                    top = "VDD"; bot = "VSS";
                    device = nch;
                else
                    top = "VSS"; bot = "VDD";
                    device = pch;
                end
        
                % generate netlist
                fprintf(fid, '\t// common drain buffer netlist\n');
                fprintf(fid, '\tM0 (%s vin1 vout1 vout1) %s w=Wg l=Lg\n', top, device);
                fprintf(fid, '\tM2 (vout1 vbias %s %s) %s w=Wload l=Lload\n', bot, bot, device);
                fprintf(fid, '\tMbias (vbias vbias %s %s) %s w=Wload l=Lload\n', bot, bot, device);
                if soft_cell.Ntype
                    fprintf(fid, '\tIbias (VDD vbias) isource dc=ID1 type=dc\n');
                else
                    fprintf(fid, '\tIbias (vbias VSS) isource dc=ID1 type=dc\n');
                end
                fprintf(fid, '\n');
            end
    
        elseif contains(topology, "with CD buffer") % N type
            if isa(soft_cell, 'AvClass')
                if ~differential
                    error('ERROR: SISO cell Av with two stages must be differential! %s netlisting canceled.\n', soft_cell.unique_name);
                end
    
                % initialize parameters string
                parameters_string2 = "\t\tWg2=" + chart.buffer_W_gm + " Lg2=" + chart.buffer_L_gm + ...
                    " Wload2=" + chart.buffer_W_load + " Lload2=" + chart.buffer_L_load + " ID2=" + chart.ID2 + ...
                    " Cs=" + chart.Cs + "\n\n";
                    
                if contains(topology, "5T OTA") % N type
                    % instantiate subckt
                    port_string = "(vin1p vin1m vsp vsm vout1p vout1m VCMFB VDD VSS)";
                    fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                    
                    % add parameters
                    parameters_string1 = "\tparameters Wn1=" + chart.W_gm + " Ln1=" + chart.L_gm + ...
                        " W1p=" + chart.W_load + " L1p=" + chart.L_load + " ID1=" + chart.ID + "\\ \n";
                    fprintf(fid, parameters_string1);
                    fprintf(fid, parameters_string2);
            
                    % generate netlist
                    fprintf(fid, '\t//first stage netlist (5T OTA)\n');
                    fprintf(fid, '\tM0 (vsm vin1p net1 net1) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM1 (vsp vin1m net1 net1) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM2 (vsm VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM3 (vsp VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tItail1 (net1 VSS) isource dc=2*ID1 type=dc\n');
                    % fprintf(fid, '\tIACs (vsp VSS) isource mag=0 type=sine\n');
                    fprintf(fid, '\n');
            
                elseif contains(topology, "telescopic OTA") % N-type
                    % instantiate subckt
                    port_string = "(vin1p vin1m vsp vsm vout1p vout1m VCASN VCASP VCMFB VDD VSS)";
                    fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                        
                    % add parameters
                    parameters_string1 = "\tparameters Wn1=" + chart.W_gm + " Ln1=" + chart.L_gm + ...
                        " W1p=" + chart.W_load + " L1p=" + chart.L_load + " ID1=" + chart.ID + "\\ \n";
                    fprintf(fid, parameters_string1);
                    fprintf(fid, parameters_string2);
            
                    % generate netlist
                    fprintf(fid, '\t// first stage netlist (telescopic OTA)\n');
                    fprintf(fid, '\tM0 (net1 vin1p net2 net2) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM1 (net3 vin1m net2 net2) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM2 (vsm VCASN net1 net1) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM3 (vsp VCASN net3 net3) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM4 (vsm VCASP net4 net4) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM5 (vsp VCASP net5 net5) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM6 (net5 VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM7 (net4 VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', telescopic_VCASN);
                    fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', telescopic_VCASP);
                    fprintf(fid, '\tItail1 (net2 VSS) isource dc=2*ID1 type=dc\n');
                    % fprintf(fid, '\tIAC1 (vsp VSS) isource mag=0 type=sine\n');
                    fprintf(fid, '\n');
            
                elseif contains(topology, "folded cascode OTA")
                    % instantiate subckt
                    port_string = "(vin1p vin1m vsp vsm vout1p vout1m VCASN VCASP VCMFB VDD VSS)";
                    fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                    
                    % add parameters
                    parameters_string1 = "\tparameters Wn1=" + chart.W_nload + " Ln1=" + chart.L_nload + ...
                        " W1p=" + chart.W_pload + " L1p=" + chart.L_pload + " Wg1=" + chart.W_gm + ...
                        " Lg1=" + chart.L_gm + " ID1=" + chart.ID + " ID1_load=" + chart.ID_load + "\\ \n";
                    fprintf(fid, parameters_string1);
                    fprintf(fid, parameters_string2);
            
                    % generate netlist
                    fprintf(fid, '\t// first stage netlist (folded cascode OTA)\n');
                    fprintf(fid, '\tM0 (net1 vin1p net2 net2) %s w=Wg1 l=Lg1\n', nch);
                    fprintf(fid, '\tM1 (net3 vin1m net2 net2) %s w=Wg1 l=Lg1\n', nch);
                    fprintf(fid, '\tM2 (net4 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM3 (net5 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM4 (net6 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM5 (vsm VCASN net5 net5) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM6 (vsp VCASN net6 net6) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM7 (vsm VCASP net1 net1) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM8 (vsp VCASP net3 net3) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM9 (net1 VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM10 (net3 VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', folded_VCASP);
                    fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', folded_VCASN);
                    fprintf(fid, '\tItail1 (net2 VSS) isource dc=2*ID1 type=dc\n');
                    fprintf(fid, '\tIload (VDD net4) isource dc=ID1_load type=dc\n');
                    % fprintf(fid, '\tIAC1 (vsp VSS) isource mag=0 type=sine\n');
                    fprintf(fid, '\n');
                end

                % build buffer stage
                % determine N-type or P-type buffer
                if soft_cell.Ntype
                    top = "VDD"; bot = "VSS";
                    device = nch;
                else
                    top = "VSS"; bot = "VDD";
                    device = pch;
                end
                
                fprintf(fid, '\t// second stage netlist (voltage buffer)\n');
                fprintf(fid, '\tCs1 (vsp %s) capacitor c=Cs\n', top);
                fprintf(fid, '\tCs2 (vsm %s) capacitor c=Cs\n', top);
                if soft_cell.Av > 0 % positive gain
                    fprintf(fid, '\tB0 (%s vsp vout1p vout1p) %s w=Wg2 l=Lg2\n', top, device);
                    fprintf(fid, '\tB1 (%s vsm vout1m vout1m) %s w=Wg2 l=Lg2\n', top, device);
                else % negative gain
                    fprintf(fid, '\tB0 (%s vsm vout1p vout1p) %s w=Wg2 l=Lg2\n', top, device);
                    fprintf(fid, '\tB1 (%s vsp vout1m vout1m) %s w=Wg2 l=Lg2\n', top, device);
                end
                fprintf(fid, '\tB2 (vout1p vbias %s %s) %s w=Wload2 l=Lload2\n', bot, bot, device);
                fprintf(fid, '\tB3 (vout1m vbias %s %s) %s w=Wload2 l=Lload2\n', bot, bot, device);
                fprintf(fid, '\tBbias (vbias vbias %s %s) %s w=Wload2 l=Lload2\n', bot, bot, device);
                if soft_cell.Ntype
                    fprintf(fid, '\tIbias (VDD vbias) isource dc=ID2 type=dc\n');
                else
                    fprintf(fid, '\tIbias (vbias VSS) isource dc=ID2 type=dc\n');
                end
                fprintf(fid, '\n');

            elseif isa(soft_cell, 'MvClass')
                % initialize parameters string
                parameters_string2 = "\t\tWg2=" + chart.buffer_W_gm + " Lg2=" + chart.buffer_L_gm + ...
                    " Wload2=" + chart.buffer_W_load + " Lload2=" + chart.buffer_L_load + " ID2=" + chart.ID2 + ...
                    "\n\n";
                    
                if contains(topology, "5T OTA") % N type
                    % instantiate subckt
                    port_string = "(vin1 vin2 vs vout1 VDD VSS)";
                    fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
        
                    % add parameters
                    parameters_string1 = "\tparameters Wn1=" + chart.W_gm + " Ln1=" + chart.L_gm + ...
                        " W1p=" + chart.W_load + " L1p=" + chart.L_load + " ID1=" + chart.ID + "\\ \n";
                    fprintf(fid, parameters_string1);
                    fprintf(fid, parameters_string2);
            
                    % generate netlist
                    fprintf(fid, '\t//differential-to-single-ended 5T OTA\n');
                    fprintf(fid, '\tM0 (vmirror vin1 net1 net1) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM1 (vs vin2 net1 net1) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM2 (vmirror vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM3 (vs vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tItail1 (net1 VSS) isource dc=2*ID1 type=dc\n');
                    fprintf(fid, '\n');
            
                elseif contains(topology, "telescopic OTA") % N-type
                    % instantiate subckt
                    port_string = "(vin1 vin2 vs vout1 VCASN VCASP VDD VSS)";
                    fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                    
                    % add parameters
                    parameters_string1 = "\tparameters Wn1=" + chart.W_gm + " Ln1=" + chart.L_gm + ...
                        " W1p=" + chart.W_load + " L1p=" + chart.L_load + " ID1=" + chart.ID + "\\ \n";
                    fprintf(fid, parameters_string1);
                    fprintf(fid, parameters_string2);
            
                    % generate netlist
                    fprintf(fid, '\t// differential-to-single-ended telescopic OTA\n');
                    fprintf(fid, '\tM0 (net1 vin1 net2 net2) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM1 (net3 vin2 net2 net2) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM2 (vmirror VCASN net1 net1) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM3 (vs VCASN net3 net3) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM4 (vmirror VCASP net4 net4) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM5 (vs VCASP net5 net5) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM6 (net5 vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM7 (net4 vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', telescopic_VCASN);
                    fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', telescopic_VCASP);
                    fprintf(fid, '\tItail1 (net2 VSS) isource dc=2*ID1 type=dc\n');
                    fprintf(fid, '\n');
            
                elseif contains(topology, "folded cascode OTA")
                    % instantiate subckt
                    port_string = "(vin1 vin2 vs vout1 VCASN VCASP VDD VSS)";
                    fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                    
                    % add parameters
                    parameters_string1 = "\tparameters Wn1=" + chart.W_nload + " Ln1=" + chart.L_nload + ...
                        " W1p=" + chart.W_pload + " L1p=" + chart.L_pload + " Wg1=" + chart.W_gm + ...
                        " Lg1=" + chart.L_gm + " ID1=" + chart.ID + " ID1_load=" + chart.ID_load + "\\ \n";
                    fprintf(fid, parameters_string1);
                    fprintf(fid, parameters_string2);
            
                    % generate netlist
                    fprintf(fid, '\t// differential-to-single-ended telescopic folded cascode OTA\n');
                    fprintf(fid, '\tM0 (net1 vin1 net2 net2) %s w=Wg1 l=Lg1\n', nch);
                    fprintf(fid, '\tM1 (net3 vin2 net2 net2) %s w=Wg1 l=Lg1\n', nch);
                    fprintf(fid, '\tM2 (net4 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM3 (net5 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM4 (net6 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM5 (vmirror VCASN net5 net5) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM6 (vs VCASN net6 net6) %s w=Wn1 l=Ln1\n', nch);
                    fprintf(fid, '\tM7 (vmirror VCASP net1 net1) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM8 (vs VCASP net3 net3) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM9 (net1 vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tM10 (net3 vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                    fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', folded_VCASP);
                    fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', folded_VCASN);
                    fprintf(fid, '\tItail1 (net2 VSS) isource dc=2*ID1 type=dc\n');
                    fprintf(fid, '\tIload (VDD net4) isource dc=ID1_load type=dc\n');
                    fprintf(fid, '\n');
                end
        
                fprintf(fid, '\t// second stage netlist (voltage buffer)\n');
                fprintf(fid, '\tB0 (VSS vs vout1 vout1) %s w=Wg2 l=Lg2\n', pch);
                fprintf(fid, '\tB2 (vout1 vbias VDD VDD) %s w=Wload2 l=Lload2\n', pch);
                fprintf(fid, '\tBbias (vbias vbias VDD VDD) %s w=Wload2 l=Lload2\n', pch);
                fprintf(fid, '\tIbias (vbias VSS) isource dc=ID2 type=dc\n');
                fprintf(fid, '\n');

            elseif isa(soft_cell, 'integVVClass') || isa(soft_cell, 'diffVVClass')
                % initialize parameters string & port string
                parameters_string2 = "\t\tWg2=" + chart.buffer_W_gm + " Lg2=" + chart.buffer_L_gm + ...
                    " Wload2=" + chart.buffer_W_load + " Lload2=" + chart.buffer_L_load + " ID2=" + chart.ID2 + ...
                    " Cs=" + chart.Cs + " R=" + chart.R + " C=" + chart.C + " \n\n";
                
                if soft_cell.differential
                    % define port string
                    port_string = "(vin1p vin1m vxp vxm vsp vsm vout1p vout1m VCMFB VDD VSS)";
                    
                    if contains(topology, "5T OTA") % N type
                        % instantiate subckt
                        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            
                        % add parameters
                        parameters_string1 = "\tparameters Wn1=" + chart.W_gm + " Ln1=" + chart.L_gm + ...
                            " W1p=" + chart.W_load + " L1p=" + chart.L_load + " ID1=" + chart.ID + "\\ \n";
                        fprintf(fid, parameters_string1);
                        fprintf(fid, parameters_string2);
                
                        % generate netlist
                        fprintf(fid, '\t//differential-to-single-ended 5T OTA\n');
                        fprintf(fid, '\tM0 (vsm vxp net1 net1) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM1 (vsp vxm net1 net1) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM2 (vsm VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM3 (vsp VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tItail1 (net1 VSS) isource dc=2*ID1 type=dc\n');
                        fprintf(fid, '\n');
                
                    elseif contains(topology, "telescopic OTA") % N-type
                        % instantiate subckt
                        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                        
                        % add parameters
                        parameters_string1 = "\tparameters Wn1=" + chart.W_gm + " Ln1=" + chart.L_gm + ...
                            " W1p=" + chart.W_load + " L1p=" + chart.L_load + " ID1=" + chart.ID + "\\ \n";
                        fprintf(fid, parameters_string1);
                        fprintf(fid, parameters_string2);
                
                        % generate netlist
                        fprintf(fid, '\t// differential-to-single-ended telescopic OTA\n');
                        fprintf(fid, '\tM0 (net1 vxp net2 net2) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM1 (net3 vxm net2 net2) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM2 (vsm VCASN net1 net1) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM3 (vsp VCASN net3 net3) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM4 (vsm VCASP net4 net4) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM5 (vsp VCASP net5 net5) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM6 (net5 VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM7 (net4 VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', telescopic_VCASN);
                        fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', telescopic_VCASP);
                        fprintf(fid, '\tItail1 (net2 VSS) isource dc=2*ID1 type=dc\n');
                        fprintf(fid, '\n');
                
                    elseif contains(topology, "folded cascode OTA")
                        % instantiate subckt
                        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                        
                        % add parameters
                        parameters_string1 = "\tparameters Wn1=" + chart.W_nload + " Ln1=" + chart.L_nload + ...
                            " W1p=" + chart.W_pload + " L1p=" + chart.L_pload + " Wg1=" + chart.W_gm + ...
                            " Lg1=" + chart.L_gm + " ID1=" + chart.ID + " ID1_load=" + chart.ID_load + "\\ \n";
                        fprintf(fid, parameters_string1);
                        fprintf(fid, parameters_string2);
                
                        % generate netlist
                        fprintf(fid, '\t// differential-to-single-ended telescopic folded cascode OTA\n');
                        fprintf(fid, '\tM0 (net1 vxp net2 net2) %s w=Wg1 l=Lg1\n', nch);
                        fprintf(fid, '\tM1 (net3 vxm net2 net2) %s w=Wg1 l=Lg1\n', nch);
                        fprintf(fid, '\tM2 (net4 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM3 (net5 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM4 (net6 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM5 (vsm VCASN net5 net5) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM6 (vsp VCASN net6 net6) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM7 (vsm VCASP net1 net1) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM8 (vsp VCASP net3 net3) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM9 (net1 VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM10 (net3 VCMFB VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', folded_VCASP);
                        fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', folded_VCASN);
                        fprintf(fid, '\tItail1 (net2 VSS) isource dc=2*ID1 type=dc\n');
                        fprintf(fid, '\tIload (VDD net4) isource dc=ID1_load type=dc\n');
                        fprintf(fid, '\n');
                    end
            
                    fprintf(fid, '\t// second stage netlist (voltage buffer)\n');
                    fprintf(fid, '\tCs1 (vsp VSS) capacitor c=Cs\n');
                    fprintf(fid, '\tCs2 (vsm VSS) capacitor c=Cs\n');
                    if soft_cell.K < 0
                        fprintf(fid, '\tB0 (VDD vsm vout1p vout1p) %s w=Wg2 l=Lg2\n', nch);
                        fprintf(fid, '\tB1 (VDD vsp vout1m vout1m) %s w=Wg2 l=Lg2\n', nch);
                    else
                        fprintf(fid, '\tB0 (VDD vsm vout1m vout1m) %s w=Wg2 l=Lg2\n', nch);
                        fprintf(fid, '\tB1 (VDD vsp vout1p vout1p) %s w=Wg2 l=Lg2\n', nch);
                    end
                    fprintf(fid, '\tB2 (vout1p vbias VSS VSS) %s w=Wload2 l=Lload2\n', nch);
                    fprintf(fid, '\tB3 (vout1m vbias VSS VSS) %s w=Wload2 l=Lload2\n', nch);
                    fprintf(fid, '\tBbias (vbias vbias VSS VSS) %s w=Wload2 l=Lload2\n', nch);
                    fprintf(fid, '\tIbias (VDD vbias) isource dc=ID2 type=dc\n');
                    fprintf(fid, '\n');
    
                    % add RC network to form FB loop
                    if isa(soft_cell, 'integVVClass')
                        fprintf(fid, '\t// RC network to form inverting integrator loop\n');
                        fprintf(fid, '\tR1 (vin1p vxp) resistor r=R c=0\n');
                        fprintf(fid, '\tR2 (vin1m vxm) resistor r=R c=0\n');
                        if soft_cell.K > 0
                            fprintf(fid, '\tC1 (vout1m vxp) capacitor c=C\n');
                            fprintf(fid, '\tC2 (vout1p vxm) capacitor c=C\n');
                        else
                            fprintf(fid, '\tC1 (vout1p vxp) capacitor c=C\n');
                            fprintf(fid, '\tC2 (vout1m vxm) capacitor c=C\n');
                        end
                        fprintf(fid, '\n');
                    else
                        fprintf(fid, '\t// RC network to form inverting differentiator loop\n');
                        if soft_cell.K > 0
                            fprintf(fid, '\tR1 (vout1m vxp) resistor r=R c=0\n');
                            fprintf(fid, '\tR2 (vout1p vxm) resistor r=R c=0\n');
                        else
                            fprintf(fid, '\tR1 (vout1p vxp) resistor r=R c=0\n');
                            fprintf(fid, '\tR2 (vout1m vxm) resistor r=R c=0\n');
                        end
                        fprintf(fid, '\tC1 (vin1p vxp) capacitor c=C\n');
                        fprintf(fid, '\tC2 (vin1m vxm) capacitor c=C\n');
                        fprintf(fid, '\n');
                    end
                else
                    % define port string
                    port_string = "(vin1 vxp vxm vs vout1 VDD VSS)";
                    
                    if contains(topology, "5T OTA") % N type
                        % instantiate subckt
                        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            
                        % add parameters
                        parameters_string1 = "\tparameters Wn1=" + chart.W_gm + " Ln1=" + chart.L_gm + ...
                            " W1p=" + chart.W_load + " L1p=" + chart.L_load + " ID1=" + chart.ID + "\\ \n";
                        fprintf(fid, parameters_string1);
                        fprintf(fid, parameters_string2);
                
                        % generate netlist
                        fprintf(fid, '\t//differential-to-single-ended 5T OTA\n');
                        fprintf(fid, '\tM0 (vmirror vxp net1 net1) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM1 (vs vxm net1 net1) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM2 (vmirror vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM3 (vs vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tItail1 (net1 VSS) isource dc=2*ID1 type=dc\n');
                        fprintf(fid, '\n');
                
                    elseif contains(topology, "telescopic OTA") % N-type
                        % instantiate subckt
                        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                        
                        % add parameters
                        parameters_string1 = "\tparameters Wn1=" + chart.W_gm + " Ln1=" + chart.L_gm + ...
                            " W1p=" + chart.W_load + " L1p=" + chart.L_load + " ID1=" + chart.ID + "\\ \n";
                        fprintf(fid, parameters_string1);
                        fprintf(fid, parameters_string2);
                
                        % generate netlist
                        fprintf(fid, '\t// differential-to-single-ended telescopic OTA\n');
                        fprintf(fid, '\tM0 (net1 vxp net2 net2) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM1 (net3 vxm net2 net2) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM2 (vmirror VCASN net1 net1) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM3 (vs VCASN net3 net3) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM4 (vmirror VCASP net4 net4) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM5 (vs VCASP net5 net5) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM6 (net5 vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM7 (net4 vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', telescopic_VCASN);
                        fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', telescopic_VCASP);
                        fprintf(fid, '\tItail1 (net2 VSS) isource dc=2*ID1 type=dc\n');
                        fprintf(fid, '\n');
                
                    elseif contains(topology, "folded cascode OTA")
                        % instantiate subckt
                        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                        
                        % add parameters
                        parameters_string1 = "\tparameters Wn1=" + chart.W_nload + " Ln1=" + chart.L_nload + ...
                            " W1p=" + chart.W_pload + " L1p=" + chart.L_pload + " Wg1=" + chart.W_gm + ...
                            " Lg1=" + chart.L_gm + " ID1=" + chart.ID + " ID1_load=" + chart.ID_load + "\\ \n";
                        fprintf(fid, parameters_string1);
                        fprintf(fid, parameters_string2);
                
                        % generate netlist
                        fprintf(fid, '\t// differential-to-single-ended telescopic folded cascode OTA\n');
                        fprintf(fid, '\tM0 (net1 vxp net2 net2) %s w=Wg1 l=Lg1\n', nch);
                        fprintf(fid, '\tM1 (net3 vxm net2 net2) %s w=Wg1 l=Lg1\n', nch);
                        fprintf(fid, '\tM2 (net4 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM3 (net5 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM4 (net6 net4 VSS VSS) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM5 (vmirror VCASN net5 net5) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM6 (vs VCASN net6 net6) %s w=Wn1 l=Ln1\n', nch);
                        fprintf(fid, '\tM7 (vmirror VCASP net1 net1) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM8 (vs VCASP net3 net3) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM9 (net1 vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tM10 (net3 vmirror VDD VDD) %s w=W1p l=L1p\n', pch);
                        fprintf(fid, '\tVcasp (VCASP VSS) vsource dc=(%s)*VDD type=dc\n', folded_VCASP);
                        fprintf(fid, '\tVcasn (VCASN VSS) vsource dc=(%s)*VDD type=dc\n', folded_VCASN);
                        fprintf(fid, '\tItail1 (net2 VSS) isource dc=2*ID1 type=dc\n');
                        fprintf(fid, '\tIload (VDD net4) isource dc=ID1_load type=dc\n');
                        fprintf(fid, '\n');
                    end
            
                    fprintf(fid, '\t// second stage netlist (voltage buffer)\n');
                    fprintf(fid, '\tCs1 (vs VSS) capacitor c=Cs\n');
                    fprintf(fid, '\tB0 (VDD vs vout1 vout1) %s w=Wg2 l=Lg2\n', nch);
                    fprintf(fid, '\tB2 (vout1 vbias VSS VSS) %s w=Wload2 l=Lload2\n', nch);
                    fprintf(fid, '\tBbias (vbias vbias VSS VSS) %s w=Wload2 l=Lload2\n', nch);
                    fprintf(fid, '\tIbias (VDD vbias) isource dc=ID2 type=dc\n');
                    fprintf(fid, '\n');
    
                    % add RC network to form FB loop
                    if isa(soft_cell, 'integVVClass')
                        if soft_cell.K < 0 % inverting configuration
                            fprintf(fid, '\t// RC network to form inverting integrator loop\n');
                            fprintf(fid, '\tR (vin1 vxm) resistor r=R c=0\n');
                            fprintf(fid, '\tC (vout1 vxm) capacitor c=C\n');
                            fprintf(fid, '\tVCM (vp VSS) vsource dc=(VDD/2) type=dc\n');
                            fprintf(fid, '\n');
                        else % non-inverting configuration
                            fprintf(fid, '\t// RC network to form non-inverting integrator loop\n');
                            fprintf(fid, '\tRa (vin1 vxp) resistor r=R c=0\n');
                            fprintf(fid, '\tCa (vxp VSS) capacitor c=C\n');
                            fprintf(fid, '\tRb (vxm vcm) resistor r=R c=0\n');
                            fprintf(fid, '\tCb (vout1 vxm) capacitor c=C\n');
                            fprintf(fid, '\tVCM (vcm VSS) vsource dc=(VDD/2) type=dc\n');
                            fprintf(fid, '\n');
                        end
                    else
                        if soft_cell.K < 0 % inverting configuration
                            fprintf(fid, '\t// RC network to form inverting differentiator loop\n');
                            fprintf(fid, '\tR (vout1 vxm) resistor r=R c=0\n');
                            fprintf(fid, '\tC (vin1 vxm) capacitor c=C\n');
                            fprintf(fid, '\tVCM (vxp VSS) vsource dc=(VDD/2) type=dc\n');
                            fprintf(fid, '\n');
                        else % non-inverting configuration
                            fprintf(fid, '\t// RC network to form non-inverting differentiator loop\n');
                            fprintf(fid, '\tRa (vxp vcm) resistor r=R c=0\n');
                            fprintf(fid, '\tCa (vin1 vxp) capacitor c=C\n');
                            fprintf(fid, '\tRb (vout1 vxm) resistor r=R c=0\n');
                            fprintf(fid, '\tCb (vxm VSS) capacitor c=C\n');
                            fprintf(fid, '\tVCM (vcm VSS) vsource dc=(VDD/2) type=dc\n');
                            fprintf(fid, '\n');
                        end
                    end
                end
            end
        
        elseif matches(topology, "capacitive adder")
            % add parameters
            parameters_string = "\tparameters C1=" + chart.C1 + " C2=" + chart.C2 + "\n\n";
            
            if soft_cell.differential
                % instantiate subckt
                port_string = sprintf("(vin1p vin1m vin2p vin2m vout1p vout1m)");
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
        
                % generate netlist
                fprintf(fid, '\t// capacitive adder netlist\n');
                fprintf(fid, '\tC1p (vin1p vout1p) capacitor c=C1\n');
                fprintf(fid, '\tC1m (vin1m vout1m) capacitor c=C1\n');
                if soft_cell.Av(2) > 0
                    fprintf(fid, '\tC2p (vin2p vout1p) capacitor c=C2\n');
                    fprintf(fid, '\tC2m (vin2m vout1m) capacitor c=C2\n');
                else
                    fprintf(fid, '\tC2p (vin2p vout1m) capacitor c=C2\n');
                    fprintf(fid, '\tC2m (vin2m vout1p) capacitor c=C2\n');
                end
                fprintf(fid, '\n');
            else
                if soft_cell.Av(2) < 0 % negative gain
                    error('ERROR: Only fully differential summation cells can perform subtraction! %s netlisting canceled.\n', soft_cell.unique_name);
                end

                % instantiate subckt
                port_string = sprintf("(vin1 vin2 vout1)");
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
        
                % generate netlist
                fprintf(fid, '\t// capacitive adder netlist\n');
                fprintf(fid, '\tC1 (vin1 vout1) capacitor c=C1\n');
                fprintf(fid, '\tC2 (vin2 vout1) capacitor c=C2\n');
                fprintf(fid, '\n');
            end
            
        elseif matches(topology, "resistive adder")
            % add parameters
            parameters_string = "\tparameters R1=" + chart.R1 + " R2=" + chart.R2 + "\n\n";

            if soft_cell.differential
                % instantiate subckt
                port_string = sprintf("(vin1p vin1m vin2p vin2m vout1p vout1m)");
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
        
                % generate netlist
                fprintf(fid, '\t// resisitive adder netlist\n');
                fprintf(fid, '\tR1p (vin1p vout1p) resistor r=R1 c=0\n');
                fprintf(fid, '\tR1m (vin1m vout1m) resistor r=R1 c=0\n');
                if soft_cell.Ai(2) > 0
                    fprintf(fid, '\tR2p (vin2p vout1p) resistor r=R2 c=0\n');
                    fprintf(fid, '\tR2m (vin2m vout1m) resistor r=R2 c=0\n');
                else
                    fprintf(fid, '\tR2p (vin2p vout1m) resistor r=R2 c=0\n');
                    fprintf(fid, '\tR2m (vin2m vout1p) resistor r=R2 c=0\n');
                end
                fprintf(fid, '\n');
            else
                if soft_cell.Ai(2) < 0 % negative gain
                    error('ERROR: Only fully differential summation cells can perform subtraction! %s netlisting canceled.\n', soft_cell.unique_name);
                end

                % instantiate subckt
                port_string = sprintf("(vin1 vin2 vout1)");
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string);
        
                % generate netlist
                fprintf(fid, '\t// resisitive adder netlist\n');
                fprintf(fid, '\tR1 (vin1 vout1) resistor r=R1 c=0\n');
                fprintf(fid, '\tR2 (vin2 vout1) resistor r=R2 c=0\n');
                fprintf(fid, '\n');
            end
    
        elseif contains(topology, "RC adder")
            % add parameters
            parameters_string = "\tparameters";
    
            in_count = length(soft_cell.Av);
            if soft_cell.R(1) ~= Inf
                parameters_string = parameters_string + " R1=" + num2spectre(soft_cell.R(1));
            end
            if soft_cell.C(1) ~= 0
                parameters_string = parameters_string + " C1=" + num2spectre(soft_cell.C(1));
            end
            if soft_cell.R(2) ~= Inf
                parameters_string = parameters_string + " R2=" + num2spectre(soft_cell.R(2));
            end
            if soft_cell.C(2) ~= 0
                parameters_string = parameters_string + " C2=" + num2spectre(soft_cell.C(2));
            end
            if in_count == 3
                if soft_cell.R(3) ~= Inf
                    parameters_string = parameters_string + " R3=" + num2spectre(soft_cell.R(3));
                end
                if soft_cell.C(3) ~= 0
                    parameters_string = parameters_string + " C3=" + num2spectre(soft_cell.C(3));
                end
            end
            CLflag = 0; RLflag = 0;
            if contains(topology, "loaded")
                if soft_cell.RL ~= Inf
                    parameters_string = parameters_string + " RL=" + num2spectre(soft_cell.RL);
                    RLflag = 1;
                end
                if soft_cell.CL ~= 0
                    parameters_string = parameters_string + " CL=" + num2spectre(soft_cell.CL);
                    CLflag = 1;
                end
            end

            if soft_cell.differential
                % instantiate subckt
                port_string = "(";
                for i = 1:1:in_count
                    new_chunk = sprintf("vin%dp vin%dm ", i, i);
                    port_string = port_string + new_chunk;
                end
                port_string = port_string + "vout1p vout1m)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string + "\n\n");
                
                % generate netlist
                fprintf(fid, '\t//%d input RC adder netlist\n', in_count);
        
                if soft_cell.R(1) ~= Inf
                    fprintf(fid, '\tR1p (vin1p vout1p) resistor r=R1 c=0\n');
                    fprintf(fid, '\tR1m (vin1m vout1m) resistor r=R1 c=0\n');
                end
                if soft_cell.C(1) ~= 0
                    fprintf(fid, '\tC1p (vin1p vout1p) capacitor c=C1\n');
                    fprintf(fid, '\tC1m (vin1m vout1m) capacitor c=C1\n');
                end
                if soft_cell.R(2) ~= Inf
                    if soft_cell.Av(2) > 0
                        fprintf(fid, '\tR2p (vin2p vout1p) resistor r=R2 c=0\n');
                        fprintf(fid, '\tR2m (vin2m vout1m) resistor r=R2 c=0\n');
                    else
                        fprintf(fid, '\tR2p (vin2p vout1m) resistor r=R2 c=0\n');
                        fprintf(fid, '\tR2m (vin2m vout1p) resistor r=R2 c=0\n');
                    end
                end
                if soft_cell.C(2) ~= 0
                    if soft_cell.Av(2) > 0
                        fprintf(fid, '\tC2p (vin2p vout1p) capacitor c=C2\n');
                        fprintf(fid, '\tC2m (vin2m vout1m) capacitor c=C2\n');
                    else
                        fprintf(fid, '\tC2p (vin2p vout1m) capacitor c=C2\n');
                        fprintf(fid, '\tC2m (vin2m vout1p) capacitor c=C2\n');
                    end
                end
                if in_count == 3
                    if soft_cell.R(3) ~= Inf
                        if soft_cell.Av(3) > 0
                            fprintf(fid, '\tR3p (vin3p vout1p) resistor r=R3 c=0\n');
                            fprintf(fid, '\tR3m (vin3m vout1m) resistor r=R3 c=0\n');
                        else
                            fprintf(fid, '\tR3p (vin3p vout1m) resistor r=R3 c=0\n');
                            fprintf(fid, '\tR3m (vin3m vout1p) resistor r=R3 c=0\n');
                        end
                    end
                    if soft_cell.C(3) ~= 0
                        if soft_cell.Av(3) > 0
                            fprintf(fid, '\tC3p (vin3p vout1p) capacitor c=C3\n');
                            fprintf(fid, '\tC3m (vin3m vout1m) capacitor c=C3\n');
                        else
                            fprintf(fid, '\tC3p (vin3p vout1m) capacitor c=C3\n');
                            fprintf(fid, '\tC3m (vin3m vout1p) capacitor c=C3\n');
                        end
                    end
                end           
    
                % add load
                if CLflag
                    fprintf(fid, '\tCL (vout1p vout1m) capacitor c=CL/2\n');
                end
                if RLflag
                    fprintf(fid, '\tRL (vout1p vout1m) resistor r=2*RL c=0\n');
                end
                fprintf(fid, '\n');
            else
                if ((soft_cell.Av(2) < 0)) % negative gain
                    error('ERROR: Only fully differential summation cells can perform subtraction! %s netlisting canceled.\n', soft_cell.unique_name);
                end

                % instantiate subckt
                port_string = "(";
                for i = 1:1:in_count
                    new_chunk = sprintf("vin%d ", i);
                    port_string = port_string + new_chunk;
                end
                port_string = port_string + "vout1 VSS)";
                fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
                fprintf(fid, parameters_string + "\n\n");
                
                % generate netlist
                fprintf(fid, '\t//%d input RC adder netlist\n', in_count);
        
                if soft_cell.R(1) ~= Inf
                    fprintf(fid, '\tR1 (vin1 vout1) resistor r=R1 c=0\n');
                end
                if soft_cell.C(1) ~= 0
                    fprintf(fid, '\tC1 (vin1 vout1) capacitor c=C1\n');
                end
                if soft_cell.R(2) ~= Inf
                    fprintf(fid, '\tR2 (vin2 vout1) resistor r=R2 c=0\n');
                end
                if soft_cell.C(2) ~= 0
                    fprintf(fid, '\tC2 (vin2 vout1) capacitor c=C2\n');
                end
                if in_count == 3
                    if soft_cell.R(3) ~= Inf
                        fprintf(fid, '\tR3 (vin3 vout1) resistor r=R3 c=0\n');
                    end
                    if soft_cell.C(3) ~= 0
                        fprintf(fid, '\tC3 (vin3 vout1) capacitor c=C3\n');
                    end
                end           
    
                % add load
                if CLflag
                    fprintf(fid, '\tCL (vout1 VSS) capacitor c=CL\n');
                end
                if RLflag
                    fprintf(fid, '\tRL (vout1 VSS) resistor r=RL c=0\n');
                end
                fprintf(fid, '\n');
            end

        elseif matches(topology, "output capacitor")
            % add parameters
            parameters_string = "\tparameters Co=" + chart.Co + " Resr=" + chart.Resr + "\n\n";

            % instantiate subckt
            port_string = sprintf("(vin1 vout1 VSS)");
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string);
    
            % generate netlist
            % NOTE: we use a zero-ohm resistor to connect the input and
            % output ports to the same physical net
            fprintf(fid, '\t// resisitive adder netlist\n');
            fprintf(fid, '\tCo (vesr VSS) capacitor c=Co\n');
            fprintf(fid, '\tESR (vin1 vesr) resistor r=Resr c=0\n');
            fprintf(fid, '\tSHORT (vin1 vout1) resistor r=0 c=0\n');
            fprintf(fid, '\n');

        elseif matches(topology, "PMOS pass transistor")
            % add parameters
            parameters_string = "\tparameters W=" + chart.W + " L=" + chart.L + "\n\n";

            % instantiate subckt
            port_string = "(vin1 vin2 vout1)";
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// PMOS pass transistor netlist\n');
            fprintf(fid, '\tM0 (vout1 vin1 vin2 vin2) %s w=W l=L\n', pch);
            fprintf(fid, '\n');
        else
            delete netlist
            error("ERROR: Invalid topology for " + unique_name + "! Netlist cannot be generated.\n");
        end
    
        fprintf(fid, 'ends %s\n', soft_cell.unique_name);
        fclose(fid);
    
        %% add subckt to top level netlist
        % modify port string so it's unique for each soft cell
        port_string_external = port_string;
        for k = 1:1:length(soft_cell.src_blocks)
            port_string_external = strrep(port_string_external, "vin" + num2str(k), soft_cell.tf.InputName{k});
        end
        for k = 1:1:length(soft_cell.dst_blocks)
            port_string_external = strrep(port_string_external, "vout" + num2str(k), soft_cell.tf.OutputName{k});
        end
        port_string_external = strrep(port_string_external, "VCMFB", soft_cell.unique_name + "_VCMFB");
        port_string_external = strrep(port_string_external, "VCASN", soft_cell.unique_name + "_VCASN");
        port_string_external = strrep(port_string_external, "VCASP", soft_cell.unique_name + "_VCASP");
        port_string_external = strrep(port_string_external, "vx", soft_cell.unique_name + "_vx");
        port_string_external = strrep(port_string_external, "vs", soft_cell.unique_name + "_vs");

        % NOTE: assumes that all netlists are in the same path
        fid_toplvl = fopen(top_level_netlist, 'at+');
        fprintf(fid_toplvl, '// soft cell %s\n', soft_cell.unique_name);
        fprintf(fid_toplvl, 'include "%s"\n', filename); 
        fprintf(fid_toplvl, 'inst_%s %s %s\n', soft_cell.unique_name, port_string_external, soft_cell.unique_name);
        fprintf(fid_toplvl, '\n');
        fclose(fid_toplvl);
    
        %% add input/output net names to soft cell
        src_num = length(soft_cell.src_blocks);
        for t = 1:1:src_num
            soft_cell.src_blocks{t}.net = soft_cell.tf.InputName{t};        
        end
        dst_num = length(soft_cell.dst_blocks);
        for s = 1:1:dst_num
            soft_cell.dst_blocks{s}.net = soft_cell.tf.OutputName{s};
        end
    end
end
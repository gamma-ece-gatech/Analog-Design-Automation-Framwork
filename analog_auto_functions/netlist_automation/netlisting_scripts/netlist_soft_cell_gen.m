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

    if ~soft_cell.is_netlistable
        warning('SoftCells:general', ...
            "WARNING: %s (%s) is marked non-netlistable. Netlisting is skipped.", ...
            soft_cell.unique_name, class(soft_cell));
        netlist = top_level_netlist;

    elseif isa(soft_cell, "HierarchyCellClass")
        warning('SoftCells:general', ...
            "WARNING: %s is a hierarchy-only container soft cell. Netlisting is skipped; netlist its child soft cells individually.", ...
            soft_cell.unique_name);
        netlist = top_level_netlist;

    elseif isa(soft_cell, "SineSource")
        % directly add ac source to top-level netlist
        fid_toplvl = fopen(top_level_netlist, 'at+');
        fprintf(fid_toplvl, '// ac source\n');
        if soft_cell.amplitude > 0
            mag_str = "1";
        else
            mag_str = "0";
        end

        % set rails
        VSS = soft_cell.VSS_net;

        if soft_cell.differential
            fprintf(fid_toplvl, 'VP_%s (%sp %s) vsource dc=%s mag=%s phase=0 type=sine ampl=%s/2 sinephase=%s freq=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, VSS, num2spectre(soft_cell.VOCM), mag_str, ...
                num2spectre(soft_cell.amplitude), num2spectre(soft_cell.phase), num2spectre(soft_cell.frequency));
            fprintf(fid_toplvl, 'VM_%s (%sm %s) vsource dc=%s phase=0 type=sine ampl=-%s/2 sinephase=%s freq=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, VSS, num2spectre(soft_cell.VOCM), ...
                num2spectre(soft_cell.amplitude), num2spectre(soft_cell.phase), num2spectre(soft_cell.frequency));
        else
            fprintf(fid_toplvl, 'V_%s (%s %s) vsource dc=%s mag=%s phase=0 type=sine ampl=%s sinephase=%s freq=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, VSS, num2spectre(soft_cell.VOCM), mag_str, ...
                num2spectre(soft_cell.amplitude), num2spectre(soft_cell.phase), num2spectre(soft_cell.frequency));
        end
        fprintf(fid_toplvl, '\n');
        fclose(fid_toplvl);
        netlist = top_level_netlist;

        % add net to soft cell
        soft_cell.dst_blocks{1}.net = soft_cell.tf.OutputName{1};

    elseif isa(soft_cell, "PulseSource")
        % set rails
        VSS = soft_cell.VSS_net;

        % directly add ac source to top-level netlist
        fid_toplvl = fopen(top_level_netlist, 'at+');
        fprintf(fid_toplvl, '// pulse source\n');      
        if soft_cell.differential
            fprintf(fid_toplvl, 'VP_%s (%sp %s) vsource type=pulse dc=%s mag=1 val0=%s val1=(%s+%s/2) period=1/(%s) width=(%s/%s) rise=%s fall=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, VSS, num2spectre(soft_cell.VOCM), num2spectre(soft_cell.VOCM), ...
                num2spectre(soft_cell.VOCM), num2spectre(soft_cell.amplitude), num2spectre(soft_cell.frequency), ...
                num2spectre(soft_cell.delay), num2spectre(soft_cell.duty_cycle), num2spectre(soft_cell.frequency),...
                num2spectre(soft_cell.rise_fall_time), num2spectre(soft_cell.rise_fall_time));
            fprintf(fid_toplvl, 'VM_%s (%sm %s) vsource type=pulse dc=%s val0=%ss val1=(%s-%s/2) period=1/(%s) delay=%s width=(%s/%s) rise=%s fall=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, VSS, num2spectre(soft_cell.VOCM), num2spectre(soft_cell.VOCM), ...
                num2spectre(soft_cell.VOCM), num2spectre(soft_cell.amplitude), num2spectre(soft_cell.frequency), ...
                num2spectre(soft_cell.delay), num2spectre(soft_cell.duty_cycle), num2spectre(soft_cell.frequency),...
                num2spectre(soft_cell.rise_fall_time), num2spectre(soft_cell.rise_fall_time));
        else
            fprintf(fid_toplvl, 'V_%s (%s %s) vsource type=pulse dc=%s mag=1 val0=(%s-%s/2) val1=(%s+%s/2) period=1/(%s) delay=%s width=(%s/%s) rise=%s fall=%s\n', ...
                soft_cell.unique_name, soft_cell.tf.OutputName{1}, VSS, num2spectre(soft_cell.VOCM), num2spectre(soft_cell.VOCM), ...
                num2spectre(soft_cell.amplitude), num2spectre(soft_cell.VOCM), num2spectre(soft_cell.frequency), ...
                num2spectre(soft_cell.delay), num2spectre(soft_cell.duty_cycle), num2spectre(soft_cell.frequency),...
                num2spectre(soft_cell.rise_fall_time), num2spectre(soft_cell.rise_fall_time));
        end
        fprintf(fid_toplvl, '\n');
        fclose(fid_toplvl);
        netlist = top_level_netlist;

        % add net to soft cell
        soft_cell.dst_blocks{1}.net = soft_cell.tf.OutputName{1};

    elseif isa(soft_cell, "ConstSource")
        % set rails
        VSS = soft_cell.VSS_net;

        % directly add source to top-level netlist
        fid_toplvl = fopen(top_level_netlist, 'at+');
        fprintf(fid_toplvl, '// const source\n');      
        if soft_cell.differential
            fprintf(fid_toplvl, 'VP_%s (%sp %s) vsource dc=%s\n', soft_cell.unique_name, soft_cell.tf.OutputName{1}, ...
                VSS, num2spectre(soft_cell.VOCM));
            fprintf(fid_toplvl, 'VM_%s (%sm %s) vsource dc=%s\n', soft_cell.unique_name, soft_cell.tf.OutputName{1}, ...
                VSS, num2spectre(soft_cell.VOCM));
        else
            fprintf(fid_toplvl, 'V_%s (%s %s) vsource dc=%s\n', soft_cell.unique_name, soft_cell.tf.OutputName{1}, ...
                VSS, num2spectre(soft_cell.VOCM));
        end
        fprintf(fid_toplvl, '\n');
        fclose(fid_toplvl);
        netlist = top_level_netlist;

        % add net to soft cell
        soft_cell.dst_blocks{1}.net = soft_cell.tf.OutputName{1};

    elseif isa(soft_cell, "IVSink")
        % set rails
        VSS = soft_cell.VSS_net;

        % directly add load to top-level netlist
        fid_toplvl = fopen(top_level_netlist, 'at+');
        fprintf(fid_toplvl, '// load\n');
        if soft_cell.differential
            fprintf(fid_toplvl, 'CLp_%s (%sp %s) capacitor c=%s\n', soft_cell.unique_name, soft_cell.tf.InputName{1}, VSS, num2spectre(soft_cell.CL));
            fprintf(fid_toplvl, 'CLm_%s (%sm %s) capacitor c=%s\n', soft_cell.unique_name, soft_cell.tf.InputName{1}, VSS, num2spectre(soft_cell.CL));
            if isfinite(soft_cell.RL)
                fprintf(fid_toplvl, 'RLp_%s (%sp %s) resistor r=%s c=0\n', soft_cell.unique_name, soft_cell.tf.InputName{1}, VSS, num2spectre(soft_cell.RL));
                fprintf(fid_toplvl, 'RLm_%s (%sm %s) resistor r=%s c=0\n', soft_cell.unique_name, soft_cell.tf.InputName{1}, VSS, num2spectre(soft_cell.RL));
            end
        else
            fprintf(fid_toplvl, 'CL_%s (%s %s) capacitor c=%s\n', soft_cell.unique_name, soft_cell.tf.InputName{1}, VSS, num2spectre(soft_cell.CL));
            if isfinite(soft_cell.RL)
                fprintf(fid_toplvl, 'RL_%s (%s %s) resistor r=%s c=0\n', soft_cell.unique_name, soft_cell.tf.InputName{1}, VSS, num2spectre(soft_cell.RL));
            end
        end
        fprintf(fid_toplvl, '\n');
        fclose(fid_toplvl);
        netlist = top_level_netlist;

        % add net name to soft cell
        soft_cell.src_blocks{1}.net = soft_cell.tf.InputName{1};

    else
        % create .scs file storing netlist
        filename = soft_cell.unique_name + "_netlist.scs";
        netlist = fullfile(path, filename);
        % edit(netlist);
        fid = fopen(netlist, 'wt+');
        
        % write header
        topology = soft_cell.chart.topology;
        curr_time = string(datetime("now"));
        fprintf(fid, '// Netlist generated on: %s\n', curr_time);
        fprintf(fid, '// Generated for: spectre\n');
        fprintf(fid, "// Automatically generated netlist for " + topology + ".\n");
        fprintf(fid, '\n');
    
        % write netlist based on topology
        if isa(soft_cell, "GmClass")
            % call netlisting function for GmClass objects
            port_string = netlist_Gm_cell(soft_cell, fid);

        elseif isa(soft_cell, "integIVzClass")
            % call netlisting function for integIVClass objects
            port_string = netlist_integIVz_cell(soft_cell, fid);
    
        elseif isa(soft_cell, "PassiveAvClass")
            % call netlisting function for PassiveAvClass objects
            port_string = netlist_PassiveAv_cell(soft_cell, fid);

        elseif isa(soft_cell, "ActiveAvClass")
            % call netlisting function for ActiveAvClass objects
            port_string = netlist_ActiveAv_cell(soft_cell, fid);
    
        elseif isa(soft_cell, "MvClass")
            % call netlisting function for MvClass objects
            port_string = netlist_Mv_cell(soft_cell, fid);   

        elseif isa(soft_cell, "integVVClass")
            % call netlisting function for integVVClass objects
            port_string = netlist_integVV_cell(soft_cell, fid);  

        elseif isa(soft_cell, "diffVVClass")
            % call netlisting function for diffVVClass objects
            port_string = netlist_diffVV_cell(soft_cell, fid);  

        elseif isa(soft_cell, "CompClass")
            % call netlisting function for CompClass objects
            port_string = netlist_comp_cell(soft_cell, fid); 

        elseif isa(soft_cell, "ClkCompClass")
            % call netlisting function for ClkCompClass objects
            port_string = netlist_clkComp_cell(soft_cell, fid);

        elseif isa(soft_cell, "RdacClass")
            % call netlisting function for ClkCompClass objects
            port_string = netlist_rdac_cell(soft_cell, fid);

        elseif matches(topology, "output capacitor")
            % add parameters
            chart = num2spectre_chart(soft_cell.chart);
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
            chart = num2spectre_chart(soft_cell.chart);
            parameters_string = "\tparameters W=" + chart.W + " L=" + chart.L + "\n\n";

            % retrieve PDK-specific parameters
            if matches(soft_cell.PDK, "3400_180nm")
                % nch = "nch";
                pch = "pch";
            elseif matches(soft_cell.PDK, "FreePDK_45nm_VTG")
                % nch = "NMOS_VTG";
                pch = "PMOS_VTG";
            else
                error("ERROR: Soft cell %s has an invalid PDK specification! Netlisting aborted.\n", soft_cell.unique_name);
            end

            % instantiate subckt
            port_string = "(vin1 vin2 vout1)";
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// PMOS pass transistor netlist\n');
            fprintf(fid, '\tM0 (vout1 vin1 vin2 vin2) %s w=W l=L\n', pch);
            fprintf(fid, '\n');
            
        elseif isa(soft_cell, "SumClass")
            % call netlisting function for RCadder-type SumClass objects
            port_string = netlist_RCadder_cell(soft_cell, fid);

        else
            delete netlist
            error("ERROR: Invalid topology for " + unique_name + "! Netlist cannot be generated.\n");
        end
    
        fprintf(fid, 'ends %s\n', soft_cell.unique_name);
        fclose(fid);

        %% if the technology is TSMC, finish netlist
        if contains(soft_cell.PDK, "TSMC")
            tsmc_finisher(netlist);
        end
    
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
        port_string_external = strrep(port_string_external, "VSS", soft_cell.VSS_net);
        port_string_external = strrep(port_string_external, "VDD", soft_cell.VDD_net);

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

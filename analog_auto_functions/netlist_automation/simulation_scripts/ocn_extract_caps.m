function [ocn, new_netlist, data_out] = ocn_extract_caps(soft_cell, netlist, path)
    % This function prepares a complete netlist to extract Cin/Cout/Cs via
    % operating points cgd & cgs of a specified soft cell in the top-level
    % netlist. An OCEAN script will be produced that will automatically
    % extract the desired results post-simulation.

    % NOTE: For differential-to-single-ended input Cin, we currently still
    % use the fully differential model. This will lead to an overestimation
    % of capacitance at the + input.

    % Inputs:
    %   soft_cell: SoftCellClass obj in top level netlist to find caps of
    %   netlist [str]: path of the netlist file to add spectre simulation to
    %   path [str]: netlist path

    % Outputs:
    %   ocn [str]: full file path of the resulting OCEAN script
    %   new_netlist [str]: a copy of netlist with additional spectre simulation
    %       code appended
    %   data_out [str]: path to file in which OCEAN will print data to


    %% modifying netlist
    % search the netlist directory to see if we already have a netlist that
    % runs dc simulations

    softcell_name = soft_cell.unique_name;
    topology = soft_cell.chart.topology;

    if matches(topology, "capacitive divider")
        fprintf('NOTICE: Capacitive divider topology has no parasitic capacitances to simulate as it is completely passive. Program terminated with no error.\n');
        return
    end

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

            if contains(tline, "save ") && ~contains(tline, "// save options") && ~contains(tline, "inst_" +  softcell_name)
                % add oppoints of softcell_name to existing save options
                tline = tline + " inst_" + softcell_name;
                fprintf(fid_new, "%s\n", tline);
            else
                % copy each line into new_netlist
                fprintf(fid_new, "%s\n", tline);
            end

            % add additional header line
            if contains(tline, "// Programmatically created top-level netlist.")
                fprintf(fid_new, '// Simulate to extract capacitances from %s subcircuit.\n', softcell_name);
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
                fprintf(fid_new, '// Simulate to extract capacitances from %s subcircuit.\n', softcell_name);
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
        fprintf(fid_new, 'save inst_%s\n', softcell_name);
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
    data_out = sprintf("caps_%s_result.txt", softcell_name);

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
        fprintf(fid, '; OCEAN script for extracting caps of %s\n', softcell_name);
    else
        % create a new OCEAN script for this new spectre simulation
        
        % edit(ocn);
        fid = fopen(ocn, 'wt+');

        fprintf(fid, '; OCEAN script for extracting caps of %s\n', softcell_name);
        fprintf(fid, 'openResults("%s")\n', rawfile);
    end

    % print OCEAN script
    fprintf(fid, 'selectResult( ''dcOp )\n');

    % calculate Cin/Cout/Cs based on specified topology        
    if contains(topology, "5T OTA")
        % % assuming Gm*Rout >> 1
        % Rout = 1/(1/ro_gm + 1/ro_load);
        % Cin = cgd_gm*gm*Rout;
        % Cout = cgd_gm + cgd_load
        Mgm = "M1"; Mload = "M3";
        
        fprintf(fid, '\n; calculating caps for %s\n', softcell_name);
        fprintf(fid, 'gm = OP("inst_%s.%s" "gm")\n', softcell_name, Mgm);
        fprintf(fid, 'gds_gm = OP("inst_%s.%s" "gds")\n', softcell_name, Mgm);
        fprintf(fid, 'gds_load = OP("inst_%s.%s" "gds")\n', softcell_name, Mload);
        fprintf(fid, 'cgd_gm = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgs_gm = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgd_load = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mload);
        fprintf(fid, 'Rout = 1/(gds_gm + gds_load)\n');

        fprintf(fid, 'Cin = cgd_gm + cgs_gm\n');
        fprintf(fid, 'Cout = cgd_gm + cgd_load\n');

        if contains(topology, "with CD buffer")
            % Cin = cgd_gm;
            % loaded_Cs = Cs + Cin + sizing_chart.Cout;
            % Cout = cgd_load;
            Mgm_buffer = "B0"; Mload_buffer = "B2"; Cs = "Cs1";
            fprintf(fid, '\n; buffer stage\n');
            fprintf(fid, 'cgd_gm_B = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mgm_buffer);
            fprintf(fid, 'cgs_gm_B = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mgm_buffer);
            fprintf(fid, 'cgd_load_B = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mload_buffer);
           
            fprintf(fid, 'Cout_buffer = cgd_load_B\n');
            if contains(topology, "single-ended")
                fprintf(fid, 'Cs_loaded = cgd_gm_B + cgs_gm_B + Cout\n');
            else
                fprintf(fid, 'Cs = OP("inst_%s.%s" "cap")\n', softcell_name, Cs);
                fprintf(fid, 'Cs_loaded = Cs + cgd_gm_B + cgs_gm_B + Cout\n');
            end
            fprintf(fid, 'ocnPrint(?output "%s" Cin Cout_buffer Cs_loaded)\n', data_out);
            
        elseif contains(topology, "-CS")
            % Rout = 1/(1/ro_gm + 1/ro_load);
            % Cin = cgd_gm*gm*Rout;
            % Cout = cgd_gm + cgs_gm + cgd_load;
            Mgm = "M4"; Mload = "M5";
    
            fprintf(fid, '\n; calculating caps for %s\n', softcell_name);
            fprintf(fid, 'gm = OP("inst_%s.%s" "gm")\n', softcell_name, Mgm);
            fprintf(fid, 'gds_gm = OP("inst_%s.%s" "gds")\n', softcell_name, Mgm);
            fprintf(fid, 'gds_load = OP("inst_%s.%s" "gds")\n', softcell_name, Mload);
            fprintf(fid, 'cgs_gm = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mgm);
            fprintf(fid, 'cgd_gm = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mgm);
            fprintf(fid, 'cgd_load = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mload);
            fprintf(fid, 'Rout = 1/(gds_gm + gds_load)\n');
    
            fprintf(fid, 'Cin2 = gm*Rout*cgd_gm + Cout\n');
            fprintf(fid, 'Cout2 = cgd_load + cgd_gm + cgs_gm\n');
            fprintf(fid, 'ocnPrint(?output "%s" Cin Cout2 Cin2)\n', data_out);
        else
            fprintf(fid, 'ocnPrint(?output "%s" Cin Cout)\n', data_out);
        end
    
    elseif contains(topology, "telescopic OTA")
        % Cin = cgs_gm + 2*cgd_gm;
        % Cout = cgd_gm + cgd_load;
        Mgm = "M3"; Mload = "M5";

        fprintf(fid, '\n; calculating caps for %s\n', softcell_name);
        fprintf(fid, 'cgs_gm = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgd_gm = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgd_load = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mload);

        fprintf(fid, 'Cin = cgd_gm + 2*cgs_gm\n');
        fprintf(fid, 'Cout = cgd_gm + cgd_load\n');

        if contains(topology, "with CD buffer")
            % Cin = cgd_gm;
            % loaded_Cs = Cs + Cin + sizing_chart.Cout;
            % Cout = cgd_load;
            Mgm_buffer = "B0"; Mload_buffer = "B2"; Cs = "Cs1";
            fprintf(fid, '\n; buffer stage\n');
            fprintf(fid, 'cgd_gm_B = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mgm_buffer);
            fprintf(fid, 'cgs_gm_B = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mgm_buffer);
            fprintf(fid, 'cgd_load_B = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mload_buffer);

            fprintf(fid, 'Cout_buffer = cgd_load_B\n');
            if contains(topology, "single-ended")
                fprintf(fid, 'Cs_loaded = cgd_gm_B + cgs_gm_B + Cout\n');
            else
                fprintf(fid, 'Cs = OP("inst_%s.%s" "cap")\n', softcell_name, Cs);
                fprintf(fid, 'Cs_loaded = Cs + cgd_gm_B + cgs_gm_B + Cout\n');
            end
            fprintf(fid, 'ocnPrint(?output "%s" Cin Cout_buffer Cs_loaded)\n', data_out);
        else
            fprintf(fid, 'ocnPrint(?output "%s" Cin Cout)\n', data_out);
        end

    elseif contains(topology, "folded cascode OTA")
        % Cin = cgs_gm + cgd_gm*(1+gm/gm_load);
        % Cout = cgd_nload + cgd_pload;
        Mgm = "M1"; Mnload = "M6"; Mpload = "M8";

        fprintf(fid, '\n; calculating caps for %s\n', softcell_name);
        fprintf(fid, 'gm = OP("inst_%s.%s" "gm")\n', softcell_name, Mgm);
        fprintf(fid, 'gm_load = OP("inst_%s.%s" "gm")\n', softcell_name, Mpload);
        fprintf(fid, 'cgs_gm = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgd_gm = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgd_nload = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mnload);
        fprintf(fid, 'cgd_pload = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mpload);

        fprintf(fid, 'Cin = cgs_gm + cgd_gm*(1+gm/gm_load)\n');
        fprintf(fid, 'Cout = cgd_nload + cgd_pload\n');
        
        if contains(topology, "with CD buffer")
            % Cin = cgd_gm;
            % loaded_Cs = Cs + Cin + sizing_chart.Cout;
            % Cout = cgd_load;
            Mgm_buffer = "B0"; Mload_buffer = "B2"; Cs = "Cs1";
            fprintf(fid, '\n; buffer stage\n');
            fprintf(fid, 'cgd_gm_B = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mgm_buffer);
            fprintf(fid, 'cgs_gm_B = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mgm_buffer);
            fprintf(fid, 'cgd_load_B = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mload_buffer);

            fprintf(fid, 'Cout_buffer = cgd_load_B\n');
            if contains(topology, "single-ended")
                fprintf(fid, 'Cs_loaded = cgd_gm_B + cgs_gm_B + Cout\n');
            else
                fprintf(fid, 'Cs = OP("inst_%s.%s" "cap")\n', softcell_name, Cs);
                fprintf(fid, 'Cs_loaded = Cs + cgd_gm_B + cgs_gm_B + Cout\n');
            end
            fprintf(fid, 'ocnPrint(?output "%s" Cin Cout_buffer Cs_loaded)\n', data_out);
        else
            fprintf(fid, 'ocnPrint(?output "%s" Cin Cout)\n', data_out);
        end

    elseif matches(topology, "common source active integrator")
        % Rout = 1/(1/ro_gm + 1/ro_load);
        % Cin = (Cc + cgd_gm)*gm*Rout;
        % Cout = cgd_load + 1/(1/Cc + 1/(cgs_gm + cgd_gm)) + cgd_gm;
        if soft_cell.differential
            Mgm = "M1"; Mload = "M3"; Cc = "Cc2";
        else
            Mgm = "M0"; Mload = "M2"; Cc = "Cc";
        end

        fprintf(fid, '\n; calculating caps for %s\n', softcell_name);
        % fprintf(fid, 'gm = OP("inst_%s.%s" "gm")\n', softcell_name, Mgm);
        fprintf(fid, 'gds_gm = OP("inst_%s.%s" "gds")\n', softcell_name, Mgm);
        fprintf(fid, 'gds_load = OP("inst_%s.%s" "gds")\n', softcell_name, Mload);
        fprintf(fid, 'cgs_gm = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgd_gm = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgd_load = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mload);
        fprintf(fid, 'Cc = OP("inst_%s.%s" "cap")\n', softcell_name, Cc);
        % fprintf(fid, 'Rout = 1/(gds_gm + gds_load)\n');

        fprintf(fid, 'Cin = Cc + cgd_gm\n');
        fprintf(fid, 'Cout = cgd_load + 1/(1/Cc + 1/(cgs_gm + cgd_gm)) + cgd_gm\n');
        fprintf(fid, 'ocnPrint(?output "%s" Cin Cout)\n', data_out);

    elseif matches(topology, "cascode active integrator")
        % Rout = 1/(1/ro_gm + 1/ro_load);
        % Cin = (Cc + cgd_gm)*gm*Rout;
        % Cout = cgd_load + 1/(1/Cc + 1/cgs_gm);
        if soft_cell.differential
            Mgm = "M1"; Mload = "M5"; Cc = "Cc2";
        else
            Mgm = "M0"; Mload = "M4"; Cc = "Cc";
        end
        
        fprintf(fid, '\n; calculating caps for %s\n', softcell_name);
        fprintf(fid, 'gm = OP("inst_%s.%s" "gm")\n', softcell_name, Mgm);
        fprintf(fid, 'gds_gm = OP("inst_%s.%s" "gds")\n', softcell_name, Mgm);
        fprintf(fid, 'gds_load = OP("inst_%s.%s" "gds")\n', softcell_name, Mload);
        fprintf(fid, 'cgs_gm = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgd_gm = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgd_load = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mload);
        fprintf(fid, 'Cc = OP("inst_%s.%s" "cap")\n', softcell_name, Cc);
        % fprintf(fid, 'Rout = 1/(gds_gm + gds_load)\n');

        fprintf(fid, 'Cin = Cc + cgd_gm\n');
        fprintf(fid, 'Cout = cgd_load + 1/(1/Cc + 1/cgs_gm)\n');
        fprintf(fid, 'ocnPrint(?output "%s" Cin Cout)\n', data_out);
    
    elseif matches(topology, "common drain buffer")
        % Cin = cgd_gm;
        % Cout = cgd_load;
        if soft_cell.differential
            Mgm = "M1"; Mload = "M3";
        else
            Mgm = "M0"; Mload = "M2";
        end
        
        fprintf(fid, '\n; calculating caps for %s\n', softcell_name);
        fprintf(fid, 'cgd_gm = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgd_load = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mload);

        fprintf(fid, 'Cin = cgd_gm\n');
        fprintf(fid, 'Cout = cgd_load\n');
        fprintf(fid, 'ocnPrint(?output "%s" Cin Cout)\n', data_out);

    elseif matches(topology, "PMOS pass transistor")
        Mgm = "M0";
        fprintf(fid, '\n; calculating caps for %s\n', softcell_name);
        fprintf(fid, 'cgd_gm = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mgm);
        fprintf(fid, 'cgs_gm = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mgm);

        fprintf(fid, 'Cin = cgd_gm + cgs_gm\n');
        fprintf(fid, 'Cout = cgd_gm\n');
        fprintf(fid, 'ocnPrint(?output "%s" Cin Cout)\n', data_out);

    elseif matches(topology, "clamped")
        Mn1 = "M1"; Mp2 = "M5"; Mn2 = "M7";
        % Cout = cgd_P2 + cgd_N2;

        fprintf(fid, '\n; calculating caps for %s\n', softcell_name);
        fprintf(fid, 'gm2 = OP("inst_%s.%s" "gm")\n', softcell_name, Mp2);
        fprintf(fid, 'gds_nm = OP("inst_%s.%s" "gds")\n', softcell_name, Mn2);
        fprintf(fid, 'gds_pm = OP("inst_%s.%s" "gds")\n', softcell_name, Mp2);
        fprintf(fid, 'cgs_n1 = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mn1);
        fprintf(fid, 'cgd_n1 = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mn1);
        fprintf(fid, 'cgd_p2 = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mp2);
        fprintf(fid, 'cgd_n2 = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mn2);
        fprintf(fid, 'Rout = 1/(gds_nm + gds_pm)\n');

        fprintf(fid, 'Cin = cgs_n1 + cgs_n1\n');
        fprintf(fid, 'Cs = cgd_p2*gm2*Rout\n'); % ignore cgs_p1 & cgs_p2 due to relative magnitude
        fprintf(fid, 'Cout = cgd_p2 + cgd_n2\n');
        fprintf(fid, 'ocnPrint(?output "%s" Cin Cout Cs)\n', data_out);
    
    elseif matches(topology, "self-biased")
        Mn = "M1"; Mp = "M2";
        % Cin = cgs_N + cgd_N + cgs_P + cgd_P;
        % Cs = (rop || ron)*(gmn*cgd_N + gmp*cgd_P);
        % Cout = cgd_N + cgd_P;

        fprintf(fid, '\n; calculating caps for %s\n', softcell_name);
        fprintf(fid, 'gmn = OP("inst_%s.%s" "gm")\n', softcell_name, Mn);
        fprintf(fid, 'gmp = OP("inst_%s.%s" "gm")\n', softcell_name, Mp);
        fprintf(fid, 'gds_n = OP("inst_%s.%s" "gds")\n', softcell_name, Mn);
        fprintf(fid, 'gds_p = OP("inst_%s.%s" "gds")\n', softcell_name, Mp);
        fprintf(fid, 'cgs_n = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mn);
        fprintf(fid, 'cgd_n = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mn);
        fprintf(fid, 'cgs_p = abs(OP("inst_%s.%s" "cgs"))\n', softcell_name, Mp);
        fprintf(fid, 'cgd_p = abs(OP("inst_%s.%s" "cgd"))\n', softcell_name, Mp);
        fprintf(fid, 'Rs = 1/(gds_n + gds_p)\n');

        fprintf(fid, 'Cin = cgs_n + cgd_n + cgs_p + cgd_p\n');
        fprintf(fid, 'Cs = Rs*(gmn*cgd_n + gmp*cgd_p)\n');
        fprintf(fid, 'Cout = cgd_p + cgd_n\n');
        fprintf(fid, 'ocnPrint(?output "%s" Cin Cout Cs)\n', data_out);
    
    else
        fprintf(2, 'ERROR: %s is not a valid topology! Program aborting.\n', topology);
        addblock(); % trigger random error
    end
    
    fprintf(fid, '\n; exit OCEAN environment\n');
    fprintf(fid, 'exit\n');
    % no need for additional post-simulation extraction

    % send back to MATLAB for post-processing...
    fclose(fid);

end
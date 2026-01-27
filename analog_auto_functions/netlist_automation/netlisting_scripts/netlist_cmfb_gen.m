function netlist_cmfb = netlist_cmfb_gen(netlist, victim, out_net, CMFB_polarity, path)
    % Takes a system netlist and adds common-mode feedback to the block
    % indictated by 'victim' (usually the OTA stage). Assumes that 
    % the system netlist contains nets 'voutp', 'voutm', and 'VCMFB'.

    % Additionally adds instance IPROBE to CMFB loop for stb analysis.

    % Inputs:
    %   netlist [str]: path to the system netlist that will be modified
    %   victim: SoftCellClass obj that CMFB is applied to
    %   out_net [str]: net at which we sample output voltage to be regulated
    %   CMFB_polarity [num]: polarity of of CMFB circuit
    %       1 for positive polarity; -1 for negative polarity
    %   path [str]: netlist path

    % Outputs:
    %   netlist_cmfb [str]: path to CMFB netlist

    % NOTE: N-type only for now!!

    %% create subckt netlist for CMFB block
    % extract parameters
    chart = num2spectre_chart(victim.chart);
    Rcmfb = "100k"; % default common-mode feedback resistor value; can adjust

    % get PDK type
    if matches(victim.PDK, "3400_180nm")
        Wgm = "10u"; % default transconductor width used for CMFB; can adjust
        nch = "nch";
        pch = "pch";
    elseif matches(soft_cell.PDK, "TSMC_65nmLP")
        Wgm = "5u"; % default transconductor width used for CMFB; can adjust
        nch = "nch";
        pch = "pch";
    elseif matches(victim.PDK, "FreePDK_45nm_VTG")
        Wgm = "4u"; % default transconductor width used for CMFB; can adjust
        nch = "NMOS_VTG";
        pch = "PMOS_VTG";
    else
        fprintf(2, "ERROR: Soft cell %s has an invalid PDK specification! Netlisting aborted.\n", soft_cell.unique_name);
    end
    
    % extract either W_load & L_load or W_pload & W_pload from chart, since we are N-type
    if isfield(chart, "W_pload")
        W_load = chart.W_pload;
        L_load = chart.L_pload;
    else
        W_load = chart.W_load;
        L_load = chart.L_load;
    end

    % create .scs file storing netlist
    filename = sprintf("CMFB_netlist_%s.scs", victim.unique_name);
    netlist_cmfb = fullfile(path, filename);
    % edit(netlist_cmfb);
    fid = fopen(netlist_cmfb, 'wt+');

    % write header
    curr_time = string(datetime("now"));
    fprintf(fid, '// Netlist generated on: %s\n', curr_time);
    fprintf(fid, '// Generated for: spectre\n');
    fprintf(fid, "// Automatically generated netlist for common-mode feedback of %s.\n", victim.unique_name);
    fprintf(fid, '\n');

    if contains(chart.topology, "folded cascode")
        ID_cmfb = spectre2num(chart.ID) + spectre2num(chart.ID_load);
        ID_cmfb = num2spectre(ID_cmfb);
    else
        ID_cmfb = chart.ID;
    end

    % create subcircuit netlist
    fprintf(fid, 'subckt CMFB_%s (voutp voutm vout_cmfb VCM VDD VSS)\n', victim.unique_name);
    parameters_string = "\tparameters Wn=" + Wgm + " Ln=" + chart.L_gm + " Wp=" + W_load + ...
        " Lp=" + L_load + " ID1=" + ID_cmfb + " Rcmfb=" + Rcmfb + "\n\n";
    fprintf(fid, parameters_string);

    if CMFB_polarity < 0
        % CMFB must close the loop with negative gain to establish -FB
        % generate netlist
        fprintf(fid, '\t//CMFB netlist\n');
        fprintf(fid, '\tMcmfb0 (net1 VCM net3 net3) %s w=Wn l=Ln\n', nch);
        fprintf(fid, '\tMcmfb1 (vout_cmfb vocm net3 net3) %s w=Wn l=Ln\n', nch);
        fprintf(fid, '\tMcmfb2 (net1 net1 VDD VDD) %s w=Wp l=Lp\n', pch);
        fprintf(fid, '\tMcmfb3 (vout_cmfb vout_cmfb VDD VDD) %s w=Wp l=Lp\n', pch);
        fprintf(fid, '\tRcmfb1 (voutp vocm) resistor r=Rcmfb c=0\n');
        fprintf(fid, '\tRcmfb2 (voutm vocm) resistor r=Rcmfb c=0\n');
        fprintf(fid, '\tItail (net3 VSS) isource dc=2*ID1 type=dc\n'); 
        fprintf(fid, '\n');
    elseif CMFB_polarity > 0
        % CMFB must close the loop with positive gain to establish -FB
        % generate netlist
        fprintf(fid, '\t//CMFB netlist\n');
        fprintf(fid, '\tMcmfb0 (vout_cmfb VCM net3 net3) %s w=Wn l=Ln\n', nch);
        fprintf(fid, '\tMcmfb1 (net2 vocm net3 net3) %s w=Wn l=Ln\n', nch);
        fprintf(fid, '\tMcmfb2 (vout_cmfb vout_cmfb VDD VDD) %s w=Wp l=Lp\n', pch);
        fprintf(fid, '\tMcmfb3 (net2 net2 VDD VDD) %s w=Wp l=Lp\n', pch);
        fprintf(fid, '\tRcmfb1 (voutp vocm) resistor r=Rcmfb c=0\n');
        fprintf(fid, '\tRcmfb2 (voutm vocm) resistor r=Rcmfb c=0\n');
        fprintf(fid, '\tItail (net3 VSS) isource dc=2*ID1 type=dc\n'); 
        fprintf(fid, '\n');
    else
        fprintf(2, "ERROR: CMFB polarity must be either positive or negative.\n")
        return
    end
    
    % close subcircuit
    fprintf(fid, 'ends CMFB_%s\n', victim.unique_name);
    fclose(fid);

    %% include CMFB into system netlist
    % open system netlist
    fid_sys = fopen(netlist, 'at+');
    fprintf(fid_sys, '// instantiate common-mode feedback\n');
    fprintf(fid_sys, 'include "%s"\n', filename);
    % fprintf(fid_sys, '\n');
    fprintf(fid_sys, 'inst_CMFB_%s (%sp %sm %s_VCMFB VCM %s %s) CMFB_%s\n', victim.unique_name, ...
        out_net, out_net, victim.unique_name, victim.VDD_net, victim.VSS_net, victim.unique_name);
    % fprintf(fid_sys, 'IPRB0 (VCMFB vout_cmfb) iprobe\n');
    % fprintf(fid_sys, '\n');
    fclose(fid_sys);

end
function port_string = netlist_Mv_cell(soft_cell, fid)
    % This function generates the spectre netlist for different topologies
    % of a MvClass object and prints that netlist into the file specified
    % by fid. The soft cell instance is converted into a subckt.

    % Inputs:
    %   soft_cell: SoftCellClass obj to netlist
    %   fid: fileID for file we wish to print this netlist into

    % Outputs:
    %   port_string [str]: a string that lists the subckt ports

    % extract information from soft cell of interest
    chart = num2spectre_chart(soft_cell.chart);
    topology = chart.topology;

    % retrieve PDK-specific parameters
    if matches(soft_cell.PDK, "3400_180nm") || matches(soft_cell.PDK, "TSMC_65nmLP")
        nch = "nch";
        pch = "pch";
        folded_VCASN = "2.5/5";
        folded_VCASP = "4/5";
        telescopic_VCASN = "3/5";
        telescopic_VCASP = "3.9/5";
    elseif matches(soft_cell.PDK, "FreePDK_45nm_VTG")
        nch = "NMOS_VTG";
        pch = "PMOS_VTG";
        folded_VCASN = "0.7/1.8";
        folded_VCASP = "1.1/1.8";
        telescopic_VCASN = "1.4/1.8";
        telescopic_VCASP = "0.9/1.8";
    else
        error("ERROR: Soft cell %s has an invalid PDK specification! Netlisting aborted.\n", soft_cell.unique_name);
    end

    % initialize parameters string
    parameters_string2 = "\t\tWg2=" + chart.buffer_W_gm + " Lg2=" + chart.buffer_L_gm + ...
        " Wload2=" + chart.buffer_W_load + " Lload2=" + chart.buffer_L_load + " ID2=" + chart.ID2 + ...
        "\n\n";
        
    % instantiate subckt
    if contains(topology, "5T OTA") % N type
        % instantiate subckt
        port_string = "(vin1 vin2 vs vout1 VDD VSS)";
        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);

        % add parameters
        parameters_string1 = "\tparameters Wn1=" + chart.W_gm + " Ln1=" + chart.L_gm + ...
            " Wp1=" + chart.W_load + " Lp1=" + chart.L_load + " ID1=" + chart.ID + "\\ \n";
        fprintf(fid, parameters_string1);
        fprintf(fid, parameters_string2);

        % generate netlist
        fprintf(fid, '\t//differential-to-single-ended 5T OTA\n');
        fprintf(fid, '\tM0 (vmirror vin1 net1 net1) %s w=Wn1 l=Ln1\n', nch);
        fprintf(fid, '\tM1 (vs vin2 net1 net1) %s w=Wn1 l=Ln1\n', nch);
        fprintf(fid, '\tM2 (vmirror vmirror VDD VDD) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tM3 (vs vmirror VDD VDD) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tItail1 (net1 VSS) isource dc=2*ID1 type=dc\n');
        fprintf(fid, '\n');

    elseif contains(topology, "telescopic OTA") % N-type
        % instantiate subckt
        port_string = "(vin1 vin2 vs vout1 VCASN VCASP VDD VSS)";
        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
        
        % add parameters
        parameters_string1 = "\tparameters Wn1=" + chart.W_gm + " Ln1=" + chart.L_gm + ...
            " Wp1=" + chart.W_load + " Lp1=" + chart.L_load + " ID1=" + chart.ID + "\\ \n";
        fprintf(fid, parameters_string1);
        fprintf(fid, parameters_string2);

        % generate netlist
        fprintf(fid, '\t// differential-to-single-ended telescopic OTA\n');
        fprintf(fid, '\tM0 (net1 vin1 net2 net2) %s w=Wn1 l=Ln1\n', nch);
        fprintf(fid, '\tM1 (net3 vin2 net2 net2) %s w=Wn1 l=Ln1\n', nch);
        fprintf(fid, '\tM2 (vmirror VCASN net1 net1) %s w=Wn1 l=Ln1\n', nch);
        fprintf(fid, '\tM3 (vs VCASN net3 net3) %s w=Wn1 l=Ln1\n', nch);
        fprintf(fid, '\tM4 (vmirror VCASP net4 net4) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tM5 (vs VCASP net5 net5) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tM6 (net5 vmirror VDD VDD) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tM7 (net4 vmirror VDD VDD) %s w=Wp1 l=Lp1\n', pch);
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
            " Wp1=" + chart.W_pload + " Lp1=" + chart.L_pload + " Wg1=" + chart.W_gm + ...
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
        fprintf(fid, '\tM7 (vmirror VCASP net1 net1) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tM8 (vs VCASP net3 net3) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tM9 (net1 vmirror VDD VDD) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tM10 (net3 vmirror VDD VDD) %s w=Wp1 l=Lp1\n', pch);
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
end
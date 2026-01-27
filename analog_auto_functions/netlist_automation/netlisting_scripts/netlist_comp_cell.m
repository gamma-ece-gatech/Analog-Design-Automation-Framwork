function port_string = netlist_comp_cell(soft_cell, fid)
    % This function generates the spectre netlist for different topologies
    % of a CompClass object and prints that netlist into the file specified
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
    elseif matches(soft_cell.PDK, "FreePDK_45nm_VTG")
        nch = "NMOS_VTG";
        pch = "PMOS_VTG";
    else
        error("ERROR: Soft cell %s has an invalid PDK specification! Netlisting aborted.\n", soft_cell.unique_name);
    end

    if contains(topology, "two-stage 5T OTA-CS") % N type
        % instantiate subckt
        port_string = "(vin1 vin2 vs vout1 VDD VSS)";
        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);

        % add parameters
        parameters_string1 = "\tparameters Wn1=" + chart.W_gm1 + " Ln1=" + chart.L_gm1 + ...
            " Wp1=" + chart.W_ld1 + " Lp1=" + chart.L_ld1 + " ID1=" + chart.ID1 + "\\ \n";
        parameters_string2 = "\t\tWp2=" + chart.W_gm2 + " Lp2=" + chart.L_gm2 + ...
            " Wn2=" + chart.W_ld2 + " Ln2=" + chart.L_ld2 + " ID2=" + chart.ID2 + ...
            "\n\n";
        fprintf(fid, parameters_string1);
        fprintf(fid, parameters_string2);

        % generate netlist
        fprintf(fid, '\t//first-stage 5T OTA\n');
        fprintf(fid, '\tM0 (vmirror vin2 net1 net1) %s w=Wn1 l=Ln1\n', nch);
        fprintf(fid, '\tM1 (vs vin1 net1 net1) %s w=Wn1 l=Ln1\n', nch);
        fprintf(fid, '\tM2 (vmirror vmirror VDD VDD) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tM3 (vs vmirror VDD VDD) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tItail1 (net1 VSS) isource dc=2*ID1 type=dc\n');
        fprintf(fid, '\n');
        fprintf(fid, '\t//second-stage common source\n');
        fprintf(fid, '\tM4 (vout1 vs VDD VDD) %s w=Wp2 l=Lp2\n', pch);
        fprintf(fid, '\tM5 (vout1 vbias VSS VSS) %s w=Wn2 l=Ln2\n', nch);
        fprintf(fid, '\tMbias (vbias vbias VSS VSS) %s w=Wn2 l=Ln2\n', nch);
        fprintf(fid, '\tIbias (VDD vbias) isource dc=ID2 type=dc\n');
        fprintf(fid, '\n');
    elseif contains(topology, "clamped") % N type
        % instantiate subckt
        port_string = "(vin1 vin2 vs1 vs2 vmirror vout1 VDD VSS)";
        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);

        % add parameters
        parameters_string1 = "\tparameters Wn1=" + chart.Wn1 + " Ln1=" + chart.Ln1 + ...
            " Wp1=" + chart.Wp1 + " Lp1=" + chart.Lp1 + " ID=" + chart.ID + "\\ \n";
        parameters_string2 = "\t\tWp2=" + chart.Wp2 + " Lp2=" + chart.Lp2 + ...
            " Wn2=" + chart.Wn2 + " Ln2=" + chart.Ln2 + "\n\n";
        fprintf(fid, parameters_string1);
        fprintf(fid, parameters_string2);

        % generate netlist
        fprintf(fid, '\t//clamped comparator\n');
        fprintf(fid, '\tItail1 (net1 VSS) isource dc=2*ID type=dc\n');
        fprintf(fid, '\tM0 (vs1 vin1 net1 net1) %s w=Wn1 l=Ln1\n', nch);
        fprintf(fid, '\tM1 (vs2 vin2 net1 net1) %s w=Wn1 l=Ln1\n', nch);
        fprintf(fid, '\tM2 (vs1 vs1 VDD VDD) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tM3 (vs2 vs2 VDD VDD) %s w=Wp1 l=Lp1\n', pch);
        fprintf(fid, '\tM4 (vout1 vs1 VDD VDD) %s w=Wp2 l=Lp2\n', pch);
        fprintf(fid, '\tM5 (vmirror vs2 VDD VDD) %s w=Wp2 l=Lp2\n', pch);
        fprintf(fid, '\tM6 (vout1 vmirror VSS VSS) %s w=Wn2 l=Ln2\n', nch);
        fprintf(fid, '\tM7 (vmirror vmirror VSS VSS) %s w=Wn2 l=Ln2\n', nch);
        fprintf(fid, '\n');

    elseif contains(topology, "self-biased") % N type
        % instantiate subckt
        port_string = "(vin1 vin2 vs vout1 VDD VSS)";
        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);

        % add parameters
        parameters_string1 = "\tparameters Wn=" + chart.Wn + " Ln=" + chart.Ln + ...
            " Wp=" + chart.Wp + " Lp=" + chart.Lp + "\\ \n";
        parameters_string2 = "\t\tWt=" + chart.Wt + " Lt=" + chart.Lt + ...
            " Wb=" + chart.Wb + " Lb=" + chart.Lb + "\n\n";
        fprintf(fid, parameters_string1);
        fprintf(fid, parameters_string2);

        % generate netlist
        fprintf(fid, '\t//self-biased comparator\n');
        fprintf(fid, '\tM1 (vs vin1 vb vb) %s w=Wn l=Ln\n', nch);
        fprintf(fid, '\tM2 (vout1 vin2 vb vb) %s w=Wn l=Ln\n', nch);
        fprintf(fid, '\tM3 (vs vin1 vt vt) %s w=Wp l=Lp\n', pch);
        fprintf(fid, '\tM4 (vout1 vin2 vt vt) %s w=Wp l=Lp\n', pch);
        fprintf(fid, '\tM5 (vb vs VSS VSS) %s w=Wb l=Lb\n', nch);
        fprintf(fid, '\tM6 (vt vs VDD VDD) %s w=Wt l=Lt\n', pch);
        fprintf(fid, '\n');
    end
end
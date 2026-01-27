function port_string = netlist_Gm_cell(soft_cell, fid)
    % This function generates the spectre netlist for different topologies
    % of a GmClass object and prints that netlist into the file specified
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

    if matches(topology, "5T OTA") % N type
        % initalize subckt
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
    end
end
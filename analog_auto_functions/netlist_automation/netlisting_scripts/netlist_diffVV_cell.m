function port_string = netlist_diffVV_cell(soft_cell, fid)
    % This function generates the spectre netlist for different topologies
    % of a diffVVClass object and prints that netlist into the file specified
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
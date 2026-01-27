function port_string = netlist_ActiveAv_cell(soft_cell, fid)
    % This function generates the spectre netlist for different topologies
    % of a ActiveAvClass object and prints that netlist into the file specified
    % by fid. The soft cell instance is converted into a subckt.

    % Inputs:
    %   soft_cell: SoftCellClass obj to netlist
    %   fid: fileID for file we wish to print this netlist into

    % Outputs:
    %   port_string [str]: a string that lists the subckt ports

    % extract information from soft cell of interest
    chart = num2spectre_chart(soft_cell.chart);
    topology = chart.topology;

    % retrieve PDK-specific parameters || matches(soft_cell.PDK, "TSMC_65nmLP")
    if matches(soft_cell.PDK, "3400_180nm")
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

    if matches(topology, "common drain buffer") % N type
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
        if ~soft_cell.differential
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
    end
end
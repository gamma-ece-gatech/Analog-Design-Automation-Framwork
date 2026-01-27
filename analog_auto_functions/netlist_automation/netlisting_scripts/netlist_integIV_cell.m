function port_string = netlist_integIV_cell(soft_cell, fid)
    % This function generates the spectre netlist for different topologies
    % of a integIVClass object and prints that netlist into the file specified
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
        integ_VCASN = "2/5";
        integ_VCASP = "3/5";
    elseif matches(soft_cell.PDK, "FreePDK_45nm_VTG")
        nch = "NMOS_VTG";
        pch = "PMOS_VTG";
        integ_VCASN = "1.1/1.8";
        integ_VCASP = "0.5/1.8";
    else
        error("ERROR: Soft cell %s has an invalid PDK specification! Netlisting aborted.\n", soft_cell.unique_name);
    end
    
    if matches(topology, "common source active integrator") % P type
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
    end
end
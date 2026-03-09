function port_string = netlist_clkComp_cell(soft_cell, fid)
    % This function generates the spectre netlist for different topologies
    % of a ClkCompClass object and prints that netlist into the file specified
    % by fid. The soft cell instance is converted into a subckt.

    % Inputs:
    %   soft_cell: SoftCellClass obj to netlist
    %   fid: fileID for file we wish to print this netlist into

    % Outputs:
    %   port_string [str]: a string that lists the subckt ports

    % extract information from soft cell of interest
    chart = num2spectre_chart(soft_cell.chart);
    topology = chart.topology;

    % get model names
    [nch, pch] = get_models_PDK(soft_cell.PDK);

    % set to high to enable dummy loading at differential output
    CAP_DUMMY = 1;

    if contains(topology, "strong-arm latch") % N type
        % instantiate subckt
        port_string = "(vin1 vin2 vout1 vCLK VDD VSS)";
        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);

        % add parameters
        parameters_string1 = "\tparameters Wn12=" + chart.Wn12 + " Ln12=" + chart.Ln12 + " Wn34=" + chart.Wn34 + ...
            " Ln34=" + chart.Ln34 + " Wp56=" + chart.Wp56 + " Lp56=" + chart.Lp56 + "\\ \n";
        parameters_string2 = "\t\tWn7=" + chart.Wn7 + " Ln7=" + chart.Ln7 + " Ws=" + chart.Ws + " Ls=" + chart.Ls + "\n\n";
        fprintf(fid, parameters_string1);
        fprintf(fid, parameters_string2);

        % generate netlist
        fprintf(fid, '\t// strong-arm latch\n');
        fprintf(fid, '\tM1 (Vp vin1 net1 net1) %s w=Wn12 l=Ln12\n', nch);
        fprintf(fid, '\tM2 (Vq vin2 net1 net1) %s w=Wn12 l=Ln12\n', nch);
        fprintf(fid, '\tM3 (Vx Vy Vp Vp) %s w=Wn34 l=Ln34\n', nch);
        fprintf(fid, '\tM4 (Vy Vx Vq Vq) %s w=Wn34 l=Ln34\n', nch);
        fprintf(fid, '\tM5 (Vx Vy VDD VDD) %s w=Wp56 l=Lp56\n', pch);
        fprintf(fid, '\tM6 (Vy Vx VDD VDD) %s w=Wp56 l=Lp56\n', pch);
        fprintf(fid, '\tM7 (net1 vCLK VSS VSS) %s w=Wn7 l=Ln7\n', nch);
        fprintf(fid, '\n');
        fprintf(fid, '\tMS1 (Vx vCLK VDD VDD) %s w=Ws l=Ls\n', pch);
        fprintf(fid, '\tMS2 (Vy vCLK VDD VDD) %s w=Ws l=Ls\n', pch);
        fprintf(fid, '\tMS3 (Vp vCLK VDD VDD) %s w=Ws l=Ls\n', pch);
        fprintf(fid, '\tMS4 (Vq vCLK VDD VDD) %s w=Ws l=Ls\n', pch);
        fprintf(fid, '\n');
        if CAP_DUMMY
            fprintf(fid, '\t// dummy capacitive load at vout2\n');
            fprintf(fid, '\tCdummy (vout2 VSS) capacitor c=%s\n', num2spectre(soft_cell.Cout - soft_cell.inherent_Cout));
            fprintf(fid, '\n');
        end

    elseif contains(topology, "miyahara two-stage") % N type
        % instantiate subckt
        port_string = "(vin1 vin2 vout1 vCLK VDD VSS)";
        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);

        % add parameters
        parameters_string1 = "\tparameters Wn12=" + chart.Wn12 + " Ln12=" + chart.Ln12 + " Wp34=" + chart.Wp34 + ...
            " Lp34=" + chart.Lp34 + " Wn5=" + chart.Wn5 + " Ln5=" + chart.Ln5 + "\\ \n";
        parameters_string2 = "\tparameters Wn67=" + chart.Wn67 + " Ln67=" + chart.Ln67 + " Wn89=" + chart.Wn89 + ...
            " Ln89=" + chart.Ln89 + " Wp1011=" + chart.Wp1011 + " Lp1011=" + chart.Lp1011 + "\\ \n";
        parameters_string3 = "\t\tWn1213=" + chart.Wn1213 + " Ln1213=" + chart.Ln1213 + " Wp1415=" + chart.Wp1415 + " Lp1314=" + chart.Lp1314 + "\n\n";
        fprintf(fid, parameters_string1);
        fprintf(fid, parameters_string2);
        fprintf(fid, parameters_string3);

        % generate netlist
        fprintf(fid, '\t// miyahara comparator\n');
        fprintf(fid, '\tM1 (vdip vin1 net1 net1) %s w=Wn12 l=Ln12\n', nch);
        fprintf(fid, '\tM2 (vdim vin2 net1 net1) %s w=Wn12 l=Ln12\n', nch);
        fprintf(fid, '\tM3 (vdip vCLK VDD VDD) %s w=Wp34 l=Lp34\n', pch);
        fprintf(fid, '\tM4 (vdim vCLK VDD VDD) %s w=Wp34 l=Lp34\n', pch);
        fprintf(fid, '\tM5 (net1 vCLK VSS VSS) %s w=Wn5 l=Ln5\n', nch);
        fprintf(fid, '\n');
        fprintf(fid, '\tM6 (vout1 vout2 VSS VSS) %s w=Wn67 l=Ln67\n', nch);
        fprintf(fid, '\tM7 (vout2 vout1 VSS VSS) %s w=Wn67 l=Ln67\n', nch);
        fprintf(fid, '\tM8 (vout1 vdip VSS VSS) %s w=Wn89 l=Ln89\n', nch);
        fprintf(fid, '\tM9 (vout2 vdim VSS VSS) %s w=Wn89 l=Ln89\n', nch);
        fprintf(fid, '\tM10 (vout1 vout2 vcsp vcsp) %s w=Wp1011 l=Lp1011\n', pch);
        fprintf(fid, '\tM11 (vout2 vout1 vcsm vcsm) %s w=Wp1011 l=Lp1011\n', pch);
        fprintf(fid, '\tM12 (vcsp vdip VSS VSS) %s w=Wn1213 l=Ln1213\n', nch);
        fprintf(fid, '\tM13 (vcsm vdim VSS VSS) %s w=Wn1213 l=Ln1213\n', nch);
        fprintf(fid, '\tM14 (vcsp vdip VDD VDD) %s w=Wp1415 l=Lp1415\n', pch);
        fprintf(fid, '\tM15 (vcsm vdim VDD VDD) %s w=Wp1415 l=Lp1415\n', pch);
        fprintf(fid, '\n');
        if CAP_DUMMY
            fprintf(fid, '\t// dummy capacitive load at vout2\n');
            fprintf(fid, '\tCdummy (vout2 VSS) capacitor c=%s\n', num2spectre(soft_cell.Cout - soft_cell.inherent_Cout));
            fprintf(fid, '\n');
        end
    end
end
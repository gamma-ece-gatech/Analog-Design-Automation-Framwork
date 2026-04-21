function port_string = netlist_rdac_cell(soft_cell, fid)
    % This function generates the spectre netlist for different topologies
    % of a RdacClass object and prints that netlist into the file specified
    % by fid. The soft cell instance is converted into a subckt.

    % Inputs:
    %   soft_cell: SoftCellClass obj to netlist
    %   fid: fileID for file we wish to print this netlist into

    % Outputs:
    %   port_string [str]: a string that lists the subckt ports

    % extract information from soft cell of interest
    chart = num2spectre_chart(soft_cell.chart);
    topology = chart.topology;

    if contains(topology, "thermometer RDAC")
        % get port names
        if soft_cell.differential
            port_string = "(vin1p vin1m";
            for n = 2:1:soft_cell.N 
                port_string = sprintf("%s vin%dp vin%dm", port_string, n, n);
            end
            port_string = port_string + " vout1p vout1m VDD VSS)";
        else
            port_string = "(vin1 ";
            for n = 2:1:soft_cell.N 
                port_string = sprintf("%s vin%d", port_string, n);
            end
            port_string = port_string + " vout1 VDD VSS)";
        end

        % instantiate subckt
        fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);

        % add parameters
        fprintf(fid, "\tparameters Ru=" + chart.Ru + "\n\n");

        % generate netlist
        fprintf(fid, '\t// ideal reference voltages\n');
        fprintf(fid, '\tVrefp (vrefp VSS) vsource dc=VDD\n');
        fprintf(fid, '\tVrefm (vrefm VSS) vsource dc=VSS\n');
        fprintf(fid, '\n');
        fprintf(fid, '\t// RDAC input branches\n');
        for b = 1:1:soft_cell.N
            if soft_cell.differential
                fprintf(fid, '\tW%dpp (vrefp vx%dp vin%dp VSS) relay vt1=(VDD/2-1m) vt2=(VDD/2+1m) ropen=1T rclosed=1.0\n', b, b, b);
                fprintf(fid, '\tW%dmp (vrefm vx%dp vin%dm VSS) relay vt1=(VDD/2-1m) vt2=(VDD/2+1m) ropen=1T rclosed=1.0\n', b, b, b);
                fprintf(fid, '\tR0%dp (vx%dp vout1p) resistor r=Ru c=0\n', b, b);
                fprintf(fid, '\tW%dpm (vrefp vx%dm vin%dm VSS) relay vt1=(VDD/2-1m) vt2=(VDD/2+1m) ropen=1T rclosed=1.0\n', b, b, b);
                fprintf(fid, '\tW%dmm (vrefm vx%dm vin%dp VSS) relay vt1=(VDD/2-1m) vt2=(VDD/2+1m) ropen=1T rclosed=1.0\n', b, b, b);
                fprintf(fid, '\tR0%dm (vx%dm vout1m) resistor r=Ru c=0\n\n', b, b);
            else
                fprintf(fid, '\tW%dp (vrefp vx%d vin%dp VSS) relay vt1=(VDD/2-1m) vt2=(VDD/2+1m) ropen=1T rclosed=1.0\n', b, b, b);
                fprintf(fid, '\tW%dm (vrefm vx%d vin%dm VSS) relay vt1=(VDD/2-1m) vt2=(VDD/2+1m) ropen=1T rclosed=1.0\n', b, b, b);
                fprintf(fid, '\tR0%d (vx%d vout1) resistor r=Ru c=0\n\n', b, b);
            end
        end
    end
end
function port_string = netlist_PassiveAv_cell(soft_cell, fid)
    % This function generates the spectre netlist for different topologies
    % of a PassiveAvClass object and prints that netlist into the file specified
    % by fid. The soft cell instance is converted into a subckt.

    % Inputs:
    %   soft_cell: SoftCellClass obj to netlist
    %   fid: fileID for file we wish to print this netlist into

    % Outputs:
    %   port_string [str]: a string that lists the subckt ports

    % extract information from soft cell of interest
    chart = num2spectre_chart(soft_cell.chart);
    topology = chart.topology;

    % instantiate subckt
    if matches(topology, "capacitive divider")
        % add parameters
        parameters_string = "\tparameters C1=" + chart.C1 + " C2=" + chart.C2 + "\n\n";

        if soft_cell.differential 
            % instantiate subckt
            port_string = "(vin1p vin1m vout1p vout1m VSS)";
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// capacitive divider netlist\n');
            if soft_cell.Av > 0 % positive gain
                fprintf(fid, '\tC1p (vin1p vout1p) capacitor c=C1\n');
                fprintf(fid, '\tC1m (vin1m vout1m) capacitor c=C1\n');
                fprintf(fid, '\tC2p (vout1p VSS) capacitor c=C2\n');
                fprintf(fid, '\tC2m (vout1m VSS) capacitor c=C2\n');
            else % negative gain
                fprintf(fid, '\tC1p (vin1p vout1m) capacitor c=C1\n');
                fprintf(fid, '\tC1m (vin1m vout1p) capacitor c=C1\n');
                fprintf(fid, '\tC2p (vout1m VSS) capacitor c=C2\n');
                fprintf(fid, '\tC2m (vout1p VSS) capacitor c=C2\n');
            end
            fprintf(fid, '\n');
        else
            if soft_cell.Av < 0 % negative gain
                error('ERROR: Only fully differential passive Av cells can have negative gain! %s netlisting canceled.\n', soft_cell.unique_name);
            end

            % instantiate subckt
            port_string = "(vin1 vout1 VSS)";
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// capacitive divider netlist\n');
            fprintf(fid, '\tC1 (vin1 vout1) capacitor c=C1\n');
            fprintf(fid, '\tC2 (vout1 VSS) capacitor c=C2\n');
            fprintf(fid, '\n');
        end

    elseif contains(topology, "resistive divider")
        % add parameters
        if isfield(chart, 'Cs')
            parameters_string = "\tparameters R1=" + chart.R1 + " R2=" + chart.R2 + " Cs=" + chart.Cs + "\n\n";
            Cs_flag = 1;
        else
            parameters_string = "\tparameters R1=" + chart.R1 + " R2=" + chart.R2 + "\n\n";
            Cs_flag = 0;
        end

        if soft_cell.differential 
            % instantiate subckt
            port_string = "(vin1p vin1m vout1p vout1m VSS)";
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// resistive divider netlist\n');
            if soft_cell.Av > 0 % positive gain
                fprintf(fid, '\tR1p (vin1p vout1p) resistor r=R1 c=0\n');
                fprintf(fid, '\tR1m (vin1m vout1m) resistor r=R1 c=0\n');
                fprintf(fid, '\tR2p (vout1p VSS) resistor r=R2 c=0\n');
                fprintf(fid, '\tR2m (vout1m VSS) resistor r=R2 c=0\n');
                if Cs_flag
                    fprintf(fid, '\tCsp (vin1p vout1p) capacitor c=Cs\n');
                    fprintf(fid, '\tCsm (vin1m vout1m) capacitor c=Cs\n');
                end
            else % negative gain
                fprintf(fid, '\tR1p (vin1p vout1m) resistor r=R1 c=0\n');
                fprintf(fid, '\tR1m (vin1m vout1p) resistor r=R1 c=0\n');
                fprintf(fid, '\tR2p (vout1m VSS) resistor r=R2 c=0\n');
                fprintf(fid, '\tR2m (vout1p VSS) resistor r=R2 c=0\n');
                if Cs_flag
                    fprintf(fid, '\tCsp (vin1p vout1m) capacitor c=Cs\n');
                    fprintf(fid, '\tCsm (vin1m vout1p) capacitor c=Cs\n');
                end
            end
            fprintf(fid, '\n');
        else
            if soft_cell.Av < 0 % negative gain
                error('ERROR: Only fully differential passive Av cells can have negative gain! %s netlisting canceled.\n', soft_cell.unique_name);
            end

            % instantiate subckt
            port_string = "(vin1 vout1 VSS)";
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// resistive divider netlist\n');
            fprintf(fid, '\tR1 (vin1 vout1) resistor r=R1 c=0\n');
            fprintf(fid, '\tR2 (vout1 VSS) resistor r=R2 c=0\n');
            if Cs_flag
                fprintf(fid, '\tCs (vin1 vout1) capacitor c=Cs\n');
            end
            fprintf(fid, '\n');
        end
    end
end
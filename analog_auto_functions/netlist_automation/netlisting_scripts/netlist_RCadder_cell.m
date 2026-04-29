function port_string = netlist_RCadder_cell(soft_cell, fid)
    % This function generates the spectre netlist for different topologies
    % of a RC adder-type SumClass object and prints that netlist into the 
    % file specified by fid. The soft cell instance is converted into a subckt.

    % NOTE: This function generates the netlist for R adders, C adders, or
    % RC adders within the general superclass SumClass.

    % Inputs:
    %   soft_cell: SoftCellClass obj to netlist
    %   fid: fileID for file we wish to print this netlist into

    % Outputs:
    %   port_string [str]: a string that lists the subckt ports

    % extract information from soft cell of interest
    chart = num2spectre_chart(soft_cell.chart);
    topology = chart.topology;
    port_string = "";
        
    % instantiate subckt
    if matches(topology, "capacitive adder")
        % add parameters
        parameters_string = "\tparameters C1=" + chart.C1 + " C2=" + chart.C2 + "\n\n";
        
        if soft_cell.differential
            % instantiate subckt
            port_string = "(vin1p vin1m vin2p vin2m vout1p vout1m)";
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// capacitive adder netlist\n');
            fprintf(fid, '\tC1p (vin1p vout1p) capacitor c=C1\n');
            fprintf(fid, '\tC1m (vin1m vout1m) capacitor c=C1\n');
            if soft_cell.Av(2) > 0
                fprintf(fid, '\tC2p (vin2p vout1p) capacitor c=C2\n');
                fprintf(fid, '\tC2m (vin2m vout1m) capacitor c=C2\n');
            else
                fprintf(fid, '\tC2p (vin2p vout1m) capacitor c=C2\n');
                fprintf(fid, '\tC2m (vin2m vout1p) capacitor c=C2\n');
            end
            fprintf(fid, '\n');
        else
            if soft_cell.Av(2) < 0 % negative gain
                error('ERROR: Only fully differential summation cells can perform subtraction! %s netlisting canceled.\n', soft_cell.unique_name);
            end

            % instantiate subckt
            port_string = sprintf("(vin1 vin2 vout1)");
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// capacitive adder netlist\n');
            fprintf(fid, '\tC1 (vin1 vout1) capacitor c=C1\n');
            fprintf(fid, '\tC2 (vin2 vout1) capacitor c=C2\n');
            fprintf(fid, '\n');
        end
        
    elseif matches(topology, "resistive adder")
        % add parameters
        parameters_string = "\tparameters R1=" + chart.R1 + " R2=" + chart.R2 + "\n\n";

        if soft_cell.differential
            % instantiate subckt
            port_string = "(vin1p vin1m vin2p vin2m vout1p vout1m)";
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// resisitive adder netlist\n');
            fprintf(fid, '\tR1p (vin1p vout1p) resistor r=R1 c=0\n');
            fprintf(fid, '\tR1m (vin1m vout1m) resistor r=R1 c=0\n');
            if soft_cell.Ai(2) > 0
                fprintf(fid, '\tR2p (vin2p vout1p) resistor r=R2 c=0\n');
                fprintf(fid, '\tR2m (vin2m vout1m) resistor r=R2 c=0\n');
            else
                fprintf(fid, '\tR2p (vin2p vout1m) resistor r=R2 c=0\n');
                fprintf(fid, '\tR2m (vin2m vout1p) resistor r=R2 c=0\n');
            end
            fprintf(fid, '\n');
        else
            if soft_cell.Ai(2) < 0 % negative gain
                error('ERROR: Only fully differential summation cells can perform subtraction! %s netlisting canceled.\n', soft_cell.unique_name);
            end

            % instantiate subckt
            port_string = sprintf("(vin1 vin2 vout1)");
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string);
    
            % generate netlist
            fprintf(fid, '\t// resisitive adder netlist\n');
            fprintf(fid, '\tR1 (vin1 vout1) resistor r=R1 c=0\n');
            fprintf(fid, '\tR2 (vin2 vout1) resistor r=R2 c=0\n');
            fprintf(fid, '\n');
        end

    elseif contains(topology, "RC adder")
        % add parameters
        parameters_string = "\tparameters";

        in_count = length(soft_cell.Av);
        for i = 1:1:in_count
            if soft_cell.R(i) ~= Inf
                parameters_string = sprintf("%s R%d=%s", parameters_string, i, num2spectre(soft_cell.R(i)));
            end
            if soft_cell.C(i) ~= 0
                parameters_string = sprintf("%s C%d=%s", parameters_string, i, num2spectre(soft_cell.C(i)));
            end
        end
        CLflag = 0; RLflag = 0;
        if contains(topology, "loaded")
            if soft_cell.RL ~= Inf
                parameters_string = parameters_string + " RL=" + num2spectre(soft_cell.RL);
                RLflag = 1;
            end
            if soft_cell.CL ~= 0
                parameters_string = parameters_string + " CL=" + num2spectre(soft_cell.CL);
                CLflag = 1;
            end
        end

        if soft_cell.differential
            % instantiate subckt
            port_string = "(";
            for i = 1:1:in_count
                new_chunk = sprintf("vin%dp vin%dm ", i, i);
                port_string = port_string + new_chunk;
            end
            port_string = port_string + "vout1p vout1m)";
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string + "\n\n");
            
            % generate netlist
            fprintf(fid, '\t//%d input RC adder netlist\n', in_count);
    
            for n = 1:1:in_count
                if soft_cell.R(n) ~= Inf
                    if soft_cell.Av(n) > 0
                        fprintf(fid, '\tR%dp (vin%dp vout1p) resistor r=R%d c=0\n', n, n, n);
                        fprintf(fid, '\tR%dm (vin%dm vout1m) resistor r=R%d c=0\n', n, n, n);
                    else
                        fprintf(fid, '\tR%dp (vin%dp vout1m) resistor r=R%d c=0\n', n, n, n);
                        fprintf(fid, '\tR%dm (vin%dm vout1p) resistor r=R%d c=0\n', n, n, n);
                    end
                end
                if soft_cell.C(n) ~= 0
                    if soft_cell.Av(n) > 0
                        fprintf(fid, '\tC%dp (vin%dp vout1p) capacitor c=C%d\n', n, n, n);
                        fprintf(fid, '\tC%dm (vin%dm vout1m) capacitor c=C%d\n', n, n, n);
                    else
                        fprintf(fid, '\tC%dp (vin%dp vout1m) capacitor c=C%d\n', n, n, n);
                        fprintf(fid, '\tC%dm (vin%dm vout1p) capacitor c=C%d\n', n, n, n);
                    end
                end
            end
            
            % add load
            if CLflag
                fprintf(fid, '\tCL (vout1p vout1m) capacitor c=CL/2\n');
            end
            if RLflag
                fprintf(fid, '\tRL (vout1p vout1m) resistor r=2*RL c=0\n');
            end
            fprintf(fid, '\n');
        else
            if ((soft_cell.Av(2) < 0)) % negative gain
                error('ERROR: Only fully differential summation cells can perform subtraction! %s netlisting canceled.\n', soft_cell.unique_name);
            end

            % instantiate subckt
            port_string = "(";
            for i = 1:1:in_count
                new_chunk = sprintf("vin%d ", i);
                port_string = port_string + new_chunk;
            end
            port_string = sprintf("%svout1 VSS)", port_string);
            fprintf(fid, 'subckt %s %s\n', soft_cell.unique_name, port_string);
            fprintf(fid, parameters_string + "\n\n");
            
            % generate netlist
            fprintf(fid, '\t//%d input RC adder netlist\n', in_count);
    
            for n = 1:1:in_count
                if soft_cell.R(n) ~= Inf
                    fprintf(fid, '\tR%d (vin%d vout1) resistor r=R%d c=0\n', n, n, n);
                end
                if soft_cell.C(n) ~= 0
                    fprintf(fid, '\tC%d (vin%d vout1) capacitor c=C%d\n', n, n, n);
                end
            end

            % add load
            if CLflag
                fprintf(fid, '\tCL (vout1 VSS) capacitor c=CL\n');
            end
            if RLflag
                fprintf(fid, '\tRL (vout1 VSS) resistor r=RL c=0\n');
            end
            fprintf(fid, '\n');
        end
    end
end
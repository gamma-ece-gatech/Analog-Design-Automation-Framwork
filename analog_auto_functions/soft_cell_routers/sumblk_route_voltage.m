function sum = sumblk_route_voltage(unique_name, opstring, weight1, weight2, Coptimal, in1, in1_num, in2, in2_num, out, out_num, path)
    % This function is a wrapper for the 'sumblk' function that also routes
    % the associated soft cells in Simulink accordingly using a sum block.
    % Currently handles two inputs maximum. Second input is either added to
    % or subtracted from the first input.

    % This sumblk router specifically adds two voltages to produce a
    % voltage sum. The summation may be weighed with weight1 & weight2. 
    
    % The function connect() must be called sometime after all calls of
    % sumblk_route() in order to finish routing the tf models.

    % Inputs:
    %   unique_name [str]: a string defining a unique name for the system
    %   opstring [str]: string or char control variable that determines whether addition
    %       or substraction is performed between inputs.
    %       "+" = addition; "-" = subtraction
    %   in1: SoftCellClass obj feeding 1st input
    %   in1_num [int]: relevant output number/port number of the first input
    %   weight1 [num]: relative weight of input 1 w.r.t. input 2
    %   in2: SoftCellClass obj feeding 2nd input
    %   in2_num [int]: relevant output number/port number of the second input
    %   weight2 [num]: relative weight of input 2 w.r.t. input 1
    %   out: SoftCellClass obj receiving sum output
    %   out_num [int]: relevant input number/port number of the output
    %   path [str]: Simulink destination path
    %
    % Outputs:
    %   sum: SoftCellClass obj that stores
    %       sum_sys: tf model object representing transfer function
    %       block_path: path/name of the associated Simulink block  

    % operation can only be "+" or "-"
    if ~(matches(opstring, "+") || matches(opstring, "-"))            
        error("ERROR: sum block %s only performs operation ''+'' or ''-''!\nProgram aborting!\n", unique_name);
    end

    % signal type can only be voltage
    signal_type = in1.output_type(in1_num);
    if ~(matches(signal_type, "voltage"))      
        error("ERROR: sum block %s only takes voltage input signal type!\nProgram aborting!\n", unique_name);
    end
    
    % check that inputs 1 & 2 are same signal type
    if ~matches(signal_type, in2.output_type(in2_num))
        error("ERROR: sum block %s inputs must be of the same signal type (voltage)!\nProgram aborting!\n", unique_name);
    end

    % check that inputs and outputs are the same signal type
    if ~matches(signal_type, out.input_type(out_num))
        error("ERROR: sum block %s is feeding a non-voltage output port!\nProgram aborting!\n", unique_name);
    end

    % generate string expresion for sumblk()
    input1_route = in1.tf.OutputName{in1_num};
    input2_route = in2.tf.OutputName{in2_num};
    output_route = out.tf.InputName{out_num};
        
    sumblk_expression = output_route + " = " + input1_route + " " + opstring + " " + input2_route;
    sum_tf = sumblk(sumblk_expression);

    % creates sum block
    differential = out.differential;
    sum = VoltageSumClass(unique_name, sum_tf, opstring, weight1, weight2, Coptimal, differential, path);

    % routing the sum block in Simulink  
    input1_port = in1.unique_name  + "/" + num2str(in1_num);
    input2_port = in2.unique_name  + "/" + num2str(in2_num);
    output_port = out.unique_name  + "/" + num2str(out_num);
    add_line(path, input1_port, unique_name + "/1");
    add_line(path, input2_port, unique_name + "/2");
    add_line(path, unique_name + "/1", output_port);

    % load cells with the resistances
    sum_Rout = sum.get_Rout; 
    sum_Rin1 = sum.get_Rin(1); 
    sum_Rin2 = sum.get_Rin(2);
    out_Rin = out.get_Rin(out_num); 
    in1_Rout = in1.get_Rout(in1_num); 
    in2_Rout = in2.get_Rout(in2_num);
    
    % load adjacent cells with sum's impedances
    in1.load_Rout(sum_Rin1, in1_num);
    in2.load_Rout(sum_Rin2, in2_num);
    out.load_Rin(sum_Rout, out_num);

    % load sum's cells with adjacent impedances
    sum.load_Rout(out_Rin);
    sum.load_Rin(in1_Rout, 1);
    sum.load_Rin(in2_Rout, 2);

    % load cells with capacitances
    % load sum's cells with adjacent impedances
    in1_Cout = in1.get_Cout(in1_num); 
    in2_Cout = in2.get_Cout(in2_num); 
    out_Cin = out.get_Cin(out_num);
    sum.load_Cout(out_Cin);
    sum.load_Cin(in1_Cout, 1);
    sum.load_Cin(in2_Cout, 2);
    
    % load adjacent cells with sum's impedances
    % this must be done after sum is loaded because Rin/Rout are
    % dependent on each other for the current sumblk

    % recalculate Cin/Cout without just-added Cp
    sum_Cout = sum.get_Cout - out_Cin; 
    sum_Cin1 = sum.get_Cin(1) - in1_Cout; 
    sum_Cin2 = sum.get_Cin(2) - in2_Cout;
    in1.load_Cout(sum_Cin1, in1_num);
    in2.load_Cout(sum_Cin2, in2_num);
    out.load_Cin(sum_Cout, out_num);

    if matches(class(out), 'integCoClass') % SPECIAL CASE --> POLES ARE DUE TO "INTEGRATORS"
        % integrator cell already models Cout loading

        % remove extraneous output pole from in if it already exists
        sum.unload_Cout;
    end

    % make sure the node impedance is updated for all cells sourced by in
    dest1 = in1.dst_blocks{in1_num};
    if ~isempty(dest1)
        dest1_num = length(dest1.block);
        for g = 1:1:dest1_num % immediently exit if dst_blocks is empty
            dest1_cell = dest1.block{g};
            dest1_cell.load_Rin(sum_Rin1, dest1.port(g));
            dest1_cell.load_Cin(sum_Cin1, dest1.port(g));
        end
    end
    dest2 = in2.dst_blocks{in2_num};
    if ~isempty(dest2)
        dest2_num = length(dest2.block);
        for g = 1:1:dest2_num % immediently exit if dst_blocks is empty
            dest2_cell = dest2.block{g};
            dest2_cell.load_Rin(sum_Rin2, dest2.port(g));
            dest2_cell.load_Cin(sum_Cin2, dest2.port(g));
        end
    end

    % match common-mode voltages
    % match common-mode voltages for input port 1
    in1_level = in1.VOCM(in1_num);
    sum_in1_level = sum.VICM(1);
    if (in1_level ~= sum_in1_level) && ~(isnan(in1_level) && isnan(sum_in1_level))
        if isnan(in1_level)
            % input 1 VOCM undefined; set it to sum VICM(1)
            in1.set_VOCM(sum_in1_level, 1);
        elseif isnan(sum_in1_level)
            % sum VICM(1) undefined; set it to input 1 VOCM
            sum.set_VICM(in1_level, 1);
        end
        % if they are both unset, do nothing
    end

    % match common-mode voltages for input port 2
    in2_level = in2.VOCM(in2_num);
    sum_in2_level = sum.VICM(2);
    if (in2_level ~= sum_in2_level) && ~(isnan(in2_level) && isnan(sum_in2_level))
        if isnan(in2_level)
            % input 2 VOCM undefined; set it to sum VICM(2)
            in2.set_VOCM(sum_in2_level, 1);
        elseif isnan(sum_in2_level)
            % sum VICM(2) undefined; set it to input 2 VOCM
            sum.set_VICM(in2_level, 2);
        end
        % if they are both unset, do nothing
    end

    % match common-mode voltages for output port
    out_level = out.VICM(out_num);
    sum_out_level = sum.VOCM;
    if (out_level ~= sum_out_level) && ~(isnan(out_level) && isnan(sum_out_level))
        if isnan(out_level)
            % output VICM undefined; set it to sum VOCM
            out.set_VICM(sum_out_level, 1);
        elseif isnan(sum_out_level)
            % sum VOCM undefined; set it to output VICM
            sum.set_VOCM(out_level, 1);
        end
        % if they are both unset, do nothing
    end

    % add sum to dst_blocks of in1 & in2
    in1.dst_blocks{in1_num}.block = [in1.dst_blocks{in1_num}.block, {sum}];
    in1.dst_blocks{in1_num}.port = [in1.dst_blocks{in1_num}.port, 1];
    in2.dst_blocks{in2_num}.block = [in2.dst_blocks{in2_num}.block, {sum}];
    in2.dst_blocks{in2_num}.port = [in2.dst_blocks{in2_num}.port, 2];

    % add sum to the src_blocks of out
    out.src_blocks{out_num}.block = [out.src_blocks{out_num}.block, {sum}];
    out.src_blocks{out_num}.port = [out.src_blocks{out_num}.port, 1];

    % add in1, in2, and out to src_blocks & dst_blocks of sum
    sum.src_blocks{1}.block = [sum.src_blocks{1}.block, {in1}];
    sum.src_blocks{1}.port = [sum.src_blocks{1}.port, in1_num];
    sum.src_blocks{2}.block = [sum.src_blocks{2}.block, {in2}];
    sum.src_blocks{2}.port = [sum.src_blocks{2}.port, in2_num];
    sum.dst_blocks{1}.block = [sum.dst_blocks{1}.block, {out}];
    sum.dst_blocks{1}.port = [sum.dst_blocks{1}.port, out_num];
end
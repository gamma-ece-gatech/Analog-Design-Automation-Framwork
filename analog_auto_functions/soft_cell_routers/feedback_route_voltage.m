function sum = feedback_route_voltage(unique_name, opstring, weight1, weight2, Coptimal, in, in_num, fb, fb_num, error, error_num, out, out_num, loop_cells, path)
    % This function is a wrapper for the sumblk function that routes the
    % specified loop cells into a feedback loop. This cell supports
    % voltage-signal type for the feedback sumblk.

    % The function connect() must be called sometime after all calls of
    % sumblk_route() in order to finish routing the tf models.

    % Inputs:
    %   unique_name [str]: a string defining a unique name for the system
    %   opstring [str]: string or char control variable that determines whether addition
    %       or substraction is performed between inputs.
    %       "+" = addition; "-" = subtraction
    %   weight1 [num]: relative weight of input w.r.t. feedback signal
    %   weight2 [num]: relative weight of feedback signal w.r.t. input
    %   in: SoftCellClass obj feeding input
    %   in_num [int]: relevant output number/port number of the input
    %   fb: SoftCellClass obj feeding feedback port
    %   fb_num [int]: relevant output number/port number of the feedback port
    %   error: SoftCellClass obj receiving error signal
    %   error_num [int]: relevant input number/port number of the error port
    %   out: SoftCellClass obj receiving sum output
    %   out_num [int]: relevant input number/port number of the output
    %   loop_cells [cell array]: array of all SoftCellClass objects in this feedback loop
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
    signal_type = in.output_type(in_num);
    if ~(matches(signal_type, "voltage"))      
        error("ERROR: sum block %s only takes voltage input signal type!\nProgram aborting!\n", unique_name);
    end
    
    % check that inputs 1 & 2 are same signal type
    if ~matches(signal_type, fb.output_type(fb_num))
        error("ERROR: sum block %s inputs must be of the same signal type (current)!\nProgram aborting!\n", unique_name);
    end

    % check that inputs and outputs are the same signal type
    if ~matches(signal_type, error.input_type(error_num))
        error("ERROR: sum block %s is feeding a non-voltage output port!\nProgram aborting!\n", unique_name);
    end

    % generate string expresion for sumblk()
    in_route = in.tf.OutputName{in_num};
    fb_route = fb.tf.OutputName{fb_num};
    error_route = error.tf.InputName{error_num};
    out_route = out.tf.OutputName{out_num};
        
    sumblk_expression = error_route + " = " + in_route + " " + opstring + " " + fb_route;
    sum_tf = sumblk(sumblk_expression);

    % creates sum block
    sum = VoltageSumFBClass(unique_name, sum_tf, opstring, weight1, weight2, Coptimal, path);
    
    % check for unity-gain feedback configuration
    % if matches(fb_route, out_route)
    %     sum.unity_gain_FB = 1;
    % end

    % routing the sum block in Simulink  
    in_port = in.unique_name  + "/" + num2str(in_num);
    fb_port = fb.unique_name  + "/" + num2str(fb_num);
    error_port = error.unique_name  + "/" + num2str(error_num);
    add_line(path, in_port, unique_name + "/1");
    add_line(path, fb_port, unique_name + "/2");
    add_line(path, unique_name + "/1", error_port);

    % load cells with the resistances
    sum_Rout = sum.get_Rout; 
    sum_Rin1 = sum.get_Rin(1); 
    sum_Rin2 = sum.get_Rin(2);
    error_Rin = error.get_Rin(error_num); 
    in_Rout = in.get_Rout(in_num); 
    fb_Rout = fb.get_Rout(fb_num);
    
    % load adjacent cells with sum's impedances
    in.load_Rout(sum_Rin1, in_num);
    fb.load_Rout(sum_Rin2, fb_num);
    error.load_Rin(sum_Rout, error_num);

    % load sum's cells with adjacent impedances
    sum.load_Rout(error_Rin);
    sum.load_Rin(in_Rout, 1);
    sum.load_Rin(fb_Rout, 2);

    % load cells with capacitances
    % load sum's cells with adjacent impedances
    in_Cout = in.get_Cout(in_num); 
    fb_Cout = fb.get_Cout(fb_num); 
    error_Cin = error.get_Cin(error_num);
    sum.load_Cout(error_Cin);
    sum.load_Cin(in_Cout, 1);
    sum.load_Cin(fb_Cout, 2);
    
    % load adjacent cells with sum's impedances
    % this must be done after sum is loaded because Cin/Cout are
    % dependent on each other for the current sumblk

    % recalculate Cin/Cout without Cp
    sum_Cout = sum.get_Cout - error_Cin; 
    sum_Cin1 = sum.get_Cin(1) - in_Cout; 
    sum_Cin2 = sum.get_Cin(2) - fb_Cout;
    in.load_Cout(sum_Cin1, in_num);
    fb.load_Cout(sum_Cin2, fb_num);
    error.load_Cin(sum_Cout, error_num);

    if matches(class(out), 'integCoClass') % SPECIAL CASE --> POLES ARE DUE TO "INTEGRATORS"
        % integrator cell already models Cout loading

        % remove extraneous output pole from in if it already exists
        sum.unload_Cout;
    end

    % match common-mode voltages
    % match common-mode voltages for input port 1
    in_level = in.VOCM(in_num);
    sum_in_level = sum.VICM(1);
    if (in_level ~= sum_in_level) && ~(isnan(in_level) && isnan(sum_in_level))
        if isnan(in_level)
            % input 1 VOCM undefined; set it to sum VICM(1)
            in.set_VOCM(sum_in_level, 1);
        elseif isnan(sum_in_level)
            % sum VICM(1) undefined; set it to input 1 VOCM
            sum.set_VICM(in_level, 1);
        end
        % if they are both unset, do nothing
    end

    % match common-mode voltages for input port 2
    fb_level = fb.VOCM(fb_num);
    sum_fb_level = sum.VICM(2);
    if (fb_level ~= sum_fb_level) && ~(isnan(fb_level) && isnan(sum_fb_level))
        if isnan(fb_level)
            % input 2 VOCM undefined; set it to sum VICM(2)
            fb.set_VOCM(sum_fb_level, 1);
        elseif isnan(sum_fb_level)
            % sum VICM(2) undefined; set it to input 2 VOCM
            sum.set_VICM(fb_level, 2);
        end
        % if they are both unset, do nothing
    end

    % match common-mode voltages for output port
    error_level = error.VICM(error_num);
    sum_error_level = sum.VOCM;
    if (error_level ~= sum_error_level) && ~(isnan(error_level) && isnan(sum_error_level))
        if isnan(error_level)
            % output VICM undefined; set it to sum VOCM
            error.set_VICM(sum_error_level, 1);
        elseif isnan(sum_error_level)
            % sum VOCM undefined; set it to output VICM
            sum.set_VOCM(error_level, 1);
        end
        % if they are both unset, do nothing
    end

    % add sum to dst_blocks of in & fb
    in.dst_blocks{in_num}.block = [in.dst_blocks{in_num}.block, {sum}];
    in.dst_blocks{in_num}.port = [in.dst_blocks{in_num}.port, 1];
    fb.dst_blocks{fb_num}.block = [fb.dst_blocks{fb_num}.block, {sum}];
    fb.dst_blocks{fb_num}.port = [fb.dst_blocks{fb_num}.port, 2];

    % add sum to the src_blocks of error
    error.src_blocks{error_num}.block = [error.src_blocks{error_num}.block, {sum}];
    error.src_blocks{error_num}.port = [error.src_blocks{error_num}.port, 1];

    % add in, fb, and error to src_blocks & dst_blocks of sum
    sum.src_blocks{1}.block = [sum.src_blocks{1}.block, {in}];
    sum.src_blocks{1}.port = [sum.src_blocks{1}.port, in_num];
    sum.src_blocks{2}.block = [sum.src_blocks{2}.block, {fb}];
    sum.src_blocks{2}.port = [sum.src_blocks{2}.port, fb_num];
    sum.dst_blocks{1}.block = [sum.dst_blocks{1}.block, {error}];
    sum.dst_blocks{1}.port = [sum.dst_blocks{1}.port, error_num];

    % mark all cells in loop
    % loop_cells{end + 1} = sum;
    cell_num = length(loop_cells);
    tf_array = cell(1, cell_num);
    for t = 1:1:cell_num
        tf_array{t} = loop_cells{t}.tf;
    end
    tf_array{cell_num + 1} = sum.tf;

    % calculate loop gain
    % add probe point at feedback loop output point
    H = connect(tf_array{:}, sum.tf.InputName{1}, out_route, out_route);
    return

    % get DC loop gain
    L = getLoopTransfer(H, out_route);
    [Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
    L_tf = tf(Lb, La);
    loopgain = dcgain(L_tf);
    sum.loopgain = [sum.loopgain, loopgain];

    % register that each cell in the loop is in feedback
    for t = 1:1:(cell_num)
        loop_cells{t}.feedback_sumblks.sumblk = [loop_cells{t}.feedback_sumblks.sumblk, {sum}];
        loop_cells{t}.feedback_sumblks.loopgain = [loop_cells{t}.feedback_sumblks.loopgain, loopgain];
        loop_cells{t}.feedback_sumblks.mixing_type = [loop_cells{t}.feedback_sumblks.mixing_type, "shunt"];
    end
    if matches(opstring, "+")
        error.feedback_sumblks.mixing_type(end) = "series";
    end
end
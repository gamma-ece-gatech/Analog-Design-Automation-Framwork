function sum = feedback_route_RC_loaded(unique_name, opstring, R1, C1, R2, C2, RL, CL, in, in_num, fb, fb_num, error, error_num, loop_cells, path)
    % This function is a wrapper for the sumblk function that routes the
    % specified loop cells into a feedback loop. This cell supports voltage
    % signals and is intended to be used in unity-gain feedback. The
    % feedback network will be an RC network specified by R2 & C2, while
    % the feedforward network will be an RC network specified by R1 & C1.

    % The function connect() must be called sometime after all calls of
    % sumblk_route() in order to finish routing the tf models.

    % NOTE: We allow the 1st input port to not exist yet, since it is not
    % necessary to close the loop. If it does not exist yet, let in = 0.

    % Inputs:
    %   unique_name [str]: a string defining a unique name for the system
    %   opstring [str]: string or char control variable that determines whether addition
    %       or substraction is performed between inputs.
    %       "+" = addition; "-" = subtraction
    %   R1, C1, R2, C2 [num]: the specified series resistances/capacitances
    %       between input ports 1 & 2 and the output port
    %   RL, CL [num]: intentional load impedance at output port
    %   in: SoftCellClass obj feeding input
    %   in_num [int]: relevant output number/port number of the input
    %   fb: SoftCellClass obj feeding feedback port
    %   fb_num [int]: relevant output number/port number of the feedback port
    %   error: SoftCellClass obj receiving error signal
    %   error_num [int]: relevant input number/port number of the error port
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

    if ~(in == 0)
        % signal type can only be voltage
        if ~(matches(in.output_type(in_num), "voltage"))      
            error("ERROR: sum block %s only takes voltage input signal type!\nProgram aborting!\n", unique_name);
        end
    end
    
    % check that inputs 1 & 2 are same signal type
    if ~matches(fb.output_type(fb_num), "voltage")
        error("ERROR: sum block %s only takes voltage input signal type!\nProgram aborting!\n", unique_name);
    end

    % check that inputs and outputs are the same signal type
    if ~matches(error.input_type(error_num), "voltage")
        error("ERROR: sum block %s is feeding a non-voltage output port!\nProgram aborting!\n", unique_name);
    end

    % generate string expresion for sumblk()
    if (in == 0)
        in_route = unique_name + "_in1";
    else
        in_route = in.tf.OutputName{in_num};
    end
    fb_route = fb.tf.OutputName{fb_num};
    error_route = error.tf.InputName{error_num};
        
    sumblk_expression = error_route + " = " + in_route + " " + opstring + " " + fb_route;
    sum_tf = sumblk(sumblk_expression);

    % creates sum block
    sum = LoadedRCnetSumFBClass(unique_name, sum_tf, opstring, R1, C1, R2, C2, RL, CL, path);
    sum.expression = sumblk_expression;

    % routing the sum block in Simulink  
    if ~(in == 0)
        in_port = in.unique_name  + "/" + num2str(in_num);
        add_line(path, in_port, unique_name + "/1");
    end
    fb_port = fb.unique_name  + "/" + num2str(fb_num);
    add_line(path, fb_port, unique_name + "/2");
    error_port = error.unique_name  + "/" + num2str(error_num);
    add_line(path, unique_name + "/1", error_port);

    % load cells with the resistances
    % load sum's cells with adjacent impedances
    % ignore sink impedances, as it is just a virtual probe into the system
    if ~(in == 0)
        in_Rout = in.get_Rout(in_num);
        if isa(in, 'SourceClass')
            in_Rout = Inf;
        end
        sum.load_Rin(in_Rout, 1);
    end
    error_Rin = error.get_Rin(error_num);
    if isa(error, 'SinkClass')
        error_Rin = Inf;
    end
    sum.load_Rout(error_Rin);
    fb_Rout = fb.get_Rout(fb_num);
    sum.load_Rin(fb_Rout, 2);

    % load adjacent cells with sum's impedances
    % this must be done after sum is loaded because Rin/Rout are
    % dependent on each other for the current sumblk

    % recalculate Rin/Rout without just-added Rp
    sum_Rout = extract_parallel(error_Rin, sum.get_Rout);
    error.load_Rin(sum_Rout, error_num);
    if ~(in == 0)
        sum_Rin = extract_parallel(in_Rout, sum.get_Rin(1));
        in.load_Rout(sum_Rin, in_num);
    end
    sum_Rfb = extract_parallel(fb_Rout, sum.get_Rin(2));
    fb.load_Rout(sum_Rfb, fb_num);
    
    % load cells with capacitances
    % load sum's cells with adjacent impedances
    if ~(in == 0)
        in_Cout = in.get_Cout(in_num); 
        sum.load_Cin(in_Cout, 1);
    end
    fb_Cout = fb.get_Cout(fb_num); 
    sum.load_Cin(fb_Cout, 2);
    error_Cin = error.get_Cin(error_num);
    sum.load_Cout(error_Cin);

    % load adjacent cells with sum's impedances
    % this must be done after sum is loaded because Cin/Cout are
    % dependent on each other for the current sumblk

    % recalculate Cin/Cout without Cp
    sum_Cout = sum.get_Cout - error_Cin;
    error.load_Cin(sum_Cout, error_num);
    if ~(in == 0)
        sum_Cin = sum.get_Cin(1) - in_Cout; 
        in.load_Cout(sum_Cin, in_num);
    end
    sum_Cfb = sum.get_Cin(2) - fb_Cout;
    fb.load_Cout(sum_Cfb, fb_num);

    if matches(class(out), 'integCoClass') % SPECIAL CASE --> POLES ARE DUE TO "INTEGRATORS"
        % integrator cell already models Cout loading

        % remove extraneous output pole from in if it already exists
        sum.unload_Cout;
    end

    % make sure the node impedance is updated for all cells sourced by in
    if ~(in == 0)
        dest_in = in.dst_blocks{in_num};
        if ~isempty(dest_in)
            dest_in_num = length(dest_in.block);
            for g = 1:1:dest_in_num % immediently exit if dst_blocks is empty
                dest_in_cell = dest_in.block{g};
                dest_in_cell.load_Rin(sum_Rin, dest_in.port(g));
                dest_in_cell.load_Cin(sum_Cin, dest_in.port(g));
            end
        end
    end
    dest_fb = fb.dst_blocks{fb_num};
    if ~isempty(dest_fb)
        dest_fb_num = length(dest_fb.block);
        for g = 1:1:dest_fb_num % immediently exit if dst_blocks is empty
            dest_fb_cell = dest_fb.block{g};
            dest_fb_cell.load_Rin(sum_Rfb, dest_fb.port(g));
            dest_fb_cell.load_Cin(sum_Cfb, dest_fb.port(g));
        end
    end

    % match common-mode voltages
    % match common-mode voltages for input port 1
    if ~(in == 0)
        in_level = in.VOCM(in_num);
        sum_in_level = sum.VICM(1);
        if (in_level ~= sum_in_level) && ~(isnan(in_level) && isnan(sum_in_level))
            if isnan(in_level)
                % input 1 VOCM undefined; set it to sum VICM(1)
                in.set_VOCM(sum_in_level, in_num);
            elseif isnan(sum_in_level)
                % sum VICM(1) undefined; set it to input 1 VOCM
                sum.set_VICM(in_level, 1);
            end
            % if they are both unset, do nothing
        end
    end

    % match common-mode voltages for input port 2
    fb_level = fb.VOCM(fb_num);
    sum_fb_level = sum.VICM(2);
    if (fb_level ~= sum_fb_level) && ~(isnan(fb_level) && isnan(sum_fb_level))
        if isnan(fb_level)
            % input 2 VOCM undefined; set it to sum VICM(2)
            fb.set_VOCM(sum_fb_level, fb_num);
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
            error.set_VICM(sum_error_level, error_num);
        elseif isnan(sum_error_level)
            % sum VOCM undefined; set it to output VICM
            sum.set_VOCM(error_level, 1);
        end
        % if they are both unset, do nothing
    end

    % add sum to dst_blocks of in & fb & vice-versa
    if ~(in == 0)
        in.dst_blocks{in_num}.block = [in.dst_blocks{in_num}.block, {sum}];
        in.dst_blocks{in_num}.port = [in.dst_blocks{in_num}.port, 1];
        sum.src_blocks{1}.block = [sum.src_blocks{1}.block, {in}];
        sum.src_blocks{1}.port = [sum.src_blocks{1}.port, in_num];
    end
    fb.dst_blocks{fb_num}.block = [fb.dst_blocks{fb_num}.block, {sum}];
    fb.dst_blocks{fb_num}.port = [fb.dst_blocks{fb_num}.port, 2];
    sum.src_blocks{2}.block = [sum.src_blocks{2}.block, {fb}];
    sum.src_blocks{2}.port = [sum.src_blocks{2}.port, fb_num];

    % add sum to the src_blocks of error & vice-versa
    error.src_blocks{error_num}.block = [error.src_blocks{error_num}.block, {sum}];
    error.src_blocks{error_num}.port = [error.src_blocks{error_num}.port, 1];
    sum.dst_blocks{1}.block = [sum.dst_blocks{1}.block, {error}];
    sum.dst_blocks{1}.port = [sum.dst_blocks{1}.port, error_num];

    % mark all cells in loop except for sumblk
    % loop_cells{end + 1} = sum;
    cell_num = length(loop_cells);
    tf_array = cell(1, cell_num);
    for t = 1:1:(cell_num)
        tf_array{t} = loop_cells{t}.tf;
    end
    % sum.feedback_sumblks{1} = sum;
    tf_array{cell_num + 1} = sum.tf;

    % calculate loop gain
    % add probe point at feedback loop output point
    H = connect(tf_array{:}, sum.tf.InputName{1}, fb_route, fb_route);
    % [Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
    % H_tf = tf(Hb, Ha);

    % get DC loop gain
    L = getLoopTransfer(H, fb_route);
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
function feedback_route_RC_add_arm(sum, operation, R3, C3, in, in_num, loop_cells)
    % This function is a tool for adding more summation inputs to a sumblk
    % already produced by feedback_route_RC. This function allows us to
    % create nested feedback loops around an existing closed-loop system.

    % NOTE: operation will be the same as the original sum operation!

    % Inputs:
    %   sum: the sumblk SoftCellClass obj that we are adding an additional input to
    %   operation [str]: whether this arm's signal is added or subtracted from
    %       the 1st sum input; indicated with "+" or "-"
    %   R3 [num]: the series resistance between the input port & output port
    %   C3 [num]: the series capacitance between the input port & output port
    %   in: SoftCellClass obj feeding new input
    %   in_num [int]: relevant output number/port number of the new input
    %   loop_cells [cell array]: array of all SoftCellClass objects in this feedback loop

    % Outputs: No outputs. Modifies input arg "sum". 
   

    % operation can only be "+" or "-"
    if ~(matches(operation, "+") || matches(operation, "-"))            
        error("ERROR: sum block %s only performs operation ''+'' or ''-''!\nProgram aborting!\n", sum.unique_name);
    end

    % check that input is voltage type
    if ~matches(in.output_type(in_num), "voltage")
        error("ERROR: sum block %s only takes voltage input signal type!\nProgram aborting!\n", sum.unique_name);
    end

    % calculate new input impedances
    cin3 = C3;
    rin3 = R3;

    % calculate new Av3
    if (R3 == 0)
        error('ERROR: R3 cannot be a short-circuit!\n');
    elseif (R3 ~= Inf)
        % if R3 is finite, it determines Av
        Av3 = eval_parallel([sum.Rout, R3])/R3;
        fz3 = 1/2/pi/R3/C3;
    elseif (sum.Rout == Inf)
        % three-way capacitive divider case
        Av3 = C3/(sum.Cout + C3);
        fz3 = Inf;
    else
        % C3 feed-forward zero into finite sum.Rout case
        Av3 = sum.Rout*C3;
        fz3 = 0;
    end

    % load output impedances to sum's output 
    sum.load_Cout(C3); sum.load_Rout(R3);

    if matches(operation, "-")
        Av3 = -Av3;
    end

    % calculate new VICM3
    % NOTE: if R3 is finite, and the other ports' CM levels are set,
    % then VICM3 will be forced to whatever level maintains the other CM
    % levels
    new_VICM3 = NaN;
    if ~isinf(R3) && prod(~isnan(obj.VICM)) && ~isnan(obj.VOCM)
        new_VICM3 = obj.R(3)*(obj.VOCM/obj.Rout - obj.VICM(1)/obj.R(1) - obj.VICM(2)/obj.R(2));
    end
    
    % update tf using sum.expression
    old_tf = sum.tf;
    in_route = in.tf.OutputName{in_num};
    new_expression = sum.expression + " " + operation + " " + in_route;
    new_tf = sumblk(new_expression);
    for i = 1:1:2
        new_tf.Numerator{i} = old_tf.Numerator{i};
        new_tf.Denominator{i} = old_tf.Denominator{i};
        new_tf.InputName{i} = old_tf.InputName{i};
    end
    new_tf.OutputName = old_tf.OutputName;

    % create Simulink block
    block_name = sum.path + "/" + sum.unique_name;
    set_param(block_name + "/Main Sum", 'Inputs', "|+" + sum.operation{1} + operation);
    add_block('analog_soft_cells/Av3 Arm', block_name + "/Av3");
    add_block('simulink/Commonly Used Blocks/In1', block_name + "/in3(t)");
    add_line(block_name, "in3(t)/1", "Av3/1");
    add_line(block_name, "Av3/1", "Main Sum/3");
    Simulink.BlockDiagram.arrangeSystem(block_name);
    set_param(block_name + "/Av3", 'LinkStatus', 'none');

    % add Av3 as mask parameter
    sumMask = Simulink.Mask.get(block_name);
    sumMask.addParameter('Type', 'edit', 'Name', 'Av3', 'Value', num2str(abs(Av3)), 'Prompt', 'Gain (from 3rd input)', 'Container', 'ParameterGroupVar');
        
    % add zero & poles if necessary
    if (sum.BW ~= Inf)
        % add poles to Simulink model
        block_name_3 = block_name + "/Av3";

        % add blocks to Av3 model
        add_block('analog_soft_cells/Pole', block_name_3 + "/Output Pole");
        set_param(block_name_3 + "/Output Pole", 'p', 'BW');

        % route blocks in Av3
        delete_line(block_name_3, "Gain 3/1", "Vout(t)/1");
        add_line(block_name_3, "Gain 3/1", "Output Pole/1");
        add_line(block_name_3, "Output Pole/1", "Vout(t)/1");

        Simulink.BlockDiagram.arrangeSystem(block_name_3);
    end

    if (fz3 == 0) % always already has a BW
        % add DC zero to Simulink model

        % add block to Av1 model
        add_block('simulink/Continuous/Derivative', block_name_3 + "/Feedforward Zero");
        
        % route blocks in Av1
        delete_line(block_name_3, "Gain 3/1", "Output Pole/1");
        add_line(block_name_3, "Gain 3/1", "Feedforward Zero/1");
        add_line(block_name_3, "Feedforward Zero/1", "Output Pole/1");

        Simulink.BlockDiagram.arrangeSystem(block_name_3);

    elseif (fz3 ~= Inf) % also has BW
        % add finite zero to Simulink model

        % add fz3 as mask parameter
        sumMask = Simulink.Mask.get(block_name);
        sumMask.addParameter('Type', 'edit', 'Name', 'fz3', 'Value', num2str(fz3), 'Prompt', 'Feedback Zero (3rd arm) (Hz)', 'Container', 'ParameterGroupVar');

        % add blocks to Av3 model
        add_block('analog_soft_cells/Zero', block_name_3 + "/Feedback Zero");
        set_param(block_name_3 + "/Feedback Zero", 'z', 'fz3');
        
        % route blocks in Av3
        delete_line(block_name_3, "Gain 3/1", "Output Pole/1");
        add_line(block_name_3, "Gain 3/1", "Feedback Zero/1");
        add_line(block_name_3, "Feedback Zero/1", "Output Pole/1");

        Simulink.BlockDiagram.arrangeSystem(block_name_3);
    end

    % update tf function of sumblk
    if (sum.BW ~= Inf)
        new_tf.Denominator{3} = [1/(2*pi*sum.BW) 1];
    end
    if (fz3 == 0)
        new_tf.Numerator{3} = [Av3 0];
    elseif (fz3 == Inf)
        new_tf.Numerator{3} = Av3;
    else
        new_tf.Numerator{3} = Av3.*[1/(2*pi*fz3) 1];
    end

    % modify properties
    sum.Av = [sum.Av, Av3];
    sum.fz = [sum.fz, fz3];
    sum.inherent_Cin = [sum.inherent_Cin, cin3];
    sum.inherent_Rin = [sum.inherent_Rin, rin3];
    sum.Cin = [sum.Cin, cin3];
    sum.Rin = [sum.Rin, rin3];
    sum.Cin_par = [sum.Cin_par, 0];
    sum.Rin_par = [sum.Rin_par, Inf];
    sum.tf = new_tf;
    sum.expression = new_expression;
    sum.VICM = [sum.VICM, new_VICM3];
    sum.R = [sum.R, R3];
    sum.C = [sum.C, C3];

    % do routing like closing loop and all --> create new fb loop
    sum.src_blocks = [sum.src_blocks, {struct('block', {[]}, 'port', [], 'net', {[]})}];

    % routing simulink model
    in_port = in.unique_name  + "/" + num2str(in_num);
    add_line(sum.path, in_port, sum.unique_name + "/3");

    % loading resistances
    in_Rout = in.get_Rout(in_num);
    sum.load_Rin(in_Rout, 3);
    sum_Rin = extract_parallel(in_Rout, sum.get_Rin(3));
    in.load_Rout(sum_Rin, in_num);

    % loading capacitances
    in_Cout = in.get_Cout(in_num); 
    sum.load_Cin(in_Cout, 3);
    sum_Cin = sum.get_Cin(3) - in_Cout;
    in.load_Cout(sum_Cin, in_num);

    % make sure all node impedances are updated
    dest_in = in.dst_blocks{in_num};
    if ~isempty(dest_in)
        dest_in_num = length(dest_in.block);
        for g = 1:1:dest_in_num % immediently exit if dst_blocks is empty
            dest_in_cell = dest_in.block{g};
            dest_in_cell.load_Rin(sum_Rin, dest_in.port(g));
            dest_in_cell.load_Cin(sum_Cin, dest_in.port(g));
        end
    end

    % match common-mode voltages for input port 1
    in_level = in.VOCM(in_num);
    sum_in_level = sum.VICM(3);
    if (in_level ~= sum_in_level) && ~(isnan(in_level) && isnan(sum_in_level))
        if isnan(in_level)
            % input 1 VOCM undefined; set it to sum VICM(1)
            in.set_VOCM(sum_in_level, in_num);
        elseif isnan(sum_in_level)
            % sum VICM(1) undefined; set it to input 1 VOCM
            sum.set_VICM(in_level, 3);
        end
        % if they are both unset, do nothing
    end

    % update src_blocks & dst_blocks
    in.dst_blocks{in_num}.block = [in.dst_blocks{in_num}.block, {sum}];
    in.dst_blocks{in_num}.port = [in.dst_blocks{in_num}.port, 3];
    sum.src_blocks{3}.block = [sum.src_blocks{3}.block, {in}];
    sum.src_blocks{3}.port = [sum.src_blocks{3}.port, in_num];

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
    % add probe point at the new input point
    H = connect(tf_array{:}, sum.tf.InputName{1}, in_route, in_route);
    % [Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
    % H_tf = tf(Hb, Ha);

    % get DC loop gain
    L = getLoopTransfer(H, in_route);
    [Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
    L_tf = tf(Lb, La);
    loopgain = dcgain(L_tf);
    sum.operation = [sum.operation, {operation}];
    sum.loopgain = [sum.loopgain, loopgain];

    % register that each cell in the loop is in feedback
    for t = 1:1:(cell_num)
        loop_cells{t}.feedback_sumblks.sumblk = [loop_cells{t}.feedback_sumblks.sumblk, {sum}];
        loop_cells{t}.feedback_sumblks.loopgain = [loop_cells{t}.feedback_sumblks.loopgain, loopgain];
        loop_cells{t}.feedback_sumblks.mixing_type = [loop_cells{t}.feedback_sumblks.mixing_type, "shunt"];
    end
    if matches(operation, "+")
        error.feedback_sumblks.mixing_type(end) = "series";
    end
end
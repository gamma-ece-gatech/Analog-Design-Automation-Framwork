classdef NSumClass < SumClass
    % This is a subclass of SumClass that creates an arbitrary N number of
    % inputs.

    % Currently only supports addition. This block can build itself without
    % sumblk_route type functions.

    % Additionally defines:
    %   1) gain of each input arm to output

    properties
        armgain {mustBeNumeric} = []
        N {mustBeNumeric} = 0
        offset {mustBeNumeric} = 0
    end

    methods     
        %% CLASS CONSTRUCTOR
        function sum = NSumClass(unique_name, N, path)
            % sumblk requires at least 2 inputs
            if N < 2
                error("ERROR: NSumClass requires at least 2 inputs! No soft cell generated.")
            end

            % create sumblk expression & transfer function
            expression = sprintf("%s_out = %s_in1", unique_name, unique_name);
            src_blocks = cell(1, N);
            src_blocks{1, 1} = struct('block', {[]}, 'port', [], 'net', {[]});
            opstring = "|++";
            for i = 2:1:N
                % extend expression
                expression = sprintf("%s + %s_in%d", expression, unique_name, i);

                % modify input src_blocks count
                src_blocks{1, i} = src_blocks{1, 1};

                % extend operation string
                opstring = opstring + "+";
            end
            sum_tf = sumblk(expression);
            sum@SumClass(unique_name, sum_tf, "+", path);

            % redefine Rin, Cin, VICM, armgain, src_blocks for N inputs
            sum.Rin = zeros(1, N);
            sum.Cin = zeros(1, N);
            sum.VICM = NaN(1, N);
            sum.armgain = ones(1, N);
            sum.src_blocks = src_blocks;
            sum.N = N;
        
            % create Simulink block
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Voltage Adder', block_name);
            set_param(block_name, 'Av1', num2str(1));
            set_param(block_name, 'Av2', num2str(1));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name, 'LinkStatus', 'none');

            % add input arms to simulink block if N > 2
            for i = 3:1:N
                Avn = sprintf("Av%d", i);
                block_name = path + "/" + unique_name;
                set_param(block_name + "/Main Sum", 'Inputs', opstring);
                add_block('analog_soft_cells/Av3 Arm', block_name + "/" + Avn);
                add_block('simulink/Commonly Used Blocks/In1', sprintf("%s/in%d(t)", block_name, i));
                add_line(block_name, sprintf("in%d(t)/1", i), Avn + "/1");
                add_line(block_name, Avn + "/1", sprintf("Main Sum/%d", i));
                set_param(block_name + "/" + Avn + "/Gain 3", 'Gain', Avn)
                Simulink.BlockDiagram.arrangeSystem(block_name);
                set_param(block_name + "/" + Avn, 'LinkStatus', 'none');
               
                % add Avn as mask parameter
                sumMask = Simulink.Mask.get(block_name);
                sumMask.addParameter('Type', 'edit', 'Name', Avn, 'Value', num2str(1), 'Prompt', sprintf('Gain %d', i), 'Container', 'ParameterGroupVar');
            end

            block_name = path + "/" + unique_name;
            add_block('simulink/Commonly Used Blocks/Constant', block_name + "/offset");
            add_line(block_name, "offset/1", sprintf("Main Sum/%d", N + 1));
            set_param(block_name + "/offset", 'Value', 'offset')
            Simulink.BlockDiagram.arrangeSystem(block_name);
            set_param(block_name + "/offset", 'LinkStatus', 'none');
           
            % add Avn as mask parameter
            sumMask = Simulink.Mask.get(block_name);
            sumMask.addParameter('Type', 'edit', 'Name', 'offset', 'Value', num2str(sum.offset), 'Prompt', 'Summer Offset', 'Container', 'ParameterGroupVar');
        end
        
        function set_armgain_all(obj, gain_array)
            % modify all values in the armgain array
            if length(gain_array) ~= obj.N
                warning('SoftCells:general', "WARNING: Gain array is not compatible sizes with %s's number of inputs. Nothing was changed.", obj.unique_name);
            else
                for i = 1:1:obj.N
                    obj.set_armgain(gain_array(i), i);
                end
            end
        end

        function set_armgain(obj, gain, index)
            % modify a value in the armgain array
            obj.armgain(index) = gain;

            % update tf model
            obj.tf.Numerator{index} = gain;

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, sprintf('Av%d', index), num2str(gain));
        end

        function set_offset(obj, offset)
            % modify the offset value
            obj.offset = offset;

            % NOTE: offset not included in linear tf model
            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'offset', num2str(offset));
        end
    end
end
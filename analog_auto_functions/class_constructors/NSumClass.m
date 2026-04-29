classdef NSumClass < SumFBClass
    % This is a subclass of SumFBClass that creates an arbitrary N number of
    % inputs.

    % Currently only supports addition. This block can build itself without
    % sumblk_route type functions.

    % Properties:
    %   Av [num array]: array of input arm gains 
    %   N [int]: number of input arms
    %   offset [num]: input-referred offset (V)

    properties (Hidden = true)
        Av {mustBeNumeric} = []
        N {mustBeNumeric} = 0
        % offset {mustBeNumeric} = 0
    end

    methods     
        %% CLASS CONSTRUCTOR
        function sum = NSumClass(unique_name, N, path)
            % sumblk requires at least 2 inputs
            if N < 1
                error("ERROR: NSumClass requires at least 1 input! No soft cell generated.")
            end

            % create sumblk expression & transfer function
            expression = sprintf("%s_out = %s_in1", unique_name, unique_name);
            src_blocks = cell(1, N);
            src_blocks{1, 1} = struct('block', {[]}, 'port', [], 'net', {[]});
            operation = cell(1, N); operation{1} = "+";
            opstring = "|+";
            for i = 2:1:N
                % extend expression
                expression = sprintf("%s + %s_in%d", expression, unique_name, i);

                % modify input src_blocks count
                src_blocks{1, i} = src_blocks{1, 1};

                % extend operation string
                opstring = opstring + "+";
                operation{i} = "+";
            end
            sum_tf = sumblk(expression);
            sum@SumFBClass(unique_name, sum_tf, "+", path);

            % redefine Rin, Cin, VICM, Av, src_blocks for N inputs
            sum.Rin = zeros(1, N);
            sum.Cin = zeros(1, N);
            sum.VICM = NaN(1, N);
            sum.Av = ones(1, N);
            sum.src_blocks = src_blocks;
            sum.N = N;
            sum.operation = operation;
        
            % create Simulink block
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/DAC', block_name);
            set_param(block_name, 'gain1', num2str(1));
            % set_param(block_name, 'offset', num2str(sum.offset));
            set_param(block_name + "/Main Sum", 'Inputs', opstring);

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name, 'LinkStatus', 'none');

            % add input arms to simulink block if N > 1
            for i = 2:1:N
                Avn = sprintf("gain%d", i);
                Avn_block = sprintf("Gain %d", i);
                add_block('simulink/Math Operations/Gain', block_name + "/" + Avn_block);
                set_param(block_name + "/" + Avn_block, 'Gain', Avn); % Set initial gain to 1
                add_block('simulink/Commonly Used Blocks/In1', sprintf("%s/in%d(t)", block_name, i));
                add_line(block_name, sprintf("in%d(t)/1", i), Avn_block + "/1");
                add_line(block_name, Avn_block + "/1", sprintf("Main Sum/%d", i));
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % add Avn as mask parameter
                sumMask = Simulink.Mask.get(block_name);
                sumMask.addParameter('Type', 'edit', 'Name', Avn, 'Value', num2str(1), 'Prompt', Avn_block, 'Container', 'ParameterGroupVar');
            end
        end
        
        function set_Av_all(obj, gain_array)
            % modify all values in the Av array
            if length(gain_array) ~= obj.N
                warning('SoftCells:general', "WARNING: Gain array is not compatible sizes with %s's number of inputs. Nothing was changed.", obj.unique_name);
            else
                for i = 1:1:obj.N
                    obj.set_Av(gain_array(i), i);
                end
            end
        end

        function set_Av(obj, gain, index)
            % modify a value in the Av array

            % update tf model
            obj.tf.Numerator{index} = obj.tf.Numerator{index}.*gain./obj.Av(index);

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, sprintf('gain%d', index), num2str(abs(gain)));

            % update parameters
            obj.Av(index) = gain;
        end

        function scale_Av(obj, gain)
            % scale all Avs by gain
            % modify all values in the Av array
            for i = 1:1:obj.N
                obj.set_Av(gain*obj.Av(i), i);
            end
        end

        % function set_offset(obj, offset)
        %     % modify the offset value
        %     obj.offset = offset;
        % 
        %     % NOTE: offset not included in linear tf model
        %     % update simulink model
        %     block_name = obj.path + "/" + obj.unique_name;
        %     set_param(block_name, 'offset', num2str(offset));
        % end
    end
end
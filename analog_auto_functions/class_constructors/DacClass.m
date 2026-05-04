classdef DacClass < SumFBClass
    % This is a subclass of SumFBClass that models a B-bit DAC with either
    % thermometer or binary encoding. 

    % Currently only supports addition. This block can build itself without
    % sumblk_route type functions.

    % Properties:
    %   Av [num array]: array of input arm gains 
    %   N [int]: number of input arms
    %   B [int]: DAC number of bits
    %   encoding [str]: specifies the DAC encoding type
    %   offset [num]: input-referred offset (V)

    properties (Hidden = true)
        Av {mustBeNumeric} = 1
        N {mustBeNumeric} = 0
        B {mustBeNumeric} = 0
        encoding string = "binary" % choose between "binary" or "thermometer"
        % offset {mustBeNumeric} = 0
    end

    methods     
        %% CLASS CONSTRUCTOR
        function dac = DacClass(unique_name, B, encoding, path)
            % restrict bit range
            if (B < 1)
                error("ERROR: DacClass requires at least 1 bit! No soft cell generated.")
            end

            % compute number of input arms based on B and encoding
            if matches(encoding, "thermometer")
                N = 2^B - 1; 
            elseif matches(encoding, "binary")
                N = B;
            else
                error("%s encoding not supported for DacClass. Choose either thermometer or binary.", encoding);
            end

            % instantiate soft cell 
            dac@SumFBClass(unique_name, repmat({"+"}, 1, N), path);

            % set properties based on input arm count
            dac.Av = ones(1, N);
            dac.N = N;
        
            % adjust weights based on encoding
            if matches(encoding, "binary")
                for i = 1:1:N
                    dac.set_Av(2^(i - 1), i);
                end
            else
                dac.scale_Av(1/N);
            end

            % create Simulink block
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/DAC', block_name);
            set_param(block_name, 'gain1', num2str(1));
            % set_param(block_name, 'offset', num2str(dac.offset));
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
            if isvalid(gain)
                % update tf model
                obj.tf.Numerator{index} = obj.tf.Numerator{index}.*gain./obj.Av(index);
    
                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, sprintf('gain%d', index), num2str(abs(gain)));
    
                % update parameters
                obj.Av(index) = gain;
            else
                error("Invalid gain%d :(", index);
            end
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
classdef VoltageSumClass < SumClass
    % This is a subclass of SumClass for a voltage sum or difference cell.
    
    % Properties:
    %   Av [num array]: voltage gain for each summation input
    %   C [num array]: capacitance associated with each input arm (F)
    %   BW [num]: bandwidth/output pole (Hz)
    %   fz [num array]: feed-forward zeros associated with each input arm 
    %       (Hz)
    %   Cin_par [num array]: externally loaded shunt capacitance at each
    %       input node (F)
    %   Cout_par [num]: externally loaded shunt capacitance at output node
    %       (F)

    properties
        Av {mustBeNumeric} = [0, 0]
        C {mustBeNumeric} = [Inf, Inf]
        BW {mustBeNumeric} = Inf
        fz {mustBeNumeric} = [Inf, Inf]
    end

    properties (Hidden = true)
        Cin_par {mustBeNumeric} = [0, 0]
        Cout_par {mustBeNumeric} = 0
    end

    methods     
        %% CLASS CONSTRUCTOR
        function voltsum = VoltageSumClass(unique_name, sum_tf, operation, weight1, weight2, differential, path)
            % size voltage adder
            [possible, sizing_chart] = evaluate_sum_V_C_adder(weight1, weight2);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No voltage sum cell generated!\n");
            end

            % extract parameters from sizing chart
            Av1 = sizing_chart.Av1;
            Av2 = sizing_chart.Av2;
            C1 = sizing_chart.C1;
            C2 = sizing_chart.C2;

            if matches(operation, "-")
                Av2 = -Av2;
            end

            % create Simulink block
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Voltage Adder', block_name);
            set_param(block_name + "/Main Sum", 'Inputs', "|+" + operation);

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name, 'LinkStatus', 'none');
            set_param(block_name, 'Av1', num2str(Av1));
            set_param(block_name, 'Av2', num2str(abs(Av2)));
    
            voltsum@SumClass(unique_name, sum_tf, operation, path);
            voltsum.chart = sizing_chart;

            % update tf function of sumblk
            voltsum.tf.Numerator{1} = Av1;
            voltsum.tf.Numerator{2} = Av2;

            % set properties
            voltsum.Av(1) = Av1;
            voltsum.Av(2) = Av2;
            voltsum.C(1) = C1;
            voltsum.C(2) = C2;

            voltsum.Rin = [Inf, Inf];
            voltsum.Rout = Inf;
            voltsum.inherent_Rin = [Inf, Inf];
            voltsum.inherent_Rout = Inf;

            voltsum.Cin = [C1, C2];
            voltsum.Cout = C1 + C2;
            voltsum.inherent_Cin = [C1, C2];
            voltsum.inherent_Cout = C1 + C2;

            voltsum.input_type = "voltage";
            voltsum.output_type = "voltage";
            voltsum.differential = differential;
        end
        
        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node
            new_Rout = eval_parallel([obj.Rout, Rp]);

            % add poles & zeros due to Rload if they do not already exist
            if (obj.BW == Inf) && (new_Rout ~= Inf) && ~obj.unload_flag
                % calculate BW
                s_BW = 1/Rout/obj.Cout;
                new_BW = s_BW1/2/pi;

                % calculate fz1
                new_fz1 = 0;
                Cz1 = obj.C(1)*Rout;

                % calculate fz2
                new_fz2 = 0;
                Cz2 = obj.C(2)*Rout;

                % modify tf models
                obj.tf.Denominator{1} = [(1/s_BW) 1];
                obj.tf.Denominator{2} = [(1/s_BW) 1];
                obj.tf.Numerator{1} = [Cz1 0];
                obj.tf.Numerator{2} = [Cz2 0];

                % add loading pole to Simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Av1', num2str(1));
                set_param(block_name, 'Av2', num2str(1));
                block_name_Av1 = block_name + "/Av1";
                block_name_Av2 = block_name + "/Av2";
    
                % add BW as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(new_BW), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');
                objMask.addParameter('Type', 'edit', 'Name', 'Cz1', 'Value', num2str(Cz1), 'Prompt', 'Coupling Zero Term (seen by 1st input) (1/rad)', 'Container', 'ParameterGroupVar');
                objMask.addParameter('Type', 'edit', 'Name', 'Cz2', 'Value', num2str(Cz2), 'Prompt', 'Coupling Zero Term (seen by 2nd input) (1/rad)', 'Container', 'ParameterGroupVar');

                % add pole before output of volt_sum block
                add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                set_param(block_name + "/Output Pole", 'p', 'BW');
                delete_line(block_name, "Main Sum/1", "out1(t)/1");
                add_line(block_name, "Output Pole/1", "out1(t)/1");
                add_line(block_name, "Main Sum/1", "Output Pole/1");
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % add zeros to Av1 block
                add_block('simulink/Math Operations/Gain', block_name_Av1 + "/Coupling Zero Term");
                add_block('simulink/Continuous/Derivative', block_name_Av1 + "/Coupling Zero");
                set_param(block_name_Av1 + "/Coupling Zero Term", 'Gain', 'Cz1');
                delete_line(block_name_Av1, "Gain 1/1", "Vout(t)/1");
                add_line(block_name_Av1, "Gain 1/1", "Coupling Zero Term/1");
                add_line(block_name_Av1, "Coupling Zero Term/1", "Coupling Zero/1");
                add_line(block_name_Av1, "Coupling Zero/1", "Vout(t)/1");
                Simulink.BlockDiagram.arrangeSystem(block_name_Av1);

                % add zeros to Av2 block
                add_block('simulink/Math Operations/Gain', block_name_Av2 + "/Coupling Zero Term");
                add_block('simulink/Continuous/Derivative', block_name_Av2 + "/Coupling Zero");
                set_param(block_name_Av2 + "/Coupling Zero Term", 'Gain', 'Cz2');
                delete_line(block_name_Av2, "Gain 2/1", "Vout(t)/1");
                add_line(block_name_Av2, "Gain 2/1", "Coupling Zero Term/1");
                add_line(block_name_Av2, "Coupling Zero Term/1", "Coupling Zero/1");
                add_line(block_name_Av2, "Coupling Zero/1", "Vout(t)/1");
                Simulink.BlockDiagram.arrangeSystem(block_name_Av2);

                % modify properties
                obj.Av(1) = 1; obj.Av(2) = 1; % Cz1 & Cz2 replace Av1 & Av2 if there is a zero!
                obj.BW = new_BW;
                obj.fz = [new_fz1, new_fz2];
                obj.Rout = new_Rout;
            else
                % update all poles & zeros if necessary
                obj.modify_Rout(new_Rout);
            end
        end

        function load_Rin(obj, Rp, in_num)
            % load parasitic Rp to input node
            new_Rin = eval_parallel([obj.Rin_par(in_num), Rp]);

            obj.modify_Rin(new_Rin, in_num);
        end

        function load_Cin(obj, Cp, in_num)
            % load parasitic Cp to input node
            new_Cin_par = obj.Cin_par(in_num) + Cp;

            obj.modify_Cin_par(new_Cin_par, in_num);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            new_Cout_par = obj.Cout_par + Cp;
            
            obj.modify_Cout_par(new_Cout_par);
        end

        function unload_Cout(obj, ~)
            % unload output load
            
            % remove output pole, but keep zeros if they exist
            if (obj.BW ~= Inf)
                % modify tf models
                obj.tf.Denominator{1} = 1;
                obj.tf.Denominator{2} = 1;

                % add remove pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove BW as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('BW');

                % remove pole before output of volt_sum block
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                delete_line(block_name, "Main Sum/1", "Output Pole/1");
                delete_block(block_name + "/Output Pole");
                add_line(block_name, "Main Sum/1", "out1(t)/1");
                Simulink.BlockDiagram.arrangeSystem(block_name);
                
                % modify properties
                obj.BW = Inf;
            end

            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        function unload_Rout(obj)
            % unload the output resistance
            % removes poles and zeros

            if isfinite(obj.fz(1))
                % reset transfer function
                new_Av1 = obj.C(1)/obj.Cout;
                new_Av2 = obj.C(2)/obj.Cout;
                if matches(obj.operation{1}, "+")
                    new_Av2 = -new_Av2;
                end
                obj.tf.Numerator{1} = new_Av1;
                obj.tf.Numerator{2} = new_Av2;

                % get block name
                block_name = obj.path + "/" + obj.unique_name;
                block_name_Av1 = block_name + "/Av1";
                block_name_Av2 = block_name + "/Av2";

                % set Av parameters again
                set_param(block_name, 'Av1', num2str(Av1));
                set_param(block_name, 'Av2', num2str(abs(Av2)));
    
                % remove mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('Cz1');
                objMask.removeParameter('Cz2');

                % remove zeros from Av1 block
                remove_line(block_name_Av1, "Gain 1/1", "Coupling Zero Term/1");
                remove_line(block_name_Av1, "Coupling Zero Term/1", "Coupling Zero/1");
                remove_line(block_name_Av1, "Coupling Zero/1", "Vout(t)/1");
                remove_block(block_name_Av1 + "/Coupling Zero Term");
                remove_block(block_name_Av1 + "/Coupling Zero");
                add_line(block_name_Av1, "Gain 1/1", "Vout(t)/1");                    
                Simulink.BlockDiagram.arrangeSystem(block_name_Av1);

                % remove zeros from Av2 block
                remove_line(block_name_Av2, "Gain 2/1", "Coupling Zero Term/1");
                remove_line(block_name_Av2, "Coupling Zero Term/1", "Coupling Zero/1");
                remove_line(block_name_Av2, "Coupling Zero/1", "Vout(t)/1");
                remove_block(block_name_Av2 + "/Coupling Zero Term");
                remove_block(block_name_Av2 + "/Coupling Zero");
                add_line(block_name_Av2, "Gain 2/1", "Vout(t)/1");
                Simulink.BlockDiagram.arrangeSystem(block_name_Av2);

                % reset properties
                obj.Av = [new_Av1, new_Av2];
                obj.fz = [Inf, Inf];

                % use unload_Cout to remove output pole
                obj.unload_Cout; obj.unload_flag = 0;
            end
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            
            if (Rout ~= obj.Rout)
                if (Rout == Inf)
                    % unload the output resistance
                    obj.unload_Rout;
                    obj.Rout = Inf;
                    return
                end

                % determine simulink model path
                block_name = obj.path + "/" + obj.unique_name;

                if (obj.BW ~= Inf)
                    % recalculate BW
                    new_BW = obj.BW*obj.Rout/Rout;
                    s_BW = new_BW*2*pi;
                    
                    % modify tf models
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
                    obj.tf.Denominator{2} = [(1/s_BW) 1];
                    
                    % modify simulink model
                    set_param(block_name, 'BW', num2str(new_BW));

                    % modify properties
                    obj.BW = [new_BW1, new_BW2];
                end
                if (obj.fz(1) ~= Inf)
                    % recalculate Cz1
                    Cz1 = obj.C(1)*Rout;

                    % recalculate Cz2
                    Cz2 = obj.C(2)*Rout;

                    % modify tf model
                    obj.tf.Numerator{1} = [Cz1 0];
                    obj.tf.Numerator{2} = [Cz2 0];

                    % modify simulink model
                    set_param(block_name, 'Cz1', num2str(Cz1));
                    set_param(block_name, 'Cz2', num2str(Cz2));
                end

                % modify property
                obj.Rout = Rout;
            end
        end

        function modify_Rin(obj, Rin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            % modify property
            obj.Rin(in_num) = Rin;
        end

        function modify_Cin_par(obj, Cin_par, in_num)
            % NOTE: Cin_par refers to the parasitic capacitance not
            % contributed by C1 & C2
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            if (Cin_par ~= obj.Cin_par(in_num)) && (Cin_par > 0)
                % modify properties
                Cin_other = obj.Cin(in_num) - obj.Cin_par(in_num);
                obj.Cin(in_num) = Cin_par + Cin_other;
                obj.Cin_par(in_num) = Cin_par;
            end
        end

        function modify_Cout_par(obj, Cout_par, ~)
            % NOTE: Cout_par refers to the parasitic capacitance not
            % contributed by C1 & C2

            if (Cout_par ~= obj.Cout_par) && (Cout_par > 0)
                % find new Cout
                Cout_other = obj.Cout - obj.Cout_par;
                new_Cout = Cout_other + Cout_par;
    
                if (obj.BW ~= Inf)
                    % recalculate BW
                    new_BW = obj.BW*obj.Cout/new_Cout;
                    s_BW = new_BW*2*pi;                
    
                    % modify tf models
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
                    obj.tf.Denominator{2} = [(1/s_BW) 1];
                    
                    % modify simulink model
                    set_param(block_name, 'BW', num2str(new_BW));
                    
                    % modify properties
                    obj.BW = new_BW;
                end
    
                % update Cin1 & Cin2 (but not Cin_par1 & Cin_par2)
                new_Cin1 = obj.Cin_par(1) + 1/((1/obj.C(1)) + (1/(obj.C(2) + Cout_par)));
                new_Cin2 = obj.Cin_par(2) + 1/((1/obj.C(2)) + (1/(obj.C(1) + Cout_par)));
                
                % modify property
                obj.Cout = new_Cout;
                obj.Cout_par = Cout_par;
                obj.Cin(1) = new_Cin1; obj.Cin(2) = new_Cin2;
            end
        end

        function loading_Cin = get_Cin(obj, in_num)
            % for now, assume output node is ac gnd when probing Zin
            loading_Cin = obj.C(in_num) + obj.Cin_par(in_num);
        end
    end
end
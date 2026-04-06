classdef ClkCompClass < SumFBClass
    % This is a subclass of SumFBClass for a clocked comparator cell.
    % Actual tp, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % NOTE: Always differential-to-single ended form. The first input port
    % represents the positive side.

    % Properties:
    %   tp [num]: propagation delay in seconds of slewing response
    %   Fs [num]: sampling frequency for CLK signal
    %   Vreset [num]: output value when the comparator is resetting (V)

    properties
        tp {mustBeNumeric} = 0
        Fs {mustBeNumeric} = 1
    end

    properties (Hidden = true)
        Vreset {mustBeNumeric} = 0
    end

    methods    
        %% CLASS CONSTRUCTOR
        function comp = ClkCompClass(unique_name, tp_min, max_offset, expected_CL, differential, path) 
            % user may choose minimum specifications

            % create sumblk expression
            in1_route = unique_name + "_in1";
            in2_route = unique_name + "_in2";
            out_route = unique_name + "_out";
            sumblk_expression = out_route + " = " + in1_route + " - " + in2_route;
            sum_tf = sumblk(sumblk_expression);

            comp@SumFBClass(unique_name, sum_tf, "-", path);
            comp.expression = sumblk_expression;
            
            % SIZE BOTH, PICK THE ONE WITH BEST FoM
            [possible, sizing_chart] = evaluate_clkComp_strongarm(tp_min, max_offset, expected_CL, comp.PDK); 
            if ~possible
                [possible, sizing_chart] = evaluate_clkComp_miyahara(tp_min, max_offset, expected_CL, comp.PDK); 
            end
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No clkComp cell generated!");
            end

            % get transfer function parameters
            VOH = sizing_chart.VOH;
            VOL = sizing_chart.VOL;
            rin = sizing_chart.Rin;
            rout = sizing_chart.Rout;
            cin = sizing_chart.Cin;
            cout = sizing_chart.Cout;
            tp = sizing_chart.tp;
            Vreset = sizing_chart.Vreset;

            % DEFINE TRANSFER FUNCTION
            % NOTE: For CompClass, the tf is just modeled as a delay/phase
            % shift.
            comp.tf.IODelay = [tp tp];
        
            % name tf model input and output uniquely
            comp.tf.InputName{1} = char(in1_route);
            comp.tf.InputName{2} = char(in2_route);
            comp.tf.OutputName = char(out_route);     
            
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Clocked Comparator', block_name);
            set_param(block_name, 'tp', sprintf("%0.2e", tp));
            set_param(block_name, 'VDD', num2str(comp.VDD));
            set_param(block_name, 'Vreset', num2str(Vreset));
            set_param(block_name, 'VOH', num2str(VOH));
            set_param(block_name, 'VOL', num2str(VOL));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');

            % set Av's parameters
            comp.chart = sizing_chart;
        
            % modify properties
            comp.input_type = "voltage";
            comp.output_type = "voltage";

            comp.Rin = [rin, rin];
            comp.Rout = rout;
            comp.Cin = [cin, cin];
            comp.Cout = cout;

            comp.inherent_Rin = [rin, rin];
            comp.inherent_Rout = rout;
            comp.inherent_Cin = [cin, cin];
            comp.inherent_Cout = cout;

            comp.tp = tp;
            comp.Vreset = Vreset;
            comp.VOCM = NaN; % no well-defined VOCM
            comp.VOH = VOH;
            comp.VOL = VOL;
            comp.differential = differential;
        end

        %% BACK-ANNOTATION
        function backannotate_Rout(obj, Rout)
            % modify Rout after all routing & initial simulation is
            % completed in order to improve model

            % Rout input here is the actual Rout of the soft cell simulated
            % in cadence. Thus it considers all impedances at that node
            % already.

            if (Rout ~= Inf)
                % change soft cell's output impedance
                obj.modify_Rout(Rout);

                % now, reload input of all cells that this cell feeds
                dest = obj.dst_blocks{1};
                if ~isempty(dest)
                    dest_num = length(dest.block);
                    for i = 1:1:dest_num
                        dest_cell = dest.block{i};
                        dest_cell.modify_Rin(Rout, dest.port(i));
                    end
                end
            end            
        end

        function backannotate_inherent_Cin(obj, new_inherent_Cin, in_num)
            % updates the inherent Cin of this soft cell

            % calculate parasitic capacitance
            Cin_par = obj.Cin(in_num) - obj.inherent_Cin(in_num);

            % update new Cin
            new_Cin = new_inherent_Cin + Cin_par;
            obj.modify_Cin(new_Cin, in_num);

            % reload source of this soft cell
            obj.reload_inherent_Cin(in_num, new_Cin, new_inherent_Cin);

            % update properties
            obj.inherent_Cin(in_num) = new_inherent_Cin;
        end

        function backannotate_inherent_Cout(obj, new_inherent_Cout)
            % updates the inherent Cout of this soft cell

            % calculate parasitic capacitance
            Cout_par = obj.Cout - obj.inherent_Cout;

            % update new Cout
            new_Cout = new_inherent_Cout + Cout_par;
            obj.modify_Cout(new_Cout);

            % reload any destination cells of this soft cell 
            obj.reload_inherent_Cout(new_Cout, new_inherent_Cout);

            % update properties
            obj.inherent_Cout = new_inherent_Cout;
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node
            new_Rout = eval_parallel([obj.Rout, Rp]);

            obj.modify_Rout(new_Rout);
        end

        function load_Rin(obj, Rp, in_num)
            % load parasitic Rp to input node
            new_Rin = eval_parallel([obj.Rin(in_num), Rp]);

            obj.modify_Rin(new_Rin, in_num);
        end

        function load_Cin(obj, Cp, in_num)
            % load parasitic Cp to input node            
            new_Cin = obj.Cin(in_num) + Cp;

            obj.modify_Cin(new_Cin, in_num);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node            
            new_Cout = obj.Cout + Cp;

            obj.modify_Cout(new_Cout);
        end

        % NOTE: cannot accomodate unload_Cout in its current iteration
            
        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            % Rout = 1/(1/obj.Rout + 1/Rload);
        
            % modify property
            obj.Rout = Rout;
        end

        function modify_Rin(obj, Rin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Rin(in_num) = Rin;
        end

        function modify_Cin(obj, Cin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Cin(in_num) = Cin;
        end

        function modify_Cout(obj, Cout, ~)
            % Cout = obj.Cout + Cload;

            % modify properties
            obj.Cout = Cout;
        end

        %% set model parameters
        function set_Fs(obj, Fs)
            % set the sampling frequency
            
            % modify simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, "Fs", num2str(Fs));

            % modify parameters
            obj.Fs = Fs;
        end

        function set_tp(obj, tp)
            % set the comparator delay

            % modify tf function
            obj.tf.IODelay = [tp tp];
        
            % modify simulink block
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'tp', sprintf("%0.2e", tp));

            % modify parameters
            obj.tp = tp;
        end

        %% modify set_VICM & set_VOCM
        function set_VICM(obj, VICM, in_num)
            % set the input common-mode level
            obj.VICM(in_num) = VICM;

            % the two VICMs of the differential inputs must match
            other_num = (-1)*in_num + 3;
            set_VICM@SumClass(obj, VICM, other_num);
        end
    end
end
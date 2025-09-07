classdef MvClass < SumFBClass
    % This is a subclass of SumFBClass for a voltage mixing cell.
    % Actual Av, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % NOTE: Always differential-to-single ended form. The first input port
    % represents the positive side and contains an extra mirror pole and
    % zero.

    % Properties:
    %   Av [num]: DC differential voltage gain
    %   fs [num]: bandwidth / dominant pole (Hz)
    %   fout [num]: output / non-dominant pole (Hz)
    %   pm [num]: mirror pole (Hz)
    %   zmx [num]: reversal mirror zero (Hz)
    %   gm_OTA [num]: transconductance of OTA stage (S)
    %   gm_buffer [num]: transconductance of buffer stage (S)
    %   Rs [num]: node resistance at first-stage output (Ohms)
    %   Cs [num]: node capacitance at first-stage output (F)

    properties
        Av {mustBeNumeric} = 0
        fs {mustBeNumeric} = Inf
        fout {mustBeNumeric} = Inf
        pm {mustBeNumeric} = Inf % mirror pole
        zmx {mustBeNumeric} = Inf % mirror zero
    end

    properties (Hidden = true)
        gm_OTA {mustBeNumeric} = 0 % gm of OTA stage 
        gm_buffer {mustBeNumeric} = 0
        Rs {mustBeNumeric} = Inf
        Cs {mustBeNumeric} = 0

        % choose to add or remove pm/zmx from model
        enable_mirror_pz = 1;
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Mv = MvClass(unique_name, Av_min, GBW_min, fnd_min, expected_CL, path) 
            % user may choose minimum (magnitude) specifications

            % create sumblk expression
            in1_route = unique_name + "_in1";
            in2_route = unique_name + "_in2";
            out_route = unique_name + "_out";
            sumblk_expression = out_route + " = " + in1_route + " - " + in2_route;
            sum_tf = sumblk(sumblk_expression);

            Mv@SumFBClass(unique_name, sum_tf, "-", path);
            Mv.expression = sumblk_expression;

            % gain cannot be less than 1!
            % no point in inverting gain --> just flip input terminals
            if (Av_min <= 1)
                error("Gain of a gained voltage subtractor must be positive and greater than 1. No Mv cell generated!");
            end
            
            % size like a two-stage op-amp
            [possible, sizing_chart] = evaluate_Mv_OTA_with_CD_buffer(Av_min, GBW_min, fnd_min, expected_CL, Mv.PDK);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No Mv cell generated!");
            end

            % get transfer function parameters
            rin = sizing_chart.Rin;
            rout = sizing_chart.Rout;
            cin = sizing_chart.Cin;
            cout = sizing_chart.Cout;
            gain = sizing_chart.Av;
            pm = sizing_chart.pm;
            zmx = sizing_chart.zmx;

            % calculate poles & zeros
            Rs = sizing_chart.OTA_Rout;
            Cs = sizing_chart.OTA_Cout;
            s_BW = 1/Rs/Cs;
            BW = s_BW/2/pi;
            s_pm = pm*2*pi; s_zmx = zmx*2*pi;

            % DEFINE TRANSFER FUNCTION
            % only the first input side has the mirror pz pair!
            if Mv.enable_mirror_pz
                Mv.tf.Numerator{1} = gain.*[1/s_zmx 1];
                Mv.tf.Denominator{1} = [1/(s_BW*s_pm) (1/s_BW + 1/s_pm) 1];
            else
                Mv.tf.Numerator{1} = gain;
                Mv.tf.Denominator{1} = [1/s_BW 1];
            end
            Mv.tf.Numerator{2} = -gain;
            Mv.tf.Denominator{2} = [1/s_BW 1];
        
            % name tf model input and output uniquely
            Mv.tf.InputName{1} = char(in1_route);
            Mv.tf.InputName{2} = char(in2_route);
            Mv.tf.OutputName = char(out_route);     
            
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Gained Voltage Mixer', block_name);
            set_param(block_name, 'Av', num2str(gain));
            set_param(block_name, 'BW', num2str(BW));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');

            if Mv.enable_mirror_pz
                % add BW as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'zmx', 'Value', num2str(zmx), 'Prompt', 'Bandwidth (Hz)', 'Container', 'ParameterGroupVar');
                objMask.addParameter('Type', 'edit', 'Name', 'pm', 'Value', num2str(pm), 'Prompt', 'Bandwidth (Hz)', 'Container', 'ParameterGroupVar');

                % add pz to Simulink model
                add_block('analog_soft_cells/Pole', block_name + "/Mirror Pole");
                set_param(block_name + "/Mirror Pole", 'p', 'pm');
                add_block('analog_soft_cells/Zero', block_name + "/Mirror Zero");
                set_param(block_name + "/Mirror Zero", 'z', 'zmx');
                
                % route pole block
                delete_line(block_name, "in1(t)/1", "Main Sum/1");
                add_line(block_name, "in1(t)/1", "Mirror Zero/1");
                add_line(block_name, "Mirror Zero/1", "Mirror Pole/1");
                add_line(block_name, "Mirror Pole/1", "Main Sum/1");

                Simulink.BlockDiagram.arrangeSystem(block_name);
            end

            % set Av's parameters
            Mv.chart = sizing_chart;
            Mv.chart.topology = "differential to single-ended " + Mv.chart.topology;
        
            % modify properties
            Mv.input_type = "voltage";
            Mv.output_type = "voltage";

            Mv.Rin = [rin, rin];
            Mv.Rout = rout;
            Mv.Cin = [cin, cin];
            Mv.Cout = cout;

            Mv.inherent_Rin = [rin, rin];
            Mv.inherent_Rout = rout;
            Mv.inherent_Cin = [cin, cin];
            Mv.inherent_Cout = cout;

            Mv.Av = gain;
            Mv.gm_buffer = sizing_chart.gm_buffer;
            Mv.gm_OTA = sizing_chart.Gm;
            Mv.fs = BW;
            Mv.Rs = Rs;
            Mv.Cs = Cs;
            Mv.pm = pm;
            Mv.zmx = zmx;

            % set headroom limits (if applicable)
            Mv.VOH = sizing_chart.VOH;
            if isfield(sizing_chart, "VOL")
                Mv.VOL = sizing_chart.VOL;
            end
        end

        %% BACK-ANNOTATION
        function backannotate_gm_OTA(obj, Gm)
            if (Gm < 0)
                error('ERROR: OTA Gm is of the wrong polarity for cell %s! No back-annotation performed.', obj.unique_name);
            end

            % modifying Gm of an Av cell will change its gain by Gm/obj.Gm
            % also changes Cin if miller effect is present
            % doesn't change compensating pole or output pole
            new_Av = obj.Av*Gm/obj.gm_OTA;

            % update tf model
            if obj.enable_mirror_pz
                s_zmx = obj.zmx*2*pi;
                obj.tf.Numerator{1} = new_Av.*[1/s_zmx 1];
            else
                obj.tf.Numerator{1} = new_Av;
            end
            obj.tf.Numerator{2} = -new_Av;

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Av', num2str(new_Av));
           
            % update properties
            obj.Av = new_Av;
            obj.gm_OTA = Gm;
        end

        function backannotate_gm_buffer(obj, gm_buffer)
            % modify Gm post-simulation
            if (gm_buffer < 0)
                error('ERROR: Buffer Gm is of the wrong polarity for cell %s! No back-annotation performed.', obj.unique_name);
            end

            % NOTE: this function modifies the effects of changes in
            % gm_buffer without considering Rout, as that will be modeled
            % in backannotate_Rout. in this function then, we simply boost
            % the 2nd stage gain to compensate for the loss with
            % back-annotate

            new_Av = obj.Av * gm_buffer/obj.gm_buffer;

            % update tf model
            if obj.enable_mirror_pz
                s_zmx = obj.zmx*2*pi;
                obj.tf.Numerator{1} = new_Av.*[1/s_zmx 1];
            else
                obj.tf.Numerator{1} = new_Av;
            end
            obj.tf.Numerator{2} = -new_Av;

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Av', num2str(new_Av));

            % modify parameters
            obj.Av = new_Av;
            obj.gm_buffer = gm_buffer;
        end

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

        function backannotate_Rs(obj, Rs)
            % modify Rout after all routing & initial simulation is
            % completed in order to improve model

            % back-annotate Rs (first-stage output impedance)
            % update gain
            new_Av = obj.Av*Rs/obj.Rs;

            % update BW
            new_fs = obj.fs*obj.Rs/Rs;
            s_BW = new_fs*2*pi;

            % update tf model
            if obj.enable_mirror_pz
                s_zmx = obj.zmx*2*pi;
                obj.tf.Numerator{1} = new_Av.*[1/s_zmx 1];
                obj.tf.Numerator{2} = -new_Av;
                s_pm = obj.pm*2*pi;
                if obj.fout == Inf
                    obj.tf.Denominator{1} = [1/(s_BW*s_pm) (1/s_BW + 1/s_pm) 1];
                    obj.tf.Denominator{2} = [1/s_BW 1];
                else
                    s_out = obj.fout*2*pi;
                    obj.tf.Denominator{1} = [1/(s_BW*s_pm*s_out) (1/(s_BW*s_out) + 1/(s_BW*s_pm) + 1/(s_out*s_pm)) (1/s_BW + 1/s_out + 1/s_pm) 1];
                    obj.tf.Denominator{2} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
                end
            else
                obj.tf.Numerator{1} = new_Av;
                obj.tf.Numerator{2} = -new_Av;
                if obj.fout == Inf
                    obj.tf.Denominator{1} = [1/s_BW 1];
                    obj.tf.Denominator{2} = [1/s_BW 1];
                else
                    s_out = obj.fout*2*pi;
                    obj.tf.Denominator{1} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
                    obj.tf.Denominator{2} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
                end
            end

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Av', num2str(new_Av));
            set_param(block_name, 'BW', num2str(new_fs));

            % modify properties
            obj.fs = new_fs;
            obj.Av = new_Av;
            obj.Rs = Rs;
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

        function backannotate_Cs(obj, new_Cs)
            % back-annotate Cs of two-stage Av cell

            % since there are no other source/dest cells connected to this
            % node, just modify Cs directly
            obj.modify_Cs(new_Cs);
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
            % add output pole if one doesn't exist already

            % calculate new Cout
            new_Cout = obj.Cout + Cp;

            if (obj.fout == Inf) && ~obj.unload_flag
                % calculate output pole
                s_out = 1/obj.Rout/new_Cout; 
                new_fout = s_out/2/pi; % calculate output pole in Hz/s

                % modifies the transfer function
                tf_inputName1 = obj.tf.InputName{1};
                tf_inputName2 = obj.tf.InputName{2};
                obj.tf = obj.tf * tf(1, [(1/s_out) 1]);
                obj.tf.InputName{1} = tf_inputName1;
                obj.tf.InputName{2} = tf_inputName2;

                % add loading pole to Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % add BW as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'fout', 'Value', num2str(new_fout), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');

                % add pole to Simulink model
                add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                set_param(block_name + "/Output Pole", 'p', 'fout');
                
                % route pole block
                delete_line(block_name, "Bandwidth/1", "out1(t)/1");
                add_line(block_name, "Bandwidth/1", "Output Pole/1");
                add_line(block_name, "Output Pole/1", "out1(t)/1");

                Simulink.BlockDiagram.arrangeSystem(block_name);

                % modify property
                obj.fout = new_fout;
                obj.Cout = new_Cout;
            else
                obj.modify_Cout(new_Cout);
            end
        end

        function unload_Cout(obj, ~)
            % remove output pole if we are following this stage with
            % integrator cell

            % remove fout if it exists
            if obj.fout ~= Inf
                % return tf model to original form
                s_BW = obj.fs*2*pi;
                s_pm = obj.pm*2*pi;
                obj.tf.Denominator{1} = [1/(s_BW*s_pm) (1/s_BW + 1/s_pm) 1];
                obj.tf.Denominator{2} = [1/s_BW 1];

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('fout');

                % reroute after removing pole block
                delete_line(block_name, "Bandwidth/1", "Output Pole/1");
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                delete_block(block_name + "/Output Pole");
                add_line(block_name, "Bandwidth/1", "out1(t)/1");
                Simulink.BlockDiagram.arrangeSystem(block_name);      

                % reset property
                obj.fout = Inf;
            end            

            % set unload_flag = 1
            obj.unload_flag = 1;
        end
            
        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            % Rout = 1/(1/obj.Rout + 1/Rload);

            if (Rout ~= Inf) && (Rout ~= obj.Rout)
                if obj.fout ~= Inf
                    % calculate new output pole
                    s_out = 1/Rout/obj.Cout;
                    new_fout = s_out/2/pi;

                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'fout', num2str(new_fout));

                    % update tf function
                    s_BW = obj.fs*2*pi; s_pm = obj.pm*2*pi;
                    obj.tf.Denominator{1} = [1/(s_BW*s_pm*s_out) (1/(s_BW*s_out) + 1/(s_BW*s_pm) + 1/(s_out*s_pm)) (1/s_BW + 1/s_out + 1/s_pm) 1];
                    obj.tf.Denominator{2} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];

                    % modify property
                    obj.fout = new_fout;
                end

                % modify property
                obj.Rout = Rout;
            end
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

            % modify output pole if it exists
            if obj.fout ~= Inf
                % calculate output pole
                s_out = 1/obj.Rout/Cout; 
                new_fout = s_out/2/pi; % calculate output pole in Hz/s

                % update tf function
                s_BW = obj.fs*2*pi; s_pm = obj.pm*2*pi;
                obj.tf.Denominator{1} = [1/(s_BW*s_pm*s_out) (1/(s_BW*s_out) + 1/(s_BW*s_pm) + 1/(s_out*s_pm)) (1/s_BW + 1/s_out + 1/s_pm) 1];
                obj.tf.Denominator{2} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
                
                % update simulink parameter
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'fout', num2str(new_fout));

                % modify property
                obj.fout = new_fout;
            end

            % modify properties
            obj.Cout = Cout;
        end

        function modify_Cs(obj, Cs)
            % update BW if it exists
            if obj.fs ~= Inf
                % calculate new BW
                s_BW = 1/Cs/obj.Rs;
                new_fs = s_BW/2/pi;

                % update tf model
                s_pm = obj.pm*2*pi;
                if obj.fout ~= Inf
                    s_out = obj.fout*2*pi;
                    obj.tf.Denominator{1} = [1/(s_BW*s_pm*s_out) (1/(s_BW*s_out) + 1/(s_BW*s_pm) + 1/(s_out*s_pm)) (1/s_BW + 1/s_out + 1/s_pm) 1];
                    obj.tf.Denominator{2} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
                else
                    obj.tf.Denominator{1} = [1/(s_BW*s_pm) (1/s_BW + 1/s_pm) 1];
                    obj.tf.Denominator{2} = [1/s_BW 1];
                end

                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'BW', num2str(new_fs));

                % modify property
                obj.fs = new_fs;
            end

            % modify property
            obj.Cs = Cs;
        end

        %% modify set_VICM
        function set_VICM(obj, VICM, in_num)
            % set the input common-mode level
            obj.VICM(in_num) = VICM;

            % the two VICMs of the differential inputs must match
            other_num = (-1)*in_num + 3;
            set_VICM@SumClass(obj, VICM, other_num);

            % if VOL is unset, use VICM to finish calculating VOL
            if (obj.VOL == -Inf) && isfield(obj.chart, "VOL_minus_VICM")
                % only if VOL is dependent on VICM
                obj.VOL = obj.chart.VOL_minus_VICM + VICM;
            end
        end
    end
end
classdef ActiveAvClass < AvClass
    % This is a subclass of AvClass for an active implementation.
    % Actual Av, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % Properties:
    %   fs [num]: compensation pole (Hz)
    %       *Not present for single-stage implementations
    %   fout [num]: output pole (Hz)
    %   gm_buffer [num]: transconductance of buffer stage (S)
    %   gm_OTA [num]: transconductance of OTA stage (if it exists) (S)
    %   Rs [num]: shunt resistance at the Cs node (Ohms)
    %   Cs_intentional [num]: compensation capacitor Cs value (F)
    %   Ntype [bool]: if true, means that the Gm device type is NMOS. if
    %       false, the Gm device type is PMOS. 

    properties
        fs {mustBeNumeric} = Inf % compensation pole (2-stage only)
        fout {mustBeNumeric} = Inf % output pole
    end

    properties (Hidden = true)
        gm_buffer {mustBeNumeric} = 0 % Gm of buffer stage

        % for two-stage implementations only:
        gm_OTA {mustBeNumeric} = 0 % gm of OTA stage
        Rs {mustBeNumeric} = Inf % first-stage output resistance
        Cs_intentional {mustBeNumeric} = 0 % compensation cap

        % determines Gm device type
        Ntype logical = 1
    end

    properties (Hidden = true, Access = protected)
        active = 0 % flag raised if Av has an active topology
        two_stage = 0 % flag raised if Av is a two-stage topology
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Av = ActiveAvClass(unique_name, Av_min, GBW_min, Cs, expected_CL, NP, differential, path) 
            % user may choose minimum (magnitude) specifications

            Av@AvClass(unique_name, path);

            % first try a voltage buffer, then try a two-stage amplifier
            possible = 0;
            if ~possible
                [possible, sizing_chart] = evaluate_Av_CD_buffer(abs(Av_min), GBW_min, expected_CL, NP, Av.PDK);
            end
            two_stage = ~possible;
            if ~possible
                if ~differential
                    error("For non-differential gain cells, the only option is a buffer or impedance divider. No Av cell generated!");
                end
                [possible, sizing_chart] = evaluate_Av_OTA_with_CD_buffer(abs(Av_min), GBW_min, Cs, expected_CL, NP, Av.PDK);       
            end
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No Av cell generated!")
            end

            % get transfer function parameters
            rin = sizing_chart.Rin;
            rout = sizing_chart.Rout;
            cin = sizing_chart.Cin;
            cout = sizing_chart.Cout;
            gain = sizing_chart.Av;

            % flip polarity of gain  if necessary
            if Av_min < 0
                gain = -gain;
            end

            if two_stage
                % DEFINE TRANSFER FUNCTION
                Rs = sizing_chart.Rs;
                s_BW = 1/Rs/sizing_chart.Cs;
                BW = s_BW/2/pi;
                Av_tf = tf(gain, [(1/s_BW) 1]);
                % models H(s) = gain/(1 + s/s_BW)
            else
                % DEFINE TRANSFER FUNCTION
                Av_tf = tf(gain);
                % models H(s) = Av
            end
        
            % name tf model input and output uniquely
            Av_tf.InputName = unique_name + "_in";
            Av_tf.OutputName = unique_name + "_out";       
            
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Voltage Gain', block_name);
            set_param(block_name, 'Av', num2str(gain));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');

            if two_stage
                % delete original Av response
                delete_line(block_name, "in1(t)/1", "Av/1");
                delete_line(block_name, "Av/1", "out1(t)/1")
                delete_block(block_name + "/Av");

                % add two-stage Av response
                add_block('analog_soft_cells/Two Stage Av', block_name + "/Av");
                add_line(block_name, "in1(t)/1", "Av/1");
                add_line(block_name, "Av/1", "out1(t)/1")

                Simulink.BlockDiagram.arrangeSystem(block_name);

                % unlink block from custom library so we may modify block
                set_param(block_name + "/Av",'LinkStatus','none'); 

                % add BW as a parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(BW), 'Prompt', 'Bandwidth (Hz)', 'Container', 'ParameterGroupVar');
            end
                        
            % set Av's parameters
            Av.chart = sizing_chart;
            Av.tf = Av_tf;
        
            % modify properties
            Av.input_type =  "voltage";
            Av.output_type = "voltage";

            Av.Rin = rin;
            Av.Rout = rout;
            Av.Cin = cin;
            Av.Cout = cout;

            Av.inherent_Rin = rin;
            Av.inherent_Rout = rout;
            Av.inherent_Cin = cin;
            Av.inherent_Cout = cout;

            Av.Av = gain;
            Av.differential = differential;
            Av.Ntype = sizing_chart.Ntype;
            if two_stage
                Av.fs = BW;
                Av.Rs = Rs;
                Av.Cs_intentional = Cs;

                if gain < 0
                    Av.gm_OTA = -sizing_chart.Gm;
                    Av.gm_buffer = -sizing_chart.gm_buffer;
                else
                    Av.gm_OTA = sizing_chart.Gm;
                    Av.gm_buffer = sizing_chart.gm_buffer;
                end
            else
                if gain < 0
                    Av.gm_buffer = -sizing_chart.gm_buffer;
                else
                    Av.gm_buffer = sizing_chart.gm_buffer;
                end
            end

            % set headroom limits
            Av.VOH = sizing_chart.VOH;
            Av.VOL = sizing_chart.VOL;
        end

        %% BACK-ANNOTATION
        function backannotate_gm_OTA(obj, Gm)
            % modify Gm post-simulation
            if isinf(obj.fs)
                error('ERROR: Av cell %s does not have an OTA stage! Try backannotate_gm_buffer instead!', obj.unique_name);
            end
            if Gm*obj.gm_OTA < 0
                error('ERROR: Specified Gm does not match polarity of %s''s gain! No back-annotation performed.\n', obj.unique_name);
            end

            % modifying Gm of an Av cell will change its gain by Gm/obj.Gm
            % also changes Cin if miller effect is present
            % doesn't change compensating pole or output pole
            new_Av = obj.Av*Gm/obj.gm_OTA;

            % update tf model
            obj.tf.Numerator{1} = new_Av; % adjust gain

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Av', num2str(new_Av));
            
            % modify parameters
            obj.Av = new_Av;
            obj.gm_OTA = Gm;
        end

        function backannotate_gm_buffer(obj, gm_buffer)
            % modify Gm post-simulation
            if (isfinite(obj.fs) && (gm_buffer < 0)) || (isinf(obj.fs) && (gm_buffer*obj.Av < 0))
                error('ERROR: Buffer Gm is of the wrong polarity for cell %s! No back-annotation performed.', obj.unique_name);
            end

            % NOTE: this function modifies the effects of changes in
            % gm_buffer without considering Rout, as that will be modeled
            % in backannotate_Rout. In this function then, we simply modify
            % the buffer stage gain without modifying the output pole.

            % calculate new gain
            new_Av = obj.Av * gm_buffer/obj.gm_buffer;

            % update tf model
            obj.tf.Numerator{1} = new_Av; % adjust gain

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

            if isfinite(Rout)
                % change soft cell's output impedance
                obj.modify_Rout(Rout);
    
                % update node impedance of connecting cells
                obj.reload_Rout(Rout);
            end            
        end

        function backannotate_Rs(obj, Rs)
            % modify Rout after all routing & initial simulation is
            % completed in order to improve model

            % back-annotate Rs (first-stage output impedance) for 2-stage Av
            if obj.two_stage
                % update gain
                new_Av = obj.Av*Rs/obj.Rs;

                % update BW
                new_fs = obj.fs*obj.Rs/Rs;
                s_BW = new_fs*2*pi;

                % update tf model
                obj.tf.Numerator{1} = new_Av;
                if isfinite(obj.fout)
                    s_out = obj.fout*2*pi;
                    obj.tf.Denominator{1} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
                else
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
                end
    
                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Av', num2str(new_Av));
                set_param(block_name, 'BW', num2str(new_fs));

                % modify properties
                obj.fs = new_fs;
                obj.Av = new_Av;
                obj.Rs = Rs;
            else
                fprintf(2, 'WARNING: Av cell %s is not a two-stage cell. No Rs to back-annotate.\n', obj.unique_name);
            end
        end

        function backannotate_inherent_Cin(obj, new_inherent_Cin)
            % updates the inherent Cin of this soft cell

            % calculate parasitic capacitance
            Cin_par = obj.Cin - obj.inherent_Cin;

            % update new Cin
            new_Cin = new_inherent_Cin + Cin_par;
            obj.modify_Cin(new_Cin);

            % reload source of this soft cell
            obj.reload_inherent_Cin(new_Cin, new_inherent_Cin);

            % update properties
            obj.inherent_Cin = new_inherent_Cin;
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

        %% MODEL TRANSIENT DC BEHAVIOR
        function backannotate_triode_gain(obj, p)
            % only works for 2-stage Av for now
            if isinf(obj.fs)
                error('ERROR: Triode gain back-annotation currently only supported for two-stage Av cells! No back-annotation performed.');
            end
            
            % back-annotate gain affected by triode region
            backannotate_triode_gain@SISOCellClass(obj, p, obj.Av, 1);
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node
            new_Rout = eval_parallel([obj.Rout, Rp]);
            obj.modify_Rout(new_Rout);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            % add output pole if one doesn't exist already
            if (Cp ~= 0)
                % calculate new Cout
                new_Cout = obj.Cout + Cp;
    
                if (obj.fout == Inf) && ~obj.unload_flag
                    % calculate output pole
                    s_out = 1/obj.Rout/new_Cout; 
                    new_fout = s_out/2/pi; % calculate output pole in Hz/s
    
                    % modifies the transfer function
                    tf_inputName = obj.tf.InputName{1};
                    obj.tf = obj.tf * tf(1, [(1/s_out) 1]);
                    obj.tf.InputName = tf_inputName;
    
                    % add loading pole to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
        
                    % add BW as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'fout', 'Value', num2str(new_fout), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');
    
                    % add pole to Simulink model
                    add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                    set_param(block_name + "/Output Pole", 'p', 'fout');
                    
                    % route pole block
                    delete_line(block_name, "Av/1", "out1(t)/1");
                    add_line(block_name, "Av/1", "Output Pole/1");
                    add_line(block_name, "Output Pole/1", "out1(t)/1");
    
                    Simulink.BlockDiagram.arrangeSystem(block_name);
    
                    % modify property
                    obj.fout = new_fout;
                    obj.Cout = new_Cout;
                else
                    obj.modify_Cout(new_Cout);
                end
            end
        end

        function unload_Cout(obj, ~)
            % remove output pole if we are following this stage with
            % integrator cell

            % remove fout if it exists
            if isfinite(obj.fout)
                % return tf model to original form
                if isfinite(obj.fs)
                    s_BW = obj.fs*2*pi;
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
                else
                    obj.tf.Denominator{1} = 1;
                end

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('fout');

                % reroute after removing pole block
                delete_line(block_name, "Av/1", "Output Pole/1");
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                delete_block(block_name + "/Output Pole");
                add_line(block_name, "Av/1", "out1(t)/1");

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

            if isfinite(Rout) && (Rout ~= obj.Rout)
                if isfinite(obj.fout)
                    % calculate new output pole
                    s_out = 1/Rout/obj.Cout;
                    new_fout = s_out/2/pi;

                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'fout', num2str(new_fout));

                    % update tf function
                    if isfinite(obj.fs)
                        s_BW = obj.fs*2*pi;
                        obj.tf.Denominator{1} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
                    else
                        obj.tf.Denominator{1} = [(1/s_out) 1];
                    end

                    % modify property
                    obj.fout = new_fout;
                end

                % modify property
                obj.Rout = Rout;
            end
        end

        function modify_Cout(obj, Cout, ~)
            % Cout = obj.Cout + Cload;
            % NOTE: capacitive dividers use modify_Cout_par instead

            % modify output pole if it exists
            if (Cout ~= obj.Cout)
                if isfinite(obj.fout)
                    % calculate output pole
                    s_out = 1/obj.Rout/Cout; 
                    new_fout = s_out/2/pi; % calculate output pole in Hz/s
    
                    % modify transfer function
                    if obj.two_stage
                        s_BW = obj.fs*2*pi;
                        obj.tf.Denominator{1} = [1/(s_BW*s_out) (1/s_out + 1/s_BW) 1];
                    else 
                        obj.tf.Denominator{1} = [(1/s_out) 1];
                    end
                    
                    % update simulink parameter
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'fout', num2str(new_fout));
    
                    % modify property
                    obj.fout = new_fout;
                end
    
                % modify properties
                obj.Cout = Cout;
            end
        end

        function modify_Cs(obj, Cs)
            if isinf(obj.fs)
                error('ERROR: Av cell %s does not contain Cs!', obj.unique_name);
            end

            if (Cs ~= obj.Cs_intentional)
                % calculate new BW
                s_BW = 1/Cs/obj.Rs;
                new_fs = s_BW/2/pi;

                % update tf model
                if isfinite(obj.fout)
                    s_out = obj.fout*2*pi;
                    obj.tf.Denominator{1} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
                else
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
                end

                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'BW', num2str(new_fs));

                % modify property
                obj.fs = new_fs;
    
                % modify property
                obj.Cs_intentional = Cs;
            end
        end

        %% modify set_VICM & set_VOCM
        function set_VICM(obj, VICM, ~)
            % set the input common-mode level

            % for common drain buffers, VICM & VOCM are related
            topology = obj.chart.topology;
            if matches(topology, "common drain buffer")
                obj.VICM = VICM;

                % set VOCM given VICM
                VOCM = VICM - obj.chart.VICM_minus_VOCM;
                if isnan(obj.VOCM)
                    obj.set_VOCM(VOCM);
                elseif (obj.VOCM ~= VOCM)
                    error("ERROR: Setting VICM conflicts with existing VOCM in %s common drain buffer!", obj.unique_name);
                end
            else
                obj.VICM = VICM;
            end
        end

        function set_VOCM(obj, VOCM, ~)
            % set the output common-mode level

            % for common drain buffers, VICM & VOCM are related
            topology = obj.chart.topology;
            if matches(topology, "common drain buffer") && isnan(obj.VICM)
                obj.VOCM = VOCM;

                % set VICM given VOCM
                VICM = VOCM + obj.chart.VICM_minus_VOCM;
                if isnan(obj.VICM)
                    obj.set_VICM(VICM);
                elseif (obj.VICM ~= VICM)
                    error("ERROR: Setting VOCM conflicts with existing VICM in %s common drain buffer!", obj.unique_name);
                end 
            else
                obj.VOCM = VOCM;
            end
        end
    end
end
classdef AvClass < SISOCellClass
    % This is a subclass of SISOCellClass for a voltage gain cell.
    % Actual Av, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % Additionally defines:
    %   1) Av: DC voltage gain
    %   2) fs: bandwidth of two-stage system
    %   3) fout: bandwidth (of one-stage) or non-dominant pole (of two-stage)
    %   4) Rs: first-stage output impedance (of two-stage)

    properties
        Av {mustBeNumeric} = 0
        fs {mustBeNumeric} = Inf % two-stage only
        fout {mustBeNumeric} = Inf
        fz {mustBeNumeric} = Inf % passive only
    end

    properties (Hidden = true)
        gm_buffer {mustBeNumeric} = 0

        % for two-stage Av only
        gm_OTA {mustBeNumeric} = 0 % gm of OTA stage for two-stage
        Rs {mustBeNumeric} = Inf
        Cs_intentional {mustBeNumeric} = 0; % compensation cap for two-stage

        % for passive impedance divider loading
        Cout_par {mustBeNumeric} = NaN
        Rout_par {mustBeNumeric} = NaN
    end

    properties (Hidden = true, Access = protected)
        active = 0 % flag raised if Av has an active topology
        two_stage = 0 % flag raised if Av is a two-stage topology
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Av = AvClass(unique_name, Av_min, GBW_min, Cs, expected_CL, optC, optR, differential, path) 
            % user may choose minimum (magnitude) specifications
            Av@SISOCellClass(unique_name, tf(1), path);

            % first try passive dividers, then try 1-stage buffers, then
            % try 2-stage Av's
            [possible, sizing_chart] = evaluate_Av_C_divider(abs(Av_min), optC, expected_CL);
            if ~possible
                [possible, sizing_chart] = evaluate_Av_R_divider(abs(Av_min), optR, Inf);
            end
            active = ~possible;
  
            if ~possible
                if ~differential
                    error(2, "For non-differential gain cells, the only option is an impedance divider. No Av cell generated!");
                end
                [possible, sizing_chart] = evaluate_Av_CD_buffer(abs(Av_min), GBW_min, expected_CL, Av.PDK);
            end

            two_stage = ~possible;
            if ~possible
                [possible, sizing_chart] = evaluate_Av_OTA_with_CD_buffer(abs(Av_min), GBW_min, Cs, expected_CL, Av.PDK); 
            end
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No Av cell generated!\n")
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

            if ~two_stage
                % DEFINE TRANSFER FUNCTION
                Av_tf = tf(gain);
                % models H(s) = Av
            else
                % DEFINE TRANSFER FUNCTION
                Rs = sizing_chart.Rs;
                s_BW = 1/Rs/sizing_chart.Cs;
                BW = s_BW/2/pi;
                Av_tf = tf(gain, [(1/s_BW) 1]);
                % models H(s) = gain/(1 + s/s_BW)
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
            Av.active = active;
            Av.differential = differential;
            if active
                if two_stage
                    Av.gm_OTA = sizing_chart.Gm;
                    Av.two_stage = 1;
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
            end

            % set headroom limits
            Av.VOH = sizing_chart.VOH;
            Av.VOL = sizing_chart.VOL;
        end

        %% BACK-ANNOTATION
        function backannotate_gm_OTA(obj, Gm)
            % modify Gm post-simulation
            if ~obj.two_stage
                error('ERROR: Av cell %s does not have an OTA stage! Try backannotate_gm_buffer instead!\n', obj.unique_name);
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
            if (obj.two_stage && (gm_buffer < 0)) || (~obj.two_stage && (gm_buffer*obj.Av < 0))
                error('ERROR: Buffer Gm is of the wrong polarity for cell %s! No back-annotation performed.\n', obj.unique_name);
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

            if (Rout ~= Inf)
                % change soft cell's output impedance
                obj.modify_Rout(Rout);
    
                % update node impedance of connecting cells
                obj.reload_Rout(obj, Rout);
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
                if obj.fout ~= Inf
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
            if ~obj.two_stage
                fprintf(2, 'WARNING: Triode gain back-annotation currently only supported for two-stage Av cells! No back-annotation performed.\n');
                return
            end
            
            % back-annotate gain affected by triode region
            
            % configure for AvClass
            backannotate_triode_gain@SISOCellClass(obj, p, obj.Av, 1);
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node
            if matches(obj.chart.topology, "resistive divider") 
                new_Rout_par = eval_parallel([obj.Rout_par, Rp]);
                obj.modify_Rout_par(new_Rout_par)
            else
                % calculate new Rout
                new_Rout = eval_parallel([obj.Rout, Rp]);

                if matches(obj.chart.topology, "capacitive divider") && (obj.fz == Inf) && (new_Rout ~= Inf) && ~obj.unload_flag
                    % load previously unloaded capacitive divider
                    % by setting fz and fout to non-infinite, we allow
                    % modify_Rout to update their values

                    % add pole and zero to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
        
                    % add mask parameters
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'fout', 'Value', num2str(1), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');
                    objMask.addParameter('Type', 'edit', 'Name', 'Cz', 'Value', num2str(1), 'Prompt', 'Coupling Zero Term (1/rad)', 'Container', 'ParameterGroupVar');
    
                    % add pole & zero
                    add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                    set_param(block_name + "/Output Pole", 'p', 'fout');
                    add_block('simulink/Math Operations/Gain', block_name + "/Coupling Zero Term");
                    add_block('simulink/Continuous/Derivative', block_name + "/Coupling Zero");
                    set_param(block_name + "/Coupling Zero Term", 'Gain', 'Cz');

                    % route pole and zero
                    delete_line(block_name, "Av/1", "out1(t)/1");
                    add_line(block_name, "Av/1", "Coupling Zero Term/1");
                    add_line(block_name, "Coupling Zero Term/1", "Coupling Zero/1");
                    add_line(block_name, "Coupling Zero/1", "Output Pole/1");
                    add_line(block_name, "Output Pole/1", "out1(t)/1");
                    Simulink.BlockDiagram.arrangeSystem(block_name);

                    % nullify previous Av (but keep polarity)
                    if obj.Av < 0
                        new_Av = -1;
                    else
                        new_Av = 1;
                    end
                    set_param(block_name, 'Av', num2str(new_Av));
    
                    % modify properties
                    obj.fz = 0;
                    obj.fout = 1;
                    obj.Av = new_Av;
                end

                obj.modify_Rout(new_Rout);
            end
        end

        function load_Rin(obj, Rp, ~)
            % load parasitic Rp to input node
            new_Rin = eval_parallel([obj.Rin, Rp]);
            obj.modify_Rin(new_Rin);
        end

        function load_Cin(obj, Cp, ~)
            % load parasitic Cp to input node            
            new_Cin = obj.Cin + Cp;
            obj.modify_Cin(new_Cin);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            % add output pole if one doesn't exist already
            if matches(obj.chart.topology, "capacitive divider") 
                new_Cout_par = obj.Cout_par + Cp;
                obj.modify_Cout_par(new_Cout_par)
            elseif (Cp ~= 0)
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
            if obj.fout ~= Inf
                % return tf model to original form
                if obj.two_stage
                    s_BW = obj.fs*2*pi;
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
                elseif (obj.fz == 0)
                    Cz = obj.chart.C1*obj.Rout;
                    obj.tf.Numerator{1} = [Cz 0];
                else
                    obj.tf.Denominator{1} = 1;
                end

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('fout');

                % reroute after removing pole block
                if obj.fz == 0
                    delete_line(block_name, "Coupling Zero/1", "Output Pole/1");
                    delete_line(block_name, "Output Pole/1", "out1(t)/1");
                    delete_block(block_name + "/Output Pole");
                    add_line(block_name, "Coupling Zero/1", "out1(t)/1");
                else
                    delete_line(block_name, "Av/1", "Output Pole/1");
                    delete_line(block_name, "Output Pole/1", "out1(t)/1");
                    delete_block(block_name + "/Output Pole");
                    add_line(block_name, "Av/1", "out1(t)/1");
                end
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
            % NOTE: resistive dividers use modify_Rout_par instead

            if (Rout ~= Inf) && (Rout ~= obj.Rout)
                if obj.fout ~= Inf
                    % calculate new output pole
                    s_out = 1/Rout/obj.Cout;
                    new_fout = s_out/2/pi;

                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'fout', num2str(new_fout));

                    % update tf function
                    if obj.two_stage
                        s_BW = obj.fs*2*pi;
                        obj.tf.Denominator{1} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
                    elseif obj.fz == 0
                        new_Cz = obj.chart.C1*Rout;
                        obj.tf.Numerator{1} = [new_Cz 0];
                        obj.tf.Denominator{1} = [(1/s_out) 1];

                        % update simulink model with new Cz
                        set_param(block_name, 'Cz', num2str(new_Cz));
                    else
                        obj.tf.Denominator{1} = [(1/s_out) 1];
                    end

                    % modify property
                    obj.fout = new_fout;
                elseif obj.fz == 0
                    % calculate new Cz again
                    new_Cz = obj.chart.C1*Rout;

                    % update tf model
                    obj.tf.Numerator{1} = [new_Cz 0];

                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'Cz', num2str(new_Cz));
                end

                % modify property
                obj.Rout = Rout;
            end
        end

        function modify_Rout_par(obj, Rout_par, ~)
            % NOTE: only used by resistive dividers
            % modifies p, Rout, Rin, and Av

            if (Rout_par ~= Inf) && (Rout_par ~= obj.Rout_par)
                % calculate new Rout
                R1 = obj.chart.R1; R2 = obj.chart.R2;
                inherent_Rout = R1*R2/(R1 + R2);
                new_Rout = Rout_par*inherent_Rout/(inherent_Rout + Rout_par);

                % calculate new Av
                new_Av = new_Rout/R1;
                if obj.Av < 0
                    new_Av = -new_Av;
                end

                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Av', num2str(new_Av));

                if obj.fout == Inf
                    % update tf object
                    obj.tf.Numerator{1} = new_Av;
                else
                    % calculate new output pole
                    s_out = 1/new_Rout/obj.Cout;
                    new_fout = s_out/2/pi;

                    % update tf object
                    obj.tf.Numerator{1} = new_Av;
                    obj.tf.Denominator{1} = [(1/s_out) 1];
                    
                    % update simulink model for new fout
                    set_param(block_name, 'fout', num2str(new_fout));

                    % modify property
                    obj.fout = new_fout;
                end

                % modify property
                obj.Av = new_Av;
                obj.Rout = new_Rout;
                obj.Rout_par = Rout_par;
            end
        end

        function modify_Rin(obj, Rin, ~)
            % dummy function; does nothing for Av cells

            obj.Rin = Rin;
        end

        function modify_Cin(obj, Cin, ~)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Cin = Cin;
        end

        function modify_Cout(obj, Cout, ~)
            % Cout = obj.Cout + Cload;
            % NOTE: capacitive dividers use modify_Cout_par instead

            % modify output pole if it exists
            if (Cout ~= obj.Cout)
                if obj.fout ~= Inf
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

        function modify_Cout_par(obj, Cout_par, ~)
            % NOTE: only used by capacitive dividers
            % modifies p, Cout, Cin, and Av

            if (Cout_par ~= 0) && (Cout_par ~= obj.Cout_par)
                % calculate new Cout
                C1 = obj.chart.C1; C2 = obj.chart.C2;
                new_Cout = Cout_par + C1 + C2;

                if (obj.fout ~= Inf)
                    % calculate new output pole
                    s_out = 1/new_Rout/obj.Cout;
                    new_fout = s_out/2/pi;

                    % update tf object
                    obj.tf.Denominator{1} = [(1/s_out) 1];

                    % update simulink model for new fout
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'fout', num2str(new_fout));

                    if (obj.fz ~= 0)
                        % calculate new Av
                        new_Av = C1/new_Cout;
                        if obj.Av < 0
                            new_Av = -new_Av;
                        end

                        % update tf model
                        obj.tf.Numerator{1} = new_Av;

                        % update simulink model
                        set_param(block_name, 'Av', num2str(new_Av));
                        
                        % modify property
                        obj.Av = new_Av;
                    end

                    % modify property
                    obj.fout = new_fout;
                end

                % modify property
                obj.Cout = new_Cout;
                obj.Cout_par = Cout_par;
            end
        end

        function modify_Cs(obj, Cs)
            if ~obj.two_stage
                error('ERROR: Av cell %s does not contain Cs!\n', obj.unique_name);
            end

            if (Cs ~= obj.Cs_intentional)
                % update BW if it exists
                if obj.fs ~= Inf
                    % calculate new BW
                    s_BW = 1/Cs/obj.Rs;
                    new_fs = s_BW/2/pi;
    
                    % update tf model
                    if obj.fout ~= Inf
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
                end
    
                % modify property
                obj.Cs_intentional = Cs;
            end
        end

        %% modify set_VICM & set_VOCM for passive voltage gain type
        function set_VICM(obj, VICM, ~)
            % set the input common-mode level

            % for common drain buffers & resistive dividers, VICM & VOCM are related
            topology = obj.chart.topology;
            if matches(topology, "common drain buffer")
                obj.VICM = VICM;

                % set VOCM given VICM
                VOCM = VICM - obj.chart.VICM_minus_VOCM;
                if isnan(obj.VOCM)
                    obj.set_VOCM(VOCM);
                elseif (obj.VOCM ~= VOCM)
                    error("ERROR: Setting VICM conflicts with existing VOCM in %s common drain buffer!\n", obj.unique_name);
                end
                
            elseif matches(topology, "resistive divider")
                % resistive dividers divide the entire signal
                obj.VICM = VICM;

                % set VOCM given VICM
                VOCM = obj.VICM*obj.Av;
                if isnan(obj.VOCM)
                    obj.set_VOCM(VOCM);
                elseif (obj.VOCM ~= VOCM)
                    error("ERROR: Setting VICM conflicts with existing VOCM in %s resistive voltage divider!\n", obj.unique_name);
                end
            else
                obj.VICM = VICM;
            end
        end

        function set_VOCM(obj, VOCM, ~)
            % set the output common-mode level

            % for common drain buffers & resistive dividers, VICM & VOCM are related
            topology = obj.chart.topology;
            if matches(topology, "common drain buffer") && isnan(obj.VICM)
                obj.VOCM = VOCM;

                % set VICM given VOCM
                VICM = VOCM + obj.chart.VICM_minus_VOCM;
                if isnan(obj.VICM)
                    obj.set_VICM(VICM);
                elseif (obj.VICM ~= VICM)
                    error("ERROR: Setting VOCM conflicts with existing VICM in %s common drain buffer!\n", obj.unique_name);
                end                
            elseif matches(topology, "resistive divider")
                % resistive dividers divide the entire signal
                obj.VOCM = VOCM;

                % set VICM given VOCM
                VICM = obj.VOCM/obj.Av;
                if isnan(obj.VICM)
                    obj.set_VICM(VICM);
                elseif (obj.VICM ~= VICM)
                    error("ERROR: Setting VOCM conflicts with existing VICM in %s resistive voltage divider!\n", obj.unique_name);
                end   
            else
                obj.VOCM = VOCM;
            end
        end
    end
end
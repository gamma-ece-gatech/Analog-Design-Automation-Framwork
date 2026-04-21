classdef integIVzClass < SISOCellClass
    % This is a subclass of SISOCellClass for a integrator cell.
    % Actual K, fnd, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % This topology has current-type input and voltage-type output. Unlike
    % integIVoClass, this IV integrator has high output impedance.

    % Properties:
    %   K [num]: scaling coefficient
    %   Av [num]: voltage gain of op-amp
    %   BW [num]: OTA output pole / feedback-loop bandwidth (Hz)
    %   fnd [num]: op-amp/buffer output pole / feedback-loop non-dominant
    %       pole (Hz)
    %   Gm [num]: transconductance (S)
    %   differential [bool]: if true, build this soft cell in a
    %       differential manner

    properties
        K {mustBeNumeric} = 0
        Av {mustBeNumeric} = 1
        BW {mustBeNumeric} = Inf % dominant pole
        fnd {mustBeNumeric} = Inf % non-dominant pole
    end

    properties (Hidden = true)
        Gm {mustBeNumeric} = 0
        differential logical = 0
    end

    methods    
        %% CLASS CONSTRUCTOR
        function integ = integIVzClass(unique_name, K, Av_min, fnd_min, expected_CL, differential, path)
            % user may choose minimum (magnitude) specifications
            
            % NOTE: Av represents the DC voltage gain and is needed to size
            % the integrator stage. It determines the DC gain of the
            % integrator's flat region at low frequencies.

            % DC voltage gain is represented as Gm*Rout
            integ@SISOCellClass(unique_name, tf(1), path);

            % note: K & Av must be of the same polarity!
            if K*Av_min < 0
                error("Expected K and Av must be of the same sign so gain polarity is consistent. No integ cell generated!");
            end

            % try CS stage with miller cap, then cascode stage with miller cap
            try
                sizing_chart = evaluate_integIV_CS_active_integrator(abs(K), abs(Av_min), fnd_min, expected_CL, integ.PDK);
            catch
                sizing_chart = evaluate_integIV_cascode_active_integrator(abs(K), abs(Av_min), fnd_min, expected_CL, integ.PDK);
            end

            % get tf parameters
            rin = sizing_chart.Rin;
            rout = sizing_chart.Rout;
            cin = sizing_chart.Cin;
            cout = sizing_chart.Cout;

            % DEFINE TRANSFER FUNCTION
            integ_tf = tf(K, [1 0]);
            % models int_sys = K/s
        
            % name tf model input and output uniquely
            integ_tf.InputName = unique_name + "_in";
            integ_tf.OutputName = unique_name + "_out";
        
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Integrator', block_name);

            % unlink block from custom library so we may modify block
            set_param(block_name, 'LinkStatus','none');
            set_param(block_name, 'K', num2str(K));
        
            % set integ's parameters
            integ.chart = sizing_chart;
            integ.tf = integ_tf;
        
            % K^{-1} is a capacitance
            integ.input_type =  "current";
            integ.output_type = "voltage";

            integ.Rin = rin;
            integ.Rout = rout;
            integ.Cin = cin;
            integ.Cout = cout;

            integ.inherent_Rin = rin;
            integ.inherent_Rout = rout;
            integ.inherent_Cin = cin;
            integ.inherent_Cout = cout;

            % for active integrators:
            % flip polarity of gain if necessary
            Gm = sizing_chart.Gm;
            if Av_min < 0
                Gm = -Gm;
            end
            Av = Gm*rout;

            integ.K = K;
            integ.Gm = Gm;
            integ.Av = Av;
            integ.differential = differential;

            % active integrators have a set VICM based on Vgs(Gm)
            integ.set_VICM(sizing_chart.VICM, 1);

            % set headroom limits
            integ.VOH = sizing_chart.VOH;
            integ.VOL = sizing_chart.VOL;
        end

        %% BACK-ANNOTATION
        function backannotate_Gm(obj, Gm)
            if Gm*obj.Gm < 0
                fprintf(2, 'ERROR: Specified Gm does not match polarity of %s''s gain! No back-annotation performed.\n', obj.unique_name);
                return
            end
            % modify Gm post-simulation
            % Gm affects gain (therefore Cin)
            new_Av = obj.Av*Gm/obj.Gm;

            Cp = obj.Cin - obj.inherent_Cin; % parasitic shunt cap
            new_inherent_Cin = (obj.inherent_Cin * Gm/obj.Gm);
            new_Cin = new_inherent_Cin + Cp;

            % Gm modifies the non-dominant pole (if it exists)
            s_fnd = abs(Gm)/obj.Cout;
            new_fnd = s_fnd/2/pi;

            if obj.BW ~= Inf
                % BW changes due to change in Miller capacitance
                % update tf to modify bandwidth
                s_BW = 1/obj.Rin/new_Cin; % (Rin must be finite for finite BW)
                new_BW = s_BW/2/pi;

                if obj.fnd == Inf
                    % update tf model
                    obj.tf.Numerator{1} = new_Av*obj.Rin;
                    obj.tf.Denominator{1} = [1/s_BW 1];

                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'Rm', num2str(new_Av*obj.Rin));
                    set_param(block_name, 'BW', num2str(new_BW));
                else
                    % update tf model
                    obj.tf.Numerator{1} = new_Av*obj.Rin;
                    obj.tf.Denominator{1} = [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1];

                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'Rm', num2str(new_Av*obj.Rin));
                    set_param(block_name, 'BW', num2str(new_BW));
                    set_param(block_name, 'fnd', num2str(new_fnd));

                    % modify property
                    obj.fnd = new_fnd;
                end

                % modify property
                obj.BW = new_BW;

            else % no bandwidth (and no DC gain)
                if obj.fnd ~= Inf
                    % update tf model
                    obj.tf.Denominator{1} = [(1/s_fnd) 1 0];

                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'fnd', num2str(new_fnd));

                    % modify property
                    obj.fnd = new_fnd;
                end
                % no BW and no fnd: tf = K/s is unaffected by Gm
            end

            % update Cin of all src cells
            obj.reload_inherent_Cin(new_Cin, new_inherent_Cin);

            % modify property
            obj.Gm = Gm;
            obj.Cin = new_Cin;
            obj.inherent_Cin = new_inherent_Cin;
            obj.Av = new_Av;
        end

        function backannotate_Rout(obj, Rout)
            % modify Rout after all routing & initial simulation is
            % completed in order to improve model

            % Rout input here is the actual Rout of the soft cell simulated
            % in cadence. Thus it considers all impedances at that node
            % already.

            % doesn't affect fnd, as Rout shunts away by then
            % doesn't affect H(s) = 1/sCc (original response)

            if (Rout ~= Inf)
                % change soft cell's output impedance
                obj.modify_Rout(Rout);
    
                % update node impedance of connecting cells
                obj.reload_Rout(Rout);

                % update Cin of all src cells (due to miller effect)
                obj.reload_inherent_Cin(obj.Cin, obj.inherent_Cin);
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

        %% MODEL TRANSIENT DC BEHAVIOR
        function backannotate_triode_gain(obj, p)
            % back-annotate gain affected by triode region
            
            % configure for integIVClass
            backannotate_triode_gain@SISOCellClass(obj, p, obj.Av, obj.Rin);
        end

        %% LOAD NODE IMPEDANCES
        function load_Rin(obj, Rp, ~)
            % load parasitic Rp to input node
            % create input pole if one does not already exist
            new_Rin = eval_parallel([obj.Rin, Rp]);

            if (new_Rin ~= Inf) && (obj.BW == Inf)
                % integrator becomes non-ideal with flat DC gain after Rin loading

                % modify tf model
                s_BW = 1/(obj.Cin*new_Rin);
                new_BW = s_BW/2/pi;
                if obj.fnd == Inf  
                    obj.tf.Numerator{1} = obj.Av*new_Rin;
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
                else
                    s_fnd = obj.fnd*2*pi;
                    obj.tf.Numerator{1} = obj.Av*new_Rin;
                    obj.tf.Denominator{1} = [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1];
                end

                % replace ideal BW response with finite version
                block_name = obj.path + "/" + obj.unique_name;

                % delete original Integ response
                delete_line(block_name, "in1(t)/1", "Integ/1");
                if obj.fnd == Inf 
                    delete_line(block_name, "Integ/1", "out1(t)/1")
                else
                    delete_line(block_name, "Integ/1", "Output Pole/1");         
                end
                delete_block(block_name + "/Integ");

                % add finite integrator response
                add_block('analog_soft_cells/Finite Integ', block_name + "/Integ");
                add_line(block_name, "in1(t)/1", "Integ/1");

                % reroute blocks
                if obj.fnd == Inf 
                    add_line(block_name, "Integ/1", "out1(t)/1")
                else
                    add_line(block_name, "Integ/1", "Output Pole/1");         
                end

                Simulink.BlockDiagram.arrangeSystem(block_name);
                
                % unlink block from custom library so we may modify block
                set_param(block_name + "/Integ",'LinkStatus','none'); 
                
                % add mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'Rm', 'Value', num2str(obj.Av*new_Rin), 'Prompt', 'Transimpedance (Ohms)', 'Container', 'ParameterGroupVar');
                objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(new_BW), 'Prompt', 'Miller Pole (Hz)', 'Container', 'ParameterGroupVar');

                % modify property
                obj.BW = new_BW;
                obj.Rin = new_Rin;
            else
                obj.modify_Rin(new_Rin);
            end
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            % add output pole if one doesn't exist already
            new_Cout = obj.Cout + Cp;
            
            if (obj.fnd == Inf) && ~obj.unload_flag % there is no prexisting fnd
                % calculate non-dominant pole
                s_fnd = abs(obj.Gm)/new_Cout;
                new_fnd = s_fnd/2/pi;
                    
                % modifies the transfer function
                tf_inputName = obj.tf.InputName{1};
                obj.tf = obj.tf * tf(1, [(1/s_fnd) 1]);
                obj.tf.InputName = tf_inputName;

                % add loading pole to Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % add fnd as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'fnd', 'Value', num2str(new_fnd), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');

                % add pole block to Simulink model
                add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                set_param(block_name + "/Output Pole", 'p', 'fnd');
                
                % route pole block
                delete_line(block_name, "Integ/1", "out1(t)/1");
                add_line(block_name, "Integ/1", "Output Pole/1");
                add_line(block_name, "Output Pole/1", "out1(t)/1");
                
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % modify property
                obj.Cout = new_Cout;
                obj.fnd = new_fnd;
            else
                obj.modify_Cout(new_Cout);
            end
        end

        function unload_Cout(obj, ~)
            % remove output pole if we are following this stage with
            % integrator cell

            % remove fnd if it exists
            if obj.fnd ~= Inf
                % restore tf model to original form
                if obj.BW == Inf
                    obj.tf.Denominator{1} = [1 0];
                else
                    s_BW = obj.BW*2*pi;
                    obj.tf.Denominator{1} = [1/s_BW 1];
                end

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('fnd');

                % reroute after removing pole block
                delete_line(block_name, "Integ/1", "Output Pole/1");
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                delete_block(block_name + "/Output Pole");
                add_line(block_name, "Integ/1", "out1(t)/1");
               
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % reset property
                obj.fnd = Inf;
            end

            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            % Rout = 1/(1/obj.Rout + 1/Rload);

            % doesn't affect fnd, as Rout shunts away by then
            % doesn't affect H(s) = 1/sCc (original response)
            if (Rout ~= Inf) && (Rout ~= obj.Rout)
                % Rout affects gain (therefore Cin)
                new_Av = obj.Av*Rout/obj.Rout;

                Cp = obj.Cin - obj.inherent_Cin; % parasitic shunt cap
                new_inherent_Cin = (obj.inherent_Cin * Rout/obj.Rout);
                new_Cin = new_inherent_Cin + Cp;

                if obj.BW ~= Inf
                    % update bandwidth
                    new_BW = 1/obj.Rin/new_Cin/2/pi;
                    obj.set_BW(new_BW);
                    obj.set_Av(new_Av);
                end

                % modify property
                obj.Rout = Rout;
                obj.Cin = new_Cin;
                obj.inherent_Cin = new_inherent_Cin;
                obj.Av = new_Av;
            end
        end

        function modify_Rin(obj, Rin, ~)
            % Rin = 1/(1/Rload + 1/obj.Rin);

            if (Rin ~= Inf) && (Rin ~= obj.Rin)
               if obj.BW ~= Inf
                    % modify BW
                    new_BW = 1/(obj.Cin*Rin)/2/pi;
                    obj.set_BW(new_BW);

                    % update gain via Rin
                    obj.tf.Numerator{1} = obj.Av*Rin;
                    
                    % simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'Rm', num2str(obj.Av*Rin));
                end

                % modify property
                obj.Rin = Rin;
            end
        end

        function modify_Cin(obj, Cin, ~)
            % change BW if exists
            if (Cin ~= obj.Cin)
                if obj.BW ~= Inf
                    % update tf model
                    new_BW = 1/(Cin*obj.Rin)/2/pi;
                    obj.set_BW(new_BW);
                end

                % modify property
                obj.Cin = Cin;
            end
        end

        function modify_Cout(obj, Cout, ~)
            % Cout = Cload + obj.Cout;

            if (Cout ~= obj.Cout)
                if obj.fnd ~= Inf % there is no prexisting fnd
                    % update pre-existing fnd 
                    % calculate non-dominant pole
                    new_fnd = abs(obj.Gm)/Cout/2/pi;
                    obj.set_fnd(new_fnd);
                end
            end

            % modify property
            obj.Cout = Cout;
        end

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_K(obj, K)
            if isinf(obj.BW)
                % update tf model
                obj.tf.Numerator{1} = K;
    
                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'K', num2str(K));
                
                % modify parameters
                obj.K = K;
            else
                error("integIVClass %s has no K due to finite BW!", obj.unique_name);
            end
        end

        function set_Av(obj, Av)
            % update tf model
            obj.tf.Numerator{1} = Av*obj.Rin;

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Rm', num2str(Av*obj.Rin));
            
            % modify parameters
            obj.Av = Av;
        end

        function set_BW(obj, BW)
            % update tf model
            s_BW = BW*2*pi;
            if isfinite(obj.fnd)
                % update tf model
                s_fnd = obj.fnd*2*pi;
                obj.tf.Denominator = [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1];
            else
                % update tf model
                obj.tf.Denominator = [1/s_BW 1];
            end

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'BW', num2str(BW));

            % modify property
            obj.BW = BW;
        end

        function set_fnd(obj, fnd)                    
            % update tf model
            s_fnd = fnd*2*pi;
            if isinf(obj.BW) % K/s model
                obj.tf.Denominator = [1/s_fnd 1 0];
            else
                s_BW = obj.BW*2*pi;
                obj.tf.Denominator{1} = [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1];
            end

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'fnd', num2str(fnd));

            % modify property
            obj.fnd = fnd;
        end

        function ignore_fnd(obj)     
            if ~isinf(obj.fnd)
                % update tf model
                if isinf(obj.BW) % K/s model
                    obj.tf.Denominator{1} = 1;
                else
                    s_BW = obj.BW*2*pi;
                    obj.tf.Denominator{1} = [1/s_BW  1];
                end
    
                % delete fnd block from simulink model
                block_name = obj.path + "/" + obj.unique_name;
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('fnd');
                
                % route pole block
                delete_line(block_name, "Integ/1", "Output Pole/1");
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                add_line(block_name, "Integ/1", "out1(t)/1");
                delete_block(block_name + "/Output Pole");
    
                Simulink.BlockDiagram.arrangeSystem(block_name);
    
                % modify property
                obj.fnd = Inf;
            end
        end
    end
end
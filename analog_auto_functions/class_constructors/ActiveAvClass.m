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
            Av@AvClass(unique_name, path);

            % first try a voltage buffer, then try a two-stage amplifier
            try
                sizing_chart = evaluate_Av_CD_buffer(abs(Av_min), GBW_min, expected_CL, NP, Av.PDK);
                two_stage = 0;
            catch
                if ~differential
                    error("For non-differential gain cells, the only option is a buffer, which failed to size.");
                else
                    sizing_chart = evaluate_Av_OTA_with_CD_buffer(abs(Av_min), GBW_min, Cs, expected_CL, NP, Av.PDK); 
                    two_stage = 1;
                end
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
                s_fs = 1/Rs/sizing_chart.Cs;
                fs = s_fs/2/pi;
                Av_tf = tf(gain, [(1/s_fs) 1]);
                % models H(s) = gain/(1 + s/s_fs)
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
                % add fs pole to Simulink model
                block_name = path + "/" + unique_name;
    
                % add fs as mask parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'fs', 'Value', num2str(fs), 'Prompt', 'Bandwidth (Hz)', 'Container', 'ParameterGroupVar');

                % add pole to Simulink model
                add_block('analog_soft_cells/Pole', block_name + "/Bandwidth");
                set_param(block_name + "/Bandwidth", 'p', 'fs');
                
                % route pole block
                delete_line(block_name, "in1(t)/1", "Av/1");
                add_line(block_name, "in1(t)/1", "Bandwidth/1");
                add_line(block_name, "Bandwidth/1", "Av/1");

                Simulink.BlockDiagram.arrangeSystem(block_name);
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
                Av.fs = fs;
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
            
            % correct polarity
            if obj.Av > 0
                Gm = abs(Gm);
            else
                Gm = -abs(Gm);
            end

            % modifying Gm of an Av cell will change its gain by Gm/obj.Gm
            % also changes Cin if miller effect is present
            % doesn't change compensating pole or output pole
            new_Av = obj.Av*Gm/obj.gm_OTA;
            obj.set_Av(new_Av);
            
            % modify parameters
            obj.gm_OTA = Gm;
        end

        function backannotate_gm_buffer(obj, gm_buffer)
            % modify Gm post-simulation
            if isfinite(obj.fs) 
                gm_buffer = abs(gm_buffer);
            else
                % correct polarity
                if obj.Av > 0
                    gm_buffer = abs(gm_buffer);
                else
                    gm_buffer = -abs(gm_buffer);
                end
            end

            % NOTE: this function modifies the effects of changes in
            % gm_buffer without considering Rout, as that will be modeled
            % in backannotate_Rout. In this function then, we simply modify
            % the buffer stage gain without modifying the output pole.

            % calculate new gain
            new_Av = obj.Av*gm_buffer/obj.gm_buffer;
            obj.set_Av(new_Av);

            % modify parameters
            obj.gm_buffer = gm_buffer;
        end

        function backannotate_Rs(obj, Rs)
            % modify Rout after all routing & initial simulation is
            % completed in order to improve model

            % back-annotate Rs (first-stage output impedance) for 2-stage Av
            if obj.two_stage
                % update gain
                new_Av = obj.Av*Rs/obj.Rs;
                obj.set_Av(new_Av);

                % update fs
                new_fs = 1/obj.Cs_intentional/Rs/2/pi;
                obj.set_fs(new_fs);

                % modify properties
                obj.Rs = Rs;
            else
                warning('SoftCells:general', 'WARNING: Av cell %s is not a two-stage cell. No Rs to back-annotate.', obj.unique_name);
            end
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
        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            % add output pole if one doesn't exist already

            if (Cp > 0)
                % calculate new Cout
                new_Cout = obj.Cout + Cp;

                % calculate output pole
                s_out = 1/obj.Rout/new_Cout; 
                new_fout = s_out/2/pi; % calculate output pole in Hz/s
    
                if isvalidpos(new_fout) && isinf(obj.fout) && ~obj.unload_flag
                    % modifies the transfer function
                    tf_inputName = obj.tf.InputName{1};
                    obj.tf = obj.tf * tf(1, [(1/s_out) 1]);
                    obj.tf.InputName = tf_inputName;
    
                    % add loading pole to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
        
                    % add fs as mask parameter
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

                % ensure all other dst blocks receive updated Cout
                obj.reload_Cout(new_Cout);
            end
        end

        function unload_Cout(obj, ~)
            % remove output pole if we are following this stage with
            % integrator cell

            % remove fout if it exists
            if isfinite(obj.fout)
                % return tf model to original form
                if isfinite(obj.fs)
                    s_fs = obj.fs*2*pi;
                    obj.tf.Denominator{1} = [(1/s_fs) 1];
                else
                    obj.tf.Denominator{1} = 1;
                end

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove fs from mask parameters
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
            % calculate new output pole
            new_fout = 1/Rout/obj.Cout/2/pi;
            obj.set_fout(new_fout);

            % modify property
            obj.Rout = Rout;
        end

        function modify_Cout(obj, Cout, ~)
            % NOTE: capacitive dividers use modify_Cout_par instead

            % calculate output pole
            new_fout = 1/obj.Rout/Cout/2/pi; 
            obj.set_fout(new_fout);

            % modify properties
            obj.Cout = Cout;
        end

        function modify_Cs(obj, Cs)
            if isinf(obj.fs)
                error('ERROR: Av cell %s does not contain Cs!', obj.unique_name);
            end

            % calculate new fs
            new_fs = 1/Cs/obj.Rs/2/pi;
            obj.set_fs(new_fs);

            % modify property
            obj.Cs_intentional = Cs;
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

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_fs(obj, fs)
            if isfinite(obj.fs)
                if isvalidpos(fs)
                    % update tf model
                    s_fs = fs*2*pi;
                    if isfinite(obj.fout)
                        % update tf model
                        s_fout = obj.fout*2*pi;
                        obj.tf.Denominator = [1/(s_fout*s_fs) (1/s_fs + 1/s_fout) 1];
                    else
                        % update tf model
                        obj.tf.Denominator = [1/s_fs 1];
                    end
        
                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'fs', num2str(fs));
        
                    % modify property
                    obj.fs = fs;
                else
                    error("Invalid fs :(");
                end
            end
        end

        function set_fout(obj, fout)
            if isfinite(obj.fout)
                if isvalidpos(fout)
                    % update tf model
                    s_fout = fout*2*pi;
                    if isfinite(obj.fs)
                        % update tf model
                        s_fs = obj.fs*2*pi;
                        obj.tf.Denominator = [1/(s_fout*s_fs) (1/s_fs + 1/s_fout) 1];
                    else
                        % update tf model
                        obj.tf.Denominator = [1/s_fout 1];
                    end
        
                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'fout', num2str(fout));
        
                    % modify property
                    obj.fout = fout;
                else
                    error("Invalid fout :(");
                end
            end
        end

        function ignore_fs(obj)     
            % remove fs if it exists
            
            if isfinite(obj.fs)
                % restore tf model to original form
                if isinf(obj.fout)
                    obj.tf.Denominator{1} = 1;
                else
                    s_fout = obj.fout*2*pi;
                    obj.tf.Denominator{1} = [1/s_fout 1];
                end

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove fs from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('fs');

                % reroute after removing pole block
                delete_line(block_name, "Bandwidth/1", "Av/1");
                delete_line(block_name, "in1(t)/1", "Bandwidth/1");
                delete_block(block_name + "/Bandwidth");
                add_line(block_name, "in1(t)/1", "Av/1");
               
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % reset property
                obj.fs = Inf;
            end
        end

        function ignore_fout(obj)     
            % remove fout if it exists
            
            if isfinite(obj.fout)
                % restore tf model to original form
                if isinf(obj.fs)
                    obj.tf.Denominator{1} = 1;
                else
                    s_fs = obj.fs*2*pi;
                    obj.tf.Denominator{1} = [1/s_fs 1];
                end

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove fout from mask parameters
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
        end
    end
end
classdef integIVoClass < SISOCellClass
    % This is a subclass of SISOCellClass for a integrator cell.
    % Actual K, fnd, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % This topology has current-type input and voltage-type output. Unlike
    % integIVzClass, this IV integrator specifically has low output
    % impedance.

    % Properties:
    %   K [num]: scaling coefficient
    %   Av [num]: voltage gain of op-amp
    %   BW [num]: OTA output pole / feedback-loop bandwidth (Hz)
    %   fnd [num]: op-amp/buffer output pole / feedback-loop non-dominant
    %       pole (Hz)
    %   gm_OTA [num]: transconductance of op-amp's OTA (S)
    %   Cs_intentional [num]: compensation cap value used to stabilize
    %       feedback loop (F)
    %   Rs [num]: node resistance of Cs node (Ohms)
    %   differential [bool]: if true, build this soft cell in a
    %       differential manner

    properties
        K {mustBeNumeric} = 0
        Av {mustBeNumeric} = 1
        BW {mustBeNumeric} = Inf % dominant pole
        fnd {mustBeNumeric} = Inf % non-dominant pole
    end

    properties (Hidden = true)
        gm_OTA {mustBeNumeric} = 0
        Cs_intentional {mustBeNumeric} = 0
        Rs {mustBeNumeric} = Inf
        differential logical = 0
    end

    methods    
        %% CLASS CONSTRUCTOR
        function integ = integIVoClass(unique_name, K, Av_min, GBW_min, Cs, expected_CL, differential, path)
            % user may choose minimum (magnitude) specifications
            integ@SISOCellClass(unique_name, tf(1), path);
            
            % NOTE: Av represents the DC voltage gain and is needed to size
            % the integrator stage. Since the integrator is implemented
            % with feedback, Av determines the gain error.

            % note: K & Av must be of the same polarity!
            if K*Av_min < 0
                error("Expected K and Av must be of the same sign so gain polarity is consistent. No integ cell generated!");
            end

            % try to implement an op-amp C integrator
            [possible, sizing_chart] = evaluate_integIV_OTA_with_CD_buffer(abs(K), abs(Av_min), GBW_min, Cs, expected_CL, integ.PDK);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No integ cell generated!");
            end

            % get tf parameters
            rin = sizing_chart.Rin;
            rout = sizing_chart.Rout;
            cin = sizing_chart.Cin;
            cout = sizing_chart.Cout;

            Cs = sizing_chart.Cs;
            Rs = sizing_chart.Rs;
            Av = sizing_chart.Av;
            if (K < 0)
                Av = -Av;
            end

            % calculate transfer function parameters
            s_fnd = (1 + abs(Av))/Cs/Rs;
            new_fnd = s_fnd/2/pi;

            % DEFINE TRANSFER FUNCTION
            integ_tf = tf(K, [1/s_fnd 1 0]);
        
            % name tf model input and output uniquely
            integ_tf.InputName = unique_name + "_in";
            integ_tf.OutputName = unique_name + "_out";
        
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Integrator', block_name);

            % unlink block from custom library so we may modify block
            set_param(block_name, 'LinkStatus','none');
            set_param(block_name, 'K', num2str(K));
        
            % add mask parameters
            objMask = Simulink.Mask.get(block_name);
            objMask.addParameter('Type', 'edit', 'Name', 'fnd', 'Value', num2str(new_fnd), 'Prompt', 'Op-amp Pole (Hz)', 'Container', 'ParameterGroupVar');

            % add pole block to Simulink model
            add_block('analog_soft_cells/Pole', block_name + "/Op-amp Pole");
            set_param(block_name + "/Op-amp Pole", 'p', 'fnd');
            
            % route pole block
            delete_line(block_name, "Integ/1", "out1(t)/1");
            add_line(block_name, "Integ/1", "Op-amp Pole/1");
            add_line(block_name, "Op-amp Pole/1", "out1(t)/1");

            Simulink.BlockDiagram.arrangeSystem(block_name);
           
            % set integ's parameters
            integ.chart = sizing_chart;
            integ.tf = integ_tf;
  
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
            integ.Cs_intentional = Cs;
            integ.Rs = Rs;

            % set parameters
            integ.K = K;
            integ.Av = Av;
            integ.fnd = new_fnd;
            integ.gm_OTA = sizing_chart.Gm;

            % set headroom limits
            integ.VOH = sizing_chart.VOH;
            integ.VOL = sizing_chart.VOL;

            if ~differential
                % single-ended integVV has VOCM fixed by FB loop
                integ.set_VOCM(sizing_chart.VOCM);
            end
            integ.differential = differential;
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node
            new_Rout = eval_parallel([obj.Rout, Rp]);

            obj.modify_Rout(new_Rout);
        end

        function load_Rin(obj, Rp, ~)
            % load parasitic Rp to input node
            % create input pole if one does not already exist
            new_Rin = eval_parallel([obj.Rin, Rp]);

            if (new_Rin ~= Inf) && (obj.BW == Inf)
                % integrator becomes non-ideal with flat DC gain after Rin loading

                % modify tf model
                s_BW = 1/(obj.Cin*new_Rin*(1 + abs(obj.Av)));
                new_BW = s_BW/2/pi;
                s_fnd = obj.fnd*2*pi;
                obj.tf.Numerator{1} = obj.Av*new_Rin;
                obj.tf.Denominator{1} = [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1];

                % replace ideal BW response with finite version
                block_name = obj.path + "/" + obj.unique_name;

                % delete original Integ response
                delete_line(block_name, "in1(t)/1", "Integ/1");
                delete_line(block_name, "Integ/1", "Op-amp Pole/1");
                delete_block(block_name + "/Integ");

                % add finite integrator response
                add_block('analog_soft_cells/Finite Integ', block_name + "/Integ");
                add_line(block_name, "in1(t)/1", "Integ/1");

                % reroute blocks
                add_line(block_name, "Integ/1", "Op-amp Pole/1"); 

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

        function load_Cin(obj, Cp, ~)
            % load parasitic Cp to input node
            new_Cin = obj.Cin + Cp;

            obj.modify_Cin(new_Cin);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            % add output pole if one doesn't exist already
            new_Cout = obj.Cout + Cp;
            
            obj.modify_Cout(new_Cout);
        end

        function unload_Cout(obj, ~)
            % NOTE: this class has no output pole!

            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            % Rout = 1/(1/obj.Rout + 1/Rload);

            % doesn't affect fnd, which belongs to op-amp
            % doesn't affect H(s) = 1/sCc (original response)

            % doesn't affect gain much, but model anyway
            if (Rout ~= Inf) && (Rout ~= obj.Rout)
                % Rout affects gain (therefore Cin)
                new_Av = obj.Av*Rout/obj.Rout;

                Cp = obj.Cin - obj.inherent_Cin; % parasitic shunt cap
                new_inherent_Cin = (obj.inherent_Cin * Rout/obj.Rout);
                new_Cin = new_inherent_Cin + Cp;

                if obj.BW ~= Inf
                    % update bandwidth
                    new_BW = 1/obj.Rin/new_Cin/(1 + abs(obj.Av))/2/pi;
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
                    new_BW = 1/Rin/obj.Cin/(1 + abs(obj.Av))/2/pi;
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
                    new_BW = 1/obj.Rin/Cin/(1 + abs(obj.Av))/2/pi;
                    obj.set_BW(new_BW);
                end

                % modify property
                obj.Cin = Cin;
            end
        end

        function modify_Cout(obj, Cout, ~)
            % Cout = Cload + obj.Cout;

            % modify property
            obj.Cout = Cout;
        end

        % TO DO: modify_Rs and miller effect? needed for back-annotation

        function modify_Cs(obj, Cs)
            % update non-dominant pole
            % calculate new fnd
            new_fnd = (1 + abs(obj.Av))/Cs/obj.Rs/2/pi;
            obj.set_fnd(new_fnd);

            % modify property
            obj.Cs_intentional = Cs;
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
                warning('SoftCells:general', "integIVClass %s has no K due to finite BW! Nothing was modified.", obj.unique_name);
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

            % update tf model
            s_fnd = obj.fnd*2*pi;
            obj.tf.Denominator = [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1];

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
    end
end
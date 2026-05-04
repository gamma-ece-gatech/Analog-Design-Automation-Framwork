classdef integVVClass < SISOCellClass
    % This is a subclass of SISOCellClass for a integrator cell.
    % Actual K, fnd, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % This topology has voltage-type input and voltage-type output.

    % Properties:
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
        % K {mustBeNumeric} = 0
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
        function integ = integVVClass(unique_name, K, C_ideal, Av_min, GBW_min, Cs, expected_CL, differential, path)
            % user may choose minimum (magnitude) specifications
            integ@SISOCellClass(unique_name, tf(1), path);
            
            % NOTE: Av represents the DC voltage gain and is needed to size
            % the integrator stage. Since the integrator is implemented
            % with feedback, Av determines the gain error.

            % note: K & Av must be of the same polarity!
            if K*Av_min < 0
                error("Expected K and Av must be of the same sign so gain polarity is consistent. No integ cell generated!");
            end

            % try to implement an op-amp RC integrator
            sizing_chart = evaluate_integVV_OTA_with_CD_buffer(abs(K), C_ideal, abs(Av_min), GBW_min, Cs, expected_CL, integ.PDK);

            % get tf parameters
            rin = sizing_chart.R;
            rout = sizing_chart.Rout;
            cin = sizing_chart.Cin;
            cout = sizing_chart.Cout;
            R = sizing_chart.R;
            C = sizing_chart.C;
            Cs = sizing_chart.Cs;
            Rs = sizing_chart.Rs;
            Av = sizing_chart.Av;

            % calculate transfer function parameters
            s_BW = 1/R/C/(1 + Av);
            s_fnd = (1 + Av)/Cs/Rs;
            new_BW = s_BW/2/pi;
            new_fnd = s_fnd/2/pi;

            % flip polarity of gain if necessary
            if K < 0
                Av = -Av;
            end

            % DEFINE TRANSFER FUNCTION
            integ_tf = tf(Av, [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1]);
            
            % name tf model input and output uniquely
            integ_tf.InputName = unique_name + "_in";
            integ_tf.OutputName = unique_name + "_out";
        
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Integrator', block_name);

            % unlink block from custom library so we may modify block
            set_param(block_name, 'LinkStatus','none'); 

            % add mask parameters
            objMask = Simulink.Mask.get(block_name);
            objMask.addParameter('Type', 'edit', 'Name', 'Rm', 'Value', num2str(Av), 'Prompt', 'Voltage Gain (V/V)', 'Container', 'ParameterGroupVar');
            objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(new_BW), 'Prompt', 'Miller Pole (Hz)', 'Container', 'ParameterGroupVar');
            objMask.addParameter('Type', 'edit', 'Name', 'fnd', 'Value', num2str(new_fnd), 'Prompt', 'Op-amp Pole (Hz)', 'Container', 'ParameterGroupVar');
            objMask.removeParameter('K');

            % add pole blocks to Simulink model
            add_block('analog_soft_cells/Pole', block_name + "/Bandwidth");
            set_param(block_name + "/Bandwidth", 'p', 'BW');

            add_block('analog_soft_cells/Pole', block_name + "/Non-dominant Pole");
            set_param(block_name + "/Non-dominant Pole", 'p', 'fnd');
            
            % route pole block
            delete_line(block_name, "Integ/1", "out1(t)/1");
            add_line(block_name, "Integ/1", "Bandwidth/1");
            add_line(block_name, "Bandwidth/1", "Non-dominant Pole/1");
            add_line(block_name, "Non-dominant Pole/1", "out1(t)/1");

            Simulink.BlockDiagram.arrangeSystem(block_name);

            % delete integrator from inside Integ and replace K with Rm
            integ_block = block_name + "/Integ";

            % delete integ and re-route
            delete_line(integ_block, "DC Gain/1", "Integrator/1");
            delete_line(integ_block, "Integrator/1", "Vout(t)/1");
            delete_block(integ_block + "/Integrator");
            add_line(integ_block, "DC Gain/1", "Vout(t)/1");

            Simulink.BlockDiagram.arrangeSystem(integ_block);
           
            % set integ's parameters
            integ.chart = sizing_chart;
            integ.tf = integ_tf;
  
            integ.input_type =  "voltage";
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
            % integ.K = K;
            integ.Av = Av;
            integ.BW = new_BW;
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

        %% BACK-ANNOTATION
        function backannotate_gm_OTA(obj, Gm)
            % correct polarity
            if obj.Gm >= 0
                Gm = abs(Gm);
            else
                Gm = -abs(Gm);
            end

            % modify Gm post-simulation
            % Gm affects gain (therefore also changes BW & fnd)
            new_Av = obj.Av*Gm/obj.gm_OTA;
            new_BW = obj.BW*(1 + abs(obj.Av))/(1 + abs(new_Av));
            new_fnd = obj.fnd/(1 + abs(obj.Av))*(1 + abs(new_Av));

            % update model
            obj.set_Av(new_Av);
            obj.set_BW(new_BW);
            obj.set_fnd(new_fnd);

            % modify property
            obj.gm_OTA = Gm;
        end

        function backannotate_Rs(obj, Rs)
            % modify Rout after all routing & initial simulation is
            % completed in order to improve model

            % back-annotate Rs (first-stage output impedance) for 2-stage Av
            % update gain, BW (due to gain change)
            % fnd doesn't change due to Rs cancellation in GBW term
            new_Av = obj.Av*Rs/obj.Rs;
            new_BW = obj.BW*(1 + abs(obj.Av))/(1 + abs(new_Av));
            new_fnd = (1 + abs(new_Av))/Rs/obj.Cs_intentional/2/pi;

            % update model
            obj.set_Av(new_Av);
            obj.set_BW(new_BW);
            obj.set_fnd(new_fnd);

            % modify properties
            obj.Rs = Rs;
        end

        function backannotate_Cs(obj, new_Cs)
            % back-annotate Cs of two-stage Av cell

            % since there are no other source/dest cells connected to this
            % node, just modify Cs directly
            obj.modify_Cs(new_Cs);
        end

        function backannotate_inherent_Cout(obj, new_inherent_Cout)
            % updates the inherent Cout of this soft cell

            % new_inherent_Cout includes chart.C!
            new_inherent_Cout = new_inherent_Cout + obj.chart.C;

            % calculate parasitic capacitance
            Cout_par = obj.Cout - obj.inherent_Cout;

            % update new Cout
            new_Cout = new_inherent_Cout + Cout_par;
            obj.modify_Cout(new_Cout);

            % reload any destination cells of this soft cell 
            obj.reload_Cout(new_Cout);

            % update properties
            obj.inherent_Cout = new_inherent_Cout;
        end

        %% MODIFY NODE IMPEDANCES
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
        function set_Av(obj, Av)
            if isvalid(Av)
                % update tf model
                obj.tf.Numerator{1} = Av;
    
                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, "Rm", num2str(Av));
                
                % modify parameters
                obj.Av = Av;
            else
                error("Invalid Av :(");
            end
        end

        function set_BW(obj, BW)
            % NOTE: always has BW (R/C node)
            if isvalidpos(BW)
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
            else
                error("Invalid BW :(");
            end
        end

        function set_fnd(obj, fnd) 
            if isfinite(obj.fnd) % can be removed
                if isvalidpos(fnd)
                    % update tf model
                    s_BW = obj.BW*2*pi;
                    s_fnd = fnd*2*pi;
                    obj.tf.Denominator{1} = [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1];
        
                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'fnd', num2str(fnd));
        
                    % modify property
                    obj.fnd = fnd;
                else
                    error("Invalid fnd :(");
                end
            end
        end

        function ignore_fnd(obj)     
            % remove fnd if it exists
            
            if isfinite(obj.fnd)
                % restore tf model to original form
                s_BW = obj.BW*2*pi;
                obj.tf.Denominator{1} = [1/s_BW 1];

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('fnd');

                % reroute after removing pole block
                delete_line(block_name, "Bandwidth/1", "Non-dominant Pole/1");
                delete_line(block_name, "Non-dominant Pole/1", "out1(t)/1");
                delete_block(block_name + "/Non-dominant Pole");
                add_line(block_name, "Bandwidth/1", "out1(t)/1");
               
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % reset property
                obj.fnd = Inf;
            end
        end
    end
end
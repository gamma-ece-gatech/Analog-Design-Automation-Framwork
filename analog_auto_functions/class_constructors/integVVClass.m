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

            % polarity determined by K, so Av should be unsigned
            if Av_min < 0
                error("ERROR: Polarity of integrator defined by K. Leave Av unsigned!\n");
            end

            % try to implement an op-amp RC integrator
            [possible, sizing_chart] = evaluate_integVV_OTA_with_CD_buffer(abs(K), C_ideal, Av_min, GBW_min, Cs, expected_CL, integ.PDK);
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No integ cell generated!");
            end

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

            % delete original Integ response
            delete_line(block_name, "in1(t)/1", "Integ/1");
            delete_line(block_name, "Integ/1", "out1(t)/1")
            delete_block(block_name + "/Integ");

            % add finite integrator response
            add_block('analog_soft_cells/Finite Integ', block_name + "/Integ");
            add_line(block_name, "in1(t)/1", "Integ/1");
            set_param(block_name + "/Integ", 'LinkStatus','none');

            % add pole block to Simulink model
            add_block('analog_soft_cells/Pole', block_name + "/Op-amp Pole");
            set_param(block_name + "/Op-amp Pole", 'p', 'fnd');
            
            % route pole block
            add_line(block_name, "Integ/1", "Op-amp Pole/1");
            add_line(block_name, "Op-amp Pole/1", "out1(t)/1");

            Simulink.BlockDiagram.arrangeSystem(block_name);
           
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
            if Gm < 0
                error('ERROR: Specified Gm does not match polarity of %s''s gain! No back-annotation performed.\n', obj.unique_name);
            end

            % modify Gm post-simulation
            % Gm affects gain (therefore also changes BW & fnd)
            new_Av = obj.Av*Gm/obj.gm_OTA;
            new_BW = obj.BW*(1 + abs(obj.Av))/(1 + abs(new_Av));
            s_BW = new_BW*2*pi;
            new_fnd = obj.fnd/(1 + abs(obj.Av))*(1 + abs(new_Av));
            s_fnd = new_fnd*2*pi; 

            % update tf model
            obj.tf.Numerator{1} = new_Av;
            obj.tf.Denominator{1} = [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1];

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Rm', num2str(new_Av));
            set_param(block_name, 'BW', num2str(new_BW));
            set_param(block_name, 'fnd', num2str(new_fnd));

            % modify property
            obj.gm_OTA = Gm;
            obj.BW = new_BW;
            obj.fnd = new_fnd;
            obj.Av = new_Av;
        end

        function backannotate_Rs(obj, Rs)
            % modify Rout after all routing & initial simulation is
            % completed in order to improve model

            % back-annotate Rs (first-stage output impedance) for 2-stage Av
            % update gain, BW (due to gain change)
            % fnd doesn't change due to Rs cancellation in GBW term
            new_Av = obj.Av*Rs/obj.Rs;
            new_BW = obj.BW*(1 + abs(obj.Av))/(1 + abs(new_Av));
            s_BW = new_BW*2*pi;
            s_fnd = (1 + abs(new_Av))/Rs/obj.Cs_intentional;
            new_fnd = s_fnd/2/pi;

            % update tf model
            obj.tf.Numerator{1} = new_Av;
            obj.tf.Denominator{1} = [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1];

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Rm', num2str(new_Av));
            set_param(block_name, 'BW', num2str(new_BW));
            set_param(block_name, 'fnd', num2str(new_fnd));

            % modify properties
            obj.BW = new_BW;
            obj.Av = new_Av;
            obj.Rs = Rs;
            obj.fnd = new_fnd;
        end

        function backannotate_Cs(obj, new_Cs)
            % back-annotate Cs of two-stage Av cell

            % since there are no other source/dest cells connected to this
            % node, just modify Cs directly
            obj.modify_Cs(new_Cs);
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

            % new_inherent_Cout includes chart.C!
            new_inherent_Cout = new_inherent_Cout + obj.chart.C;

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
            % for our op-amp, we are ignoring its own non-dominant pole
            new_Cout = obj.Cout + Cp;

            obj.modify_Cout(new_Cout);
        end

        function unload_Cout(obj, ~)
            % remove output pole if we are following this stage with
            % integrator cell

            % our op-amp model does not have an output pole, as we assume
            % its frequency response is extended by the RC FB loop

            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            if (Rout ~= Inf) && (Rout ~= obj.Rout)
                % since we don't include the output pole of the op-amp,
                % Rout does not affect our frequency response
                obj.Rout = Rout;
            end
        end

        function modify_Rin(obj, Rin, ~)
            % modify property
            obj.Rin = Rin;
        end

        function modify_Cin(obj, Cin, ~)
            % modify property
            obj.Cin = Cin;
        end

        function modify_Cout(obj, Cout, ~)
            % since we don't include the output pole of the op-amp,
            % Cout does not affect our frequency response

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
        function set_Av(obj, Av)
            % update tf model
            obj.tf.Numerator{1} = Av;

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, "Av", num2str(Av));
            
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
            s_BW = obj.BW*2*pi;
            s_fnd = fnd*2*pi;
            obj.tf.Denominator{1} = [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1];

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'fnd', num2str(fnd));

            % modify property
            obj.fnd = fnd;
        end
    end
end
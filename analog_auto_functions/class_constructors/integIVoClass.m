classdef integIVoClass < integIVClass
    % This is a subclass of integIVClass for a integrator cell.
    % Actual K, fnd, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % This topology has current-type input and voltage-type output. Unlike
    % integIVzClass, this IV integrator specifically has low output
    % impedance.

    % Properties:
    %   Cs_intentional [num]: compensation cap value used to stabilize
    %       feedback loop (F)
    %   Rs [num]: node resistance of Cs node (Ohms)
    %   differential [bool]: if true, build this soft cell in a
    %       differential manner

    properties (Hidden = true)
        Cs_intentional {mustBeNumeric} = 0
        Rs {mustBeNumeric} = Inf
    end

    methods    
        %% CLASS CONSTRUCTOR
        function integ = integIVoClass(unique_name, K, Av_min, GBW_min, Cs, expected_CL, differential, path)
            % user may choose minimum (magnitude) specifications
            integ@integIVClass(unique_name, K, path);
            
            % NOTE: Av represents the DC voltage gain and is needed to size
            % the integrator stage. Since the integrator is implemented
            % with feedback, Av determines the gain error.

            % note: K & Av must be of the same polarity!
            if K*Av_min < 0
                error("Expected K and Av must be of the same sign so gain polarity is consistent. No integ cell generated!");
            end

            % try to implement an op-amp C integrator
            sizing_chart = evaluate_integIV_OTA_with_CD_buffer(abs(K), abs(Av_min), GBW_min, Cs, expected_CL, integ.PDK);
            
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
        
            % MODIFY SIMULINK MODEL
            block_name = path + "/" + unique_name;
        
            % add mask parameters
            objMask = Simulink.Mask.get(block_name);
            objMask.addParameter('Type', 'edit', 'Name', 'fnd', 'Value', num2str(new_fnd), 'Prompt', 'Non-dominant Pole (Hz)', 'Container', 'ParameterGroupVar');

            % add pole block to Simulink model
            add_block('analog_soft_cells/Pole', block_name + "/Non-dominant Pole");
            set_param(block_name + "/Non-dominant Pole", 'p', 'fnd');
            
            % route pole block
            delete_line(block_name, "Integ/1", "out1(t)/1");
            add_line(block_name, "Integ/1", "Non-dominant Pole/1");
            add_line(block_name, "Non-dominant Pole/1", "out1(t)/1");

            Simulink.BlockDiagram.arrangeSystem(block_name);
           
            % set integ's parameters
            integ.chart = sizing_chart;
            integ.tf = integ_tf;

            integ.Rin = rin;
            integ.Rout = rout;
            integ.Cin = cin;zz
            integ.Cout = cout;

            integ.inherent_Rin = rin;
            integ.inherent_Rout = rout;
            integ.inherent_Cin = cin;
            integ.inherent_Cout = cout;
            integ.Cs_intentional = Cs;
            integ.Rs = Rs;

            % set parameters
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
    end
end
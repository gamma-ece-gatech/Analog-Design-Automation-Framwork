classdef integIVzClass < integIVClass
    % This is a subclass of integIVClass for a integrator cell.
    % Actual K, fnd, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % This topology has current-type input and voltage-type output. Unlike
    % integIVoClass, this IV integrator has high output impedance.

    methods    
        %% CLASS CONSTRUCTOR
        function integ = integIVzClass(unique_name, K, Av_min, fnd_min, expected_CL, differential, path)
            % user may choose minimum (magnitude) specifications
            
            % NOTE: Av represents the DC voltage gain and is needed to size
            % the integrator stage. It determines the DC gain of the
            % integrator's flat region at low frequencies.

            % DC voltage gain is represented as Gm*Rout
            integ@integIVClass(unique_name, K, path);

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
        
            % set integ's parameters
            integ.chart = sizing_chart;
            integ.tf = integ_tf;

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
            % correct polarity
            if obj.Gm >= 0
                Gm = abs(Gm);
            else
                Gm = -abs(Gm);
            end

            % modify Gm post-simulation
            % Gm affects gain (therefore Cin)
            new_Av = obj.Av*Gm/obj.Gm;
            obj.set_Av(new_Av);

            Cp = obj.Cin - obj.inherent_Cin; % parasitic shunt cap
            new_inherent_Cin = obj.inherent_Cin*(abs(new_Av) + 1);
            new_Cin = new_inherent_Cin + Cp;

            % Gm modifies the non-dominant pole (if it exists)
            s_fnd = abs(Gm)/obj.Cout;
            new_fnd = s_fnd/2/pi;
            obj.set_fnd(new_fnd);

            % update Cin
            obj.modify_Cin(new_Cin);

            % update Cin of all src cells
            obj.reload_Cin(new_Cin);

            % modify property
            obj.Gm = Gm;
            obj.inherent_Cin = new_inherent_Cin;
        end

        function backannotate_Rout(obj, Rout)
            % modify Rout after all routing & initial simulation is
            % completed in order to improve model

            % Rout input here is the actual Rout of the soft cell simulated
            % in cadence. Thus it considers all impedances at that node
            % already.

            % doesn't affect fnd, as Rout shunts away by then
            % doesn't affect H(s) = 1/sCc (original response)

            % change soft cell's output impedance
            obj.modify_Rout(Rout);

            % update node impedance of connecting cells
            obj.reload_Rout(Rout);

            % update Cin of all src cells (due to miller effect)
            obj.reload_Cin(obj.Cin);
        end

        %% MODEL TRANSIENT DC BEHAVIOR
        function backannotate_triode_gain(obj, p)
            % back-annotate gain affected by triode region
            
            % configure for integIVClass
            backannotate_triode_gain@SISOCellClass(obj, p, obj.Av, obj.Rin);
        end

        %% LOAD NODE IMPEDANCES
        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            % add output pole if one doesn't exist already

            if (Cp > 0)
                % calculate new Cout
                new_Cout = obj.Cout + Cp;
                
                % calculate non-dominant pole
                s_fnd = abs(obj.Gm)/new_Cout;
                new_fnd = s_fnd/2/pi;
    
                if isvalidpos(new_fnd) && isinf(obj.fnd) && ~obj.unload_flag                    
                    % modifies the transfer function
                    tf_inputName = obj.tf.InputName{1};
                    obj.tf = obj.tf * tf(1, [(1/s_fnd) 1]);
                    obj.tf.InputName = tf_inputName;
    
                    % add loading pole to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
        
                    % add fnd as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'fnd', 'Value', num2str(new_fnd), 'Prompt', 'Non-dominant Pole (Hz)', 'Container', 'ParameterGroupVar');
    
                    % add pole block to Simulink model
                    add_block('analog_soft_cells/Pole', block_name + "/Non-dominant Pole");
                    set_param(block_name + "/Non-dominant Pole", 'p', 'fnd');
                    
                    % route pole block
                    if isinf(obj.BW)
                        delete_line(block_name, "Integ/1", "out1(t)/1");
                        add_line(block_name, "Integ/1", "Non-dominant Pole/1");
                        add_line(block_name, "Non-dominant Pole/1", "out1(t)/1");
                    else
                        delete_line(block_name, "Bandwidth/1", "out1(t)/1");
                        add_line(block_name, "Bandwidth/1", "Non-dominant Pole/1");
                        add_line(block_name, "Non-dominant Pole/1", "out1(t)/1");
                    end
                    
                    Simulink.BlockDiagram.arrangeSystem(block_name);
    
                    % modify property
                    obj.Cout = new_Cout;
                    obj.fnd = new_fnd;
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

            % remove fnd if it exists
            obj.ignore_fnd;

            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Cout(obj, Cout, ~)
            % calculate non-dominant pole
            new_fnd = abs(obj.Gm)/Cout/2/pi;
            obj.set_fnd(new_fnd);

            % modify property
            obj.Cout = Cout;
        end
    end
end
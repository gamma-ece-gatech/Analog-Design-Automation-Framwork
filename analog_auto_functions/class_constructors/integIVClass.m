classdef integIVClass < SISOCellClass
    % This is a subclass of SISOCellClass for a integrator cell.
    % Actual K, fnd, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % This topology has current-type input and voltage-type output. It can
    % be called using its subclasses integIVzClass and integIVoClass, which
    % differentiate between the output impedance requirements.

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
        function integ = integIVClass(unique_name, K, path)
            integ@SISOCellClass(unique_name, tf(1), path);
        
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Integrator', block_name);

            % unlink block from custom library so we may modify block
            set_param(block_name, 'LinkStatus','none');
            set_param(block_name, 'K', num2str(K));
        
            % K^{-1} is a capacitance
            integ.input_type =  "current";
            integ.output_type = "voltage";

            % modify parameters
            integ.K = K;
        end

        %% BACK-ANNOTATION
        function backannotate_inherent_Cin(obj, new_inherent_Cin)
            % updates the inherent Cin of this soft cell

            % calculate parasitic capacitance
            Cin_par = obj.Cin - obj.inherent_Cin;

            % update new Cin
            new_Cin = (new_inherent_Cin + Cin_par)*(abs(obj.Av) + 1);
            obj.modify_Cin(new_Cin);

            % reload source of this soft cell
            obj.reload_Cin(new_Cin);

            % update properties
            obj.inherent_Cin = new_inherent_Cin;
        end

        %% LOAD NODE IMPEDANCES
        function load_Rin(obj, Rp, ~)
            % load parasitic Rp to input node
            % create input pole if one does not already exist

            if isfinite(Rp)
                % calculate new Rin
                new_Rin = eval_parallel([obj.Rin, Rp]);
    
                % calculate input pole
                s_BW = 1/(obj.Cin*new_Rin);
                new_BW = s_BW/2/pi;
    
                if isinf(obj.BW) && isvalidpos(new_BW)
                    % integrator becomes non-ideal with flat DC gain after Rin loading
    
                    % modify tf model
                    if isinf(obj.fnd)  
                        obj.tf.Numerator{1} = obj.Av*new_Rin;
                        obj.tf.Denominator{1} = [(1/s_BW) 1];
                    else
                        s_fnd = obj.fnd*2*pi;
                        obj.tf.Numerator{1} = obj.Av*new_Rin;
                        obj.tf.Denominator{1} = [1/(s_BW*s_fnd) (1/s_BW + 1/s_fnd) 1];
                    end
    
                    % replace ideal BW response with finite version
                    block_name = obj.path + "/" + obj.unique_name;
                    
                    % add pole to Simulink model
                    add_block('analog_soft_cells/Pole', block_name + "/Bandwidth");
                    set_param(block_name + "/Bandwidth", 'p', 'BW');
                    
                    % route pole block
                    if isinf(obj.fnd)
                        delete_line(block_name, "Integ/1", "out1(t)/1");
                        add_line(block_name, "Bandwidth/1", "out1(t)/1");
                        add_line(block_name, "Integ/1", "Bandwidth/1");
                    else
                        delete_line(block_name, "Integ/1", "Non-dominant Pole/1");
                        add_line(block_name, "Bandwidth/1", "Non-dominant Pole/1");
                        add_line(block_name, "Integ/1", "Bandwidth/1");
                    end
    
                    Simulink.BlockDiagram.arrangeSystem(block_name);
    
                    % delete integrator from inside Integ and replace K with Rm
                    integ_block = block_name + "/Integ";
    
                    % delete integ and re-route
                    delete_line(integ_block, "DC Gain/1", "Integrator/1");
                    delete_line(integ_block, "Integrator/1", "Vout(t)/1");
                    delete_block(integ_block + "/Integrator");
                    add_line(integ_block, "DC Gain/1", "Vout(t)/1");
    
                    Simulink.BlockDiagram.arrangeSystem(integ_block);
    
                    % modify mask parameters
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'Rm', 'Value', num2str(obj.Av*new_Rin), 'Prompt', 'Transimpedance (Ohms)', 'Container', 'ParameterGroupVar');
                    objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(new_BW), 'Prompt', 'Miller Pole (Hz)', 'Container', 'ParameterGroupVar');
                    objMask.removeParameter('K');
    
                    % modify property
                    obj.BW = new_BW;
                    obj.Rin = new_Rin;
                else
                    obj.modify_Rin(new_Rin);
                end
            end
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            % doesn't affect fnd, which belongs to op-amp
            % doesn't affect H(s) = 1/sCc (original response)

            % doesn't affect gain much, but model anyway
            % Rout affects gain (therefore Cin)
            new_Av = obj.Av*Rout/obj.Rout;
            obj.set_Av(new_Av);

            % calculate new Cin due to miller effect
            Cp = obj.Cin - obj.inherent_Cin; % parasitic shunt cap
            new_inherent_Cin = obj.inherent_Cin*(abs(new_Av) + 1);
            new_Cin = new_inherent_Cin + Cp;

            % update Cin
            obj.modify_Cin(new_Cin);
            obj.reload_Cin(new_Cin);

            % modify property
            obj.Rout = Rout;
            obj.inherent_Cin = new_inherent_Cin;
        end

        function modify_Rin(obj, Rin, ~)
            if isfinite(Rin) && isfinite(obj.BW)
                % update gain via Rin
                obj.tf.Numerator{1} = obj.Av*Rin;
                
                % simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Rm', num2str(obj.Av*Rin));

                % modify BW
                new_BW = 1/Rin/obj.Cin/(1 + abs(obj.Av))/2/pi;
                obj.set_BW(new_BW);
            end

            % modify property
            obj.Rin = Rin;
        end

        function modify_Cin(obj, Cin, ~)
            % change BW if exists
            % update tf model
            new_BW = 1/(Cin*obj.Rin)/2/pi;
            obj.set_BW(new_BW);

            % modify property
            obj.Cin = Cin;
        end

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_K(obj, K)
            if isinf(obj.BW)
                if isvalid(K)
                    % update tf model
                    obj.tf.Numerator{1} = K;
        
                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'K', num2str(K));
                    
                    % modify parameters
                    obj.K = K;
                else
                    error("Invalid K :(");
                end
            else
                error("integIVClass %s has no K due to finite BW! Use Av instead.", obj.unique_name);
            end
        end

        function set_Av(obj, Av)
            if isfinite(obj.BW)
                if isvalid(Av)
                    % update tf model
                    obj.tf.Numerator{1} = Av*obj.Rin;
        
                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'Rm', num2str(Av*obj.Rin));
                    
                    % modify parameters
                    obj.Av = Av;
                else
                    error("Invalid Av :(");
                end
            else
                error("integIVClass %s has no Av due to infinite BW! Use K instead.", obj.unique_name);
            end
        end

        function set_BW(obj, BW)
            if isfinite(obj.BW)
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
        end

        function set_fnd(obj, fnd)    
            if isfinite(obj.fnd)
                if isvalidpos(fnd)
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
                else
                    error("Invalid fnd :(");
                end
            end
        end

        function ignore_fnd(obj)     
            % remove fnd if it exists
            
            if isfinite(obj.fnd)
                % restore tf model to original form
                if isinf(obj.BW)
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
                if isinf(obj.BW)
                    delete_line(block_name, "Integ/1", "Non-dominant Pole/1");
                    delete_line(block_name, "Non-dominant Pole/1", "out1(t)/1");
                    delete_block(block_name + "/Non-dominant Pole");
                    add_line(block_name, "Integ/1", "out1(t)/1");
                else
                    delete_line(block_name, "Bandwidth/1", "Non-dominant Pole/1");
                    delete_line(block_name, "Non-dominant Pole/1", "out1(t)/1");
                    delete_block(block_name + "/Non-dominant Pole");
                    add_line(block_name, "Bandwidth/1", "out1(t)/1");
                end
               
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % reset property
                obj.fnd = Inf;
            end
        end
    end
end
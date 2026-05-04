classdef GmClass < SISOCellClass
    % This is a subclass of SISOCellClass for a transconductance cell.
    % Actual Gm, BW, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % NOTE: Always differential

    % Properties:
    %   Gm [num]: transconductance (S)
    %   BW [num]: bandwidth/output pole (Hz)

    properties
        Gm {mustBeNumeric} = 0
    end

    properties (Hidden = true)
        BW {mustBeNumeric} = Inf
    end

    methods     
        %% CLASS CONSTRUCTOR
        function Gm = GmClass(unique_name, Gm_min, Av_min, BW_min, expected_CL, path)
            % NOTE: If Av_min is non-zero, BW specifications will be ignored
            % If Av_min = 0, then we will size for frequency response using
            % BW specs. CL = 0 if we anticipate no intentional load.

            % DC voltage gain is represented as Gm*Rout.
            Gm@SISOCellClass(unique_name, tf(1), path);

            % note: Gm & Av must be of the same polarity if both are defined!
            if Gm_min*Av_min < 0
                error("Expected Gm and Av must be of the same sign so gain polarity is consistent. No Gm cell generated!");
            end
        
            % try 5T OTA, then telescopic OTA, then folded-cascode OTA
            vol_depends_on_vicm = 1;
            try
                sizing_chart = evaluate_Gm_5T_OTA(abs(Gm_min), abs(Av_min), BW_min, expected_CL, Gm.PDK);
            catch
                try
                    sizing_chart = evaluate_Gm_telescopic_OTA(abs(Gm_min), abs(Av_min), BW_min, expected_CL, Gm.PDK);
                catch
                    sizing_chart = evaluate_Gm_folded_cascode_OTA(abs(Gm_min), abs(Av_min), BW_min, expected_CL, Gm.PDK);
                    vol_depends_on_vicm = 0;
                end
            end

            % get tf parameters
            gm = sizing_chart.Gm;
            rout = sizing_chart.Rout;
            rin = sizing_chart.Rin;
            cin = sizing_chart.Cin;
            cout = sizing_chart.Cout;

            % flip polarity of gm if necessary
            % if Gm < 0
            %     gm = -gm;
            % end

            % DEFINE TRANSFER FUNCTION:
            Gm_tf = tf(gm);
            % models H(s) = gm

            % generate simulink model
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Transconductance', block_name);

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none'); 
            set_param(block_name, 'Gm', num2str(gm));
       
            % name tf model input and output uniquely
            Gm_tf.InputName = unique_name + "_in";
            Gm_tf.OutputName = unique_name + "_out";       
            
            % set Gm properties
            Gm.chart = sizing_chart;
            Gm.tf = Gm_tf;
    
            % set properties
            Gm.Gm = gm;
            Gm.input_type = "voltage";
            Gm.output_type = "current";

            Gm.Rin = rin;
            Gm.Rout = rout;
            Gm.Cin = cin;
            Gm.Cout = cout;

            Gm.inherent_Rin = rin;
            Gm.inherent_Rout = rout;
            Gm.inherent_Cin = cin;
            Gm.inherent_Cout = cout;

            % neither VICM & VOCM are fixed by Gm topologies
            % set headroom limitsif applicable
            Gm.VOH = sizing_chart.VOH;
            if ~vol_depends_on_vicm
                Gm.VOL = sizing_chart.VOL;
            end
        end

        %% BACK-ANNOTATION
        function backannotate_Gm(obj, Gm)
            % correct polarity
            if obj.Gm >= 0
                Gm = abs(Gm);
            else
                Gm = -abs(Gm);
            end

            % update Gm
            obj.set_Gm(Gm);
        end

        %% MODEL TRANSIENT DC BEHAVIOR
        function backannotate_triode_gain(obj, p)
            % back-annotate gain affected by triode region
            
            % configure for GmClass
            backannotate_triode_gain@SISOCellClass(obj, p, obj.Gm, 1/obj.Rout);
        end

        %% LOAD NODE IMPEDANCES
        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            % add output pole if one doesn't exist already

            if (Cp > 0)
                % calculate new Cout
                new_Cout = obj.Cout + Cp;
    
                % calculate new output pole
                s_BW = 1/obj.Rout/new_Cout; 
                new_BW = s_BW/2/pi;
    
                if isvalidpos(new_BW) && isinf(obj.BW) && ~obj.unload_flag
                    % load output pole if one doesn't exist already
    
                    % modifies the transfer function as if we loaded Cout
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
    
                    % add loading pole to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
        
                    % add BW as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(new_BW), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');
    
                    % add pole to Simulink model
                    add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                    set_param(block_name + "/Output Pole", 'p', 'BW');
                    
                    % route pole block
                    delete_line(block_name, "Gm/1", "out1(t)/1");
                    add_line(block_name, "Gm/1", "Output Pole/1");
                    add_line(block_name, "Output Pole/1", "out1(t)/1");
    
                    Simulink.BlockDiagram.arrangeSystem(block_name);
    
                    % modify properties
                    obj.BW = new_BW;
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

            % remove BW if it exists
            if isfinite(obj.BW)
                % return tf model to original form
                obj.tf.Denominator{1} = 1;

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('BW');

                % reroute after removing pole block
                delete_line(block_name, "Gm/1", "Output Pole/1");
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                delete_block(block_name + "/Output Pole");
                add_line(block_name, "Gm/1", "out1(t)/1");
               
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % reset property
                obj.BW = Inf;
            end

            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            % Rout changes BW
            new_BW = 1/Rout/obj.Cout/2/pi;
            obj.set_BW(new_BW);

            % modify property
            obj.Rout = Rout;
        end
        
        function modify_Cout(obj, Cout, ~)
            % calculate new output pole
            new_BW = 1/obj.Rout/Cout/2/pi;
            obj.set_BW(new_BW);

            % modify properties
            obj.Cout = Cout;
        end

        %% modify set_VICM to finish calculating VOL if VOL = f(VICM)
        function set_VICM(obj, VICM, ~)
            % set the input common-mode level

            % if VOL is unset, use VICM to finish calculating VOL
            if (obj.VOL == -Inf)
                obj.VOL = obj.chart.VOL_minus_VICM + VICM;
            end
            set_VICM@SISOCellClass(obj, VICM);
        end

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_Gm(obj, Gm)
            if isvalid(Gm)
                % update tf model
                obj.tf.Numerator{1} = Gm; 
    
                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Gm', num2str(Gm));
                
                % modify parameters
                obj.Gm = Gm;
            else
                error("Invalid Gm :(");
            end
        end

        function set_BW(obj, BW)
            if isfinite(obj.BW)
                if isvalidpos(BW)
                    % modify tf model
                    s_BW = BW*2*pi;
                    obj.tf.Denominator{1} = [(1/s_BW) 1];
        
                    % modify simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'BW', num2str(BW));
        
                    % modify properties
                    obj.BW = BW;
                else
                    error("Invalid BW :(");
                end
            end
        end
    end
end
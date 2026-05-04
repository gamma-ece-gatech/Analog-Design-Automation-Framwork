classdef RmClass < SISOCellClass
    % This is a subclass of SISOCellClass for a transimpedance cell.
    % Actual Rm, BW, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % Properties:
    %   Rm [num]: transimpedance (Ohms)
    %   LG [num]: feedback loop gain (plus 1) (V/V)
    %   fs [num]: op-amp bandwidth/internal pole (Hz)
    %   fout [num]: output pole (Hz)
    %   differential [bool]: if true, build this soft cell in a
    %       differential manner

    properties
        Rm {mustBeNumeric} = 0
    end

    properties (Hidden = true)
        LG {mustBeNumeric} = 0
        fs {mustBeNumeric} = Inf
        fout {mustBeNumeric} = Inf
        differential logical = 1
    end

    methods     
        %% CLASS CONSTRUCTOR
        function Rm = RmClass(unique_name, Rm_min, Av_min, BW_min, Cs, expected_CL, differential, path)
            % Av_min, BW_min, and Cs are used to size the internal op-amp, while
            % Rm_min determines the feedback resistor network

            % initialize soft cell object
            Rm@SISOCellClass(unique_name, tf(1), path);

            % note: Gm & Av must be of the same polarity if both are defined!
            if Rm_min > 0
                error("Rm must be negative! This class can only implement negative gain. No Rm cell generated.");
            end
        
            % size using gm/ID
            sizing_chart = evaluate_Rm_opamp_based(abs(Rm_min), abs(Av_min), BW_min, Cs, expected_CL, Rm.PDK);

            % get tf parameters
            rm_gain = sizing_chart.Rm; % already negative
            LG = sizing_chart.Av_opamp + 1;
            fs = 1/2/pi/sizing_chart.Rs/sizing_chart.Cs/LG;
            fout = 1/2/pi/sizing_chart.Rout/sizing_chart.Cout;
            rin = sizing_chart.Rin;
            cin = sizing_chart.Cin;
            rout = sizing_chart.Rout;
            cout = sizing_chart.Cout;

            % DEFINE TRANSFER FUNCTION:
            s_fs = fs*2*pi;
            s_fout = fout*2*pi;
            Rm_tf = tf(rm_gain, [(1/s_fs/s_fout) 1/(s_fs + s_fout) 1]);

            % generate simulink model
            block_name = path + "/" + unique_name;
            add_block('analog_soft_cells/Transimpedance', block_name);

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none'); 
            set_param(block_name, 'Rm', num2str(rm_gain));
            set_param(block_name, "fs", num2str(fs));
            set_param(block_name, "fout", num2str(fout));
       
            % name tf model input and output uniquely
            Rm_tf.InputName = unique_name + "_in";
            Rm_tf.OutputName = unique_name + "_out";       
            
            % set Gm properties
            Rm.chart = sizing_chart;
            Rm.tf = Rm_tf;
    
            % set properties
            Rm.Rm = rm_gain;
            Rm.fs = fs;
            Rm.fout = fout;
            Rm.input_type = "current";
            Rm.output_type = "voltage";
            Rm.LG = LG;

            Rm.Rin = rin;
            Rm.Rout = rout;
            Rm.Cin = cin;
            Rm.Cout = cout;

            Rm.inherent_Rin = rin;
            Rm.inherent_Rout = rout;
            Rm.inherent_Cin = cin;
            Rm.inherent_Cout = cout;

            % neither VICM & VOCM are fixed by Gm topologies
            % set headroom limits
            Rm.VOH = sizing_chart.VOH;
            Rm.VOL = sizing_chart.VOL;
            Rm.differential = differential;
        end


        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % parasitic Rp is now part of the FB loop

            if isfinite(Rp)
                % calcualte new Rout
                % new_Rout = eval_parallel([obj.Rout*obj.LG, Rp])/obj.LG;
                new_Rout = eval_parallel([obj.Rout, Rp]);
                
                % update Rout
                obj.modify_Rout(new_Rout);

                % reload Rout
                obj.reload_Rout(new_Rout);
    
                % % modify dst_block's Rin, as it is now part of the -FB loop
                % dest = obj.dst_blocks{1};
                % if ~isempty(dest.block)
                %     dest_num = length(dest.block);
                %     for g = 1:1:dest_num % immediently exit if dst_blocks is empty
                %         dest_cell = dest.block{g};
                %         dest_Rin = dest_cell.Rin(dest.port(g))/obj.LG;
                %         try
                %             dest_cell.modify_Rin(new_Rout, dest.port(i));
                %         catch
                %             % calculate new Rin_par from new_Rout
                %             new_Rin_par = extract_parallel(dest_cell.inherent_Rin(dest.port(i)), new_Rout);
                %             dest_cell.modify_Rin_par(new_Rin_par, dest.port(i));
                %         end
                %     end
                % end
            end
        end

        function load_Rin(obj, Rp, ~)
            % parasitic Rp is now part of the FB loop

            if isfinite(Rp)
                % calculate new Rin
                % new_Rin = eval_parallel([obj.Rin*obj.LG, Rp])/obj.LG;
                new_Rin = eval_parallel([obj.Rin, Rp]);
    
                % update Rin
                obj.modify_Rin(new_Rin);
    
                % % modify src_block's Rin, as it is now part of the -FB loop
                % src = obj.src_blocks{1};
                % if ~isempty(src.block)
                %     src_cell = src.block{1};
                %     src_Rout = src_cell.Rout(src.port)/obj.LG;
                %     try
                %         src_cell.modify_Rout(src_Rout, src.port);
                %     catch
                %         % calculate new Rout_par from src_Rout
                %         new_Rout_par = extract_parallel(src_cell.inherent_Rout(src.port), src_Rout);
                %         src_cell.modify_Rout_par(new_Rout_par, src.port);
                %     end
                % 
                %     % modify src_cell's other dst_blocks
                %     src_cell.reload_Rout(src_Rout);
                % end
            end
        end

        function unload_Cout(obj, ~)
            % remove output pole if we are following this stage with
            % integrator cell

            % remove output pole if it exists
            if isfinite(obj.fout)
                % modify tf model
                s_fs = obj.fs*2*pi;
                obj.tf.Denominator{1} = [1/s_fs 1];

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('fout');

                % reroute after removing pole block
                delete_line(block_name, "Op-amp Pole/1", "Output Pole/1");
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                delete_block(block_name + "/Output Pole");
                add_line(block_name, "Op-amp Pole/1", "out1(t)/1");
               
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % reset property
                obj.fout = Inf;
            end

            % set unload_flag = 1
            obj.unload_flag = 1;
        end

        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            % Rout changes fout
            new_fout = 1/Rout/obj.Cout/2/pi;
            obj.set_fout(new_fout);

            % modify property
            obj.Rout = Rout;
        end

        function modify_Cout(obj, Cout, ~)
            % Cout changes fout
            new_fout = 1/obj.Rout/Cout/2/pi;
            obj.set_fout(new_fout);

            % modify property
            obj.Cout = Cout;
        end

        %% modify set_VICM & set_VOCM to be dependent on each other
        function set_VICM(obj, VICM, ~)
            % set the input common-mode level
            obj.VICM = VICM;

            % set VOCM given VICM
            VOCM = VICM;
            if isnan(obj.VOCM)
                obj.set_VOCM(VOCM);
            elseif (obj.VOCM ~= VOCM)
                error("ERROR: Setting VICM conflicts with existing VOCM in %s %s!", obj.unique_name, obj.chart.topology);
            end 
        end

        function set_VOCM(obj, VOCM, ~)
            % set the output common-mode level
            obj.VOCM = VOCM;

            % set VICM given VOCM
            VICM = VOCM;
            if isnan(obj.VICM)
                obj.set_VICM(VICM);
            elseif (obj.VICM ~= VICM)
                error("ERROR: Setting VOCM conflicts with existing VICM in %s %s!", obj.unique_name, obj.chart.topology);
            end 
        end

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_Rm(obj, Rm)
            if isvalid(Rm)
                if Rm > 0
                    error("Rm must be negative!");
                end
    
                % update tf model
                obj.tf.Numerator{1} = Rm; 
    
                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Rm', num2str(Rm));
                
                % modify parameters
                obj.Rm = Rm;
            else
                error("Invalid Rm :(");
            end
        end

        function set_fs(obj, fs)
            % NOTE: always has fs
            if isvalidpos(fs)
                % modify tf model
                s_fs = fs*2*pi;
                s_fout = obj.fout*2*pi;
                obj.tf.Denominator{1} = [1/s_fs/s_fout 1/(s_fs + s_fout) 1];
    
                % modify simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'fs', num2str(fs));
    
                % modify properties
                obj.fs = fs;
            else
                error("Invalid fs :(");
            end
        end

        function set_fout(obj, fout)
            if isfinite(obj.fout)
                if isvalidpos(fout)
                    % modify tf model
                    s_fs = obj.fs*2*pi;
                    s_fout = fout*2*pi;
                    obj.tf.Denominator{1} = [1/s_fs/s_fout 1/(s_fs + s_fout) 1];
        
                    % modify simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'fout', num2str(fout));
        
                    % modify properties
                    obj.fout = fout;
                else
                    error("Invalid fout :(");
                end
            end
        end
    end
end
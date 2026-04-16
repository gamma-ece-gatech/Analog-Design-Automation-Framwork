classdef RpvClass < SpClass
    % This is a subclass of SpClass for a tunable impedance divider
    % cell. Actual parameters are determined by sizing possibilities using
    % Cadence design charts. The smallest device that meets specifications
    % is chosen for the design.

    % Properties:
    %   Av [num array]: DC voltage gain from each input to the system output
    %   Rout_par [num]: externally loaded shunt resistance at output node
    %       (Ohms)

    properties
        Av {mustBeNumeric} = [0, 0] % voltage gain
    end

    properties (Hidden = true)
        % for passive impedance divider loading
        Rout_par {mustBeNumeric} = Inf
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Rpv = RpvClass(unique_name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, path)
            % size Rpv through Sp Class
            Rpv@SpClass(unique_name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, path);
            sizing_chart = Rpv.chart;

            % get transfer function parameters
            Gpo = sizing_chart.Gpo;
            Rpo = sizing_chart.Rpo;
            zby = sizing_chart.zby;

            % calculate DC voltage gain
            Av1 = -Gpo*Rpo;
            Av2 = 1 + Gpo*Rpo;

            % DEFINE TRANSFER FUNCTION
            Rpv.tf.Numerator{1} = Av1.*[1/(zby*2*pi) 1];
            Rpv.tf.Numerator{2} = Av2;
            % Rpv.tf.Denominator{1} = [1/(BW*2*pi) 1];
            % Rpv.tf.Denominator{2} = [1/(BW*2*pi) 1];
        
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Tunable Impedance Divider', block_name);
            set_param(block_name, 'Av1', num2str(abs(Av1)));
            set_param(block_name, 'Av2', num2str(Av2));
            % set_param(block_name, 'BW', num2str(BW));
            set_param(block_name, 'zby', num2str(zby));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');

            % modify properties
            Rpv.output_type = "voltage";
            Rpv.Av = [Av1, Av2];
        end

        %% BACK-ANNOTATION
        function backannotate_Gpo(obj, Gpo)
            % modify Gpo post-simulation
            if Gpo < 0
                error('ERROR: Gpo must be positive! No back-annotation performed.');
            end

            % calculate new Av
            new_Av1 = -Gpo*obj.Rout;
            if isfinite(obj.Rout_par)
                new_Av2 = (1 + Gpo*obj.Rpo)*obj.Rout_par/(obj.Rpo + obj.Rout_par);
            else
                new_Av2 = (1 + Gpo*obj.Rpo);
            end

            % calculate zby (RHP)
            new_zby = obj.zby*Gpo/obj.Gpo;

            % update tf model
            obj.tf.Numerator{1} = new_Av1.*[1/(new_zby*2*pi) 1];
            obj.tf.Numerator{2} = new_Av2; 

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Av1', num2str(abs(new_Av1)));
            set_param(block_name, 'Av2', num2str(new_Av2));
            set_param(block_name, 'zby', num2str(new_zby));
            
            % modify parameters
            obj.Av = [new_Av1, new_Av2];
            obj.zby = new_zby;
            obj.Gpo = Gpo;
        end

        function backannotate_Rpo(obj, Rpo)
            % modify Rpo after all routing & initial simulation is
            % completed in order to improve model

            % all changes will be handled in modify_Rout
            Rout = eval_parallel([Rpo, obj.Rout_par]);

            if (Rout ~= Inf)
                % change soft cell's output impedance
                % calculate new Rout
                % calculate new Av
                new_Av1 = -obj.Gpo*Rout;
                if isinf(obj.Rout_par)
                    new_Av2 = (1 + obj.Gpo*Rpo);
                else
                    new_Av2 = (1 + obj.Gpo*Rpo)*obj.Rout_par/(Rpo + obj.Rout_par);
                end

                % update Av
                obj.set_Av(new_Av1, 1);
                obj.set_Av(new_Av2, 2);
          
                % update BW
                if obj.BW ~= Inf
                    % calculate new output pole
                    new_BW = 1/Rout/obj.Cout/2/pi;
                    obj.set_BW = new_BW;
                end

                % modify properties
                obj.Rout = Rout;

                % update node impedance of connecting cells
                obj.reload_Rout(Rout);
            end

            % modify properties
            obj.Rpo = Rpo;
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node
            new_Rout_par = eval_parallel([obj.Rout_par, Rp]);

            obj.modify_Rout_par(new_Rout_par);
        end
            
        %% MODIFY NODE IMPEDANCES
        function modify_Rout_par(obj, Rout_par, ~)
            if (Rout_par ~= Inf)
                % calculate new Rout
                Rout = eval_parallel([obj.Rpo, Rout_par]);

                % calculate new Av
                new_Av1 = -obj.Gpo*Rout;
                new_Av2 = (1 + obj.Gpo*obj.Rpo)*Rout_par/(obj.Rpo + Rout_par);

                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Av1', num2str(abs(new_Av1)));
                set_param(block_name, 'Av2', num2str(new_Av2));

                % update tf function
                obj.tf.Numerator{1} = new_Av1.*[1/(obj.zby*2*pi) 1];
                obj.tf.Numerator{2} = new_Av2;

                % update Rout (via superclass method)
                obj.modify_Rout(Rout);

                % % calculate new VOCM due to new Rout
                % new_VOCM = obj.chart.io*Rout_par;
                % 
                % % update all VICM of any cell connected to obj's output
                % dest = obj.dst_blocks{1}; % SISO block --> 1 dest cell
                % if ~isempty(dest)
                %     dest_num = length(dest.block);
                %     for i = 1:1:dest_num
                %         dest_cell = dest.block{i};
                % 
                %         % update VICM
                %         dest_cell.set_VICM(new_VOCM, dest.port(i));
                %     end
                % end

                % modify properties
                obj.Av = [new_Av1, new_Av2];
                obj.Rout_par = Rout_par;
                % obj.VOCM = new_VOCM;
            end
        end

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_Av(obj, Av, in_num)
            % update tf model
            if in_num == 1
                obj.tf.Numerator{1} = Av.*[1/(obj.zby*2*pi) 1];
            elseif in_num == 2 
                obj.tf.Numerator{2} = Av; 
            end

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            Av_str = "Av" + num2str(in_num);
            set_param(block_name, Av_str, num2str(abs(Av)));
            
            % modify parameters
            obj.Av(in_num) = Av;
        end
    end
end
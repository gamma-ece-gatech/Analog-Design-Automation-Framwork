classdef RpvClass < SpClass
    % This is a subclass of SpClass for a tunable impedance divider
    % cell. Actual parameters are determined by sizing possibilities using
    % Cadence design charts. The smallest device that meets specifications
    % is chosen for the design.

    % Properties:
    %   Rout_par [num]: externally loaded shunt resistance at output node
    %       (Ohms)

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
        
            % MODIFY SIMULINK MODEL
            block_name = path + "/" + unique_name;
            set_param(block_name, 'gain1', num2str(abs(Av1)));
            set_param(block_name, 'gain2', num2str(Av2));

            % modify properties
            Rpv.output_type = "voltage";
            Rpv.gain = [Av1, Av2];
        end

        %% BACK-ANNOTATION
        function backannotate_Gpo(obj, Gpo)
            % modify Gpo post-simulation
            Gpo = abs(Gpo);

            % calculate new Av1
            new_Av1 = -Gpo*obj.Rout;
            obj.set_gain(new_Av1, 1);

            % calculate new Av2
            if isfinite(obj.Rout_par)
                new_Av2 = (1 + Gpo*obj.Rpo)*obj.Rout_par/(obj.Rpo + obj.Rout_par);
            else
                new_Av2 = (1 + Gpo*obj.Rpo);
            end
            obj.set_gain(new_Av2, 2);

            % calculate zby (RHP)
            new_zby = obj.zby*Gpo/obj.Gpo;
            obj.set_zby(new_zby);
            
            % modify parameters
            obj.Gpo = Gpo;
        end

        function backannotate_Rpo(obj, Rpo)
            % modify Rpo after all routing & initial simulation is
            % completed in order to improve model

            % all changes will be handled in modify_Rout
            Rout = eval_parallel([Rpo, obj.Rout_par]);

            % calculate new Avs
            new_Av1 = -obj.Gpo*Rout;
            if isinf(obj.Rout_par)
                new_Av2 = (1 + obj.Gpo*Rpo);
            else
                new_Av2 = (1 + obj.Gpo*Rpo)*obj.Rout_par/(Rpo + obj.Rout_par);
            end

            % update Avs
            obj.set_gain(new_Av1, 1);
            obj.set_gain(new_Av2, 2);
      
            % update Rout
            obj.modify_Rout(Rout);

            % modify properties
            obj.Rpo = Rpo;
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node

            if isfinite(Rp)
                % calculate new Rout_par
                new_Rout_par = eval_parallel([obj.Rout_par, Rp]);
    
                % update Rout_par
                obj.modify_Rout_par(new_Rout_par);

                % reload Rout
                % after modify_Rout_par, obj.Rout is fully updatedd
                obj.reload_Rout(obj.Rout);
            end
        end
            
        %% MODIFY NODE IMPEDANCES
        function modify_Rout_par(obj, Rout_par, ~)
            % calculate new Rout
            Rout = eval_parallel([obj.Rpo, Rout_par]);

            % calculate new Av
            new_Av1 = -obj.Gpo*Rout;
            new_Av2 = (1 + obj.Gpo*obj.Rpo)*Rout_par/(obj.Rpo + Rout_par);

            % update model
            obj.set_gain(new_Av1, 1);
            obj.set_gain(new_Av2, 2);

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
            % obj.VOCM = new_VOCM;
        end
    end
end
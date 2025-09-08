classdef GpClass < SpClass
    % This is a subclass of SpClass for a tunable impedance cell.
    % Actual parameters are determined by sizing possibilities using
    % Cadence design charts. The smallest device that meets specifications
    % is chosen for the design.

    % Properties:
    %   Ai [num array]: DC current gain from each input to the system output

    properties
        Ai {mustBeNumeric} = [0, 0] % current gain
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Gp = GpClass(unique_name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, path)
            % size Gp through Sp Class
            Gp@SpClass(unique_name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, path);
            sizing_chart = Gp.chart;

            % get transfer function parameters
            Gpo = sizing_chart.Gpo;
            Rpo = sizing_chart.Rpo;
            zby = sizing_chart.zby;

            % calculate DC voltage gain
            Ai1 = -Gpo;
            Ai2 = (1 + Gpo*Rpo)/Rpo;

            % DEFINE TRANSFER FUNCTION
            Gp.tf.Numerator{1} = Ai1.*[1/(zby*2*pi) 1];
            Gp.tf.Numerator{2} = Ai2;
            % Gp.tf.Denominator{1} = [1/(BW*2*pi) 1];
            % Gp.tf.Denominator{2} = [1/(BW*2*pi) 1];

            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Tunable Conductance', block_name);
            set_param(block_name, 'Ai1', num2str(abs(Ai1)));
            set_param(block_name, 'Ai2', num2str(Ai2));
            % set_param(block_name, 'BW', num2str(BW));
            set_param(block_name, 'zby', num2str(zby));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');

            % modify properties
            Gp.output_type = "current";
            Gp.Ai = [Ai1, Ai2];
        end

        %% BACK-ANNOTATION
        function backannotate_Gpo(obj, Gpo)
            % modify Gpo post-simulation
            if Gpo < 0
                error('ERROR: Gpo must be positive! No back-annotation performed.');
            end

            % calculate new Ai
            new_Ai1 = -Gpo;
            new_Ai2 = (1 + Gpo*obj.Rpo)/obj.Rpo;

            % calculate zby (RHP)
            new_zby = obj.zby*Gpo/obj.Gpo;

            % update tf model
            obj.tf.Numerator{1} = new_Ai1.*[1/(new_zby*2*pi) 1];
            obj.tf.Numerator{2} = new_Ai2; 

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'Ai1', num2str(abs(new_Ai1)));
            set_param(block_name, 'Ai2', num2str(new_Ai2));
            set_param(block_name, 'zby', num2str(new_zby));
            
            % modify parameters
            obj.Ai = [new_Ai1, new_Ai2];
            obj.zby = new_zby;
            obj.Gpo = Gpo;
        end

        function backannotate_Rpo(obj, Rpo)
            % modify Rpo after all routing & initial simulation is
            % completed in order to improve model

            % all changes will be handled in modify_Rout
            Rout_par = extract_parallel(obj.Rpo, obj.Rout);
            Rout = eval_parallel([Rpo, Rout_par]);

            if (Rout ~= Inf)
                % change soft cell's output impedance
                % calculate new Rout
                % calculate new Ai2
                % new_Ai2 = (1 + obj.Gpo*Rpo)/Rpo;
                % obj.set_Ai(new_Ai2, 2);
          
                % update BW
                if obj.BW ~= Inf
                    % calculate new output pole
                    new_BW = 1/Rout/obj.Cout/2/pi;
                    obj.set_BW(new_BW);
                end

                % modify properties
                obj.Rout = Rout;

                % update node impedance of connecting cells
                obj.reload_Rout(Rout);
            end
        end

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once
        function set_Ai(obj, Ai, in_num)
            % update tf model
            if in_num == 1
                obj.tf.Numerator{1} = Ai.*[1/(obj.zby*2*pi) 1];
            elseif in_num == 2 
                obj.tf.Numerator{2} = Ai; 
            end

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            Ai_str = "Ai" + num2str(in_num);
            set_param(block_name, Ai_str, num2str(abs(Ai)));
            
            % modify parameters
            obj.Ai(in_num) = Ai;
        end
    end
end
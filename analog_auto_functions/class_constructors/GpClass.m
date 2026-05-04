classdef GpClass < SpClass
    % This is a subclass of SpClass for a tunable impedance cell.
    % Actual parameters are determined by sizing possibilities using
    % Cadence design charts. The smallest device that meets specifications
    % is chosen for the design.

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

            % MODIFY SIMULINK BLOCK
            block_name = path + "/" + unique_name;
            set_param(block_name, 'gain1', num2str(abs(Ai1)));
            set_param(block_name, 'gain2', num2str(Ai2));

            % modify properties
            Gp.output_type = "current";
            Gp.gain = [Ai1, Ai2];
        end

        %% BACK-ANNOTATION
        function backannotate_Gpo(obj, Gpo)
            % modify Gpo post-simulation
            Gpo = abs(Gpo);

            % calculate new Ai
            new_Ai1 = -Gpo;
            new_Ai2 = (1 + Gpo*obj.Rpo)/obj.Rpo;

            % calculate zby (RHP)
            new_zby = obj.zby*Gpo/obj.Gpo;

            % update model
            obj.set_zby(new_zby);
            obj.set_gain(new_Ai1, 1);
            obj.set_gain(new_Ai2, 2);
            
            % modify parameters
            obj.Gpo = Gpo;
        end

        function backannotate_Rpo(obj, Rpo)
            % modify Rpo after all routing & initial simulation is
            % completed in order to improve model

            % all changes will be handled in modify_Rout
            Rout_par = extract_parallel(obj.Rpo, obj.Rout);
            Rout = eval_parallel([Rpo, Rout_par]);

            % change soft cell's output impedance
            % calculate new Rout
            % calculate new Ai2
            new_Ai2 = (1 + obj.Gpo*Rpo)/Rpo;
            obj.set_gain(new_Ai2, 2);
      
            % update parameters
            obj.Rpo = Rpo;
            obj.modify_Rout(Rout);
        end
    end
end
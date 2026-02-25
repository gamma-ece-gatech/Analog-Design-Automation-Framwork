classdef CompClass < SumFBClass
    % This is a subclass of SumFBClass for a comparator cell.
    % Actual Av, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % NOTE: Always differential-to-single ended form. The first input port
    % represents the positive side.

    % Properties:
    %   Av [num]: DC differential voltage gain
    %   fs [num]: first-stage output pole / non-dominant pole (Hz)
    %   fout [num]: output pole / dominant pole (Hz)
    %   Gm1 [num]: transconductance of OTA stage (S)
    %   Gm2 [num]: transconductance of buffer stage (S)
    %   Rs [num]: node resistance at first-stage output (Ohms)
    %   Cs [num]: node capacitance at first-stage output (F)

    properties
        Av {mustBeNumeric} = 0
        fs {mustBeNumeric} = Inf
        fout {mustBeNumeric} = Inf
        tp_lin {mustBeNumeric} = 0
        tp_SR {mustBeNumeric} = 0
        vin_min {mustBeNumeric} = 0
    end

    properties (Hidden = true)
        Gm1 {mustBeNumeric} = 0
        Gm2 {mustBeNumeric} = 0
        Rs {mustBeNumeric} = Inf
        Cs {mustBeNumeric} = 0
    end

    methods    
        %% CLASS CONSTRUCTOR
        function comp = CompClass(unique_name, tp_min, Av_min, max_offset, expected_CL, path) 
            % user may choose minimum specifications

            % create sumblk expression
            in1_route = unique_name + "_in1";
            in2_route = unique_name + "_in2";
            out_route = unique_name + "_out";
            sumblk_expression = out_route + " = " + in1_route + " - " + in2_route;
            sum_tf = sumblk(sumblk_expression);

            comp@SumFBClass(unique_name, sum_tf, "-", path);
            comp.expression = sumblk_expression;

            % gain cannot be less than 1!
            % no point in inverting gain --> just flip input terminals
            if (Av_min <= 1)
                error("Comparator gain must be positive and greater than 1. No comp cell generated!");
            end
            
            % SIZE BOTH, PICK THE ONE WITH BEST FoM
            [possible1, sizing_chart_2_stage] = evaluate_comp_two_stage_5T_CS(tp_min, Av_min, max_offset, expected_CL, comp.PDK); 
            [possible2, sizing_chart_clamped] = evaluate_comp_clamped(tp_min, Av_min, max_offset, expected_CL, comp.PDK);
            [possible3, sizing_chart_self_biased] = evaluate_comp_self_biased(tp_min, Av_min, max_offset, expected_CL, comp.PDK);
            if ~(possible1 || possible2 || possible3)
                error("This combination of specifications is not possible to implement in hardware. No comp cell generated!");
            else
                % evaluate quiescent current draw of each topology
                if possible1
                    IQ1 = 2*sizing_chart_2_stage.ID1 + 2*sizing_chart_2_stage.ID2;
                    % offset1 = sizing_chart_2_stage.offset;
                else
                    IQ1 = Inf;
                    % offset1 = Inf;
                end
                if possible2
                    IQ2 = (2 + 2*sizing_chart_clamped.B)*sizing_chart_clamped.ID;
                    % offset2 = sizing_chart_clamped.offset;
                else
                    IQ2 = Inf;
                    % offset2 = Inf;
                end
                if possible3
                    IQ3 = 2*sizing_chart_self_biased.ID;
                    % offset3 = sizing_chart_self_biased.offset;
                else
                    IQ3 = Inf;
                    % offset3 = Inf;
                end

                % pick possible iteration with best FoM
                % FoMs = [IQ1*offset1, IQ2*offset2, IQ3*offset3];
                FoMs = [IQ1, IQ2, IQ3];
                [~, min_index] = min(FoMs);
                switch min_index
                    case 1
                        sizing_chart = sizing_chart_2_stage;
                    case 2
                        sizing_chart = sizing_chart_clamped;
                    case 3
                        sizing_chart = sizing_chart_self_biased;
                end
            end

            % get transfer function parameters
            VOH = sizing_chart.VOH;
            VOL = sizing_chart.VOL;
            rin = sizing_chart.Rin;
            rout = sizing_chart.Rout;
            cin = sizing_chart.Cin;
            cout = sizing_chart.Cout;
            Rs = sizing_chart.Rs;
            Cs = sizing_chart.Cs;
            gain = sizing_chart.Av;
            VOCM = comp.VDD/2;

            % calculate poles & zeros
            s_fs = 1/Rs/Cs;
            fs = s_fs/2/pi;
            s_fout = 1/rout/cout;
            fout = s_fout/2/pi;

            % DEFINE TRANSFER FUNCTION
            comp.tf.Numerator{1} = gain;
            comp.tf.Denominator{1} = [1/(s_fs*s_fout) (1/s_fs + 1/s_fout) 1];
            comp.tf.Numerator{2} = -gain;
            comp.tf.Denominator{2} = [1/(s_fs*s_fout) (1/s_fs + 1/s_fout) 1];
        
            % name tf model input and output uniquely
            comp.tf.InputName{1} = char(in1_route);
            comp.tf.InputName{2} = char(in2_route);
            comp.tf.OutputName = char(out_route);     
            
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Comparator', block_name);
            set_param(block_name, 'Av', num2str(gain));
            set_param(block_name, 'VOH', num2str(VOH - VOCM));
            set_param(block_name, 'VOL', num2str(VOL - VOCM));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');

            % name propagation delay probe
            set_param(block_name  + "/tp Probe", 'VariableName', unique_name + "_tp");

            % based on topology, edit tp calculation equation if necessary
            if matches(sizing_chart.topology, "two-stage 5T OTA-CS")
                % set MATLAB function expression
                tp_calc = block_name + "/tp Calculator";
                config = get_param(tp_calc, "MATLABFunctionConfiguration");
                
                % set tpp to have infinite slewing speed/rate
                config.FunctionScript = strrep(config.FunctionScript, "tpp = max(tp_SR, tp_lin);", "tpp = tp_lin;");
            end

            % set Av's parameters
            comp.chart = sizing_chart;
        
            % modify properties
            comp.input_type = "voltage";
            comp.output_type = "voltage";

            comp.Rin = [rin, rin];
            comp.Rout = rout;
            comp.Cin = [cin, cin];
            comp.Cout = cout;

            comp.inherent_Rin = [rin, rin];
            comp.inherent_Rout = rout;
            comp.inherent_Cin = [cin, cin];
            comp.inherent_Cout = cout;

            comp.Av = gain;
            comp.Gm1 = sizing_chart.Gm1;
            if isfield(sizing_chart, "Gm2")
                comp.Gm2 = sizing_chart.Gm2;
            else
                comp.Gm2 = NaN;
            end
            comp.fs = fs;
            comp.fout = fout;
            comp.Rs = Rs;
            comp.Cs = Cs;

            % set headroom limits
            comp.VOH = VOH;
            comp.VOL = VOL;
            comp.set_VOCM(VOCM); % guess

            % set timing parameters
            comp.set_timing;
        end

        %% BACK-ANNOTATION
        function backannotate_Gm1(obj, Gm1)
            if (Gm1 < 0)
                error('ERROR: Gm1 is of the wrong polarity for cell %s! No back-annotation performed.', obj.unique_name);
            end

            % modifying Gm of an Av cell will change its gain by Gm/obj.Gm
            new_Av = obj.Av*Gm1/obj.Gm1;
            obj.set_Av(new_Av);

            % update properties
            obj.Gm1 = Gm1;
        end

        function backannotate_Gm2(obj, Gm2)
            if (Gm2 < 0)
                error('ERROR: Gm2 is of the wrong polarity for cell %s! No back-annotation performed.', obj.unique_name);
            end

            % modifying Gm of an Av cell will change its gain by Gm/obj.Gm
            new_Av = obj.Av*Gm2/obj.Gm2;
            obj.set_Av(new_Av);

            % update properties
            obj.Gm2 = Gm2;
        end

        function backannotate_Rout(obj, Rout)
            % modify Rout after all routing & initial simulation is
            % completed in order to improve model

            % Rout input here is the actual Rout of the soft cell simulated
            % in cadence. Thus it considers all impedances at that node
            % already.

            if (Rout ~= Inf)
                % change soft cell's output impedance
                obj.modify_Rout(Rout);

                % now, reload input of all cells that this cell feeds
                dest = obj.dst_blocks{1};
                if ~isempty(dest)
                    dest_num = length(dest.block);
                    for i = 1:1:dest_num
                        dest_cell = dest.block{i};
                        dest_cell.modify_Rin(Rout, dest.port(i));
                    end
                end
            end            
        end

        function backannotate_Rs(obj, Rs)
            % modify Rout after all routing & initial simulation is
            % completed in order to improve model

            % back-annotate Rs (first-stage output impedance)
            % update gain
            if ~isnan(obj.Gm2)
                new_Av = obj.Gm1*obj.Gm2*Rs*obj.Rout;
                obj.set_Av(new_Av);
            end
            
            % update BW
            new_fs = 1/obj.Cs/Rs/2/pi;
            obj.set_fs(new_fs);

            % modify properties
            obj.Rs = Rs;
        end

        function backannotate_inherent_Cin(obj, new_inherent_Cin, in_num)
            % updates the inherent Cin of this soft cell

            % calculate parasitic capacitance
            Cin_par = obj.Cin(in_num) - obj.inherent_Cin(in_num);

            % update new Cin
            new_Cin = new_inherent_Cin + Cin_par;
            obj.modify_Cin(new_Cin, in_num);

            % reload source of this soft cell
            obj.reload_inherent_Cin(in_num, new_Cin, new_inherent_Cin);

            % update properties
            obj.inherent_Cin(in_num) = new_inherent_Cin;
        end

        function backannotate_inherent_Cout(obj, new_inherent_Cout)
            % updates the inherent Cout of this soft cell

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

        function backannotate_Cs(obj, new_Cs)
            % back-annotate Cs of two-stage Av cell

            % since there are no other source/dest cells connected to this
            % node, just modify Cs directly
            obj.modify_Cs(new_Cs);
        end

        %% COMPUTE PROPAGATION TIME
        function set_timing(obj)
            % This function takes the sizing/small-signal parameters and uses it to
            % approximate the comparator propagation delay.
        
            % calculate slewing delay
            SR = obj.chart.Iout/obj.Cout;
            new_tp_SR = (obj.VOH - obj.VOL)/2/SR;
        
            % calculate linear delay (with worst-case k = 1)
            m = obj.fout/obj.fs;
            new_tp_lin = 1/(2*pi*obj.fs)/sqrt(m);

            % calculate minimum input level
            % has a lower bound of 10 mV
            new_vin_min = max((obj.VOH - obj.VOL)/obj.Av, 0.01);
        
            % set soft cell timing properties
            obj.vin_min = new_vin_min;
            obj.tp_SR = new_tp_SR;
            obj.tp_lin = new_tp_lin;

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'vin_min', num2str(new_vin_min));
            set_param(block_name, 'tp_lin', num2str(new_tp_lin));
            set_param(block_name, 'tp_SR', num2str(new_tp_SR));
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node
            new_Rout = eval_parallel([obj.Rout, Rp]);

            obj.modify_Rout(new_Rout);
        end

        function load_Rin(obj, Rp, in_num)
            % load parasitic Rp to input node
            new_Rin = eval_parallel([obj.Rin(in_num), Rp]);

            obj.modify_Rin(new_Rin, in_num);
        end

        function load_Cin(obj, Cp, in_num)
            % load parasitic Cp to input node            
            new_Cin = obj.Cin(in_num) + Cp;

            obj.modify_Cin(new_Cin, in_num);
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node            
            new_Cout = obj.Cout + Cp;

            obj.modify_Cout(new_Cout);
        end

        % NOTE: cannot accomodate unload_Cout in its current iteration
            
        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            % Rout = 1/(1/obj.Rout + 1/Rload);

            if (Rout ~= Inf) && (Rout ~= obj.Rout)
                if obj.fout ~= Inf
                    % calculate new output pole
                    new_fout = 1/Rout/obj.Cout/2/pi;
                    obj.set_fout(new_fout);
                end

                % calculate new gain
                if isnan(obj.Gm2)
                    new_Av = obj.Gm1*Rout;
                else
                    new_Av = obj.Gm1*obj.Gm2*obj.Rs*Rout;
                end
                obj.set_Av(new_Av);

                % modify property
                obj.Rout = Rout;
            end
        end

        function modify_Rin(obj, Rin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Rin(in_num) = Rin;
        end

        function modify_Cin(obj, Cin, in_num)
            % Cin*Rin is modeled in the output pole of the preceeding stage already

            obj.Cin(in_num) = Cin;
        end

        function modify_Cout(obj, Cout, ~)
            % Cout = obj.Cout + Cload;

            % modify output pole if it exists
            if obj.fout ~= Inf
                % calculate output pole
                new_fout = 1/obj.Rout/Cout/2/pi;
                obj.set_fout(new_fout);
            end

            % modify properties
            obj.Cout = Cout;
        end

        function modify_Cs(obj, Cs)
            % update BW if it exists
            if obj.fs ~= Inf
                % calculate new BW
                new_fs = 1/Cs/obj.Rs/2/pi;
                obj.set_fs(new_fs);
            end

            % modify property
            obj.Cs = Cs;
        end

        %% modify set_VICM & set_VOCM
        function set_VICM(obj, VICM, in_num)
            % set the input common-mode level
            obj.VICM(in_num) = VICM;

            % the two VICMs of the differential inputs must match
            other_num = (-1)*in_num + 3;
            set_VICM@SumClass(obj, VICM, other_num);
        end

        function set_VOCM(obj, VOCM, ~)
            % set the input common-mode level
            obj.VOCM = VOCM;

            % adjust VOH & VOL
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, 'VOH', num2str(obj.VOH - VOCM));
            set_param(block_name, 'VOL', num2str(obj.VOL - VOCM));
        end

        %% SET FUNCTIONS
        % update both MATLAB & Simulink models at once

        function set_Av(obj, Av)
            % update tf model
            obj.tf.Numerator{1} = obj.tf.Numerator{1}.*Av./(obj.Av);
            obj.tf.Numerator{2} = -1*abs(obj.tf.Numerator{2}.*Av./(obj.Av)); % ensure Av2 < 0

            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, "Av", num2str(abs(Av)));
            
            % modify parameters
            obj.Av = Av;

            % update timing
            obj.set_timing;
        end

        function set_adj(obj, adj)
            % update simulink model
            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name, "adj", num2str(abs(adj)));
        end

        function set_fs(obj, fs)
            % update tf model
            s_BW = fs*2*pi;
            if isinf(obj.fout)
                obj.tf.Denominator{1} = [1/s_BW 1];
                obj.tf.Denominator{2} = [1/s_BW 1];
            else
                s_out = obj.fout*2*pi;
                obj.tf.Denominator{1} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
                obj.tf.Denominator{2} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
            end

            % modify property
            obj.fs = fs;

            % update timing
            obj.set_timing;
        end

        function set_fout(obj, fout)
            % update tf model
            s_out = fout*2*pi;
            if isinf(obj.fs)
                obj.tf.Denominator{1} = [1/s_out 1];
                obj.tf.Denominator{2} = [1/s_out 1];
            else
                s_BW = obj.fs*2*pi;
                obj.tf.Denominator{1} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
                obj.tf.Denominator{2} = [1/(s_BW*s_out) (1/s_BW + 1/s_out) 1];
            end

            % modify property
            obj.fout = fout;

            % update timing
            obj.set_timing;
        end
    end
end
classdef PassiveAvClass < AvClass
    % This is a subclass of AvClass for a passive implementation.
    % Actual Av, etc. are determined by possible hardware topologies 
    % that may be used to implement the system. Of all possible
    % topologies, the simplest one that may satisfy requirements is chosen.

    % Properties:
    %   BW [num]: bandwidth / output pole (Hz)
    %   zc [num]: feed-forward zero (Hz)
    %       *Present in capacitive dividers
    %   Cout_par [num]: externally loaded shunt capacitance at output node
    %       (F)
    %   Rout_par [num]: externally loaded shunt resistance at output node
    %       (Ohms)

    properties
        BW {mustBeNumeric} = Inf % output pole
        zc {mustBeNumeric} = Inf % feed-forward zero
    end

    properties (Hidden = true)
        Cin_par {mustBeNumeric} = 0
        Rin_par {mustBeNumeric} = Inf
        Cout_par {mustBeNumeric} = 0
        Rout_par {mustBeNumeric} = Inf
    end

    methods    
        %% CLASS CONSTRUCTOR
        function Av = PassiveAvClass(unique_name, Av_min, vocm, iQ, GBW, expected_CL, differential, path) 
            % user may choose minimum (magnitude) specifications
            Av@AvClass(unique_name, path);

            % if iq = 0 (expected quiescent current draw), then it must be
            % a capacitive divider. else, use a resistive divider. 
            FF_zero = 0;
            if iQ > 0
                if ~isnan(GBW) && (GBW > 0) % if argument GBW is finite, try with Cs
                    [possible, sizing_chart] = evaluate_Av_R_divider_with_Cs(abs(Av_min), vocm, iQ, Inf, GBW, Av.PDK);
                    FF_zero = possible;

                    if ~possible
                        % if finite Cs cannot be calculated, do not use Cs
                        [possible, sizing_chart] = evaluate_Av_R_divider(abs(Av_min), vocm, iQ, Inf, Av.PDK);
                    end
                else
                    [possible, sizing_chart] = evaluate_Av_R_divider(abs(Av_min), vocm, iQ, Inf, Av.PDK);
                end
            else
                % by default, start with C1 = 1e-12 for the capacitive
                % divider sizing
                [possible, sizing_chart] = evaluate_Av_C_divider(abs(Av_min), 1e-12, expected_CL, Av.PDK);
            end
            if ~possible
                error("This combination of specifications is not possible to implement in hardware. No Av cell generated!")
            end

            % get transfer function parameters
            rin = sizing_chart.Rin;
            rout = sizing_chart.Rout;
            cin = sizing_chart.Cin;
            cout = sizing_chart.Cout;
            gain = sizing_chart.Av;

            % flip polarity of gain  if necessary
            if Av_min < 0
                gain = -gain;
            end

            % DEFINE TRANSFER FUNCTION
            if FF_zero
                zc = sizing_chart.zs;
                s_zc = zc*2*pi;
                Av_tf = tf(gain.*[1/s_zc 1], 1); % add FF zero
                Av.zc = zc;
            else
                Av_tf = tf(gain);
            end 

            % name tf model input and output uniquely
            Av_tf.InputName = unique_name + "_in";
            Av_tf.OutputName = unique_name + "_out";       
            
            % GENERATE SIMULINK MODEL
            block_name = path + "/" + unique_name;
            
            add_block('analog_soft_cells/Voltage Gain', block_name);
            set_param(block_name, 'Av', num2str(gain));

            % unlink block from custom library so we may modify block
            set_param(path + "/" + unique_name,'LinkStatus','none');
            
            if FF_zero
                % add zc as a parameter
                objMask = Simulink.Mask.get(block_name);
                objMask.addParameter('Type', 'edit', 'Name', 'zc', 'Value', num2str(zc), 'Prompt', 'Feed-forward Zero (Hz)', 'Container', 'ParameterGroupVar');
                    
                % add & route zc to simulink model
                add_block('analog_soft_cells/Zero', block_name + "/Feed-forward Zero");
                set_param(block_name + "/Feed-forward Zero", 'z', 'zc');
                delete_line(block_name, "in1(t)/1", "Av/1");
                add_line(block_name, "in1(t)/1", "Feed-forward Zero/1");
                add_line(block_name, "Feed-forward Zero/1", "Av/1");
                Simulink.BlockDiagram.arrangeSystem(block_name);
            end
                        
            % set Av's parameters
            Av.chart = sizing_chart;
            Av.tf = Av_tf;
        
            % modify properties
            Av.input_type =  "voltage";
            Av.output_type = "voltage";

            Av.Rin = rin;
            Av.Rout = rout;
            Av.Cin = cin;
            Av.Cout = cout;

            Av.inherent_Rin = rin;
            Av.inherent_Rout = rout;
            Av.inherent_Cin = cin;
            Av.inherent_Cout = cout;

            Av.Av = gain;
            Av.differential = differential;

            % set headroom limits
            Av.VOH = sizing_chart.VOH;
            Av.VOL = sizing_chart.VOL;

            % if resistive divider-type, set VICM & VOCM
            if contains(sizing_chart.topology, "resistive")
                Av.VICM = sizing_chart.VICM;
                Av.VOCM = sizing_chart.VOCM;
            end
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node
            if contains(obj.chart.topology, "resistive divider") 
                new_Rout_par = eval_parallel([obj.Rout_par, Rp]);
                obj.modify_Rout_par(new_Rout_par)
            else
                % calculate new Rout
                new_Rout = eval_parallel([obj.Rout, Rp]);

                if matches(obj.chart.topology, "capacitive divider") && (obj.zc == Inf) && (new_Rout ~= Inf) && ~obj.unload_flag
                    % load previously unloaded capacitive divider
                    % by setting zc and BW to non-infinite, we allow
                    % modify_Rout to update their values

                    % add pole and zero to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
        
                    % add mask parameters
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(1), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');
                    objMask.addParameter('Type', 'edit', 'Name', 'Cz', 'Value', num2str(1), 'Prompt', 'Coupling Zero Term (1/rad)', 'Container', 'ParameterGroupVar');
    
                    % add pole & zero
                    add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                    set_param(block_name + "/Output Pole", 'p', 'BW');
                    add_block('simulink/Math Operations/Gain', block_name + "/Coupling Zero Term");
                    add_block('simulink/Continuous/Derivative', block_name + "/Coupling Zero");
                    set_param(block_name + "/Coupling Zero Term", 'Gain', 'Cz');

                    % route pole and zero
                    delete_line(block_name, "Av/1", "out1(t)/1");
                    add_line(block_name, "Av/1", "Coupling Zero Term/1");
                    add_line(block_name, "Coupling Zero Term/1", "Coupling Zero/1");
                    add_line(block_name, "Coupling Zero/1", "Output Pole/1");
                    add_line(block_name, "Output Pole/1", "out1(t)/1");
                    Simulink.BlockDiagram.arrangeSystem(block_name);

                    % nullify previous Av (but keep polarity)
                    if obj.Av < 0
                        new_Av = -1;
                    else
                        new_Av = 1;
                    end
                    set_param(block_name, 'Av', num2str(new_Av));
    
                    % modify properties
                    obj.zc = 0;
                    obj.BW = 1;
                    obj.Av = new_Av;
                end

                obj.modify_Rout(new_Rout);
            end
        end

        function load_Rin(obj, Rp, ~)
            % load parasitic Rp to input node node
            if contains(obj.chart.topology, "resistive divider") 
                new_Rin_par = eval_parallel([obj.Rin_par, Rp]);
                obj.modify_Rin_par(new_Rin_par);
            else
                load_Rin@AvClass(obj, Rp); 
            end
        end

        function load_Cin(obj, Cp, ~)
            % load parasitic Cp to input node node
            if contains(obj.chart.topology, "capacitive divider") 
                new_Cin_par = eval_parallel([obj.Cin_par, Cp]);
                obj.modify_Cin_par(new_Cin_par);
            else
                load_Cin@AvClass(obj, Cp); 
            end
        end

        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            % add output pole if one doesn't exist already
            if matches(obj.chart.topology, "capacitive divider") 
                new_Cout_par = obj.Cout_par + Cp;
                obj.modify_Cout_par(new_Cout_par)
            elseif (Cp ~= 0)
                % calculate new Cout
                new_Cout = obj.Cout + Cp;
    
                if (obj.BW == Inf) && ~obj.unload_flag
                    % calculate output pole
                    s_out = 1/obj.Rout/new_Cout; 
                    new_BW = s_out/2/pi; % calculate output pole in Hz/s
    
                    % modifies the transfer function
                    tf_inputName = obj.tf.InputName{1};
                    obj.tf = obj.tf * tf(1, [(1/s_out) 1]);
                    obj.tf.InputName = tf_inputName;
    
                    % add loading pole to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
        
                    % add BW as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(new_BW), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');
    
                    % add pole to Simulink model
                    add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                    set_param(block_name + "/Output Pole", 'p', 'BW');
                    
                    % route pole block
                    delete_line(block_name, "Av/1", "out1(t)/1");
                    add_line(block_name, "Av/1", "Output Pole/1");
                    add_line(block_name, "Output Pole/1", "out1(t)/1");
    
                    Simulink.BlockDiagram.arrangeSystem(block_name);
    
                    % modify property
                    obj.BW = new_BW;
                    obj.Cout = new_Cout;
                else
                    obj.modify_Cout(new_Cout);
                end
            end
        end

        function unload_Cout(obj, ~)
            % remove output pole if we are following this stage with
            % integrator cell

            % remove BW if it exists
            if obj.BW ~= Inf
                % return tf model to original form
                if (obj.zc == 0)
                    Cz = obj.chart.C1*obj.Rout;
                    obj.tf.Numerator{1} = [Cz 0];
                else
                    obj.tf.Denominator{1} = 1;
                end

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('BW');

                % reroute after removing pole block
                if obj.zc == 0
                    delete_line(block_name, "Coupling Zero/1", "Output Pole/1");
                    delete_line(block_name, "Output Pole/1", "out1(t)/1");
                    delete_block(block_name + "/Output Pole");
                    add_line(block_name, "Coupling Zero/1", "out1(t)/1");
                else
                    delete_line(block_name, "Av/1", "Output Pole/1");
                    delete_line(block_name, "Output Pole/1", "out1(t)/1");
                    delete_block(block_name + "/Output Pole");
                    add_line(block_name, "Av/1", "out1(t)/1");
                end
                Simulink.BlockDiagram.arrangeSystem(block_name);      

                % reset property
                obj.BW = Inf;
            end            

            % set unload_flag = 1
            obj.unload_flag = 1;
        end
            
        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            % Rout = 1/(1/obj.Rout + 1/Rload);
            % NOTE: resistive dividers use modify_Rout_par instead

            if (Rout ~= Inf) && (Rout ~= obj.Rout)
                if obj.BW ~= Inf
                    % calculate new output pole
                    s_out = 1/Rout/obj.Cout;
                    new_BW = s_out/2/pi;

                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'BW', num2str(new_BW));

                    % update tf function
                    if obj.zc == 0
                        new_Cz = obj.chart.C1*Rout;
                        obj.tf.Numerator{1} = [new_Cz 0];
                        obj.tf.Denominator{1} = [(1/s_out) 1];

                        % update simulink model with new Cz
                        set_param(block_name, 'Cz', num2str(new_Cz));
                    else
                        obj.tf.Denominator{1} = [(1/s_out) 1];
                    end

                    % modify property
                    obj.BW = new_BW;
                elseif obj.zc == 0
                    % calculate new Cz again
                    new_Cz = obj.chart.C1*Rout;

                    % update tf model
                    obj.tf.Numerator{1} = [new_Cz 0];

                    % update simulink model
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'Cz', num2str(new_Cz));
                end

                % modify property
                obj.Rout = Rout;
            end
        end

        function modify_Rout_par(obj, Rout_par, ~)
            % NOTE: only used by resistive dividers
            % modifies p, Rout, Rin, and Av

            if (Rout_par ~= Inf) && (Rout_par ~= obj.Rout_par)
                % calculate new Rout
                R1 = obj.chart.R1; R2 = obj.chart.R2;
                inherent_Rout = R1*R2/(R1 + R2);
                new_Rout = Rout_par*inherent_Rout/(inherent_Rout + Rout_par);

                % calculate new Av
                new_Av = new_Rout/R1;
                if obj.Av < 0
                    new_Av = -new_Av;
                end

                % update simulink model
                block_name = obj.path + "/" + obj.unique_name;
                set_param(block_name, 'Av', num2str(new_Av));

                if obj.BW == Inf
                    % update tf object
                    if isinf(obj.zc)
                        obj.tf.Numerator{1} = new_Av;
                    else
                        s_zc = obj.zc*2*pi;
                        obj.tf.Numerator{1} = new_Av.*[1/s_zc 1];
                    end
                else
                    % calculate new output pole
                    s_out = 1/new_Rout/obj.Cout;
                    new_BW = s_out/2/pi;

                    % update tf object
                    if isinf(obj.zc)
                        obj.tf.Numerator{1} = new_Av;
                    else
                        s_zc = obj.zc*2*pi;
                        obj.tf.Numerator{1} = new_Av.*[1/s_zc 1];
                    end
                    obj.tf.Denominator{1} = [(1/s_out) 1];
                    
                    % update simulink model for new BW
                    set_param(block_name, 'BW', num2str(new_BW));

                    % modify property
                    obj.BW = new_BW;
                end

                % modify Rin
                new_Rin = eval_parallel([obj.Rin_par, obj.chart.R1 + eval_parallel([obj.chart.R2, Rout_par])]); 

                % calculate new VICM & VOCM due to new Rout
                new_VICM = obj.chart.iQ*(obj.chart.R1 + eval_parallel([Rout_par, obj.chart.R2]));
                new_VOCM = obj.chart.iQ*eval_parallel([Rout_par, obj.chart.R2]);

                % update all VICM of any cell connected to obj's output
                dest = obj.dst_blocks{1}; % SISO block --> 1 dest cell
                if ~isempty(dest)
                    dest_num = length(dest.block);
                    for i = 1:1:dest_num
                        dest_cell = dest.block{i};

                        % update VICM
                        dest_cell.set_VICM(new_VOCM, dest.port(i));
                    end
                end
                % update all VOCM of any cell connected to obj's input
                src = obj.src_blocks{1};
                if ~isempty(src.block)
                    src_cell = src.block{1};
                    
                    % update VOCM
                    src_cell.set_VOCM(new_VOCM, src.port);
                end

                % modify property
                obj.Av = new_Av;
                obj.Rout = new_Rout;
                obj.Rout_par = Rout_par;
                obj.Rin = new_Rin;
                obj.VICM = new_VICM;
                obj.VOCM = new_VOCM;
            end
        end

        function modify_Rin_par(obj, Rin_par, ~)
            % NOTE: only used by resistive dividers
            % modifies Rin, VICM

            if (Rin_par ~= Inf) && (Rin_par ~= obj.Rin_par)
                % modify Rin
                new_Rin = eval_parallel([Rin_par, obj.chart.R1 + eval_parallel([obj.chart.R2, obj.Rout_par])]); 

                % modify property
                obj.Rin_par = Rin_par;
                obj.Rin = new_Rin;
            end
        end

        function modify_Cout(obj, Cout, ~)
            % Cout = obj.Cout + Cload;
            % NOTE: capacitive dividers use modify_Cout_par instead

            % modify output pole if it exists
            if (Cout ~= obj.Cout)
                if obj.BW ~= Inf
                    % calculate output pole
                    s_out = 1/obj.Rout/Cout; 
                    new_BW = s_out/2/pi; % calculate output pole in Hz/s
    
                    % modify transfer function
                    obj.tf.Denominator{1} = [(1/s_out) 1];
                    
                    % update simulink parameter
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'BW', num2str(new_BW));
    
                    % modify property
                    obj.BW = new_BW;
                end
    
                % modify properties
                obj.Cout = Cout;
            end
        end

        function modify_Cout_par(obj, Cout_par, ~)
            % NOTE: only used by capacitive dividers
            % modifies p, Cout, Cin, and Av

            if (Cout_par ~= 0) && (Cout_par ~= obj.Cout_par)
                % calculate new Cout
                C1 = obj.chart.C1; C2 = obj.chart.C2;
                new_Cout = Cout_par + C1 + C2;

                if (obj.BW ~= Inf)
                    % calculate new output pole
                    s_out = 1/new_Rout/obj.Cout;
                    new_BW = s_out/2/pi;

                    % update tf object
                    obj.tf.Denominator{1} = [(1/s_out) 1];

                    % update simulink model for new BW
                    block_name = obj.path + "/" + obj.unique_name;
                    set_param(block_name, 'BW', num2str(new_BW));

                    if (obj.zc ~= 0)
                        % calculate new Av
                        new_Av = C1/new_Cout;
                        if obj.Av < 0
                            new_Av = -new_Av;
                        end

                        % update tf model
                        obj.tf.Numerator{1} = new_Av;

                        % update simulink model
                        set_param(block_name, 'Av', num2str(new_Av));
                        
                        % modify property
                        obj.Av = new_Av;
                    end

                    % modify property
                    obj.BW = new_BW;
                end

                % modify Cin
                new_Cin = eval_parallel([obj.chart.C1, obj.chart.C2 + Cout_par]) + obj.Cin_par; 

                % modify property
                obj.Cout = new_Cout;
                obj.Cout_par = Cout_par;
                obj.Cin = new_Cin;
            end
        end

        function modify_Cin_par(obj, Cin_par, ~)
            % NOTE: only used by capacitive dividers
            % modifies Cin

            if (Cin_par ~= 0) && (Cin_par ~= obj.Cin_par)
                % modify Cin
                new_Cin = eval_parallel([obj.chart.C1, obj.chart.C2 + obj.Cout_par]) + Cin_par; 

                % modify property
                obj.Cin_par = Cin_par;
                obj.Cin = new_Cin;
            end
        end

        %% modify set_VICM & set_VOCM 
        function set_VICM(obj, VICM, ~)
            % set the input common-mode level

            % for resistive dividers, VICM & VOCM are related
            topology = obj.chart.topology;
            if contains(topology, "resistive divider")
                % resistive dividers divide the entire signal
                obj.VICM = VICM;

                % set VOCM given VICM
                VOCM = obj.VICM*obj.Av;
                if isnan(obj.VOCM)
                    obj.set_VOCM(VOCM);
                elseif (obj.VOCM ~= VOCM)
                    error("ERROR: Setting VICM conflicts with existing VOCM in %s resistive voltage divider!", obj.unique_name);
                end
            else
                obj.VICM = VICM;
            end
        end

        function set_VOCM(obj, VOCM, ~)
            % set the output common-mode level

            % for resistive dividers, VICM & VOCM are related
            topology = obj.chart.topology;
            if contains(topology, "resistive divider")
                % resistive dividers divide the entire signal
                obj.VOCM = VOCM;

                % set VICM given VOCM
                VICM = obj.VOCM/obj.Av;
                if isnan(obj.VICM)
                    obj.set_VICM(VICM);
                elseif (obj.VICM ~= VICM)
                    error("ERROR: Setting VOCM conflicts with existing VICM in %s resistive voltage divider!\n", obj.unique_name);
                end   
            else
                obj.VOCM = VOCM;
            end
        end
    end
end
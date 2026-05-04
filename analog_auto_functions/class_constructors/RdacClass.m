classdef RdacClass < DacClass
    % This is a subclass of DacClass for a resistor DAC (RDAC) with
    % thermometer-coded weights. Actual tp, etc. are determined by the
    % hardware implementation of the system.

    % Properties:
    %   k1 [num]: DAC equivalent linear gain
    %   tpp [num]: (rising) propagation delay of the DAC (s)
    %   tpm [num]: (falling) propagation delay of the DAC (s)
    %   Fs [num]: sampling frequency for the DAC (Hz)
    %   Ru [num]: RDAC unit resistance (Ohms)
    %   R_array [num array]: arm resistances for RDAC (Ohms)
    %   BW [num]: bandwidth / output pole (Hz)
    %   FSR [num]: full-scale range of DAC output (V)
    %   tpp_and_tpm_flag [bool]: if true, then Simulink model separates tpp
    %       and tpm in the time-domain simulation 

    properties
        Ru {mustBeNumeric}
        BW {mustBeNumeric} = Inf
        tpp {mustBeNumeric} = 0
        tpm {mustBeNumeric} = 0
    end

    properties (Hidden = true)
        % k1 {mustBeNumeric} = 1
        Fs {mustBeNumeric} = 1
        R_array {mustBeNumeric}
        FSR {mustBeNumeric} = 0
        tpp_and_tpm_flag logical = 0
    end
        
    methods    
        %% CLASS CONSTRUCTOR
        function rdac = RdacClass(unique_name, B, FSR, Rout_total, differential, path) 
            % user may choose minimum specifications
            
            rdac@DacClass(unique_name, B, "thermometer", path);
            
            % size RDAC with methodology
            sizing_chart = evaluate_rdac_thermo(B, Rout_total, rdac.PDK);

            % get transfer function parameters
            Ru = sizing_chart.Ru;
            rin = createArray(1, rdac.N, FillValue=double(sizing_chart.Rin));
            cin = createArray(1, rdac.N, FillValue=double(sizing_chart.Cin));
            rout = sizing_chart.Rout;
            cout = sizing_chart.Cout;
            R_array = createArray(1, rdac.N, FillValue=double(Ru));

            % no need to modify tf, as no non-idealities are present now
            % simulink model already generated inside of NSumClass

            % set rdac's parameters
            rdac.chart = sizing_chart;
        
            % modify properties
            rdac.input_type = "digital";
            rdac.output_type = "current";

            rdac.Rin = rin;
            rdac.Cin = cin;
            rdac.Rout = rout;
            rdac.Cout = cout;

            rdac.inherent_Rin = rin;
            rdac.inherent_Cin = cin;
            rdac.inherent_Rout = rout;
            rdac.inherent_Cout = cout;

            rdac.Ru = Ru;
            rdac.R_array = R_array;
            rdac.differential = differential;
            rdac.FSR = FSR;

            % calibrate rdac gain
            [~, new_Avs] = rdac.eval_rdac_gain;
            rdac.set_Av_all(new_Avs);
        end

        %% CALCULATING DAC PARAMETERS
        function [k1, Avs] = eval_rdac_gain(obj)
            % each arm ideally has a gain of 1/N which corresponds to Ru
            Avs = zeros(1, obj.N);
            for i = 1:1:obj.N
                % divide by Rout because output is current-type
                Avs(i) = obj.FSR/2*obj.R_array(i)/obj.Ru/obj.N/obj.Rout;
            end

            % calculate equivalent gain k1
            % all Avs added up should equal to 1
            k1 = sum(Avs, "all");
        end

        %% LOAD NODE IMPEDANCES
        function load_Rout(obj, Rp, ~)
            % load parasitic Rp to output node

            if isfinite(Rp)
                % calculate new Rout
                new_Rout = obj.Rout + Rp; 
    
                % update Rout
                obj.modify_Rout(new_Rout);

                % reload Rout
                obj.reload_Rout(new_Rout);
            end
        end
        
        function load_Cout(obj, Cp, ~)
            % load parasitic Cp to output node
            % add output pole if one doesn't exist already

            if (Cp > 0)
                % calculate new Cout
                new_Cout = obj.Cout + Cp;
    
                % calculate new output pole
                s_BW = 1/obj.Rout/new_Cout; 
                new_BW = s_BW/2/pi; 
    
                if isinf(obj.BW) && ~obj.unload_flag && isvalidpos(new_BW)
                    % load output pole if one doesn't exist already
                    % modify tf model
                    for i = 1:1:obj.N
                        obj.tf.Denominator{i} = [1/s_BW 1];
                    end
    
                    % add loading pole to Simulink model
                    block_name = obj.path + "/" + obj.unique_name;
        
                    % add BW as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'BW', 'Value', num2str(new_BW), 'Prompt', 'Output Pole (Hz)', 'Container', 'ParameterGroupVar');
    
                    % add pole to Simulink model
                    add_block('analog_soft_cells/Pole', block_name + "/Output Pole");
                    set_param(block_name + "/Output Pole", 'p', 'BW');
                    
                    % route pole block
                    delete_line(block_name, "Main Sum/1", "out1(t)/1");
                    add_line(block_name, "Main Sum/1", "Output Pole/1");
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
                for i = 1:1:obj.N
                    obj.tf.Denominator{i} = 1;
                end

                % remove loading pole from Simulink model
                block_name = obj.path + "/" + obj.unique_name;
    
                % remove BW from mask parameters
                objMask = Simulink.Mask.get(block_name);
                objMask.removeParameter('BW');

                % reroute after removing pole block
                delete_line(block_name, "Main Sum/1", "Output Pole/1");
                delete_line(block_name, "Output Pole/1", "out1(t)/1");
                delete_block(block_name + "/Output Pole");
                add_line(block_name, "Main Sum/1", "out1(t)/1");
               
                Simulink.BlockDiagram.arrangeSystem(block_name);

                % reset property
                obj.BW = Inf;
            end

            % set unload_flag = 1
            obj.unload_flag = 1;
        end
            
        %% MODIFY NODE IMPEDANCES
        function modify_Rout(obj, Rout, ~)
            % if Rdac has a finite bandwidth, then Rout changes BW
            new_BW = 1/Rout/obj.Cout/2/pi;
            obj.set_BW(new_BW);

            % modify property
            obj.Rout = Rout;

            % update gains
            [~, new_Avs] = obj.eval_rdac_gain;
            obj.set_Av_all(new_Avs);
        end

        function modify_Cout(obj, Cout, ~)
            % calculate new output pole
            new_BW = 1/obj.Rout/Cout/2/pi;
            obj.set_BW(new_BW);

            % modify property
            obj.Cout = Cout;
        end

        %% set model parameters
        function set_Fs(obj, Fs)
            if isvalidpos(Fs)
                % set the sampling frequency
                
                % % modify simulink model
                % block_name = obj.path + "/" + obj.unique_name;
                % set_param(block_name, "Fs", num2str(Fs));
    
                % modify parameters
                obj.Fs = Fs;
            else
                error("Fs must be a positive and finite value!");
            end
        end

        function set_BW(obj, BW)
            if isfinite(obj.BW)
                if isvalidpos(BW)
                    % modify tf model
                    s_BW = BW*2*pi;
                    for i = 1:1:obj.N
                        obj.tf.Denominator{i} = [(1/s_BW) 1];
                    end
        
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

        function enable_tpp_tpm(obj)
            % separate tpp & tpm in the time-domain response
            % NOTE: ac response always uses combined tpp & tpm
            obj.tpp_and_tpm_flag = 1;
            obj.set_tpp_tpm(obj.tpp, obj.tpm);
        end

        function disable_tpp_tpm(obj)
            % combine tpp & tpm as tp = avg(tpp, tpm)
            obj.tpp_and_tpm_flag = 0;
            obj.set_tpp_tpm(obj.tpp, obj.tpm);
        end

        function set_tpp_tpm(obj, tpp, tpm)
            if isvalidpos([tpp, tpm])
                % set the comparator delay
                % CURRENTLY DOESN'T SUPPORT SEPARATE TPM/TPP (FIX LATER)
                
                % calculate tp
                tp = (tpp + tpm)/2;
    
                % modify tf function
                obj.tf.OutputDelay = tp;

                % modify simulink block
                block_name = obj.path + "/" + obj.unique_name;

                if obj.tpp_and_tpm_flag
                    % add tpp & tpm as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'tpp', 'Value', num2str(obj.tpp), 'Prompt', 'DAC Rising Edge Delay (s)', 'Container', 'ParameterGroupVar');
                    objMask.addParameter('Type', 'edit', 'Name', 'tpm', 'Value', num2str(obj.tpm), 'Prompt', 'DAC Falling Edge Delay (s)', 'Container', 'ParameterGroupVar');
    
                    % add delay block to Simulink model
                    delay_block = "Rising and Falling Delay";
                    add_block('analog_soft_cells/Rising and Falling Delay', block_name + "/" + delay_block);
                    set_param(block_name + "/" + delay_block, 'tpp', 'tpp');
                    set_param(block_name + "/" + delay_block, 'tpm', 'tpm');
                    set_param(block_name + "/" + delay_block, 'VCM', num2str((obj.VDD + obj.VSS)/2)); % set VCM = (VDD + VSS)/2
                else
                    % add tp as mask parameter
                    objMask = Simulink.Mask.get(block_name);
                    objMask.addParameter('Type', 'edit', 'Name', 'tp', 'Value', num2str(tp), 'Prompt', 'DAC Delay (s)', 'Container', 'ParameterGroupVar');
    
                    % add delay block to Simulink model
                    delay_block = "Variable Time Delay";
                    add_block('Simulink/Continuous/Variable Time Delay', block_name + "/" + delay_block);
                    set_param(block_name + "/" + delay_block, 'VariableDelayType', 'Variable time delay');
                    add_block('Simulink/Sources/Constant', block_name + "/Constant");
                    set_param(block_name + "/Constant", 'Value', 'tp')
                    add_line(block_name, "Constant/1", delay_block + "/2");
                end

                % route delay block
                if obj.BW == Inf
                    prev_block = "Main Sum/1";
                else
                    prev_block = "Output Pole/1";
                end
                delete_line(block_name, prev_block, "out1(t)/1");
                add_line(block_name, prev_block, delay_block + "/1");
                add_line(block_name, delay_block + "/1", "out1(t)/1");

                Simulink.BlockDiagram.arrangeSystem(block_name);
    
                % modify parameters
                obj.tpp = tpp;
                obj.tpm = tpm;
            else
                error("tpp & tpm must be a positive and finite values!")
            end
        end
    end
end
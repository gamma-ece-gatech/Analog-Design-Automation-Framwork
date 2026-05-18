classdef RCFBVoltageGainShellClass < SISOCellClass
    % Behavioral wrapper for an RCnetSumFB + voltage-gain feedback chain.
    % The shell collapses the RC feedback network and downstream voltage
    % gain chain into one voltage-in / voltage-out block whose input node
    % is intentionally idealized so it does not load the upstream stage.

    properties
        upstream_Rout {mustBeNumeric} = Inf
        R {mustBeNumeric} = [Inf, Inf]
        C {mustBeNumeric} = [0, 0]
        chain_dc_gain {mustBeNumeric} = 1
        chain_gbw {mustBeNumeric} = Inf
        miller_factor {mustBeNumeric} = 1
    end

    properties (Hidden = true)
        tf_input
    end

    methods
        function obj = RCFBVoltageGainShellClass(unique_name, upstream_Rout, R_array, C_array, chain_dc_gain, chain_gbw, path)
            narginchk(7, 7);

            base_tf = tf(1);
            base_tf.InputName = unique_name + "_in";
            base_tf.OutputName = unique_name + "_out";
            obj@SISOCellClass(unique_name, base_tf, path);

            if numel(R_array) ~= 2 || numel(C_array) ~= 2
                error('RCFBVoltageGainShellClass expects exactly two RC arms.');
            end

            block_name = path + "/" + unique_name;
            add_block('simulink/Ports & Subsystems/Subsystem', block_name);
            set_param(block_name, 'LinkStatus', 'none');

            local_remove_default_passthrough(block_name);
            add_block('simulink/Continuous/Transfer Fcn', block_name + "/AC TF");
            add_line(block_name, "In1/1", "AC TF/1");
            add_line(block_name, "AC TF/1", "Out1/1");

            obj.input_type = "voltage";
            obj.output_type = "voltage";

            % Intentionally idealized shell interface:
            % - open input so upstream loading stays outside the shell
            % - ideal output so downstream loading is ignored for now
            obj.Rin = Inf;
            obj.Cin = 0;
            obj.Rout = 0;
            obj.Cout = 0;

            obj.inherent_Rin = Inf;
            obj.inherent_Cin = 0;
            obj.inherent_Rout = 0;
            obj.inherent_Cout = 0;

            obj.upstream_Rout = upstream_Rout;
            obj.R = reshape(R_array, 1, []);
            obj.C = reshape(C_array, 1, []);
            obj.chain_dc_gain = chain_dc_gain;
            obj.chain_gbw = chain_gbw;
            % RCnetSumFBClass is used here as a negative-feedback wrapper,
            % so the Miller-reflected feedback arm should scale with
            % 1 + |A0| rather than 1 - A0.
            obj.miller_factor = 1 + abs(chain_dc_gain);

            obj.refresh_tf();
            Simulink.BlockDiagram.arrangeSystem(block_name);
        end

        function refresh_tf(obj)
            shell_tf = obj.local_build_shell_tf();
            [num, den] = tfdata(shell_tf, 'v');

            obj.tf = shell_tf;
            obj.tf.InputName = obj.unique_name + "_in";
            obj.tf.OutputName = obj.unique_name + "_out";
            obj.tf_input = obj.local_build_input_tf_only();

            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name + "/AC TF", ...
                'Numerator', mat2str(num), ...
                'Denominator', mat2str(den));
        end

        function loading_Rin = get_Rin(~, ~)
            loading_Rin = Inf;
        end

        function loading_Cin = get_Cin(~, ~)
            loading_Cin = 0;
        end

        function loading_Rout = get_Rout(~, ~)
            loading_Rout = 0;
        end

        function loading_Cout = get_Cout(~, ~)
            loading_Cout = 0;
        end

        function load_Rin(~, ~, ~)
            % Keep the shell input idealized for this experiment.
        end

        function load_Cin(~, ~, ~)
            % Keep the shell input idealized for this experiment.
        end

        function load_Rout(~, ~, ~)
            % Keep the shell output idealized for this experiment.
        end

        function load_Cout(~, ~, ~)
            % Keep the shell output idealized for this experiment.
        end
    end

    methods (Access = private)
        function shell_tf = local_build_shell_tf(obj)
            s = tf('s');
            input_tf = obj.local_build_input_tf_only();
            shell_tf = input_tf * obj.chain_dc_gain;

            if isfinite(obj.chain_gbw) && obj.chain_gbw > 0
                shell_tf = shell_tf / (1 + s/(2*pi*obj.chain_gbw));
            end

            shell_tf = minreal(shell_tf, 1e-9);
        end

        function input_tf = local_build_input_tf_only(obj)
            s = tf('s');
            z1 = local_parallel_rc(obj.R(1), obj.C(1), s);
            z2 = local_parallel_rc(obj.R(2), obj.C(2), s);

            if abs(obj.miller_factor) < 1e-12
                error('RCFBVoltageGainShellClass:InvalidMillerFactor', ...
                    'Miller factor 1 + |A0| is too small for shell approximation.');
            end

            z2_input = z2 / obj.miller_factor;
            input_tf = minreal(z2_input / (obj.upstream_Rout + z1 + z2_input), 1e-9);
        end
    end
end

function z = local_parallel_rc(R, C, s)
    if isinf(R) && C == 0
        z = tf(1e30);
    elseif isinf(R)
        z = 1 / (s * C);
    elseif C == 0
        z = tf(R);
    else
        z = 1 / (1/R + s*C);
    end
end

function local_remove_default_passthrough(block_name)
    if getSimulinkBlockHandle(block_name + "/In1") == -1
        add_block('simulink/Ports & Subsystems/In1', block_name + "/In1");
    end
    if getSimulinkBlockHandle(block_name + "/Out1") == -1
        add_block('simulink/Ports & Subsystems/Out1', block_name + "/Out1");
    end

    try
        delete_line(block_name, "In1/1", "Out1/1");
    catch
    end
end

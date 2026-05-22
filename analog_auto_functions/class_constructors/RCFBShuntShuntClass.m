classdef RCFBShuntShuntClass < SumFBClass
    % Behavioral two-arm RC feedback shell with shunt-shunt mixing.
    % Port 1 is an idealized voltage input that does not load the upstream
    % block, but it does inherit the upstream block's Rout as a series
    % source resistance. Port 2 is a true shunt-loaded voltage input whose
    % impedance is R2 || C2.

    properties
        R {mustBeNumeric} = [Inf, Inf]
        C {mustBeNumeric} = [0, 0]
        RL {mustBeNumeric} = Inf
        CL {mustBeNumeric} = 0
        source_Rout1 {mustBeNumeric} = 0
    end

    properties (Hidden = true)
        intentional_load_R {mustBeNumeric} = Inf
        intentional_load_C {mustBeNumeric} = 0
        tf_input_1
        tf_input_2
    end

    methods
        function obj = RCFBShuntShuntClass(unique_name, op_array, R_array, C_array, RL, CL, output_type, differential, path)
            narginchk(9, 9);

            if numel(op_array) ~= 2 || numel(R_array) ~= 2 || numel(C_array) ~= 2
                error('RCFBShuntShuntClass expects exactly two input arms.');
            end

            if ~matches(output_type, "voltage")
                error('RCFBShuntShuntClass only supports voltage output.');
            end

            obj@SumFBClass(unique_name, op_array, path);

            block_name = path + "/" + unique_name;
            add_block('simulink/Ports & Subsystems/Subsystem', block_name);
            set_param(block_name, 'LinkStatus', 'none');

            local_remove_default_passthrough(block_name);
            add_block('simulink/Ports & Subsystems/In1', block_name + "/in2(t)");
            set_param(block_name + "/In1", 'Name', 'in1(t)');
            set_param(block_name + "/Out1", 'Name', 'out1(t)');

            add_block('simulink/Continuous/Transfer Fcn', block_name + "/Arm 1 TF");
            add_block('simulink/Continuous/Transfer Fcn', block_name + "/Arm 2 TF");
            add_block('simulink/Math Operations/Sum', block_name + "/Main Sum");

            set_param(block_name + "/Main Sum", 'Inputs', local_sum_signs(op_array));

            add_line(block_name, "in1(t)/1", "Arm 1 TF/1");
            add_line(block_name, "in2(t)/1", "Arm 2 TF/1");
            add_line(block_name, "Arm 1 TF/1", "Main Sum/1");
            add_line(block_name, "Arm 2 TF/1", "Main Sum/2");
            add_line(block_name, "Main Sum/1", "out1(t)/1");

            obj.input_type = "voltage";
            obj.output_type = "voltage";
            obj.queries_upstream_output_impedance = true;
            obj.differential = differential;
            obj.is_netlistable = false;

            obj.R = reshape(R_array, 1, []);
            obj.C = reshape(C_array, 1, []);
            obj.RL = RL;
            obj.CL = CL;
            obj.intentional_load_R = RL;
            obj.intentional_load_C = CL;

            % Port 1 is intentionally open so the source Rout can be
            % propagated into the shell without adding extra shunt loading.
            obj.Rin = [Inf, obj.R(2)];
            obj.Cin = [0, obj.C(2)];

            % Keep the output idealized for this behavioral experiment so
            % downstream loading remains outside the shell model.
            obj.Rout = 0;
            obj.Cout = 0;

            obj.inherent_Rin = obj.Rin;
            obj.inherent_Cin = obj.Cin;
            obj.inherent_Rout = 0;
            obj.inherent_Cout = 0;

            obj.chart = struct( ...
                'topology', "RCFB shunt-shunt shell", ...
                'description', "Port 1 uses propagated source Rout; port 2 is shunt-loaded by R2 || C2.");

            obj.refresh_tf();
            Simulink.BlockDiagram.arrangeSystem(block_name);
        end

        function refresh_tf(obj)
            [tf1, tf2] = obj.local_build_arm_tfs();
            [num1, den1] = tfdata(tf1, 'v');
            [num2, den2] = tfdata(tf2, 'v');

            obj.tf_input_1 = tf1;
            obj.tf_input_2 = tf2;

            obj.tf.Numerator{1} = num1;
            obj.tf.Denominator{1} = den1;
            obj.tf.Numerator{2} = num2;
            obj.tf.Denominator{2} = den2;

            block_name = obj.path + "/" + obj.unique_name;
            set_param(block_name + "/Arm 1 TF", ...
                'Numerator', mat2str(num1), ...
                'Denominator', mat2str(den1));
            set_param(block_name + "/Arm 2 TF", ...
                'Numerator', mat2str(num2), ...
                'Denominator', mat2str(den2));
        end

        function loading_Rin = get_Rin(obj, in_num)
            if in_num == 1
                loading_Rin = Inf;
            else
                loading_Rin = get_Rin@SumFBClass(obj, in_num);
            end
        end

        function loading_Cin = get_Cin(obj, in_num)
            if in_num == 1
                loading_Cin = 0;
            else
                loading_Cin = get_Cin@SumFBClass(obj, in_num);
            end
        end

        function loading_Rout = get_Rout(~, ~)
            loading_Rout = 0;
        end

        function loading_Cout = get_Cout(~, ~)
            loading_Cout = 0;
        end

        function load_Rin(obj, Rp, in_num)
            if in_num == 1 && isfinite(Rp) && (Rp >= 0)
                obj.source_Rout1 = Rp;
                obj.refresh_tf();
            end
        end

        function modify_Rin(obj, Rin, in_num)
            obj.load_Rin(Rin, in_num);
        end

        function load_Cin(~, ~, ~)
            % Keep input loading behavior fixed: port 1 is open, while
            % port 2 is explicitly modeled by the shell's own R2 || C2.
        end

        function modify_Cin(~, ~, ~)
            % Intentionally ignored for the same reason as load_Cin().
        end

        function load_Rout(~, ~, ~)
            % Downstream loading is intentionally left outside this shell.
        end

        function modify_Rout(~, ~, ~)
            % Downstream loading is intentionally left outside this shell.
        end

        function load_Cout(~, ~, ~)
            % Downstream loading is intentionally left outside this shell.
        end

        function modify_Cout(~, ~, ~)
            % Downstream loading is intentionally left outside this shell.
        end
    end

    methods (Access = private)
        function [tf1, tf2] = local_build_arm_tfs(obj)
            s = tf('s');

            z1 = local_parallel_rc(obj.R(1), obj.C(1), s);
            z2 = local_parallel_rc(obj.R(2), obj.C(2), s);
            zload = local_parallel_rc(obj.intentional_load_R, obj.intentional_load_C, s);

            zs = local_series_impedance(obj.source_Rout1, z1);
            zx = local_parallel_impedances({zs, z2, zload});

            tf1 = minreal(zx / zs, 1e-9);
            tf2 = minreal(zx / z2, 1e-9);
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

function z = local_series_impedance(Rs, zbranch)
    if isinf(Rs)
        z = tf(1e30);
    else
        z = tf(Rs) + zbranch;
    end
end

function z = local_parallel_impedances(z_list)
    admittance = tf(0);
    for k = 1:numel(z_list)
        z_k = z_list{k};
        if isa(z_k, 'tf')
            z_k = minreal(z_k, 1e-9);
        end
        admittance = admittance + minreal(1 / z_k, 1e-9);
    end

    if isequal(admittance.Numerator{1}, 0)
        z = tf(1e30);
    else
        z = minreal(1 / admittance, 1e-9);
    end
end

function signs = local_sum_signs(op_array)
    signs = "";
    for k = 1:numel(op_array)
        if matches(op_array{k}, "-")
            signs = signs + "-";
        else
            signs = signs + "+";
        end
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

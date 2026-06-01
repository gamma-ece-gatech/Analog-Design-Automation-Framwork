classdef SCFBSumClass < SISOCellClass
    % Event-driven switched-capacitor feedback shell for SHA/integrator work.
    %
    % The shell models:
    %   1. phi1 sampling of the input onto Cs around vcm
    %   2. phi2 charge transfer into Cf with the OTA enforcing a virtual node
    %   3. optional feedback-cap reset in phi1 for sample-and-hold behavior
    %      or retention for integrator behavior

    properties
        Cs {mustBeNumeric} = 1e-12
        Cf {mustBeNumeric} = 1e-12
        CL {mustBeNumeric} = 0
        Cpar_in {mustBeNumeric} = 0
        vcm {mustBeNumeric} = 0
        input_signs {mustBeNumeric} = 1
        reset_feedback_each_phi1 logical = true
        simulation_mode string = "event"
        settling_method string = "dominant_pole"
        sampling_topology string = "top_plate"
        netlist_style string = "behavioral_shell"
        prefer_prebuilt_ota_for_netlisting logical = true
    end

    properties (Hidden = true)
        phi1 = []
        phi2 = []
        ota_behavioral_spec = []
        ota_impl_cell = []
        ota_description string = "ideal ota closure"
        ota_chart = struct()
        ota_tf
        ota_dc_gain {mustBeNumeric} = Inf
    end

    methods
        function obj = SCFBSumClass(unique_name, ota_spec, Cs, Cf, CL, ...
                phi1, phi2, vcm, reset_feedback_each_phi1, path, simulation_mode, settling_method, input_signs, sampling_topology)

            if nargin < 3 || isempty(Cs)
                Cs = 1e-12;
            end
            if nargin < 4 || isempty(Cf)
                Cf = 1e-12;
            end
            if nargin < 5 || isempty(CL)
                CL = 0;
            end
            if nargin < 8 || isempty(vcm)
                vcm = 0;
            end
            if nargin < 9 || isempty(reset_feedback_each_phi1)
                reset_feedback_each_phi1 = true;
            end
            if nargin < 10 || isempty(path)
                path = "";
            end
            if nargin < 11 || isempty(simulation_mode)
                simulation_mode = "event";
            end
            if nargin < 12 || isempty(settling_method)
                settling_method = "dominant_pole";
            end
            if nargin < 13 || isempty(input_signs)
                input_signs = ones(size(Cs));
            end
            if nargin < 14 || isempty(sampling_topology)
                sampling_topology = "top_plate";
            end

            SCFBSumClass.validate_clock_phase(phi1, "phi1");
            SCFBSumClass.validate_clock_phase(phi2, "phi2");
            Cs = SCFBSumClass.validate_positive_vector(Cs, "Cs");
            SCFBSumClass.validate_positive_scalar(Cf, "Cf");
            SCFBSumClass.validate_nonnegative_scalar(CL, "CL");
            input_signs = SCFBSumClass.validate_input_signs(input_signs, numel(Cs));
            simulation_mode = SCFBSumClass.validate_simulation_mode(simulation_mode);
            settling_method = SCFBSumClass.validate_settling_method(settling_method);
            sampling_topology = SCFBSumClass.validate_sampling_topology(sampling_topology);

            obj@SISOCellClass(unique_name, tf(1), path);

            obj.Cs = reshape(Cs, 1, []);
            obj.Cf = Cf;
            obj.CL = CL;
            obj.vcm = vcm;
            obj.input_signs = reshape(input_signs, 1, []);
            obj.phi1 = phi1;
            obj.phi2 = phi2;
            obj.reset_feedback_each_phi1 = logical(reset_feedback_each_phi1);
            obj.simulation_mode = simulation_mode;
            obj.settling_method = settling_method;
            obj.sampling_topology = sampling_topology;
            obj.ota_behavioral_spec = ota_spec;
            obj.input_type = "voltage";
            obj.output_type = "voltage";
            obj.is_netlistable = false;
            obj.real_sizing = false;

            obj.Rin = Inf;
            obj.Cin = 0;
            obj.Rout = 0;
            obj.Cout = 0;
            obj.inherent_Rin = Inf;
            obj.inherent_Cin = 0;
            obj.inherent_Rout = 0;
            obj.inherent_Cout = 0;
            obj.VICM = vcm;
            obj.VOCM = vcm;

            [obj.ota_description, obj.ota_chart, obj.ota_tf, obj.ota_dc_gain] = obj.local_describe_ota(ota_spec);

            obj.chart = struct( ...
                'topology', "switched-capacitor feedback shell", ...
                'description', obj.local_sampling_description(), ...
                'simulation_mode', simulation_mode, ...
                'settling_method', settling_method, ...
                'sampling_topology', obj.sampling_topology, ...
                'netlist_style', obj.netlist_style, ...
                'prefer_prebuilt_ota_for_netlisting', obj.prefer_prebuilt_ota_for_netlisting, ...
                'ota_description', obj.ota_description, ...
                'ota_tf', obj.ota_tf, ...
                'ota_dc_gain', obj.ota_dc_gain, ...
                'Cs', obj.Cs, ...
                'input_signs', obj.input_signs, ...
                'Cf', Cf, ...
                'CL', CL, ...
                'Cpar_in', obj.Cpar_in, ...
                'vcm', vcm, ...
                'reset_feedback_each_phi1', obj.reset_feedback_each_phi1, ...
                'phi1', phi1.export_timing(), ...
                'phi2', phi2.export_timing());

            if strlength(path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/SC FB Sum', block_name);
                set_param(block_name, 'LinkStatus', 'none');
                obj.local_update_block();
            end
        end

        function gain = get_closed_loop_gain(obj)
            gain = obj.local_sampling_gain_sign() * obj.input_signs .* obj.Cs / obj.local_effective_denominator();
            if isscalar(gain)
                gain = gain(1);
            end
        end

        function tau = estimate_phi2_settling_tau(obj)
            cl_tf = obj.get_phi2_closedloop_tf();
            cl_poles = pole(cl_tf);
            if isempty(cl_poles)
                tau = 0;
                return
            end

            stable_poles = cl_poles(real(cl_poles) < 0);
            if isempty(stable_poles)
                tau = 0;
                return
            end

            dominant_pole = stable_poles(1);
            for idx = 2:numel(stable_poles)
                if abs(real(stable_poles(idx))) < abs(real(dominant_pole))
                    dominant_pole = stable_poles(idx);
                end
            end

            tau = -1 / real(dominant_pole);
        end

        function fraction = estimate_phi2_settling_fraction(obj)
            t_phi2 = obj.phi2.get_track_time();
            method = lower(string(obj.settling_method));

            if matches(method, "tf")
                fraction = obj.local_estimate_tf_settling_fraction(t_phi2);
            else
                tau = obj.estimate_phi2_settling_tau();
                if ~isfinite(tau) || (tau <= 0)
                    fraction = 1;
                else
                    fraction = 1 - exp(-t_phi2 / tau);
                end
            end

            if ~isfinite(fraction)
                fraction = 1;
            end
            fraction = min(max(real(fraction), 0), 1);
        end

        function alpha = estimate_phi2_settling_alpha(obj)
            alpha = 1 - obj.estimate_phi2_settling_fraction();
        end

        function A = get_ota_tf(obj)
            A = obj.ota_tf;
        end

        function A0 = get_ota_dc_gain(obj)
            A0 = obj.ota_dc_gain;
        end

        function set_ota_behavioral_spec(obj, ota_spec)
            obj.ota_behavioral_spec = ota_spec;
            [obj.ota_description, obj.ota_chart, obj.ota_tf, obj.ota_dc_gain] = obj.local_describe_ota(ota_spec);
            obj.chart.ota_description = obj.ota_description;
            obj.chart.ota_tf = obj.ota_tf;
            obj.chart.ota_dc_gain = obj.ota_dc_gain;
            obj.local_update_block();
        end

        function set_ota_implementation(obj, ota_impl_cell)
            obj.ota_impl_cell = ota_impl_cell;
        end

        function clear_ota_implementation(obj)
            obj.ota_impl_cell = [];
        end

        function ota_impl_cell = get_ota_implementation(obj)
            ota_impl_cell = obj.ota_impl_cell;
        end

        function tf_flag = has_prebuilt_ota(obj)
            tf_flag = ~isempty(obj.ota_impl_cell);
        end

        function set_netlist_style(obj, netlist_style)
            netlist_style = SCFBSumClass.validate_netlist_style(netlist_style);
            obj.netlist_style = netlist_style;
            obj.chart.netlist_style = obj.netlist_style;
        end

        function set_prefer_prebuilt_ota_for_netlisting(obj, prefer_flag)
            obj.prefer_prebuilt_ota_for_netlisting = logical(prefer_flag);
            obj.chart.prefer_prebuilt_ota_for_netlisting = obj.prefer_prebuilt_ota_for_netlisting;
        end

        function tf_flag = should_use_prebuilt_ota_for_netlisting(obj)
            tf_flag = obj.prefer_prebuilt_ota_for_netlisting && obj.has_prebuilt_ota();
        end

        function tf_flag = requires_prebuilt_ota_for_netlisting(obj)
            tf_flag = matches(obj.netlist_style, "explicit_netlist") && ~obj.should_use_prebuilt_ota_for_netlisting();
        end

        function assert_netlist_implementation_ready(obj)
            if obj.requires_prebuilt_ota_for_netlisting()
                error("SCFBSumClass:missingOtaImplementation", ...
                    ['SCFBSumClass explicit netlisting requires a prebuilt OTA implementation. ' ...
                     'Attach one with set_ota_implementation(...) before requesting explicit netlisting.']);
            end
        end

        function impl_spec = export_netlist_implementation_spec(obj)
            obj.assert_netlist_implementation_ready();
            impl_spec = struct( ...
                'topology', "sc fb sum explicit implementation", ...
                'netlist_style', obj.netlist_style, ...
                'use_prebuilt_ota', obj.should_use_prebuilt_ota_for_netlisting(), ...
                'ota_impl_cell', obj.ota_impl_cell, ...
                'ota_behavioral_spec', obj.ota_behavioral_spec, ...
                'Cs', obj.Cs, ...
                'Cf', obj.Cf, ...
                'CL', obj.CL, ...
                'Cpar_in', obj.Cpar_in, ...
                'vcm', obj.vcm, ...
                'input_signs', obj.input_signs, ...
                'sampling_topology', obj.sampling_topology, ...
                'reset_feedback_each_phi1', obj.reset_feedback_each_phi1, ...
                'phi1', obj.phi1.export_timing(), ...
                'phi2', obj.phi2.export_timing());
        end

        function tf_flag = is_bottom_plate_sampling(obj)
            tf_flag = matches(obj.sampling_topology, "bottom_plate");
        end

        function beta = get_phi2_feedback_factor(obj)
            beta = obj.Cf / (sum(obj.Cs) + obj.Cf + obj.Cpar_in);
        end

        function beta_tf = get_phi2_feedback_factor_tf(obj)
            beta_tf = tf(obj.get_phi2_feedback_factor());
        end

        function loop_tf = get_phi2_loopgain_tf(obj)
            if isempty(obj.ota_tf)
                loop_tf = tf(0);
                return
            end

            loop_tf = minreal(obj.ota_tf * obj.get_phi2_feedback_factor_tf(), 1e-9);
        end

        function cl_tf = get_phi2_closedloop_tf(obj)
            if isempty(obj.ota_tf)
                cl_tf = tf(0);
                return
            end

            beta_tf = obj.get_phi2_feedback_factor_tf();
            cl_tf = minreal(obj.ota_tf / (1 + obj.ota_tf * beta_tf), 1e-9);
        end

        function sampled = predict_sampled_input(obj, vin)
            sampled = SCFBSumClass.normalize_input_vector(vin, numel(obj.Cs), "vin");
        end

        function vphi1 = predict_phi1_output(obj, vout_prev)
            if obj.reset_feedback_each_phi1
                vphi1 = obj.vcm;
            else
                vphi1 = vout_prev;
            end
        end

        function vphi2 = predict_phi2_output(obj, vin_sampled, vout_prev)
            vphi1 = obj.predict_phi1_output(vout_prev);
            vtarget = obj.predict_phi2_target_output(vin_sampled, vout_prev);
            fraction = obj.estimate_phi2_settling_fraction();
            vphi2 = vphi1 + fraction * (vtarget - vphi1);
        end

        function vtarget = predict_phi2_target_output(obj, vin_sampled, vout_prev)
            vin_sampled = SCFBSumClass.normalize_input_vector(vin_sampled, numel(obj.Cs), "vin_sampled");
            u = vin_sampled - obj.vcm;
            y_prev = vout_prev - obj.vcm;
            den = obj.local_effective_denominator();
            q_input = sum(obj.input_signs .* obj.Cs .* u);
            gain_sign = obj.local_sampling_gain_sign();

            if obj.reset_feedback_each_phi1
                y = gain_sign * q_input / den;
            else
                y = (obj.Cf * y_prev + gain_sign * q_input) / den;
            end

            vtarget = obj.vcm + y;
        end
    end

    methods (Access = private)
        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            set_param(block_name + "/Cs", 'Value', mat2str(obj.Cs));
            set_param(block_name + "/Cf", 'Value', num2str(obj.Cf));
            set_param(block_name + "/CL", 'Value', num2str(obj.CL));
            set_param(block_name + "/CparIn", 'Value', num2str(obj.Cpar_in));
            set_param(block_name + "/Vcm", 'Value', num2str(obj.vcm));
            set_param(block_name + "/A0", 'Value', num2str(obj.ota_dc_gain));
            set_param(block_name + "/InputSigns", 'Value', mat2str(obj.input_signs));
            set_param(block_name + "/AlphaPhi2", 'Value', num2str(obj.estimate_phi2_settling_alpha()));
            set_param(block_name + "/ResetCfEachPhi1", 'Value', num2str(double(obj.reset_feedback_each_phi1)));
            set_param(block_name + "/SamplingTopologyCode", 'Value', num2str(obj.local_sampling_topology_code()));
        end

        function fraction = local_estimate_tf_settling_fraction(obj, t_phi2)
            cl_tf = obj.get_phi2_closedloop_tf();
            dc_cl = dcgain(cl_tf);

            if ~isfinite(dc_cl) || (abs(dc_cl) < 1e-18)
                fraction = 1;
                return
            end

            normalized_tf = minreal(cl_tf / dc_cl, 1e-9);
            t_eval = [0; t_phi2];
            try
                y_step = step(normalized_tf, t_eval);
                fraction = y_step(end);
            catch
                tau = obj.estimate_phi2_settling_tau();
                if ~isfinite(tau) || (tau <= 0)
                    fraction = 1;
                else
                    fraction = 1 - exp(-t_phi2 / tau);
                end
            end
        end

        function den = local_effective_denominator(obj)
            if isfinite(obj.ota_dc_gain) && (obj.ota_dc_gain > 0)
                den = obj.Cf + (sum(obj.Cs) + obj.Cf + obj.Cpar_in) / obj.ota_dc_gain;
            else
                den = obj.Cf;
            end
        end

        function description = local_sampling_description(obj)
            if obj.is_bottom_plate_sampling()
                description = "phi1 bottom-plate-samples input on Cs with the opposite plate reset near vcm; phi2 transfers the stored charge into Cf around an OTA virtual node with noninverting sampled-data gain.";
            else
                description = "phi1 top-plate-samples input on Cs; phi2 transfers charge into Cf around an OTA virtual node using charge conservation at the OTA input node with inverting sampled-data gain.";
            end
        end

        function code = local_sampling_topology_code(obj)
            if obj.is_bottom_plate_sampling()
                code = 1;
            else
                code = 0;
            end
        end

        function gain_sign = local_sampling_gain_sign(obj)
            if obj.is_bottom_plate_sampling()
                gain_sign = 1;
            else
                gain_sign = -1;
            end
        end

        function [ota_description, ota_chart, ota_tf, ota_dc_gain] = local_describe_ota(~, ota_spec)
            ota_chart = struct();
            ota_description = "ideal ota closure";
            ota_tf = tf(1e12);
            ota_dc_gain = Inf;

            if nargin < 2 || isempty(ota_spec)
                return
            end

            if isa(ota_spec, "SCOTAEquivalent")
                ota_description = ota_spec.description;
                ota_chart = ota_spec.chart;
                ota_tf = ota_spec.get_tf();
                ota_dc_gain = ota_spec.get_dc_gain();
                return
            end

            if isa(ota_spec, "IdealGmClass")
                ota_description = "IdealGmClass";
                ota_chart = ota_spec.chart;
                ota_tf = minreal(series(ota_spec.tf, tf(ota_spec.Rout_ideal)), 1e-9);
                ota_dc_gain = dcgain(ota_tf);
                return
            end

            if isstring(ota_spec) || ischar(ota_spec)
                ota_description = string(ota_spec);
                return
            end

            if isstruct(ota_spec)
                ota_chart = ota_spec;
                if isfield(ota_spec, 'topology')
                    ota_description = string(ota_spec.topology);
                else
                    ota_description = "struct ota spec";
                end
                if isfield(ota_spec, 'tf_ota')
                    ota_tf = minreal(ota_spec.tf_ota, 1e-9);
                    ota_dc_gain = dcgain(ota_tf);
                end
                if isfield(ota_spec, 'ota_dc_gain')
                    ota_dc_gain = ota_spec.ota_dc_gain;
                end
            end
        end
    end

    methods (Static, Access = private)
        function validate_clock_phase(clock_phase, arg_name)
            if ~isa(clock_phase, "ClockPhaseClass")
                error("SCFBSumClass:invalidClockPhase", ...
                    "%s must be a ClockPhaseClass object.", arg_name);
            end
        end

        function simulation_mode = validate_simulation_mode(simulation_mode)
            simulation_mode = lower(string(simulation_mode));
            if ~matches(simulation_mode, "event")
                error("SCFBSumClass:invalidMode", ...
                    "SCFBSumClass currently supports only ""event"" mode.");
            end
        end

        function settling_method = validate_settling_method(settling_method)
            settling_method = lower(string(settling_method));
            if ~(matches(settling_method, "dominant_pole") || matches(settling_method, "tf"))
                error("SCFBSumClass:invalidSettlingMethod", ...
                    "settling_method must be ""dominant_pole"" or ""tf"".");
            end
        end

        function sampling_topology = validate_sampling_topology(sampling_topology)
            sampling_topology = lower(string(sampling_topology));
            if ~(matches(sampling_topology, "top_plate") || matches(sampling_topology, "bottom_plate"))
                error("SCFBSumClass:invalidSamplingTopology", ...
                    "sampling_topology must be ""top_plate"" or ""bottom_plate"".");
            end
        end

        function netlist_style = validate_netlist_style(netlist_style)
            netlist_style = lower(string(netlist_style));
            if ~(matches(netlist_style, "behavioral_shell") || matches(netlist_style, "explicit_netlist"))
                error("SCFBSumClass:invalidNetlistStyle", ...
                    "netlist_style must be ""behavioral_shell"" or ""explicit_netlist"".");
            end
        end

        function validate_positive_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0)
                error("SCFBSumClass:invalidValue", ...
                    "%s must be a finite positive scalar.", value_name);
            end
        end

        function value = validate_positive_vector(value, value_name)
            if isempty(value) || ~isnumeric(value)
                error("SCFBSumClass:invalidValue", ...
                    "%s must be a nonempty numeric vector.", value_name);
            end
            value = reshape(value, 1, []);
            if any(~isfinite(value)) || any(value <= 0)
                error("SCFBSumClass:invalidValue", ...
                    "%s entries must be finite positive values.", value_name);
            end
        end

        function validate_nonnegative_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value < 0)
                error("SCFBSumClass:invalidValue", ...
                    "%s must be a finite nonnegative scalar.", value_name);
            end
        end

        function input_signs = validate_input_signs(input_signs, expected_len)
            if isempty(input_signs) || ~isnumeric(input_signs)
                error("SCFBSumClass:invalidInputSigns", ...
                    "input_signs must be a numeric vector.");
            end
            input_signs = reshape(input_signs, 1, []);
            if numel(input_signs) ~= expected_len
                error("SCFBSumClass:invalidInputSigns", ...
                    "input_signs must match the length of Cs.");
            end
            if any(~isfinite(input_signs)) || any(abs(input_signs) ~= 1)
                error("SCFBSumClass:invalidInputSigns", ...
                    "input_signs entries must be +1 or -1.");
            end
        end

        function vec = normalize_input_vector(vec, expected_len, value_name)
            if ~isnumeric(vec)
                error("SCFBSumClass:invalidInputVector", ...
                    "%s must be numeric.", value_name);
            end
            vec = reshape(vec, 1, []);
            if numel(vec) ~= expected_len
                error("SCFBSumClass:invalidInputVector", ...
                    "%s must have %d entries to match Cs.", value_name, expected_len);
            end
        end
    end
end

function local_ensure_soft_cell_library_loaded()
if bdIsLoaded('analog_soft_cells')
    return
end

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
lib_path = fullfile(repo_root, 'analog_soft_cell_library', 'analog_soft_cells.slx');
load_system(lib_path);
end

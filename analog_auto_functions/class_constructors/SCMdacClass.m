classdef SCMdacClass < SoftCellClass
    % Event-driven switched-capacitor MDAC / residue-amplifier shell.
    %
    % The shell models:
    %   1. phi1 bottom-plate sampling of Vin onto a capacitor array
    %   2. phi2 residue generation by switching the opposite plates to
    %      code-dependent reference voltages while the OTA closes around Cf
    %   3. finite OTA DC gain and finite phi2 settling error

    properties
        sample_caps {mustBeNumeric} = 1e-12
        Cf {mustBeNumeric} = 1e-12
        CL {mustBeNumeric} = 0
        Cpar_in {mustBeNumeric} = 0
        vrefp {mustBeNumeric} = 1
        vrefn {mustBeNumeric} = -1
        vcm {mustBeNumeric} = 0
        reset_feedback_each_phi1 logical = true
        initial_sampled_input {mustBeNumeric} = 0
        simulation_mode string = "event"
        settling_method string = "dominant_pole"
        netlist_style string = "behavioral_shell"
        prefer_prebuilt_ota_for_netlisting logical = true
    end

    properties (Hidden = true)
        sample_phase = []
        amplify_phase = []
        ota_behavioral_spec = []
        ota_impl_cell = []
        ota_description string = "ideal ota closure"
        ota_chart = struct()
        ota_tf
        ota_dc_gain {mustBeNumeric} = Inf
        total_sample_cap {mustBeNumeric} = 0
        normalized_weights = []
        chart = struct()
    end

    methods
        function obj = SCMdacClass(unique_name, ota_spec, sample_caps, Cf, CL, ...
                sample_phase, amplify_phase, vrefp, vrefn, vcm, Cpar_in, ...
                initial_sampled_input, path, simulation_mode, settling_method, reset_feedback_each_phi1)

            if nargin < 4 || isempty(Cf)
                Cf = 1e-12;
            end
            if nargin < 5 || isempty(CL)
                CL = 0;
            end
            if nargin < 8 || isempty(vrefp)
                vrefp = 1;
            end
            if nargin < 9 || isempty(vrefn)
                vrefn = -1;
            end
            if nargin < 10 || isempty(vcm)
                vcm = 0;
            end
            if nargin < 11 || isempty(Cpar_in)
                Cpar_in = 0;
            end
            if nargin < 12 || isempty(initial_sampled_input)
                initial_sampled_input = vcm;
            end
            if nargin < 13 || isempty(path)
                path = "";
            end
            if nargin < 14 || isempty(simulation_mode)
                simulation_mode = "event";
            end
            if nargin < 15 || isempty(settling_method)
                settling_method = "dominant_pole";
            end
            if nargin < 16 || isempty(reset_feedback_each_phi1)
                reset_feedback_each_phi1 = true;
            end

            SCMdacClass.validate_clock_phase(sample_phase, "sample_phase");
            SCMdacClass.validate_clock_phase(amplify_phase, "amplify_phase");
            sample_caps = SCMdacClass.validate_positive_vector(sample_caps, "sample_caps");
            SCMdacClass.validate_positive_scalar(Cf, "Cf");
            SCMdacClass.validate_nonnegative_scalar(CL, "CL");
            SCMdacClass.validate_nonnegative_scalar(Cpar_in, "Cpar_in");
            SCMdacClass.validate_finite_scalar(initial_sampled_input, "initial_sampled_input");
            simulation_mode = SCMdacClass.validate_simulation_mode(simulation_mode);
            settling_method = SCMdacClass.validate_settling_method(settling_method);

            obj@SoftCellClass(unique_name, tf(1), path);

            obj.sample_phase = sample_phase;
            obj.amplify_phase = amplify_phase;
            obj.sample_caps = reshape(sample_caps, 1, []);
            obj.Cf = Cf;
            obj.CL = CL;
            obj.Cpar_in = Cpar_in;
            obj.vrefp = vrefp;
            obj.vrefn = vrefn;
            obj.vcm = vcm;
            obj.initial_sampled_input = initial_sampled_input;
            obj.simulation_mode = simulation_mode;
            obj.settling_method = settling_method;
            obj.reset_feedback_each_phi1 = logical(reset_feedback_each_phi1);
            obj.is_netlistable = false;
            obj.real_sizing = false;
            obj.ota_behavioral_spec = ota_spec;

            obj.local_update_cap_weights();
            [obj.ota_description, obj.ota_chart, obj.ota_tf, obj.ota_dc_gain] = obj.local_describe_ota(ota_spec);

            obj.chart = struct( ...
                'topology', "switched-capacitor mdac", ...
                'description', "phi1 bottom-plate samples Vin onto the MDAC capacitor array; phi2 switches the opposite plates using the digital code to generate residue around an OTA-closed Cf.", ...
                'simulation_mode', simulation_mode, ...
                'settling_method', settling_method, ...
                'netlist_style', obj.netlist_style, ...
                'prefer_prebuilt_ota_for_netlisting', obj.prefer_prebuilt_ota_for_netlisting, ...
                'ota_description', obj.ota_description, ...
                'ota_tf', obj.ota_tf, ...
                'ota_dc_gain', obj.ota_dc_gain, ...
                'sample_caps', obj.sample_caps, ...
                'normalized_weights', obj.normalized_weights, ...
                'Cf', obj.Cf, ...
                'CL', obj.CL, ...
                'Cpar_in', obj.Cpar_in, ...
                'vrefp', obj.vrefp, ...
                'vrefn', obj.vrefn, ...
                'vcm', obj.vcm, ...
                'reset_feedback_each_phi1', obj.reset_feedback_each_phi1, ...
                'sample_phase', sample_phase.export_timing(), ...
                'amplify_phase', amplify_phase.export_timing());

            if strlength(path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/SC MDAC', block_name);
                set_param(block_name, 'LinkStatus', 'none');
                obj.local_update_block();
            end
        end

        function cap = get_total_sample_cap(obj)
            cap = obj.total_sample_cap;
        end

        function weights = get_normalized_weights(obj)
            weights = obj.normalized_weights;
        end

        function gain = get_ideal_residue_gain(obj)
            gain = obj.total_sample_cap / obj.Cf;
        end

        function vdac = predict_vdac(obj, code)
            top_plate_voltages = obj.decode_top_plate_voltages(code);
            vdac = sum(obj.sample_caps .* top_plate_voltages) / obj.total_sample_cap;
        end

        function sampled = predict_sampled_input(~, vin)
            SCMdacClass.validate_finite_scalar(vin, "vin");
            sampled = vin;
        end

        function vphi1 = predict_phi1_output(obj, vout_prev)
            if obj.reset_feedback_each_phi1
                vphi1 = obj.vcm;
            else
                vphi1 = vout_prev;
            end
        end

        function residue = predict_ideal_residue(obj, vin_sampled, code)
            SCMdacClass.validate_finite_scalar(vin_sampled, "vin_sampled");
            residue = obj.get_ideal_residue_gain() * (vin_sampled - obj.predict_vdac(code));
        end

        function vtarget = predict_phi2_target_output(obj, vin_sampled, code, vout_prev)
            SCMdacClass.validate_finite_scalar(vin_sampled, "vin_sampled");

            y_prev = vout_prev - obj.vcm;
            den = obj.local_effective_denominator();
            top_plate_voltages = obj.decode_top_plate_voltages(code);
            q_sample = obj.total_sample_cap * (vin_sampled - obj.vcm);
            q_dac = sum(obj.sample_caps .* (top_plate_voltages - obj.vcm));
            q_residue = q_sample - q_dac;

            if obj.reset_feedback_each_phi1
                y = q_residue / den;
            else
                y = (obj.Cf * y_prev + q_residue) / den;
            end

            vtarget = obj.vcm + y;
        end

        function vphi2 = predict_phi2_output(obj, vin_sampled, code, vout_prev)
            vphi1 = obj.predict_phi1_output(vout_prev);
            vtarget = obj.predict_phi2_target_output(vin_sampled, code, vout_prev);
            fraction = obj.estimate_phi2_settling_fraction();
            vphi2 = vphi1 + fraction * (vtarget - vphi1);
        end

        function beta = get_phi2_feedback_factor(obj)
            beta = obj.Cf / (obj.total_sample_cap + obj.Cf + obj.Cpar_in);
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
            t_phi2 = obj.amplify_phase.get_track_time();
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

        function A0 = get_ota_dc_gain(obj)
            A0 = obj.ota_dc_gain;
        end

        function A = get_ota_tf(obj)
            A = obj.ota_tf;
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
            netlist_style = SCMdacClass.validate_netlist_style(netlist_style);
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
                error("SCMdacClass:missingOtaImplementation", ...
                    ['SCMdacClass explicit netlisting requires a prebuilt OTA implementation. ' ...
                     'Attach one with set_ota_implementation(...) before requesting explicit netlisting.']);
            end
        end

        function impl_spec = export_netlist_implementation_spec(obj)
            obj.assert_netlist_implementation_ready();
            impl_spec = struct( ...
                'topology', "sc mdac explicit implementation", ...
                'netlist_style', obj.netlist_style, ...
                'use_prebuilt_ota', obj.should_use_prebuilt_ota_for_netlisting(), ...
                'ota_impl_cell', obj.ota_impl_cell, ...
                'ota_behavioral_spec', obj.ota_behavioral_spec, ...
                'sample_caps', obj.sample_caps, ...
                'Cf', obj.Cf, ...
                'CL', obj.CL, ...
                'Cpar_in', obj.Cpar_in, ...
                'vrefp', obj.vrefp, ...
                'vrefn', obj.vrefn, ...
                'vcm', obj.vcm, ...
                'reset_feedback_each_phi1', obj.reset_feedback_each_phi1, ...
                'sample_phase', obj.sample_phase.export_timing(), ...
                'amplify_phase', obj.amplify_phase.export_timing());
        end

        function top_plate_voltages = decode_top_plate_voltages(obj, code)
            nbits = numel(obj.sample_caps);
            code_uint = uint32(max(round(code), 0));
            top_plate_voltages = obj.vrefn * ones(1, nbits);

            for idx = 1:nbits
                bit_pos = nbits - idx + 1;
                if bitget(code_uint, bit_pos)
                    top_plate_voltages(idx) = obj.vrefp;
                end
            end
        end
    end

    methods (Access = private)
        function local_update_cap_weights(obj)
            obj.total_sample_cap = sum(obj.sample_caps);
            if obj.total_sample_cap <= 0
                error("SCMdacClass:invalidTotalSampleCap", ...
                    "The total MDAC sample capacitance must be positive.");
            end
            obj.normalized_weights = obj.sample_caps / obj.total_sample_cap;
        end

        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            set_param(block_name + "/SampleCaps", 'Value', mat2str(obj.sample_caps));
            set_param(block_name + "/Cf", 'Value', num2str(obj.Cf));
            set_param(block_name + "/CL", 'Value', num2str(obj.CL));
            set_param(block_name + "/CparIn", 'Value', num2str(obj.Cpar_in));
            set_param(block_name + "/Vcm", 'Value', num2str(obj.vcm));
            set_param(block_name + "/A0", 'Value', num2str(obj.ota_dc_gain));
            set_param(block_name + "/VrefP", 'Value', num2str(obj.vrefp));
            set_param(block_name + "/VrefN", 'Value', num2str(obj.vrefn));
            set_param(block_name + "/AlphaPhi2", 'Value', num2str(obj.estimate_phi2_settling_alpha()));
            set_param(block_name + "/ResetCfEachPhi1", 'Value', num2str(double(obj.reset_feedback_each_phi1)));
            set_param(block_name + "/IC", 'Value', num2str(obj.initial_sampled_input));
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
                den = obj.Cf + (obj.total_sample_cap + obj.Cf + obj.Cpar_in) / obj.ota_dc_gain;
            else
                den = obj.Cf;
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

    methods (Static)
        function bit_caps = binary_weighted_caps(nbits, unit_cap)
            SCMdacClass.validate_positive_integer(nbits, "nbits");
            SCMdacClass.validate_positive_scalar(unit_cap, "unit_cap");
            bit_caps = unit_cap * 2.^((nbits - 1):-1:0);
        end
    end

    methods (Static, Access = private)
        function validate_clock_phase(clock_phase, arg_name)
            if ~isa(clock_phase, "ClockPhaseClass")
                error("SCMdacClass:invalidClockPhase", ...
                    "%s must be a ClockPhaseClass object.", arg_name);
            end
        end

        function simulation_mode = validate_simulation_mode(simulation_mode)
            simulation_mode = lower(string(simulation_mode));
            if ~matches(simulation_mode, "event")
                error("SCMdacClass:invalidMode", ...
                    "SCMdacClass currently supports only ""event"" mode.");
            end
        end

        function netlist_style = validate_netlist_style(netlist_style)
            netlist_style = lower(string(netlist_style));
            if ~(matches(netlist_style, "behavioral_shell") || matches(netlist_style, "explicit_netlist"))
                error("SCMdacClass:invalidNetlistStyle", ...
                    "netlist_style must be ""behavioral_shell"" or ""explicit_netlist"".");
            end
        end

        function settling_method = validate_settling_method(settling_method)
            settling_method = lower(string(settling_method));
            if ~(matches(settling_method, "dominant_pole") || matches(settling_method, "tf"))
                error("SCMdacClass:invalidSettlingMethod", ...
                    "settling_method must be ""dominant_pole"" or ""tf"".");
            end
        end

        function value = validate_positive_vector(value, value_name)
            if isempty(value) || ~isnumeric(value)
                error("SCMdacClass:invalidValue", ...
                    "%s must be a nonempty numeric vector.", value_name);
            end
            value = reshape(value, 1, []);
            if any(~isfinite(value)) || any(value <= 0)
                error("SCMdacClass:invalidValue", ...
                    "%s entries must be finite positive values.", value_name);
            end
        end

        function validate_positive_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0)
                error("SCMdacClass:invalidValue", ...
                    "%s must be a finite positive scalar.", value_name);
            end
        end

        function validate_nonnegative_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value < 0)
                error("SCMdacClass:invalidValue", ...
                    "%s must be a finite nonnegative scalar.", value_name);
            end
        end

        function validate_finite_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value)
                error("SCMdacClass:invalidValue", ...
                    "%s must be a finite scalar.", value_name);
            end
        end

        function validate_positive_integer(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0) || (round(value) ~= value)
                error("SCMdacClass:invalidValue", ...
                    "%s must be a finite positive integer.", value_name);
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

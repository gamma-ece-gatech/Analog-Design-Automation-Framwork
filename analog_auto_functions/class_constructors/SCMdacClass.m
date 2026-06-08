classdef SCMdacClass < SISOCellClass
    % Event- or waveform-mode switched-capacitor MDAC / residue shell.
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
        downstream_sampling_load {mustBeNumeric} = 0
        Cpar_in {mustBeNumeric} = 0
        vrefp {mustBeNumeric} = 1
        vrefn {mustBeNumeric} = -1
        vcm {mustBeNumeric} = 0
        reset_feedback_each_phi1 logical = true
        initial_sampled_input {mustBeNumeric} = 0
        include_slew_effects logical = false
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
        code_cap_count {mustBeNumeric} = 1
        dummy_cap_indices {mustBeNumeric} = []
        normalized_weights = []
        downstream_sampling_load_keys string = strings(1, 0)
        downstream_sampling_load_values double = zeros(1, 0)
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

            obj@SISOCellClass(unique_name, tf(1), path);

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
            obj.input_type = "voltage";
            obj.output_type = "voltage";
            obj.Rin = Inf;
            obj.Cin = 0;
            obj.Rout = 0;
            obj.Cout = obj.get_effective_output_load_cap();
            obj.inherent_Rin = Inf;
            obj.inherent_Cin = 0;
            obj.inherent_Rout = 0;
            obj.inherent_Cout = obj.get_effective_output_load_cap();
            obj.VICM = vcm;
            obj.VOCM = vcm;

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
                'code_cap_count', obj.code_cap_count, ...
                'dummy_cap_indices', obj.dummy_cap_indices, ...
                'normalized_weights', obj.normalized_weights, ...
                'Cf', obj.Cf, ...
                'CL', obj.CL, ...
                'downstream_sampling_load', obj.downstream_sampling_load, ...
                'effective_CL', obj.get_effective_output_load_cap(), ...
                'Cpar_in', obj.Cpar_in, ...
                'vrefp', obj.vrefp, ...
                'vrefn', obj.vrefn, ...
                'vcm', obj.vcm, ...
                'reset_feedback_each_phi1', obj.reset_feedback_each_phi1, ...
                'include_slew_effects', obj.include_slew_effects, ...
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

        function cap_array = get_physical_cap_array(obj)
            cap_array = obj.sample_caps;
        end

        function count = get_code_cap_count(obj)
            count = obj.code_cap_count;
        end

        function indices = get_dummy_cap_indices(obj)
            indices = obj.dummy_cap_indices;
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

        function vopen = predict_phi2_open_circuit_output(obj, vin_sampled, code, vout_prev)
            SCMdacClass.validate_finite_scalar(vin_sampled, "vin_sampled");

            y_prev = vout_prev - obj.vcm;
            top_plate_voltages = obj.decode_top_plate_voltages(code);
            q_sample = obj.total_sample_cap * (vin_sampled - obj.vcm);
            q_dac = sum(obj.sample_caps .* (top_plate_voltages - obj.vcm));
            q_residue = q_sample - q_dac;

            if obj.reset_feedback_each_phi1
                y = q_residue / obj.Cf;
            else
                y = y_prev + q_residue / obj.Cf;
            end

            vopen = obj.vcm + y;
        end

        function vreconnect = predict_phi2_reconnect_output(obj, vin_sampled, code, vout_prev)
            if obj.reset_feedback_each_phi1 || (obj.get_effective_output_load_cap() <= 0)
                vreconnect = obj.predict_phi1_output(vout_prev);
                return
            end

            vopen = obj.predict_phi2_open_circuit_output(vin_sampled, code, vout_prev);
            gamma = obj.local_reconnect_charge_sharing_factor();
            vreconnect = obj.vcm + gamma * (vopen - obj.vcm);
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
            if obj.include_slew_effects
                vphi2 = obj.local_predict_phi2_output_with_slew(vin_sampled, code, vout_prev);
                return
            end

            vphi1 = obj.predict_phi2_reconnect_output(vin_sampled, code, vout_prev);
            vtarget = obj.predict_phi2_target_output(vin_sampled, code, vout_prev);
            fraction = obj.estimate_phi2_settling_fraction();
            vphi2 = vphi1 + fraction * (vtarget - vphi1);
        end

        function waveform = predict_phi2_waveform(obj, vin_sampled, code, vout_prev, num_points)
            if nargin < 5 || isempty(num_points)
                num_points = 200;
            end

            waveform = obj.local_build_phi2_waveform(vin_sampled, code, vout_prev, num_points);
        end

        function waveform = predict_cycle_waveform(obj, vin_sampled, code, vout_prev, num_points_per_phase)
            if nargin < 5 || isempty(num_points_per_phase)
                num_points_per_phase = 200;
            end

            SCMdacClass.validate_positive_integer(num_points_per_phase, "num_points_per_phase");

            t_phi1 = obj.sample_phase.get_track_time();
            t_phi2 = obj.amplify_phase.get_track_time();
            vphi1 = obj.predict_phi1_output(vout_prev);
            phi2_waveform = obj.local_build_phi2_waveform(vin_sampled, code, vout_prev, num_points_per_phase);

            t1 = linspace(0, t_phi1, num_points_per_phase + 1);
            v1 = vphi1 * ones(size(t1));

            t2 = t_phi1 + phi2_waveform.t;
            v2 = phi2_waveform.vout;

            waveform = struct( ...
                'mode', "cycle_waveform", ...
                'simulation_mode', obj.simulation_mode, ...
                't', [t1 t2(2:end)], ...
                'vout', [v1 v2(2:end)], ...
                'phi1_duration', t_phi1, ...
                'phi2_duration', t_phi2, ...
                'phi1_value', vphi1, ...
                'phi2', phi2_waveform);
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

        function response = get_phi2_loopgain_frequency_response(obj, freq_hz)
            if nargin < 2 || isempty(freq_hz)
                response = obj.local_default_loopgain_response();
                return
            end

            freq_hz = SCMdacClass.validate_positive_vector(freq_hz, "freq_hz");
            response = obj.local_build_loopgain_response(freq_hz);
        end

        function summary = get_phi2_phase_margin(obj)
            loop_tf = obj.get_phi2_loopgain_tf();
            [gm, pm, wgc, wpc] = margin(loop_tf);

            unity_freq_hz = obj.local_scalar_from_margin_frequency(wpc);
            phase_cross_freq_hz = obj.local_scalar_from_margin_frequency(wgc);
            gain_margin = obj.local_scalar_from_margin_value(gm);
            phase_margin_deg = obj.local_scalar_from_margin_value(pm);

            if isempty(gain_margin)
                gain_margin = NaN;
            end
            if isempty(phase_margin_deg)
                phase_margin_deg = NaN;
            end

            if isfinite(gain_margin) && (gain_margin > 0)
                gain_margin_db = 20 * log10(gain_margin);
            elseif isinf(gain_margin)
                gain_margin_db = Inf;
            else
                gain_margin_db = NaN;
            end

            summary = struct( ...
                'beta', obj.get_phi2_feedback_factor(), ...
                'loopgain_dc', local_scalarize_tf_gain(dcgain(loop_tf)), ...
                'gain_margin', gain_margin, ...
                'gain_margin_db', gain_margin_db, ...
                'phase_margin_deg', phase_margin_deg, ...
                'unity_gain_frequency_hz', unity_freq_hz, ...
                'phase_cross_frequency_hz', phase_cross_freq_hz, ...
                'loop_tf', loop_tf);
        end

        function report = report_phi2_loopgain(obj, freq_hz)
            if nargin < 2
                freq_hz = [];
            end

            summary = obj.get_phi2_phase_margin();
            response = obj.get_phi2_loopgain_frequency_response(freq_hz);

            fprintf('SCMdac %s phi2 loop gain summary:\\n', obj.unique_name);
            fprintf('  beta = %.6g\\n', summary.beta);
            fprintf('  dc loop gain = %.6g V/V\\n', summary.loopgain_dc);
            if isfinite(summary.unity_gain_frequency_hz) && (summary.unity_gain_frequency_hz > 0)
                fprintf('  unity-gain frequency = %sHz\\n', num2spectre(summary.unity_gain_frequency_hz));
            else
                fprintf('  unity-gain frequency = not found\\n');
            end
            if isfinite(summary.phase_margin_deg)
                fprintf('  phase margin = %.2f deg\\n', summary.phase_margin_deg);
            else
                fprintf('  phase margin = not found\\n');
            end

            report = struct('summary', summary, 'response', response);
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
            fraction = obj.local_estimate_settling_fraction_for_time(t_phi2);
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

        function set_downstream_sampling_load(obj, load_cap)
            SCMdacClass.validate_nonnegative_scalar(load_cap, "load_cap");
            obj.downstream_sampling_load = load_cap;
            obj.downstream_sampling_load_keys = strings(1, 0);
            obj.downstream_sampling_load_values = zeros(1, 0);
            obj.local_refresh_effective_output_load();
            [obj.ota_description, obj.ota_chart, obj.ota_tf, obj.ota_dc_gain] = obj.local_describe_ota(obj.ota_behavioral_spec);
            obj.chart.ota_description = obj.ota_description;
            obj.chart.ota_tf = obj.ota_tf;
            obj.chart.ota_dc_gain = obj.ota_dc_gain;
            obj.chart.downstream_sampling_load = obj.downstream_sampling_load;
            obj.chart.effective_CL = obj.get_effective_output_load_cap();
            obj.local_update_block();
        end

        function set_include_slew_effects(obj, include_flag)
            obj.include_slew_effects = logical(include_flag);
            obj.chart.include_slew_effects = obj.include_slew_effects;
            obj.local_update_block();
        end

        function load_cap = get_downstream_sampling_load(obj)
            load_cap = obj.downstream_sampling_load;
        end

        function set_downstream_sampling_load_contribution(obj, load_key, load_cap)
            load_key = string(load_key);
            SCMdacClass.validate_nonnegative_scalar(load_cap, "load_cap");

            idx = find(obj.downstream_sampling_load_keys == load_key, 1);
            if isempty(idx)
                obj.downstream_sampling_load_keys(end + 1) = load_key;
                obj.downstream_sampling_load_values(end + 1) = load_cap;
            else
                obj.downstream_sampling_load_values(idx) = load_cap;
            end

            obj.downstream_sampling_load = sum(obj.downstream_sampling_load_values);
            obj.local_refresh_effective_output_load();
            [obj.ota_description, obj.ota_chart, obj.ota_tf, obj.ota_dc_gain] = obj.local_describe_ota(obj.ota_behavioral_spec);
            obj.chart.ota_description = obj.ota_description;
            obj.chart.ota_tf = obj.ota_tf;
            obj.chart.ota_dc_gain = obj.ota_dc_gain;
            obj.local_update_block();
        end

        function load_cap = get_effective_output_load_cap(obj)
            load_cap = obj.CL + obj.downstream_sampling_load;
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
                'downstream_sampling_load', obj.downstream_sampling_load, ...
                'effective_CL', obj.get_effective_output_load_cap(), ...
                'Cpar_in', obj.Cpar_in, ...
                'vrefp', obj.vrefp, ...
                'vrefn', obj.vrefn, ...
                'vcm', obj.vcm, ...
                'reset_feedback_each_phi1', obj.reset_feedback_each_phi1, ...
                'sample_phase', obj.sample_phase.export_timing(), ...
                'amplify_phase', obj.amplify_phase.export_timing());
        end

        function top_plate_voltages = decode_top_plate_voltages(obj, code)
            nbits = obj.code_cap_count;
            code_uint = uint32(max(round(code), 0));
            top_plate_voltages = obj.vcm * ones(1, numel(obj.sample_caps));

            for idx = 1:nbits
                bit_pos = nbits - idx + 1;
                if bitget(code_uint, bit_pos)
                    top_plate_voltages(idx) = obj.vrefp;
                else
                    top_plate_voltages(idx) = obj.vrefn;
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
            obj.code_cap_count = obj.local_infer_code_cap_count();
            obj.dummy_cap_indices = (obj.code_cap_count + 1):numel(obj.sample_caps);
            obj.normalized_weights = obj.sample_caps / obj.total_sample_cap;
        end

        function code_cap_count = local_infer_code_cap_count(obj)
            code_cap_count = numel(obj.sample_caps);
            if code_cap_count < 2
                return
            end

            last_cap = obj.sample_caps(end);
            previous_cap = obj.sample_caps(end - 1);
            tolerance = eps(max(abs([last_cap previous_cap 1])));
            if abs(last_cap - previous_cap) <= tolerance
                code_cap_count = code_cap_count - 1;
            end
        end

        function local_refresh_effective_output_load(obj)
            effective_cl = obj.get_effective_output_load_cap();
            obj.Cout = effective_cl;
            obj.inherent_Cout = effective_cl;
            obj.chart.CL = obj.CL;
            obj.chart.downstream_sampling_load = obj.downstream_sampling_load;
            obj.chart.effective_CL = effective_cl;
        end

        function fraction = local_estimate_settling_fraction_for_time(obj, t_settle)
            if t_settle <= 0
                fraction = 0;
                return
            end

            method = lower(string(obj.settling_method));
            if matches(method, "tf")
                fraction = obj.local_estimate_tf_settling_fraction(t_settle);
            else
                tau = obj.estimate_phi2_settling_tau();
                if ~isfinite(tau) || (tau <= 0)
                    fraction = 1;
                else
                    fraction = 1 - exp(-t_settle / tau);
                end
            end

            if ~isfinite(fraction)
                fraction = 1;
            end
            fraction = min(max(real(fraction), 0), 1);
        end

        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            set_param(block_name + "/SampleCaps", 'Value', mat2str(obj.sample_caps));
            set_param(block_name + "/Cf", 'Value', num2str(obj.Cf));
            set_param(block_name + "/CL", 'Value', num2str(obj.get_effective_output_load_cap()));
            set_param(block_name + "/CparIn", 'Value', num2str(obj.Cpar_in));
            set_param(block_name + "/Vcm", 'Value', num2str(obj.vcm));
            set_param(block_name + "/A0", 'Value', num2str(obj.ota_dc_gain));
            set_param(block_name + "/VrefP", 'Value', num2str(obj.vrefp));
            set_param(block_name + "/VrefN", 'Value', num2str(obj.vrefn));
            set_param(block_name + "/AlphaPhi2", 'Value', num2str(obj.estimate_phi2_settling_alpha()));
            set_param(block_name + "/TauPhi2", 'Value', num2str(obj.local_waveform_small_signal_tau(obj.amplify_phase.get_track_time())));
            set_param(block_name + "/ResetCfEachPhi1", 'Value', num2str(double(obj.reset_feedback_each_phi1)));
            set_param(block_name + "/IC", 'Value', num2str(obj.initial_sampled_input));
            set_param(block_name + "/SimulationModeCode", 'Value', num2str(double(matches(obj.simulation_mode, "waveform"))));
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

        function gamma = local_reconnect_charge_sharing_factor(obj)
            c_series = obj.local_series_share_cap();
            gamma = c_series / (c_series + obj.get_effective_output_load_cap());
        end

        function c_series = local_series_share_cap(obj)
            c_series = (obj.total_sample_cap * obj.Cf) / (obj.total_sample_cap + obj.Cf);
        end

        function waveform = local_build_phi2_waveform(obj, vin_sampled, code, vout_prev, num_points)
            SCMdacClass.validate_positive_integer(num_points, "num_points");

            t_phi2 = obj.amplify_phase.get_track_time();
            vstart = obj.predict_phi2_reconnect_output(vin_sampled, code, vout_prev);
            vtarget = obj.predict_phi2_target_output(vin_sampled, code, vout_prev);
            tau_small_signal = obj.local_waveform_small_signal_tau(t_phi2);
            t = linspace(0, t_phi2, num_points + 1);
            [vout, settling_profile] = obj.local_predict_phi2_small_signal_waveform(vstart, vtarget, t, tau_small_signal);

            [vin_jump, beta_slew] = obj.local_predict_initial_input_jump(vin_sampled, code);
            [slew_boundary, slew_rate] = obj.local_get_slew_boundary_and_rate();
            slew_active = obj.include_slew_effects && ...
                isfinite(vin_jump) && isfinite(beta_slew) && isfinite(slew_boundary) && ...
                isfinite(slew_rate) && (slew_rate > 0) && (beta_slew > 0) && ...
                (abs(vin_jump) > slew_boundary) && (vtarget ~= vstart);

            t_slew = 0;
            v_after_slew = vstart;
            output_direction = sign(vtarget - vstart);
            vin_error = vin_jump * ones(size(t));
            waveform_mode = "small_signal";

            if slew_active
                input_direction = sign(vin_jump);
                input_excess = abs(vin_jump) - slew_boundary;
                input_reduction_rate = beta_slew * slew_rate;
                t_slew = min(t_phi2, input_excess / input_reduction_rate);
                v_after_slew = vstart + output_direction * slew_rate * t_slew;
                if output_direction > 0
                    v_after_slew = min(v_after_slew, vtarget);
                else
                    v_after_slew = max(v_after_slew, vtarget);
                end

                slew_mask = (t <= t_slew);
                vout(slew_mask) = vstart + output_direction * slew_rate * t(slew_mask);
                if output_direction > 0
                    vout(slew_mask) = min(vout(slew_mask), vtarget);
                else
                    vout(slew_mask) = max(vout(slew_mask), vtarget);
                end

                vin_error(slew_mask) = input_direction * max(abs(vin_jump) - input_reduction_rate * t(slew_mask), slew_boundary);

                if t_slew < t_phi2
                    tail_time = t(~slew_mask) - t_slew;
                    [vout(~slew_mask), tail_profile] = obj.local_predict_phi2_small_signal_waveform(v_after_slew, vtarget, tail_time, tau_small_signal);
                    vin_error(~slew_mask) = input_direction * slew_boundary * (1 - tail_profile);
                    waveform_mode = "slew_then_small_signal";
                else
                    waveform_mode = "slew_limited";
                end
            else
                vin_error = vin_jump * (1 - settling_profile);
            end

            waveform = struct( ...
                'mode', waveform_mode, ...
                'simulation_mode', obj.simulation_mode, ...
                'phase', "phi2", ...
                't', t, ...
                'vout', vout, ...
                'vin_error', vin_error, ...
                'duration', t_phi2, ...
                'vstart', vstart, ...
                'vtarget', vtarget, ...
                'vopen', obj.predict_phi2_open_circuit_output(vin_sampled, code, vout_prev), ...
                'vreconnect', vstart, ...
                'tau_small_signal', tau_small_signal, ...
                'include_slew_effects', obj.include_slew_effects, ...
                'slew_active', slew_active, ...
                'slew_boundary', slew_boundary, ...
                'slew_rate', slew_rate, ...
                'beta_slew', beta_slew, ...
                'vin_jump', vin_jump, ...
                't_slew', t_slew, ...
                'v_after_slew', v_after_slew);
        end

        function response = local_default_loopgain_response(obj)
            loop_tf = obj.get_phi2_loopgain_tf();
            try
                poles = pole(loop_tf);
            catch
                poles = [];
            end

            poles = poles(isfinite(poles) & (abs(poles) > 0));
            if isempty(poles)
                freq_hz = logspace(1, 9, 200);
            else
                pole_freq_hz = abs(poles) / (2 * pi);
                pole_freq_hz = pole_freq_hz(isfinite(pole_freq_hz) & (pole_freq_hz > 0));
                if isempty(pole_freq_hz)
                    freq_hz = logspace(1, 9, 200);
                else
                    fmin = max(min(pole_freq_hz) / 100, 1);
                    fmax = max(pole_freq_hz) * 100;
                    if ~(isfinite(fmax) && (fmax > fmin))
                        fmax = fmin * 1e6;
                    end
                    freq_hz = logspace(log10(fmin), log10(fmax), 400);
                end
            end

            response = obj.local_build_loopgain_response(freq_hz);
        end

        function response = local_build_loopgain_response(obj, freq_hz)
            loop_tf = obj.get_phi2_loopgain_tf();
            omega = 2 * pi * reshape(freq_hz, 1, []);
            loop_resp = squeeze(freqresp(loop_tf, omega));
            loop_resp = reshape(loop_resp, 1, []);

            mag = abs(loop_resp);
            mag_db = 20 * log10(max(mag, realmin));
            phase_deg = unwrap(angle(loop_resp)) * 180 / pi;

            response = struct( ...
                'freq_hz', reshape(freq_hz, 1, []), ...
                'omega_rad_s', omega, ...
                'loop_response', loop_resp, ...
                'magnitude', mag, ...
                'magnitude_db', mag_db, ...
                'phase_deg', phase_deg);
        end

        function freq_hz = local_scalar_from_margin_frequency(~, omega)
            omega = omega(:);
            omega = omega(isfinite(omega) & (omega > 0));
            if isempty(omega)
                freq_hz = NaN;
            else
                freq_hz = omega(1) / (2 * pi);
            end
        end

        function value = local_scalar_from_margin_value(~, raw_value)
            raw_value = raw_value(:);
            raw_value = raw_value(isfinite(raw_value) | isinf(raw_value));
            if isempty(raw_value)
                value = NaN;
            else
                value = raw_value(1);
            end
        end

        function [vout, settling_profile] = local_predict_phi2_small_signal_waveform(obj, vstart, vtarget, t, tau_small_signal)
            if matches(obj.settling_method, "tf")
                settling_profile = obj.local_predict_tf_settling_profile(t);
                vout = vstart + settling_profile .* (vtarget - vstart);
            else
                vout = obj.local_predict_small_signal_waveform(vstart, vtarget, t, tau_small_signal);
                settling_profile = zeros(size(t));
                delta = vtarget - vstart;
                if delta == 0
                    settling_profile(:) = 1;
                else
                    settling_profile = (vout - vstart) ./ delta;
                end
            end

            settling_profile = min(max(real(settling_profile), 0), 1);
            if ~isempty(vout)
                vout(1) = vstart;
                settling_profile(1) = 0;
            end
        end

        function vout = local_predict_small_signal_waveform(~, vstart, vtarget, t, tau_small_signal)
            if isempty(t)
                vout = zeros(size(t));
                return
            end

            if ~isfinite(tau_small_signal) || (tau_small_signal <= 0)
                vout = vtarget * ones(size(t));
                if ~isempty(vout)
                    vout(1) = vstart;
                end
                return
            end

            vout = vtarget + (vstart - vtarget) * exp(-t / tau_small_signal);
        end

        function settling_profile = local_predict_tf_settling_profile(obj, t)
            if isempty(t)
                settling_profile = zeros(size(t));
                return
            end

            cl_tf = obj.get_phi2_closedloop_tf();
            dc_cl = dcgain(cl_tf);

            if ~isfinite(dc_cl) || (abs(dc_cl) < 1e-18)
                settling_profile = ones(size(t));
                settling_profile(1) = 0;
                return
            end

            normalized_tf = minreal(cl_tf / dc_cl, 1e-9);
            try
                y_step = step(normalized_tf, t(:));
                settling_profile = reshape(real(y_step), size(t));
            catch
                tau_small_signal = obj.local_waveform_small_signal_tau(max(t));
                settling_profile = 1 - exp(-obj.local_safe_time_division(t, tau_small_signal));
            end
        end

        function value = local_safe_time_division(~, t, tau_small_signal)
            if ~isfinite(tau_small_signal) || (tau_small_signal <= 0)
                value = zeros(size(t));
            else
                value = t / tau_small_signal;
            end
        end

        function tau_small_signal = local_waveform_small_signal_tau(obj, t_phi2)
            fraction = obj.local_estimate_settling_fraction_for_time(t_phi2);

            if fraction <= 0
                tau_small_signal = Inf;
            elseif fraction >= 1
                tau_small_signal = obj.estimate_phi2_settling_tau();
                if ~isfinite(tau_small_signal) || (tau_small_signal <= 0)
                    tau_small_signal = 0;
                end
            else
                tau_small_signal = -t_phi2 / log(1 - fraction);
            end
        end

        function vphi2 = local_predict_phi2_output_with_slew(obj, vin_sampled, code, vout_prev)
            vstart = obj.predict_phi2_reconnect_output(vin_sampled, code, vout_prev);
            vtarget = obj.predict_phi2_target_output(vin_sampled, code, vout_prev);
            t_phi2 = obj.amplify_phase.get_track_time();

            [vin_jump, beta_slew] = obj.local_predict_initial_input_jump(vin_sampled, code);
            [slew_boundary, slew_rate] = obj.local_get_slew_boundary_and_rate();

            if ~(isfinite(vin_jump) && isfinite(beta_slew) && isfinite(slew_boundary) && isfinite(slew_rate))
                fraction = obj.local_estimate_settling_fraction_for_time(t_phi2);
                vphi2 = vstart + fraction * (vtarget - vstart);
                return
            end

            if (slew_rate <= 0) || (beta_slew <= 0) || (abs(vin_jump) <= slew_boundary)
                fraction = obj.local_estimate_settling_fraction_for_time(t_phi2);
                vphi2 = vstart + fraction * (vtarget - vstart);
                return
            end

            output_direction = sign(vtarget - vstart);
            if output_direction == 0
                vphi2 = vstart;
                return
            end

            input_excess = abs(vin_jump) - slew_boundary;
            input_reduction_rate = beta_slew * slew_rate;
            if input_reduction_rate <= 0
                fraction = obj.local_estimate_settling_fraction_for_time(t_phi2);
                vphi2 = vstart + fraction * (vtarget - vstart);
                return
            end

            t_slew = min(t_phi2, input_excess / input_reduction_rate);
            v_after_slew = vstart + output_direction * slew_rate * t_slew;
            if output_direction > 0
                v_after_slew = min(v_after_slew, vtarget);
            else
                v_after_slew = max(v_after_slew, vtarget);
            end

            if (t_slew >= t_phi2) || (v_after_slew == vtarget)
                vphi2 = v_after_slew;
                return
            end

            fraction_rem = obj.local_estimate_settling_fraction_for_time(t_phi2 - t_slew);
            vphi2 = v_after_slew + fraction_rem * (vtarget - v_after_slew);
        end

        function [vin_jump, beta_slew] = local_predict_initial_input_jump(obj, vin_sampled, code)
            SCMdacClass.validate_finite_scalar(vin_sampled, "vin_sampled");
            top_plate_voltages = obj.decode_top_plate_voltages(code);
            q_sample = obj.total_sample_cap * (vin_sampled - obj.vcm);
            q_dac = sum(obj.sample_caps .* (top_plate_voltages - obj.vcm));
            q_residue = q_sample - q_dac;
            c_input = obj.total_sample_cap + obj.Cpar_in;
            c_load = obj.get_effective_output_load_cap();

            if c_load > 0
                c_bridge = obj.Cf * c_load / (obj.Cf + c_load);
            else
                c_bridge = 0;
            end

            c_total = c_input + c_bridge;
            if c_total <= 0
                vin_jump = 0;
            else
                vin_jump = q_residue / c_total;
            end

            beta_slew = obj.local_slew_feedback_factor();
        end

        function beta_slew = local_slew_feedback_factor(obj)
            c_input = obj.total_sample_cap + obj.Cpar_in;
            beta_slew = obj.Cf / (c_input + obj.Cf);
        end

        function [slew_boundary, slew_rate] = local_get_slew_boundary_and_rate(obj)
            ota_chart_local = obj.ota_chart;
            slew_boundary = obj.local_pick_first_numeric_field(ota_chart_local, ["slew_boundary", "vin_slew_boundary"]);
            if ~isfinite(slew_boundary)
                gm_in = obj.local_pick_first_numeric_field(ota_chart_local, ["gm", "gm1", "Gm", "gm_in"]);
                id_in = obj.local_pick_first_numeric_field(ota_chart_local, ["ID", "ID1", "Iin"]);
                if isfinite(gm_in) && (gm_in > 0) && isfinite(id_in) && (id_in > 0)
                    slew_boundary = 2 * id_in / gm_in;
                end
            end

            slew_rate = obj.local_pick_first_numeric_field(ota_chart_local, ["slew_rate", "SR"]);
            if ~isfinite(slew_rate)
                iout = obj.local_pick_first_numeric_field(ota_chart_local, ["Iout", "ID", "ID1"]);
                c_load = obj.get_effective_output_load_cap();
                if isfinite(iout) && (iout > 0) && (c_load > 0)
                    slew_rate = iout / c_load;
                end
            end
        end

        function value = local_pick_first_numeric_field(~, data, field_names)
            value = NaN;
            if ~isstruct(data)
                return
            end

            for idx = 1:numel(field_names)
                field_name = char(field_names(idx));
                if isfield(data, field_name)
                    candidate = data.(field_name);
                    if isnumeric(candidate) && isscalar(candidate) && isfinite(candidate)
                        value = candidate;
                        return
                    end
                end
            end
        end

        function [ota_description, ota_chart, ota_tf, ota_dc_gain] = local_describe_ota(obj, ota_spec)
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
                ota_tf = obj.local_resolve_ota_tf(ota_spec);
                ota_dc_gain = ota_spec.get_dc_gain();
                if ~isequal(ota_tf, ota_spec.get_tf())
                    ota_dc_gain = dcgain(ota_tf);
                    ota_chart.effective_output_load_cap = obj.get_effective_output_load_cap();
                end
                return
            end

            if isa(ota_spec, "IdealGmClass")
                ota_description = "IdealGmClass";
                ota_chart = ota_spec.chart;
                ota_tf = obj.local_build_ideal_gm_ota_tf(ota_spec);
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

        function ota_tf = local_resolve_ota_tf(obj, ota_spec)
            ota_tf = ota_spec.get_tf();

            if isprop(ota_spec, "source_blocks") && ~isempty(ota_spec.source_blocks)
                source_block = ota_spec.source_blocks{1};
                if isa(source_block, "IdealGmClass")
                    ota_tf = obj.local_build_ideal_gm_ota_tf(source_block);
                end
            end
        end

        function ota_tf = local_build_ideal_gm_ota_tf(obj, gm_obj)
            effective_cl = obj.get_effective_output_load_cap();
            bw_hz = Inf;
            if isfinite(gm_obj.Rout_ideal) && (gm_obj.Rout_ideal > 0) && (effective_cl > 0)
                bw_hz = 1 / (2 * pi * gm_obj.Rout_ideal * effective_cl);
            end

            if isfinite(bw_hz)
                s_bw = bw_hz * 2 * pi;
                gm_tf = tf(gm_obj.Gm, [(1 / s_bw) 1]);
            else
                gm_tf = tf(gm_obj.Gm);
            end

            ota_tf = minreal(series(gm_tf, tf(gm_obj.Rout_ideal)), 1e-9);
        end
    end

    methods (Static)
        function bit_caps = binary_weighted_caps(nbits, unit_cap)
            SCMdacClass.validate_positive_integer(nbits, "nbits");
            SCMdacClass.validate_positive_scalar(unit_cap, "unit_cap");
            bit_caps = unit_cap * [2.^((nbits - 1):-1:0), 1];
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
            if ~(matches(simulation_mode, "event") || matches(simulation_mode, "waveform"))
                error("SCMdacClass:invalidMode", ...
                    "simulation_mode must be either ""event"" or ""waveform"".");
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

function scalar_gain = local_scalarize_tf_gain(loop_gain)
scalar_gain = NaN;
if isempty(loop_gain)
    return
end

flat_gain = loop_gain(:);
finite_idx = find(isfinite(flat_gain), 1, 'first');
if isempty(finite_idx)
    return
end

scalar_gain = real(flat_gain(finite_idx));
end

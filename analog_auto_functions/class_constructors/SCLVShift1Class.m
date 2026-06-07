classdef SCLVShift1Class < SoftCellClass
    % Behavioral switched-capacitor level shifter with load-cap sharing.
    %
    % Cfly stores the requested level-shift voltage during phi1_fly. CL
    % samples its own voltage during phi1_cl. During phi2, the two stored
    % capacitor voltages merge and create the final level-shift voltage
    % through charge sharing.

    properties
        Cfly {mustBeNumeric} = 1e-12
        CL {mustBeNumeric} = 1e-12
        initial_fly_delta {mustBeNumeric} = 0
        initial_cl_delta {mustBeNumeric} = 0
        simulation_mode string = "event"
    end

    properties (Hidden = true)
        phi1_fly = []
        phi1_cl = []
        phi2 = []
        chart = struct()
    end

    methods
        function obj = SCLVShift1Class(unique_name, Cfly, CL, phi1_fly, phi1_cl, phi2, path, initial_fly_delta, initial_cl_delta, simulation_mode)
            if nargin < 7 || isempty(path)
                path = "";
            end
            if nargin < 8 || isempty(initial_fly_delta)
                initial_fly_delta = 0;
            end
            if nargin < 9 || isempty(initial_cl_delta)
                initial_cl_delta = 0;
            end
            if nargin < 10 || isempty(simulation_mode)
                simulation_mode = "event";
            end

            SCLVShift1Class.validate_positive_scalar(Cfly, "Cfly");
            SCLVShift1Class.validate_nonnegative_scalar(CL, "CL");
            SCLVShift1Class.validate_clock_phase(phi1_fly, "phi1_fly");
            SCLVShift1Class.validate_clock_phase(phi1_cl, "phi1_cl");
            SCLVShift1Class.validate_clock_phase(phi2, "phi2");
            SCLVShift1Class.validate_no_phase_overlap(phi1_fly, phi2, "phi1_fly", "phi2");
            SCLVShift1Class.validate_finite_scalar(initial_fly_delta, "initial_fly_delta");
            SCLVShift1Class.validate_finite_scalar(initial_cl_delta, "initial_cl_delta");
            simulation_mode = SCLVShift1Class.validate_simulation_mode(simulation_mode);

            obj@SoftCellClass(unique_name, tf(1), path);

            obj.Cfly = Cfly;
            obj.CL = CL;
            obj.phi1_fly = phi1_fly;
            obj.phi1_cl = phi1_cl;
            obj.phi2 = phi2;
            obj.initial_fly_delta = initial_fly_delta;
            obj.initial_cl_delta = initial_cl_delta;
            obj.simulation_mode = simulation_mode;
            obj.is_netlistable = false;
            obj.real_sizing = false;

            if strlength(path) > 0
                local_ensure_soft_cell_library_loaded();
                block_name = path + "/" + unique_name;
                add_block('analog_soft_cells/LV Shift 1', block_name);
                set_param(block_name, 'LinkStatus', 'none');
            end

            obj.chart = struct( ...
                'topology', "switched-capacitor level shifter with load sharing", ...
                'model_type', "behavioral only", ...
                'simulation_mode', simulation_mode, ...
                'Cfly', Cfly, ...
                'CL', CL, ...
                'initial_fly_delta', initial_fly_delta, ...
                'initial_cl_delta', initial_cl_delta, ...
                'phi1_fly', phi1_fly.export_timing(), ...
                'phi1_cl', phi1_cl.export_timing(), ...
                'phi2', phi2.export_timing());

            obj.local_update_block();
        end

        function set_Cfly(obj, Cfly)
            SCLVShift1Class.validate_positive_scalar(Cfly, "Cfly");
            obj.Cfly = Cfly;
            obj.chart.Cfly = Cfly;
            obj.local_update_block();
        end

        function set_CL(obj, CL)
            SCLVShift1Class.validate_nonnegative_scalar(CL, "CL");
            obj.CL = CL;
            obj.chart.CL = CL;
            obj.local_update_block();
        end

        function set_initial_fly_delta(obj, initial_fly_delta)
            SCLVShift1Class.validate_finite_scalar(initial_fly_delta, "initial_fly_delta");
            obj.initial_fly_delta = initial_fly_delta;
            obj.chart.initial_fly_delta = initial_fly_delta;
            obj.local_update_block();
        end

        function set_initial_cl_delta(obj, initial_cl_delta)
            SCLVShift1Class.validate_finite_scalar(initial_cl_delta, "initial_cl_delta");
            obj.initial_cl_delta = initial_cl_delta;
            obj.chart.initial_cl_delta = initial_cl_delta;
            obj.local_update_block();
        end

        function fly_delta = predict_phi1_fly_delta(~, VA, VB_set, VA_set)
            if nargin < 4 || isempty(VA_set)
                VA_set = VA;
            end

            fly_delta = VB_set - VA_set;
        end

        function cl_delta = predict_phi1_cl_delta(~, Vcla, Vclb)
            cl_delta = Vclb - Vcla;
        end

        function cl_delta = predict_phi2_cl_delta(obj, Vcla, Vclb)
            cl_delta = obj.predict_phi1_cl_delta(Vcla, Vclb);
        end

        function shared_delta = predict_phi2_shared_delta(obj, fly_delta, cl_delta)
            total_cap = obj.Cfly + obj.CL;
            shared_delta = (obj.Cfly * fly_delta + obj.CL * cl_delta) / total_cap;
        end

        function [VB, shared_delta] = predict_phi2_output(obj, VA, fly_delta, cl_delta)
            shared_delta = obj.predict_phi2_shared_delta(fly_delta, cl_delta);
            VB = VA + shared_delta;
        end

        function [VB, fly_delta, cl_delta, shared_delta] = predict_cycle(obj, VA_phi1_fly, VB_set, VA_phi2, Vcla, Vclb, VA_set)
            if nargin < 7
                VA_set = [];
            end

            fly_delta = obj.predict_phi1_fly_delta(VA_phi1_fly, VB_set, VA_set);
            cl_delta = obj.predict_phi1_cl_delta(Vcla, Vclb);
            [VB, shared_delta] = obj.predict_phi2_output(VA_phi2, fly_delta, cl_delta);
        end

        function timing = export_clock_timing(obj)
            timing = struct( ...
                'phi1_fly', obj.phi1_fly.export_timing(), ...
                'phi1_cl', obj.phi1_cl.export_timing(), ...
                'phi2', obj.phi2.export_timing());
        end
    end

    methods (Access = private)
        function local_update_block(obj)
            if strlength(obj.path) == 0
                return
            end

            block_name = obj.get_block_path();
            set_param(block_name + "/Cfly", 'Value', num2str(obj.Cfly));
            set_param(block_name + "/CL", 'Value', num2str(obj.CL));
            set_param(block_name + "/InitialFlyDelta", 'Value', num2str(obj.initial_fly_delta));
            set_param(block_name + "/InitialCLDelta", 'Value', num2str(obj.initial_cl_delta));
        end
    end

    methods (Static, Access = private)
        function validate_clock_phase(clock_phase, value_name)
            if ~isa(clock_phase, "ClockPhaseClass")
                error("SCLVShift1Class:invalidClockPhase", ...
                    "%s must be a ClockPhaseClass object.", value_name);
            end
        end

        function validate_no_phase_overlap(phase_a, phase_b, phase_a_name, phase_b_name)
            if abs(phase_a.get_period() - phase_b.get_period()) > eps(max(phase_a.get_period(), phase_b.get_period()))
                error("SCLVShift1Class:phasePeriodMismatch", ...
                    "%s and %s must use the same period.", phase_a_name, phase_b_name);
            end

            Ts = phase_a.get_period();
            windows_a = SCLVShift1Class.expand_phase_window(phase_a, Ts);
            windows_b = SCLVShift1Class.expand_phase_window(phase_b, Ts);

            for idx = 1:size(windows_a, 1)
                for jdx = 1:size(windows_b, 1)
                    overlap = min(windows_a(idx, 2), windows_b(jdx, 2)) - ...
                        max(windows_a(idx, 1), windows_b(jdx, 1));
                    if overlap > (1e-12 * Ts)
                        error("SCLVShift1Class:invalidPhaseOverlap", ...
                            "%s must not overlap %s.", phase_a_name, phase_b_name);
                    end
                end
            end
        end

        function windows = expand_phase_window(clock_phase, Ts)
            [t_start, t_stop] = clock_phase.get_track_window();
            t_start = mod(t_start, Ts);
            t_stop = t_start + clock_phase.get_track_time();

            if t_stop <= Ts
                windows = [t_start, t_stop];
            else
                windows = [t_start, Ts; 0, t_stop - Ts];
            end
        end

        function simulation_mode = validate_simulation_mode(simulation_mode)
            simulation_mode = lower(string(simulation_mode));
            if ~matches(simulation_mode, "event")
                error("SCLVShift1Class:invalidMode", ...
                    "SCLVShift1Class currently supports only ""event"" mode.");
            end
        end

        function validate_positive_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value <= 0)
                error("SCLVShift1Class:invalidValue", ...
                    "%s must be a finite positive scalar.", value_name);
            end
        end

        function validate_nonnegative_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value) || (value < 0)
                error("SCLVShift1Class:invalidValue", ...
                    "%s must be a finite nonnegative scalar.", value_name);
            end
        end

        function validate_finite_scalar(value, value_name)
            if ~isscalar(value) || ~isfinite(value)
                error("SCLVShift1Class:invalidValue", ...
                    "%s must be a finite scalar.", value_name);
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

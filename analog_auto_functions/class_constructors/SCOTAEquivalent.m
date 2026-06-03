classdef SCOTAEquivalent < handle
    % Behavioral OTA abstraction for switched-capacitor phi2 analysis.
    %
    % This object carries the OTA transfer function and scalar summaries
    % that SC shells need for charge-conservation endpoints, loop-gain
    % estimates, and settling analysis.

    properties
        name string = "sc_ota_eq"
        tf_ota
        dc_gain {mustBeNumeric} = Inf
        vocm {mustBeNumeric} = 0
        description string = "ota equivalent"
        source_blocks = {}
        chart = struct()
    end

    methods
        function obj = SCOTAEquivalent(name, tf_ota, vocm, description, source_blocks)
            if nargin < 1 || isempty(name)
                name = "sc_ota_eq";
            end
            if nargin < 2 || isempty(tf_ota)
                tf_ota = tf(1);
            end
            if nargin < 3 || isempty(vocm)
                vocm = 0;
            end
            if nargin < 4 || isempty(description)
                description = "ota equivalent";
            end
            if nargin < 5 || isempty(source_blocks)
                source_blocks = {};
            end

            obj.name = string(name);
            obj.tf_ota = minreal(tf_ota, 1e-9);
            obj.vocm = vocm;
            obj.description = string(description);
            obj.source_blocks = source_blocks;
            obj.dc_gain = dcgain(obj.tf_ota);
            obj.chart = struct( ...
                'topology', "sc ota equivalent", ...
                'description', obj.description, ...
                'dc_gain', obj.dc_gain);
        end

        function A = get_tf(obj)
            A = obj.tf_ota;
        end

        function A0 = get_dc_gain(obj)
            A0 = obj.dc_gain;
        end

        function p = get_poles(obj)
            p = pole(obj.tf_ota);
        end

        function z = get_zeros(obj)
            z = zero(obj.tf_ota);
        end
    end

    methods (Static)
        function obj = from_ideal_gm(gm_obj, vocm)
            if nargin < 2 || isempty(vocm)
                vocm = 0;
            end
            if ~isa(gm_obj, "IdealGmClass")
                error("SCOTAEquivalent:invalidSource", ...
                    "from_ideal_gm expects an IdealGmClass object.");
            end

            tf_ota = minreal(series(gm_obj.tf, tf(gm_obj.Rout_ideal)), 1e-9);
            obj = SCOTAEquivalent( ...
                gm_obj.unique_name + "_eq", ...
                tf_ota, ...
                vocm, ...
                "IdealGmClass equivalent", ...
                {gm_obj});
            obj.chart = gm_obj.chart;
            obj.chart.sc_ota_equivalent = true;
            obj.chart.dc_gain = obj.dc_gain;
        end

        function obj = from_tf(name, tf_ota, vocm, description, source_blocks, chart)
            if nargin < 1 || isempty(name)
                name = "sc_ota_eq";
            end
            if nargin < 2 || isempty(tf_ota)
                tf_ota = tf(1);
            end
            if nargin < 3 || isempty(vocm)
                vocm = 0;
            end
            if nargin < 4 || isempty(description)
                description = "transfer-function OTA equivalent";
            end
            if nargin < 5 || isempty(source_blocks)
                source_blocks = {};
            end
            if nargin < 6 || isempty(chart)
                chart = struct();
            end

            obj = SCOTAEquivalent(name, tf_ota, vocm, description, source_blocks);

            if ~isstruct(chart)
                error("SCOTAEquivalent:invalidChart", ...
                    "from_tf expects chart to be a struct when provided.");
            end

            chart.sc_ota_equivalent = true;
            chart.dc_gain = obj.dc_gain;
            if ~isfield(chart, 'topology')
                chart.topology = "sc ota equivalent";
            end
            if ~isfield(chart, 'description')
                chart.description = obj.description;
            end

            obj.chart = chart;
        end

        function obj = from_script(script_path, varargin)
            opts = SCOTAEquivalent.local_parse_script_options(script_path, varargin{:});
            capture = SCOTAEquivalent.local_capture_script_workspace(opts);
            [tf_ota, selection_info] = SCOTAEquivalent.local_select_tf_from_capture(capture.variables, opts);

            description = opts.description;
            if strlength(description) == 0
                description = selection_info.description;
            end

            source_blocks = opts.source_blocks;
            if isempty(source_blocks)
                source_blocks = SCOTAEquivalent.local_select_source_blocks(capture.variables, opts);
            end

            chart = opts.chart;
            chart.script_source = opts.script_path;
            chart.script_execution_mode = opts.execution_mode;
            chart.script_selection_reference = selection_info.reference;
            chart.script_stop_marker = capture.stop_marker;
            chart.script_captured_variable_count = numel(fieldnames(capture.variables));
            if ~isempty(selection_info.context)
                chart.script_selection_context = selection_info.context;
            end

            if strlength(opts.name) == 0
                [~, script_name] = fileparts(opts.script_path);
                opts.name = string(script_name) + "_eq";
            end

            obj = SCOTAEquivalent.from_tf( ...
                opts.name, ...
                tf_ota, ...
                opts.vocm, ...
                description, ...
                source_blocks, ...
                chart);
        end
    end

    methods (Static, Access = private)
        function opts = local_parse_script_options(script_path, varargin)
            parser = inputParser();
            parser.FunctionName = 'SCOTAEquivalent.from_script';

            addRequired(parser, 'script_path', @(x) ischar(x) || isstring(x));
            addParameter(parser, 'Name', "", @(x) ischar(x) || isstring(x));
            addParameter(parser, 'Vocm', 0, @(x) isnumeric(x) && isscalar(x));
            addParameter(parser, 'Description', "", @(x) ischar(x) || isstring(x));
            addParameter(parser, 'Chart', struct(), @isstruct);
            addParameter(parser, 'SourceBlocks', {}, @iscell);
            addParameter(parser, 'ExecutionMode', "full_script", @(x) any(strcmpi(string(x), ["full_script", "prefix_until_marker"])));
            addParameter(parser, 'StopAtMarkers', strings(1, 0), @(x) ischar(x) || isstring(x) || iscellstr(x));
            addParameter(parser, 'TfVariable', "", @(x) ischar(x) || isstring(x));
            addParameter(parser, 'ResultVariable', "", @(x) ischar(x) || isstring(x));
            addParameter(parser, 'ResultIndex', [], @(x) isempty(x) || (isnumeric(x) && isscalar(x) && (x >= 1)));
            addParameter(parser, 'ResultField', "", @(x) ischar(x) || isstring(x));
            addParameter(parser, 'SourceBlockVariableNames', strings(1, 0), @(x) ischar(x) || isstring(x) || iscellstr(x));

            parse(parser, script_path, varargin{:});

            opts = struct();
            opts.script_path = string(parser.Results.script_path);
            opts.name = string(parser.Results.Name);
            opts.vocm = parser.Results.Vocm;
            opts.description = string(parser.Results.Description);
            opts.chart = parser.Results.Chart;
            opts.source_blocks = parser.Results.SourceBlocks;
            opts.execution_mode = lower(string(parser.Results.ExecutionMode));
            opts.stop_at_markers = string(parser.Results.StopAtMarkers);
            opts.tf_variable = string(parser.Results.TfVariable);
            opts.result_variable = string(parser.Results.ResultVariable);
            opts.result_index = parser.Results.ResultIndex;
            opts.result_field = string(parser.Results.ResultField);
            opts.source_block_variable_names = string(parser.Results.SourceBlockVariableNames);

            if ~isfile(opts.script_path)
                error("SCOTAEquivalent:missingScript", ...
                    "The script path '%s' does not exist.", opts.script_path);
            end

            if isempty(opts.stop_at_markers)
                opts.stop_at_markers = strings(1, 0);
            end
            if isempty(opts.source_block_variable_names)
                opts.source_block_variable_names = strings(1, 0);
            end
        end

        function capture = local_capture_script_workspace(opts)
            switch opts.execution_mode
                case "full_script"
                    [vars, stop_marker] = SCOTAEquivalent.local_run_full_script_capture(opts.script_path);
                case "prefix_until_marker"
                    [vars, stop_marker] = SCOTAEquivalent.local_run_prefix_script_capture(opts.script_path, opts.stop_at_markers);
                otherwise
                    error("SCOTAEquivalent:invalidExecutionMode", ...
                        "Unsupported execution mode '%s'.", opts.execution_mode);
            end

            capture = struct();
            capture.variables = vars;
            capture.stop_marker = stop_marker;
        end

        function [vars, stop_marker] = local_run_full_script_capture(script_path)
            stop_marker = "";
            evalin('base', sprintf("run('%s');", strrep(char(script_path), '''', '''''')));
            vars = SCOTAEquivalent.local_capture_base_workspace();
        end

        function [vars, stop_marker] = local_run_prefix_script_capture(script_path, stop_at_markers)
            vars = struct();
            stop_marker = "";
            script_text = fileread(script_path);
            if ~isempty(regexp(script_text, '^\s*function\s+', 'once', 'lineanchors'))
                error("SCOTAEquivalent:prefixModeLocalFunctions", ...
                    ['prefix_until_marker does not support scripts with local function definitions. ' ...
                     'Use full_script mode or point to a simpler build script.']);
            end

            [script_prefix, stop_marker] = SCOTAEquivalent.local_select_script_prefix(script_text, stop_at_markers);
            if strlength(strtrim(string(script_prefix))) == 0
                error("SCOTAEquivalent:emptyScriptPrefix", ...
                    "No executable build prefix was found in '%s'.", script_path);
            end

            script_prefix = SCOTAEquivalent.local_prepare_script_prefix_for_eval(script_prefix);
            capture_mat_path = SCOTAEquivalent.local_make_temp_capture_mat_path(script_path);
            script_prefix = sprintf('%s\n%s', char(script_prefix), ...
                SCOTAEquivalent.local_build_capture_footer(capture_mat_path));
            temp_script_path = SCOTAEquivalent.local_write_temp_prefix_script(script_path, script_prefix);
            cleanup_obj = onCleanup(@() SCOTAEquivalent.local_cleanup_temp_capture_artifacts(temp_script_path, capture_mat_path)); %#ok<NASGU>
            evalin('base', sprintf("run('%s');", strrep(temp_script_path, '''', '''''')));
            capture_data = load(capture_mat_path, 'scota_capture__');
            vars = capture_data.scota_capture__;
        end

        function [script_prefix, stop_marker] = local_select_script_prefix(script_text, stop_at_markers)
            default_markers = [ ...
                "%% NETLIST GENERATION", ...
                "%% RUN", ...
                "%% RUN SIMULATION", ...
                "%% RUN REMOTE", ...
                "%% VIEW SIMULATION RESULTS", ...
                "% // BREAKPOINT"];

            if isempty(stop_at_markers)
                markers = default_markers;
            else
                markers = stop_at_markers;
            end

            stop_idx = inf;
            stop_marker = "";
            for idx = 1:numel(markers)
                marker = char(markers(idx));
                found_idx = strfind(script_text, marker); %#ok<STRCLFH>
                if ~isempty(found_idx) && (found_idx(1) < stop_idx)
                    stop_idx = found_idx(1);
                    stop_marker = string(marker);
                end
            end

            if isfinite(stop_idx)
                script_prefix = script_text(1:(stop_idx - 1));
            else
                script_prefix = script_text;
            end
        end

        function script_prefix = local_prepare_script_prefix_for_eval(script_prefix)
            script_prefix = regexprep(script_prefix, '^\s*clear([^\n\r]*)$', '', 'lineanchors');
            script_prefix = regexprep(script_prefix, '^\s*clearvars([^\n\r]*)$', '', 'lineanchors');
        end

        function footer = local_build_capture_footer(capture_mat_path)
            capture_mat_path = strrep(char(capture_mat_path), '''', '''''');
            footer = sprintf([ ...
                'scota_var_info__ = whos;\n' ...
                'scota_capture__ = struct();\n' ...
                'for scota_idx__ = 1:numel(scota_var_info__)\n' ...
                '    scota_name__ = scota_var_info__(scota_idx__).name;\n' ...
                '    if strcmp(scota_name__, ''scota_var_info__'') || strcmp(scota_name__, ''scota_capture__'') || strcmp(scota_name__, ''scota_idx__'') || strcmp(scota_name__, ''scota_name__'')\n' ...
                '        continue;\n' ...
                '    end\n' ...
                '    scota_capture__.(scota_name__) = eval(scota_name__);\n' ...
                'end\n' ...
                'save(''%%s'', ''scota_capture__'');\n' ...
                'clear scota_var_info__ scota_idx__ scota_name__ scota_capture__;\n']);
            footer = sprintf(footer, capture_mat_path);
        end

        function temp_script_path = local_write_temp_prefix_script(script_path, script_prefix)
            script_path = char(script_path);
            [script_dir, script_name] = fileparts(script_path);
            [~, temp_stub] = fileparts(tempname(script_dir));
            temp_script_name = sprintf('%s_scotaextract_tmp_%s.m', script_name, temp_stub);
            temp_script_path = fullfile(script_dir, temp_script_name);

            fid = fopen(temp_script_path, 'w');
            if fid < 0
                error("SCOTAEquivalent:tempScriptCreateFailed", ...
                    "Could not create temporary script '%s'.", temp_script_path);
            end

            cleanup_obj = onCleanup(@() fclose(fid)); %#ok<NASGU>
            fprintf(fid, '%s', char(script_prefix));
        end

        function capture_mat_path = local_make_temp_capture_mat_path(script_path)
            script_path = char(script_path);
            [script_dir, script_name] = fileparts(script_path);
            [~, temp_stub] = fileparts(tempname(script_dir));
            capture_mat_path = fullfile(script_dir, sprintf('%s_scotaextract_capture_%s.mat', script_name, temp_stub));
        end

        function vars = local_capture_base_workspace()
            vars = struct();
            var_names = evalin('base', 'who');
            for idx = 1:numel(var_names)
                var_name = var_names{idx};
                vars.(var_name) = evalin('base', var_name);
            end
        end

        function local_cleanup_temp_capture_artifacts(temp_script_path, capture_mat_path)
            if isfile(temp_script_path)
                delete(temp_script_path);
            end
            if nargin > 1 && isfile(capture_mat_path)
                delete(capture_mat_path);
            end
        end

        function [tf_ota, selection_info] = local_select_tf_from_capture(vars, opts)
            selection_info = struct('reference', "", 'description', "", 'context', struct());

            if strlength(opts.tf_variable) > 0
                candidate = SCOTAEquivalent.local_resolve_workspace_reference(vars, opts.tf_variable);
                [tf_ota, context] = SCOTAEquivalent.local_extract_tf_from_candidate(candidate, opts.tf_variable);
                selection_info.reference = opts.tf_variable;
                selection_info.context = context;
            elseif strlength(opts.result_variable) > 0
                reference = opts.result_variable;
                if ~isempty(opts.result_index)
                    reference = reference + "(" + num2str(opts.result_index) + ")";
                end
                if strlength(opts.result_field) > 0
                    reference = reference + "." + opts.result_field;
                end
                candidate = SCOTAEquivalent.local_resolve_workspace_reference(vars, reference);
                [tf_ota, context] = SCOTAEquivalent.local_extract_tf_from_candidate(candidate, reference);
                selection_info.reference = reference;
                selection_info.context = context;
            else
                [tf_ota, reference, context] = SCOTAEquivalent.local_auto_select_tf(vars);
                selection_info.reference = reference;
                selection_info.context = context;
            end

            [~, script_name] = fileparts(opts.script_path);
            if isfield(selection_info.context, 'label') && strlength(string(selection_info.context.label)) > 0
                selection_info.description = string(selection_info.context.label) + " extracted from " + string(script_name);
            else
                selection_info.description = string(script_name) + " -> " + selection_info.reference;
            end
        end

        function [tf_ota, reference, context] = local_auto_select_tf(vars)
            preferred_refs = ["H_ota", "ota_tf", "H", "Hnew", "tf_ota"];
            context = struct();

            for idx = 1:numel(preferred_refs)
                ref = preferred_refs(idx);
                if isfield(vars, ref)
                    [tf_ota, context] = SCOTAEquivalent.local_extract_tf_from_candidate(vars.(ref), ref);
                    reference = ref;
                    return
                end
            end

            field_names = string(fieldnames(vars));
            for idx = 1:numel(field_names)
                ref = field_names(idx);
                candidate = vars.(ref);
                try
                    [tf_ota, context] = SCOTAEquivalent.local_extract_tf_from_candidate(candidate, ref);
                    reference = ref;
                    return
                catch
                end
            end

            error("SCOTAEquivalent:tfNotFound", ...
                "Could not find a transfer function candidate in the captured script workspace.");
        end

        function [tf_ota, context] = local_extract_tf_from_candidate(candidate, reference)
            context = struct();

            if SCOTAEquivalent.local_is_dynamic_system(candidate)
                tf_ota = minreal(candidate, 1e-9);
                return
            end

            if isstruct(candidate)
                if isfield(candidate, 'label')
                    context.label = string(candidate.label);
                end
                if isfield(candidate, 'model')
                    context.model = string(candidate.model);
                end

                if isfield(candidate, 'H')
                    [tf_ota, nested_context] = SCOTAEquivalent.local_extract_tf_from_candidate(candidate.H, reference + ".H");
                    context = SCOTAEquivalent.local_merge_structs(context, nested_context);
                    return
                end
                if isfield(candidate, 'tf_ota')
                    [tf_ota, nested_context] = SCOTAEquivalent.local_extract_tf_from_candidate(candidate.tf_ota, reference + ".tf_ota");
                    context = SCOTAEquivalent.local_merge_structs(context, nested_context);
                    return
                end
                if isfield(candidate, 'tf')
                    [tf_ota, nested_context] = SCOTAEquivalent.local_extract_tf_from_candidate(candidate.tf, reference + ".tf");
                    context = SCOTAEquivalent.local_merge_structs(context, nested_context);
                    return
                end
            end

            if isobject(candidate)
                if isa(candidate, "SCOTAEquivalent")
                    tf_ota = minreal(candidate.get_tf(), 1e-9);
                    return
                end
                if isprop(candidate, 'tf_ota')
                    tf_ota = minreal(candidate.tf_ota, 1e-9);
                    return
                end
                if isprop(candidate, 'tf')
                    tf_ota = minreal(candidate.tf, 1e-9);
                    return
                end
            end

            error("SCOTAEquivalent:invalidTfCandidate", ...
                "The reference '%s' did not resolve to a supported OTA transfer-function source.", reference);
        end

        function source_blocks = local_select_source_blocks(vars, opts)
            source_blocks = {};

            if ~isempty(opts.source_block_variable_names)
                for idx = 1:numel(opts.source_block_variable_names)
                    block_ref = opts.source_block_variable_names(idx);
                    candidate = SCOTAEquivalent.local_resolve_workspace_reference(vars, block_ref);
                    if isa(candidate, "SoftCellClass")
                        source_blocks{end + 1} = candidate; %#ok<AGROW>
                    elseif iscell(candidate)
                        for jdx = 1:numel(candidate)
                            if isa(candidate{jdx}, "SoftCellClass")
                                source_blocks{end + 1} = candidate{jdx}; %#ok<AGROW>
                            end
                        end
                    end
                end
                return
            end

            field_names = fieldnames(vars);
            for idx = 1:numel(field_names)
                candidate = vars.(field_names{idx});
                if isa(candidate, "SoftCellClass")
                    source_blocks{end + 1} = candidate; %#ok<AGROW>
                end
            end
        end

        function value = local_resolve_workspace_reference(vars, reference)
            reference = strtrim(char(reference));
            if isempty(reference)
                error("SCOTAEquivalent:emptyReference", ...
                    "The workspace reference cannot be empty.");
            end

            if isempty(regexp(reference, '^[A-Za-z]\w*(\([0-9,\s:]+\))?(\.[A-Za-z]\w*(\([0-9,\s:]+\))?)*$', 'once'))
                error("SCOTAEquivalent:invalidReference", ...
                    "Unsupported workspace reference '%s'.", reference);
            end

            ws = vars; %#ok<NASGU>
            value = eval("ws." + string(reference));
        end

        function tf_flag = local_is_dynamic_system(candidate)
            tf_flag = isa(candidate, 'tf') || isa(candidate, 'zpk') || isa(candidate, 'ss') || isa(candidate, 'frd');
        end

        function out = local_merge_structs(a, b)
            out = a;
            if ~isstruct(b)
                return
            end
            field_names = fieldnames(b);
            for idx = 1:numel(field_names)
                out.(field_names{idx}) = b.(field_names{idx});
            end
        end
    end
end

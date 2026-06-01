function loops = detect_feedback_loops(cell_array)
    %DETECT_FEEDBACK_LOOPS Find simple SumFBClass-centered closed loops.

    cells = local_normalize_cells(cell_array);
    loops = repmat(local_empty_loop(), 1, 0);

    for i = 1:length(cells)
        sum_cell = cells{i};
        if ~isa(sum_cell, "SumFBClass")
            continue
        end

        port_count = length(sum_cell.src_blocks);
        for return_port = 2:port_count
            [matched, loop] = local_match_sum_loop(sum_cell, return_port);
            if matched
                loops(end + 1) = loop; %#ok<AGROW>
            end
        end
    end
end

function cells = local_normalize_cells(cell_array)
    if isa(cell_array, "SoftCellClass")
        cells = {cell_array};
    elseif iscell(cell_array)
        cells = cell_array;
    else
        error('cell_array must be a SoftCellClass or cell array of SoftCellClass objects.');
    end
end

function [matched, loop] = local_match_sum_loop(sum_cell, return_port)
    matched = false;
    loop = local_empty_loop();

    if isempty(sum_cell.dst_blocks) || isempty(sum_cell.dst_blocks{1}.block)
        return
    end

    visited = strings(1, 0);
    [path_cells, closure_found, ambiguous] = local_follow_path(sum_cell, sum_cell, return_port, visited);
    if ~closure_found || ambiguous || isempty(path_cells)
        return
    end

    forward_tf = local_chain_tf(path_cells);
    feedback_tf = local_sum_input_tf(sum_cell, return_port);
    loop_tf = minreal(forward_tf * feedback_tf, 1e-9);

    loop_gain_dc = local_scalarize_loop_gain(dcgain(loop_tf));
    if isempty(loop_gain_dc) || ~isfinite(loop_gain_dc)
        loop_gain_dc = 0;
    end

    [loop_gain_loading, ref_freq_hz] = local_estimate_loading_loopgain(loop_tf, path_cells, sum_cell, loop_gain_dc);
    if isempty(loop_gain_loading) || ~isfinite(loop_gain_loading)
        return
    end

    loop.sum_cell = sum_cell;
    loop.return_port = return_port;
    loop.member_cells = path_cells;
    loop.forward_tf = forward_tf;
    loop.feedback_tf = feedback_tf;
    loop.loop_tf = loop_tf;
    loop.loopgain_dc = loop_gain_dc;
    loop.loopgain_loading = loop_gain_loading;
    loop.reference_frequency_hz = ref_freq_hz;
    loop.mixing_type = "shunt";
    matched = true;
end

function scalar_gain = local_scalarize_loop_gain(loop_gain)
    scalar_gain = [];
    if isempty(loop_gain)
        return
    end

    flat_gain = loop_gain(:);
    finite_idx = find(isfinite(flat_gain), 1, 'first');
    if isempty(finite_idx)
        return
    end

    scalar_gain = flat_gain(finite_idx);
end

function [path_cells, closure_found, ambiguous] = local_follow_path(sum_cell, current_cell, return_port, visited)
    path_cells = {};
    closure_found = false;
    ambiguous = false;

    if isempty(current_cell.dst_blocks) || isempty(current_cell.dst_blocks{1}.block)
        return
    end

    dest = current_cell.dst_blocks{1};
    candidate_paths = {};

    for i = 1:length(dest.block)
        next_cell = dest.block{i};
        next_port = dest.port(i);

        if isequal(next_cell, sum_cell) && next_port == return_port
            candidate_paths{end + 1} = {}; %#ok<AGROW>
            continue
        end

        if local_is_sink(next_cell) || any(visited == next_cell.unique_name)
            continue
        end

        [sub_path, sub_closure, sub_ambiguous] = local_follow_path( ...
            sum_cell, next_cell, return_port, [visited, next_cell.unique_name]);
        if sub_ambiguous
            ambiguous = true;
            return
        end
        if sub_closure
            candidate_paths{end + 1} = [{next_cell}, sub_path]; %#ok<AGROW>
        end
    end

    if isempty(candidate_paths)
        return
    end

    if length(candidate_paths) > 1
        ambiguous = true;
        return
    end

    path_cells = candidate_paths{1};
    closure_found = true;
end

function tf_chain = local_chain_tf(path_cells)
    tf_chain = tf(1);
    for i = 1:length(path_cells)
        tf_chain = minreal(tf_chain * path_cells{i}.tf, 1e-9);
    end
end

function path_tf = local_sum_input_tf(sum_cell, in_num)
    path_tf = minreal(sum_cell.tf(1, in_num), 1e-9);
end

function yes = local_is_sink(cell_obj)
    class_name = class(cell_obj);
    yes = isa(cell_obj, "SinkClass") || contains(class_name, "Sink");
end

function [loop_gain_loading, ref_freq_hz] = local_estimate_loading_loopgain(loop_tf, path_cells, sum_cell, loop_gain_dc)
    loop_gain_loading = loop_gain_dc;
    ref_freq_hz = 0;

    ref_cell = [];
    if ~isempty(path_cells)
        ref_cell = path_cells{end};
    else
        ref_cell = sum_cell;
    end

    try
        rout = ref_cell.Rout;
        cout = ref_cell.Cout;
    catch
        rout = Inf;
        cout = 0;
    end

    if ~(isfinite(rout) && rout > 0 && cout > 0)
        return
    end

    ref_freq_hz = 1 / (2 * pi * rout * cout);
    sample_freq_hz = logspace(log10(ref_freq_hz) - 2, log10(ref_freq_hz) + 1, 61);
    min_real = inf;

    for i = 1:length(sample_freq_hz)
        val = evalfr(loop_tf, 1j * 2 * pi * sample_freq_hz(i));
        real_val = local_scalarize_loop_gain(real(val));
        if ~isempty(real_val)
            min_real = min(min_real, real_val);
        end
    end

    if isfinite(min_real) && (min_real < 0)
        loop_gain_loading = min_real;
    end
end

function loop = local_empty_loop()
    loop = struct( ...
        'sum_cell', [], ...
        'return_port', 2, ...
        'member_cells', {{}}, ...
        'forward_tf', tf(1), ...
        'feedback_tf', tf(1), ...
        'loop_tf', tf(1), ...
        'loopgain_dc', NaN, ...
        'loopgain_loading', NaN, ...
        'reference_frequency_hz', 0, ...
        'mixing_type', "shunt");
end

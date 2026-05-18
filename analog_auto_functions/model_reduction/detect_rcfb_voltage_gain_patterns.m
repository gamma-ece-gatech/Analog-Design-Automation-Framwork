function patterns = detect_rcfb_voltage_gain_patterns(cell_array)
%DETECT_RCFB_VOLTAGE_GAIN_PATTERNS Find RCnet feedback loops around Av chains.
%   PATTERNS = DETECT_RCFB_VOLTAGE_GAIN_PATTERNS(CELL_ARRAY) scans an
%   already-routed soft-cell model and returns any patterns where:
%   - an RCnetSumFBClass output feeds one or more voltage gain cells
%   - the last voltage gain cell feeds back into RCnet input arm 2
%
%   Each returned pattern includes the RC values, upstream source, gain
%   chain DC gain, and gain-bandwidth estimate needed to construct an
%   RCFBVoltageGainShellClass.

    cells = local_normalize_cells(cell_array);
    patterns = repmat(local_empty_pattern(), 1, 0);

    for i = 1:length(cells)
        cell_obj = cells{i};
        if ~isa(cell_obj, "RCnetSumFBClass")
            continue
        end

        [matched, pattern, note] = local_match_rcfb_pattern(cell_obj);
        if matched
            pattern.note = note;
            patterns(end + 1) = pattern; %#ok<AGROW>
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

function [matched, pattern, note] = local_match_rcfb_pattern(sum_cell)
    matched = false;
    pattern = local_empty_pattern();
    note = "";

    if numel(sum_cell.src_blocks) < 2 || numel(sum_cell.R) < 2 || numel(sum_cell.C) < 2
        note = "RCnetSumFBClass does not expose the expected two-arm data.";
        return
    end

    input_src = sum_cell.src_blocks{1};
    if isempty(input_src.block)
        note = "RCnet input arm 1 is not driven, so upstream Rout is unavailable.";
        return
    end

    [gain_chain, closure_found, note] = local_collect_gain_chain(sum_cell);
    if ~closure_found
        return
    end

    upstream_cell = input_src.block{1};
    upstream_port = input_src.port(1);

    chain_tf = gain_chain{1}.tf;
    for i = 2:length(gain_chain)
        chain_tf = minreal(chain_tf * gain_chain{i}.tf, 1e-9);
    end

    chain_dc_gain = dcgain(chain_tf);
    chain_gbw = local_estimate_gbw(chain_tf);

    pattern.sum_cell = sum_cell;
    pattern.upstream_cell = upstream_cell;
    pattern.upstream_port = upstream_port;
    pattern.gain_chain = gain_chain;
    pattern.chain_output_cell = gain_chain{end};
    pattern.chain_dc_gain = chain_dc_gain;
    pattern.chain_gbw = chain_gbw;
    pattern.upstream_Rout = local_upstream_rout_without_rcnet_loading(upstream_cell, upstream_port);
    pattern.R = reshape(sum_cell.R(1:2), 1, []);
    pattern.C = reshape(sum_cell.C(1:2), 1, []);
    pattern.note = "";

    matched = true;
end

function [gain_chain, closure_found, note] = local_collect_gain_chain(sum_cell)
    gain_chain = {};
    closure_found = false;
    note = "";

    first_stage = local_unique_gain_successor(sum_cell);
    if isempty(first_stage)
        note = "RCnet output does not feed a unique voltage gain stage.";
        return
    end

    current = first_stage;
    visited_names = strings(1, 0);

    while true
        if ~isa(current, "AvClass")
            note = "Feedback path contains a non-AvClass stage.";
            return
        end

        if any(visited_names == current.unique_name)
            note = "Feedback path revisited a gain stage before loop closure.";
            return
        end

        visited_names(end + 1) = current.unique_name; %#ok<AGROW>
        gain_chain{end + 1} = current; %#ok<AGROW>

        dest = current.dst_blocks{1};
        [closes_here, next_stage, note] = local_follow_gain_stage(dest, sum_cell);
        if strlength(note) > 0
            return
        end

        if closes_here
            closure_found = true;
            return
        end

        current = next_stage;
    end
end

function next_stage = local_unique_gain_successor(sum_cell)
    next_stage = [];
    dest = sum_cell.dst_blocks{1};
    if isempty(dest.block)
        return
    end

    gain_candidates = {};
    for i = 1:length(dest.block)
        if isa(dest.block{i}, "AvClass")
            gain_candidates{end + 1} = dest.block{i}; %#ok<AGROW>
        end
    end

    if length(gain_candidates) == 1
        next_stage = gain_candidates{1};
    end
end

function [closes_here, next_stage, note] = local_follow_gain_stage(dest, sum_cell)
    closes_here = false;
    next_stage = [];
    note = "";

    if isempty(dest.block)
        note = "Voltage gain chain terminates before returning to RCnet feedback arm 2.";
        return
    end

    gain_candidates = {};
    for i = 1:length(dest.block)
        dst_cell = dest.block{i};
        dst_port = dest.port(i);

        if isequal(dst_cell, sum_cell) && dst_port == 2
            closes_here = true;
        elseif isa(dst_cell, "AvClass")
            gain_candidates{end + 1} = dst_cell; %#ok<AGROW>
        end
    end

    if closes_here
        return
    end

    if length(gain_candidates) ~= 1
        note = "Voltage gain chain branches or does not continue uniquely.";
        return
    end

    next_stage = gain_candidates{1};
end

function gbw = local_estimate_gbw(sys_tf)
    try
        gbw = getGainCrossover(sys_tf, 1) / 2 / pi;
    catch
        gbw = Inf;
    end

    if isempty(gbw) || ~isfinite(gbw) || gbw <= 0
        gbw = Inf;
    end
end

function upstream_Rout = local_upstream_rout_without_rcnet_loading(upstream_cell, upstream_port)
    upstream_Rout = upstream_cell.get_Rout(upstream_port);

    if isa(upstream_cell, "TheveninClass")
        upstream_Rout = upstream_cell.source_Rout;
        return
    end

    try
        if numel(upstream_cell.inherent_Rout) >= upstream_port
            upstream_Rout = upstream_cell.inherent_Rout(upstream_port);
        end
    catch
    end
end

function pattern = local_empty_pattern()
    pattern = struct( ...
        'sum_cell', [], ...
        'upstream_cell', [], ...
        'upstream_port', 1, ...
        'gain_chain', {{}}, ...
        'chain_output_cell', [], ...
        'chain_dc_gain', NaN, ...
        'chain_gbw', Inf, ...
        'upstream_Rout', Inf, ...
        'R', [Inf, Inf], ...
        'C', [0, 0], ...
        'note', "");
end

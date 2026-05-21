function cell_array = apply_feedback_loading(cell_array)
    %APPLY_FEEDBACK_LOADING Detect simple closed loops and back-annotate
    %their DC loop-gain impact on output-node loading.

    cells = local_normalize_cells(cell_array);
    if isempty(cells)
        cell_array = cells;
        return
    end

    already_applied = true;
    for i = 1:length(cells)
        if ~cells{i}.feedback_loading_applied
            already_applied = false;
            break
        end
    end

    if already_applied
        cell_array = cells;
        return
    end

    loops = detect_feedback_loops(cells);
    if isempty(loops)
        for i = 1:length(cells)
            cells{i}.feedback_loading_applied = true;
        end
        cell_array = cells;
        return
    end

    cells = local_clear_feedback_metadata(cells);
    cells = local_annotate_feedback_metadata(cells, loops);
    local_reload_feedback_outputs(loops);

    for i = 1:length(cells)
        cells{i}.feedback_loading_applied = true;
    end

    cell_array = cells;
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

function cells = local_clear_feedback_metadata(cells)
    for i = 1:length(cells)
        cell_obj = cells{i};
        cell_obj.feedback_sumblks = struct('sumblk', {[]}, 'loopgain', [], 'mixing_type', {{}});
        if isa(cell_obj, "SumFBClass")
            cell_obj.loopgain = [];
        end
    end
end

function cells = local_annotate_feedback_metadata(cells, loops)
    for i = 1:length(loops)
        loop = loops(i);
        sum_cell = loop.sum_cell;
        sum_cell.loopgain(end + 1) = loop.loopgain_loading; %#ok<AGROW>

        for j = 1:length(loop.member_cells)
            cell_obj = loop.member_cells{j};
            entry_idx = length(cell_obj.feedback_sumblks.loopgain) + 1;
            cell_obj.feedback_sumblks.sumblk{entry_idx} = sum_cell;
            cell_obj.feedback_sumblks.loopgain(entry_idx) = loop.loopgain_loading;
            cell_obj.feedback_sumblks.mixing_type{entry_idx} = loop.mixing_type;
        end
    end
end

function local_reload_feedback_outputs(loops)
    affected = {};
    affected_names = strings(1, 0);

    for i = 1:length(loops)
        sum_cell = loops(i).sum_cell;
        if ~any(affected_names == sum_cell.unique_name)
            affected{end + 1} = sum_cell; %#ok<AGROW>
            affected_names(end + 1) = sum_cell.unique_name; %#ok<AGROW>
        end

        for j = 1:length(loops(i).member_cells)
            cell_obj = loops(i).member_cells{j};
            if ~any(affected_names == cell_obj.unique_name)
                affected{end + 1} = cell_obj; %#ok<AGROW>
                affected_names(end + 1) = cell_obj.unique_name; %#ok<AGROW>
            end
        end
    end

    for i = 1:length(affected)
        cell_obj = affected{i};
        new_Rout = cell_obj.get_Rout(1);
        new_Cout = cell_obj.get_Cout(1);
        physical_Cout = local_get_physical_cout(cell_obj);

        if isa(cell_obj, "SISOCellClass") || isa(cell_obj, "SumClass")
            local_apply_feedback_output_pole(cell_obj, new_Rout, physical_Cout);
            cell_obj.reload_Rout(new_Rout);
            cell_obj.reload_Cout(new_Cout);
        end
    end
end

function physical_Cout = local_get_physical_cout(cell_obj)
    physical_Cout = cell_obj.Cout;
end

function local_apply_feedback_output_pole(cell_obj, new_Rout, physical_Cout)
    if ~(isfinite(new_Rout) && (new_Rout > 0) && (physical_Cout > 0))
        return
    end

    new_pole_hz = 1 / (2 * pi * new_Rout * physical_Cout);
    if ~isfinite(new_pole_hz) || (new_pole_hz <= 0)
        return
    end

    try
        if isprop(cell_obj, "fout") && isfinite(cell_obj.fout)
            cell_obj.set_fout(new_pole_hz);
            return
        end
    catch
    end

    try
        if isprop(cell_obj, "BW") && isfinite(cell_obj.BW)
            cell_obj.set_BW(new_pole_hz);
            return
        end
    catch
    end
end

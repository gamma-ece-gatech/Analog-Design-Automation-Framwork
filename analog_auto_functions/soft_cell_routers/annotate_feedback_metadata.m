function cell_array = annotate_feedback_metadata(cell_array)
    %ANNOTATE_FEEDBACK_METADATA Detect simple feedback loops and store the
    %loading-oriented loop-gain metadata on participating cells without
    %rewriting any impedances or poles.

    cells = local_normalize_cells(cell_array);
    if isempty(cells)
        cell_array = cells;
        return
    end

    cells = local_clear_feedback_metadata(cells);
    loops = detect_feedback_loops(cells);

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

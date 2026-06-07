function sync_soft_cells_to_sketch_model(sketch_model, soft_cells, save_model)
%SYNC_SOFT_CELLS_TO_SKETCH_MODEL Push resolved soft-cell values back to a sketch.
%   SYNC_SOFT_CELLS_TO_SKETCH_MODEL(SKETCH_MODEL, SOFT_CELLS) updates the
%   existing Simulink sketch model named SKETCH_MODEL using resolved values
%   from the provided soft-cell objects or object cell array.
%
%   SYNC_SOFT_CELLS_TO_SKETCH_MODEL(SKETCH_MODEL, SOFT_CELLS, SAVE_MODEL)
%   additionally controls whether the sketch is saved after updates.

    narginchk(2, 3);
    sketch_model = string(sketch_model);
    if nargin < 3
        save_model = false;
    end

    if ~bdIsLoaded(sketch_model)
        load_system(sketch_model);
    end

    cells = local_normalize_cells(soft_cells);
    for i = 1:length(cells)
        cell_obj = cells{i};
        if ~isa(cell_obj, "SoftCellClass")
            continue
        end

        block_path = local_target_block_path(sketch_model, cell_obj);
        if getSimulinkBlockHandle(block_path) == -1
            warning('SoftCells:general', ...
                'Sketch sync skipped missing block path: %s', block_path);
            continue
        end

        local_sync_one_block(block_path, cell_obj);
    end

    if save_model
        save_system(sketch_model);
    end
end

function cells = local_normalize_cells(soft_cells)
    if isa(soft_cells, "SoftCellClass")
        cells = {soft_cells};
    elseif iscell(soft_cells)
        cells = soft_cells;
    else
        error('SoftCells:general', 'soft_cells must be a SoftCellClass or cell array of SoftCellClass objects.');
    end
end

function block_path = local_target_block_path(sketch_model, cell_obj)
    group = string(cell_obj.hierarchy_group);
    if strlength(group) == 0
        group = cell_obj.unique_name;
    end
    block_path = sketch_model + "/" + group;
end

function local_sync_one_block(block_path, cell_obj)
    cls = string(class(cell_obj));
    switch cls
        case "SineSource"
            local_sync_sine(block_path, cell_obj);
        case "ConstSource"
            local_sync_const(block_path, cell_obj);
        case {"ActiveAvClass", "PassiveAvClass", "IdealAvClass", "ClockedAvClass"}
            local_sync_av(block_path, cell_obj);
        case {"GmClass", "IdealGmClass"}
            local_sync_gm(block_path, cell_obj);
        case "NortonClass"
            local_sync_norton(block_path, cell_obj);
        case "TheveninClass"
            local_sync_thevenin(block_path, cell_obj);
        case {"integIVClass", "integIVzClass", "integIVoClass", "IdealintegIVClass"}
            local_sync_integ(block_path, cell_obj);
        case "RmClass"
            local_sync_rm(block_path, cell_obj);
        case "IVSink"
            local_sync_sink(block_path, cell_obj);
        case "HierarchyCellClass"
            % The container itself has no numeric parameters to sync today.
        otherwise
            warning('SoftCells:general', ...
                'Sketch sync does not yet support class %s at %s.', cls, block_path);
    end
end

function local_sync_av(block_path, obj)
    if ~local_set_param_if_exists(block_path, "Av", obj.Av)
        local_set_param_if_exists(block_path + "/Av", "Gain", obj.Av);
        local_set_param_if_exists(block_path + "/DC Gain", "Gain", obj.Av);
    end
end

function local_sync_sine(block_path, obj)
    local_set_param_if_exists(block_path, "Amplitude", obj.amplitude);
    local_set_param_if_exists(block_path, "Frequency", obj.frequency * 2 * pi);
    local_set_param_if_exists(block_path, "Phase", deg2rad(obj.phase));
end

function local_sync_const(block_path, obj)
    if obj.differential
        value = obj.VOCM - (obj.VDD - obj.VSS) / 2;
    else
        value = obj.VOCM;
    end
    local_set_param_if_exists(block_path, "Value", value);
end

function local_sync_gm(block_path, obj)
    if ~local_set_param_if_exists(block_path, "Gm", obj.Gm)
        local_set_param_if_exists(block_path + "/Gm/DC Gain", "Gain", obj.Gm);
    end
    local_set_param_if_exists(block_path, "BW", obj.BW);
end

function local_sync_norton(block_path, obj)
    local_set_param_if_exists(block_path, "Gm", obj.Gm);
end

function local_sync_thevenin(block_path, obj)
    local_set_param_if_exists(block_path, "Av", obj.Rm);
    local_set_param_if_exists(block_path, "BW", obj.BW);
end

function local_sync_integ(block_path, obj)
    if isfinite(obj.BW)
        local_set_param_if_exists(block_path, "Rm", obj.Av * obj.Rin);
        local_set_param_if_exists(block_path, "BW", obj.BW);
    else
        local_set_param_if_exists(block_path, "K", obj.K);
    end
    local_set_param_if_exists(block_path, "fnd", obj.fnd);
    local_set_param_if_exists(block_path + "/Integ/DC Gain", "Gain", obj.Av);
end

function local_sync_rm(block_path, obj)
    local_set_param_if_exists(block_path, "Rm", obj.Rm);
    local_set_param_if_exists(block_path, "fs", obj.fs);
    local_set_param_if_exists(block_path, "fout", obj.fout);
end

function local_sync_sink(block_path, obj)
    if ~isnan(obj.VICM)
        local_set_param_if_exists(block_path, "DC", obj.VICM);
        local_set_param_if_exists(block_path + "/DC Level", "Value", obj.VICM);
    end
    if isfinite(obj.Rin)
        local_set_param_if_exists(block_path + "/R", "Gain", obj.Rin);
    end
end

function success = local_set_param_if_exists(block_path, param_name, value)
    success = false;
    if getSimulinkBlockHandle(block_path) == -1
        return
    end

    try
        params = get_param(block_path, 'DialogParameters');
        if isstruct(params) && isfield(params, char(param_name))
            set_param(block_path, char(param_name), local_value_to_string(value));
            success = true;
            return
        end
    catch
    end

    try
        set_param(block_path, char(param_name), local_value_to_string(value));
        success = true;
    catch
    end
end

function value_str = local_value_to_string(value)
    if isstring(value)
        value_str = char(value);
    elseif ischar(value)
        value_str = value;
    else
        value_str = num2str(value);
    end
end

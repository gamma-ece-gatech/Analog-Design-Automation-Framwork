function PDK = get_default_pdk()
    % Return the configured default PDK for new soft-cell objects.

    cfg = get_project_config();
    if ~isfield(cfg, "default_pdk") || strlength(string(cfg.default_pdk)) == 0
        error('SoftCells:general', ...
            'Project config is missing cfg.default_pdk. Set it in config/project_config.m or config/project_config_local.m.');
    end

    PDK = string(cfg.default_pdk);
end

function cfg = get_project_config()
    % Load the committed project configuration and merge optional
    % machine-specific overrides from config/project_config_local.m.

    repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    config_dir = fullfile(repo_root, "config");

    addpath(config_dir);
    cleanup = onCleanup(@() rmpath(config_dir)); %#ok<NASGU>

    cfg = project_config(repo_root);

    local_override = fullfile(config_dir, "project_config_local.m");
    if exist(local_override, "file") == 2
        cfg = merge_project_config_structs(cfg, project_config_local(repo_root));
    end

    cfg = apply_env_overrides(cfg);
end

function cfg = apply_env_overrides(cfg)
    dump_dir = getenv("ADAF_DUMP_DIR");
    if ~isempty(dump_dir)
        cfg.paths.dump_dir = string(dump_dir);
    end

    server_alias = getenv("ADAF_REMOTE_SERVER");
    if ~isempty(server_alias)
        cfg.remote.server_alias = string(server_alias);
    end

    netlist_dir = getenv("ADAF_REMOTE_NETLIST_DIR");
    if ~isempty(netlist_dir)
        cfg.remote.netlist_dir = string(netlist_dir);
    end
end

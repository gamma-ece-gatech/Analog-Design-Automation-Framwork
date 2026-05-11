function cfg = project_config_local(repo_root)
    % Local machine overrides for project_config.m.
    %
    % Usage:
    % 1. Copy this file to config/project_config_local.m
    % 2. Edit only the values that differ on your machine
    %
    % This file is intentionally not loaded unless renamed to
    % project_config_local.m.

    if nargin < 1 || strlength(string(repo_root)) == 0
        repo_root = fileparts(fileparts(mfilename('fullpath')));
    end

    cfg = struct();

    cfg.default_pdk = "TSMC_65nmLP_lvt";

    cfg.paths = struct( ...
        "dump_dir", fullfile(repo_root, "dump"), ...
        "optional_matlab_paths", string(fullfile(fileparts(repo_root), "Aman_delta_sigma_models")) ...
    );

    cfg.remote = struct( ...
        "server_alias", "gamma2", ...
        "netlist_dir", "~/analog_automation/netlist" ...
    );

    % Example model-include override:
    % cfg.model_includes = [ ...
    %     struct("pdk", "TSMC_65nmLP_lvt", ...
    %            "simulator", "spectre", ...
    %            "lines", string('include "/your/path/to/toplevel.scs" section=tt_lib')) ...
    % ];
end

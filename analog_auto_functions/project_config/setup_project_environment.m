function cfg = setup_project_environment(repo_root)
    % Configure MATLAB paths and working directory for active example
    % scripts using the project config layer.

    if nargin < 1 || strlength(string(repo_root)) == 0
        repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
    end

    cfg = get_project_config();

    cd(cfg.repo_root);
    addpath(genpath(fullfile(cfg.repo_root, "analog_auto_functions")));
    addpath(fullfile(cfg.repo_root, "analog_soft_cell_library"));

    optional_paths = string(cfg.paths.optional_matlab_paths);
    for k = 1:1:numel(optional_paths)
        optional_path = optional_paths(k);
        if strlength(optional_path) == 0
            continue
        end
        if isfolder(optional_path)
            addpath(optional_path);
        else
            warning("SoftCells:general", ...
                "Optional MATLAB path does not exist and was skipped: %s", optional_path);
        end
    end

    dump_dir = string(cfg.paths.dump_dir);
    if ~isfolder(dump_dir)
        mkdir(dump_dir);
    end
end

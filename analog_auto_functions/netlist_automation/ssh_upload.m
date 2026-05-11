function ssh_upload(files_cell, server_name, server_path)
    % This script uses scp to upload all files specified to a particular
    % server and server path.

    % NOTE: Requires password-less SSH to be set up for the target server
    % for continuous script flow. Suggest using .ssh/config file to give
    % the server an alias. 

    % Inputs:
    %   files_cell [cell array]: cell array of file paths to upload to the
    %       server via scp. Include full path of file in files_cell.
    %   server_name [str]: name/alias of the target server 
    %   server_path [str]: path within the target server. Should start with
    %       ~/
    
    % transfer all files to target server using scp
    target_path = server_name + ":" + server_path;
    for f = 1:1:length(files_cell)
        system(sprintf('scp "%s" "%s"', files_cell{f}, target_path));
    end
    system('exit');
end

% 8.4.2025
% Convert a netlist file with parameters to a netlist file with no
% parameters. This will allow us to convert this netlist to a Cadence
% schematic with the device values already present.

% find the netlist file
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\dump";
netlist_name = "buffer_netlist.scs";

% open old netlist and blank new netlist for copying
old_netlist = fullfile(dump, netlist_name);
new_netlist = fullfile(dump, "NOPARAM_" + netlist_name);
fid_new = fopen(new_netlist, 'wt+');
fid_old  = fopen(old_netlist, 'r');

% loop through old netlist, copying contents into new netlists while
% replacing any parameters
param_flag = 0;
param_struct = struct();
while true
    tline = fgetl(fid_old);
    if ~ischar(tline)
        break
    end

    if contains(tline, "parameters") || param_flag % found parameters statement
        % add all found parameters to parameters struct

        % use regexp to separate variable name and value as strings
        %   \w means any alphanumeric value
        %   + means 1 or more of before in a row
        %   () captures value in a token
        %   [\d\.] means either a digit (\d) or dot (.)
        %   ? means 0 or 1 of before
        tokens = regexp(tline, '(\w+)=([\d\.]+\w?)', 'tokens');
        
        % loop through tokens and place them inside parameters struct
        for i = 1:length(tokens)
            field = tokens{i}{1};
            value = tokens{i}{2};
            param_struct.(field) = value;
        end
        % disp(param_struct);

        if contains(tline, "//")
            param_flag = 1; % indicates parameters statement continues to next line
        else
            param_flag = 0;
        end
    else % all other lines
        % loop through field names and search for replacements
        fields = fieldnames(param_struct);
        for i = 1:length(fields)
            field_name = fields{i};
            tline = strrep(tline, field_name, param_struct.(field_name));
        end

        % copy line to new netlist
        fprintf(fid_new, '%s\n', tline);
    end
end
fclose('all');
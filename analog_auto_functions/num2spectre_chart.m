function new_chart = num2spectre_chart(sizing_chart)
    % Converts a soft cell's sizing chart entries from numbers to strings
    % in the specter format, e.g., 1.8e-4 --> "180u".
    % Uses the function num2spectre for conversion.

    % Inputs:
    %   sizing_chart: the numerical sizing chart of a soft cell

    % Outputs:
    %   new_chart: a copy of sizing_chart with all of the numerical entries
    %       converted to strings of the spectre numerical notation

    fields = fieldnames(sizing_chart);
    new_chart = sizing_chart;
    field_num = length(fields);
    
    for i = 1:1:field_num
        % get field entry
        entry = new_chart.(fields{i});
        if ~isnumeric(entry)
            % skip
        elseif entry == Inf
            new_chart.(fields{i}) = "Inf";
        else
            % call subroutine num2spectre
            new_chart.(fields{i}) = num2spectre(entry);
        end
    end
end
function new_chart = num2netlist_chart(sizing_chart, simulator)
    % Converts scalar numeric chart entries to simulator-specific strings.

    arguments
        sizing_chart
        simulator {mustBeTextScalar}
    end

    fields = fieldnames(sizing_chart);
    new_chart = sizing_chart;
    field_num = length(fields);

    for i = 1:1:field_num
        entry = new_chart.(fields{i});
        if ~isnumeric(entry) || ~isscalar(entry)
            continue
        elseif isinf(entry)
            new_chart.(fields{i}) = "Inf";
        else
            new_chart.(fields{i}) = num2netlist(entry, simulator);
        end
    end
end

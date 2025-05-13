function spectre = num2spectre(num)
    % Converts a number to the spectre format, e.g., 1.8e-4 --> "180u".
    % Supports from atto- to tera-.

    % Any numbers outside supported range will be left unconverted. 

    % Inputs:
    %   num: input number

    % Outputs:
    %   spectre: output string in spectre numerical format

    str_num = sprintf("%e", num);

    % extract coefficient and exponent
    co = str2double(extractBefore(str_num, "e"));
    exp = str2double(extractAfter(str_num, "e"));
    
    if abs(exp) < 3 % case 1: no scientific notation needed
        % directly convert to string
        spectre = sprintf("%0.2f", num); 
    else
        % check polarity of exponential
        if exp < 0 % small numbers
            if exp >= -3
                % milli-
                offset = exp + 3;
                new_co = co * 10^(offset);
                spectre = sprintf("%0.2fm", new_co);
            elseif exp >= -6
                % micro-
                offset = exp + 6;
                new_co = co * 10^(offset);
                spectre = sprintf("%0.2fu", new_co);
            elseif exp >= -9
                % nano-
                offset = exp + 9;
                new_co = co * 10^(offset);
                spectre = sprintf("%0.2fn", new_co);
            elseif exp >= -12
                % pico-
                offset = exp + 12;
                new_co = co * 10^(offset);
                spectre = sprintf("%0.2fp", new_co);
            elseif exp >= -15
                % femto-
                offset = exp + 15;
                new_co = co * 10^(offset);
                spectre = sprintf("%0.2ff", new_co);
            else
                % atto-
                offset = exp + 18;
                new_co = co * 10^(offset);
                spectre = sprintf("%0.2fa", new_co);
            end
        else % big numbers
            if exp < 6
                % kilo-
                offset = exp - 3;
                new_co = co * 10^(offset);
                spectre = sprintf("%0.2fk", new_co);
            elseif exp < 9
                % mega-
                offset = exp - 6;
                new_co = co * 10^(offset);
                spectre = sprintf("%0.2fM", new_co);
            elseif exp < 12
                % giga-
                offset = exp - 9;
                new_co = co * 10^(offset);
                spectre = sprintf("%0.2fG", new_co);
            else
                % tera-
                offset = exp - 12;
                new_co = co * 10^(offset);
                spectre = sprintf("%0.2fT", new_co);
            end
        end
    end
end
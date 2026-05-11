function spice = num2spice(num)
    % Converts a number to common SPICE numeric notation.
    % Example: 1.8e-4 --> "180u", 2e6 --> "2meg".
    % Supports from atto- to tera-.

    % Any numbers outside supported range will be left unconverted.

    % Inputs:
    %   num: input number

    % Outputs:
    %   spice: output string in SPICE numerical format

    str_num = sprintf("%e", num);

    % extract coefficient and exponent
    co = str2double(extractBefore(str_num, "e"));
    exp = str2double(extractAfter(str_num, "e"));

    if abs(exp) < 3
        spice = sprintf("%0.2f", num);
    else
        if exp < 0
            if exp >= -3
                offset = exp + 3;
                new_co = co * 10^(offset);
                spice = sprintf("%0.2fm", new_co);
            elseif exp >= -6
                offset = exp + 6;
                new_co = co * 10^(offset);
                spice = sprintf("%0.2fu", new_co);
            elseif exp >= -9
                offset = exp + 9;
                new_co = co * 10^(offset);
                spice = sprintf("%0.2fn", new_co);
            elseif exp >= -12
                offset = exp + 12;
                new_co = co * 10^(offset);
                spice = sprintf("%0.2fp", new_co);
            elseif exp >= -15
                offset = exp + 15;
                new_co = co * 10^(offset);
                spice = sprintf("%0.2ff", new_co);
            else
                offset = exp + 18;
                new_co = co * 10^(offset);
                spice = sprintf("%0.2fa", new_co);
            end
        else
            if exp < 6
                offset = exp - 3;
                new_co = co * 10^(offset);
                spice = sprintf("%0.2fk", new_co);
            elseif exp < 9
                offset = exp - 6;
                new_co = co * 10^(offset);
                spice = sprintf("%0.2fmeg", new_co);
            elseif exp < 12
                offset = exp - 9;
                new_co = co * 10^(offset);
                spice = sprintf("%0.2fG", new_co);
            else
                offset = exp - 12;
                new_co = co * 10^(offset);
                spice = sprintf("%0.2fT", new_co);
            end
        end
    end
end

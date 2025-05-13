function num = spectre2num(spectre)
    % Converts a number from the spectre string format to a number, 
    % e.g., "180u" --> 1.8e-4. 
    % Supports from atto- to tera-.

    % Inputs:
    %   spectre: string of a number in the spectre format

    % Outputs:
    %   num: numerical conversion of input
    
    
    % test if spectre number can be directly converted to a float
    num = str2double(spectre);

    % if direct conversion not possible...
    if (isempty(num) || isnan(num))
        % scan input for suffixes (a, f, p, n, u, m, K, M, G, T)
        if contains(spectre, "a")
            % remove suffix from string
            spectre = erase(spectre, "a");
            num = str2double(spectre);

            % conver to number with correct exponential term
            num = num * 10^(-18);

        elseif contains(spectre, "f")
            % remove suffix from string
            spectre = erase(spectre, "f");
            num = str2double(spectre);

            % conver to number with correct exponential term
            num = num * 10^(-15);

        elseif contains(spectre, "p")
            % remove suffix from string
            spectre = erase(spectre, "p");
            num = str2double(spectre);

            % conver to number with correct exponential term
            num = num * 10^(-12);

        elseif contains(spectre, "n")
            % remove suffix from string
            spectre = erase(spectre, "n");
            num = str2double(spectre);

            % conver to number with correct exponential term
            num = num * 10^(-9);
            
        elseif contains(spectre, "u")
            % remove suffix from string
            spectre = erase(spectre, "u");
            num = str2double(spectre);

            % conver to number with correct exponential term
            num = num * 10^(-6);
            
        elseif contains(spectre, "m")
            % remove suffix from string
            spectre = erase(spectre, "m");
            num = str2double(spectre);

            % conver to number with correct exponential term
            num = num * 10^(-3);
            
        elseif (contains(spectre, "K") || contains(spectre, "k"))
            % remove suffix from string
            spectre = erase(spectre, "K");
            spectre = erase(spectre, "k");
            num = str2double(spectre);

            % conver to number with correct exponential term
            num = num * 10^(3);
            
        elseif contains(spectre, "M")
            % remove suffix from string
            spectre = erase(spectre, "M");
            num = str2double(spectre);

            % conver to number with correct exponential term
            num = num * 10^(6);
            
        elseif contains(spectre, "G")
            % remove suffix from string
            spectre = erase(spectre, "G");
            num = str2double(spectre);

            % conver to number with correct exponential term
            num = num * 10^(9);
            
        elseif contains(spectre, "T")
            % remove suffix from string
            spectre = erase(spectre, "T");
            num = str2double(spectre);

            % conver to number with correct exponential term
            num = num * 10^(12);
            
        else
            % number cannot be converted!
            fprintf(2, 'ERROR: Input cannot be converted to number; either invalid format or out of input range (femto- to tera-).\n');

        end
    end

end
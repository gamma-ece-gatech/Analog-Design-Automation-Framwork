function bool = isvalidpos(num)
    % Returns true if num (or all elements of num) are positive, non-zero,
    % finite, and not NaN. 

    % Inputs:
    %   num [num (array)]: can be a single number or numerical array. all
    %       elements are evaluated, and only return true if all elements
    %       are valid and positive
    %   bool [bool]: boolean output indicating valid or non-valid inputs

    if all(isfinite(num) & (num > 0) & ~isnan(num))
        bool = 1;
    else
        bool = 0;
    end
end
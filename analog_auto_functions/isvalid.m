function bool = isvalid(num)
    % Returns true if num (or all elements of num) are finite and not NaN.
    % Zero or negative values allowed. 

    % Inputs:
    %   num [num (array)]: can be a single number or numerical array. all
    %       elements are evaluated, and only return true if all elements
    %       are valid
    %   bool [bool]: boolean output indicating valid or non-valid inputs

    if all(isfinite(num) & ~isnan(num))
        bool = 1;
    else
        bool = 0;
    end
end
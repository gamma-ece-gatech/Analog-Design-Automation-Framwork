function Zp = extract_parallel(Zother, Ztotal)
    % If Ztotal = Zother || Zp, this function extracts Zp.

    % NOTE: Ignores corner case of Zother = 0 or Ztotal = 0 because
    % the model will not make such eavluations.
    
    if isinf(Zother)
        % special case of Zother = Inf
        Zp = Ztotal;
    else
        % general case:
        % Ztotal = Zother*Zp/(Zother + Zp)
        % Ztotal*Zother + Ztotal*Zp = Zother*Zp
        Zp = Ztotal*Zother/(Zother - Ztotal);
    end
end
function [nch, pch] = get_models_PDK(PDK)
    % This function returns the model names for nch and pch depending on
    % the specified PDK.

    % Inputs:
    %   PDK [str]: name of the PDK we wish to use

    % Outputs:
    %   nch [str]: name of NMOS model
    %   pch [str]: name of PMOS model

    % get PDK type
    if matches(PDK, "TSMC_65nmLP_lvt")
        nch = "nch_lvt_mac";
        pch = "pch_lvt_mac";
    elseif matches(PDK, "FreePDK_45nm_VTG")
        nch = "NMOS_VTG";
        pch = "PMOS_VTG";
    else % default
        nch = "nch";
        pch = "pch";
    end
end
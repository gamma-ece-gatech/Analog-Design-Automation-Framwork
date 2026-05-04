function [valid_PDK, PDK_info] = get_PDK_info(PDK)   
    % This function retrieves the necessary PDK information for sizing
    % scripts based on what PDK name is specified.

    % Inputs:
    %   PDK_name [str]: name of the desired PDK

    % Outputs:
    %   valid_PDK [bool]: flag that indicates if a valid PDK was selected
    %   PDK_info [struct]: information chart for the select PDK
    %       cgso [num]: gate-source overlap capacitance
    %       tox [num]: oxide thickness
    %       L [num array]: device lengths
    %       path [str]: path to gm/ID charts for this PDK
    %       VDD [num]: VDD/max supply voltage
    %       VSS [num]: VSS/min supply voltage
    %       VTH [num]: technology's threshold voltage
    %       Wmin [num]: technology's minimum device width
    %       Wmax [num]: technology's maximum device width
    %       Rmin [num]: minimum resistor value 
    %       Rmax [num]: maximum resistor value
    %       Cmin [num]: minimum capacitor value
    %       Cmax [num]: maximum capacitor value
    %       AVTn [num]: mismatch FoM for NMOS
    %       AVTp [num]: mismatch FoM for PMOS
    
    % initalize outputs
    valid_PDK = 1; PDK_info = struct();

    % PDK SPECIFICATIONS:
    if matches(PDK, "3400_180nm")
        cgso = 7e-10;
        tox = 4e-9;
        L = (180e-9).*(1:1:10);
        path = "gmID_automation/gmID_charts_180nm_0.4V";
        VDD = 5; VSS = 0; % V
        VTH = 0.5; % V % for 180nm, a transistor with no body effect has this approx. threshold
        Rmin = 10; Rmax = 1e6;
        % Cmin = 100e-15; Cmax = 100e-12;
        Cmin = 1e-15; Cmax = 100e-9;
        Wmin = L(1);
        Wmax = Inf;
        AVTn = NaN;
        AVTp = NaN;
    elseif matches(PDK, "FreePDK_45nm_VTG")
        cgso = 1.1e-10;
        tox = 1.14e-9;
        L = (45e-9).*(1:1:10);
        path = "gmID_automation/gmID_charts_FreePDK_45nm_VTG_0.3V";
        VDD = 1.8; VSS = 0; % V
        VTH = 0.4; % V % much lower if L = Lmin, but threshold rapidly increases to 400mV with L
        Rmin = 10; Rmax = 100e5;
        % Cmin = 50e-15; Cmax = 10e-12;
        Cmin = 1e-15; Cmax = 100e-9;
        Wmin = L(1);
        Wmax = Inf;
        AVTn = 3.8e-9;
        AVTp = 3e-9;
    elseif matches(PDK, "TSMC_65nmLP_lvt")
        cgso = 2e-9; % rough approx. from L = 65nm simulation (cgso = cgd/L)
        tox = 60-9/50; % Lmin/50 (approx. to protect PDK)
        L = (60e-9).*(1:1:10);
        path = "gmID_automation/gmID_charts_TSMC_65nmLP_lvt_0.3V";
        VDD = 1.8; VSS = 0; % V
        VTH = 0.5; % V
        Rmin = 10; Rmax = 100e5;
        % Cmin = 50e-15; Cmax = 10e-12;
        Cmin = 1e-15; Cmax = 10e-9;
        Wmin = 1.2e-7;
        Wmax = 9.0001e-4;
        AVTn = 5.5e-9;
        AVTp = 4.5e-9;
    else % invalid PDK input
        valid_PDK = 0;
        return
    end

    % build PDK_info struct
    PDK_info = struct("cgso", cgso, "tox", tox, "L", L, "path", path, "VDD", VDD, "VSS", VSS, ...
        "VTH", VTH, "Wmin", Wmin, "Wmax", Wmax, "Rmin", Rmin, "Rmax", Rmax, "Cmin", Cmin, "Cmax", Cmax, ...
        "AVTn", AVTn, "AVTp", AVTp);
end
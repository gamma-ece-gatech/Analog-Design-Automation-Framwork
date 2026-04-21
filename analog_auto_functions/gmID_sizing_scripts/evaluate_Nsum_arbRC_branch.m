function sizing_chart = evaluate_Nsum_arbRC_branch(R_array, C_array, PDK) 
    % This function takes the specifications for an adder with an
    % arbitrary RC network at each port. Only takes addition operation.
    % This circuit takes the RC network specified and calculates the
    % associated DC gain(s), poles, and zero(s) of the response.

    % Inputs:
    %   R_array [num array]: series resistances between input port n and 
    %       output port
    %   C_array [num array]: series capacitances between input port n and 
    %       output port
    %   PDK [str]: name of PDK used to size this system
    
    % Outputs:
    %   sizing_chart [struct]: sizing chart for the voltage summer
    %       topology [str]: name of hardware topology used to calculate param.
    %       Av [num array]: voltage gains from input n to output
    %       BW [num]: output pole in the response (may not exist)
    %       fz [num array]: zeros in the response of each input arm (may not exist)
    %       Rin [num array]: input resistances
    %       Rout [num]: output resistance
    %       Cin [num array]: input capacitances
    %       Cout [num]: output capacitance
    %       VOH [num]: maximum output voltage before we exit saturation
    %       VOL [num]: minimum output voltage before we exit saturation

    % GET PDK INFO:
    [valid_PDK, PDK_info] = get_PDK_info(PDK);
    if valid_PDK
        Cmin = PDK_info.Cmin;
        Cmax = PDK_info.Cmax;
        Rmin = PDK_info.Rmin;
        Rmax = PDK_info.Rmax;
    else
        error("ERROR: Invalid PDK specified! %s is not supported!", PDK);
    end

    % check that arrays are the same size
    N = length(R_array);
    if (N ~= length(C_array))
        error('ERROR: R & C arrays must match in length! No sizing possible.');
    end

    % check that no port is an open circuit
    if any(isinf(R_array) & (C_array == 0))
        % port 1 is an open circuit
        error('ERROR: Input port 1 sees an open circuit! No sizing possible.');
    end

    % check that all R's are within bound (allow Inf values)
    if any(~isinf(R_array) & (R_array > Rmax)) || any(R_array < Rmin)
        error("Resistor is out of range! Pick a value between %sOhm and %sOhm.", num2spectre(Rmin), num2spectre(Rmax));
    end
    % check that all C's are within bound (allow 0 values)
    if any(~(C_array == 0) & (C_array < Cmin)) || any(C_array > Cmax)
        error("Capacitor is out of range! Pick a value between %sF and %sF.", num2spectre(Cmin), num2spectre(Cmax));
    end
    
    % calculate input impedances
    % NOTE: assume output node is virtual gnd
    Rin = R_array;
    Cin = C_array;

    % calculate output impedances
    Rout = eval_parallel(R_array);
    Cout = sum(C_array, 'all');

    % calculate Av, fz, and BW
    if (Rout == Inf)
        % capacitive divider case
        Av = C_array./Cout;
        fz = Inf;
        BW = Inf;
    else
        % finite resistance cases
        Av = zeros(1, N);

        % calculate zeros & gains
        fz = 1./R_array./C_array./2./pi;
        for i = 1:1:N
            if fz(i) == 0
                % represent the constant multiplicant with Av
                Av(i) = C_array(i)*Rout;
            else
                Av(i) = Rout/R_array(i);
            end
        end

        % calculate bandwidth
        BW = 1/Rout/Cout/2/pi;
    end

    % fill out sizing chart
    sizing_chart = struct('topology', "RC adder", 'Av', Av, 'BW', BW, 'fz', fz, 'Rin', Rin, 'Rout', Rout, ...
        'Cin', Cin, 'Cout', Cout, 'VOH', Inf, 'VOL', -Inf);
end
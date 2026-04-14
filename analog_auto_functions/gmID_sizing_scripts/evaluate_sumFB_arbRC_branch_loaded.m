function sizing_chart = evaluate_sumFB_arbRC_branch_loaded(R1, C1, R2, C2, RL, CL, operation, PDK) 
    % This function takes the specifications for a voltage adder with an
    % arbitrary RC network at each port (to be used in filter synthesis).
    % This circuit takes the RC network specified and calculates the
    % associated DC gain(s), poles, and zero(s) of the response. 

    % NOTE: Currently does not support either branch being a short-circuit!

    % Inputs:
    %   R1 [num]: series resistance between input port 1 and output port
    %   C1 [num]: series capacitance between input port 1 and output port
    %   R2 [num]: series resistance between input port 2 and output port
    %   C2 [num]: series capacitance between input port 2 and output port
    %   RL [num]: intentional load resistance at output port
    %   CL [num]: intentional load capacitance at output port
    %   operation [str]: a string that tells us whether we are adding or
    %       subtracting voltages at this junction. if operation = "+", we
    %       are 
    %   PDK [str]: name of PDK used to size this system
    
    % Outputs:
    %   sizing_chart [struct]: sizing chart for the voltage summer
    %       topology [str]: name of hardware topology used to calculate param.
    %       Av1 [num]: voltage gain from input 1 to output
    %       Av2 [num]: voltage gain from input 2 to output
    %       BW [num]: pole in the response of Av1 & Av2 (may not exist)
    %       fz1 [num]: zero in the response of Av1 (may not exist)
    %       fz2 [num]: zero in the response of Av2 (may not exist)
    %       Rin1 [num]: input resistance of port 1
    %       Rin2 [num]: input resistance of port 2
    %       Rout [num]: output resistance
    %       Cin1 [num]: input capacitance of port 1
    %       Cin2 [num]: input capacitance of port 2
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

    if (R1 == Inf) && (C1 == 0)
        % port 1 is an open circuit
        error('ERROR: Input port 1 sees an open circuit! No sizing possible.');
    elseif (R2 == Inf) && (C2 == 0)
        % port 2 is an open circuit
        error('ERROR: Input port 2 sees an open circuit! No sizing possible.');
    else
        if (RL == Inf) && (CL == 0)
            topology = "RC adder";
        else
            topology = "loaded RC adder";
        end

        % check that all R's are within bound (allow Inf values)
        if any(~isinf([R1, R2, RL]) & ([R1, R2, RL] > Rmax)) || any([R1, R2, RL] < Rmin)
            error("Resistor is out of range! Pick a value between %sOhm and %sOhm.", num2spectre(Rmin), num2spectre(Rmax));
        end
        % check that all C's are within bound (allow 0 values)
        if any(~([C1, C2, CL] == 0) & ([C1, C2, CL] < Cmin)) || any([C1, C2, CL] > Cmax)
            error("Capacitor is out of range! Pick a value between %sF and %sF.", num2spectre(Cmin), num2spectre(Cmax));
        end
        
        % calculate input impedance at port 1
        Req = 1/((1/R2) + (1/RL));
        if (Req == Inf)
            Rin1 = R1;
        else
            Rin1 = Req + R1;
        end
        Ceq = C2 + CL;
        if (Ceq == 0)
            Cin1 = C1;
        else
            Cin1 = 1/((1/C1) + (1/Ceq));
        end

        % calculate input impedance at port 2
        if matches(operation, "+")
            % shunt-mixing
            Rin2 = R2;
            Cin2 = C2;
        else
            % series-mixing
            Rin2 = R1 + R2;
            Cin2 = 1/((1/C1) + (1/C2));
        end

        % calculate output impedances
        Rout = 1/((1/R1) + (1/R2) + (1/RL));
        Cout = C1 + C2 + CL;

        % calculate Av1 & Av2
        if (Rout == Inf)
            % capacitive divider case

            % calculate gain
            Av1 = C1/(C1 + C2 + CL);
            Av2 = C2/(C1 + C2 + CL);
            
            % calculate poles & zeros
            fz1 = Inf; fz2 = Inf; BW = Inf;
        else
            % finite resistance cases

            % calculate zeros & gains
            fz1 = 1/R1/C1/2/pi;
            if fz1 == 0
                % represent the constant multiplicant with Av1
                Av1 = C1*Rout;
            else
                Av1 = Rout/R1;
            end
            fz2 = 1/R2/C2/2/pi;
            if fz2 == 0
                % represent the constant multiplicant with Av2
                Av2 = C2*Rout;
            else
                Av2 = Rout/R2;
            end

            % calculate bandwidth
            BW = 1/Rout/Cout/2/pi;
        end

        % set polarity of sum operation
        if matches(operation, "-")
            Av2 = -Av2;
        end
    end

    % fill out sizing chart
    sizing_chart = struct('topology', topology, 'Av1', Av1, 'Av2', Av2, 'BW', BW, 'fz1', fz1, 'fz2', fz2, ...
        'Rin1', Rin1, 'Rin2', Rin2, 'Rout', Rout, 'Cin1', Cin1, 'Cin2', Cin2, 'Cout', Cout, 'VOH', Inf, 'VOL', -Inf);
end
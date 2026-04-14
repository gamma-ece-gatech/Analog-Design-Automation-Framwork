function Zout = eval_parallel(Zp_array)
    % This function evaluates the parallel combination of all values in
    % Zp_array. 

    % Any infinite instances are ignored
    % Any zero instances send Zout to 0. 
    Yout = 0;
    for Zp = Zp_array
        Yout = Yout + 1/Zp;
    end

    % evaluate final combined impedance
    Zout = 1/Yout;
end
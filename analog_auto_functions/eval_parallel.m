function Zout = eval_parallel(Zp_array)
    % This function evaluates the parallel combination of all values in
    % Zp_array. 

    % Any infinite instances are ignored

    % Any zero instances send Zout to 0. 

    Zcount = length(Zp_array);
    Yout = 0;
    for i = 1:1:Zcount
        Yout = Yout + 1/Zp_array(i);
    end

    % evaluate final combined impedance
    Zout = 1/Yout;
end
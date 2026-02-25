function tsmc_finisher(netlist)
    % This function finishes the netlisting for TSMC process nodes. The
    % TSMC model for nch/pch involves more complex parameters that would
    % bog down the original netlisting scripts. 

    % NOTE: Assume multi = 1 for all devices. Future updates required here.

    % Inputs:
    %   netlist [str]: path to netlist we wish to finish

    % generate temporary netlist for copying
    temp_netlist = strrep(netlist, ".scs", "_temp.scs");
    fid_new = fopen(temp_netlist, 'wt+');
    fid_old  = fopen(netlist, 'r');

    % copy netlist --> new netlist
    % modify all lines containing MOSFETs 
    while true
        tline = fgetl(fid_old);
        if ~ischar(tline)
            break
        end

        % detect lines containing mosfets
        [nch, pch] = get_models_PDK("TSMC_65nmLP_lvt");
        if contains(tline, nch) || contains (tline, pch)
            % extract w= and l= using regular expressions
            Wcell = regexp(tline, 'w=([^\s]+)', 'tokens', 'once');
            Lcell = regexp(tline, 'l=([^\s]+)', 'tokens', 'once');
            Wi = Wcell{1}; Li = Lcell{1};

            % finish with rest of the expression // m = 1**
            tline = tline + " multi=1 nf=1 sd=200n \ ";
            fprintf(fid_new, '%s\n', tline);
            fprintf(fid_new, '\t\tad=((1-int(1/2)*2)*(1.75e-07+((1-1)*2e-07)/2+0)+(1+1-int((1+1)/2)*2)*((1/2)*2e-07))*%s \\\n', Wi);
            fprintf(fid_new, '\t\tas=((1-int(1/2)*2)*(1.75e-07+((1-1)*2e-07)/2+0)+(1+1-int((1+1)/2)*2)*(1.75e-07+1.75e-07+(1/2-1)*2e-07+0+0))*%s \\\n', Wi);
            fprintf(fid_new, '\t\tpd=(1-int(1/2)*2)*((1.75e-07+((1-1)*2e-07)/2+0)*2+(1+1)*%s)+(1+1-int((1+1)/2)*2)*(((1/2)*2e-07)*2+1*%s) \\\n', Wi, Wi);
            fprintf(fid_new, '\t\tps=(1-int(1/2)*2)*((1.75e-07+((1-1)*2e-07)/2+0)*2+(1+1)*%s)+(1+1-int((1+1)/2)*2)*((1.75e-07+1.75e-07+(1/2-1)*2e-07+0+0)*2+(1+2)*%s) \\\n', Wi, Wi);
            fprintf(fid_new, '\t\tnrd=(1-int(1/2)*2)*(1e-07*1e-07/(1e-07+1e-07*(1-1))/%s)+(1+1-int((1+1)/2)*2)*(1e-07/1/%s) \\\n', Wi, Wi);
            fprintf(fid_new, '\t\tnrs=(1-int(1/2)*2)*(1e-07*1e-07/(1e-07+1e-07*(1-1))/%s)+(1+1-int((1+1)/2)*2)*(1e-07*1e-07*1e-07/(1e-07*1e-07*(1-2)+1e-07*(1e-07+1e-07))/%s) \\\n', Wi, Wi);
            fprintf(fid_new, '\t\tsa=1/(0.0+1.0/(1.75e-07+(0.5*%s)+0*(2e-07+%s)))-(0.5*%s) \\\n', Li, Li, Li);
            fprintf(fid_new, '\t\tsb=1/(0.0+1.0/(1.75e-07+(0.5*%s)+0*(2e-07+%s)))-(0.5*%s) sca=0 \\\n', Li, Li, Li);
            fprintf(fid_new, '\t\tscb=0 scc=0 sigma=1\n');
        else
            % copy over every line
            fprintf(fid_new, '%s\n', tline);
        end
    end
    fclose('all');

    % replace previous netlist with new netlist
    delete(netlist);
    movefile(temp_netlist, netlist);
end
function [tpp, tpm] = post_extract_tp(textfile_in_rise, textfile_in_fall, textfile_out_rise, textfile_out_fall)
    % Extract rising and falling propagation delays given the rising and
    % falling times of an input and output signal. 

    % Inputs:
    %   textfile_in_rise [str]: path to .txt file storing input rising times
    %   textfile_in_fall [str]: path to .txt file storing input falling times
    %   textfile_out_rise [str]: path to .txt file storing output rising times
    %   textfile_out_fall [str]: path to .txt file storing output falling times

    % Outputs:
    %   tpp [num array]: rising propagation times (s)
    %   tpm [num array]: falling propagation times (s)

    % open textfile and extract strings
    in_rise = post_extract_crossings(textfile_in_rise);
    in_fall = post_extract_crossings(textfile_in_fall);
    out_rise = post_extract_crossings(textfile_out_rise);
    out_fall = post_extract_crossings(textfile_out_fall);

    if length(in_rise) < length(out_rise)
        tpp = out_rise - vertcat(0, in_rise);
    else
        tpp = out_rise - in_rise;
    end
    if length(in_fall) < length(out_fall)
        tpm = out_falle - vertcat(0, in_fall);
    else
        tpm = out_fall - in_fall;
    end
end
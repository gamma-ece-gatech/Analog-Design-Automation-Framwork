classdef SumFBClass < SumClass
    % This is a subclass of SumClass that adds feedback capabilities.
    % Additionally defines:
    %   1) loop gain of feedback loop

    properties (Hidden = true)
        loopgain {mustBeNumeric} = []
    end

    properties
        % sumblk string; used to add extra inputs
        expression {mustBeText} = ""
    end

    methods     
        %% CLASS CONSTRUCTOR
        function sum = SumFBClass(unique_name, sum_tf, operation, sys_path)
            % sum_tf depends on inputs/outputs of summer block: needs to be
            % constructed in sumblk_route()
            sum@SumClass(unique_name, sum_tf, operation, sys_path);
        end

        %% GET IMPEDANCES --> to be used in routing functions
        function loading_Rin = get_Rin(obj, in_num)
            % get Rin from the input node of this cell
            loading_Rin = obj.Rin(in_num);

            % if this cell is in a feedback loop(s), divide the impedance
            % by the feedback loop's (1 - loop_gain)
            loop_num = length(obj.feedback_sumblks.sumblk);
            for j = 1:1:loop_num
                loop_gain = obj.feedback_sumblks.loopgain(j);
                mixing_type = obj.feedback_sumblks.mixing_type(j);
                if matches(mixing_type, "series")
                    % if we are series-mixing something at this port
                    loading_Rin = loading_Rin*(1 - loop_gain);
                else
                    loading_Rin = loading_Rin/(1 - loop_gain);
                end
                if (loading_Rin < 0)
                    error('ERROR: Negative resistance! %s''s closed-loop Rin is calculated to be %0.3e ohms!\n', obj.unique_name, loading_Rin);
                end
            end
        end

        function loading_Rout = get_Rout(obj, ~)
            % get Rout from the output node of this cell
            loading_Rout = obj.Rout;
            
            % the output port is always affected by this sumblk's own
            % feedback loop (if it exists)
            if ~isempty(obj.loopgain)
                % this is the mixing point for this class!
                for i = 1:1:length(obj.loopgain)
                    if matches(obj.operation{i}, "+")
                        loading_Rout = loading_Rout/(1 - obj.loopgain(i));
                    else
                        loading_Rout = loading_Rout*(1 - obj.loopgain(i));
                    end
                end
                if (loading_Rout < 0)
                    error('ERROR: Negative resistance! %s''s closed-loop Rout is calculated to be %0.3e ohms!\n', obj.unique_name, loading_Rout);
                end
            end

            % consider all other external feedback loops due to other sums
            loop_num = length(obj.feedback_sumblks.sumblk);
            for j = 1:1:loop_num
                loop_gain = obj.feedback_sumblks.loopgain(j);
                loading_Rout = loading_Rout/(1 - loop_gain);
                if (loading_Rout < 0)
                    error('ERROR: Negative resistance! %s''s closed-loop Rout is calculated to be %0.3e ohms!\n', obj.unique_name, loading_Rout);
                end
            end
        end

        function loading_Cin = get_Cin(obj, in_num)
            % get Rin from the input node of this cell
            loading_Cin = obj.Cin(in_num);

            % if this cell is in a feedback loop(s), divide the impedance
            % by the feedback loop's (1 - loop_gain)
            loop_num = length(obj.feedback_sumblks.sumblk);
            for j = 1:1:loop_num
                % fb_sumblk = obj.feedback_sumblks.sumblk{j};
                loop_gain = obj.feedback_sumblks.loopgain(j);
                mixing_type = obj.feedback_sumblks.mixing_type{j};
                if matches(mixing_type, "series")
                    % if we are series-mixing at this port
                    loading_Cin = loading_Cin/(1 - loop_gain);
                else
                    loading_Cin = loading_Cin*(1 - loop_gain);
                end
                if (loading_Cin < 0)
                    error('ERROR: Negative capacitance! %s''s closed-loop Cin is calculated to be %0.3e F!\n', obj.unique_name, loading_Cin);
                end
            end
        end

        function loading_Cout = get_Cout(obj, ~)
            % get Cout from the output node of this cell
            loading_Cout = obj.Cout;
            
            % the output port is always affected by this sumblk's own
            % feedback loop (if it exists)
            if ~isempty(obj.loopgain)
                % this is the mixing point for this class!
                for i = 1:1:length(obj.loopgain)
                    if matches(obj.operation{i}, "+")
                        loading_Cout = loading_Cout*(1 - obj.loopgain(i));
                    else
                        loading_Cout = loading_Cout/(1 - obj.loopgain(i));
                    end
                end
                if (loading_Cout < 0)
                    error('ERROR: Negative capacitance! %s''s closed-loop Cout is calculated to be %0.3e F!\n', obj.unique_name, loading_Cout);
                end
            end

            % consider all other external feedback loops due to other sums
            loop_num = length(obj.feedback_sumblks.sumblk);
            for j = 1:1:loop_num
                loop_gain = obj.feedback_sumblks.loopgain(j);
                loading_Cout = loading_Cout*(1 - loop_gain);
                if (loading_Cout < 0)
                    error('ERROR: Negative capacitance! %s''s closed-loop Cout is calculated to be %0.3e F!\n', obj.unique_name, loading_Cout);
                end
            end
        end
    end
end
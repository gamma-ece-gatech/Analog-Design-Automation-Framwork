classdef SCOTAEquivalent < handle
    % Behavioral OTA abstraction for switched-capacitor phi2 analysis.
    %
    % This object carries the OTA transfer function and scalar summaries
    % that SC shells need for charge-conservation endpoints, loop-gain
    % estimates, and settling analysis.

    properties
        name string = "sc_ota_eq"
        tf_ota
        dc_gain {mustBeNumeric} = Inf
        vocm {mustBeNumeric} = 0
        description string = "ota equivalent"
        source_blocks = {}
        chart = struct()
    end

    methods
        function obj = SCOTAEquivalent(name, tf_ota, vocm, description, source_blocks)
            if nargin < 1 || isempty(name)
                name = "sc_ota_eq";
            end
            if nargin < 2 || isempty(tf_ota)
                tf_ota = tf(1);
            end
            if nargin < 3 || isempty(vocm)
                vocm = 0;
            end
            if nargin < 4 || isempty(description)
                description = "ota equivalent";
            end
            if nargin < 5 || isempty(source_blocks)
                source_blocks = {};
            end

            obj.name = string(name);
            obj.tf_ota = minreal(tf_ota, 1e-9);
            obj.vocm = vocm;
            obj.description = string(description);
            obj.source_blocks = source_blocks;
            obj.dc_gain = dcgain(obj.tf_ota);
            obj.chart = struct( ...
                'topology', "sc ota equivalent", ...
                'description', obj.description, ...
                'dc_gain', obj.dc_gain);
        end

        function A = get_tf(obj)
            A = obj.tf_ota;
        end

        function A0 = get_dc_gain(obj)
            A0 = obj.dc_gain;
        end

        function p = get_poles(obj)
            p = pole(obj.tf_ota);
        end

        function z = get_zeros(obj)
            z = zero(obj.tf_ota);
        end
    end

    methods (Static)
        function obj = from_ideal_gm(gm_obj, vocm)
            if nargin < 2 || isempty(vocm)
                vocm = 0;
            end
            if ~isa(gm_obj, "IdealGmClass")
                error("SCOTAEquivalent:invalidSource", ...
                    "from_ideal_gm expects an IdealGmClass object.");
            end

            tf_ota = minreal(series(gm_obj.tf, tf(gm_obj.Rout_ideal)), 1e-9);
            obj = SCOTAEquivalent( ...
                gm_obj.unique_name + "_eq", ...
                tf_ota, ...
                vocm, ...
                "IdealGmClass equivalent", ...
                {gm_obj});
            obj.chart = gm_obj.chart;
            obj.chart.sc_ota_equivalent = true;
            obj.chart.dc_gain = obj.dc_gain;
        end
    end
end

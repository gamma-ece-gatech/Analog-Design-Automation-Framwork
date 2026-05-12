function spec = import_simulink_softcell_sketch(model_name, output_script)
%IMPORT_SIMULINK_SOFTCELL_SKETCH Import a sketch-first Simulink model.
%   SPEC = IMPORT_SIMULINK_SOFTCELL_SKETCH(MODEL_NAME) reads a top-level
%   Simulink sketch that uses soft-cell library blocks and returns a
%   normalized design spec struct.
%
%   SPEC = IMPORT_SIMULINK_SOFTCELL_SKETCH(MODEL_NAME, OUTPUT_SCRIPT)
%   additionally writes a MATLAB script scaffold that recreates the sketch
%   intent using the existing script-first flow.
%
%   This helper is intentionally conservative:
%   - it treats the sketch as a topology and parameter seed
%   - it emits TODO placeholders for block specs that cannot be inferred
%   - it only auto-generates routing calls when the sketch is a simple
%     single chain

    narginchk(1, 2);

    model_name = string(model_name);
    if nargin < 2
        output_script = "";
    else
        output_script = string(output_script);
    end

    if ~bdIsLoaded(model_name)
        load_system(model_name);
    end

    spec = extract_softcell_graph(model_name);

    if strlength(output_script) > 0
        generate_m_script_from_spec(spec, output_script);
        spec.generated_script = output_script;
    else
        spec.generated_script = "";
    end
end

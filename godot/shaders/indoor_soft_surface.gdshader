shader_type spatial;

render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec4 albedo_tint : source_color = vec4(0.72, 0.53, 0.34, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.82;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float micro_scale : hint_range(0.1, 40.0) = 9.0;
uniform float micro_strength : hint_range(0.0, 0.12) = 0.025;
uniform vec3 micro_axis = vec3(1.0, 0.0, 0.0);
uniform bool wood_planks = false;
uniform float evening = 0.0;

varying vec3 world_position;

void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    float grain_a = sin(dot(world_position, micro_axis) * micro_scale);
    float grain_b = sin(dot(world_position, vec3(micro_axis.z, micro_axis.x, micro_axis.y)) * micro_scale * 1.73);
    float grain = (grain_a * 0.62 + grain_b * 0.38) * micro_strength;
    vec3 softened_albedo = albedo_tint.rgb * (1.0 + grain);
    if (wood_planks) {
        vec2 boards = world_position.xz / vec2(1.48, 0.21);
        boards.x += mod(floor(boards.y), 3.0) / 3.0;
        vec2 board_id = floor(boards);
        vec2 edge = min(fract(boards), 1.0 - fract(boards));
        float groove = smoothstep(0.0, 0.005 + fwidth(boards.x), edge.x)
            * smoothstep(0.0, 0.014 + fwidth(boards.y), edge.y);
        float variation = fract(sin(dot(board_id, vec2(39.346, 11.135))) * 4375.71);
        softened_albedo *= mix(0.91, 1.10, variation) * mix(0.78, 1.0, groove);
    }

    // The wall and floor meet in a narrow, cool contact shadow.
    float corner = max(abs(world_position.x) - 2.9, abs(world_position.z) - 2.4);
    float edge = wood_planks ? -corner : min(world_position.y, 2.76 - world_position.y);
    softened_albedo *= mix(vec3(0.64, 0.60, 0.70), vec3(1.0), smoothstep(0.0, 0.38, edge));
    vec3 window_delta = (world_position - vec3(0.0, 1.65, -2.4)) * vec3(0.69, 1.02, 1.7);
    EMISSION = vec3(1.0, 0.33, 0.12) * evening * 0.37 * exp(-dot(window_delta, window_delta));
    ALBEDO = softened_albedo;
    ROUGHNESS = roughness;
    METALLIC = metallic;
}

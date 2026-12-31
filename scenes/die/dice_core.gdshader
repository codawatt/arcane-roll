shader_type spatial;
render_mode unshaded;
// Molten gold: the core of a die, seen through its numbers. The walls of the cuts use the
// same shader: they are stone at the rim and catch more light the deeper they go.

#include "dice_glow.gdshaderinc"

uniform bool is_wall = false;
uniform vec3 wall_stone : source_color = vec3(0.10, 0.06, 0.13);
uniform int result_index = -1;  // Position of the result in the die's list of values.

varying vec3 place;
varying vec3 toward_eye;
varying flat float value_index;

void vertex() {
	place = VERTEX;
	value_index = UV2.x;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	toward_eye = eye - VERTEX;
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(cell), hash(cell + vec3(1, 0, 0)), f.x),
			mix(hash(cell + vec3(0, 1, 0)), hash(cell + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(cell + vec3(0, 0, 1)), hash(cell + vec3(1, 0, 1)), f.x),
			mix(hash(cell + vec3(0, 1, 1)), hash(cell + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// The number itself takes the colors of the rainbow while it passes.
vec3 tinted(vec3 fire, float is_result) {
	float off = from_band(dot(place, sweep_axis));
	vec3 colors = spectrum(0.40 + off * 0.36) * 0.75 + 0.25;
	return mix(fire, colors, rainbow * is_result * exp(-off * off * 0.7));
}

void fragment() {
	float is_result = 1.0 - step(0.5, abs(value_index - float(result_index)));
	float glow = chosen_glow(is_result);
	if (is_wall) {
		float depth = UV2.y;
		float grain = noise(place * 46.0);
		vec3 fire = mix(gold_deep * 0.8, gold, smoothstep(0.30, 1.0, depth));
		ALBEDO = mix(wall_stone, tinted(cooled(fire, is_result), is_result) * glow, smoothstep(0.10, 0.70, depth + 0.26 * (grain - 0.5)));
	} else {
		// Two layers of slow currents, the second one deeper: the gold gets depth.
		vec3 inward = -normalize(toward_eye);
		vec3 drift = vec3(0.0, -TIME * 0.10, TIME * 0.06);
		float upper = noise(place * 9.0 + drift) * 0.65 + noise(place * 21.0 - drift * 1.7) * 0.35;
		float lower = noise((place + inward * 0.10) * 7.0 - drift * 0.8);
		float heat = clamp(0.25 + 0.75 * (0.55 * upper + 0.65 * lower), 0.0, 1.0);
		vec3 fire = mix(gold_deep, gold, smoothstep(0.30, 0.62, heat));
		fire = mix(fire, gold_hot, smoothstep(0.60, 0.88, heat));
		ALBEDO = tinted(cooled(fire, is_result), is_result) * glow * 1.08;
	}
}

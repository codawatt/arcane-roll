shader_type spatial;
// The stone of a die. Its three textures are made together with the model (art/dice).
// After a roll a band of light runs over the result face, and its runes stay lit.

#include "dice_glow.gdshaderinc"

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
// Direction of the surface in the die's own axes, so no tangents are needed.
uniform sampler2D normal_map : hint_default_black, filter_linear_mipmap_anisotropic;
uniform sampler2D mask_map : hint_default_black, filter_linear_mipmap_anisotropic;  // Roughness, light spill, engraving.

uniform vec3 rim_color : source_color = vec3(0.55, 0.42, 1.0);
uniform float rim_strength = 0.5;

// The face that shines. Every part of the stone knows the number of its face (UV2).
uniform vec3 face_direction = vec3(0.0, 1.0, 0.0);
uniform float shown_face = -1.0;
// On a D4 the result number stands on three faces, around the corner in this direction.
uniform bool reads_corner = false;
uniform vec3 corner_direction = vec3(0.0, 1.0, 0.0);
uniform vec2 corner_range = vec2(0.10, 0.20);  // Where the corner begins, from the center.
// True while a second band passes over runes that are lit already.
uniform bool all_runes = false;

varying vec3 place;
varying flat float face_number;

void vertex() {
	place = VERTEX;
	face_number = UV2.x;
}

void fragment() {
	vec3 own_normal = normalize(texture(normal_map, UV).xyz * 2.0 - 1.0);
	vec3 mask = texture(mask_map, UV).rgb;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * own_normal);
	ALBEDO = texture(color_map, UV).rgb;
	ROUGHNESS = mask.r;
	SPECULAR = 0.45;

	float on_face = 1.0 - step(0.5, abs(face_number - shown_face));
	float at_number = on_face;
	float runes_count = on_face;
	if (reads_corner) {
		// The corner wins, not a face: its runes glow on all three sides, fading downward.
		float height = dot(place, corner_direction);
		at_number = smoothstep(corner_range.x, corner_range.y, height);
		runes_count = smoothstep(corner_range.x * 0.2, corner_range.y * 1.8, height);
	}

	vec3 light = cooled(mix(gold_deep, gold, mask.g), at_number) * mask.g * 0.62 * chosen_glow(at_number);

	float along = dot(place, sweep_axis);
	float passed = runes_count * max(smoothstep(0.05, -0.05, along - sweep), float(all_runes));
	float runes = 0.05 * (1.0 - lit) + passed * lit * (0.75 + 0.2 * sin(TIME * 2.2 + along * 7.0));
	vec3 rune_color = mix(gold_deep, gold, 0.55);
	light += mix(rune_color, spectrum(along * 0.55 - TIME * 0.16) * 1.15, rainbow * on_face) * mask.b * runes;

	// The band: broad and soft, with a bright line, and stronger on slopes that face it.
	float off = from_band(along);
	float band = exp(-off * off) + 1.4 * exp(-off * off * 14.0);
	float slope = clamp(0.35 + 2.2 * dot(own_normal - face_direction, sweep_axis), 0.0, 1.6);
	vec3 band_light = band * (gold * 0.16 + gold_hot * (0.55 * slope + 0.9 * mask.b) * 0.5);
	// As a rainbow it runs from violet to red, behind a thin white edge.
	vec3 colors = spectrum(0.40 + off * 0.36) * exp(-off * off * 0.9) * (0.34 + 0.50 * slope + 0.9 * mask.b);
	float edge = exp(-pow((off - 1.15) * 5.5, 2.0));
	light += on_face * mix(band_light, colors + vec3(0.55) * edge * (0.5 + slope), rainbow);

	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	light += rim_color * rim * rim_strength * (0.35 + 0.65 * clamp(NORMAL.y + 0.6, 0.0, 1.0));
	light += spectrum(atan(NORMAL.y, NORMAL.x) / TAU + TIME * 0.25) * rim * rainbow * 0.8;
	EMISSION = light;
}

// The gold inside the dice. Shared by the stone (light around the cuts) and by the cuts.

uniform vec3 gold_deep : source_color = vec3(0.86, 0.30, 0.03);
uniform vec3 gold : source_color = vec3(1.0, 0.66, 0.16);
uniform vec3 gold_hot : source_color = vec3(1.0, 0.93, 0.66);

// 0 = nothing chosen, 1 = the result stands out and the other numbers fade.
uniform float lit : hint_range(0.0, 1.0) = 0.0;
// The best result: how much the shine is a rainbow instead of gold.
uniform float rainbow : hint_range(0.0, 1.0) = 0.0;
// The band of light that crosses the result face.
uniform vec3 sweep_axis = vec3(0.7, 0.0, -0.7);
uniform float sweep = -9.0;  // Where the band is, along sweep_axis.
uniform float sweep_width = 0.13;
const float RAINBOW_WIDTH = 2.3;  // The rainbow is broader: all its colors need room.
const float FADED = 0.30;
const float RAISED = 1.45;

// Slow, uneven breathing of the core.
float breath() {
	return 0.93 + 0.05 * sin(TIME * 1.7) + 0.03 * sin(TIME * 2.9 + 1.0);
}

// All colors in a circle; 0 and 1 are red.
vec3 spectrum(float turn) {
	return clamp(0.5 + 0.62 * cos(TAU * (turn - vec3(0.0, 0.333, 0.667))), 0.0, 1.0);
}

// Distance to the middle of the band, in widths. Negative = the band has passed.
float from_band(float along) {
	return (along - sweep) / (sweep_width * mix(1.0, RAINBOW_WIDTH, rainbow));
}

// The numbers that do not count cool down to embers.
vec3 cooled(vec3 fire, float is_result) {
	return mix(fire, gold_deep * vec3(1.0, 0.62, 0.7), lit * (1.0 - is_result) * 0.85);
}

float chosen_glow(float is_result) {
	return mix(1.0, mix(FADED, RAISED, is_result), lit) * breath();
}

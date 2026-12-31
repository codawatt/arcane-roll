shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Sparkles that fly out from behind the dice after a best result. Every sparkle is one small
// card in the plane that faces the player. Where it is follows from its age alone, so it
// looks the same at 30, 60 or 120 frames per second.
//
// INSTANCE_CUSTOM: x, y = where it flies to, z = when it starts, w = its place in the tail
// (0 = the sparkle itself) plus a random number below 1.
// COLOR: its color, and its size in a.

uniform float age = 0.0;  // Seconds since the burst.
uniform float swirl = 0.0;  // How far the paths bend around the middle, in radians.
uniform float fading : hint_range(0.0, 1.0) = 1.0;

const float FLASH = 90.0;  // This place in the tail marks the flash of light in the middle.

varying flat vec3 color;
varying flat float power;
varying flat float tail;
varying flat float twist;

vec2 turned(vec2 p, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Shot out fast, slowed down by the air, then sinking a little.
vec2 path(vec2 target, float time, float life) {
	float way = 1.0 - exp(-4.2 * max(time, 0.0) / life);
	vec2 p = turned(target * way, swirl * way);
	p.y -= 0.42 * pow(max(time, 0.0) / life, 2.4);
	return p;
}

void vertex() {
	float chance = fract(INSTANCE_CUSTOM.w);
	tail = floor(INSTANCE_CUSTOM.w);
	color = COLOR.rgb;
	float extent = COLOR.a;
	float time = age - INSTANCE_CUSTOM.z;
	vec2 corner = UV * 2.0 - 1.0;
	vec2 place = vec2(0.0);
	twist = 0.0;
	if (tail >= FLASH) {
		power = smoothstep(0.0, 0.10, time) * (1.0 - smoothstep(0.12, 0.75, time));
		extent *= 0.6 + 0.4 * smoothstep(0.0, 0.5, time);
		twist = time * 0.5;
	} else {
		float life = mix(0.95, 1.45, chance);
		place = path(INSTANCE_CUSTOM.xy, time, life);
		float left = clamp(1.0 - time / life, 0.0, 1.0);
		float twinkle = 0.72 + 0.28 * sin(time * mix(16.0, 30.0, chance) + chance * 40.0);
		power = step(0.0, time) * smoothstep(0.0, 0.45, left);
		power *= tail < 0.5 ? mix(1.0, twinkle, smoothstep(0.25, 0.6, 1.0 - left)) : 0.62 * (1.0 - tail / 11.0);
		extent *= tail < 0.5 ? 0.55 + 0.45 * left : 0.42 * left;
		twist = (chance - 0.5) * 1.4 * time;
	}
	power *= fading;
	VERTEX = vec3(place + corner * extent * step(0.001, power), 0.0);
}

void fragment() {
	vec2 p = turned(UV * 2.0 - 1.0, twist);
	float far = length(p);
	float rim = 1.0 - smoothstep(0.75, 1.0, far);
	vec3 light;
	if (tail >= FLASH) {
		// Soft light with rays in all colors.
		float angle = atan(p.y, p.x);
		float rays = 0.55 + 0.30 * sin(angle * 9.0) + 0.15 * sin(angle * 23.0 + 1.0);
		vec3 hue = clamp(0.5 + 0.62 * cos(TAU * (angle / TAU - vec3(0.0, 0.333, 0.667))), 0.0, 1.0);
		light = mix(vec3(1.0, 0.9, 0.75), hue, smoothstep(0.1, 0.7, far)) * exp(-far * far * 5.5) * rays * 0.6;
	} else if (tail < 0.5) {
		// A star of light: a white heart, four thin points and a halo in its color.
		vec2 q = abs(p);
		float points = exp(-q.x * 26.0) * exp(-q.y * 3.6) + exp(-q.y * 26.0) * exp(-q.x * 3.6);
		float heart = exp(-far * far * 90.0);
		float halo = exp(-far * far * 7.0) * 0.45;
		light = mix(color, vec3(1.0), 0.65) * (points * 0.9 + heart * 1.4) + color * halo;
	} else {
		light = color * exp(-far * far * 7.0);
	}
	ALBEDO = light * power * rim;
	ALPHA = 1.0;
}

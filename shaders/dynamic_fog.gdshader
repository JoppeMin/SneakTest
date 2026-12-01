// Dynamic volumetric smoke layer.
//
// Rendered as a FogVolume and driven by uniforms from main.gd. The fog slowly
// drifts, and a local swirl is added around `disturb_point` (the player, or a
// gun muzzle) scaled by `disturb_amount`, so movement and gunfire visibly
// stir the smoke. Kept to two cheap value-noise lookups for performance.

shader_type fog;

uniform vec3 albedo_color : source_color = vec3(0.42, 0.46, 0.50);
uniform float base_density = 0.018;
uniform vec3 disturb_point = vec3(0.0, 0.0, 0.0);
uniform float disturb_radius = 4.0;
uniform float disturb_amount = 0.0;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

void fog() {
	vec3 p = WORLD_POSITION;

	// Slow ambient drift.
	float drift = value_noise(p * 0.30 + vec3(TIME * 0.05, TIME * 0.015, TIME * 0.04));
	float density = base_density * (0.35 + 1.10 * drift);

	// Local swirl around the disturbance (player movement / muzzle flash).
	float d = distance(p, disturb_point);
	float falloff = smoothstep(disturb_radius, 0.0, d);
	float swirl = value_noise(p * 2.0 + vec3(TIME * 1.3, TIME * 0.35, -TIME * 1.1));
	density += swirl * disturb_amount * falloff * 0.16;

	DENSITY = density;
	ALBEDO = albedo_color;
}

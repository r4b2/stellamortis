shader_type spatial;
// Water (M45, WaterView): flat facets that rise and fall slowly (the shell's vertices move along
// the realm's radius by time and place, so neighbouring facets stay joined), a dark palette
// color, a pale rim where the ground comes close under the surface (depth fade), and the sky as
// its only reflection (the environment's radiance; no screen-space refraction). docs/STYLE.md:
// water is one of the few transparent things.
render_mode blend_mix, cull_disabled, depth_draw_opaque;

uniform vec3 water_color : source_color = vec3(0.09, 0.12, 0.13);
uniform vec3 rim_color : source_color = vec3(0.42, 0.45, 0.43);
uniform float roughness = 0.12;
// Meters of water over the ground where the rim ends, and where the water is at its darkest.
uniform float rim_depth = 0.35;
uniform float clear_depth = 1.6;
uniform float wave_height = 0.04;
uniform float wave_speed = 0.6;
// M61 slag: an emission that glows through cracks in a dark crust (0: water, no glow).
uniform vec3 glow_color : source_color = vec3(1.0, 0.35, 0.1);
uniform float glow = 0.0;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

void vertex() {
	// Model space is centered on the realm: the vertex's own direction is its up.
	vec3 up = normalize(VERTEX);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(TIME * wave_speed + dot(world, vec3(0.31, 0.17, 0.23)))
		+ 0.6 * sin(TIME * wave_speed * 1.7 + dot(world, vec3(-0.19, 0.29, 0.37)));
	VERTEX += up * wave * wave_height;
}

void fragment() {
	// Flat facets: the normal of the triangle, facing the camera.
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 ground = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float under = VERTEX.z - ground.z / ground.w;
	float rim = 1.0 - smoothstep(0.0, rim_depth, under);
	ALBEDO = mix(water_color, rim_color, rim * 0.6);
	ALPHA = mix(0.55, 0.94, smoothstep(0.0, clear_depth, under));
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
	if (glow > 0.0) {
		// Slag is opaque: cracks of glow that crawl slowly over the crust, brightest at the rim.
		vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float crack = sin(world.x * 0.9 + TIME * 0.3) * sin(world.z * 0.8 - TIME * 0.25)
			+ 0.5 * sin(dot(world, vec3(0.37, 0.21, -0.43)) * 2.1 + TIME * 0.4);
		float hot = smoothstep(0.35, 0.95, crack) + rim * 0.8;
		ALPHA = 1.0;
		EMISSION = glow_color * glow * clamp(hot, 0.15, 1.0);
	}
}

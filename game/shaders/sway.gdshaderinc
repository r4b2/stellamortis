// Wind sway and bending (M45), shared by flat.gdshader and flat_burn.gdshader. UV.x is the
// vertex's sway weight from MeshKit.sway (0 = still; kinds without UVs read 0). The wind comes
// from the global uniforms WeatherView writes: `wind` (0 to 1) and `wind_dir` (world space, in
// the player's tangent plane). MultiMesh instances have no own uniforms, so the gust's phase
// comes from the instance's world position: a gust runs along the wind.
// `benders` (GameClient): up to four bodies near the camera as columns, xyz position, w radius
// (0 = unused); low swaying parts (grass, ferns, bushes) lean away from them.

global uniform float wind;
global uniform vec3 wind_dir;
global uniform mat4 benders;

// Meters a weight-1 vertex moves at full wind, plus this much per meter of height in the model.
uniform float sway_base = 0.1;
uniform float sway_height = 0.025;
uniform float sway_speed = 1.2;
// Meters a blade leans away from a body; only parts lower than bend_below (model meters) bend.
uniform float bend_reach = 0.35;
uniform float bend_below = 2.0;

void sway_vertex(inout vec3 vertex, float weight, mat4 model) {
	if (weight <= 0.0) {
		return;
	}
	vec3 origin = model[3].xyz;
	// Waves travel along the wind; the second, faster one is a flutter of its own per instance.
	float travel = dot(origin, wind_dir) * 0.12;
	float gust = 0.6 + 0.4 * sin(TIME * sway_speed - travel);
	float flutter = 0.25 * sin(TIME * sway_speed * 2.7 + dot(origin, vec3(1.3, 0.7, 1.1)));
	float reach = weight * wind * (sway_base + sway_height * max(vertex.y, 0.0));
	vec3 push = wind_dir * reach * (gust + flutter);
	if (vertex.y < bend_below) {
		vec3 world = (model * vec4(vertex, 1.0)).xyz;
		vec3 up = normalize(model[1].xyz);
		for (int i = 0; i < 4; i++) {
			vec4 body = benders[i];
			if (body.w <= 0.0) {
				continue;
			}
			vec3 away = world - body.xyz;
			away -= up * dot(away, up);
			float dist = length(away);
			float near = 1.0 - smoothstep(body.w * 0.3, body.w, dist);
			if (near > 0.0 && dist > 0.001) {
				push += (away / dist - up * 0.4) * near * weight * bend_reach;
			}
		}
	}
	vertex += inverse(mat3(model)) * push;
}

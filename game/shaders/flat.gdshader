shader_type spatial;
// The one shader of every generated model (docs/STYLE.md section 2, M36): vertex color is the
// albedo, the color's alpha is the roughness. No ALPHA is written, so the alpha channel is never
// transparency (the render mode stays opaque). Flat normals come from the mesh (unshared vertices).
// Vertex colors are authored as sRGB (palette values), the shader converts them.
// Glow stays at zero for all but the meaning roles (a model that glows needs its own copy of the
// material). Wind sway and bending: sway.gdshaderinc (M45). Burn away (deaths) is
// flat_burn.gdshader: a discard in this one cost 5 to 9 % GPU time on every model (M36 task 3,
// docs/PLAN.md section 8).

#include "res://shaders/sway.gdshaderinc"

uniform float glow = 0.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.35, 0.1);
// A faint rim from the lights on the edges of facets (M45 light pass): shapes read at dusk.
uniform float rim = 0.2;

void vertex() {
	sway_vertex(VERTEX, UV.x, MODEL_MATRIX);
}

void fragment() {
	vec3 c = COLOR.rgb;
	vec3 lin = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = lin;
	ROUGHNESS = COLOR.a;
	EMISSION = glow_color * glow;
	RIM = rim;
	RIM_TINT = 0.5;
}

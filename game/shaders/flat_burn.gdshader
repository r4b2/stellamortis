shader_type spatial;
// The one shader of every generated model (docs/STYLE.md section 2, M36): vertex color is the
// albedo, the color's alpha is the roughness. No ALPHA is written, so the alpha channel is never
// transparency (the render mode stays opaque). Flat normals come from the mesh (unshared vertices).
// Vertex colors are authored as sRGB (palette values), the shader converts them.
// This is flat.gdshader plus the burn-away discard, for models that die (M36 task 3: the discard
// costs 5 to 9 % GPU time, so the plain shader has none). Keep the two in step.

#include "res://shaders/sway.gdshaderinc"

uniform float glow = 0.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.35, 0.1);
// A faint rim from the lights on the edges of facets (M45 light pass): shapes read at dusk.
uniform float rim = 0.2;
uniform float burn_amount : hint_range(0.0, 1.0) = 0.0;

varying vec3 local;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	local = VERTEX;
	sway_vertex(VERTEX, UV.x, MODEL_MATRIX);
}

void fragment() {
	if (burn_amount > 0.0 && hash(floor(local * 12.0)) < burn_amount) {
		discard;
	}
	vec3 c = COLOR.rgb;
	vec3 lin = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
	ALBEDO = lin;
	ROUGHNESS = COLOR.a;
	EMISSION = glow_color * glow;
	RIM = rim;
	RIM_TINT = 0.5;
}

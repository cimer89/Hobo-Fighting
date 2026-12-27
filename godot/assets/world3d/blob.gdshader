// Cień pod postacią + pierścień gracza (MultiMesh): koło w xz. Kolor instancji = pierścień, INSTANCE_CUSTOM.x = siła
// cienia (0..1, maleje przy skoku), .y = krycie pierścienia.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

varying vec4 col;
varying vec4 cus;
varying vec2 lp;

void vertex() {
	col = COLOR;
	cus = INSTANCE_CUSTOM;
	lp = VERTEX.xz;
}

void fragment() {
	float d = length(lp);
	float sh = (1.0 - smoothstep(0.2, 0.62, d)) * 0.55 * cus.x;
	float ring = smoothstep(0.66, 0.72, d) * (1.0 - smoothstep(0.86, 0.92, d)) * cus.y;
	vec3 c = mix(vec3(0.05, 0.04, 0.08), col.rgb, step(sh, ring));
	ALBEDO = c;
	ALPHA = max(sh, ring);
}

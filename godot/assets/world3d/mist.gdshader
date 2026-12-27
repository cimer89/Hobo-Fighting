// Mgła przy brzegach planszy: miękkie kłęby (billboardy), powolny dryf. Kolor instancji = barwa+krycie,
// INSTANCE_CUSTOM.x = ziarno (kształt i faza dryfu), .y = szybkość.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform;

varying vec4 col;
varying float seed;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	seed = INSTANCE_CUSTOM.x;
	float t = TIME * INSTANCE_CUSTOM.y;
	o += vec3(sin(t + seed * 6.28) * 0.9, sin(t * 0.7 + seed * 3.0) * 0.12, cos(t * 0.8 + seed * 4.0) * 0.5);
	vec3 w = o + (INV_VIEW_MATRIX[0].xyz * VERTEX.x * 1.6 + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	col = COLOR;
}

float blob(vec2 p, vec2 c, float r) {
	return clamp(1.0 - length(p - c) / r, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV - vec2(0.5);
	float k = fract(seed * 7.13);
	float a = blob(p, vec2(-0.18, 0.04), 0.3 + 0.05 * k);
	a = max(a, blob(p, vec2(0.12, -0.02 + 0.05 * k), 0.34));
	a = max(a, blob(p, vec2(0.0, 0.1), 0.26 + 0.06 * fract(k * 3.0)));
	a = max(a, blob(p, vec2(0.28, 0.08), 0.18));
	a = smoothstep(0.0, 0.7, a);
	ALBEDO = col.rgb;
	ALPHA = a * col.a;
}

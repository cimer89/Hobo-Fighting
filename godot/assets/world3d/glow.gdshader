// Fałszywe światło (latarnie, okna, neon): billboard addytywny z miękkim spadkiem – bez świateł Godota.
// MultiMesh: kolor instancji = barwa i siła (a), INSTANCE_CUSTOM.x = 1 → plama na ziemi (pozioma), .y = faza migotania,
// .z = migotanie (0..1).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform;

varying vec4 col;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 w;
	if (INSTANCE_CUSTOM.x > 0.5) {
		w = o + vec3(VERTEX.x, 0.0, VERTEX.y) * s;
	} else {
		w = o + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	}
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	float fl = 1.0 - INSTANCE_CUSTOM.z * (0.5 + 0.5 * sin(TIME * 9.0 + INSTANCE_CUSTOM.y * 6.28) * sin(TIME * 2.3 + INSTANCE_CUSTOM.y * 3.1));
	col = COLOR;
	col.a *= clamp(fl, 0.0, 1.0);
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = clamp(1.0 - d, 0.0, 1.0);
	a = a * a * (0.6 + 0.4 * a);
	ALBEDO = col.rgb;
	ALPHA = a * col.a;
}

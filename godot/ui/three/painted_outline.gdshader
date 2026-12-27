shader_type spatial;
// Obrys postaci (inverted hull): drugi przebieg materiału painted_toon, stała grubość w pikselach ekranu.
// Tani na GL Compatibility (1 dodatkowy draw call na siatkę, bez post-processu).
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, ambient_light_disabled, fog_disabled;

uniform vec4 line_col : source_color = vec4(0.16, 0.09, 0.07, 1.0);
uniform vec4 team_col : source_color = vec4(1.0);
uniform float team_k : hint_range(0.0, 1.0) = 0.0;
uniform float width_px : hint_range(0.0, 8.0) = 1.6;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float screen_h = 1440.0;   // wysokość viewportu w px (Char3D ustawia; VIEWPORT_SIZE w vertex() na GLES3 bywa 0)
uniform vec4 flash = vec4(1.0, 1.0, 1.0, 0.0);

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int idx = i.x + i.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

uniform float push_m = 0.06;   // odsunięcie obrysu od kamery (głębokość) – cienkie płaty płaszcza nie przebijają

void vertex() {
	// Na GL Compatibility skórowanie działa po vertex(): przesuwamy VERTEX wzdłuż NORMAL (nie piszemy POSITION),
	// szerokość w pikselach przeliczona na metry na tej głębokości.
	float depth = max(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.05);
	bool ortho = PROJECTION_MATRIX[3][3] > 0.5;
	float px = (ortho ? 2.0 : 2.0 * depth) / (PROJECTION_MATRIX[1][1] * max(screen_h, 1.0));
	float sc = length(MODEL_MATRIX[1].xyz);
	VERTEX += normalize(NORMAL) * width_px * px / max(sc, 1e-4);
}

void fragment() {
	if (width_px < 0.01 || (fade < 0.999 && fade <= bayer4(FRAGCOORD.xy))) {
		discard;
	}
	// głębokość odsunięta wzdłuż promienia: obrys nigdy nie przykrywa przedniej powierzchni cienkich elementów
	vec3 v = VERTEX + normalize(VERTEX) * push_m;
	vec4 cp = PROJECTION_MATRIX * vec4(v, 1.0);
	DEPTH = cp.z / cp.w * 0.5 + 0.5;
	vec3 c = mix(line_col.rgb, team_col.rgb * 0.8, team_k);
	ALBEDO = mix(c, flash.rgb, flash.a * 0.6);
}

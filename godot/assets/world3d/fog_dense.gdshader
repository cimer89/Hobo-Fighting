// Gęsta mgła trybu MGŁA nad planszą: kilka poziomych warstw (jedna siatka = 1 draw call), kłęby z tekstury szumu
// dryfujące w różnych kierunkach i tempach (paralaksa warstw daje „kłębienie się” bez billboardów i post-processu).
// Maska planszy liczona w punkcie bruku „za” fragmentem (przedłużenie promienia kamery do y = 0) – wszystkie warstwy
// zakrywają dokładnie te same pola na ekranie. Dziury: clear_pts[i] = (x, z, promień, siła 0..1) – widoczne postacie
// (elipsa wydłużona od kamery: sylwetka zasłania bruk za sobą) i odsłonięte pola. COLOR.r siatki = numer warstwy 0..1.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform float board_r = 6.0;
uniform vec4 fog_lo : source_color = vec4(0.36, 0.39, 0.52, 1.0);
uniform vec4 fog_hi : source_color = vec4(0.88, 0.90, 0.97, 1.0);
uniform float density = 0.5;
uniform int clear_n = 0;
uniform vec4 clear_pts[32];
uniform float shift = 0.75;      // środek dziury postaci przesunięty od kamery (sylwetka nad polem)

varying vec3 wp;
varying float layer;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	layer = COLOR.r;
}

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;   // bezszwowy szum (Board3D) – tańszy niż sin-hash

float tnoise(vec2 p) {
	return texture(noise_tex, p * 0.25).r;
}

void fragment() {
	vec3 rd = wp - CAMERA_POSITION_WORLD;
	vec2 g = wp.xz + rd.xz * (wp.y / max(-rd.y, 0.001));   // punkt bruku za fragmentem
	float tm = TIME * (0.07 + 0.06 * layer);
	vec2 q = wp.xz * (0.42 - 0.14 * layer) + vec2(layer * 13.7, layer * 5.1);
	float n = tnoise(q + vec2(tm, tm * 0.6)) * 0.62 + tnoise(q * 2.4 + vec2(-tm * 1.7, tm * 0.9)) * 0.38;
	n = smoothstep(0.18, 0.82, n);   // wyraźniejsze kłęby (więcej kontrastu gęsto / rzadko)
	float edge = length(g) + (n - 0.5) * 1.4;
	float mask = 1.0 - smoothstep(board_r - 0.8, board_r + 0.9, edge);
	float hole = 1.0;
	for (int i = 0; i < 32; i++) {
		if (i >= clear_n) {
			break;
		}
		vec4 c = clear_pts[i];
		vec2 d = g - c.xy;
		d.y = (d.y + shift * step(1.0, c.z)) / mix(1.0, 1.7, step(1.0, c.z));
		float k = smoothstep(c.z * 0.5, c.z * 1.05, length(d) + (n - 0.5) * 0.4);
		hole = min(hole, mix(1.0, k, c.w));
	}
	float a = density * (0.45 + 0.85 * n) * mask * hole;
	ALBEDO = mix(fog_lo.rgb, fog_hi.rgb, smoothstep(0.25, 0.85, n) * (0.6 + 0.4 * layer));
	ALPHA = clamp(a, 0.0, 0.94);
}

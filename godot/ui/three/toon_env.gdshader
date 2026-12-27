// Blind Instinct – wspólny shader otoczenia (styl 3: toon / cel-shading), GL Compatibility.
// Jeden materiał na cały rynek: kolor z wierzchołków (COLOR.rgb, sRGB), światło liczone tutaj (unshaded = brak
// przebiegów świateł Godota, zero cieni dynamicznych):
//  • rampa 3 tonów od „księżyca/zmierzchu” (sun_dir) – twarde przejścia, chłodny cień,
//  • ciepłe światło latarni wypalone w UV2.x (budowniczy WorldMesh),
//  • emisja UV2.y (okna, neon, płomienie); UV2.y ≥ 1.5 = niebo (bez mgły i światła),
//  • obrys: skorupa w tej samej siatce, COLOR.a = 0 → czysty atrament,
//  • mgła na brzegach planszy (promień od środka planszy) + niska mgła przy ziemi,
//  • bruk: kocie łby w łukach liczone proceduralnie (cobble_k > 0 – tylko materiał ziemi, bez tekstury).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, skip_vertex_transform;

uniform vec3 sun_dir = vec3(-0.45, 0.8, 0.55);
uniform vec3 lit_col : source_color = vec3(0.98, 0.84, 0.76);
uniform vec3 mid_col : source_color = vec3(0.66, 0.62, 0.80);
uniform vec3 shade_col : source_color = vec3(0.40, 0.41, 0.64);
uniform vec3 warm_col : source_color = vec3(1.0, 0.66, 0.32);
uniform float warm_k = 1.6;
uniform vec3 ink_col : source_color = vec3(0.11, 0.08, 0.09);
uniform vec3 fog_col : source_color = vec3(0.50, 0.52, 0.64);
uniform vec2 fog_center = vec2(0.0, 0.0);
uniform float fog_r0 = 9.0;
uniform float fog_r1 = 30.0;
uniform float fog_max = 0.75;
uniform float mist_h = 1.2;          // wysokość niskiej mgły
uniform float mist_k = 0.45;         // siła niskiej mgły (poza planszą)
uniform float board_r = 6.5;         // promień planszy (mgła przy ziemi zaczyna się za nim)
uniform float cobble_k = 0.0;
uniform float bright = 1.0;          // przyciemnienie całej sceny (np. pauza / koniec)

varying vec3 wpos;

vec2 h2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Kocie łby ułożone w łuki (wachlarze, okres 2,6 m): komórki Woronoja na siatce wygiętej w paraboliczne rzędy –
// nieregularne, zaokrąglone kamienie z ciemną fugą, bez prostej siatki. Daleko wygasza się do średniej (bez migotania).
float cobble_pat(vec2 w) {
	float u = fract(w.x / 2.6) - 0.5;
	vec2 q = vec2(w.x, w.y + u * u * 2.4) / 0.2;
	vec2 i = floor(q);
	vec2 f = fract(q);
	float d1 = 8.0;
	float d2 = 8.0;
	vec2 id = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + h2(i + g) * 0.75 + 0.125 - f;
			float d = dot(r, r);
			if (d < d1) { d2 = d1; d1 = d; id = i + g; }
			else if (d < d2) { d2 = d; }
		}
	}
	float edge = sqrt(d2) - sqrt(d1);
	float stone = smoothstep(0.03, 0.2, edge);
	float shade = 0.8 + 0.24 * h2(id + 7.0).x;
	float dome = 1.08 - sqrt(d1) * 0.4;
	float v = mix(0.62, shade * dome, stone);
	float aa = clamp(1.0 - fwidth(q.x) * 1.2, 0.0, 1.0);
	return mix(0.82, v, aa);
}
varying vec3 wnrm;

vec3 to_lin(vec3 c) {
	return c * c * (c * 0.3 + 0.7);  // tanie przybliżenie sRGB → liniowe
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 base = to_lin(COLOR.rgb);
	float sky = step(1.5, UV2.y);
	float em = clamp(UV2.y, 0.0, 1.0) * (1.0 - sky);
	float l = dot(normalize(wnrm), normalize(sun_dir));
	float t_hi = smoothstep(0.38, 0.44, l);
	float t_lo = smoothstep(-0.04, 0.02, l);
	vec3 ramp = mix(shade_col, mix(mid_col, lit_col, t_hi), t_lo);
	vec3 c = base * ramp + base * warm_col * UV2.x * warm_k;
	if (cobble_k > 0.0) {
		c *= mix(1.0, cobble_pat(wpos.xz) * 1.2, cobble_k);
	}
	c = mix(c, base * 1.35 + vec3(0.04), em);
	c = mix(c, to_lin(ink_col), step(COLOR.a, 0.5));
	// mgła: im dalej od planszy, tym bardziej; przy ziemi gęstsza (nawiązanie do trybu MGŁA)
	float d = length(wpos.xz - fog_center);
	float f = smoothstep(fog_r0, fog_r1, d) * fog_max;
	float low = (1.0 - smoothstep(0.0, mist_h, wpos.y)) * smoothstep(board_r, board_r + 3.0, d) * mist_k;
	f = max(f, low);
	c = mix(c, fog_col, f * (1.0 - sky));
	c = mix(c, base, sky);
	ALBEDO = c * bright;
}

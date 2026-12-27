// Blind Instinct – wspólny shader otoczenia (styl 3: toon / cel-shading), GL Compatibility.
// Jeden materiał na cały rynek: kolor z wierzchołków (COLOR.rgb, sRGB), światło liczone tutaj (unshaded = brak
// przebiegów świateł Godota, zero cieni dynamicznych):
//  • rampa 3 tonów od „księżyca/zmierzchu” (sun_dir) – twarde przejścia, chłodny cień,
//  • ciepłe światło latarni wypalone w UV2.x (budowniczy WorldMesh),
//  • emisja UV2.y (okna, neon, płomienie); UV2.y ≥ 1.5 = niebo (bez mgły i światła),
//  • obrys: skorupa w tej samej siatce, COLOR.a = 0 → czysty atrament,
//  • mgła na brzegach planszy (promień od środka planszy) + niska mgła przy ziemi,
//  • bruk: opcjonalna tekstura (UV = świat.xz/4), tylko gdy cobble_k > 0 (osobny materiał ziemi).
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
uniform sampler2D cobble : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float cobble_k = 0.0;
uniform float bright = 1.0;          // przyciemnienie całej sceny (np. pauza / koniec)

varying vec3 wpos;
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
		c *= mix(1.0, texture(cobble, UV).r * 1.25, cobble_k);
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

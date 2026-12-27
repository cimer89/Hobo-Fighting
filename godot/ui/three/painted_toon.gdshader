shader_type spatial;
// BLIND INSTINCT – postacie 3D „ręcznie malowane” (styl 6) na GL Compatibility.
// • tekstura ma już wmalowane światło/cień (bake AO + światło z góry + filtr olejny),
// • tu: 3 tony światła (rampa) z ciepłym światłem i chłodnym cieniem, „malarski” rim, błysk trafienia,
//   znikanie w mgle (dither, bez sortowania przezroczystości), obrys „tuszem” liczony w tym samym przebiegu
//   (krawędź sylwetki z N·V – 0 dodatkowych draw calli; inverted hull przebijał cienkie płaty płaszczy).
// cull_disabled: tył cienkich płatów (płaszcze, poły) malowany ciemno zamiast dziur.
// Światło: tylko kierunkowe/omni ze sceny (light()); ambient sceny wyłączony – kolor cienia daje shader,
// dzięki temu postacie wyglądają tak samo niezależnie od Environment rynku.
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_disabled, ambient_light_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
// rampa: cień -> półcień -> światło
uniform vec4 shadow_col : source_color = vec4(0.50, 0.52, 0.72, 1.0);   // chłodny cień
uniform vec4 mid_col : source_color = vec4(0.86, 0.80, 0.80, 1.0);
uniform vec4 lit_col : source_color = vec4(1.10, 1.02, 0.88, 1.0);      // ciepłe światło
uniform float band1 : hint_range(-1.0, 1.0) = -0.05;   // granica cień/półcień (N·L)
uniform float band2 : hint_range(-1.0, 1.0) = 0.38;    // granica półcień/światło
uniform float band_soft : hint_range(0.001, 0.3) = 0.06;
uniform float light_k : hint_range(0.0, 3.0) = 1.0;    // ile światła sceny (1 = jak sceny)
uniform float shadow_floor : hint_range(0.0, 1.5) = 0.62; // jasność cienia bez światła (zamiast ambientu)
// rim (krawędź pod światło) – ciepły, poszarpany jak pociągnięcie pędzlem
uniform vec4 rim_col : source_color = vec4(1.0, 0.86, 0.62, 1.0);
uniform float rim_k : hint_range(0.0, 2.0) = 0.35;
uniform float rim_pow : hint_range(0.5, 8.0) = 3.0;
// efekty rozgrywki
uniform vec4 flash = vec4(1.0, 1.0, 1.0, 0.0);         // rgb + siła (trafienie: biały/czerwony)
uniform float fade : hint_range(0.0, 1.0) = 1.0;       // 1 = widać, 0 = schowany (mgła) – dither
uniform vec4 team_col : source_color = vec4(1.0);
uniform float team_rim : hint_range(0.0, 1.0) = 0.0;   // domieszka koloru drużyny w rimie
// obrys tuszem
uniform vec4 ink_col : source_color = vec4(0.13, 0.08, 0.06, 1.0);
uniform float ink_k : hint_range(0.0, 1.0) = 0.85;
uniform float ink_w : hint_range(0.0, 0.6) = 0.24;    // szerokość krawędzi (w N·V)

float bayer4(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int idx = i.x + i.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void fragment() {
	if (fade < 0.999 && fade <= bayer4(FRAGCOORD.xy)) {
		discard;
	}
	vec3 a = texture(albedo_tex, UV).rgb * tint.rgb;
	vec3 nrm = FRONT_FACING ? NORMAL : -NORMAL;
	float ndv0 = clamp(dot(nrm, VIEW), 0.0, 1.0);
	// tusz na sylwetce (+ odrobina koloru drużyny)
	float ink = (1.0 - smoothstep(ink_w * 0.45, ink_w, ndv0)) * ink_k;
	vec3 inkc = mix(ink_col.rgb, team_col.rgb * 0.55, team_rim * 0.6);
	a = mix(a, inkc, ink);
	if (!FRONT_FACING) {
		a *= 0.45;   // wnętrze płaszcza / poły
	}
	a = mix(a, flash.rgb, flash.a * 0.75);
	ALBEDO = a;
	NORMAL = nrm;
	// „ambient” wmalowany: chłodny cień jako baza (światło sceny dodaje resztę w light())
	vec3 base = a * shadow_col.rgb * shadow_floor;
	float ndv = ndv0;
	float rim = pow(1.0 - ndv, rim_pow);
	// rim tylko od góry (światło z nieba) + nierówna krawędź „pędzla”
	vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float up = smoothstep(-0.2, 0.7, nw.y);
	float brush = 0.75 + 0.25 * sin(UV.x * 157.0 + UV.y * 93.0);
	vec3 rc = mix(rim_col.rgb, team_col.rgb, team_rim);
	EMISSION = base + rc * rim * up * brush * rim_k * (1.0 - ink) + flash.rgb * flash.a * 0.55;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float t1 = smoothstep(band1 - band_soft, band1 + band_soft, ndl);
	float t2 = smoothstep(band2 - band_soft, band2 + band_soft, ndl);
	vec3 ramp = mix(mix(vec3(0.0), mid_col.rgb - shadow_col.rgb * shadow_floor, t1), lit_col.rgb - shadow_col.rgb * shadow_floor, t2);
	ramp = max(ramp, vec3(0.0));
	float att = LIGHT_IS_DIRECTIONAL ? ATTENUATION : ATTENUATION * 0.6;
	DIFFUSE_LIGHT += ramp * LIGHT_COLOR * att * light_k / PI;
}

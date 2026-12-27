// Nakładki na pola planszy (MultiMesh, 1 draw call na warstwę): podświetlenia, mgła pól, kałuże, strefa.
// Siatka: płaski heks (promień 1) w xz. Kolor instancji = barwa (a = krycie). INSTANCE_CUSTOM:
//  x = tryb: 0 wypełnienie + obwódka, 1 sama obwódka, 2 mgła (kłęby), 3 kałuża, 4 strefa (pasy)
//  y = czas startu pulsu / ziarno, z = parametr (rozwianie mgły 0..1), w = siła wypełnienia (0 = domyślna 0,42)
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

varying vec3 lp;
varying vec4 col;
varying vec4 cus;

void vertex() {
	lp = VERTEX;
	col = COLOR;
	cus = INSTANCE_CUSTOM;
}

float hexd(vec2 p) {
	p = abs(p);
	return max(p.y, dot(p, vec2(0.8660254, 0.5))) / 0.8660254;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = lp.xz;
	float d = hexd(p);
	int mode = int(cus.x + 0.5);
	float a = 0.0;
	vec3 c = col.rgb;
	if (mode <= 1) {
		float ring = smoothstep(0.80, 0.86, d) * (1.0 - smoothstep(0.93, 0.97, d));
		float pulse = 0.75 + 0.25 * sin(TIME * 5.0 + cus.y);
		float fill = (mode == 0 ? (cus.w > 0.0 ? cus.w : 0.42) : 0.0) * (1.0 - smoothstep(0.84, 0.9, d)) * (0.7 + 0.3 * pulse);
		// jasny środek obwódki (świecący brzeg jak w referencji)
		c = mix(c, vec3(1.0), ring * 0.35);
		a = max(ring * pulse * 1.15, fill);
	} else if (mode == 2) {
		float t = TIME * 0.25 + cus.y;
		float n = vnoise(p * 2.2 + vec2(t, t * 0.6)) * 0.6 + vnoise(p * 4.7 - vec2(t * 1.3, 0.0)) * 0.4;
		float clear = cus.z;   // 0 = pełna mgła, 1 = rozwiana
		float hole = smoothstep(clear * 1.25 - 0.25, clear * 1.25 + 0.05, d + (n - 0.5) * 0.5);
		a = (0.55 + 0.35 * n) * (1.0 - smoothstep(0.97, 1.05, d)) * mix(1.0, hole, step(0.001, clear));
		c = mix(c, vec3(0.8, 0.84, 0.95), n * 0.35);
	} else if (mode == 3) {
		float n = vnoise(p * 3.0 + cus.y) * 0.25;
		float edge = d + n;
		a = 1.0 - smoothstep(0.62, 0.7, edge);
		float bub = step(0.93, vnoise(p * 9.0 + vec2(0.0, TIME * 0.8)));
		c = mix(c * 0.75, c * 1.4 + vec3(0.1), smoothstep(0.35, 0.65, edge) * 0.6 + bub * 0.5);
		a *= 0.85;
	} else {
		float st = step(0.5, fract((p.x + p.y) * 2.2));
		a = (1.0 - smoothstep(0.9, 0.95, d)) * mix(0.18, 0.38, st);
	}
	ALBEDO = c;
	ALPHA = clamp(a * col.a, 0.0, 1.0);
}

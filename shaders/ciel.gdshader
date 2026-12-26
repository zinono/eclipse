shader_type canvas_item;
// Quatre mondes autour du même astre : océan, tunnel, nébuleuse, cristal.
uniform float spec[32];
uniform float phase = 0.0;
uniform float beat = 0.0;
uniform float intensity = 0.3;
uniform float crown = 0.0;
uniform float drop = 0.0;
uniform float heat = 0.0;
uniform float cx = 0.5;
uniform float clock = 0.0;
uniform float travel = 0.0;
uniform int scene_a = 0;
uniform int scene_b = 0;
uniform float scene_mix = 1.0;
uniform int rich = 1;
uniform vec3 ca : source_color = vec3(1.0, 0.48, 0.24);
uniform vec3 cb : source_color = vec3(0.37, 0.9, 0.82);

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p * 8.0)) + ivec2(1048576));
	q = q * 1664525u + 1013904223u; q.x += q.y * 1664525u; q.y += q.x * 1664525u;
	q ^= q >> 16u; q.x += q.y * 1664525u; q.x ^= q.x >> 16u;
	return float(q.x & 0xffffffu) / 16777216.0;
}
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5; int n = rich == 1 ? 5 : 3;
	for (int i = 0; i < n; i++) { s += a * vnoise(p); p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + 7.1; a *= 0.5; }
	return s;
}
float spectre(float a) {
	float x = abs(a) / PI * 31.0; int i = int(x);
	return mix(spec[i], spec[min(i + 1, 31)], smoothstep(0.0, 1.0, fract(x)));
}
float stars(vec2 p, float dens) {
	vec2 g = p * dens; vec2 id = floor(g); float h = hash(id + 90.0);
	vec2 o = vec2(hash(id + 3.0), hash(id + 7.0)) * 0.7 + 0.15;
	return smoothstep(0.08, 0.0, length(fract(g) - o)) * step(0.85, h) * (0.6 + 0.4 * sin(clock * (1.0 + h * 3.0) + h * 40.0));
}
vec3 ocean(vec2 p, vec3 g, vec3 g2, vec3 top, vec3 hor) {
	float up = -p.y;
	vec3 c = mix(top, hor, exp(-abs(up) * 4.2) * (0.55 + 0.45 * intensity));
	if (up > 0.0) {
		c += stars(p, 46.0) * (0.25 + 0.75 * phase) * smoothstep(0.02, 0.25, up);
		float n = vnoise(vec2(p.x * 2.2 + clock * 0.02, up * 17.0)) * vnoise(vec2(p.x * 5.0 - clock * 0.03, up * 34.0 + 4.0));
		c += g * n * 0.16 * exp(-abs(up - 0.04) * 9.0);
		// aurores
		float w = fbm(vec2(p.x * 2.4 + clock * 0.07, clock * 0.05));
		float band = up - 0.10 - 0.26 * w;
		float cur = exp(-max(band, 0.0) * 7.0) * smoothstep(-0.02, 0.03, band) * (0.35 + 0.65 * vnoise(vec2(p.x * 26.0 + w * 9.0, clock * 0.4)));
		c += mix(g, g2, smoothstep(0.0, 0.3, band)) * cur * 0.30 * (0.3 + intensity);
	} else {
		float dep = -up; float w = 0.10 + dep * 0.55;
		float rip = vnoise(vec2(p.x * 9.0 / (0.15 + dep * 2.0), 26.0 * log(dep + 0.03) + clock * 1.1));
		c = mix(c, top * 0.8, smoothstep(0.0, 0.5, dep) * 0.75);
		c += g * exp(-pow(p.x / w, 2.0)) * smoothstep(0.42, 0.75, rip) * exp(-dep * 2.6) * (0.42 + 0.5 * beat);
		c += g * exp(-dep * 130.0) * 0.45;
		// ondes de choc sur l'eau, à chaque temps
		float q = length(p * vec2(1.0, 3.2)); float ring = fract(q * 1.6 - travel * 0.35);
		c += g2 * smoothstep(0.92, 1.0, ring) * exp(-q * 1.6) * 0.28 * intensity;
	}
	return c;
}
vec3 tunnel(vec2 p, vec3 g, vec3 g2) {
	float r = length(p) + 0.001; float dep = 0.34 / r;
	float a = atan(p.x, -p.y) / TAU + 0.5 + 0.05 * sin(dep * 0.8 + clock * 0.35) + clock * 0.012;
	float z = dep + travel; float sg = a * 18.0;
	float aw = clamp(0.012 / r, 0.012, 0.2);
	float ring = smoothstep(0.03 + aw, 0.0, abs(fract(z) - 0.5));
	float seg = smoothstep(0.03 + aw * 0.6, 0.0, abs(fract(sg) - 0.5));
	vec2 id = vec2(floor(z + 0.5), mod(floor(sg + 0.5), 18.0));
	float h = hash(id); float lit = spec[int(id.y * 5.0) % 32];
	float cell = step(0.66, h) * lit * lit;
	vec3 c = mix(g, g2, 0.5 + 0.5 * sin(z * 0.7)) * (ring * 0.55 + seg * 0.30) + mix(g2, g, h) * cell * 0.75;
	return c * smoothstep(0.10, 0.75, r) * (0.65 + 0.6 * beat) + g * 0.02;
}
vec3 nebula(vec2 p, vec3 g, vec3 g2) {
	float r = length(p); float t = 0.55 / (r + 0.25) + clock * 0.06;
	vec2 q = mat2(vec2(cos(t), sin(t)), vec2(-sin(t), cos(t))) * p;
	float n = fbm(q * 3.2 + vec2(clock * 0.03, 0.0)); float m = fbm(q * 5.5 + n * 2.4 - clock * 0.04);
	vec3 c = mix(g * 0.9, g2, smoothstep(0.35, 0.7, m)) * pow(n * m * 2.3, 2.2) * (0.62 + 0.5 * beat);
	c += (stars(q, 34.0) + 0.6 * stars(q + 5.0, 70.0)) * vec3(1.0, 0.96, 0.92) * 0.8;
	return c + g2 * 0.012;
}
vec3 cristal(vec2 p, vec3 g, vec3 g2) {
	float a = atan(p.y, p.x) + clock * 0.05, r = length(p); float k = TAU / 8.0;
	a = abs(mod(a, k) - k * 0.5); vec2 q = vec2(cos(a), sin(a)) * r * 1.6; vec3 c = vec3(0.0);
	int n = rich == 1 ? 5 : 3;
	for (int i = 0; i < n; i++) {
		q = abs(q) - vec2(0.34 + 0.05 * sin(clock * 0.23), 0.17 + 0.03 * beat);
		float w = 0.55 + 0.12 * sin(clock * 0.11 + float(i)); q = mat2(vec2(cos(w), sin(w)), vec2(-sin(w), cos(w))) * q * 1.28;
		float d = abs(sin(length(q) * 5.0 - travel * 1.2 + float(i)) / 5.0);
		c += mix(g, g2, fract(float(i) * 0.37 + r)) * pow(0.011 / (d + 0.004), 1.25) * 0.17;
	}
	return c * smoothstep(0.12, 0.6, r) * (0.55 + 0.75 * beat) + g * 0.015;
}
vec3 world(int s, vec2 p, vec3 g, vec3 g2, vec3 top, vec3 hor) {
	if (s == 1) return tunnel(p, g, g2);
	if (s == 2) return nebula(p, g, g2);
	if (s == 3) return cristal(p, g, g2);
	return ocean(p, g, g2, top, hor);
}
void fragment() {
	vec2 p = (UV - vec2(cx, 0.352)) * vec2(1.7778, 1.0);
	float R = 0.168 + 0.009 * beat + 0.03 * drop;
	float d = length(p), ang = atan(p.x, -p.y), up = -p.y;
	vec3 g = mix(mix(ca, cb, phase), vec3(1.0, 0.62, 0.16), crown * 0.65);
	vec3 g2 = mix(cb, ca, phase);
	vec3 top = g * 0.018, hor = mix(g, g2, 0.18) * 0.26;
	float m = smoothstep(0.0, 1.0, scene_mix);
	vec3 col = world(scene_b, p, g, g2, top, hor);
	if (m < 0.999) col = mix(world(scene_a, p, g, g2, top, hor), col, m);
	float sea = (scene_b == 0 ? m : 0.0) + (scene_a == 0 ? 1.0 - m : 0.0);
	float vis = up > 0.0 ? 1.0 : 1.0 - sea;
	// vitesse lumière : traits qui jaillissent de l'astre
	float speed = clamp(intensity * 1.2 - 0.45 + heat * 0.35 + drop, 0.0, 1.6);
	if (speed > 0.01) for (int l = 0; l < (rich == 1 ? 3 : 1); l++) {
		float n = 70.0 + float(l) * 37.0; float s = (ang / TAU + 0.5) * n; float id = floor(s); float h = hash(vec2(id, float(l) * 9.0));
		float pos = fract(h * 5.0 + travel * (0.18 + 0.25 * h)); float rr = 0.16 + pos * pos * 1.3;
		float len = (0.03 + 0.16 * pos) * (0.5 + speed);
		float k = smoothstep(len, 0.0, rr - d) * step(d, rr) * smoothstep(0.5, 0.1, abs(fract(s) - 0.5) * (1.0 + 2.0 * d));
		col += mix(g, vec3(1.0), 0.35) * k * step(0.45, h) * pos * speed * 0.55 * (1.0 - 0.75 * sea * step(up, 0.0));
	}
	// couronne : halo et rayons du spectre
	float s = spectre(ang), edge = d - R;
	float halo = exp(-max(edge, 0.0) * mix(9.5, 6.5, max(crown, drop))) * (0.24 + 0.18 * intensity + 0.26 * beat + 0.5 * drop);
	float fil = 0.6 + 0.4 * vnoise(vec2(ang * 11.0 + 40.0, d * 5.0 - clock * 0.35));
	float len = 0.012 + (0.11 + 0.09 * crown + 0.12 * drop) * s * s;
	col += g * halo * mix(0.35, 1.0, vis);
	col += g * smoothstep(len, 0.0, edge) * step(0.0, edge) * fil * vis * (0.6 + 0.6 * phase + 0.5 * crown);
	// anneau du spectre, détaché de l'astre
	float seg = floor((ang / TAU + 0.5) * 96.0); float sa = spectre(((seg + 0.5) / 96.0 - 0.5) * TAU);
	float rb = R + 0.055 + 0.02 * beat;
	float bar = step(rb, d) * step(d, rb + 0.004 + 0.085 * sa * sa) * step(0.28, fract((ang / TAU + 0.5) * 96.0));
	col += mix(g2, vec3(1.0), 0.25) * bar * vis * 0.75 * smoothstep(0.3, 0.75, intensity);
	// disque, puis lune
	float px = fwidth(d) * 1.2, disc = smoothstep(px, -px, edge) * vis;
	vec3 sun = mix(g * 1.2, mix(g, vec3(1.0, 0.85, 0.5), 0.5) * 1.5, smoothstep(-0.03 - 0.12 * (1.0 - sea), R, up));
	sun *= 0.88 + 0.22 * fbm(p * 14.0 + clock * 0.09) + 0.2 * beat;
	col = mix(col, sun, disc);
	vec2 mo = mix(vec2(0.36, -0.27), vec2(0.0), smoothstep(0.0, 1.0, phase)); vec2 q = p - mo; float md = length(q);
	float mm = smoothstep(px, -px, md - R * 0.985) * smoothstep(0.02, 0.35, phase) * vis;
	col = mix(col, g * 0.01 + g * 0.035 * vnoise(q * 15.0 + 20.0) * smoothstep(0.35, 0.0, md), mm);
	col += mix(g, vec3(1.0), 0.45) * 1.25 * exp(-abs(edge) * 210.0) * phase * vis * (0.75 + 0.6 * beat);
	// contraste et vignette
	col *= 1.0 - 0.38 * pow(length((UV - 0.5) * vec2(1.1, 1.0)) * 1.25, 2.4);
	col *= mix(0.42, 1.0, smoothstep(0.0, 0.45, max(col.r, max(col.g, col.b))));
	col += (hash(FRAGCOORD.xy + floor(fract(clock) * 60.0) * 7.0) - 0.5) * 0.005;
	COLOR = vec4(max(col, 0.0), 1.0);
}

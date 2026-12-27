shader_type canvas_item;
// Huit mondes autour du même astre : océan, tunnel, nébuleuse, cristal, ville, dunes, abysses, jardin.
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
uniform float montee = 0.0;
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
// ---- ville : gratte-ciel dont les fenêtres suivent le spectre, sol en grille
vec3 ville(vec2 p, vec3 g, vec3 g2, vec3 top, vec3 hor) {
	float up = -p.y;
	vec3 c = mix(top, hor * 1.3, exp(-abs(up) * 5.0));
	if (up > 0.0) {
		c += stars(p, 52.0) * 0.5 * smoothstep(0.1, 0.3, up);
		// faisceaux de projecteurs
		for (int i = 0; i < (rich == 1 ? 4 : 2); i++) {
			float fi = float(i); float bx = -0.75 + fi * 0.5; float a = sin(clock * (0.25 + fi * 0.07) + fi * 2.1) * 0.5;
			float dx = (p.x - bx) - up * a;
			c += mix(g, g2, fract(fi * 0.5)) * smoothstep(0.02 + up * 0.09, 0.0, abs(dx)) * exp(-up * 3.2) * (0.05 + 0.20 * beat * intensity);
		}
	} else {
		float dep = -up + 0.004; float z = 0.09 / dep;
		vec2 q = vec2(p.x / dep * 0.9, z * 2.2 + travel * 1.6);
		vec2 aw = vec2(fwidth(q.x), 0.06 + 0.14 * z);
		float l = smoothstep(aw.x * 1.5 + 0.02, 0.0, abs(fract(q.x) - 0.5)) + smoothstep(min(aw.y, 0.5), 0.0, abs(fract(q.y) - 0.5));
		c = top * 0.7 + mix(g2, g, exp(-dep * 5.0)) * l * (0.20 + 0.35 * beat) * smoothstep(0.0, 0.06, dep);
		c += g * exp(-dep * 60.0) * 0.5;
	}
	return c;
}
vec4 ville_avant(vec2 p, vec3 g, vec3 g2) {
	float up = -p.y; vec4 o = vec4(0.0);
	if (up < 0.0) return o;
	for (int l = 0; l < 3; l++) {
		float fl = float(l); float f = 15.0 - fl * 3.6; float x = p.x * f + fl * 37.3 + clock * 0.02 * (fl + 1.0);
		float id = floor(x); float h = hash(vec2(id, fl * 5.0));
		float top = (0.03 + (0.10 + 0.075 * fl) * h) * mix(0.34, 1.0, smoothstep(0.10, 0.5 + 0.1 * fl, abs(p.x)));
		float fx = fract(x); float w = step(0.03 + 0.10 * hash(vec2(id, 3.0)), fx) * step(fx, 0.97);
		top += (h > 0.8 ? 0.03 : 0.0) * step(abs(fx - 0.5), 0.02);
		float in_ = w * step(up, top);
		if (in_ > 0.5) {
			vec2 q = vec2(fx * 7.0, up * f * 9.0); vec2 c = floor(q); vec2 r = fract(q);
			float on = step(0.52, hash(c + vec2(id * 7.0, fl))) * step(0.22, r.x) * step(r.x, 0.80) * step(0.25, r.y) * step(r.y, 0.75);
			float s = spec[int(mod(id * 7.0 + c.x, 30.0))];
			vec3 k = mix(g, g2, hash(c + id)) * on * (0.10 + 1.0 * s * s) * (0.5 + 0.25 * fl);
			vec3 b = mix(g * 0.12, vec3(0.004, 0.003, 0.012), 0.45 + 0.27 * fl);
			b += g2 * 0.35 * smoothstep(0.012, 0.0, top - up) * (0.3 + beat);
			o = vec4(b + k, 1.0);
		}
	}
	return o;
}
// ---- dunes : crêtes qui se chevauchent sous un grand soleil
vec3 dunes(vec2 p, vec3 g, vec3 g2, vec3 top, vec3 hor) {
	float up = -p.y;
	vec3 c = mix(top * 1.4, hor * 1.7, exp(-abs(up) * 3.0));
	c += stars(p, 40.0) * smoothstep(0.12, 0.3, up) * (0.3 + 0.7 * phase);
	float v = fbm(vec2(p.x * 1.6 - clock * 0.03, up * 9.0)); c += mix(g, g2, v) * smoothstep(0.45, 0.8, v) * 0.14 * exp(-abs(up - 0.14) * 7.0);
	return c;
}
vec4 dunes_avant(vec2 p, vec3 g, vec3 g2) {
	float up = -p.y; vec4 o = vec4(0.0);
	for (int l = 0; l < 5; l++) {
		float fl = float(l); float y0 = 0.035 - fl * 0.085 - fl * fl * 0.012; float f = 3.6 - fl * 0.45;
		float x = p.x * f + fl * 19.7 + travel * 0.02 * (1.0 + fl);
		float r = y0 + (0.05 + 0.03 * fl) * (vnoise(vec2(x, fl * 3.0)) + 0.35 * abs(sin(x * 1.3)) - 0.4) + 0.05 * smoothstep(0.3, 0.9, abs(p.x)) * (l < 2 ? 1.0 : 0.0);
		if (up < r) {
			float d = r - up; float sh = vnoise(vec2(x * 1.2 + d * 9.0, fl * 7.0));
			vec3 b = mix(g * 0.34, g2 * 0.05 + vec3(0.004), clamp(fl * 0.24 + d * 1.6 + sh * 0.25, 0.0, 1.0));
			b += g * smoothstep(0.009, 0.0, d) * (0.55 + 0.5 * beat) * exp(-abs(p.x) * 1.6);
			b += g * 0.05 * smoothstep(0.55, 0.9, sin((d * 160.0 + sh * 9.0) / (1.0 + fl * 0.6)) * 0.5 + 0.5) * exp(-d * 8.0);
			o = vec4(b, 1.0);
		}
	}
	return o;
}
// ---- abysses : lumière d'en haut, caustiques, algues
vec3 abysses(vec2 p, vec3 g, vec3 g2) {
	float y = p.y + 0.352; vec3 c = mix(g * 0.20, g2 * 0.03, smoothstep(0.0, 0.8, y));
	float a = (p.x + 0.1) / (y + 0.35);
	float r = vnoise(vec2(a * 7.0 + clock * 0.13, clock * 0.17)) * vnoise(vec2(a * 15.0 - clock * 0.11, 4.0));
	c += mix(g, vec3(1.0), 0.25) * smoothstep(0.18, 0.75, r) * exp(-y * 2.3) * (0.42 + 0.5 * beat);
	vec2 q = p * 6.0; float k = 0.0;
	for (int i = 0; i < (rich == 1 ? 3 : 1); i++) { q += vec2(sin(q.y + clock * 0.5), cos(q.x - clock * 0.4)); k += abs(sin(q.x + q.y)) * 0.33; }
	c += g2 * pow(1.0 - k, 6.0) * 0.55 * (1.0 - smoothstep(0.1, 0.9, y));
	float n = fbm(p * 3.0 + vec2(clock * 0.03, clock * 0.05)); c += g2 * n * n * 0.07;
	return c;
}
vec4 abysses_avant(vec2 p, vec3 g, vec3 g2) {
	float yb = 0.648 - p.y; vec4 o = vec4(0.0);
	for (int l = 0; l < 2; l++) {
		float fl = float(l); float f = 13.0 - fl * 4.0;
		float x = p.x + sin(yb * 7.0 + clock * 0.8 + fl * 2.0 + floor(p.x * f) * 0.3) * 0.022 * (0.3 + yb * 2.0); float id = floor(x * f + fl * 11.0);
		float h = hash(vec2(id, 60.0 + fl)); float top = (0.10 + 0.42 * h) * smoothstep(0.30, 0.75, abs(p.x));
		float w = 0.30 * (1.0 - yb / max(top, 0.001)) * (0.7 + 0.3 * sin(yb * 70.0 + h * 9.0));
		if (yb < top && abs(fract(x * f + fl * 11.0) - 0.5) < w) o = vec4(mix(g2 * 0.10, vec3(0.002, 0.006, 0.01), 0.4 + 0.5 * fl) + g2 * 0.22 * smoothstep(0.05, 0.0, top - yb) * (0.5 + beat), 1.0);
	}
	return o;
}
// ---- jardin : collines, lac et grand torii devant l'astre
vec3 jardin(vec2 p, vec3 g, vec3 g2, vec3 top, vec3 hor) {
	vec3 c = ocean(p, mix(g, g2, 0.25), mix(g2, vec3(1.0, 0.6, 0.75), 0.35), top * 1.3, hor * 1.25);
	return c;
}
float torii(vec2 p) {
	float up = -p.y, x = abs(p.x); float r = 1.0;
	r = min(r, max(abs(x - 0.222 + up * 0.05) - 0.0125, max(up - 0.262, -up - 0.012)));
	r = min(r, max(abs(up - 0.205) - 0.0085, x - 0.262));
	r = min(r, max(abs(up - 0.268 - 0.16 * x * x) - 0.0125, x - 0.300));
	r = min(r, max(abs(up - 0.292 - 0.24 * x * x) - 0.0060, x - 0.325));
	return min(r, max(x - 0.0125, abs(up - 0.236) - 0.026));
}
vec4 jardin_avant(vec2 p, vec3 g, vec3 g2) {
	float up = -p.y; vec4 o = vec4(0.0);
	if (up > 0.0) for (int l = 0; l < 2; l++) {
		float fl = float(l); float r = (0.055 - 0.02 * fl + 0.085 * vnoise(vec2(p.x * (4.0 + fl * 5.0) + fl * 9.0, fl))) * smoothstep(0.02, 0.6, abs(p.x) - 0.10 * fl) + 0.006;
		if (up < r) o = vec4(mix(g * 0.17, vec3(0.006, 0.004, 0.012), 0.45 + 0.4 * fl) + g * 0.18 * smoothstep(0.006, 0.0, r - up), 1.0);
	}
	float px = 1.5 * fwidth(p.x); float d = up > 0.0 ? torii(p) : torii(vec2(p.x + 0.010 * sin(p.y * 90.0 + clock * 2.0) * (p.y * 5.0), -p.y));
	float k = smoothstep(px, -px, d); vec3 b = vec3(0.010, 0.004, 0.012) + g * 0.55 * smoothstep(-0.0055, 0.0, d) * (0.6 + 0.6 * beat);
	if (up > 0.0) o = mix(o, vec4(b, 1.0), k); else o = vec4(b * 0.6, k * 0.55 * exp(up * 7.0));
	return o;
}
bool sol(int s) { return s == 0 || s == 4 || s == 5 || s == 7; }
vec4 avant(int s, vec2 p, vec3 g, vec3 g2) {
	if (s == 4) return ville_avant(p, g, g2);
	if (s == 5) return dunes_avant(p, g, g2);
	if (s == 6) return abysses_avant(p, g, g2);
	if (s == 7) return jardin_avant(p, g, g2);
	return vec4(0.0);
}
vec3 world(int s, vec2 p, vec3 g, vec3 g2, vec3 top, vec3 hor) {
	if (s == 1) return tunnel(p, g, g2);
	if (s == 2) return nebula(p, g, g2);
	if (s == 3) return cristal(p, g, g2);
	if (s == 4) return ville(p, g, g2, top, hor);
	if (s == 5) return dunes(p, g, g2, top, hor);
	if (s == 6) return abysses(p, g, g2);
	if (s == 7) return jardin(p, g, g2, top, hor);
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
	float sea = (sol(scene_b) ? m : 0.0) + (sol(scene_a) ? 1.0 - m : 0.0);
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
	// premier plan : passe devant l'astre
	vec4 av = avant(scene_b, p, g, g2) * vec4(1.0, 1.0, 1.0, m);
	col = mix(col, av.rgb, av.a);
	if (m < 0.999) { av = avant(scene_a, p, g, g2); col = mix(col, av.rgb, av.a * (1.0 - m)); }
	// la montée aspire la lumière vers l'astre, jusqu'au drop
	if (montee > 0.01) {
		float q = fract(d * 2.6 + clock * (0.5 + montee * 1.4)); float an = hash(vec2(floor((ang / TAU + 0.5) * 60.0), 5.0));
		col *= 1.0 - 0.38 * montee * smoothstep(0.15, 0.9, d);
		col += mix(g, vec3(1.0), 0.5) * smoothstep(0.86, 1.0, q) * montee * montee * 0.28 * smoothstep(0.9, 0.2, d) * step(R, d) * (0.4 + 0.6 * an);
	}
	// contraste et vignette
	col *= 1.0 - 0.38 * pow(length((UV - 0.5) * vec2(1.1, 1.0)) * 1.25, 2.4);
	col *= mix(0.42, 1.0, smoothstep(0.0, 0.45, max(col.r, max(col.g, col.b))));
	col += (hash(FRAGCOORD.xy + floor(fract(clock) * 60.0) * 7.0) - 0.5) * 0.005;
	COLOR = vec4(max(col, 0.0), 1.0);
}

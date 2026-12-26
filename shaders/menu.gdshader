shader_type canvas_item;
// Le menu est l'éclipse : jour à gauche, nuit à droite, l'astre posé sur la frontière.
uniform float spec[32];
uniform vec2 astre = vec2(960.0, 400.0);
uniform float rayon = 220.0;
uniform float k = 0.0;          // -1 plein soleil, 0 moitié, 1 éclipse totale
uniform float ray_len = 80.0;
uniform float ouvert = 1.0;     // 1 volets fermés, 0 écartés hors de l'écran
uniform float beat = 0.0;
uniform float clock = 0.0;
uniform float wave = 0.0;
uniform vec3 jour : source_color = vec3(1.0, 0.48, 0.24);
uniform vec3 nuit : source_color = vec3(0.04, 0.05, 0.1);
uniform vec3 rai : source_color = vec3(0.37, 0.9, 0.82);
uniform vec3 encre : source_color = vec3(0.1, 0.04, 0.07);
uniform vec3 craie : source_color = vec3(1.0, 0.945, 0.875);

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(1048576));
	q = q * 1664525u + 1013904223u; q.x += q.y * 1664525u; q.y += q.x * 1664525u;
	q ^= q >> 16u; q.x += q.y * 1664525u; q.x ^= q.x >> 16u;
	return float(q.x & 0xffffffu) / 16777216.0;
}
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 px = UV * vec2(1920.0, 1080.0);
	float aa = 1.0 / max(length(dFdx(px)), 0.0001); // pixels écran par unité
	float sh = 960.0 * (1.0 - ouvert), voir = 1.0;
	if (px.x < 960.0) { px.x += sh; voir = step(px.x, 960.0); } else { px.x -= sh; voir = step(960.0, px.x); }
	vec2 p = px - astre;
	float d = length(p), sc = rayon / 220.0, R = rayon * (1.0 + 0.018 * beat);
	float day = clamp((960.0 - px.x) * aa + 0.5, 0.0, 1.0);
	// jour : aplats concentriques, chaleur qui s'éloigne de l'astre
	float far = length(px - vec2(960.0, astre.y));
	float ring = smoothstep(0.0, 1.0, fract(far / 210.0 - clock * 0.05));
	vec3 cj = jour * (1.05 - 0.10 * smoothstep(200.0, 1150.0, far)) + jour * 0.055 * step(0.5, fract(far / 210.0 - clock * 0.05));
	// nuit : étoiles et orbites fines
	vec3 cn = nuit * (1.25 - 0.45 * smoothstep(200.0, 1100.0, far));
	vec2 g = px / 34.0, id = floor(g); float h = hash(id);
	vec2 o = vec2(hash(id + 31.0), hash(id + 57.0)) * 0.7 + 0.15;
	cn += craie * smoothstep(0.055, 0.0, length(fract(g) - o)) * step(0.90, h) * (0.22 + 0.16 * sin(clock * (0.6 + h * 2.0) + h * 60.0));
	cn += rai * 0.030 * smoothstep(1.6, 0.0, abs(mod(far + clock * 10.0, 210.0) - 105.0));
	// onde à chaque temps, des deux côtés
	float w = smoothstep(26.0, 0.0, abs(far - R - wave * 900.0)) * (1.0 - wave);
	cj += jour * 0.10 * w; cn += rai * 0.07 * w;
	// spectre : 96 rayons, encre le jour, couleur la nuit
	float ang = atan(p.x, -p.y), sg = (ang / TAU + 0.5) * 96.0;
	float ha = abs((floor(sg) + 0.5) / 96.0 - 0.5) * 2.0 * 31.0; int si = int(ha);
	float s = mix(spec[si], spec[min(si + 1, 31)], fract(ha));
	float r0 = R + 30.0 * sc, r1 = r0 + (8.0 * sc + ray_len * s * s);
	float half_w = 0.017 * d; // demi-largeur en pixels
	float off = abs(fract(sg) - 0.5) / 96.0 * TAU * d;
	float bar = clamp((half_w - off) * aa + 0.5, 0.0, 1.0) * clamp((d - r0) * aa + 0.5, 0.0, 1.0) * clamp((r1 - d) * aa + 0.5, 0.0, 1.0);
	cj = mix(cj, encre, bar); cn = mix(cn, rai, bar);
	vec3 col = mix(cn, cj, day);
	// couronne, visible quand la lune couvre presque tout
	float tot = smoothstep(0.55, 1.0, k);
	float fil = 0.55 + 0.45 * vnoise(vec2(ang * 9.0 + 40.0, clock * 0.5));
	col += craie * exp(-max(d - R, 0.0) / (46.0 * sc)) * step(R, d) * tot * fil * (0.55 + 0.5 * beat) * (1.0 - bar * day);
	// disque : lune d'encre, puis part éclairée limitée par un arc d'ellipse
	float inside = clamp((R - d) * aa + 0.5, 0.0, 1.0);
	float cr = vnoise(p / (26.0 * sc) + 9.0) * 0.6 + vnoise(p / (11.0 * sc) + 3.0) * 0.4;
	vec3 lune = encre * (0.85 + 0.9 * smoothstep(0.52, 0.60, cr));
	float edge = p.x - k * sqrt(max(R * R - p.y * p.y, 0.0));
	vec3 soleil = craie * (0.97 + 0.05 * step(0.5, fract(d / (44.0 * sc) - clock * 0.12)) + 0.10 * beat);
	col = mix(col, mix(lune, soleil, clamp(edge * aa + 0.5, 0.0, 1.0)), inside);
	col = mix(col, craie * (1.0 + 0.5 * tot), clamp((1.7 - abs(d - R)) * aa + 0.5, 0.0, 1.0));
	col += (hash(FRAGCOORD.xy + floor(fract(clock) * 30.0) * 7.0) - 0.5) * 0.006;
	COLOR = vec4(max(col, 0.0), voir);
}

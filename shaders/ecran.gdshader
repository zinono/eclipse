shader_type canvas_item;
// Effets plein écran : ondes de choc, décalage des couleurs, flou de vitesse, parasites, éclairs.
uniform sampler2D scr : hint_screen_texture, repeat_disable, filter_linear;
uniform vec4 onde[4];
uniform float aberr = 0.0;
uniform float zoom = 0.0;
uniform float glitch = 0.0;
uniform float clock = 0.0;
uniform float gris = 0.0;
uniform vec3 flash : source_color = vec3(1.0);
uniform float flash_k = 0.0;
uniform float droite = 0.0;     // piste de lecture : toute sa colonne reste nette
uniform vec2 foyer = vec2(0.5, 0.352);
float h1(float x) { return fract(sin(x * 91.7) * 4375.85); }
void fragment() {
	vec2 uv = SCREEN_UV; float lum = 0.0;
	// la piste reste nette : les notes doivent toujours se lire
	float piste = max(smoothstep(0.48, 0.62, uv.y) * smoothstep(0.30, 0.16, abs(uv.x - 0.5)), droite * smoothstep(0.19, 0.155, abs(uv.x - 0.5)));
	for (int i = 0; i < 4; i++) if (onde[i].w > 0.0) {
		vec2 d = (uv - onde[i].xy) * vec2(1.7778, 1.0); float l = length(d) + 0.0001, a = onde[i].z;
		float w = exp(-pow((l - a * 1.5) * 13.0, 2.0)) * (1.0 - a) * onde[i].w;
		uv -= d / l * w * 0.055 * smoothstep(0.02, 0.35, l) * vec2(0.5625, 1.0) * (1.0 - 0.8 * piste); lum += w * 0.16;
	}
	if (glitch > 0.01) {
		float row = floor(uv.y * 34.0), k = h1(row + floor(clock * 22.0) * 3.1);
		uv.x += (k - 0.5) * 0.09 * glitch * step(0.62, k) * (1.0 - droite * piste);
	}
	vec2 dir = (uv - foyer) * (1.0 - mix(0.88, 1.0, droite) * piste); vec3 c = vec3(0.0);
	vec2 ab = dir * aberr * 0.035;
	if (zoom > 0.01) {
		float j = h1(dot(UV, vec2(12.9, 78.2)) + fract(clock));
		for (int i = 0; i < 10; i++) {
			vec2 u = uv - dir * zoom * 0.16 * (float(i) + j) / 10.0;
			c += vec3(texture(scr, u + ab).r, texture(scr, u).g, texture(scr, u - ab).b);
		}
		c *= 0.1;
	} else c = vec3(texture(scr, uv + ab).r, texture(scr, uv).g, texture(scr, uv - ab).b);
	c *= 1.0 + lum * 3.0;
	c = mix(c, vec3(dot(c, vec3(0.25, 0.6, 0.15))) * 0.8, gris);
	c += flash * flash_k;
	COLOR = vec4(c, 1.0);
}

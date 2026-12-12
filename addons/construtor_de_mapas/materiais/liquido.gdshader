// Líquido animado dos presets do construtor (água, lava, lodo, veneno). As ondas são ruído 3D no espaço
// do mundo, sem projeção por eixo: o mesmo tamanho em qualquer bloco e sem quadriculado em formas curvas
// (a esfera da amostra). O relevo entra direto na normal, pelo gradiente do ruído.
// `emissivo` > 0 faz a lava: crosta escura (cor_fundo) com veios estreitos que brilham na `cor`.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;

uniform vec4 cor : source_color = vec4(0.16, 0.62, 0.78, 1.0);
uniform vec4 cor_fundo : source_color = vec4(0.04, 0.22, 0.36, 1.0);
uniform float escala = 0.6;
uniform float velocidade = 0.35;
uniform float relevo : hint_range(0.0, 2.0) = 0.6;
uniform float rugosidade : hint_range(0.0, 1.0) = 0.06;
uniform float emissivo : hint_range(0.0, 16.0) = 0.0;

varying vec3 wpos;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float ruido3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), u.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), u.x), u.y);
	float b = mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), u.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), u.x), u.y);
	return mix(a, b, u.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		v += a * ruido3(p);
		p = p * 2.03 + vec3(17.1, 9.2, 4.7);
		a *= 0.5;
	}
	return v;
}

// Altura das ondas num ponto do mundo: duas camadas andando em direções diferentes.
float onda(vec3 p) {
	float t = TIME * velocidade;
	return fbm3(p * escala + vec3(t, t * 0.3, t * 0.6)) * 0.6 + fbm3(p * escala * 1.7 - vec3(t * 0.8, -t * 0.2, -t * 0.4)) * 0.4;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h = onda(wpos);
	float e = 0.04;
	vec3 g = vec3(onda(wpos + vec3(e, 0, 0)) - h, onda(wpos + vec3(0, e, 0)) - h, onda(wpos + vec3(0, 0, e)) - h) / e;
	// Só a parte do gradiente que corre na superfície entorta a normal (em espaço de vista).
	vec3 gv = (VIEW_MATRIX * vec4(g, 0.0)).xyz;
	gv -= NORMAL * dot(gv, NORMAL);
	NORMAL = normalize(NORMAL - gv * relevo * 0.35);
	ROUGHNESS = rugosidade;
	SPECULAR = 0.6;
	if (emissivo > 0.0) {
		// Lava: crosta escura; os veios (as partes baixas, numa faixa estreita) brilham.
		float veio = 1.0 - smoothstep(0.36, 0.46, h);
		ALBEDO = mix(cor_fundo.rgb, cor_fundo.rgb * 1.6, smoothstep(0.5, 0.8, h));
		EMISSION = cor.rgb * emissivo * veio * veio;
		ROUGHNESS = mix(rugosidade, 0.4, veio);
	} else {
		ALBEDO = mix(cor_fundo.rgb, cor.rgb, smoothstep(0.25, 0.75, h));
	}
}

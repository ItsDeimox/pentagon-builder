shader_type spatial;
// Brilho que pulsa: um exemplo de material de shader para o seletor.
uniform vec4 cor : source_color = vec4(0.2, 0.8, 1.0, 1.0);
uniform float velocidade = 2.0;

void fragment() {
	float p = 0.5 + 0.5 * sin(TIME * velocidade);
	ALBEDO = cor.rgb * 0.35;
	EMISSION = cor.rgb * (0.3 + 1.2 * p);
}

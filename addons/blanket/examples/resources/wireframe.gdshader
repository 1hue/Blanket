shader_type spatial;
render_mode wireframe, unshaded;

uniform vec3 albedo : source_color = vec3(1.0);

void fragment() {
	ALBEDO = albedo * COLOR.rgb;
}

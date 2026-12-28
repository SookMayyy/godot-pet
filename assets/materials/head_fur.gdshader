shader_type spatial;

uniform vec4 white_color : source_color = vec4(0.95, 0.95, 0.97, 1.0);
uniform vec4 blue_color : source_color = vec4(0.36, 0.66, 0.90, 1.0);
uniform float part_height : hint_range(0.0, 1.0) = 0.55;
uniform float part_slope : hint_range(0.0, 2.0) = 1.0;
uniform float min_height : hint_range(-0.5, 0.8) = 0.1;

varying vec3 mesh_dir;

void vertex() {
	mesh_dir = normalize(VERTEX);
}

void fragment() {
	float edge = max(part_height - part_slope * abs(mesh_dir.x), min_height);
	float blue_mask = smoothstep(edge - 0.02, edge + 0.02, mesh_dir.y);
	ALBEDO = mix(white_color.rgb, blue_color.rgb, blue_mask);
	ROUGHNESS = 0.85;
}

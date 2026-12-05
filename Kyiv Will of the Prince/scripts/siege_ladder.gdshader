shader_type canvas_item;

uniform float bottom_taper = 0.18;
uniform float bottom_shade = 0.78;

void vertex() {
	VERTEX.x *= mix(1.0, 1.0 - bottom_taper, UV.y);
}

void fragment() {
	vec4 ladder_color = texture(TEXTURE, UV) * COLOR;
	float depth_shade = smoothstep(0.55, 1.0, UV.y);
	ladder_color.rgb *= mix(1.0, bottom_shade, depth_shade);
	COLOR = ladder_color;
}

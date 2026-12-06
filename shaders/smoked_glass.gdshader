shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur_amount : hint_range(0.0, 5.0) = 2.4;
uniform vec4 smoke_tint : source_color = vec4(0.957, 0.937, 0.902, 0.76);

void fragment() {
	vec4 blurred = textureLod(screen_texture, SCREEN_UV, blur_amount);
	vec3 smoked = mix(blurred.rgb, smoke_tint.rgb, smoke_tint.a);
	COLOR = vec4(smoked, 1.0);
}

shader_type canvas_item;

// recolours the hedgehog for the other universe davens. placeholder until real art
uniform vec4 tint : source_color = vec4(1.0);
uniform float amount : hint_range(0.0, 1.0) = 0.0;

// keeps modulate working, otherwise locked davens show up in full colour
varying vec4 node_color;

void vertex() {
	node_color = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float light = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 recolored = tint.rgb * clamp(light * 2.3, 0.0, 1.0);
	COLOR = vec4(mix(tex.rgb, recolored, amount), tex.a) * node_color;
}

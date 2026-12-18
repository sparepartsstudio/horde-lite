shader_type canvas_item;
// Used by HordeBatch. Each instance's custom data holds: x = animation frame, y = hit flash (0..1).
// The texture is a horizontal strip of `frames` equal frames.

uniform float frames = 1.0;
varying float v_flash;

void vertex() {
	float f = floor(INSTANCE_CUSTOM.x + 0.5);
	UV = vec2((UV.x + f) / frames, UV.y);
	v_flash = INSTANCE_CUSTOM.y;
}

void fragment() {
	// COLOR already holds the texture color times the instance color here
	COLOR.rgb = mix(COLOR.rgb, vec3(1.0), v_flash);
}

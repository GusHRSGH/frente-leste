shader_type canvas_item;
// Whose land it is, out of the provinces and who holds them, with the steps of the borders rounded off.
uniform sampler2D ids : filter_nearest, repeat_disable;
uniform sampler2D who : filter_nearest, repeat_disable;
void fragment() {
	vec2 px = 1.0 / vec2(textureSize(ids, 0));
	float sum = 0.0, all = 0.0, any = 0.0;
	for (int y = -5; y <= 5; y++) for (int x = -5; x <= 5; x++) {
		vec2 o = vec2(float(x), float(y));
		float w = exp(-dot(o, o) / 15.0);
		vec3 c = texture(ids, UV + o * 2.2 * px).rgb;
		int id = int(c.r * 255.0 + 0.5) + int(c.g * 255.0 + 0.5) * 256;
		any += w;
		if (id > 0) { sum += texelFetch(who, ivec2(id, 0), 0).r * w; all += w; }
	}
	COLOR = vec4(all > 0.0 ? sum / all : 0.0, all / any, 0.0, 1.0);
}

shader_type spatial;
render_mode unshaded, cull_disabled;
// The hole left by a turret: a disc that shows the inside of a round well, worked out along the view ray.
// The disc lies in the model's XZ plane, radius 1; the well goes down along -Y.

uniform float depth = 1.1;  // against the radius
uniform float glow = 0.0;  // embers at the bottom
uniform vec3 sky = vec3(0.5);

varying vec3 eye;
varying vec3 here;

void vertex() {
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	here = VERTEX;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float grit(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	if (length(here.xz) > 1.0) discard;
	vec3 d = normalize(here - eye);
	d.y = min(d.y, -0.02);
	float A = dot(d.xz, d.xz), B = dot(here.xz, d.xz), C = dot(here.xz, here.xz) - 1.0;
	float wall = (-B + sqrt(max(B * B - A * C, 0.0))) / max(A, 1e-4);
	float bottom = -depth / d.y;
	vec3 p = here + d * min(wall, bottom);
	float down = clamp(-p.y / depth, 0.0, 1.0);
	vec3 col;
	if (wall < bottom) {  // racks, ribs and burnt paint on the side
		float a = atan(p.z, p.x);
		float rib = smoothstep(0.42, 0.48, abs(fract(a * 2.2) - 0.5));
		float shelf = smoothstep(0.05, 0.02, abs(down - 0.45));
		float n = grit(vec2(a * 9.0, p.y * 9.0));
		col = mix(vec3(0.050, 0.040, 0.034), vec3(0.12, 0.060, 0.032), n) * (1.0 + rib * 0.9 + shelf * 1.2);
	} else {  // wreckage on the floor
		float n = grit(p.xz * 5.0) * 0.6 + grit(p.xz * 13.0) * 0.4;
		col = mix(vec3(0.012), vec3(0.075, 0.052, 0.038), smoothstep(0.35, 0.8, n));
		col += vec3(1.0, 0.20, 0.03) * glow * smoothstep(0.58, 0.85, grit(p.xz * 7.0 + 3.0)) * 1.4;
	}
	ALBEDO = col * sky * mix(1.5, 0.35, down);
}

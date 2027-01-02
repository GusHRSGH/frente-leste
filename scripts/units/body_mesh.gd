extends RefCounted
## Builds the soldier's body in code: one continuous skinned mesh (skeleton weights blend
## across the joints so knees and elbows fold instead of breaking apart), the face, the
## uniform, the kit and the rank insignia, all as vertex colours on one shared shader.
## Three levels of detail share the same skeleton. Meshes are cached: soldiers who look
## alike share one mesh, so a battle builds a few dozen of them, not hundreds.
##
## Rest pose: standing straight, arms hanging, facing -Z, feet on y = 0, about 1.78 m tall.

const NB := 47
## name, parent, offset from the parent (metres, rest pose)
const BONES := [
	["root", -1, Vector3(0.0, 0.0, 0.0)],
	["pelvis", 0, Vector3(0.0, 0.96, 0.0)],
	["spine", 1, Vector3(0.0, 0.10, 0.0)],
	["chest", 2, Vector3(0.0, 0.20, 0.0)],
	["neck", 3, Vector3(0.0, 0.22, 0.0)],
	["head", 4, Vector3(0.0, 0.09, 0.0)],
	["jaw", 5, Vector3(0.0, 0.045, -0.03)],
	["upperarm_l", 3, Vector3(-0.185, 0.165, 0.0)],
	["forearm_l", 7, Vector3(0.0, -0.29, 0.0)],
	["hand_l", 8, Vector3(0.0, -0.255, 0.0)],
	["upperarm_r", 3, Vector3(0.185, 0.165, 0.0)],
	["forearm_r", 10, Vector3(0.0, -0.29, 0.0)],
	["hand_r", 11, Vector3(0.0, -0.255, 0.0)],
	["thigh_l", 1, Vector3(-0.095, -0.06, 0.0)],
	["shin_l", 13, Vector3(0.0, -0.43, 0.0)],
	["foot_l", 14, Vector3(0.0, -0.41, 0.0)],
	["thigh_r", 1, Vector3(0.095, -0.06, 0.0)],
	["shin_r", 16, Vector3(0.0, -0.43, 0.0)],
	["foot_r", 17, Vector3(0.0, -0.41, 0.0)],
]
const ROOT := 0
const PELVIS := 1
const SPINE := 2
const CHEST := 3
const NECK := 4
const HEAD := 5
const JAW := 6
const UA_L := 7
const FA_L := 8
const HA_L := 9
const UA_R := 10
const FA_R := 11
const HA_R := 12
const TH_L := 13
const SH_L := 14
const FT_L := 15
const TH_R := 16
const SH_R := 17
const FT_R := 18
## Fingers: per hand thumb, index, middle, ring, little; two bones each.
## Left hand bones 19..28, right hand 29..38.
const FINGER_BASE := [19, 29]
const FINGERS := [
	# z offset (forward is -Z), base length, tip length
	[-0.030, 0.035, 0.030],  # thumb
	[-0.022, 0.042, 0.034],
	[-0.007, 0.046, 0.036],
	[0.008, 0.043, 0.033],
	[0.022, 0.034, 0.028],
]
const PALM := 0.085
## The last joint of the fingers (not of the thumb): bones 39..42 left, 43..46 right. Only the drawn hands use it.
const TIP_BASE := 39
const FINGER_TIP := 0.56  # where it sits in the second length

# Material ids, read by the shader (UV.x).
const CLOTH := 0.0
const SKIN := 1.0
const LEATHER := 2.0
const METAL := 3.0
const EYE := 4.0
const HAIR := 5.0
const MOUTH := 6.0

const SHADER_CODE := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
instance uniform float dark = 0.0;
instance uniform float mud = 0.0;
instance uniform float wet = 0.0;
instance uniform float dust = 0.0;
instance uniform vec4 cloth_tint : source_color = vec4(1.0);
instance uniform vec4 skin_tint : source_color = vec4(1.0);
instance uniform float burn = 0.0;
varying float v_id;
varying float v_h;
varying float v_n;

void vertex() {
	v_id = UV.x;
	v_h = UV.y;
	v_n = UV2.x;
}

void fragment() {
	// Vertex colours are written in sRGB, like the rest of the game's colours.
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	int id = int(v_id + 0.5);
	float rough = 0.92;
	float spec = 0.18;
	float clothy = 0.0;
	if (id == 0) { c *= cloth_tint.rgb; clothy = 1.0; }
	else if (id == 1) { c *= skin_tint.rgb; rough = 0.62; spec = 0.32; }
	else if (id == 2) { rough = 0.58; spec = 0.35; clothy = 0.6; }
	else if (id == 3) { rough = 0.5; spec = 0.45; }
	else if (id == 4) { rough = 0.2; spec = 0.6; }
	else if (id == 5) { rough = 0.8; }
	// Mud climbs the boots and trousers as the battle goes on.
	float edge = mud * 0.62 + (v_n - 0.5) * 0.1;
	float m = (1.0 - smoothstep(edge - 0.05, edge + 0.03, v_h)) * step(0.01, mud);
	if (id != 1 && id != 4 && id != 6) {
		c = mix(c, vec3(0.21, 0.16, 0.11) * (0.8 + v_n * 0.35), m * 0.85);
		rough = mix(rough, 0.97, m);
	}
	c = mix(c, vec3(0.52, 0.47, 0.39), dust * 0.4 * clothy);
	// Rain soaks the cloth: darker and with a dull sheen.
	c *= mix(1.0, 0.68, wet * clothy);
	rough = mix(rough, 0.42, wet * clothy);
	spec = mix(spec, 0.4, wet * clothy);
	c = mix(c, vec3(0.04, 0.035, 0.03), burn * (0.4 + 0.6 * v_n));
	c *= 1.0 - dark;
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
"""

## The bodies from Blender: their own picture, and over it what makes each man himself (shade of his
## uniform, trousers, skin, beard) and what the battle does to him (mud, dust, rain, soot, blood).
## UV2 holds the place on the body at rest, x and y in metres; COLOR.b is z + 0.5 and COLOR.r what is left of it below 1/255. MASK: tools/uniform_paint.py.
const UNIFORM_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D col_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D mask_tex : filter_linear_mipmap;
uniform sampler2D nrm_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D aux_tex : hint_default_white, filter_linear_mipmap;
uniform sampler2D twill_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D portrait : source_color, filter_linear_mipmap_anisotropic;
uniform float portrait_center = 0.0;
uniform vec4 fasteners;  // button row heights in the scanned jacket
uniform vec4 pocket;     // half spacing, top, button height, bottom
uniform bool field_grey = false;
uniform bool tanker = false;
uniform vec3 fill = vec3(0.0);  // see set_fill_light()
uniform float winter_coat = 0.0;
instance uniform vec4 cloth_tint = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 skin_tint = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 weather = vec4(0.0);
instance uniform vec4 marks = vec4(0.0);
instance uniform vec4 wound = vec4(0.0);
instance uniform vec4 bands = vec4(0.0);
instance uniform float chest_band = 0.0;
// Under a hat there is no hair: how low the hat comes at his brow, his temple, his ear and his nape, 0 = bareheaded.
instance uniform vec4 tuck = vec4(0.0);
// Living eyes: where he looks (right, up: -1 to 1), how far the lids are shut, 1 = he has them.
instance uniform vec4 eyes = vec4(0.0);
// What sets his uniform apart: sweat, a patch on the left knee, one on the right (0 or 1), and a number of his own.
instance uniform vec4 own = vec4(0.0);
// Another uniform over the same body (Wardrobe): colour of tunic and trousers and how strongly it takes,
// then the kind of suit, a dark green collar, and a number of his own that moves the print.
instance uniform vec4 coat_dye = vec4(0.0);
instance uniform vec4 legs_dye = vec4(0.0);
instance uniform vec4 suit = vec4(0.0);
uniform vec2 tone = vec2(0.06, 0.05);  // how light tunic and trousers are in this body's picture
uniform sampler2D camo_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 eye_at = vec3(0.0);  // x of the one on his left, x of the one on his right, height; 0 = not measured
uniform vec3 iris : source_color = vec3(0.120, 0.092, 0.064);
// Where this body's collar ends: point and shoulder end of each leaf (his right, his left), and where both meet the throat.
uniform vec4 leaf_r = vec4(0.0);
uniform vec4 leaf_l = vec4(0.0);
uniform vec4 throat = vec4(0.0);
uniform sampler2D badge_tex : filter_linear_mipmap_anisotropic;  // tools/insignia.py
varying vec3 at;
varying float arm;
varying vec2 pic;  // where on the front of him, in metres: finer than the colour channel can say

void vertex() {
	pic = UV2;
	at = vec3(UV2.x, UV2.y, COLOR.b + COLOR.r / 255.0 - 0.5);
	arm = COLOR.a;
	// Fit the jaw, cheekbones, brow and nose in the scan's rest coordinates.
	// The eyes and the hat line must stay fixed for the look and equipment rigs.
	if (at.y > 1.46 && eye_at.z > 0.0 && at.z < -0.03) {
		vec2 q = vec2(abs(at.x), at.y - eye_at.z);
		float face = smoothstep(-0.05, -0.13, at.z) * smoothstep(-0.159, -0.118, q.y);
		float wide = own.w * 2.0 - 1.0;
		float jaw = smoothstep(-0.03,-0.075,q.y) * smoothstep(0.012,0.055,q.x);
		float cheek = smoothstep(0.04,0.0,abs(q.y+0.032)) * smoothstep(0.018,0.048,q.x);
		float nose = smoothstep(0.024,0.006,q.x) * smoothstep(0.042,0.0,abs(q.y+0.033));
		float brow = smoothstep(0.018,0.0,abs(q.y-0.018)) * smoothstep(0.07,0.05,q.x);
		VERTEX += NORMAL * face * (wide * (0.005*jaw + 0.003*cheek) + (0.003 - 0.003*wide)*nose + 0.002*brow);
	}
	if (at.y > 0.74 && at.y < 1.47 && arm < 0.45) {
		// The jacket draws in under the belt, with more volume above it and at the hem.
		float waist = smoothstep(0.105, 0.008, abs(at.y-1.015));
		float skirt = smoothstep(0.75,0.82,at.y)*smoothstep(1.0,0.84,at.y);
		float chest = smoothstep(1.09,1.20,at.y)*smoothstep(1.43,1.33,at.y);
		float bellows = 0.0;
		if (pocket.x > 0.0 && suit.x < 1.5 && at.z < -0.045) {
			float u = abs(abs(at.x) - pocket.x);
			float panel = (1.0-smoothstep(0.040,0.064,u)) * smoothstep(pocket.w-0.008,pocket.w+0.015,at.y);
			float flap = 1.0 - smoothstep(0.013,0.029,abs(at.y-pocket.z));
			bellows = panel * (1.0-smoothstep(pocket.y-0.01,pocket.y+0.01,at.y)) * (0.004+0.004*flap);
		}
		VERTEX += NORMAL * (0.006*skirt - 0.003*waist + 0.002*chest + bellows);
	}
	if (suit.y > 1.5) {  // ankle boots and puttees (or gaiters) instead of the wide shaft of a jackboot
		VERTEX -= NORMAL * 0.011 * smoothstep(0.12, 0.17, at.y) * smoothstep(0.45, 0.40, at.y);
	}
	if (suit.x > 0.5 && at.y < 1.44) {  // cut wide and pulled over the uniform; drawn in at belt, wrist and boot
		float belt = smoothstep(0.035, 0.10, abs(at.y - 1.02) + 0.2 * step(0.5, arm));
		if (suit.x < 1.5) {
			VERTEX += NORMAL * 0.011 * belt * smoothstep(0.40, 0.50, at.y) * smoothstep(1.44, 1.40, at.y) * mix(1.0, smoothstep(0.94, 1.0, at.y), step(0.5, arm));
		} else if (suit.x > 2.5 && suit.x < 3.5) {
			float hem = smoothstep(0.78, 0.84, at.y);
			VERTEX += NORMAL * mix((0.014 + 0.012 * smoothstep(1.0, 0.82, at.y)) * belt * hem, 0.017 * smoothstep(1.17, 1.20, at.y), step(0.5, arm)) * smoothstep(1.44, 1.39, at.y);
		}
	}
}

// The print of a camouflage cloth, wrapped round trunk, arm or leg.
vec3 print_at(float size) {
	float is_arm = step(0.5, arm);
	float leg = step(at.y, 0.86) * (1.0 - is_arm);
	float side = sign(at.x);
	vec2 c = vec2(at.x - side * (is_arm * 0.185 + leg * 0.097), at.z);
	float r = mix(mix(0.165, 0.085, leg), 0.058, is_arm);
	vec2 q = vec2(atan(c.x * mix(1.0, side, max(is_arm, leg)), -c.y) * r + side * (is_arm * 0.43 + leg * 0.21), at.y) / size + vec2(suit.w * 7.3, suit.w * 3.1);
	float px = length(fwidth(at)) / size * 1024.0;
	return textureLod(camo_tex, q, clamp(log2(max(px, 1.0)), 0.0, 6.0)).rgb;
}

// A strip of linen wound round a limb: how much of it is on, from 0 to 1.
float strip(float y, float half_w, vec2 out_of_axis, float on) {
	float turn = atan(out_of_axis.y, out_of_axis.x) / 6.2832 + 0.5;
	return smoothstep(half_w + 0.003, half_w - 0.001, abs(y)) * step(0.001, on) * smoothstep(on * 1.05, on * 1.05 - 0.04, turn);
}

float h3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}
float n3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

const vec3 GREY_BRAID = vec3(0.128, 0.134, 0.112);
const vec3 SILVER = vec3(0.235, 0.235, 0.212);
const vec3 GOLD = vec3(0.300, 0.180, 0.045);
const vec3 BOTTLE = vec3(0.0095, 0.0185, 0.0125);
// Colour of the arm (Wardrobe.ARMS): German piping; Soviet field of the patch and its piping.
const vec3 DE_ARM[8] = vec3[8](vec3(0.0), vec3(0.340, 0.335, 0.300), vec3(0.005), vec3(0.010, 0.018, 0.066), vec3(0.220, 0.014, 0.012), vec3(0.075, 0.150, 0.250), vec3(0.330, 0.095, 0.115), vec3(0.045, 0.125, 0.026));
const vec3 SU_ARM[8] = vec3[8](vec3(0.0), vec3(0.145, 0.0085, 0.021), vec3(0.006), vec3(0.008, 0.023, 0.012), vec3(0.006), vec3(0.007), vec3(0.042, 0.098, 0.030), vec3(0.012, 0.034, 0.125));
const vec3 SU_EDGE[8] = vec3[8](vec3(0.0), vec3(0.006), vec3(0.012, 0.034, 0.150), vec3(0.195, 0.010, 0.009), vec3(0.195, 0.010, 0.009), vec3(0.195, 0.010, 0.009), vec3(0.165, 0.009, 0.028), vec3(0.006));

vec4 over(vec4 under, vec3 col, float on) {
	return vec4(mix(under.rgb, col, on), max(under.a, on));
}
// Inside a box, with an edge one pixel soft.
float box_at(vec2 p, vec2 half_size, float px) {
	vec2 q = abs(p) - half_size;
	return smoothstep(px, -px, max(q.x, q.y));
}

// Everything sewn on the coat. Code: arm + 16 * rank + 256 * style (see Wardrobe.badge). a = how much of it covers the cloth.
vec4 badge(int code, float left_x) {
	vec4 o = vec4(0.0);
	int arm_k = min(code % 16, 7);
	int rank = (code / 16) % 16;
	int style = (code / 256) % 16;
	bool german = style < 5;
	float px = clamp(max(fwidth(pic.x), fwidth(pic.y)), 0.0002, 0.02);
	float on_arm = step(0.5, arm);
	// --- the collar
	if (on_arm < 0.5 && at.z < 0.0 && at.y > 1.36 && leaf_r.y > 0.5) {
		bool his_right = pic.x > 0.5 * (throat.x + throat.z);
		vec4 leaf = his_right ? leaf_r : leaf_l;
		vec2 meet = his_right ? throat.xy : throat.zw;
		vec2 u = normalize(leaf.zw - leaf.xy);
		vec2 v = vec2(-u.y, u.x);
		v *= sign(dot(meet - leaf.xy, v));
		vec2 w = normalize(meet - leaf.xy);
		vec2 n = vec2(-w.y, w.x);
		n *= sign(dot(leaf.zw - leaf.xy, n));
		vec2 q = pic - leaf.xy;
		float deep = dot(q, v);    // from the outer edge inwards
		float front = dot(q, n);   // from the front edge backwards
		float along = front / max(0.35, dot(u, n));
		float leaf_on = smoothstep(-px, px, deep) * smoothstep(-px, px, front);
		if (style == 3 || style == 4) {  // Panzer wrap: black patch edged in the colour of the arm, with a skull. Here leaf = middle of the patch.
			vec2 c = pic - leaf.xy;
			float s = his_right ? 1.0 : -1.0;
			c = vec2(c.x + 0.22 * s * c.y, c.y);
			float b = box_at(c, vec2(0.0235, 0.0270), px);
			o = over(o, DE_ARM[arm_k], b);
			o = over(o, style == 3 ? vec3(0.0075) : BOTTLE, box_at(c, vec2(0.0207, 0.0242), px));
			if (style == 4) {  // assault guns: pale bars, as in the US handbook of 1943
				float b2 = box_at(vec2(abs(c.x) - 0.0066, c.y), vec2(0.0046, 0.0185), px);
				o = over(o, GREY_BRAID * 1.10, b2);
				o = over(o, GREY_BRAID * 0.45, box_at(vec2(abs(c.x) - 0.0066, c.y), vec2(0.0004, 0.0170), px));
			} else {
			vec4 t = texture(badge_tex, vec2(0.5 + 0.25 * clamp(0.5 - c.x / 0.034, 0.0, 1.0), clamp(0.5 - c.y / 0.034, 0.0, 1.0)));
			o = over(o, mix(SILVER, vec3(0.010), t.b), t.a * box_at(c, vec2(0.017), px));
			}
		} else if (german) {
			if (style == 1) {
				o = over(o, BOTTLE, leaf_on);
			}
			float band = rank == 3 ? 0.0105 : 0.0;
			if (rank == 3) {  // the braid of a sergeant
				float e = min(deep, front);
				float tr = smoothstep(0.0015 - px, 0.0015 + px, e) * smoothstep(0.0105 + px, 0.0105 - px, e) * leaf_on * step(along, 0.075);
				float weave_t = 0.86 + 0.14 * step(0.5, fract((pic.x + pic.y) * 380.0)) * smoothstep(0.0012, 0.0004, px);
				o = over(o, GREY_BRAID * 1.12 * weave_t, tr);
			}
			vec2 p = vec2(along - 0.0085 - band - 0.0225, deep - 0.0050 - band - 0.0105);
			vec3 bar = rank == 4 ? SILVER : (style == 1 ? GREY_BRAID * 1.10 : GREY_BRAID * 0.82);
			o = over(o, style == 1 ? BOTTLE : vec3(0.030, 0.040, 0.026), box_at(p, vec2(0.0238, 0.0112), px) * leaf_on * (style == 1 || rank == 4 ? 1.0 : 0.0));
			float two = box_at(vec2(p.x, abs(p.y) - 0.0061), vec2(0.0225, 0.0043), px);
			o = over(o, bar, two * leaf_on);
			o = over(o, bar * 0.45, box_at(vec2(p.x, abs(p.y) - 0.0061), vec2(0.0215, 0.0003), px) * leaf_on * smoothstep(0.0022, 0.0006, px));
		} else if (style == 5 || style == 6) {
			bool officer = rank >= 5;
			vec3 field = style == 6 ? vec3(0.082, 0.070, 0.036) : SU_ARM[arm_k];
			vec3 edge = style == 6 ? vec3(0.060, 0.052, 0.027) : SU_EDGE[arm_k];
			if (officer && style == 5) {
				edge = rank >= 10 ? edge : GOLD;
				float e = min(deep, front);  // piping round the collar
				o = over(o, SU_EDGE[arm_k].r > 0.05 ? SU_EDGE[arm_k] : SU_ARM[arm_k], smoothstep(-0.0008, 0.0002, e) * smoothstep(0.0026, 0.0016, e) * step(-0.0008, min(deep, front)));
			}
			vec2 p = vec2(along - 0.0075 - 0.0300, deep - 0.0045 - 0.0118);
			o = over(o, edge, box_at(p, vec2(0.0300, 0.0118), px) * leaf_on);
			o = over(o, field, box_at(p, vec2(0.0278, 0.0096), px) * leaf_on);
			// enamel: triangles for sergeants, squares for lieutenants, bars from captain up
			int count = rank == 0 ? 0 : (officer ? (rank >= 10 ? 3 : (rank >= 8 ? rank - 7 : rank - 4)) : rank);
			for (int k = 0; k < count; k++) {
				vec2 g = p - vec2(-0.0205 + 0.0112 * float(k), 0.0);
				float hit;
				if (!officer) {
					hit = smoothstep(px, -px, max(abs(g.x) * 1.75 + g.y - 0.0045, -g.y - 0.0040));
				} else if (rank >= 8 && rank < 10) {
					hit = box_at(g, vec2(0.0036, 0.0080), px);
				} else {
					hit = box_at(g, vec2(0.0043), px);
				}
				o = over(o, style == 6 ? vec3(0.050, 0.055, 0.026) : vec3(0.27, 0.014, 0.011), hit * leaf_on);
			}
		}
	}
	// --- straps on the shoulders
	if (on_arm < 0.6 && at.y > 1.36 && (german || style == 7)) {
		float wide = style == 7 ? 0.0290 : 0.0225;
		vec2 p = vec2(abs(pic.x) - 0.157, at.z + 0.010);
		float inner_end = -p.x - 0.052;  // rounded towards the neck
		float e = max(max(abs(p.y) - wide, abs(p.x) - 0.052), length(vec2(max(0.0, -p.x - 0.036), p.y)) - wide);
		float pz = max(fwidth(p.x), fwidth(p.y)) + 0.0003;
		float strap = smoothstep(pz, -pz, e);
		if (strap > 0.0) {
			vec3 piping = german ? DE_ARM[arm_k] : (arm_k == 1 ? SU_ARM[1] * 1.15 : (arm_k == 2 || arm_k == 7 ? SU_ARM[arm_k] : SU_EDGE[4]));
			vec3 cloth_s = style == 1 ? BOTTLE : (style == 3 ? vec3(0.008) : (style == 7 ? vec3(0.090, 0.080, 0.040) : vec3(0.036, 0.046, 0.030)));
			o = over(o, piping, strap);
			float in_e = e + (german ? 0.0034 : 0.0030);
			vec3 face = cloth_s;
			if (german && rank == 4) {  // officers: flat silver cords
				face = SILVER * (0.72 + 0.28 * abs(sin(p.y * 3.14159 / 0.0054)));
			} else if (german && rank == 3) {
				face = mix(cloth_s, GREY_BRAID * 1.12, smoothstep(-0.0088 - pz, -0.0088 + pz, in_e));
			} else if (style == 7) {
				if (rank >= 5) {
					face = mix(face, SU_ARM[1] * 0.8, box_at(p, vec2(0.052, 0.0024), pz));
					face = mix(face, vec3(0.30, 0.30, 0.27), smoothstep(pz, -pz, length(vec2(p.x - 0.022, abs(p.y) - 0.012)) - 0.0050));
				} else if (rank > 0) {
					for (int k = 0; k < rank; k++) {
						face = mix(face, vec3(0.16, 0.012, 0.018), box_at(p - vec2(0.018 - 0.0105 * float(k), 0.0), vec2(0.0034, wide - 0.004), pz));
					}
				}
			}
			o = over(o, face, smoothstep(pz, -pz, in_e));
			o = over(o, german ? vec3(0.13, 0.14, 0.12) : vec3(0.10, 0.09, 0.05), smoothstep(pz, -pz, length(p - vec2(-0.041, 0.0)) - 0.0062));
		}
	}
	// --- the eagle on his right breast
	if (german && on_arm < 0.5 && at.z < -0.02) {
		vec2 p = (pic - (style == 3 || style == 4 ? vec2(0.128, 1.352) : vec2(0.080, 1.366))) / vec2(0.090, 0.045);
		if (abs(p.x) < 0.5 && abs(p.y) < 0.5) {
			vec4 t = texture(badge_tex, vec2((0.5 - p.x) * 0.5, 0.5 - p.y));
			vec3 thread_c = rank == 4 ? SILVER : (style == 1 ? GREY_BRAID * 1.15 : GREY_BRAID * 0.85);
			o = over(o, mix(style == 1 ? BOTTLE : (style == 3 ? vec3(0.008) : vec3(0.030, 0.040, 0.026)), thread_c, t.r), t.a);
		}
	}
	// --- sleeves
	if (on_arm > 0.5) {
		vec2 p = vec2(at.z - left_x, pic.y);
		float pz = max(fwidth(at.z), fwidth(pic.y)) + 0.0004;
		if (german && at.x < -0.19 && (rank == 1 || rank == 2)) {  // the chevron of a Gefreiter, two for an Obergefreiter
			float y = pic.y - 1.232 - abs(p.x) * 0.62;
			float back = smoothstep(pz, -pz, max(max(-y - 0.004, pic.y - 1.274), abs(p.x) - 0.040));
			o = over(o, style == 1 ? BOTTLE : (style == 3 ? vec3(0.008) : vec3(0.030, 0.040, 0.026)), back);
			for (int k = 0; k < rank; k++) {
				o = over(o, GREY_BRAID * 1.12, box_at(vec2(p.x, y - 0.0050 - 0.0125 * float(k)), vec2(0.0385, 0.0045), pz) * step(pic.y, 1.273));
			}
		}
		if (style == 5 && rank >= 5 && abs(at.x) > 0.17) {
			if (rank >= 10) {
				vec2 s = (p - vec2(0.0, 0.965)) / 0.055;
				if (abs(s.x) < 0.5 && abs(s.y) < 0.5) {
					vec4 t = texture(badge_tex, vec2(0.75 + 0.25 * (0.5 - s.x), 0.5 - s.y));
					o = over(o, mix(vec3(0.24, 0.011, 0.010), GOLD, t.g), t.a);
				}
			} else {  // red chevrons between gold lace, one for each step
				float y = pic.y - 0.925 - abs(p.x) * 0.75;
				for (int k = 0; k < min(3, rank - 4); k++) {
					float yy = y - 0.0125 * float(k);
					o = over(o, vec3(0.22, 0.011, 0.011), box_at(vec2(p.x, yy), vec2(0.040, 0.0060), pz));
					o = over(o, GOLD, box_at(vec2(p.x, yy + 0.0020), vec2(0.040, 0.0024), pz));
				}
			}
		}
	}
	return o;
}

// Relief in metres, in rest coordinates. Fade the thread before it is subpixel.
float welt(float dist, float along, float pixel) {
	float hem = 1.0 - smoothstep(0.0006,0.0027 + pixel,abs(dist));
	float stitch = (1.0 - smoothstep(0.00035,0.0011 + pixel,abs(dist-0.005))) *
			(0.65 + 0.35*cos(along*1180.0)*(1.0-smoothstep(0.001,0.003,pixel)));
	return (0.29*stitch - 0.42*hem + 0.18*max(0.0,1.0-abs(dist-0.0027)/0.0018));
}

vec3 tailor(vec3 base, float pixel, out float stud) {
	stud = 0.0;
	float x = abs(at.x);
	float y = at.y;
	float detail = 1.0-smoothstep(0.0018,0.006,pixel);
	if (detail <= 0.0 || y > 1.445 || y < 0.33) { return base; }
	float seam = 0.0;
	if (arm > 0.55) {
		seam = welt(y-1.024,at.x+at.z,pixel) * 0.85;
	} else if (y < 0.78 && x > 0.125) {
		seam = welt(at.z-0.006,y,pixel);
	} else if (at.z > 0.064 && y > 0.87) {
		seam = welt(min(x,abs(y-1.339-0.23*x)),x+y,pixel) * 0.75;
	} else if (at.z < -0.052 && y > 1.06 && pocket.x > 0.0 && suit.x < 2.5) {
		float u = abs(x-pocket.x);
		float lip = pocket.z - 0.019 + 0.011*smoothstep(0.003,0.047,u);
		float edge = min(0.055-u,min(pocket.y-y,y-pocket.w));
		float flap = min(0.057-u,min(pocket.y-y,y-lip));
		seam = welt(min(edge,abs(y-lip)),x+y,pixel);
		if (edge > 0.0 && y < lip) {
			seam += (field_grey ? 0.72 : 0.4) * welt(0.014-u,y,pixel);
			seam -= 0.36*(1.0-smoothstep(0.0,0.012,lip-y));
		}
		base *= 1.0 + 0.12*smoothstep(-0.002,0.002,flap);
		float placket = field_grey ? 0.031-at.x : 0.022-x;
		if (field_grey || y > 1.193) { seam += 0.8*welt(placket,y,pixel); }
		vec4 rows = abs(vec4(y)-fasteners);
		float dy = min(min(rows.x,rows.y),min(rows.z,rows.w));
		vec2 pin = u < x ? vec2(u,y-pocket.z) : vec2(x,dy);
		float radius = field_grey ? 0.0118 : 0.0086;
		float r = length(pin)/radius;
		stud = (1.0-smoothstep(0.88,1.0+pixel/radius,r))*detail;
		base *= 0.55 + 0.45*smoothstep(0.88,1.40,r);
		vec3 oxide = field_grey ? vec3(0.055,0.065,0.056) : vec3(0.098,0.066,0.032);
		float light = 1.0 - smoothstep(0.0,1.0,r);
		vec3 disk = oxide*(0.44+1.25*light + 1.25*max(0.0,1.0-abs(r-0.76)*8.0));
		base = mix(base,disk,stud);
	}
	return base * (1.0 + detail*clamp(seam,-0.65,0.5));
}

void fragment() {
	float shade = 0.0;
	if (tuck.x > 0.0 && at.y > 1.5) {
		float turn = degrees(atan(abs(at.x), -(at.z + 0.065)));
		float edge = turn < 45.0 ? mix(tuck.x, tuck.y, turn / 45.0) : (turn < 90.0 ? mix(tuck.y, tuck.z, turn / 45.0 - 1.0) : mix(tuck.z, abs(tuck.w), turn / 90.0 - 1.0));
		if (at.y > edge) {
			discard;
		}
		// Under the brim it is dark, whatever the hour.
		shade = tuck.w < 0.0 ? 0.46 * smoothstep(0.074, 0.030, edge - at.y) : 0.55 * smoothstep(0.030, 0.008, edge - at.y);
	}
	vec3 c = texture(col_tex, UV).rgb;
	vec3 m = texture(mask_tex, UV).rgb;
	vec3 nt = texture(nrm_tex, UV).rgb;
	vec3 aux = texture(aux_tex, UV).rgb;
	float skin = m.r;
	// A narrow strip of the chin was labelled as the green collar in the scan.
	if (at.y > 1.48 && at.y < 1.55 && at.z < -0.068) {
		float jawline = smoothstep(1.481,1.497,at.y) * (1.0-smoothstep(1.521,1.549,at.y));
		jawline *= (1.0-smoothstep(0.048,0.074,abs(at.x))) * smoothstep(0.068,0.091,-at.z);
		c = mix(c,vec3(0.098,0.049,0.031),jawline*(1.0-skin));
		skin = max(skin,jawline);
	}
	float wet_eye = 0.0;
	float lash = 0.0;
	if (eyes.w > 0.5 && at.y > 1.44 && skin > 0.02) {
		// The same registered portrait used by body_paint, sampled at native face resolution.
		if (portrait_center > 0.0) {
			vec2 uv_face = vec2(0.5) - vec2(pic.x, pic.y - portrait_center) / 0.30;
			float face = smoothstep(0.085,0.054,abs(pic.x)) * smoothstep(-0.077,-0.126,at.z);
			face *= smoothstep(-0.132,-0.096,pic.y-eye_at.z) * smoothstep(0.069,0.045,pic.y-eye_at.z);
			vec3 colour = texture(portrait, uv_face).rgb;
			vec3 diffuse = textureLod(portrait, uv_face, 3.2).rgb;
			vec3 albedo = max((colour + 0.42*(colour-diffuse))*vec3(0.56,0.53,0.49),vec3(0.005));
			float tone_ratio = dot(c,vec3(0.30,0.59,0.11))/max(dot(diffuse,vec3(0.17,0.31,0.054)),0.01);
			c = mix(c, albedo * clamp(tone_ratio,0.70,1.12), face * skin * 0.79);
			nt.xy += vec2(n3(at*830.0)-0.5,n3(at*1150.0)-0.5) * 0.06 * face;
		}
		vec2 d = (pic - vec2(pic.x < 0.0 ? eye_at.x : eye_at.y, eye_at.z)) / vec2(0.0140, 0.0140);
		float away = length(d * vec2(0.86, d.y > 0.0 ? 1.9 : 1.5));
		if (eye_at.z > 0.5 && at.z < 0.0 && away < 1.6) {
			float px_e = fwidth(d.y) + 0.004;
			vec3 lid = textureLod(col_tex, UV, 5.2).rgb;
			// The photographed eye goes; a socket in shadow with a heavy lid over it takes its place.
			c = mix(c, lid * vec3(0.86, 0.80, 0.77), smoothstep(1.45, 0.85, away));
			nt = mix(nt, vec3(0.5, 0.5, 1.0), smoothstep(1.5, 1.0, away));
			float out_x = d.x * (pic.x < 0.0 ? -1.0 : 1.0);  // towards the temple
			float arc = max(0.0, 1.0 - d.x * d.x);
			float open_up = 0.34 * pow(arc, 0.75) + 0.03 * out_x;
			float low = -0.23 * arc + 0.03 * out_x;
			float top = mix(open_up, low + 0.02, eyes.z);
			float inside = smoothstep(-px_e, px_e, d.y - low) * smoothstep(-px_e, px_e, top - d.y) * step(abs(d.x), 1.0);
			vec2 ball = d - vec2(eyes.x * 0.30, eyes.y * 0.12 + 0.06);
			float r = length(ball);
			vec3 eye = vec3(0.29, 0.258, 0.224) * (1.0 - 0.50 * d.x * d.x);
			vec3 ring = iris * (0.75 + 0.7 * smoothstep(0.30, -0.30, ball.y));
			eye = mix(eye, ring * 0.35, smoothstep(0.40 + px_e, 0.37, r));
			eye = mix(eye, ring, smoothstep(0.34 + px_e, 0.31, r));
			eye = mix(eye, vec3(0.012), smoothstep(0.17 + px_e, 0.15, r));
			eye *= mix(0.30, 1.0, smoothstep(0.0, 0.26, top - d.y));  // the lid throws a shadow on it
			eye += vec3(0.13) * smoothstep(0.055 + px_e, 0.02, length(d - vec2(eyes.x * 0.27 + 0.10, eyes.y * 0.10 + 0.11)));
			c = mix(c, eye, inside);
			lash = smoothstep(0.075 + px_e, 0.0, abs(d.y - top - 0.02)) * smoothstep(1.12, 0.9, abs(d.x));
			float thin = 0.08 / (0.076 + px_e);  // a line narrower than a pixel gets fainter, not wider: from afar it was black glasses
			lash *= thin;
			c = mix(c, vec3(0.028, 0.018, 0.014), lash * 0.9);
			c *= 1.0 - 0.45 * thin * smoothstep(0.07 + px_e, 0.0, abs(d.y - low + 0.02)) * step(abs(d.x), 1.0) * (1.0 - inside);
			c *= 1.0 - 0.35 * thin * smoothstep(0.08 + px_e, 0.0, abs(d.y - open_up - 0.20)) * smoothstep(1.15, 0.7, abs(d.x));
			wet_eye = inside;
			skin *= 1.0 - max(inside, lash * 0.6);
		}
	}
	float cloth = clamp(m.g + m.b, 0.0, 1.0);
	vec3 far = vec3(marks.z * 37.0);
	float big = n3(at * 7.0 + far);
	float fine = n3(at * 31.0 + far);
	vec2 nxy = nt.xy * 2.0 - 1.0;
	float flat_k = clamp(1.0 - dot(nxy, nxy), 0.0, 1.0);

	vec3 g = mix(vec3(1.0), cloth_tint.rgb, m.g);
	g = mix(g, cloth_tint.rgb * mix(vec3(1.0), vec3(0.95, 1.0, 0.88), cloth_tint.a), m.b);
	c *= mix(g, vec3(1.0), skin);
	// Folds, pockets and the space under the straps hold shadow and dirt; the edges are rubbed pale.
	float ao = aux.r;
	c *= mix(1.0, 0.62 + 0.42 * flat_k, max(cloth, 0.5) * (1.0 - skin * 0.7));
	c *= mix(1.0, smoothstep(-0.25, 0.95, ao), mix(0.75, 0.45, skin));
	c = mix(c, c * 1.22 + 0.006, smoothstep(0.93, 1.0, ao) * (1.0 - skin) * 0.5 * fine);
	c *= 1.0 + (big - 0.5) * 0.22 * cloth;
	float top = smoothstep(1.2, 1.45, at.y) * smoothstep(1.56, 1.48, at.y);
	c = mix(c, c * 1.16 + 0.008, cloth * top * (0.4 + marks.w));
	// Tunic and trousers have separate dye masks. Keep skin, hardware and
	// the original coloured tabs, buttons and medic markings out of the dye.
	float fabric = smoothstep(0.12, 0.82, cloth) * (1.0 - skin) * (1.0 - aux.b);
	float trouser = m.b / max(0.001, m.g + m.b);
	float lightness = dot(c, vec3(0.2126, 0.7152, 0.0722));
	fabric *= (1.0 - smoothstep(0.38, 0.64, lightness)) * (1.0 - smoothstep(1.55, 2.0, c.r / max(c.g, 0.012) - 0.9 * max(coat_dye.a, legs_dye.a)));
	vec3 dye = field_grey ? mix(vec3(0.98, 1.035, 0.92), vec3(1.03, 1.0, 0.93), trouser)
	                      : mix(vec3(1.26, 0.96, 0.63), vec3(1.22, 0.94, 0.66), trouser);
	float depth = field_grey ? mix(1.00, 0.90, trouser) : mix(0.90, 0.82, trouser);
	vec3 dyed = mix(c, lightness * dye, 0.58) * depth;
	if (tanker) {
		dyed = mix(c, dyed, 0.30);
	}
	float tunic = 1.0 - trouser;
	if (suit.x > 1.5 && suit.x < 2.5) {  // in shirt sleeves: what hangs under the belt belongs to the trousers
		tunic *= smoothstep(1.005, 1.015, at.y);
		vec3 soft = textureLod(col_tex, UV, 4.0).rgb;
		dyed *= mix(1.0, dot(soft, vec3(0.2126, 0.7152, 0.0722)) / max(dot(texture(col_tex, UV).rgb, vec3(0.2126, 0.7152, 0.0722)), 0.004), 0.75 * tunic * (1.0 - step(0.5, arm)));
		nt = mix(nt, textureLod(nrm_tex, UV, 3.2).rgb, 0.7 * tunic * (1.0 - step(0.5, arm)));
	}
	if (suit.x > 4.5) {  // drill suit: no pockets on the breast, plain collar
		vec3 soft = textureLod(col_tex, UV, 4.5).rgb;
		float plain = tunic * (1.0 - step(0.5, arm)) * smoothstep(1.10, 1.13, at.y) * smoothstep(0.024, 0.030, abs(pic.x)) * step(at.z, 0.03);
		dyed *= mix(1.0, dot(soft, vec3(0.2126, 0.7152, 0.0722)) / max(dot(texture(col_tex, UV).rgb, vec3(0.2126, 0.7152, 0.0722)), 0.004), 0.9 * plain);
		nt = mix(nt, textureLod(nrm_tex, UV, 4.5).rgb, 0.9 * plain);
	}
	vec4 want_dye = mix(legs_dye, coat_dye, tunic);
	{
		float worn_l = dot(dyed, vec3(0.2126, 0.7152, 0.0722));
		vec3 as_new = want_dye.rgb * clamp(worn_l / mix(tone.y, tone.x, 1.0 - trouser), 0.35, 1.9);
		dyed = mix(dyed, as_new, want_dye.a);
		if (mod(suit.y, 2.0) > 0.5) {
			dyed = mix(dyed, vec3(0.012, 0.024, 0.017) * clamp(worn_l / tone.x, 0.4, 1.8), smoothstep(1.440, 1.446, at.y) * smoothstep(0.105, 0.098, abs(at.x)) * step(0.0, at.z) * tunic * 0.92);
		}
		if (suit.x > 0.5 && suit.x < 1.5) {
			float blot = smoothstep(0.42, 0.58, print_at(0.62).r);
			vec3 cloth_c = mix(vec3(0.056, 0.063, 0.027), vec3(0.020, 0.015, 0.010), blot);
			dyed = cloth_c * mix(1.0, clamp(worn_l / mix(tone.y, tone.x, 1.0 - trouser), 0.4, 1.7), 0.7);
		} else if (suit.x > 2.5 && suit.x < 3.5) {
			float on = tunic * mix(1.0, smoothstep(1.170, 1.176, at.y), step(0.5, arm));
			vec3 p = print_at(0.55);
			vec3 cloth_c = mix(mix(vec3(0.108, 0.095, 0.060), vec3(0.048, 0.030, 0.019), smoothstep(0.2, 0.3, p.g)), vec3(0.031, 0.043, 0.024), smoothstep(0.7, 0.8, p.g));
			cloth_c = mix(cloth_c, vec3(0.036, 0.050, 0.026), p.b * 0.7);
			nt = mix(nt, textureLod(nrm_tex, UV, 3.4).rgb, 0.75 * on);
			dyed = mix(vec3(0.046, 0.051, 0.036) * clamp(worn_l / tone.x, 0.4, 1.8) * tunic + dyed * trouser, cloth_c * mix(1.0, clamp(worn_l / tone.x, 0.5, 1.5), 0.5), on);
		} else if (suit.x > 3.5 && suit.x < 4.5) {  // the striped vest in the opening of the jumper
			float open_v = smoothstep(0.004, -0.004, abs(pic.x) - (pic.y - 1.275) * 0.46) * step(at.z, 0.0) * step(at.y, 1.47) * tunic;
			float stripe = smoothstep(-0.12, 0.12, sin(pic.y * 6.2832 / 0.020));
			dyed = mix(dyed, mix(vec3(0.34, 0.33, 0.30), vec3(0.018, 0.028, 0.070), stripe) * clamp(worn_l / tone.x, 0.4, 1.4), open_v);
			nt = mix(nt, textureLod(nrm_tex, UV, 3.2).rgb, 0.7 * open_v);
		}
	}
	// Fading follows the rest pose, so elbow and knee wear stays put in motion.
	float knees = (1.0 - smoothstep(0.035, 0.15, abs(at.y - 0.51))) * trouser;
	float elbows = (1.0 - smoothstep(0.03, 0.13, abs(at.y - 1.12))) * arm;
	float cuff = (1.0 - smoothstep(0.32, 0.53, at.y + (big - 0.5) * 0.12)) * trouser;
	float wear = max(knees, elbows) * (0.24 + 0.76 * fine) * (0.4 + 0.6 * big);
	{  // on black or blue cloth the same dust would turn it brown
		float deep = dot(want_dye.rgb, vec3(0.2126, 0.7152, 0.0722));
		float dark_cloth = want_dye.a * smoothstep(0.032, 0.020, deep);
		cuff *= 1.0 - 0.6 * dark_cloth;
		wear *= 1.0 - 0.75 * dark_cloth;
	}
	if (tanker) {  // on black cloth the same dust looks like whitewash
		cuff *= 0.35;
		wear *= 0.35;
	}
	dyed *= 0.89 + 0.18 * fine + 0.32 * (big - 0.5);
	if (own.x > 0.0) {  // marched in the sun: dark under the arms, down the back and round the neck
		float s1 = 1.0 - length(vec2((abs(at.x) - 0.165) / 0.075, (at.y - 1.33) / 0.115));
		float s2 = 1.0 - length(vec2(at.x / 0.105, (at.y - 1.30) / 0.19)) - step(at.z, 0.0) * 1.2;
		float s3 = (1.0 - length(vec2(at.x / 0.085, (at.y - 1.395) / 0.10))) * 0.8 - step(0.0, at.z) * 0.6;
		float damp = max(max(s1, s2), s3) + (big - 0.5) * 0.9 + (fine - 0.5) * 0.25 - (1.0 - own.x) * 0.5;
		dyed *= 1.0 - 0.36 * smoothstep(0.0, 0.16, damp) * (1.0 - trouser);
	}
	float mend = at.x < 0.0 ? own.y : own.z;
	if (mend > 0.5 && at.z < 0.02 && at.y < 0.65 && at.y > 0.35) {
		vec2 k = vec2(pic.x - sign(at.x) * 0.097 + 0.010 * sin(own.w * 20.0), pic.y - 0.505 - 0.015 * sin(own.w * 33.0));
		float slant = 0.18 * sin(own.w * 47.0);
		k = vec2(k.x + k.y * slant, k.y - k.x * slant);
		vec2 half_size = vec2(0.040, 0.052) + vec2(0.004) * (fine - 0.5);
		float rim = max(abs(k.x) - half_size.x, abs(k.y) - half_size.y);
		float on = smoothstep(0.0012, -0.0012, rim) * trouser;
		vec3 other = lightness * dye * (own.w < 0.5 ? 0.60 : 1.42) * mix(vec3(1.05, 1.0, 0.92), vec3(0.94, 1.0, 1.04), fract(own.w * 5.0)) * depth;
		dyed = mix(dyed, other * (0.92 + 0.16 * fine), on);
		float along = abs(k.x) - half_size.x > abs(k.y) - half_size.y ? k.y : k.x;
		float stitch = smoothstep(0.0016, 0.0006, abs(rim + 0.0045)) * step(0.45, fract(along * 130.0));
		dyed *= 1.0 - 0.45 * stitch * trouser;
		dyed *= 1.0 - 0.35 * smoothstep(0.004, 0.0, abs(rim)) * trouser;
	}
	dyed = mix(dyed, dyed * 1.22 + vec3(0.033, 0.026, 0.016), wear);
	dyed = mix(dyed, vec3(0.095, 0.070, 0.043), cuff * (0.22 + 0.40 * fine));
	c = mix(c, dyed, fabric);
	float stud = 0.0;
	float pixel = max(length(dFdx(at)),length(dFdy(at)));
	vec3 wool = field_grey ? vec3(0.58,0.68,0.64) : vec3(0.88,0.78,0.68);
	c *= mix(vec3(1.0),wool,fabric * (tanker ? 0.38 : 0.9) * (1.0 - trouser*0.35));
	vec3 tailored = tailor(c,pixel,stud);
	c = mix(c,tailored,max(fabric,stud)*(1.0-skin));
	float even = clamp(dot(dyed, vec3(0.2126, 0.7152, 0.0722)) / max(0.004, dot(mix(vec3(tone.x), coat_dye.rgb, coat_dye.a), vec3(0.2126, 0.7152, 0.0722))), 0.55, 1.35);
	if (leaf_r.y > 0.5 && leaf_r.w < 0.1 && at.z < 0.0 && arm < 0.5 && pic.y > 1.364) {  // under the Panzer jacket: grey shirt, black tie
		float up = pic.y - 1.364;
		float open_v = smoothstep(0.0012, -0.0012, max(pic.x - 0.0076 - 0.43 * up, 0.0063 - 0.53 * up - pic.x)) * smoothstep(1.515, 1.500, pic.y);
		float half_w = pic.y > 1.455 ? mix(0.026, 0.012, clamp((pic.y - 1.455) / 0.026, 0.0, 1.0)) : (pic.y > 1.430 ? mix(0.0135, 0.026, (pic.y - 1.430) / 0.025) : mix(0.0195, 0.0135, clamp((pic.y - 1.39) / 0.040, 0.0, 1.0)));
		float tie = smoothstep(0.0012, -0.0012, abs(pic.x + 0.0055) - half_w) * smoothstep(1.484, 1.480, pic.y);
		c = mix(c, mix(vec3(0.086, 0.090, 0.085), vec3(0.0085), tie) * even, open_v * smoothstep(0.25, 0.6, cloth) * (1.0 - skin));
	}
	if (suit.z > 0.5) {
		vec4 sewn = badge(int(suit.z + 0.5), -0.006);
		sewn.a *= smoothstep(0.25, 0.6, cloth) * (1.0 - skin);
		c = mix(c, sewn.rgb * even, sewn.a * 0.96);
	}

	// Leather is black under its dust; short boots leave the leg to a wound strip or a canvas gaiter.
	float shaft = (1.0 - skin) * (1.0 - smoothstep(0.12, 0.82, cloth)) * smoothstep(0.47, 0.45, at.y);
	float leather = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, leather * vec3(0.80, 0.80, 0.84), 0.78 * shaft);
	float wound_on = 0.0;
	if (suit.y > 1.5) {
		float side_l = sign(at.x);
		float round_l = atan(at.x - side_l * 0.10, -at.z - 0.02) / 6.2832;
		float ply = 0.62 + 0.50 * fine;
		if (suit.y < 3.5) {
			wound_on = shaft * smoothstep(0.116, 0.122, at.y);
			float turn_l = fract((at.y + side_l * round_l * 0.048) / 0.048);
			c = mix(c, vec3(0.062, 0.056, 0.030) * ply * mix(0.42, 1.0, smoothstep(0.0, 0.10, turn_l)) * (0.86 + 0.14 * turn_l), wound_on);
		} else {
			wound_on = shaft * smoothstep(0.116, 0.122, at.y);
			float strap_l = min(abs(at.y - 0.155), abs(at.y - 0.215));
			vec3 canvas = vec3(0.066, 0.068, 0.046) * mix(0.35, 1.0, smoothstep(0.004, 0.006, strap_l));
			vec3 above = legs_dye.a > 0.0 ? legs_dye.rgb : vec3(tone.y);
			c = mix(c, mix(canvas, above, smoothstep(0.243, 0.248, at.y)) * ply, wound_on);
		}
	}

	// Texture coordinates follow the skinned mesh. Use the same thread density
	// on both atlases, with filtered height gradients fading at tactical zoom.
	vec2 weave_uv = UV * (field_grey ? 9.0 : 11.0);
	vec2 dx = dFdx(weave_uv);
	vec2 dy = dFdy(weave_uv);
	vec2 texels = vec2(textureSize(twill_tex, 0));
	float footprint = max(length(dx * texels), length(dy * texels));
	float weave = fabric * (1.0 - smoothstep(3.5, 13.0, footprint));
	float thread = 0.0;
	if (weave > 0.01) {
		float h = textureGrad(twill_tex, weave_uv, dx, dy).r;
		vec2 step_uv = 2.0 / texels;
		vec2 grad = vec2(textureGrad(twill_tex, weave_uv + vec2(step_uv.x, 0.0), dx, dy).r,
		                 textureGrad(twill_tex, weave_uv + vec2(0.0, step_uv.y), dx, dy).r) - h;
		thread = (h - 0.48) * weave;
		c *= 1.0 + thread * (field_grey ? 0.70 : 0.80);
		nt.xy = clamp(nt.xy - grad * (0.23 * weave), vec2(0.0), vec2(1.0));
	}
	// Preserve the fine wool nap above the woven base for inspection views.
	float px = max(length(dFdx(UV)), length(dFdy(UV))) * 2048.0;
	float near = 1.0 - smoothstep(0.35, 1.5, px);
	if (near > 0.0 && fabric > 0.05) {  // wool: a nap of short fibres over the twill, no printed grid
		vec3 q = at * vec3(620.0, 260.0, 620.0);
		float nap = n3(q);
		float nap2 = n3(at * 1450.0);
		float twill = sin((at.y + (at.x + at.z) * 0.8) * 3400.0) * smoothstep(0.7, 0.2, px);
		c *= 1.0 + near * fabric * ((nap - 0.5) * 0.20 + (nap2 - 0.5) * 0.16 + twill * 0.05 + (fine - 0.5) * 0.12);
		nt.xy += near * fabric * vec2(nap - 0.5, nap2 - 0.5) * 0.16;
	}
	// Skin: each his own, tanned by a summer of marching, some unshaven.
	c = mix(c, c * skin_tint.rgb * vec3(1.20, 1.27, 1.30), skin);
	// Weeks without washing: grime in the hollows, smudges on cheek, brow and knuckles.
	float grime = smoothstep(0.42, 0.78, big * 0.45 + fine * 0.35 + 0.35 * (1.0 - ao)) * (0.45 + 0.75 * weather.z + 0.4 * weather.x);
	grime *= eyes.w > 0.5 && at.y > 1.44 ? 0.45 : 1.0;  // hands may be spotted, a face is not camouflage
	c = mix(c, c * vec3(0.60, 0.53, 0.45), skin * clamp(grime, 0.0, 0.8));
	float jaw = smoothstep(1.555, 1.525, at.y) * smoothstep(1.44, 1.47, at.y) * step(at.z, 0.02);
	c = mix(c, c * vec3(0.5, 0.5, 0.52), skin * jaw * skin_tint.a * (0.6 + 0.4 * fine));

	if (eyes.w > 0.5 && at.y > 1.44) {
		// Days without a razor, and what powder, sweat and earth leave on a face.
		float face = skin * step(at.z, 0.02);
		vec2 fp = vec2(abs(pic.x), pic.y - eye_at.z);
		float chin = smoothstep(-0.052, -0.074, fp.y + 0.35 * max(0.0, fp.x - 0.045) * -1.0);
		float cheek = smoothstep(0.040, 0.058, fp.x) * smoothstep(-0.020, -0.045, fp.y);
		float lips = 1.0 - smoothstep(0.034, 0.026, fp.x) * smoothstep(0.017, 0.010, abs(fp.y + 0.072));
		float beard = max(chin, cheek) * lips * smoothstep(-0.18, -0.13, fp.y) * eyes.w;
		c = mix(c, c * vec3(0.40, 0.37, 0.36), face * beard * clamp(skin_tint.a * 1.5, 0.0, 1.0) * (0.72 + 0.4 * n3(at * vec3(420.0, 260.0, 420.0))));
		float smear = smoothstep(0.30, 0.85, n3(at * vec3(15.0, 24.0, 15.0) + far) * 0.75 + n3(at * 60.0 + far) * 0.25);
		float brow = smoothstep(0.010, 0.030, fp.y);
		c = mix(c, vec3(0.060, 0.047, 0.036), skin * clamp(min(smear * lips * (0.18 + 0.30 * weather.x + 0.8 * weather.w), 0.30 + 0.4 * weather.w) + (brow * 0.25 + 0.30 * smoothstep(0.0, 0.05, at.z)), 0.0, 0.72));
		// The brim keeps brow and eyes in the dark.
		c *= 1.0 - 0.26 * step(tuck.w, -0.001) * smoothstep(-0.030, 0.012, fp.y) * step(at.z, 0.02);
	}
	float rough = clamp(aux.g + (fine - 0.5) * 0.12, 0.05, 1.0);
	rough = mix(rough,0.41,stud);
	float spec = mix(mix(0.2, 0.42, aux.b), 0.4, skin);
	rough = mix(rough, clamp(0.92 + thread * 0.32 - wear * 0.09, 0.74, 1.0), fabric);
	spec = mix(spec, 0.16, fabric);
	rough = mix(rough, 0.95, wound_on);
	spec = mix(spec, 0.14, wound_on);
	// Tourniquets and bandages (SoldierModel.set_band): left arm, right arm, left leg, right leg, chest.
	float band = 0.0;
	if (bands.x + bands.y + bands.z + bands.w + chest_band > 0.0) {
		float is_arm = smoothstep(0.42, 0.58, arm);
		float side = sign(at.x);
		float edge_y = 0.0;
		float on_arm = strip(at.y - 1.18, 0.024, vec2(at.x - side * 0.185, at.z), side < 0.0 ? bands.x : bands.y) * is_arm;
		float on_leg = strip(at.y - 0.655, 0.029, vec2(at.x - side * 0.095, at.z), side < 0.0 ? bands.z : bands.w) * (1.0 - is_arm);
		float on_chest = strip(at.y - 1.2, 0.05, at.xz, chest_band) * (1.0 - is_arm);
		edge_y = on_arm > 0.0 ? abs(at.y - 1.18) / 0.024 : (on_leg > 0.0 ? abs(at.y - 0.655) / 0.029 : abs(at.y - 1.2) / 0.05);
		band = max(max(on_arm, on_leg), on_chest);
		// Three turns lying over each other, drawn tight, a little blood coming through.
		float lay = 0.5 + 0.5 * cos((at.y + (at.x + at.z) * 0.12) * 6.2832 / 0.0165);
		vec3 linen = vec3(0.70, 0.67, 0.59) * (0.72 + 0.28 * smoothstep(0.0, 0.45, lay)) * (0.9 + 0.2 * fine);
		linen = mix(linen, vec3(0.20, 0.025, 0.018), smoothstep(0.60, 0.80, big) * smoothstep(1.0, 0.2, edge_y) * 0.75);
		c = mix(c, linen, band);
		nt = mix(nt, vec3(0.5, 0.5, 1.0), band * 0.7);
		cloth *= 1.0 - band;
		skin *= 1.0 - band;
		rough = mix(rough, 0.95, band);
		spec = mix(spec, 0.15, band);
	}
	// Mud climbs the boots and trousers as the battle goes on, and sticks to knees and elbows.
	float black_cloth = (1.0 - smoothstep(0.012, 0.022, dot(coat_dye.rgb, vec3(0.333)))) * step(0.5, coat_dye.a) * (1.0 - skin) * step(0.25, at.y);  // Panzer black stays black
	float edge = weather.x * 0.72 + (fine - 0.5) * 0.16 + (big - 0.5) * 0.22 * weather.x;
	float mud = (1.0 - smoothstep(edge - 0.1, edge + 0.04, at.y)) * step(0.01, weather.x);
	// Splashes and crumbs, not a wash of paint: thick at the sole, broken up higher.
	float crumb = n3(at * 85.0 + far) * 0.6 + n3(at * 210.0) * 0.4;
	mud *= smoothstep(0.30, 0.62, crumb * 0.75 + 0.45 * (1.0 - at.y / max(edge, 0.05)));
	float knee = smoothstep(0.17, 0.05, abs(at.y - 0.52)) * step(at.z, 0.0) + smoothstep(0.1, 0.03, abs(at.y - 1.13)) * step(0.17, abs(at.x));
	mud = max(mud, knee * smoothstep(0.35, 0.8, weather.x + fine * 0.35) * 0.8);
	c = mix(c, vec3(0.074, 0.055, 0.036) * (0.7 + fine * 0.6), mud * (0.86 - 0.44 * aux.b) * (1.0 - skin));
	rough = mix(rough, 0.95, mud * (1.0 - skin));
	// Hands that have been in the earth, and what splashed up on neck, cheek and brow.
	float paw = max(smoothstep(0.42, 0.7, arm) * smoothstep(1.02, 0.9, at.y), 0.0);
	float splash = smoothstep(0.60 - weather.x * 0.16, 0.72 - weather.x * 0.12, n3(at * 46.0 + far) * 0.6 + n3(at * 120.0 + far) * 0.4);
	float dirt = max(paw * smoothstep(0.12, 0.75, weather.x) * (0.35 + 0.65 * smoothstep(0.3, 0.6, crumb)), splash * smoothstep(0.25, 0.7, weather.x) * 0.8);
	c = mix(c, vec3(0.098, 0.072, 0.048) * (0.7 + fine * 0.6), clamp(dirt, 0.0, 1.0) * 0.74 * skin);
	c = mix(c, vec3(0.082, 0.061, 0.040) * (0.7 + fine * 0.6), splash * smoothstep(0.2, 0.7, weather.x) * 0.6 * (1.0 - skin) * mix(1.0, 0.35, black_cloth));
	c = mix(c, vec3(0.32, 0.27, 0.19), weather.z * (0.18 + 0.3 * big) * (1.0 - skin * 0.7) * mix(1.0, 0.30, black_cloth));
	// Gritty, damp, mud-spattered 1941-42 Eastern Front winter smocks (Schneetarn / Soviet maskhalat) with dark muddy hems, boots & webbing for crisp silhouette readability!
	if (winter_coat > 0.01) {
		float cloth_w = smoothstep(0.12, 0.48, cloth) * (1.0 - skin) * (1.0 - aux.b * 0.90);
		float upper_smock = smoothstep(0.46, 1.04, at.y);
		float snow_cov = smoothstep(0.16, 0.64, big * 0.42 + fine * 0.28 + upper_smock * 0.55);
		vec3 coat_c = field_grey ? vec3(0.48, 0.51, 0.55) : vec3(0.54, 0.51, 0.46);
		float wc_k = clamp(winter_coat * snow_cov * cloth_w, 0.0, 0.74);
		c = mix(c, coat_c * (0.56 + 0.46 * ao) * (0.86 + 0.20 * fine), wc_k);
		// Frozen mud & damp grime on knees, elbows and lower coat hem
		float hem_mud = (1.0 - smoothstep(0.30, 0.74, at.y + (big - 0.5) * 0.14)) * (1.0 - skin);
		c = mix(c, vec3(0.068, 0.054, 0.042), hem_mud * winter_coat * 0.52);
		rough = mix(rough, 0.96, wc_k * 0.65);
	}
	// Rain soaks the cloth: darker and with a dull sheen.
	c *= mix(1.0, 0.62, weather.y * (1.0 - skin));
	rough = mix(rough, 0.45, weather.y);
	spec = mix(spec, 0.42, weather.y);
	if (wound.w > 0.0) {
		float d = distance(at, wound.xyz) / wound.w + (fine - 0.5) * 0.7 + (big - 0.5) * 0.5;
		float stain = (1.0 - smoothstep(0.62, 1.0, d)) * (1.0 - band * 0.92);
		if (abs(wound.x) > 0.05) {
			stain *= smoothstep(-0.01, 0.015, at.x * sign(wound.x));  // nor does one leg on the other
		}
		if (abs(wound.x) > 0.17) {
			stain *= smoothstep(0.3, 0.6, arm);  // a hit arm does not bleed on the tunic beside it
		}
		c = mix(c, vec3(0.085, 0.012, 0.009), stain * 0.88);
		rough = mix(rough, 0.5, stain);
	}
	// Blood that is not all his own: hands and cuffs first, then what soaked into the front of him.
	if (marks.y > 0.0) {
		float cake = big * 0.55 + fine * 0.3 + crumb * 0.15;
		float on = max(paw * smoothstep(0.66 - marks.y * 0.30, 0.80 - marks.y * 0.24, cake),
				(1.0 - smoothstep(0.42, 0.6, arm)) * step(at.z, 0.02) * smoothstep(0.62, 0.9, at.y) * smoothstep(1.42, 1.25, at.y) * smoothstep(0.86 - marks.y * 0.24, 0.98 - marks.y * 0.24, cake));
		c = mix(c, vec3(0.050, 0.011, 0.008), on * 0.80 * (1.0 - band));
		rough = mix(rough, 0.6, on);
	}
	// Soot in patches; only a man on fire goes black all over.
	c = mix(c, vec3(0.018, 0.016, 0.014), weather.w * mix(smoothstep(0.30, 0.68, big * 0.6 + fine * 0.4), 0.4 + 0.6 * big, weather.w));
	c *= (1.0 - marks.x) * (1.0 - shade * 0.5);
	rough = mix(rough, 0.45, wet_eye);
	spec *= 1.0 - 0.75 * wet_eye;
	c *= 1.0 - 0.18 * wet_eye;
	ALBEDO = c;
	NORMAL_MAP = nt;
	NORMAL_MAP_DEPTH = 1.35;
	ROUGHNESS = rough;
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	// Wool catches the light at its edge, skin lets a little of it through.
	RIM = cloth * 0.26 * (1.0 - weather.y);
	RIM_TINT = 0.8;
	BACKLIGHT = vec3(0.16, 0.05, 0.03) * skin;
	EMISSION = c * fill * mix(1.0, 0.52, winter_coat) * mix(1.30, 1.28, skin) * ao * ao * (1.0 - shade) * (1.0 - weather.w * 0.7);
}
"""
## What hangs over the uniform (field_kit.gd): coloured per vertex. The instance uniforms are those of
## the uniform, in the same order, because both are drawn by one mesh.
const UNIFORM_DIR := "res://assets/textures/soldiers/"
static var _mesh_cache := {}
static var _material: ShaderMaterial
static var _rest_globals: Array = []


static func material() -> ShaderMaterial:
	if _material == null:
		var sh := Shader.new()
		sh.code = SHADER_CODE
		_material = ShaderMaterial.new()
		_material.shader = sh
	return _material


## Bone names, parents and rest offsets, fingers included.
static func bone_table() -> Array:
	var t: Array = BONES.duplicate()
	for side in range(2):
		var sx := -1.0 if side == 0 else 1.0
		var hand: int = HA_L if side == 0 else HA_R
		for f in range(5):
			var fd: Array = FINGERS[f]
			var base := Vector3(0.0, -PALM, fd[0])
			if f == 0:
				base = Vector3(-sx * 0.012, -0.03, -0.028)
			t.append(["f%d_%d_a" % [side, f], hand, base])
			t.append(["f%d_%d_b" % [side, f], t.size() - 1, Vector3(0.0, -fd[1], 0.0)])
	for side in range(2):
		for f in range(1, 5):
			t.append(["f%d_%d_c" % [side, f], FINGER_BASE[side] + f * 2 + 1, Vector3(0.0, -float(FINGERS[f][2]) * FINGER_TIP, 0.0)])
	return t


## Model-space rest position of every bone.
static func rest_globals() -> Array:
	if _rest_globals.is_empty():
		var t := bone_table()
		for i in range(t.size()):
			var p: int = t[i][1]
			var off: Vector3 = t[i][2]
			_rest_globals.append(off if p < 0 else _rest_globals[p] + off)
	return _rest_globals


## Bodies made by tools/blender/soldier_body.py (MakeHuman CC0 base, fitted to this skeleton).
const HQ_DIR := "res://assets/models/soldiers/"
static var _hq_cache := {}


## Which Blender body fits this look ("" = none yet: the code-built body is used).
## Checks if a role-specific .glb exists (e.g. su_rifleman, su_officer, de_medic, de_crew),
## falling back to de_rifleman for German infantry helmets or "" for the procedural body.
static func hq_id(lk: Dictionary) -> String:
	var side := "su" if lk.get("soviet", false) else "de"
	var role := String(lk.get("role", ""))
	var head := String(lk.get("head", ""))
	var cand := ""
	if role == "crew":
		cand = side + "_crew"
	elif role == "medic":
		cand = side + "_medic"
	elif role == "officer" and String(lk.get("rank", "")) == "officer":
		cand = side + "_officer"
	elif side == "su" and int(lk.get("face", 0)) == 1:
		cand = "su_rifleman_pilotka"  # two more faces; what is on the head is a piece of its own (Gear)
	else:
		cand = side + "_rifleman"
	if lk.get("other_face", false) and ResourceLoader.exists(HQ_DIR + cand + "_b.glb"):
		return cand + "_b"
	if ResourceLoader.exists(HQ_DIR + cand + ".glb"):
		return cand
	if side == "de" and role != "crew" and role != "medic" and not (role == "officer" and String(lk.get("rank", "")) == "officer") and head in ["helmet", "helmet_net"]:
		return "de_rifleman"
	return ""


## A Blender body as one skinned mesh whose bone indices follow bone_table(), so it takes the
## same Skin and Skeleton3D as the code-built body. Null when the file is missing.
static func hq_body(id: String) -> ArrayMesh:
	if _hq_cache.has(id):
		return _hq_cache[id]
	var path := HQ_DIR + id + ".glb"
	var out: ArrayMesh = null
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path)
		if ps != null:
			out = _merge_skinned(ps.instantiate())
			_dress(out, id, id)
	if out == null:
		push_error("[BodyMesh] FAILED TO LOAD HQ SOLDIER GLB: %s" % path)
	_hq_cache[id] = out
	return out


## A body without the simple hands it was made with (their colour lies in one corner of its picture): the
## drawn hands (hands.res) are a mesh of their own.
static func handless(id: String) -> ArrayMesh:
	var key := id + "_handless"
	if _hq_cache.has(key):
		return _hq_cache[key]
	var from := hq_body(id)
	if from == null:
		return null
	var out := ArrayMesh.new()
	for s in range(from.get_surface_count()):
		var arr := from.surface_get_arrays(s)
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var tri: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for i in range(0, tri.size(), 3):
			var t := (uv[tri[i]] + uv[tri[i + 1]] + uv[tri[i + 2]]) / 3.0
			if t.x > 0.0395 or t.y > 0.0375:
				keep.append_array([tri[i], tri[i + 1], tri[i + 2]])
		arr[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, from.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(s, from.surface_get_material(s))
	_hq_cache[key] = out
	return out


static var _hand_mat: ShaderMaterial


static func hand_material() -> ShaderMaterial:
	if _hand_mat == null:
		_hand_mat = ShaderMaterial.new()
		_hand_mat.shader = load("res://assets/shaders/hands.gdshader")
		_hand_mat.set_shader_parameter("skin_tex", load(UNIFORM_DIR + "hands.webp"))
		add_filled(_hand_mat)
	return _hand_mat


## Lightweight (~3k tris) rigged LOD1 version of the AI soldier body for mid-range RTS distances.
static func hq_body_lod1(id: String) -> ArrayMesh:
	var key := id + "_lod1"
	if _hq_cache.has(key):
		return _hq_cache[key]
	var path := HQ_DIR + key + ".glb"
	var out: ArrayMesh = null
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path)
		if ps != null:
			out = _merge_skinned(ps.instantiate())
			_dress(out, id, key)
	if out == null:
		push_error("[BodyMesh] FAILED TO LOAD HQ LOD1 SOLDIER GLB: %s" % path)
	_hq_cache[key] = out
	return out




## Where the eyes are modelled, as in tools/face_paint.py (left, right, height, in thousandths of its picture).
const EYES := {
	"de_crew": [395, 615, 545], "de_crew_b": [390, 615, 505], "de_medic": [398, 612, 536], "de_medic_b": [386, 624, 502],
	"de_officer": [396, 612, 527], "de_officer_b": [393, 620, 527], "de_rifleman": [393, 620, 541], "de_rifleman_b": [385, 620, 485],
	"su_crew": [380, 634, 487], "su_crew_b": [385, 620, 533], "su_medic": [385, 620, 527], "su_medic_b": [380, 625, 497],
	"su_officer": [385, 625, 512], "su_officer_b": [385, 622, 529], "su_rifleman": [380, 620, 510], "su_rifleman_b": [385, 628, 502],
	"su_rifleman_pilotka": [382, 625, 531], "su_rifleman_pilotka_b": [378, 632, 546],
}


## Collar of each body in metres on his front: point and shoulder end of the leaf on his right, the same on his
## left, and where each meets the throat. Panzer wrap: the middle of the patch instead. Overalls carry nothing.
const COLLARS := {
	"de_rifleman": [0.0575, 1.390, 0.0956, 1.468, -0.0727, 1.386, -0.1136, 1.464, -0.006, 1.443, -0.008, 1.443],
	"de_rifleman_b": [0.0518, 1.402, 0.0952, 1.468, -0.0597, 1.404, -0.0930, 1.472, 0.004, 1.463, -0.007, 1.464],
	"de_officer": [0.0606, 1.399, 0.0898, 1.472, -0.0638, 1.400, -0.0920, 1.467, 0.006, 1.447, -0.009, 1.449],
	"de_officer_b": [0.0539, 1.380, 0.0988, 1.449, -0.0629, 1.381, -0.0956, 1.454, 0.003, 1.443, -0.003, 1.441],
	"de_medic": [0.0552, 1.412, 0.0898, 1.472, -0.0615, 1.412, -0.0965, 1.472, 0.002, 1.462, -0.007, 1.461],
	"de_medic_b": [0.0490, 1.414, 0.0920, 1.468, -0.0606, 1.416, -0.0974, 1.479, 0.002, 1.463, -0.006, 1.464],
	"de_crew": [0.1030, 1.441, 0.0, 0.0, -0.0970, 1.441, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	"de_crew_b": [0.1300, 1.452, 0.0, 0.0, -0.1310, 1.452, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
	"su_rifleman": [0.0741, 1.423, 0.0898, 1.474, -0.0763, 1.424, -0.0965, 1.492, 0.033, 1.466, -0.022, 1.470],
	"su_rifleman_b": [0.0579, 1.403, 0.0920, 1.468, -0.0660, 1.405, -0.0898, 1.468, 0.003, 1.461, -0.008, 1.463],
	"su_officer": [0.0449, 1.418, 0.0910, 1.477, -0.0548, 1.418, -0.0910, 1.473, 0.003, 1.461, -0.007, 1.461],
	"su_officer_b": [0.0460, 1.402, 0.0830, 1.464, -0.0674, 1.408, -0.0876, 1.472, 0.006, 1.459, -0.011, 1.459],
	"su_medic": [0.0727, 1.400, 0.0910, 1.477, -0.0786, 1.398, -0.0920, 1.482, 0.010, 1.453, -0.018, 1.456],
	"su_medic_b": [0.0480, 1.394, 0.0840, 1.484, -0.0490, 1.395, -0.0860, 1.481, 0.003, 1.454, -0.001, 1.454],
}


## Puts the uniform shader on a body; the plain material stays if its pictures are missing.
# Front fasteners and pocket panels measured in metres on the unposed bodies.
# Crew wrap jackets have their own diagonal cut and keep the original fasteners.
const JACKET := {
	"de_medic": [Vector4(1.426,1.350,1.254,1.162), Vector4(0.114,1.332,1.307,1.180)],
	"de_medic_b": [Vector4(1.437,1.341,1.264,1.187), Vector4(0.111,1.342,1.310,1.180)],
	"de_officer": [Vector4(1.412,1.336,1.245,1.166), Vector4(0.111,1.343,1.311,1.188)],
	"de_officer_b": [Vector4(1.403,1.312,1.210,1.117), Vector4(0.120,1.311,1.276,1.160)],
	"de_rifleman": [Vector4(1.416,1.344,1.240,1.161), Vector4(0.113,1.326,1.293,1.145)],
	"de_rifleman_b": [Vector4(1.433,1.347,1.253,1.186), Vector4(0.107,1.335,1.311,1.174)],
	"su_crew": [Vector4(1.437,1.347,1.255,1.148), Vector4(0.125,1.318,1.277,1.145)],
	"su_crew_b": [Vector4(1.329,1.234,1.146,0), Vector4(0.124,1.335,1.301,1.150)],
	"su_medic": [Vector4(1.438,1.389,1.291,1.199), Vector4(0.116,1.338,1.304,1.178)],
	"su_medic_b": [Vector4(1.449,1.385,1.293,1.201), Vector4(0.111,1.324,1.288,1.167)],
	"su_officer": [Vector4(1.440,1.353,1.259,1.197), Vector4(0.112,1.337,1.301,1.179)],
	"su_officer_b": [Vector4(1.445,1.395,1.300,1.202), Vector4(0.117,1.338,1.304,1.173)],
	"su_rifleman": [Vector4(1.456,1.405,1.306,0), Vector4(0.115,1.349,1.320,1.208)],
	"su_rifleman_b": [Vector4(1.449,1.391,1.304,0), Vector4(0.114,1.340,1.315,1.175)],
	"su_rifleman_pilotka": [Vector4(1.446,1.393,1.306,0), Vector4(0.116,1.349,1.315,1.185)],
	"su_rifleman_pilotka_b": [Vector4(1.447,1.392,1.295,0), Vector4(0.116,1.350,1.316,1.184)],
}

static func _dress(mesh: ArrayMesh, id: String, pics: String) -> void:
	if mesh == null:
		return
	if not ResourceLoader.exists(UNIFORM_DIR + pics + "_col.webp"):
		_apply_faction_readability(mesh, id)
		return
	if _uniform == null:
		_uniform = Shader.new()
		_uniform.code = UNIFORM_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = _uniform
	sm.set_shader_parameter("twill_tex", load(UNIFORM_DIR + "field_twill.webp"))
	sm.set_shader_parameter("field_grey", id.begins_with("de_"))
	sm.set_shader_parameter("tanker", "_crew" in id)
	if JACKET.has(pics):
		sm.set_shader_parameter("fasteners", JACKET[pics][0])
		sm.set_shader_parameter("pocket", JACKET[pics][1])
	sm.set_shader_parameter("camo_tex", load(UNIFORM_DIR + "camo.png"))
	if _tones.is_empty():
		_tones = JSON.parse_string(FileAccess.get_file_as_string("res://data/bare_arms.json"))
	if _tones.has(pics) and _tones[pics].has("tone"):
		var l: Array = _tones[pics]["tone"]
		sm.set_shader_parameter("tone", Vector2(l[0], l[1]) * 0.85)
	for t in ["col", "mask", "nrm", "aux"]:
		sm.set_shader_parameter(t + "_tex", load(UNIFORM_DIR + pics + "_" + t + ".webp"))
	add_filled(sm)
	sm.set_shader_parameter("winter_coat", _winter_coat)
	if EYES.has(id) and id == pics:
		var e: Array = EYES[id]
		var top := mesh.get_aabb().end.y - 0.125  # the middle of the pictures the faces were painted from
		sm.set_shader_parameter("portrait", load(UNIFORM_DIR + "faces/" + id + ".webp"))
		sm.set_shader_parameter("portrait_center", top)
		sm.set_shader_parameter("eye_at", Vector3((0.5 - e[1] * 0.001) * 0.30, (0.5 - e[0] * 0.001) * 0.30, top + (0.5 - e[2] * 0.001) * 0.30))
	var who := id.trim_suffix("_lod1")
	if COLLARS.has(who):
		var n: Array = COLLARS[who]
		sm.set_shader_parameter("leaf_r", Vector4(n[0], n[1], n[2], n[3]))
		sm.set_shader_parameter("leaf_l", Vector4(n[4], n[5], n[6], n[7]))
		sm.set_shader_parameter("throat", Vector4(n[8], n[9], n[10], n[11]))
		sm.set_shader_parameter("badge_tex", load(UNIFORM_DIR + "insignia.png"))
	_uniforms.append(sm)
	mesh.surface_set_material(0, sm)


static var _uniform: Shader
static var _tones := {}
static var _uniforms: Array[ShaderMaterial] = []
static var _winter_coat := 0.0


static func set_winter_coat(amount: float) -> void:
	_winter_coat = clampf(amount, 0.0, 1.0)
	for sm in _uniforms:
		if is_instance_valid(sm):
			sm.set_shader_parameter("winter_coat", _winter_coat)


## Subtle realistic faction contrast (cool Feldgrau vs warm Khaki-Olive) + lifted shadow readability.
static func _apply_faction_readability(mesh: ArrayMesh, id: String) -> void:
	if mesh == null:
		return
	var tint := Color(0.93, 0.97, 1.02) if id.begins_with("de_") else Color(1.08, 1.02, 0.90)
	for s in range(mesh.get_surface_count()):
		var sm := mesh.surface_get_material(s)
		if sm is BaseMaterial3D:
			var bm := (sm as BaseMaterial3D).duplicate() as BaseMaterial3D
			bm.albedo_color = bm.albedo_color * tint
			bm.roughness = clampf(bm.roughness, 0.78, 0.95)
			bm.metallic = minf(bm.metallic, 0.18)
			_fill_material(bm)
			mesh.surface_set_material(s, bm)


static var _filled: Array[BaseMaterial3D] = []
static var _fill := Vector3.ZERO
static var _lit: Array[WeakRef] = []  # every ShaderMaterial with a "fill": men, kit, vehicles, guns, aircraft


## A little of the cloth's own colour on every side, so that a man against the sun is no black
## cut-out. It is a share of the light of the place (set_fill_light), the same for men and machines.
static func _fill_material(bm: BaseMaterial3D) -> void:
	bm.emission_enabled = true
	bm.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	bm.emission_texture = bm.albedo_texture
	# The kit has its colour in the vertices, which emission cannot read: a dull leather brown.
	var c := Color(0.055, 0.05, 0.045) if bm.vertex_color_use_as_albedo else bm.albedo_color
	bm.emission = Color(c.r * 0.98, c.g, c.b * 1.03)
	bm.emission_energy_multiplier = _fill.length() * 0.577
	_filled.append(bm)


## The light that reaches the shaded side of everything that fights: a share of the ambient light, with
## its colour. One value for men, kit, vehicles, guns and aircraft, so that none shines beside another.
## Whoever sets up the light of a scene calls this (EnvironmentController, MenuDiorama).
static func set_fill_light(ambient: Color, energy: float, share := 0.42) -> void:
	_fill = Vector3(ambient.r, ambient.g, ambient.b) * energy * share
	for bm in _filled:
		bm.emission_energy_multiplier = _fill.length() * 0.577
	var alive: Array[WeakRef] = []
	for w in _lit:
		var sm: ShaderMaterial = w.get_ref()
		if sm != null:
			sm.set_shader_parameter("fill", _fill)
			alive.append(w)
	_lit = alive


static func _merge_skinned(root: Node) -> ArrayMesh:
	var ours := {}
	var t := bone_table()
	for i in range(t.size()):
		ours[String(t[i][0])] = i
	var out := ArrayMesh.new()
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for c in node.get_children():
			stack.append(c)
		if not (node is MeshInstance3D) or (node as MeshInstance3D).mesh == null:
			continue
		var mi := node as MeshInstance3D
		var sk: Skin = mi.skin
		var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if sk == null:
			continue
		# Imported joint index -> our bone index, by name.
		var remap := PackedInt32Array()
		for b in range(sk.get_bind_count()):
			var nm := String(sk.get_bind_name(b))
			if nm == "" and skel != null:
				nm = skel.get_bone_name(sk.get_bind_bone(b))
			remap.append(int(ours.get(nm, HEAD)))
		var m: Mesh = mi.mesh
		for s in range(m.get_surface_count()):
			var arr := m.surface_get_arrays(s)
			var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			for k in range(bo.size()):
				bo[k] = remap[bo[k]] if bo[k] < remap.size() else HEAD
			arr[Mesh.ARRAY_BONES] = bo
			var plain: bool = arr[Mesh.ARRAY_COLOR] == null
			if plain:  # one picture for all of him: the colour channel says where on the body we are
				var at: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var pc := PackedColorArray()
				pc.resize(at.size())
				var bw: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
				var per := bo.size() / at.size()
				for k in range(at.size()):
					var arm := 0.0  # and whether it is an arm, which hangs right beside the tunic
					# Collar weights transferred to the underside of the chin
					# pull it away from the jaw when the head turns. Keep their
					# total weight and leave the neck blend intact on both LODs.
					if at[k].y > 1.485 and at[k].y < 1.56 and at[k].z < -0.074 and absf(at[k].x) < 0.070:
						for j in range(k * per, (k + 1) * per):
							if bo[j] == CHEST:
								bo[j] = HEAD
					for j in range(k * per, (k + 1) * per):
						if (bo[j] >= UA_L and bo[j] <= HA_R) or bo[j] >= FINGER_BASE[0]:
							arm += bw[j]
					pc[k] = place(at[k], arm)
				arr[Mesh.ARRAY_BONES] = bo
				arr[Mesh.ARRAY_COLOR] = pc
				var pic := PackedVector2Array()
				pic.resize(at.size())
				for k in range(at.size()):
					pic[k] = Vector2(at[k].x, at[k].y)
				arr[Mesh.ARRAY_TEX_UV2] = pic
				arr[Mesh.ARRAY_VERTEX] = _true_legs(at, bo, bw)
			var flags: int = m.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
			var sm: Material = m.surface_get_material(s)
			# The kit is one mesh coloured per vertex (tools/blender/gear_lib.py).
			if sm is BaseMaterial3D and not plain:
				sm = sm.duplicate()
				var bm := sm as BaseMaterial3D
				bm.vertex_color_use_as_albedo = true
				bm.vertex_color_is_srgb = false  # glTF colours are linear
				bm.cull_mode = BaseMaterial3D.CULL_BACK
				bm.roughness = 0.88
				bm.metallic = 0.04
			elif sm is BaseMaterial3D:
				# Matte military uniform/skin/painted helmet — zero unwanted specular bloom or emission
				sm = sm.duplicate()
				var bm2 := sm as BaseMaterial3D
				bm2.cull_mode = BaseMaterial3D.CULL_DISABLED
				bm2.emission_enabled = false
				bm2.roughness = maxf(bm2.roughness, 0.84)
				bm2.metallic = minf(bm2.metallic, 0.12)
				bm2.metallic_specular = 0.18
			out.surface_set_material(out.get_surface_count() - 1, sm)
	root.free()
	return out if out.get_surface_count() > 0 else null


## The bodies were modelled standing with their legs apart, but the bones hang straight down from the hips.
## Standing it hardly showed; with the knee bent the whole boot stuck out to the side (14 cm on the left leg of
## the German rifleman), and he ran as if kicking sideways. The legs are brought over their bones here.
const LEG_CUTS := [0.20, 0.44, 0.78]  # heights where the middle of the leg is measured
const LEG_AT := 0.102                 # how far from the middle of the body it belongs
const TOES_OUT := 0.12                # and how much the toes may point outwards (rad)
static func _true_legs(at: PackedVector3Array, bo: PackedInt32Array, bw: PackedFloat32Array) -> PackedVector3Array:
	var out := at.duplicate()
	var per := bo.size() / at.size()
	for side in range(2):
		var sx := -1.0 if side == 0 else 1.0
		var th: int = TH_L if side == 0 else TH_R
		var own := PackedFloat32Array()  # how much of each vertex belongs to this leg
		own.resize(at.size())
		var lo := [9.0, 9.0, 9.0]
		var hi := [-9.0, -9.0, -9.0]
		var heel := Vector3.ZERO
		var toe := Vector3.ZERO
		var back := -9.0
		var front := 9.0
		for k in range(at.size()):
			var w := 0.0
			for j in range(k * per, (k + 1) * per):
				if bo[j] >= th and bo[j] <= th + 2:
					w += bw[j]
			own[k] = w
			if w < 0.5:
				continue
			var p := at[k]
			for c in range(3):
				if absf(p.y - LEG_CUTS[c]) < 0.04:
					lo[c] = minf(lo[c], p.x)
					hi[c] = maxf(hi[c], p.x)
			if p.y < 0.09:
				back = maxf(back, p.z)
				front = minf(front, p.z)
		if hi[0] < lo[0] or hi[1] < lo[1] or hi[2] < lo[2]:
			continue
		var off := [0.0, 0.0, 0.0]
		for c in range(3):
			off[c] = sx * LEG_AT - (lo[c] + hi[c]) * 0.5
		var nh := 0
		var nt := 0
		for k in range(at.size()):
			if own[k] >= 0.5 and at[k].y < 0.09:
				if at[k].z > back - 0.05:
					heel += at[k]
					nh += 1
				elif at[k].z < front + 0.05:
					toe += at[k]
					nt += 1
		var turn := 0.0
		if nh > 0 and nt > 0:
			var d := toe / nt - heel / nh
			var a := atan2(d.x * sx, -d.z)
			turn = (a - clampf(a, 0.0, TOES_OUT)) * sx
		var ankle := Vector2(sx * LEG_AT, 0.03)
		for k in range(at.size()):
			if own[k] <= 0.0:
				continue
			var p := at[k]
			var dx: float
			if p.y < LEG_CUTS[1]:  # below the ankle it goes on along the same line
				dx = lerpf(off[0], off[1], (p.y - LEG_CUTS[0]) / (LEG_CUTS[1] - LEG_CUTS[0]))
			elif p.y < LEG_CUTS[2]:
				dx = lerpf(off[1], off[2], (p.y - LEG_CUTS[1]) / (LEG_CUTS[2] - LEG_CUTS[1]))
			else:
				dx = off[2] * clampf((0.92 - p.y) / (0.92 - LEG_CUTS[2]), 0.0, 1.0)
			var q := Vector3(p.x + dx, p.y, p.z)
			var foot := 1.0 - smoothstep(0.08, 0.30, p.y)
			if foot > 0.0 and turn != 0.0:
				var r := Vector2(q.x - ankle.x, q.z - ankle.y).rotated(-turn * foot)
				q.x = ankle.x + r.x
				q.z = ankle.y + r.y
			out[k] = p.lerp(q, minf(own[k], 1.0))
	return out


## Vertex colour of the uniform shader: how deep, in two channels, and whether it is an arm.
static func place(p: Vector3, arm: float) -> Color:
	var deep := clampf(p.z + 0.5, 0.0, 1.0) * 255.0
	return Color(deep - floorf(deep), 0.0, floorf(deep) / 255.0, arm)


static func make_skin() -> Skin:
	var s := Skin.new()
	var rg := rest_globals()
	var t := bone_table()
	for i in range(t.size()):
		s.add_named_bind(t[i][0], Transform3D(Basis(), rg[i]).affine_inverse())
	return s


# ---------------------------------------------------------------- mesh builder

class MB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var bo := PackedInt32Array()
	var we := PackedFloat32Array()
	var ix := PackedInt32Array()
	var skinned := true

	func vert(p: Vector3, nn: Vector3, col: Color, id: float, b0: int, b1 := -1, w := 1.0) -> int:
		v.append(p)
		n.append(nn.normalized() if nn.length_squared() > 1e-8 else Vector3.UP)
		c.append(col)
		uv.append(Vector2(id, p.y))
		uv2.append(Vector2(fposmod(sin(p.x * 127.1 + p.y * 311.7 + p.z * 74.7) * 43758.5453, 1.0), 0.0))
		if skinned:
			if b1 < 0 or w >= 0.999:
				bo.append_array(PackedInt32Array([b0, 0, 0, 0]))
				we.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
			else:
				bo.append_array(PackedInt32Array([b0, b1, 0, 0]))
				we.append_array(PackedFloat32Array([w, 1.0 - w, 0.0, 0.0]))
		return v.size() - 1

	func tri(a: int, b: int, d: int) -> void:
		ix.append(a)
		ix.append(b)
		ix.append(d)

	func quad(a: int, b: int, d: int, e: int) -> void:
		# a-b top edge, d-e bottom edge, seen from outside: a b / d e
		tri(a, b, d)
		tri(b, e, d)

	func commit() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		if skinned:
			arr[Mesh.ARRAY_BONES] = bo
			arr[Mesh.ARRAY_WEIGHTS] = we
		arr[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m

	## A tube through rings. ring = [centre, rx, rz, bone0, bone1, weight0]
	## The ring lies in the plane spanned by u and w (u x w points along the tube).
	func loft(rings: Array, seg: int, col: Color, id: float, cap0 := true, cap1 := true,
			u := Vector3.RIGHT, w := Vector3.BACK, shade := 1.0) -> void:
		var start := v.size()
		for r in rings:
			var cen: Vector3 = r[0]
			var rx: float = r[1]
			var rz: float = r[2]
			var rc: Color = col * shade if r.size() < 7 else r[6]
			for j in range(seg):
				var a := TAU * float(j) / float(seg)
				var dir := u * cos(a) * rx + w * sin(a) * rz
				var nn := u * cos(a) / maxf(rx, 0.001) + w * sin(a) / maxf(rz, 0.001)
				vert(cen + dir, nn, rc, id, r[3], r[4], r[5])
		for i in range(rings.size() - 1):
			for j in range(seg):
				var j2 := (j + 1) % seg
				var a0 := start + i * seg + j
				var a1 := start + i * seg + j2
				var b0 := start + (i + 1) * seg + j
				var b1 := start + (i + 1) * seg + j2
				tri(a0, b0, a1)
				tri(a1, b0, b1)
		var axis := u.cross(w)
		if cap0:
			var r0: Array = rings[0]
			var cc := vert(r0[0], axis, col * shade, id, r0[3], r0[4], r0[5])
			for j in range(seg):
				tri(cc, start + j, start + (j + 1) % seg)
		if cap1:
			var r1: Array = rings[rings.size() - 1]
			var cc := vert(r1[0], -axis, col * shade, id, r1[3], r1[4], r1[5])
			var base := start + (rings.size() - 1) * seg
			for j in range(seg):
				tri(cc, base + (j + 1) % seg, base + j)

	func box(xf: Transform3D, size: Vector3, col: Color, id: float, b0: int, b1 := -1, w := 1.0) -> void:
		var h := size * 0.5
		var faces := [
			[Vector3.RIGHT, Vector3.UP, Vector3.BACK],
			[Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
			[Vector3.UP, Vector3.BACK, Vector3.RIGHT],
			[Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
			[Vector3.BACK, Vector3.UP, Vector3.LEFT],
			[Vector3.FORWARD, Vector3.UP, Vector3.RIGHT],
		]
		for f in faces:
			var nn: Vector3 = f[0]
			var a: Vector3 = f[1]
			var b: Vector3 = f[2]
			var ctr := nn * h
			var ea := a * h
			var eb := b * h
			var wn := (xf.basis * nn).normalized()
			var i0 := vert(xf * (ctr + ea - eb), wn, col, id, b0, b1, w)
			var i1 := vert(xf * (ctr + ea + eb), wn, col, id, b0, b1, w)
			var i2 := vert(xf * (ctr - ea - eb), wn, col, id, b0, b1, w)
			var i3 := vert(xf * (ctr - ea + eb), wn, col, id, b0, b1, w)
			quad(i0, i1, i2, i3)

	## Cylinder along the local Y axis of xf, centred on its origin.
	func cyl(xf: Transform3D, r0: float, r1: float, h: float, seg: int, col: Color, id: float, b0: int, b1 := -1, w := 1.0) -> void:
		var rings := []
		var bot := xf * Vector3(0.0, -h * 0.5, 0.0)
		var top := xf * Vector3(0.0, h * 0.5, 0.0)
		rings.append([bot, r0, r0, b0, b1, w])
		rings.append([top, r1, r1, b0, b1, w])
		var u := (xf.basis * Vector3.RIGHT).normalized()
		var ww := (xf.basis * Vector3.BACK).normalized()
		loft(rings, seg, col, id, true, true, u, ww)

	## Surface of revolution about +Y through `cen`. profile: Array of Vector2(radius, height).
	## shape(angle, height) may return a radius multiplier.
	func lathe(cen: Vector3, profile: Array, seg: int, col: Color, id: float, b0: int,
			shape := Callable(), colfn := Callable(), b1 := -1, w := 1.0, lift := Callable()) -> void:
		var start := v.size()
		for i in range(profile.size()):
			var pr: Vector2 = profile[i]
			for j in range(seg):
				var a := TAU * float(j) / float(seg)
				var k := 1.0
				if shape.is_valid():
					k = shape.call(a, pr.y)
				var d := Vector3(cos(a), 0.0, sin(a))
				var p := cen + d * pr.x * k + Vector3(0.0, pr.y, 0.0)
				if lift.is_valid():
					p.y += lift.call(a, pr.y)
				var prev: Vector2 = profile[maxi(i - 1, 0)]
				var nxt: Vector2 = profile[mini(i + 1, profile.size() - 1)]
				var t := Vector2(nxt.x - prev.x, nxt.y - prev.y)
				var nn := d * t.y - Vector3(0.0, t.x, 0.0)
				var cc := col
				if colfn.is_valid():
					cc = colfn.call(a, pr.y, col)
				vert(p, nn, cc, id, b0, b1, w)
		for i in range(profile.size() - 1):
			for j in range(seg):
				var j2 := (j + 1) % seg
				var a0 := start + i * seg + j
				var a1 := start + i * seg + j2
				var c0 := start + (i + 1) * seg + j
				var c1 := start + (i + 1) * seg + j2
				tri(a0, c0, a1)
				tri(a1, c0, c1)

	## Torus (a rolled greatcoat) around the local Y axis of xf.
	func torus(xf: Transform3D, big: float, small: Vector2, seg: int, seg2: int, col: Color, id: float, bone_fn: Callable) -> void:
		var start := v.size()
		for i in range(seg):
			var a := TAU * float(i) / float(seg)
			var ring_c := Vector3(cos(a) * big, 0.0, sin(a) * big)
			var out := Vector3(cos(a), 0.0, sin(a))
			for j in range(seg2):
				var b := TAU * float(j) / float(seg2)
				var local := ring_c + out * cos(b) * small.x + Vector3.UP * sin(b) * small.y
				var p := xf * local
				var nn := xf.basis * (out * cos(b) / small.x + Vector3.UP * sin(b) / small.y)
				var stripe := 0.9 + 0.1 * sin(b * 3.0 + a * 9.0)
				var bw: Array = bone_fn.call(p)
				vert(p, nn, col * stripe, id, bw[0], bw[1], bw[2])
		for i in range(seg):
			var i2 := (i + 1) % seg
			for j in range(seg2):
				var j2 := (j + 1) % seg2
				tri(start + i * seg2 + j, start + i * seg2 + j2, start + i2 * seg2 + j)
				tri(start + i * seg2 + j2, start + i2 * seg2 + j2, start + i2 * seg2 + j)


# ---------------------------------------------------------------- the look

## Everything that decides how a soldier looks. Built once per soldier by the model.
static func look_for(faction: Dictionary, role: String, weapon_type: String, rank: String, rng: RandomNumberGenerator) -> Dictionary:
	var soviet := String(faction.get("grenade", "")) == "rgd33"
	var lk := {
		"soviet": soviet, "role": role, "weapon": weapon_type,
		"rank": rank,  # private, corporal, nco, officer
		"head": "helmet",  # helmet, helmet_net, pilotka, cap, crew_cap, tanker
		"equip": rng.randi() % 2,
		"beard": rng.randf() < (0.35 if soviet else 0.2),
	}
	if role == "crew":
		lk["head"] = "tanker" if soviet else "crew_cap"
	elif rank == "officer":
		lk["head"] = "cap"
	elif soviet:
		lk["head"] = "pilotka" if rng.randf() < 0.45 else "helmet"
	else:
		lk["head"] = "helmet_net" if rng.randf() < 0.25 else "helmet"
	return lk


static func mesh_for(lk: Dictionary, faction: Dictionary, lod: int) -> ArrayMesh:
	var key := "%s|%s|%s|%s|%s|%d|%s|%d" % [lk["soviet"], lk["role"], lk["weapon"], lk["rank"], lk["head"], lk["equip"], lk["beard"], lod]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m := _build(lk, faction, lod)
	_mesh_cache[key] = m
	return m


static func _col(a: Array) -> Color:
	return Color(float(a[0]), float(a[1]), float(a[2]))


static func _build(lk: Dictionary, faction: Dictionary, lod: int) -> ArrayMesh:
	var soviet: bool = lk["soviet"]
	var role: String = lk["role"]
	var crew := role == "crew"
	var mb := MB.new()
	var seg: int = [12, 8, 5][lod]
	# Palette
	var tunic := _col(faction["color"])
	var trousers := tunic.darkened(0.08)
	var collar := tunic
	var boots := Color(0.075, 0.06, 0.05)
	var leather := Color(0.07, 0.065, 0.06)
	var skin := Color(0.68, 0.5, 0.4)
	if soviet:
		trousers = Color(tunic.r * 0.93, tunic.g * 0.93, tunic.b * 0.95)
		boots = Color(0.16, 0.1, 0.06)
		leather = Color(0.3, 0.18, 0.08)
	else:
		trousers = Color(0.31, 0.32, 0.3)
		collar = Color(0.15, 0.2, 0.17)  # bottle-green M36 collar
	if crew:
		var cc := _col(faction.get("crew_color", faction["color"]))
		tunic = cc
		trousers = cc.darkened(0.05)
		collar = cc
		if soviet:
			boots = Color(0.08, 0.06, 0.05)

	_build_legs(mb, seg, lod, soviet, crew, trousers, boots)
	_build_torso(mb, seg, lod, tunic, collar)
	_build_arms(mb, seg, lod, tunic, skin, soviet, crew)
	_build_head(mb, lod, skin, lk)
	_build_headgear(mb, lod, lk, faction, tunic)
	_build_kit(mb, lod, lk, tunic, leather)
	return mb.commit()


static func _r(y: float, rx: float, rz: float, b0: int, b1 := -1, w := 1.0, x := 0.0, z := 0.0) -> Array:
	return [Vector3(x, y, z), rx, rz, b0, b1, w]


static func _build_legs(mb: MB, seg: int, lod: int, soviet: bool, crew: bool, trousers: Color, boots: Color) -> void:
	for side in range(2):
		var sx := -1.0 if side == 0 else 1.0
		var x := sx * 0.095
		var th: int = TH_L if side == 0 else TH_R
		var sh: int = SH_L if side == 0 else SH_R
		var ft: int = FT_L if side == 0 else FT_R
		var breeches := soviet and not crew
		var rings := [
			_r(0.98, 0.1, 0.1, PELVIS, th, 0.75, x * 0.7),
			_r(0.9, 0.095, 0.1, PELVIS, th, 0.35, x),
			_r(0.78, 0.098 if breeches else 0.085, 0.09, th, -1, 1.0, x + sx * (0.012 if breeches else 0.0)),
			_r(0.64, 0.08 if breeches else 0.072, 0.077, th, -1, 1.0, x),
			_r(0.53, 0.062, 0.066, th, sh, 0.8, x),
			_r(0.47, 0.06, 0.066, th, sh, 0.5, x, -0.005),
			_r(0.41, 0.056, 0.062, sh, th, 0.85, x),
		]
		if soviet and not crew:
			# Breeches end below the knee; puttees wind down the shin into ankle boots.
			mb.loft(rings, seg, trousers, CLOTH, false, false)
			var put := trousers.darkened(0.12)
			var pr := []
			var ys := [0.42, 0.37, 0.32, 0.27, 0.22, 0.17, 0.13, 0.1]
			if lod == 2:
				ys = [0.42, 0.26, 0.1]
			for i in range(ys.size()):
				var y: float = ys[i]
				var calf := 0.056 + 0.01 * sin(clampf((0.42 - y) / 0.3, 0.0, 1.0) * PI)
				var band := put if i % 2 == 0 else put.darkened(0.18)
				pr.append([Vector3(x, y, 0.004), calf, calf + 0.004, sh, -1, 1.0, band])
			mb.loft(pr, seg, put, CLOTH, false, false)
			var br := [
				_r(0.13, 0.05, 0.054, sh, ft, 0.7, x),
				_r(0.07, 0.048, 0.06, ft, sh, 0.7, x, -0.01),
			]
			mb.loft(br, seg, boots, LEATHER, false, false)
		else:
			rings.append(_r(0.36, 0.054, 0.058, sh, -1, 1.0, x))
			mb.loft(rings, seg, trousers, CLOTH, false, false)
			# Marching boots up to just below the knee (crews wear ankle boots).
			var top := 0.39 if not crew else 0.15
			var br := []
			if not crew:
				br.append(_r(top, 0.06, 0.064, sh, -1, 1.0, x, 0.003))
				br.append(_r(0.3, 0.058, 0.062, sh, -1, 1.0, x, 0.003))
				br.append(_r(0.2, 0.052, 0.056, sh, -1, 1.0, x, 0.002))
			else:
				mb.loft([_r(0.36, 0.054, 0.058, sh, -1, 1.0, x), _r(0.16, 0.05, 0.054, sh, -1, 1.0, x)], seg, trousers, CLOTH, false, false)
				br.append(_r(top, 0.052, 0.056, sh, -1, 1.0, x))
			br.append(_r(0.12, 0.05, 0.055, sh, ft, 0.6, x))
			br.append(_r(0.07, 0.048, 0.06, ft, sh, 0.75, x, -0.01))
			mb.loft(br, seg, boots, LEATHER, true, false)
		# Foot: a tube along -Z from heel to toe.
		var fr := [
			[Vector3(x, 0.055, 0.06), 0.044, 0.05, ft, -1, 1.0],
			[Vector3(x, 0.05, 0.0), 0.05, 0.05, ft, -1, 1.0],
			[Vector3(x, 0.04, -0.09), 0.05, 0.04, ft, -1, 1.0],
			[Vector3(x, 0.032, -0.16), 0.042, 0.03, ft, -1, 1.0],
			[Vector3(x, 0.03, -0.19), 0.028, 0.022, ft, -1, 1.0],
		]
		mb.loft(fr, seg, boots, LEATHER, true, true, Vector3.RIGHT, Vector3.UP)
		# Sole
		if lod < 2:
			mb.box(Transform3D(Basis(), Vector3(x, 0.012, -0.06)), Vector3(0.1, 0.024, 0.27), boots.darkened(0.4), LEATHER, ft)


static func _build_torso(mb: MB, seg: int, lod: int, tunic: Color, collar: Color) -> void:
	var tseg := seg + 4
	var rings := [
		_r(0.83, 0.13, 0.095, PELVIS),
		_r(0.9, 0.165, 0.11, PELVIS),
		_r(0.98, 0.165, 0.11, PELVIS),
		_r(1.06, 0.158, 0.105, PELVIS, SPINE, 0.45),
		_r(1.15, 0.152, 0.1, SPINE, -1, 1.0, 0.0, -0.004),
		_r(1.24, 0.162, 0.108, SPINE, CHEST, 0.45, 0.0, -0.008),
		_r(1.33, 0.176, 0.115, CHEST, -1, 1.0, 0.0, -0.01),
		_r(1.39, 0.18, 0.11, CHEST, -1, 1.0, 0.0, -0.006),
		_r(1.43, 0.165, 0.1, CHEST, -1, 1.0, 0.0, -0.002),
		_r(1.462, 0.128, 0.085, CHEST, -1, 1.0),
	]
	mb.loft(rings, tseg, tunic, CLOTH, true, false)
	# Shoulders slope into the neck
	var nk := [
		_r(1.462, 0.128, 0.085, CHEST),
		_r(1.49, 0.072, 0.068, CHEST, NECK, 0.6),
		[Vector3(0.0, 1.5, 0.0), 0.062, 0.062, NECK, -1, 1.0, collar],
		[Vector3(0.0, 1.54, 0.004), 0.058, 0.06, NECK, -1, 1.0, collar],
	]
	mb.loft(nk, tseg, tunic, CLOTH, false, false)
	# Skin of the neck above the collar
	mb.loft([_r(1.53, 0.05, 0.052, NECK), _r(1.6, 0.048, 0.05, NECK, HEAD, 0.4)], seg, Color(0.66, 0.49, 0.39), SKIN, false, true)


static func _build_arms(mb: MB, seg: int, lod: int, tunic: Color, skin: Color, soviet: bool, crew: bool) -> void:
	for side in range(2):
		var sx := -1.0 if side == 0 else 1.0
		var x := sx * 0.185
		var ua: int = UA_L if side == 0 else UA_R
		var fa: int = FA_L if side == 0 else FA_R
		var ha: int = HA_L if side == 0 else HA_R
		var rings := [
			_r(1.445, 0.048, 0.056, CHEST, ua, 0.5, x - sx * 0.03),
			_r(1.405, 0.058, 0.062, ua, CHEST, 0.8, x),
			_r(1.32, 0.055, 0.058, ua, -1, 1.0, x),
			_r(1.22, 0.05, 0.052, ua, -1, 1.0, x),
			_r(1.16, 0.047, 0.05, ua, fa, 0.55, x),
			_r(1.11, 0.047, 0.05, fa, ua, 0.7, x),
			_r(1.02, 0.046, 0.046, fa, -1, 1.0, x),
			_r(0.92, 0.04, 0.038, fa, -1, 1.0, x),
		]
		mb.loft(rings, seg, tunic, CLOTH, false, true)
		# Cuff
		if lod < 2:
			mb.loft([_r(0.935, 0.043, 0.041, fa, -1, 1.0, x), _r(0.9, 0.041, 0.039, fa, -1, 1.0, x)], seg, tunic.darkened(0.08), CLOTH, false, false)
		# Wrist and hand (palm faces the thigh)
		var hr := [
			_r(0.91, 0.026, 0.024, fa, ha, 0.6, x),
			_r(0.87, 0.024, 0.03, ha, -1, 1.0, x),
			_r(0.83, 0.018, 0.038, ha, -1, 1.0, x),
			_r(0.8, 0.017, 0.037, ha, -1, 1.0, x),
		]
		mb.loft(hr, seg, skin, SKIN, false, lod > 0)
		if lod == 0:
			_build_fingers(mb, side, x, skin)
		elif lod == 1:
			# Mitten: fingers as one curled block
			mb.loft([_r(0.8, 0.017, 0.037, ha, -1, 1.0, x), _r(0.75, 0.016, 0.033, ha, -1, 1.0, x - sx * 0.006),
				_r(0.725, 0.012, 0.026, ha, -1, 1.0, x - sx * 0.014)], 6, skin, SKIN, false, true)


static func _build_fingers(mb: MB, side: int, x: float, skin: Color) -> void:
	var sx := -1.0 if side == 0 else 1.0
	var rg := rest_globals()
	for f in range(5):
		var a: int = FINGER_BASE[side] + f * 2
		var b := a + 1
		var pa: Vector3 = rg[a]
		var pb: Vector3 = rg[b]
		var fd: Array = FINGERS[f]
		var r := 0.0085 if f > 0 else 0.0105
		if f == 4:
			r = 0.007
		var tip := pb + Vector3(0.0, -float(fd[2]), 0.0)
		var rings := [
			[pa + Vector3(0.0, 0.012, 0.0), r, r, a, -1, 1.0],
			[pa.lerp(pb, 0.5), r, r * 0.95, a, -1, 1.0],
			[pb, r * 0.92, r * 0.9, a, b, 0.5],
			[tip.lerp(pb, 0.3), r * 0.85, r * 0.8, b, -1, 1.0],
			[tip, r * 0.45, r * 0.45, b, -1, 1.0],
		]
		mb.loft(rings, 5, skin, SKIN, false, false)


## The head: a deformed ellipsoid with nose, brow, cheekbones, chin, ears and eye sockets.
## The lower face is weighted to the jaw so he can shout or grimace.
static func _build_head(mb: MB, lod: int, skin: Color, lk: Dictionary) -> void:
	var rings_n: int = [18, 10, 6][lod]
	var seg: int = [22, 12, 7][lod]
	var cen := Vector3(0.0, 1.675, 0.004)
	var R := Vector3(0.077, 0.108, 0.094)
	var beard: bool = lk["beard"]
	var stubble := skin.lerp(Color(0.25, 0.2, 0.16), 0.45)
	var hair := Color(0.22, 0.17, 0.12) if lk["soviet"] else Color(0.3, 0.24, 0.16)
	var start := mb.v.size()
	for i in range(rings_n + 1):
		var th := PI * float(i) / float(rings_n)  # 0 top .. PI bottom
		for j in range(seg):
			var ph := TAU * float(j) / float(seg)
			var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			var p := d * R
			var front := -d.z  # 1 at the face
			# Jaw narrows, back of the head fuller
			if d.y < -0.15:
				p.x *= lerpf(1.0, 0.72, clampf((-d.y - 0.15) / 0.8, 0.0, 1.0))
			if d.z > 0.3 and d.y > -0.3:
				p.z *= 1.06
			if lod < 2:
				p += Vector3(0, 0, -1) * 0.024 * _bump(d, Vector3(0.0, -0.05, -1.0), 0.22)  # nose
				p += Vector3(0, -1, -0.4) * 0.006 * _bump(d, Vector3(0.0, -0.3, -1.0), 0.15)  # nose tip down
				p += Vector3(0, 0, -1) * 0.009 * _bump(d, Vector3(0.0, 0.25, -1.0), 0.35)  # brow ridge
				p += Vector3(0, 0, 1) * 0.012 * (_bump(d, Vector3(0.36, 0.13, -0.92), 0.16) + _bump(d, Vector3(-0.36, 0.13, -0.92), 0.16))  # sockets
				p += Vector3(0, 0, -1) * 0.007 * (_bump(d, Vector3(0.62, -0.1, -0.78), 0.25) + _bump(d, Vector3(-0.62, -0.1, -0.78), 0.25))
				p += Vector3(0, -0.4, -1) * 0.012 * _bump(d, Vector3(0.0, -0.78, -0.62), 0.28)  # chin
				p += Vector3(sign(d.x), 0, 0) * 0.016 * (_bump(d, Vector3(1.0, 0.0, 0.08), 0.2) + _bump(d, Vector3(-1.0, 0.0, 0.08), 0.2))  # ears
			var col := skin
			if lod < 2:
				if front < 0.25 and d.y > -0.1:
					col = hair  # short hair at back and sides
				if d.y > 0.55:
					col = hair
				if beard and d.y < -0.15 and front > 0.2:
					col = stubble
				var brows := _bump(d, Vector3(0.33, 0.3, -0.9), 0.12) + _bump(d, Vector3(-0.33, 0.3, -0.9), 0.12)
				if brows > 0.3:
					col = hair.darkened(0.2)
				var lips := _bump(d, Vector3(0.0, -0.42, -0.9), 0.14)
				if lips > 0.4:
					col = skin.lerp(Color(0.55, 0.3, 0.28), 0.5)
			# Lower face follows the jaw
			var jw := 0.0
			if d.y < -0.25 and d.z < 0.35:
				jw = clampf((-d.y - 0.25) / 0.25, 0.0, 1.0) * clampf((0.35 - d.z) / 0.4, 0.0, 1.0)
			var wpos := cen + p
			var id := SKIN
			if col == hair or col == hair.darkened(0.2):
				id = HAIR
			if jw > 0.01:
				mb.vert(wpos, d, col, id, JAW, HEAD, jw)
			else:
				mb.vert(wpos, d, col, id, HEAD)
	for i in range(rings_n):
		for j in range(seg):
			var j2 := (j + 1) % seg
			var a0 := start + i * seg + j
			var a1 := start + i * seg + j2
			var b0 := start + (i + 1) * seg + j
			var b1 := start + (i + 1) * seg + j2
			mb.tri(a0, b0, a1)
			mb.tri(a1, b0, b1)
	if lod == 0:
		# Eyes: white with a dark iris, and the dark of the open mouth behind the lips.
		for sx: float in [-1.0, 1.0]:
			var e := cen + Vector3(sx * 0.029, 0.014, -0.078)
			mb.lathe(e + Vector3(0, -0.0055, 0), [Vector2(0.0, 0.0), Vector2(0.0065, 0.002), Vector2(0.0075, 0.0055), Vector2(0.0065, 0.009), Vector2(0.0, 0.011)], 6,
				Color(0.78, 0.76, 0.72), EYE, HEAD, Callable(), Callable(func(a: float, y: float, c: Color) -> Color:
					return Color(0.1, 0.08, 0.06) if sin(a) < -0.55 else c))
		mb.lathe(cen + Vector3(0.0, -0.06, -0.06), [Vector2(0.0, -0.012), Vector2(0.026, -0.006), Vector2(0.026, 0.012), Vector2(0.0, 0.016)], 6,
			Color(0.18, 0.06, 0.06), MOUTH, JAW, Callable(), Callable(), HEAD, 0.6)


static func _bump(d: Vector3, at: Vector3, width: float) -> float:
	var t := d.distance_to(at.normalized())
	return exp(-(t * t) / (width * width))


static func _build_headgear(mb: MB, lod: int, lk: Dictionary, faction: Dictionary, tunic: Color) -> void:
	var head: String = lk["head"]
	var soviet: bool = lk["soviet"]
	var hc := _col(faction["helmet"])
	var cen := Vector3(0.0, 1.675, 0.004)
	var seg: int = [16, 10, 7][lod]
	var star := Color(0.72, 0.08, 0.06)
	match head:
		"helmet", "helmet_net":
			if soviet:
				# SSh-40: deep dome with a small flared rim
				var pr := [Vector2(0.0, 0.135), Vector2(0.05, 0.128), Vector2(0.09, 0.108), Vector2(0.115, 0.07),
					Vector2(0.126, 0.025), Vector2(0.128, -0.01), Vector2(0.137, -0.03), Vector2(0.14, -0.034)]
				mb.lathe(cen + Vector3(0, 0.012, 0.012), pr, seg, hc, METAL, HEAD,
					Callable(func(a: float, y: float) -> float: return 1.0 + 0.06 * maxf(0.0, sin(a)) if y < 0.0 else 1.04),
					Callable(), -1, 1.0, Callable(func(a: float, y: float) -> float: return maxf(0.0, 0.045 - y) * pow(maxf(0.0, -sin(a)), 0.7)))
				if lod < 2:
					mb.lathe(cen + Vector3(0.0, 0.09, -0.126), [Vector2(0.0, -0.012), Vector2(0.014, -0.004), Vector2(0.0, 0.01)], 5, star, CLOTH, HEAD)
			else:
				# M35 Stahlhelm: rounded crown, low brim at the front, flared skirt at sides and back
				var pr2 := [Vector2(0.0, 0.13), Vector2(0.055, 0.124), Vector2(0.095, 0.104), Vector2(0.118, 0.066),
					Vector2(0.126, 0.024), Vector2(0.128, -0.012), Vector2(0.134, -0.045), Vector2(0.152, -0.072)]
				var net: bool = head == "helmet_net"
				mb.lathe(cen + Vector3(0, 0.01, 0.014), pr2, seg, hc, METAL, HEAD,
					Callable(func(a: float, y: float) -> float:
						var back := maxf(0.0, sin(a))  # +Z is the back
						if y < -0.02:
							return lerpf(0.92, 1.06, back) + 0.04 * absf(cos(a))
						return 1.04),
					Callable(func(a: float, y: float, c: Color) -> Color:
						if net and y > -0.02 and (int(floor(a * 6.0)) + int(floor(y * 60.0))) % 2 == 0:
							return Color(0.17, 0.16, 0.12)
						return c), -1, 1.0,
					Callable(func(a: float, y: float) -> float: return maxf(0.0, 0.04 - y) * pow(maxf(0.0, -sin(a)), 0.6)))
				if lod == 0:
					# Air vent lugs and the national shield decal
					mb.box(Transform3D(Basis(), cen + Vector3(0.112, 0.045, 0.01)), Vector3(0.012, 0.012, 0.012), hc.darkened(0.3), METAL, HEAD)
					mb.box(Transform3D(Basis(), cen + Vector3(-0.112, 0.045, 0.01)), Vector3(0.012, 0.012, 0.012), hc.darkened(0.3), METAL, HEAD)
		"pilotka":
			# Soviet side cap: a boat-shaped cap worn tilted to the right, with the red star.
			var b := Basis(Vector3.FORWARD, -0.12)
			var xf := Transform3D(b, cen + Vector3(0.01, 0.083, 0.0))
			mb.lathe(cen + Vector3(0.008, 0.055, 0.0), [Vector2(0.084, 0.0), Vector2(0.085, 0.03), Vector2(0.06, 0.052), Vector2(0.0, 0.058)], 10, tunic.darkened(0.05), CLOTH, HEAD,
				Callable(func(a: float, y: float) -> float: return 1.0 + 0.32 * absf(sin(a)) if y < 0.04 else 1.0 + 0.2 * absf(sin(a))))
			mb.box(xf.translated_local(Vector3(0, 0.03, 0)), Vector3(0.035, 0.03, 0.2), tunic.darkened(0.1), CLOTH, HEAD)
			if lod < 2:
				mb.lathe(xf * Vector3(0.0, 0.0, -0.121) + Vector3(0, -0.012, 0), [Vector2(0.0, 0.0), Vector2(0.012, 0.01), Vector2(0.0, 0.02)], 5, star, CLOTH, HEAD)
		"cap":
			if soviet:
				# Furazhka: khaki crown, crimson band, black peak, star
				mb.lathe(cen + Vector3(0, 0.035, 0.0), [Vector2(0.0, 0.0), Vector2(0.105, 0.0), Vector2(0.106, 0.04)], seg, Color(0.55, 0.12, 0.2), CLOTH, HEAD)
				mb.lathe(cen + Vector3(0, 0.075, 0.0), [Vector2(0.104, 0.0), Vector2(0.125, 0.035), Vector2(0.12, 0.045), Vector2(0.0, 0.048)], seg, tunic, CLOTH, HEAD)
				if lod < 2:
					mb.lathe(cen + Vector3(0.0, 0.05, -0.108), [Vector2(0.0, -0.01), Vector2(0.011, -0.002), Vector2(0.0, 0.008)], 5, star, CLOTH, HEAD)
			else:
				# Schirmmütze: field grey crown, dark green band, black peak, eagle and cockade
				mb.lathe(cen + Vector3(0, 0.035, 0.0), [Vector2(0.0, 0.0), Vector2(0.105, 0.0), Vector2(0.106, 0.04)], seg, Color(0.14, 0.2, 0.16), CLOTH, HEAD)
				mb.lathe(cen + Vector3(0, 0.075, 0.0), [Vector2(0.104, 0.0), Vector2(0.13, 0.04), Vector2(0.125, 0.05), Vector2(0.0, 0.055)], seg, tunic, CLOTH, HEAD,
					Callable(func(a: float, y: float) -> float: return 1.0 + 0.12 * maxf(0.0, -sin(a)) if y > 0.02 else 1.0))
				if lod < 2:
					mb.box(Transform3D(Basis(), cen + Vector3(0.0, 0.095, -0.13)), Vector3(0.045, 0.014, 0.006), Color(0.75, 0.75, 0.7), METAL, HEAD)
					mb.box(Transform3D(Basis(), cen + Vector3(0.0, 0.055, -0.107)), Vector3(0.014, 0.014, 0.006), Color(0.7, 0.1, 0.08), CLOTH, HEAD)
			# Peak
			mb.box(Transform3D(Basis(Vector3.RIGHT, 0.32), cen + Vector3(0.0, 0.03, -0.115)), Vector3(0.16, 0.008, 0.06), Color(0.05, 0.05, 0.05), LEATHER, HEAD)
		"crew_cap":
			# Black Panzer beret (Schutzmütze): a padded beret over the head
			var pr3 := [Vector2(0.11, 0.0), Vector2(0.14, 0.04), Vector2(0.13, 0.08), Vector2(0.06, 0.11), Vector2(0.0, 0.115)]
			mb.lathe(cen + Vector3(0, 0.04, 0.01), pr3, seg, Color(0.06, 0.06, 0.065), CLOTH, HEAD)
			if lod < 2:
				mb.box(Transform3D(Basis(), cen + Vector3(0.0, 0.07, -0.118)), Vector3(0.04, 0.012, 0.006), Color(0.7, 0.7, 0.65), METAL, HEAD)
		"tanker":
			# Padded leather tanker's helmet: three rolls front to back and ear flaps
			var lc := Color(0.1, 0.08, 0.07)
			mb.lathe(cen + Vector3(0, -0.005, 0.0), [Vector2(0.0, 0.13), Vector2(0.07, 0.12), Vector2(0.11, 0.08), Vector2(0.122, 0.02), Vector2(0.12, -0.04)], seg, lc, LEATHER, HEAD,
				Callable(func(a: float, y: float) -> float:
					if sin(a) < -0.5 and y < 0.03:
						return 0.0 if y < -0.03 else 0.9
					return 1.0))
			if lod < 2:
				for k: float in [-0.045, 0.0, 0.045]:
					mb.cyl(Transform3D(Basis(Vector3.RIGHT, PI / 2.0), cen + Vector3(k, 0.118 - absf(k) * 0.4, 0.0)), 0.018, 0.018, 0.19, 5, lc.lightened(0.05), LEATHER, HEAD)
				for sx: float in [-1.0, 1.0]:
					mb.box(Transform3D(Basis(), cen + Vector3(sx * 0.115, -0.04, 0.0)), Vector3(0.025, 0.08, 0.07), lc, LEATHER, HEAD)


## Belt, straps, pouches, bags, rolled greatcoat and insignia.
static func _build_kit(mb: MB, lod: int, lk: Dictionary, tunic: Color, leather: Color) -> void:
	var soviet: bool = lk["soviet"]
	var role: String = lk["role"]
	var rank: String = lk["rank"]
	var equip: int = lk["equip"]
	var crew := role == "crew"
	var I := Basis()
	var metal := Color(0.22, 0.23, 0.22)
	var silver := Color(0.75, 0.75, 0.72)
	var brass := Color(0.62, 0.5, 0.25)
	# Belt
	mb.loft([_r(1.0, 0.172, 0.117, PELVIS), _r(1.045, 0.17, 0.114, PELVIS, SPINE, 0.6)], 14, leather, LEATHER, false, false)
	mb.box(Transform3D(I, Vector3(0.0, 1.022, -0.118)), Vector3(0.06, 0.045, 0.012), brass if soviet else metal, METAL, PELVIS)
	if crew:
		if not soviet and lod < 2:
			# Wrap jacket: the double-breasted front and death's head collar patches
			mb.box(Transform3D(Basis(Vector3.FORWARD, 0.35), Vector3(0.04, 1.3, -0.118)), Vector3(0.012, 0.25, 0.006), tunic.lightened(0.08), CLOTH, CHEST)
			for sx: float in [-1.0, 1.0]:
				mb.box(Transform3D(I, Vector3(sx * 0.05, 1.47, -0.075)), Vector3(0.03, 0.035, 0.008), Color(0.05, 0.05, 0.05), CLOTH, CHEST)
				mb.box(Transform3D(I, Vector3(sx * 0.05, 1.47, -0.08)), Vector3(0.012, 0.012, 0.004), silver, METAL, CHEST)
		if soviet and lod < 2:
			# Overall's front zip and pocket
			mb.box(Transform3D(I, Vector3(0.0, 1.22, -0.113)), Vector3(0.012, 0.35, 0.006), tunic.darkened(0.2), CLOTH, CHEST, SPINE, 0.5)
		if rank == "officer":
			mb.box(Transform3D(I, Vector3(0.1, 0.99, -0.08)), Vector3(0.05, 0.1, 0.06), leather, LEATHER, PELVIS)  # holster
		_insignia(mb, lod, lk, tunic, silver)
		return
	if not soviet:
		# Y-straps over the shoulders
		for sx: float in [-1.0, 1.0]:
			var xf := Transform3D(Basis(Vector3.FORWARD, sx * 0.12), Vector3(sx * 0.085, 1.25, -0.115))
			mb.box(xf, Vector3(0.026, 0.42, 0.008), leather, LEATHER, CHEST, SPINE, 0.7)
			mb.box(Transform3D(I, Vector3(sx * 0.09, 1.44, 0.0)), Vector3(0.028, 0.008, 0.2), leather, LEATHER, CHEST)
		mb.box(Transform3D(I, Vector3(0.0, 1.25, 0.113)), Vector3(0.026, 0.4, 0.008), leather, LEATHER, CHEST, SPINE, 0.7)
		var rifleman := role in ["rifleman", "assistant", "sniper"]
		if rifleman:
			# Two triple ammo pouches on the belt
			for sx: float in [-1.0, 1.0]:
				for k in range(3 if lod == 0 else 1):
					var px := sx * (0.05 + (0.035 * k if lod == 0 else 0.035))
					mb.box(Transform3D(I, Vector3(px, 1.03, -0.128)), Vector3(0.032 if lod == 0 else 0.1, 0.07, 0.034), leather, LEATHER, PELVIS, SPINE, 0.7)
		elif role == "officer" and lk["weapon"] == "smg":
			# MP 40 magazine pouches, canvas
			for sx: float in [-1.0, 1.0]:
				mb.box(Transform3D(Basis(Vector3.FORWARD, sx * 0.1), Vector3(sx * 0.085, 0.98, -0.125)), Vector3(0.075, 0.17, 0.03), Color(0.35, 0.33, 0.24), CLOTH, PELVIS)
		# Bread bag and canteen on the right hip
		mb.box(Transform3D(I, Vector3(0.13, 0.93, 0.07)), Vector3(0.06, 0.17, 0.2), Color(0.36, 0.34, 0.25), CLOTH, PELVIS)
		if lod < 2:
			mb.cyl(Transform3D(Basis(Vector3.RIGHT, 0.08), Vector3(0.17, 0.92, 0.09)), 0.042, 0.04, 0.16, 7, Color(0.35, 0.25, 0.15), CLOTH, PELVIS)
		# Gas mask canister across the back (fluted can)
		if role != "officer":
			mb.cyl(Transform3D(Basis(Vector3.FORWARD, 0.5), Vector3(0.02, 1.02, 0.16)), 0.055, 0.055, 0.27, 8, Color(0.31, 0.34, 0.29), METAL, PELVIS, SPINE, 0.6)
		# Entrenching tool and bayonet on the left hip
		if lod < 2 and (equip == 1 or rifleman):
			mb.box(Transform3D(Basis(Vector3.RIGHT, 0.1), Vector3(-0.15, 0.89, 0.07)), Vector3(0.03, 0.2, 0.15), leather, LEATHER, PELVIS)
			mb.box(Transform3D(Basis(Vector3.RIGHT, 0.1), Vector3(-0.17, 0.88, 0.1)), Vector3(0.018, 0.28, 0.025), metal, METAL, PELVIS)
	else:
		# Rolled greatcoat (skatka) from the left shoulder to the right hip
		if lod < 2 or equip == 0:
			var xf := Transform3D(Basis(Vector3.BACK, -0.78) * Basis.from_scale(Vector3(1.0, 1.0, 0.64)), Vector3(0.0, 1.235, 0.0))
			mb.torus(xf, 0.235, Vector2(0.045, 0.042), [18, 12, 8][lod], [7, 6, 4][lod], Color(0.4, 0.35, 0.28), CLOTH,
				Callable(func(p: Vector3) -> Array:
					if p.y > 1.33:
						return [CHEST, -1, 1.0]
					if p.y > 1.12:
						return [CHEST, SPINE, 0.5]
					return [PELVIS, SPINE, 0.6]))
		# Single ammo pouches
		for sx: float in [-1.0, 1.0]:
			mb.box(Transform3D(I, Vector3(sx * 0.07, 1.03, -0.125)), Vector3(0.07, 0.07, 0.035), leather, LEATHER, PELVIS, SPINE, 0.7)
		# Gas mask bag on the left hip
		if role != "officer":
			mb.box(Transform3D(Basis(Vector3.FORWARD, -0.1), Vector3(-0.15, 0.93, -0.02)), Vector3(0.07, 0.2, 0.18), Color(0.4, 0.38, 0.27), CLOTH, PELVIS)
		if lod < 2:
			# Canteen and spade
			mb.cyl(Transform3D(I, Vector3(0.16, 0.93, 0.08)), 0.04, 0.04, 0.15, 7, Color(0.3, 0.32, 0.22), CLOTH, PELVIS)
			if equip == 1:
				mb.box(Transform3D(I, Vector3(-0.03, 0.9, 0.13)), Vector3(0.14, 0.19, 0.03), Color(0.34, 0.3, 0.2), CLOTH, PELVIS)
		if rank == "officer":
			# Sam Browne cross strap
			mb.box(Transform3D(Basis(Vector3.FORWARD, -0.55), Vector3(0.0, 1.24, -0.118)), Vector3(0.03, 0.5, 0.008), leather, LEATHER, CHEST, SPINE, 0.7)
	if role == "officer" or rank == "officer":
		# Binoculars on the chest, pistol holster, map case
		mb.box(Transform3D(I, Vector3(-0.035, 1.27, -0.14)), Vector3(0.05, 0.08, 0.04), Color(0.08, 0.08, 0.08), METAL, CHEST)
		mb.box(Transform3D(I, Vector3(0.035, 1.27, -0.14)), Vector3(0.05, 0.08, 0.04), Color(0.08, 0.08, 0.08), METAL, CHEST)
		var hx := -0.1 if not soviet else 0.12
		mb.box(Transform3D(I, Vector3(hx, 0.99, -0.085)), Vector3(0.05, 0.1, 0.06), leather, LEATHER, PELVIS)
		if lod < 2:
			mb.box(Transform3D(I, Vector3(-0.16, 0.92, -0.02)), Vector3(0.025, 0.17, 0.2), leather, LEATHER, PELVIS)
	if role == "medic":
		# Red cross armband on the left arm and the medic's pouches
		mb.loft([_r(1.33, 0.06, 0.062, UA_L, -1, 1.0, -0.185), _r(1.26, 0.056, 0.058, UA_L, -1, 1.0, -0.185)], 10, Color(0.92, 0.92, 0.88), CLOTH, false, false)
		if lod < 2:
			mb.box(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-0.247, 1.295, 0.0)), Vector3(0.035, 0.012, 0.006), Color(0.75, 0.05, 0.05), CLOTH, UA_L)
			mb.box(Transform3D(I, Vector3(-0.247, 1.295, 0.0)), Vector3(0.006, 0.035, 0.012), Color(0.75, 0.05, 0.05), CLOTH, UA_L)
		for sx: float in [-1.0, 1.0]:
			mb.box(Transform3D(I, Vector3(sx * 0.07, 1.0, -0.128)), Vector3(0.08, 0.09, 0.04), Color(0.3, 0.26, 0.18) if not soviet else Color(0.38, 0.35, 0.24), LEATHER, PELVIS)
	if role == "mg":
		mb.box(Transform3D(I, Vector3(-0.1, 0.99, -0.12)), Vector3(0.05, 0.09, 0.05), leather, LEATHER, PELVIS)  # pistol / tool pouch
	if role == "assistant" and lod < 2:
		# Ammo boxes for the MG carried on a sling
		mb.box(Transform3D(I, Vector3(0.17, 0.84, 0.0)), Vector3(0.08, 0.16, 0.25), Color(0.25, 0.28, 0.22), METAL, PELVIS)
	_insignia(mb, lod, lk, tunic, silver)


## Collar tabs, shoulder straps, breast eagle, rank braid and NCO / officer marks.
static func _insignia(mb: MB, lod: int, lk: Dictionary, tunic: Color, silver: Color) -> void:
	if lod == 2:
		return
	var soviet: bool = lk["soviet"]
	var rank: String = lk["rank"]
	var crew: bool = lk["role"] == "crew"
	var I := Basis()
	# Shoulder straps
	for sx: float in [-1.0, 1.0]:
		var sc := tunic.darkened(0.12)
		if not soviet and not crew:
			sc = Color(0.17, 0.21, 0.18)
		if rank == "officer":
			sc = Color(0.62, 0.62, 0.58) if not soviet else Color(0.5, 0.1, 0.18)
		mb.box(Transform3D(I, Vector3(sx * 0.13, 1.455, 0.0)), Vector3(0.05, 0.008, 0.12), sc, CLOTH, CHEST)
		if rank == "nco" and not soviet:
			mb.box(Transform3D(I, Vector3(sx * 0.13, 1.46, 0.0)), Vector3(0.054, 0.006, 0.124), silver, METAL, CHEST)
		if rank == "corporal" and not soviet:
			# Gefreiter chevron on the left sleeve
			if sx < 0.0:
				mb.box(Transform3D(Basis(Vector3.RIGHT, 0.0) * Basis(Vector3.FORWARD, 0.5), Vector3(-0.245, 1.33, -0.01)), Vector3(0.008, 0.05, 0.008), silver, METAL, UA_L)
				mb.box(Transform3D(Basis(Vector3.FORWARD, -0.5), Vector3(-0.245, 1.33, 0.02)), Vector3(0.008, 0.05, 0.008), silver, METAL, UA_L)
	# Collar tabs
	for sx: float in [-1.0, 1.0]:
		var pos := Vector3(sx * 0.045, 1.49, -0.06)
		if soviet:
			var tab := Color(0.55, 0.1, 0.22)
			if crew:
				tab = Color(0.1, 0.1, 0.1)
			mb.box(Transform3D(Basis(Vector3.UP, sx * 0.5), pos), Vector3(0.035, 0.03, 0.006), tab, CLOTH, CHEST, NECK, 0.6)
			var marks := 0
			var square := false
			match rank:
				"corporal":
					marks = 1
				"nco":
					marks = 3
				"officer":
					marks = 2
					square = true
			for k in range(marks):
				var off := Vector3(sx * (0.006 + 0.008 * k), 0.0, -0.004)
				mb.box(Transform3D(Basis(Vector3.UP, sx * 0.5), pos + off), Vector3(0.006, 0.006 if square else 0.008, 0.004), Color(0.8, 0.75, 0.6) if not square else Color(0.65, 0.1, 0.1), METAL, CHEST, NECK, 0.6)
		elif not crew:
			mb.box(Transform3D(Basis(Vector3.UP, sx * 0.5), pos), Vector3(0.03, 0.025, 0.006), Color(0.15, 0.2, 0.17), CLOTH, CHEST, NECK, 0.6)
			mb.box(Transform3D(Basis(Vector3.UP, sx * 0.5), pos + Vector3(0, 0, -0.003)), Vector3(0.024, 0.004, 0.004), Color(0.7, 0.72, 0.68), CLOTH, CHEST, NECK, 0.6)
			mb.box(Transform3D(Basis(Vector3.UP, sx * 0.5), pos + Vector3(0, 0.008, -0.003)), Vector3(0.024, 0.004, 0.004), Color(0.7, 0.72, 0.68), CLOTH, CHEST, NECK, 0.6)
			if rank == "nco" or rank == "officer":
				# Tresse: silver braid along the collar edge
				mb.box(Transform3D(Basis(Vector3.UP, sx * 0.6), Vector3(sx * 0.04, 1.52, -0.05)), Vector3(0.05, 0.006, 0.004), silver, METAL, NECK)
	if not soviet:
		# Breast eagle above the right pocket
		if lod == 0:
			var e := Vector3(0.085, 1.385, -0.118)
			mb.box(Transform3D(I, e), Vector3(0.06, 0.008, 0.004), Color(0.68, 0.68, 0.62), CLOTH, CHEST)
			mb.box(Transform3D(Basis(Vector3.FORWARD, 0.35), e + Vector3(-0.02, -0.006, 0)), Vector3(0.025, 0.006, 0.004), Color(0.68, 0.68, 0.62), CLOTH, CHEST)
			mb.box(Transform3D(Basis(Vector3.FORWARD, -0.35), e + Vector3(0.02, -0.006, 0)), Vector3(0.025, 0.006, 0.004), Color(0.68, 0.68, 0.62), CLOTH, CHEST)
			mb.box(Transform3D(I, e + Vector3(0, 0.005, 0)), Vector3(0.008, 0.012, 0.004), Color(0.68, 0.68, 0.62), CLOTH, CHEST)
	if crew:
		return
	# Breast pockets with flaps, and the tunic buttons
	for sx: float in [-1.0, 1.0]:
		var pc := tunic.darkened(0.06)
		mb.box(Transform3D(I, Vector3(sx * 0.085, 1.32, -0.117)), Vector3(0.075, 0.085, 0.01), pc, CLOTH, CHEST)
		mb.box(Transform3D(I, Vector3(sx * 0.085, 1.363, -0.121)), Vector3(0.08, 0.025, 0.008), pc.darkened(0.08), CLOTH, CHEST)
	if lod == 0:
		var bc := Color(0.4, 0.42, 0.38) if not soviet else Color(0.25, 0.22, 0.14)
		var ys := [1.42, 1.33, 1.24, 1.14] if not soviet else [1.45, 1.41, 1.37]
		for y: float in ys:
			mb.box(Transform3D(I, Vector3(0.0, y, -0.114 if y > 1.2 else -0.108)), Vector3(0.012, 0.012, 0.008), bc, METAL, CHEST if y > 1.2 else SPINE)


## A shader with a "fill" of its own that follows the hour like the uniforms' does.
static func add_filled(sm: ShaderMaterial) -> void:
	sm.set_shader_parameter("fill", _fill)
	_lit.append(weakref(sm))

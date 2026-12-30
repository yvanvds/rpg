// The trees of a forest from afar (#408; docs/design/world-building.md, "The trees"): a picture of each, turned to who looks at it.
//
// tools/render_tree_pictures.gd takes them, of every kind from eight sides and four heights, straight on, without
// any light: how light a place is, how ripe the leaf there (leaf_colour.gdshaderinc), whether it is bark, and which way
// it faces. So a tree has its own colours and the light of the hour, as the one that it takes over from. trees.glsl
// lists them: the matrix has only the place and the size, and the colour which picture, how the tree is turned, and how
// much there is of it while it comes.
//
// With for_shadow it is what throws the shadow: turned to the sun, and behind the middle of the tree, so that a tree does not
// lie in the shadow of its own picture.
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/world/leaf_colour.gdshaderinc"
#include "res://scenes/world/lamp_light.gdshaderinc"

const float TURNS = 8.0;
const float TILTS = 4.0;
// Degrees from one height to the next.
const float TILT = 25.0;

// R how light, G how ripe or how warm, B whether it is bark, A whether there is anything.
uniform sampler2DArray looks : filter_linear_mipmap, repeat_disable;
uniform sampler2DArray faces : filter_linear_mipmap, repeat_disable, hint_normal;
// Of each kind, in metres: how wide a picture is, and how high its middle (TreeField.picture_of()).
uniform vec2 sizes[192];
// The colour of the leaves of each kind, for a tree without one of a palette.
uniform vec3 own_leaves[192];
// The colour in which the bark of each kind glows (#410), or black. The bark of such a kind has in G how much it does.
uniform vec3 glows[192];
// Of each kind, 1 when what glows is moss (#413): then the bark is as green there by day too.
uniform float mossy[192];
// Of each kind, 1 when what glows are drops (#455): by day they only catch the light a little. And 2 when it is the knot of a lamp tree (#458).
uniform float dewy[192];
// Of such a kind the crown is lit from within at night, as painterly_foliage.gdshader has it.
uniform vec4 lamp_color : source_color = vec4(0.6, 1.0, 0.45, 1.0);
uniform float lamp_strength = 0.75;
uniform float lamp_height = 3.0;
varying vec2 off_foot;
uniform vec4 moss_color : source_color = vec4(0.45, 0.56, 0.2, 1.0);
uniform bool for_shadow = false;
uniform vec4 backlight_color : source_color = vec4(0.95, 1.0, 0.6, 1.0);
uniform float backlight_strength : hint_range(0.0, 1.0) = 0.35;
// A trunk that is this wide in the picture, in its own pixels, is drawn from however far away.
uniform float thinnest : hint_range(0.5, 8.0) = 2.0;
// How much of the sun is left on a crown that lies in its own shade in places, as the leaves of the near ones do.
uniform float sun_share : hint_range(0.0, 1.0) = 0.8;

varying flat vec3 own_color;
varying flat float bark_light;
varying flat vec3 glow;
varying flat float is_mossy;
varying flat float is_dewy;
varying flat float lit;
varying flat vec3 right;
varying flat vec3 up;
varying flat vec3 toward;
// The first column, how much there is of the next one, the row and the layer; and how much of the tree there is.
varying flat vec4 which;
varying flat float shown;
varying float bark;

void vertex() {
	int kind = int(COLOR.r + 0.5);
	vec3 size = vec3(MODEL_MATRIX[0].x, MODEL_MATRIX[1].y, 0.0);
	vec3 middle = MODEL_MATRIX[3].xyz + vec3(0.0, sizes[kind].y * size.y, 0.0);
	toward = for_shadow ? normalize(INV_VIEW_MATRIX[2].xyz) : normalize(CAMERA_POSITION_WORLD - middle);
	right = normalize(vec3(toward.z, 0.0, -toward.x) + vec3(1e-5, 0.0, 0.0));
	up = cross(toward, right);
	// No two trees change their picture at the same place.
	float own = fract(COLOR.g * 5.3);
	float column = fract((atan(toward.x, toward.z) - COLOR.g) / TAU + 1.0) * TURNS;
	float row = clamp(floor(degrees(asin(clamp(toward.y, -1.0, 1.0))) / TILT + 0.3 + 0.4 * own), 0.0, TILTS - 1.0);
	which = vec4(floor(column), smoothstep(0.25, 0.75, fract(column)), row, float(kind));
	shown = COLOR.b;
	own_color = dot(INSTANCE_CUSTOM.gba, vec3(1.0)) > 0.0 ? INSTANCE_CUSTOM.gba : own_leaves[kind];
	bark_light = INSTANCE_CUSTOM.r;
	glow = glows[kind];
	is_mossy = mossy[kind];
	is_dewy = min(dewy[kind], 1.0);
	lit = dewy[kind] > 1.5 ? mix(0.05, 0.8, lamp_lit(MODEL_MATRIX[3].xz, twilight)) : -1.0;
	vec2 at = vec2(UV.x - 0.5, 0.5 - UV.y) * sizes[kind].x;
	off_foot = vec2(at.x * size.x, at.y * size.y + sizes[kind].y * size.y);
	VERTEX = middle + right * at.x * size.x + up * at.y * size.y - (for_shadow ? 0.4 * sizes[kind].y * toward : vec3(0.0));
	NORMAL = toward;
	sky_open = canopy_open(VERTEX);
}

float chance(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 frame = vec2(1.0 / TURNS, 1.0 / TILTS);
	vec2 texel = UV * frame * vec2(textureSize(looks, 0).xy);
	float mip = clamp(0.5 * log2(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel)))), 0.0, 5.0);
	vec3 one = vec3((vec2(mod(which.x, TURNS), which.z) + UV) * frame, which.w);
	vec3 other = vec3((vec2(mod(which.x + 1.0, TURNS), which.z) + UV) * frame, which.w);
	vec4 look = mix(textureLod(looks, one, mip), textureLod(looks, other, mip), which.y);
	vec2 aside = mix(textureLod(faces, one, max(mip - 1.0, 0.0)), textureLod(faces, other, max(mip - 1.0, 0.0)), which.y).xy * 2.0 - 1.0;
	vec3 face = vec3(aside, sqrt(max(1.0 - dot(aside, aside), 0.0)));
	if (shown < 1.0) {
		look.a *= step(chance(floor(UV * 48.0) + which.w), shown);
	}
	ALPHA = look.a;
	// Far away a trunk fills less than half a pixel, and without it the crown hangs in the air (#472). So in the one column of pixels where it stands, a trace of bark is enough.
	float beside = abs(UV.x - 0.5) / max(fwidth(UV.x), 1e-6);
	ALPHA_SCISSOR_THRESHOLD = mix(0.5, min(thinnest * exp2(-mip), 0.5), clamp(2.0 * look.b, 0.0, 1.0) * (1.0 - smoothstep(0.5, 1.0, beside)));
	bark = look.b;
	float light = 3.0 * look.r * look.r;
	vec3 leaves = leaf_colour(own_color, light, look.g * 2.0 - 1.0);
	float is_glowing = step(1e-4, glow.r);
	vec3 wood = min(look.r * look.r * bark_light * (1.0 + 1.1 * (1.0 - is_glowing) * (look.g - 0.5) * vec3(1.0, 0.0, -1.0)), vec3(1.0));
	wood *= mix(vec3(1.0), moss_color.rgb / dot(moss_color.rgb, vec3(0.2126, 0.7152, 0.0722)), is_mossy * look.g);
	ALBEDO = mix(leaves, wood, bark);
	// Of a lamp only the knot: from afar a trace of it is mixed into the thin trunk below.
	float glowing = lit >= 0.0 ? smoothstep(0.25, 0.7, look.g) : look.g;
	EMISSION = glow * (glowing * bark * is_glowing) * (lit >= 0.0 ? lit : mix(1.0, 0.1, twilight * max(is_mossy, is_dewy)));
	vec2 away = (off_foot - vec2(0.0, lamp_height)) / 4.0;
	EMISSION += lamp_color.rgb * leaves * ((1.0 - bark) * is_mossy * lamp_strength * (1.0 - twilight) / (1.0 + dot(away, away)));
	NORMAL = normalize((VIEW_MATRIX * vec4(right * face.x + up * face.y + toward * face.z, 0.0)).xyz);
	ROUGHNESS = 0.8;
	SPECULAR = 0.1;
	AO = sky_open;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	float strongest = max(max(own_color.r, own_color.g), max(own_color.b, 1e-3));
	vec3 through = mix(vec3(1.0), own_color / strongest, 0.5) * (1.0 - bark);
	DIFFUSE_LIGHT += light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD) * sun_share * painterly_lit(n_dot_l, reach);
	DIFFUSE_LIGHT += light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD) * sun_share * through * backlight_strength * clamp(-n_dot_l, 0.0, 1.0);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
}

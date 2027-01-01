// What people made of the ground round their house (#495; docs/design/plots.md, "The ground"): paths worn into the grass, mud, cobbles and gravel, laid over the ground that is there and thinning out at their edges.
//
// COLOR says how much of each lies at a vertex: r worn earth, g mud, b cobbles, a gravel; UV2.x how much straw was dropped there, and UV2.y how deep the ruts are. Its light is the engine's own, as that of the ground
// (ground.gdshader), so that the one goes over into the other.
//
// UV is there only on a course for horses (#506): as long as there is sand, and the way they run over it.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#include "res://scenes/shaders/cloud_cover.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"
#include "res://scenes/shaders/canopy.gdshaderinc"

uniform sampler2D worn_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D worn_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobbles_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobbles_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D straw_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
// Metres that each texture is wide: worn earth, mud, cobbles, gravel.
uniform vec4 tile = vec4(2.6, 2.6, 2.2, 1.6);
uniform vec4 worn_tint : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform vec4 mud_tint : source_color = vec4(0.85, 0.78, 0.7, 1.0);
uniform vec4 cobbles_tint : source_color = vec4(1.4, 1.36, 1.26, 1.0);
uniform vec4 gravel_tint : source_color = vec4(1.25, 1.2, 1.1, 1.0);
uniform vec4 sand_tint : source_color = vec4(0.74, 0.76, 0.8, 1.0);
const float SAND_TILE = 2.0;
// Metres from the eye at which hoofprints are gone.
const float PRINTS_TO = 30.0;
// How white the gravel is: 1 is limestone that somebody paid for (#504).
instance uniform float gravel_white : hint_range(0.0, 1.0) = 0.0;
// So much nearer to the eye than where it is, as a share: or the ground under it would show through from afar.
const float LIFTED = 0.004;

varying vec3 place;
varying float v_open;
varying float v_sun;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_open = canopy_open(place);
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * NORMAL);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX * (1.0 - LIFTED), 1.0);
}

vec2 by_chance(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xx + p.yz) * p.zy);
}

// How deep the ground is trodden at a place, by hooves that went along: in each cell one print or none, its open end to where the horse came from, and the sand that it threw up behind it.
float prints(vec2 at, vec2 along) {
	float deep = 0.0;
	for (int i = 0; i < 2; i++) {
		float wide = i == 0 ? 0.37 : 0.31;
		vec2 turned = i == 0 ? at : vec2(at.x * 0.8 - at.y * 0.6, at.x * 0.6 + at.y * 0.8) + 7.3;
		vec2 cell = floor(turned / wide);
		vec2 chance = by_chance(cell + float(i) * 51.0);
		vec2 from = (turned / wide - cell - 0.5) * wide - (chance - 0.5) * (wide - 0.18);
		if (i == 1) {
			from = vec2(from.x * 0.8 + from.y * 0.6, -from.x * 0.6 + from.y * 0.8);
		}
		vec2 own = normalize(along + (by_chance(cell.yx + 9.0) - 0.5) * 0.5);
		vec2 on = vec2(dot(from, vec2(-own.y, own.x)), dot(from, own)) / vec2(0.062, 0.07);
		float out_ = length(on);
		// A shoe goes in deepest at the toe; behind, between its ends, nearly not.
		float print = (1.0 - smoothstep(0.55, 1.25, out_)) * mix(0.25, 1.0, smoothstep(-0.9, 0.5, on.y));
		float thrown = (1.0 - smoothstep(0.1, 1.0, length((on - vec2(0.0, -1.5)) * vec2(0.8, 1.2)))) * 0.5;
		deep += step(0.16, fract(chance.x * 7.7)) * (0.45 + 0.55 * fract(chance.y * 5.3)) * (print - thrown);
	}
	return deep;
}

void fragment() {
	vec4 broad = texture(noise_texture, place.xz / 3.1);
	vec4 fine = texture(noise_texture, place.xz / 0.83 + 0.4);
	float torn = (broad.r - 0.5) * 0.7 + (fine.g - 0.5) * 0.5;
	vec4 lies = COLOR;
	float all = lies.r + lies.g + lies.b + lies.a;
	float covers = smoothstep(0.32, 0.62, all + torn);
	// What lies over what: each has edges of its own.
	lies *= 1.0 + 0.8 * (vec4(broad.g, broad.b, fine.r, fine.b) - 0.5);
	lies = pow(max(lies, vec4(0.0)), vec4(3.0));
	lies /= max(dot(lies, vec4(1.0)), 1e-4);
	vec3 albedo = vec3(0.0);
	vec3 lean = vec3(0.0);
	vec2 at = place.xz / tile.x;
	vec2 ddx = dFdx(place.xz);
	vec2 ddy = dFdy(place.xz);
	if (lies.r > 0.01) {
		albedo += lies.r * worn_tint.rgb * textureGrad(worn_albedo, at, ddx / tile.x, ddy / tile.x).rgb;
		lean += lies.r * textureGrad(worn_normal, at, ddx / tile.x, ddy / tile.x).rgb;
	}
	if (lies.g > 0.01) {
		at = place.xz / tile.y;
		albedo += lies.g * mud_tint.rgb * textureGrad(mud_albedo, at, ddx / tile.y, ddy / tile.y).rgb;
		lean += lies.g * textureGrad(mud_normal, at, ddx / tile.y, ddy / tile.y).rgb;
	}
	if (lies.b > 0.01) {
		at = place.xz / tile.z;
		albedo += lies.b * cobbles_tint.rgb * textureGrad(cobbles_albedo, at, ddx / tile.z, ddy / tile.z).rgb;
		lean += lies.b * textureGrad(cobbles_normal, at, ddx / tile.z, ddy / tile.z).rgb;
	}
	if (lies.a > 0.01) {
		at = place.xz / tile.w;
		vec3 stones = gravel_tint.rgb * textureGrad(gravel_albedo, at, ddx / tile.w, ddy / tile.w).rgb;
		albedo += lies.a * mix(stones, vec3(1.0, 0.95, 0.84) * (0.19 + 1.4 * dot(stones, vec3(0.333))), gravel_white);
		lean += lies.a * textureGrad(gravel_normal, at, ddx / tile.w, ddy / tile.w).rgb;
	}
	// Where many feet went it is paler, and where water stands darker.
	albedo *= mix(0.82, 1.14, broad.a) * mix(1.0, 0.72, UV2.y);
	// Stalk by stalk: it is thin where only some of them lie.
	vec3 stalks = texture(straw_albedo, place.xz / 1.3).rgb;
	float straw = smoothstep(0.35, 0.95, UV2.x * 1.15 + 0.7 * (fine.a - 0.5) + 0.7 * (broad.b - 0.5) + 1.6 * (dot(stalks, vec3(0.333)) - 0.2) * step(0.05, UV2.x));
	albedo = mix(albedo, stalks * 1.1, 0.85 * straw);
	covers = max(covers, 0.75 * straw);
	float much = length(UV);
	float sand = smoothstep(0.3, 0.72, much + 0.8 * torn) * step(0.01, much);
	vec2 trodden = vec2(0.0);
	if (sand > 0.01) {
		vec3 grains = sand_tint.rgb * textureGrad(sand_albedo, place.xz / SAND_TILE, ddx / SAND_TILE, ddy / SAND_TILE).rgb * mix(0.78, 1.12, broad.a);
		vec2 bumps = textureGrad(sand_normal, place.xz / SAND_TILE, ddx / SAND_TILE, ddy / SAND_TILE).xy * 2.0 - 1.0;
		float near = 1.0 - smoothstep(PRINTS_TO * 0.5, PRINTS_TO, length(VERTEX));
		if (near > 0.0) {
			vec2 along = UV / much;
			float here = prints(place.xz, along);
			trodden = vec2(here - prints(place.xz + vec2(0.012, 0.0), along), here - prints(place.xz + vec2(0.0, 0.012), along)) * vec2(1.0, -1.0) * -2.2 * near * sand;
			grains *= 1.0 - 0.3 * clamp(here, -0.3, 1.0) * near;
		}
		albedo = mix(albedo, grains, sand);
		lies *= 1.0 - sand;
		lean *= 1.0 - sand;
		trodden += bumps * 0.8 * sand;
	}
	covers = max(covers, sand);
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float wet = rain_state.x * rain_reaches(place.xz);
	float puddle = max(rain_puddle(broad.r + 0.3 * lies.g + 0.4 * UV2.y, up) * wet, 0.0);
	albedo *= mix(1.0, 0.62, 0.75 * wet * (1.0 - straw));
	ALBEDO = albedo;
	vec2 slope = ((lean.xy / max(lies.r + lies.g + lies.b + lies.a, 0.01) * 2.0 - 1.0) * 0.9 * (1.0 - sand) + trodden) * (1.0 - puddle);
	vec3 x = normalize(mat3(VIEW_MATRIX) * vec3(1.0, 0.0, 0.0));
	vec3 z = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 0.0, 1.0));
	NORMAL = normalize(NORMAL + x * slope.x - z * slope.y);
	ROUGHNESS = mix(mix(1.0, 0.62, max(0.7 * wet, 0.45 * lies.g)), 0.06, puddle);
	SPECULAR = mix(0.25, 0.5, max(wet, puddle));
	AO = v_open;
	v_sun = cloud_light_from_here(place);
	ALPHA = covers;
}

float schlick(float cosine) {
	float left = 1.0 - cosine;
	return left * left * left * left * left;
}

void light() {
	vec3 half_way = normalize(VIEW + LIGHT);
	float to_sun = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float to_eye = max(dot(NORMAL, VIEW), 1e-4);
	float light_half = clamp(dot(LIGHT, half_way), 0.0, 1.0);
	float normal_half = clamp(dot(NORMAL, half_way), 0.0, 1.0);
	float grazing = 2.0 * light_half * light_half * ROUGHNESS - 0.5;
	vec3 light = LIGHT_COLOR * canopy_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL ? v_open : 1.0, FRAGCOORD) * (LIGHT_IS_DIRECTIONAL && SPECULAR_AMOUNT > 0.0 ? v_sun : 1.0);
	DIFFUSE_LIGHT += light / PI * to_sun * (1.0 + grazing * schlick(to_eye)) * (1.0 + grazing * schlick(to_sun));
	float alpha = ROUGHNESS * ROUGHNESS;
	float a = normal_half * alpha;
	float k = alpha / (1.0 - normal_half * normal_half + a * a);
	float seen = 0.5 / mix(2.0 * to_sun * to_eye, to_sun + to_eye, alpha);
	SPECULAR_LIGHT += light * SPECULAR_AMOUNT * to_sun * k * k / PI * seen * mix(0.04, 1.0, schlick(light_half));
}

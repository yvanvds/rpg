// The rock of a cave (#383; docs/design/world-building.md, "A cave"), with the textures of the ground's rock laid on
// from all sides, rubble on its floor and moss where it is out in the open.
//
// COLOR.r is how much of the light from outside comes to a vertex and COLOR.g how much it is out in the open (CaveShape).
// By that it leaves out what knows nothing of a roof: the light from all round, and the quarter of the sun that its
// shadows let through. A probe gives it the first (Cave), with SDFGI as without, so it needs none of the lights that
// fill the shade then.
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// How often each repeats in a metre.
uniform vec4 repeats = vec4(0.37, 0.09, 0.5, 0.6);
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 moss_tint = vec3(0.8, 0.62, 0.5);
uniform float bump : hint_range(0.0, 2.0) = 1.0;
// What one sees by where there is no light at all.
uniform vec3 least_light : source_color = vec3(0.15, 0.16, 0.18);
// How much of the sun its shadows leave (world_environment.tscn).
uniform float sun_in_shadow : hint_range(0.0, 1.0) = 0.25;

varying vec3 place;
varying vec3 facing;
varying float comes_in;

void vertex() {
	place = VERTEX;
	facing = NORMAL;
	comes_in = COLOR.r;
}

vec4 from_all_sides(sampler2D image, vec3 at, vec3 share) {
	return texture(image, at.zy) * share.x + texture(image, at.xz) * share.y + texture(image, at.xy) * share.z;
}

// The way a normal map leans, in the cave's own metres.
vec3 lean(sampler2D image, vec3 at, vec3 share) {
	vec2 x = texture(image, at.zy).xy * 2.0 - 1.0;
	vec2 y = texture(image, at.xz).xy * 2.0 - 1.0;
	vec2 z = texture(image, at.xy).xy * 2.0 - 1.0;
	return vec3(0.0, -x.y, x.x) * share.x + vec3(y.x, 0.0, -y.y) * share.y + vec3(z.x, -z.y, 0.0) * share.z;
}

void fragment() {
	vec3 up = normalize(facing);
	vec3 share = pow(abs(up), vec3(4.0));
	share /= share.x + share.y + share.z;
	vec3 at = place * vec3(1.0, -1.0, 1.0);
	vec4 rock = from_all_sides(rock_albedo, at * repeats.x, share);
	vec3 large = from_all_sides(cliff_albedo, at * repeats.y, share).rgb;
	vec3 colour = rock.rgb * mix(vec3(1.0), large / textureLod(cliff_albedo, vec2(0.5), 16.0).rgb, 0.7);
	vec3 leans = lean(rock_normal, at * repeats.x, share);
	vec4 ground = texture(floor_albedo, at.xz * repeats.z);
	float lies = smoothstep(0.72, 0.9, up.y + 0.25 * (ground.a - rock.a));
	colour = mix(colour, ground.rgb, lies);
	vec2 stones = texture(floor_normal, at.xz * repeats.z).xy * 2.0 - 1.0;
	leans = mix(leans, vec3(stones.x, 0.0, -stones.y), lies);
	vec4 moss = texture(moss_albedo, at.xz * repeats.w);
	float grown = COLOR.g * smoothstep(0.75, 0.95, up.y + 0.5 * (moss.a - rock.a));
	colour = mix(colour, moss.rgb * moss_tint, grown);

	ALBEDO = colour * tint;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * (up + leans * bump));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	AO = comes_in;
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = ALBEDO * least_light * (1.0 - comes_in);
}

void light() {
	float comes = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		// The fill lights are the ones without specular light.
		float shadow = clamp((ATTENUATION - sun_in_shadow) / (1.0 - sun_in_shadow), 0.0, 1.0);
		comes = SPECULAR_AMOUNT <= 0.0 ? 0.0 : mix(shadow, ATTENUATION, comes_in);
	}
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * comes * max(dot(NORMAL, LIGHT), 0.0);
}

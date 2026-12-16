shader_type canvas_item;
render_mode unshaded;

// Grade the same distant ridge and cloud banks in the menu and the arena.
// UV is in the original panorama, so the disc and its halo stay aligned on rotation.
uniform vec4 shadow : source_color;
uniform vec4 light : source_color;
uniform vec4 halo : source_color;
uniform vec4 horizon : source_color;
uniform float exposure;
uniform float mist;

void fragment() {
	vec3 paint = texture(TEXTURE, UV).rgb;
	vec2 sun = (UV - vec2(0.909, 0.166)) * vec2(3., 1.);
	float radius = length(sun);
	float lum = dot(paint, vec3(.30, .56, .14));
	float mountains = smoothstep(.42, .69, UV.y);
	float air = smoothstep(.045, .47, lum * exposure);
	vec3 graded = mix(shadow.rgb, light.rgb, air);
	graded += (paint - vec3(lum)) * .44;
	graded = mix(graded, horizon.rgb, .25 * mountains + mist * smoothstep(.30, .82, UV.y));
	graded = mix(graded, halo.rgb, exp(-radius * 3.) * halo.a);
	float disc = smoothstep(.02, .43, paint.r - paint.b);
	graded = mix(graded, vec3(1., .95, .81), disc * .95);
	float rays = sin(atan(sun.y, sun.x) * 19.) * 0.032;
	graded += rays * smoothstep(.11, .21, radius) * exp(-radius * 1.9) * halo.a;
	COLOR = vec4(graded, COLOR.a);
}

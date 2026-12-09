
shader_type canvas_item;

uniform sampler2D noise : repeat_enable, filter_nearest;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

// Configuración de líneas.
uniform float line_count : hint_range(0.0, 20.0) = 8.0;
uniform float distortion_power : hint_range(0.0, 0.1) = 0.034;
uniform float line_falloff : hint_range(0.0, 1.0) = 0.5;
uniform float mask_size : hint_range(0.0, 1.0) = 0.35;
uniform float mask_edge : hint_range(0.0, 1.0) = 0.75;
uniform float animation_speed : hint_range(1.0, 20.0) = 12.0;
uniform float blur_strength : hint_range(0.0, 0.01) = 0.002;
uniform float effect_power : hint_range(0.0, 1.0) = 0.0;

// Dirección del Dash.
uniform float dash_lateral : hint_range(0.0, 1.0) = 0.0;
uniform float dash_side : hint_range(-1.0, 1.0) = 0.0;

// Desplazamiento del túnel.
uniform vec2 tunnel_offset = vec2(0.0, 0.0);

// Túnel radial.
uniform vec4 tunnel_line_color : source_color = vec4(0.8, 0.9, 1.0, 0.7);
uniform float tunnel_line_density : hint_range(0.0, 1.0) = 0.65;
uniform float tunnel_line_falloff : hint_range(0.0, 1.0) = 0.35;
uniform float tunnel_zoom : hint_range(0.001, 0.05) = 0.01;

// Ancho de la zona de líneas desde el borde.
uniform float lateral_edge_width : hint_range(0.05, 0.8) = 0.42;


float inv_lerp(float from, float to, float value) {
	return (value - from) / (to - from);
}


vec2 polar_coordinates(vec2 uv, vec2 center, float zoom, float repeat_value) {
	vec2 dir = uv - center;
	float radius = length(dir) * 2.0;
	float angle = atan(dir.y, dir.x) / (PI * 2.0);

	return mod(vec2(radius * zoom, angle * repeat_value), 1.0);
}


vec2 rotate_uv(vec2 uv, vec2 pivot, float rotation) {
	float cosa = cos(rotation);
	float sina = sin(rotation);

	uv -= pivot;

	return vec2(
		cosa * uv.x - sina * uv.y,
		sina * uv.x + cosa * uv.y
	) + pivot;
}


void fragment() {
	vec2 center = vec2(0.5) + tunnel_offset;
	center = clamp(center, vec2(0.15), vec2(0.85));

	float rotation = floor(TIME * animation_speed);

	// PATRÓN RADIAL ORIGINAL.
	vec2 radial_uv = polar_coordinates(
		rotate_uv(UV, center, rotation),
		center,
		0.01,
		line_count
	);

	float radial_noise = texture(noise, radial_uv).r;
	float radial_distance = length(UV - center);

	float radial_mask = 1.0 - smoothstep(
		mask_size,
		mask_edge,
		radial_distance
	);

	float radial_lines = smoothstep(
		1.0 - line_falloff,
		1.0,
		radial_noise
	);

	radial_lines *= radial_mask;

	// PATRÓN LATERAL ORIGINAL.
	vec2 lateral_uv = vec2(
		UV.y * line_count + TIME * animation_speed * 0.08,
		UV.x * 0.03
	);

	float lateral_noise = texture(noise, lateral_uv).r;

	float lateral_lines = smoothstep(
		1.0 - line_falloff,
		1.0,
		lateral_noise
	);

	// NUEVA MÁSCARA PARA EL DASH LATERAL.
	// Dash derecha: líneas desde el borde izquierdo.
	// Dash izquierda: líneas desde el borde derecho.
	float distancia_borde = mix(
		UV.x,
		1.0 - UV.x,
		step(0.0, dash_side)
	);

	float mascara_borde = 1.0 - smoothstep(
		0.0,
		lateral_edge_width,
		distancia_borde
	);

	// Solo afecta al Dash lateral.
	float mascara_lateral = mix(
		1.0,
		mascara_borde,
		dash_lateral
	);

	lateral_lines *= mascara_lateral;

	float line_intensity = mix(
		radial_lines,
		lateral_lines,
		dash_lateral
	);

	// PATRÓN RADIAL DE TÚNEL ORIGINAL.
	float tunnel_rotation = floor(
		fract(TIME) * animation_speed
	);

	vec2 tunnel_uv = polar_coordinates(
		rotate_uv(UV, center, tunnel_rotation),
		center,
		tunnel_zoom,
		line_count
	);

	float tunnel_noise = texture(noise, tunnel_uv).r;

	float tunnel_mask_value = length(UV - center);

	float tunnel_mask = inv_lerp(
		mask_size,
		mask_edge,
		tunnel_mask_value
	);

	tunnel_mask = clamp(tunnel_mask, 0.0, 1.0);

	float tunnel_result = 1.0 - (
		tunnel_mask * tunnel_line_density
	);

	float tunnel_lines = smoothstep(
		tunnel_result,
		tunnel_result + max(tunnel_line_falloff, 0.001),
		tunnel_noise
	);

	// EN DASH LATERAL, LAS LÍNEAS DEL TÚNEL
	// TAMBIÉN SE LIMITAN AL BORDE.
	tunnel_lines *= mascara_lateral;

	// COMBINAR LAS LÍNEAS.
	float combined_lines = max(
		line_intensity,
		tunnel_lines * tunnel_line_color.a
	);

	combined_lines *= effect_power;

	// DIRECCIÓN DE DISTORSIÓN ORIGINAL.
	vec2 radial_direction = normalize(
		UV - center + vec2(0.0001)
	);

	vec2 lateral_direction = vec2(1.0, 0.0);

	vec2 distortion_direction = mix(
		radial_direction,
		lateral_direction,
		dash_lateral
	);

	vec2 distorted_uv = clamp(
		UV + distortion_direction * combined_lines * distortion_power,
		vec2(0.001),
		vec2(0.999)
	);

	vec4 base_color = texture(screen_texture, distorted_uv);

	// BLUR ORIGINAL.
	vec4 blur_color = vec4(0.0);

	const int BLUR_SAMPLES = 8;

	for (int i = 0; i < BLUR_SAMPLES; i++) {
		float angle = float(i) / float(BLUR_SAMPLES) * PI * 2.0;

		vec2 offset = vec2(
			cos(angle),
			sin(angle)
		) * blur_strength * combined_lines;

		blur_color += texture(
			screen_texture,
			clamp(
				distorted_uv + offset,
				vec2(0.001),
				vec2(0.999)
			)
		);
	}

	blur_color /= float(BLUR_SAMPLES);

	vec4 final_color = mix(
		base_color,
		blur_color,
		combined_lines * 0.5
	);

	// COLOR DE LAS LÍNEAS DEL TÚNEL.
	vec3 tunnel_color = mix(
		final_color.rgb,
		tunnel_line_color.rgb,
		tunnel_lines * effect_power * tunnel_line_color.a
	);

	COLOR = vec4(tunnel_color, final_color.a);
}

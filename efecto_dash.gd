
extends CanvasLayer

@export var speed_effect_color_rect: ColorRect


func _ready() -> void:
	speed_effect_color_rect.material.set_shader_parameter("effect_power", 0.0)
	speed_effect_color_rect.material.set_shader_parameter("dash_lateral", 0.0)
	speed_effect_color_rect.material.set_shader_parameter("dash_side", 0.0)
	speed_effect_color_rect.material.set_shader_parameter("tunnel_offset", Vector2.ZERO)


func establecer_direccion_dash(
	lateral: float,
	desplazamiento: Vector2,
	lado: float
) -> void:
	speed_effect_color_rect.material.set_shader_parameter(
		"dash_lateral",
		clampf(lateral, 0.0, 1.0)
	)

	speed_effect_color_rect.material.set_shader_parameter(
		"dash_side",
		clampf(lado, -1.0, 1.0)
	)

	speed_effect_color_rect.material.set_shader_parameter(
		"tunnel_offset",
		desplazamiento
	)


func activar_efecto(intensidad: float = 1.0) -> void:
	speed_effect_color_rect.material.set_shader_parameter(
		"effect_power",
		intensidad
	)


func desactivar_efecto() -> void:
	speed_effect_color_rect.material.set_shader_parameter("effect_power", 0.0)
	speed_effect_color_rect.material.set_shader_parameter("dash_lateral", 0.0)
	speed_effect_color_rect.material.set_shader_parameter("dash_side", 0.0)
	speed_effect_color_rect.material.set_shader_parameter("tunnel_offset", Vector2.ZERO)

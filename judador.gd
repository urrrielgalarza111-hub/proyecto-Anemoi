
extends CharacterBody3D

@export var velocidad: float = 6.0
@export var velocidad_correr: float = 11.0
@export var desaceleracion_suelo: float = 25.0
@export var desaceleracion_aire: float = 7.0
@export var control_aire: float = 9.0
@export var fuerza_salto: float = 7.0
@export var multiplicador_caida: float = 1.8
@export var sensivilidad_mause: float = 0.0015

@export_group("Salto Vertical")
@export var multiplicador_gravedad_subida: float = 1.15

@export_group("Salto según duración")
@export var tiempo_maximo_salto_mantenido: float = 0.18
@export var aceleracion_horizontal_salto: float = 3.0
@export var multiplicador_gravedad_salto_corto: float = 2.0

@export_group("Aceleración Progresiva")
@export var tiempo_aceleracion_movimiento: float = 0.20
@export var aceleracion_cambio_direccion_suelo: float = 35.0
@export var aceleracion_cambio_direccion_aire: float = 8.0

@export_group("Dash")
@export var velocidad_dash: float = 20.0
@export var velocidad_dash_aereo: float = 13.0
@export var duracion_dash: float = 0.30
@export var desaceleracion_post_dash: float = 1.2
@export var desaceleracion_post_dash_suelo: float = 20.0
@export var cooldown_dash: float = 0.25
@export var cooldown_dash_tierra: float = 1.5

@export_group("Parkour Pared")
@export var tiempo_adherencia_pared: float = 0.5
@export var velocidad_deslizamiento_lento: float = 2.5
@export var velocidad_deslizamiento_medio: float = 5.0
@export var velocidad_deslizamiento_pared: float = 8.0
@export var tiempo_gracia_pared: float = 0.25
@export var fuerza_salto_pared: float = 9.0

@export var empuje_lateral_pared: float = 3.5
@export var empuje_direccional_salto_pared: float = 2.5
@export var max_saltos_pared: int = 3
@export var umbral_suelo_plano: float = 0.9

@export_group("Respuesta del Salto de Pared")
@export var tiempo_buffer_salto_pared: float = 0.18
@export var espera_reenganche_pared: float = 0.06

@export_group("Atracción en el Salto de Pared")
@export var fuerza_atraccion_pared: float = 3.0
@export_range(0.1, 0.95, 0.05) var porcentaje_inicio_atraccion_pared: float = 0.65

@export_group("Suavizado de Atracción")
@export_range(0.0, 1.0, 0.05) var porcentaje_fuerza_atraccion_al_tocar_pared: float = 0.50
@export var distancia_contacto_estimada_pared: float = 0.40
@export var rango_reduccion_atraccion_pared: float = 1.0

@export_group("Adhesión y Momentum")
@export_range(0.0, 1.0, 0.05) var umbral_direccion_enganche: float = 0.15

@export_group("FOV Dinámico")
@export var fov_extra_correr: float = 8.0
@export var fov_extra_dash: float = 20.0
@export var velocidad_cambio_fov: float = 10.0

@onready var camara_3d: Camera3D = $cabeza/Camera3D
@onready var efecto_dash: Node = get_node_or_null("../efecto dash")

var pitch: float = 0.0
var gravedad: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var fov_base: float = 75.0

var tiempo_presion_movimiento: float = 0.0
var direccion_aceleracion_anterior: Vector3 = Vector3.ZERO

var salto_vertical_activo: bool = false
var tiempo_salto_mantenido_restante: float = 0.0
var direccion_impulso_salto: Vector3 = Vector3.ZERO

var esta_dasheando: bool = false
var vino_de_dash: bool = false
var tiempo_dash_restante: float = 0.0
var tiempo_cooldown_dash: float = 0.0
var tiempo_cooldown_dash_tierra: float = 0.0
var puede_dash_aire: bool = true
var direccion_dash: Vector3 = Vector3.ZERO

var dash_es_aereo: bool = false

var en_pared: bool = false
var pared_agotada: bool = false
var tiempo_en_pared: float = 0.0
var tiempo_gracia_pared_restante: float = 0.0
var saltos_pared_restantes: int = 3
var normal_pared_actual: Vector3 = Vector3.ZERO

var habilitado_enganche_pared: bool = false
var buffer_salto_pared_restante: float = 0.0

var atraccion_pared_pendiente: bool = false
var atraccion_pared_activa: bool = false

var altura_inicio_salto_pared: float = 0.0
var altura_activacion_atraccion: float = 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	saltos_pared_restantes = max_saltos_pared
	fov_base = camara_3d.fov


func _actualizar_fov(delta: float) -> void:
	var objetivo_fov := fov_base

	if esta_dasheando:
		objetivo_fov += fov_extra_dash
	elif Input.is_action_pressed("Correr") and is_on_floor():
		objetivo_fov += fov_extra_correr

	var suavizado := 1.0 - exp(-velocidad_cambio_fov * delta)

	camara_3d.fov = lerpf(
		camara_3d.fov,
		objetivo_fov,
		suavizado
	)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * sensivilidad_mause)
		pitch = clamp(
			pitch - event.relative.y * sensivilidad_mause,
			deg_to_rad(-89),
			deg_to_rad(89)
		)
		camara_3d.rotation.x = pitch

	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _es_pared_vertical() -> bool:
	if not is_on_wall() or is_on_floor():
		return false

	return abs(get_wall_normal().y) < 0.2


func _soltar_pared(activar_gracia: bool = true) -> void:
	en_pared = false
	tiempo_en_pared = 0.0

	if activar_gracia:
		pared_agotada = true
		tiempo_gracia_pared_restante = tiempo_gracia_pared


func _obtener_direccion_salto_pared() -> Vector3:
	var normal := normal_pared_actual
	normal.y = 0.0
	normal = normal.normalized()

	if normal == Vector3.ZERO:
		return Vector3.ZERO

	var impulso_salida := normal * empuje_lateral_pared
	var direccion_pulsada := Vector3.ZERO

	if Input.is_action_pressed("Mover_adelante"):
		direccion_pulsada -= transform.basis.z

	if Input.is_action_pressed("Mover_atras"):
		direccion_pulsada += transform.basis.z

	if Input.is_action_pressed("Mover_derecha"):
		direccion_pulsada += transform.basis.x

	if Input.is_action_pressed("Mover_izquierda"):
		direccion_pulsada -= transform.basis.x

	direccion_pulsada.y = 0.0
	direccion_pulsada -= normal * direccion_pulsada.dot(normal)
	direccion_pulsada.y = 0.0

	var impulso_direccional := Vector3.ZERO

	if direccion_pulsada.length_squared() > 0.001:
		impulso_direccional = (
			-direccion_pulsada.normalized()
			* empuje_direccional_salto_pared
		)

	return impulso_salida + impulso_direccional


func _obtener_multiplicador_atraccion_pared(direccion_atraccion: Vector3) -> float:
	var direccion_rayo := direccion_atraccion
	direccion_rayo.y = 0.0
	direccion_rayo = direccion_rayo.normalized()

	if direccion_rayo.length_squared() < 0.001:
		return 1.0

	var origen_rayo := global_position + Vector3.UP * 1.0

	var distancia_contacto := maxf(distancia_contacto_estimada_pared, 0.0)
	var rango_reduccion := maxf(rango_reduccion_atraccion_pared, 0.01)
	var longitud_rayo := distancia_contacto + rango_reduccion
	var destino_rayo := origen_rayo + direccion_rayo * longitud_rayo

	var parametros := PhysicsRayQueryParameters3D.create(
		origen_rayo,
		destino_rayo
	)
	parametros.exclude = [get_rid()]

	var resultado := get_world_3d().direct_space_state.intersect_ray(parametros)

	if resultado.is_empty():
		return 1.0

	var distancia_pared := origen_rayo.distance_to(resultado.position)
	var progreso := clampf(
		(distancia_pared - distancia_contacto) / rango_reduccion,
		0.0,
		1.0
	)

	return lerpf(
		porcentaje_fuerza_atraccion_al_tocar_pared,
		1.0,
		progreso
	)


func _physics_process(delta: float) -> void:
	# BUFFER DE SALTO.
	if Input.is_action_just_pressed("Saltar"):
		buffer_salto_pared_restante = tiempo_buffer_salto_pared
	elif buffer_salto_pared_restante > 0.0:
		buffer_salto_pared_restante = maxf(
			buffer_salto_pared_restante - delta,
			0.0
		)

	# RESTABLECER ESTADO AL TOCAR EL SUELO.
	if is_on_floor():
		puede_dash_aire = true
		pared_agotada = false
		tiempo_gracia_pared_restante = 0.0
		habilitado_enganche_pared = false
		buffer_salto_pared_restante = 0.0

		atraccion_pared_pendiente = false
		atraccion_pared_activa = false

		salto_vertical_activo = false
		tiempo_salto_mantenido_restante = 0.0

		_soltar_pared(false)

		if get_floor_normal().y >= umbral_suelo_plano:
			saltos_pared_restantes = max_saltos_pared

	if not is_on_wall():
		_soltar_pared(false)

	if tiempo_cooldown_dash > 0.0:
		tiempo_cooldown_dash -= delta

	if tiempo_cooldown_dash_tierra > 0.0:
		tiempo_cooldown_dash_tierra -= delta

	if tiempo_gracia_pared_restante > 0.0:
		tiempo_gracia_pared_restante = maxf(
			tiempo_gracia_pared_restante - delta,
			0.0
		)
	elif pared_agotada and not is_on_wall():
		pared_agotada = false

	# DIRECCIÓN DE MOVIMIENTO.
	var direccion := Vector3.ZERO

	if Input.is_action_pressed("Mover_adelante"):
		direccion -= transform.basis.z

	if Input.is_action_pressed("Mover_atras"):
		direccion += transform.basis.z

	if Input.is_action_pressed("Mover_derecha"):
		direccion += transform.basis.x

	if Input.is_action_pressed("Mover_izquierda"):
		direccion -= transform.basis.x

	direccion = direccion.normalized()

	# SALTO NORMAL CON DURACIÓN VARIABLE.
	if Input.is_action_just_pressed("Saltar") and is_on_floor():
		velocity.y = fuerza_salto
		salto_vertical_activo = true
		tiempo_salto_mantenido_restante = tiempo_maximo_salto_mantenido

		if direccion.length_squared() > 0.001:
			direccion_impulso_salto = direccion
		else:
			direccion_impulso_salto = -transform.basis.z

		direccion_impulso_salto.y = 0.0
		direccion_impulso_salto = direccion_impulso_salto.normalized()

		habilitado_enganche_pared = true
		en_pared = false
		tiempo_en_pared = 0.0
		pared_agotada = false
		tiempo_gracia_pared_restante = espera_reenganche_pared

		atraccion_pared_pendiente = false
		atraccion_pared_activa = false

	# DASH.
	if Input.is_action_just_pressed("Dash") and not esta_dasheando and tiempo_cooldown_dash <= 0.0:
		var puede_usar := (
			(is_on_floor() and tiempo_cooldown_dash_tierra <= 0.0)
			or
			(not is_on_floor() and puede_dash_aire)
		)

		if puede_usar:
			dash_es_aereo = not is_on_floor()

			if is_on_floor():
				tiempo_cooldown_dash_tierra = cooldown_dash_tierra
			else:
				puede_dash_aire = false
				habilitado_enganche_pared = true

			pared_agotada = false
			tiempo_gracia_pared_restante = 0.0
			_soltar_pared(false)

			var dir_impulso := direccion if direccion != Vector3.ZERO else -transform.basis.z
			dir_impulso.y = 0.0
			dir_impulso = dir_impulso.normalized()

			esta_dasheando = true

			# CALCULAR DIRECCIÓN LOCAL DEL DASH.
			var direccion_local_dash := global_transform.basis.inverse() * dir_impulso
			direccion_local_dash.y = 0.0
			direccion_local_dash = direccion_local_dash.normalized()

			# CONFIGURAR EL EFECTO VISUAL.
			var dash_lateral := 0.0
			var dash_side := 0.0
			var desplazamiento_tunel := Vector2.ZERO

			# DASH LATERAL PURO.
			if absf(direccion_local_dash.z) < 0.1:
				dash_lateral = 1.0
				dash_side = -signf(direccion_local_dash.x)

			# SI ES DIAGONAL, CONSERVAR EL DESPLAZAMIENTO DEL TÚNEL.
			elif absf(direccion_local_dash.x) > 0.1:
				desplazamiento_tunel.x = signf(direccion_local_dash.x) * 0.17

			if is_instance_valid(efecto_dash):
				efecto_dash.call(
					"establecer_direccion_dash",
					dash_lateral,
					desplazamiento_tunel,
					dash_side
				)

				efecto_dash.call("activar_efecto", 1.0)

			vino_de_dash = true
			tiempo_dash_restante = duracion_dash
			tiempo_cooldown_dash = cooldown_dash
			direccion_dash = dir_impulso

			var velocidad_dash_actual := (
				velocidad_dash_aereo if dash_es_aereo else velocidad_dash
			)

			velocity.x = direccion_dash.x * velocidad_dash_actual
			velocity.z = direccion_dash.z * velocidad_dash_actual

	# MOVIMIENTO DURANTE EL DASH.
	if esta_dasheando:
		tiempo_dash_restante -= delta

		var velocidad_dash_actual := (
			velocidad_dash_aereo if dash_es_aereo else velocidad_dash
		)

		velocity.x = direccion_dash.x * velocidad_dash_actual
		velocity.z = direccion_dash.z * velocidad_dash_actual

		if not is_on_floor():
			velocity.y -= gravedad * 0.25 * delta

		if tiempo_dash_restante <= 0.0:
			esta_dasheando = false

			# DESACTIVAR EFECTO VISUAL DEL DASH.
			if is_instance_valid(efecto_dash):
				efecto_dash.call("desactivar_efecto")

			var factor_salida := 0.85 if not is_on_floor() else 0.45
			velocity.x *= factor_salida
			velocity.z *= factor_salida

	else:
		# DETECCIÓN DE PARED Y ADHESIÓN VOLUNTARIA.
		if (
			_es_pared_vertical()
			and habilitado_enganche_pared
			and saltos_pared_restantes > 0
			and not pared_agotada
			and tiempo_gracia_pared_restante <= 0.0
		):
			var normal_detectada := get_wall_normal()
			var normal_horizontal := Vector3(
				normal_detectada.x,
				0.0,
				normal_detectada.z
			).normalized()

			normal_pared_actual = normal_detectada

			var direccion_hacia_pared := direccion.dot(-normal_horizontal)

			if direccion_hacia_pared > umbral_direccion_enganche:
				if not en_pared:
					en_pared = true
					tiempo_en_pared = 0.0
					vino_de_dash = false
					salto_vertical_activo = false
					tiempo_salto_mantenido_restante = 0.0
			else:
				en_pared = false
				tiempo_en_pared = 0.0

		elif not _es_pared_vertical():
			en_pared = false
			tiempo_en_pared = 0.0

		# SALTO Y DESLIZAMIENTO DE PARED.
		if en_pared:
			var duracion_total := maxf(tiempo_adherencia_pared, 0.01)
			var duracion_fase := duracion_total / 3.0

			if (
				buffer_salto_pared_restante > 0.0
				and saltos_pared_restantes > 0
				and tiempo_en_pared <= duracion_total
			):
				saltos_pared_restantes -= 1
				buffer_salto_pared_restante = 0.0

				pared_agotada = false
				en_pared = false
				tiempo_en_pared = 0.0

				tiempo_gracia_pared_restante = espera_reenganche_pared
				habilitado_enganche_pared = true

				velocity.y = fuerza_salto_pared
				salto_vertical_activo = false
				tiempo_salto_mantenido_restante = 0.0

				atraccion_pared_pendiente = true
				atraccion_pared_activa = false

				altura_inicio_salto_pared = global_position.y

				var altura_maxima := (
					fuerza_salto_pared * fuerza_salto_pared
				) / (2.0 * maxf(gravedad, 0.01))

				altura_activacion_atraccion = (
					altura_maxima * porcentaje_inicio_atraccion_pared
				)

				var impulso_pared := _obtener_direccion_salto_pared()

				velocity.x += impulso_pared.x
				velocity.z += impulso_pared.z

			else:
				tiempo_en_pared += delta

				if tiempo_en_pared <= duracion_fase:
					velocity.y = -velocidad_deslizamiento_lento
				elif tiempo_en_pared <= duracion_fase * 2.0:
					velocity.y = -velocidad_deslizamiento_medio
				elif tiempo_en_pared <= duracion_total:
					velocity.y = -velocidad_deslizamiento_pared
				else:
					_soltar_pared(true)

					velocity.y = -velocidad_deslizamiento_pared
					velocity.x += normal_pared_actual.x * 2.5
					velocity.z += normal_pared_actual.z * 2.5

		else:
			# MOVIMIENTO NORMAL.
			var corriendo := Input.is_action_pressed("Correr") and is_on_floor()
			var velocidad_actual := velocidad_correr if corriendo else velocidad

			var velocidad_horizontal := Vector3(
				velocity.x,
				0.0,
				velocity.z
			).length()

			if velocidad_horizontal <= velocidad_actual:
				vino_de_dash = false

			var freno_post_dash := (
				desaceleracion_post_dash_suelo
				if is_on_floor()
				else desaceleracion_post_dash
			)

			var freno_actual := (
				freno_post_dash
				if vino_de_dash
				else (
					desaceleracion_suelo
					if is_on_floor()
					else desaceleracion_aire
				)
			)

			if is_on_floor():
				if direccion != Vector3.ZERO:
					if (
						direccion_aceleracion_anterior.length_squared() > 0.001
						and direccion.dot(direccion_aceleracion_anterior) < 0.95
					):
						tiempo_presion_movimiento = 0.0

					tiempo_presion_movimiento += delta
					direccion_aceleracion_anterior = direccion
				else:
					tiempo_presion_movimiento = 0.0
					direccion_aceleracion_anterior = Vector3.ZERO

				var duracion_aceleracion := maxf(
					tiempo_aceleracion_movimiento,
					0.01
				)

				var progreso_aceleracion := clampf(
					tiempo_presion_movimiento / duracion_aceleracion,
					0.0,
					1.0
				)

				var velocidad_progresiva := velocidad_actual * progreso_aceleracion
				var velocidad_objetivo := direccion * velocidad_progresiva

				var velocidad_horizontal_actual := Vector3(
					velocity.x,
					0.0,
					velocity.z
				)

				if direccion != Vector3.ZERO:
					var aceleracion_actual := aceleracion_cambio_direccion_suelo

					if vino_de_dash and velocidad_horizontal > velocidad_actual:
						aceleracion_actual = control_aire

					velocidad_horizontal_actual = velocidad_horizontal_actual.move_toward(
						velocidad_objetivo,
						aceleracion_actual * delta
					)
				else:
					velocidad_horizontal_actual = velocidad_horizontal_actual.move_toward(
						Vector3.ZERO,
						freno_actual * delta
					)

				velocity.x = velocidad_horizontal_actual.x
				velocity.z = velocidad_horizontal_actual.z

			else:
				var velocidad_horizontal_actual := Vector3(
					velocity.x,
					0.0,
					velocity.z
				)

				if direccion != Vector3.ZERO:
					var velocidad_objetivo := direccion * velocidad_actual

					velocidad_horizontal_actual = velocidad_horizontal_actual.move_toward(
						velocidad_objetivo,
						aceleracion_cambio_direccion_aire * delta
					)
				else:
					velocidad_horizontal_actual = velocidad_horizontal_actual.move_toward(
						Vector3.ZERO,
						freno_actual * delta
					)

				velocity.x = velocidad_horizontal_actual.x
				velocity.z = velocidad_horizontal_actual.z

			# SALTO CON DISTANCIA VARIABLE MÁS CONTROLADA.
			if not is_on_floor():
				var gravedad_actual := gravedad

				if velocity.y > 0.0:
					if salto_vertical_activo:
						if (
							Input.is_action_pressed("Saltar")
							and tiempo_salto_mantenido_restante > 0.0
						):
							tiempo_salto_mantenido_restante = maxf(
								tiempo_salto_mantenido_restante - delta,
								0.0
							)

							gravedad_actual *= multiplicador_gravedad_subida

							if direccion.length_squared() > 0.001:
								velocity.x += (
									direccion.x
									* aceleracion_horizontal_salto
									* delta
								)

								velocity.z += (
									direccion.z
									* aceleracion_horizontal_salto
									* delta
								)
						else:
							tiempo_salto_mantenido_restante = 0.0
							gravedad_actual *= multiplicador_gravedad_salto_corto
				else:
					salto_vertical_activo = false
					tiempo_salto_mantenido_restante = 0.0
					gravedad_actual *= multiplicador_caida

				velocity.y -= gravedad_actual * delta

	# ACTIVAR LA SEGUNDA FASE AL ALCANZAR EL PORCENTAJE DE ALTURA.
	if atraccion_pared_pendiente:
		var altura_actual := global_position.y - altura_inicio_salto_pared

		if altura_actual >= altura_activacion_atraccion:
			atraccion_pared_pendiente = false
			atraccion_pared_activa = true

	# ATRACCIÓN REDUCIDA Y CONTROLADA.
	if atraccion_pared_activa:
		if velocity.y > 0.0:
			var direccion_atraccion := direccion
			direccion_atraccion.y = 0.0

			if direccion_atraccion.length_squared() > 0.001:
				direccion_atraccion = direccion_atraccion.normalized()

				var multiplicador := _obtener_multiplicador_atraccion_pared(
					direccion_atraccion
				)

				var fuerza_actual := fuerza_atraccion_pared * multiplicador

				velocity.x += direccion_atraccion.x * fuerza_actual * delta
				velocity.z += direccion_atraccion.z * fuerza_actual * delta
		else:
			atraccion_pared_activa = false

	move_and_slide()

	_actualizar_fov(delta)

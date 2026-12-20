# SPDX-FileCopyrightText: © 2026 1hue
# SPDX-License-Identifier: MIT

@tool
class_name CameraRig
extends Node3D

@export var targets: Array[Node3D]
@export var bounds: VisualInstance3D

@export_range(0.1, 30.0, 0.1, "or_greater") var smoothing := 12.0

@export_group("Auto Rotation")
@export var auto_rotate := true:
	set = set_auto_rotate
@export_range(-180.0, 180.0, 0.1, "radians_as_degrees", "suffix:°/s") var rotation_speed := deg_to_rad(20.0)
@export var auto_return := true
@export_range(0.0, 5.0, 0.01, "or_greater") var return_speed := 0.7

@export_group("Orbit")
@export var can_orbit := true
@export_range(0.01, 2.0, 0.01, "or_greater", "radians_as_degrees", "suffix:°/px") var sensitivity := deg_to_rad(0.25)
@export_range(-90.0, 90.0, 0.1, "radians_as_degrees") var min_elevation := 0.0
@export_range(-90.0, 90.0, 0.1, "radians_as_degrees") var max_elevation := deg_to_rad(89.0)

@export_group("Pan")
@export var can_pan := true
@export var pan_button: MouseButton = MOUSE_BUTTON_MIDDLE

@export_group("Move")
@export var can_move := true
@export_range(0.0, 5.0, 0.01, "or_greater") var move_speed := 1.0

@export_group("Zoom")
@export_range(0.1, 500.0, 0.01, "or_greater", "suffix:m") var camera_distance: float:
	get: return camera.position.z if camera else 0.0
	set(distance):
		if camera:
			camera.position.z = distance
@export var can_zoom := true
@export_range(0.5, 0.99, 0.01) var zoom_step := 0.9
@export_range(0.0, 1.0, 0.01, "suffix:×") var min_zoom := 0.0
@export_range(1.0, 20.0, 0.1, "or_greater", "suffix:×") var max_zoom := 10.0

@onready var arm: Node3D = $Arm
@onready var camera: Camera3D = %Camera3D
@onready var default_distance := camera_distance
@onready var default_elevation: float = -arm.rotation.x
@onready var elevation := default_elevation
@onready var wish_elevation := default_elevation
@onready var wish_position := global_position

var is_orbiting := false
var is_panning := false
var grab_point := Vector3.ZERO
var yaw := 0.0
var wish_yaw := 0.0
var zoom := 1.0
var wish_zoom := 1.0
var target_index := 0

var target: Node3D:
	get: return targets[target_index] if targets else null


func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(false)
		set_process_unhandled_input(false)
		return

	if target:
		wish_position = target.global_position


func _process(delta: float) -> void:
	var weight := 1.0 - exp(-smoothing * delta)

	if not is_orbiting and auto_rotate:
		wish_yaw += rotation_speed * delta

		if auto_return:
			wish_elevation = lerpf(wish_elevation, default_elevation, 1.0 - exp(-return_speed * delta))

	var move_input := Vector2.ZERO

	if Input.is_physical_key_pressed(KEY_W):
		move_input += Vector2.UP
	if Input.is_physical_key_pressed(KEY_S):
		move_input += Vector2.DOWN
	if Input.is_physical_key_pressed(KEY_A):
		move_input += Vector2.LEFT
	if Input.is_physical_key_pressed(KEY_D):
		move_input += Vector2.RIGHT

	move_input = move_input.limit_length()

	if can_move and move_input:
		var direction := Vector3(move_input.x, 0.0, move_input.y).rotated(Vector3.UP, yaw)
		wish_position += direction * move_speed * default_distance * zoom * delta

	if bounds:
		var limits := bounds.global_transform * bounds.get_aabb()
		wish_position = wish_position.clamp(limits.position, limits.end)

	global_position = global_position.lerp(wish_position, weight)
	yaw = lerpf(yaw, wish_yaw, weight)
	elevation = lerpf(elevation, wish_elevation, weight)
	zoom = lerpf(zoom, wish_zoom, weight)

	rotation = Vector3(default_elevation - elevation, yaw, 0.0)
	camera_distance = default_distance * zoom


func reset_zoom() -> void:
	wish_zoom = 1.0


func set_auto_rotate(enabled: bool) -> void:
	auto_rotate = enabled


func cycle_target(step: int) -> void:
	if not targets:
		return

	target_index = wrapi(target_index + step, 0, targets.size())
	wish_position = target.global_position


func ground_point(screen_position: Vector2) -> Variant:
	var ground := Plane(Vector3.UP, wish_position.y)
	var lag := wish_position - global_position
	var ray_origin := camera.project_ray_origin(screen_position) + lag
	var ray_normal := camera.project_ray_normal(screen_position)

	return ground.intersects_ray(ray_origin, ray_normal)


func start_pan(screen_position: Vector2) -> void:
	var point: Variant = ground_point(screen_position)
	is_panning = point != null

	if is_panning:
		grab_point = point


func pan(screen_position: Vector2) -> void:
	var point: Variant = ground_point(screen_position)

	if not point:
		return

	var offset: Vector3 = grab_point - point
	wish_position += offset.limit_length(default_distance * zoom)


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion

	if button:
		var is_zoom_scroll := can_zoom and button.pressed and not button.shift_pressed

		match button.button_index:
			MOUSE_BUTTON_LEFT when not button.pressed:
				is_orbiting = false
				is_panning = false
			MOUSE_BUTTON_LEFT when can_pan and button.shift_pressed:
				start_pan(button.position)
			MOUSE_BUTTON_LEFT when can_orbit:
				is_orbiting = true
			pan_button when not button.pressed:
				is_panning = false
			pan_button when can_pan:
				start_pan(button.position)
			MOUSE_BUTTON_WHEEL_UP when is_zoom_scroll:
				wish_zoom = maxf(wish_zoom * zoom_step, min_zoom)
			MOUSE_BUTTON_WHEEL_DOWN when is_zoom_scroll:
				wish_zoom = minf(wish_zoom / zoom_step, max_zoom)

	elif motion and is_panning:
		pan(motion.position)

	elif motion and is_orbiting:
		wish_yaw -= motion.relative.x * sensitivity
		wish_elevation = clampf(wish_elevation + motion.relative.y * sensitivity, min_elevation, max_elevation)

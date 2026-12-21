# SPDX-FileCopyrightText: © 2026 1hue
# SPDX-License-Identifier: MIT

extends Node3D

const CameraRig = preload("res://addons/blanket/examples/camera_rig.gd")
const DemoUI = preload("res://addons/blanket/examples/ui.gd")

@onready var blanket: Blanket = get_node_or_null("Blanket")
@onready var camera_rig: CameraRig = $CameraRig
@onready var ui: DemoUI = $UI


func _ready() -> void:
	ui.is_playing = camera_rig.auto_rotate

	if blanket:
		ui.depth = blanket.depth


func _unhandled_key_input(event: InputEvent) -> void:
	if event is not InputEventKey or not event.pressed or event.echo:
		return

	match event.keycode:
		KEY_EQUAL, KEY_KP_ADD, KEY_PAGEUP, KEY_UP:
			change_depth(1)
		KEY_MINUS, KEY_KP_SUBTRACT, KEY_PAGEDOWN, KEY_DOWN:
			change_depth(-1)
		KEY_BACKSPACE, KEY_HOME, KEY_KP_0:
			change_depth(0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.shift_pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			change_depth(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			change_depth(-1)


func change_depth(delta: int) -> void:
	if not blanket:
		return

	blanket.change_depth(delta)
	ui.depth = blanket.depth


func set_depth(depth: float) -> void:
	if blanket:
		blanket.depth = depth


func show_wireframe(enabled: bool) -> void:
	get_viewport().debug_draw = Viewport.DEBUG_DRAW_WIREFRAME if enabled else Viewport.DEBUG_DRAW_DISABLED

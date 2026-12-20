# SPDX-FileCopyrightText: © 2026 1hue
# SPDX-License-Identifier: MIT

class_name DemoUI
extends CanvasLayer

signal previous_pressed
signal next_pressed
signal play_toggled(toggled_on: bool)
signal wireframe_toggled(toggled_on: bool)
signal depth_changed(depth: float)

@onready var render_info: Label = %RenderInfo
@onready var render_info_template: String = %RenderInfo.text

@export var play_icon: Texture2D
@export var pause_icon: Texture2D

@onready var button_prev: Button = %ButtonPrev
@onready var button_next: Button = %ButtonNext
@onready var button_play: Button = %ButtonPlay
@onready var button_wireframe: Button = %ButtonWireframe
@onready var depth_slider: VSlider = %DepthSlider

var is_playing: bool:
	get: return button_play.button_pressed
	set(value):
		button_play.set_pressed_no_signal(value)
		show_playing(value)

var depth: float:
	get: return depth_slider.value
	set(value): depth_slider.set_value_no_signal(value)


func _ready() -> void:
	button_prev.pressed.connect(previous_pressed.emit)
	button_next.pressed.connect(next_pressed.emit)
	button_play.toggled.connect(play_toggled.emit)
	button_play.toggled.connect(show_playing)
	button_wireframe.toggled.connect(wireframe_toggled.emit)
	depth_slider.value_changed.connect(depth_changed.emit)


func _process(_delta: float) -> void:
	var viewport := get_viewport()
	var info_type := Viewport.RENDER_INFO_TYPE_VISIBLE
	var objects := viewport.get_render_info(info_type, Viewport.RENDER_INFO_OBJECTS_IN_FRAME)
	var primitives := viewport.get_render_info(info_type, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	var draw_calls := viewport.get_render_info(info_type, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)

	render_info.text = render_info_template % [objects, primitives, draw_calls]


func show_playing(is_now_playing: bool) -> void:
	var action := "Pause" if is_now_playing else "Play"

	button_play.icon = pause_icon if is_now_playing else play_icon
	button_play.tooltip_text = action
	button_play.accessibility_name = action

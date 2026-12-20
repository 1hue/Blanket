# SPDX-FileCopyrightText: © 2026 1hue
# SPDX-License-Identifier: MIT

## Blanket every mesh in the scene
##
## Identifies [MeshInstance3D]s and adds [BlanketInstance].[br]
## To skip a mesh, add to [member exclude_group] (or any intermediate parent).
@icon("res://addons/blanket/assets/blanket.svg")
extends Node
class_name Blanket

enum TargetMode {
	SIBLINGS, ## All sibling nodes of Blanket, at any level down.
	CURRENT_SCENE,
	TREE_ROOT
}

#region Exports
@export var enabled := true:
	set(value):
		enabled = value

		if enabled:
			add_instances()

@export_range(0, 3, 0.01, "or_greater", "suffix:m") var depth := BlanketParams.DEFAULT_DEPTH:
	set(value):
		depth = value
		push_settings()

## How far a face may tilt from up and still get covered. 90 includes vertical walls.
@export_range(0.0, 90.0, 1.0, "degrees") var max_slope_degrees := BlanketParams.DEFAULT_MAX_SLOPE_DEGREES:
	set(value):
		max_slope_degrees = value
		push_settings()

## When is an edge betwen two faces considered flat.
@export_range(0.0, 90.0, 1.0, "degrees") var min_crease_degrees := BlanketParams.DEFAULT_MIN_CREASE_DEGREES:
	set(value):
		min_crease_degrees = value
		push_settings()

@export var material: Material = BlanketInstance.DEFAULT_MATERIAL

@export_group("Meshes")

## Where to look for meshes to be blanketed. [member exclude_group] applies always.
@export var target_mode := TargetMode.CURRENT_SCENE:
	set(value):
		target_mode = value
		add_instances()

@export var exclude_group: StringName = &"blanket_exclude"

@export_group("Debug", "debug")
@export var debug_enabled := false
@export_subgroup("Normals", "debug_normals")
@export var debug_normals_enabled := false
@export_range(0, 2, 0.01, "or_greater", "prefer_slider") var debug_normals_length := 0.2
@export var debug_normals_color := Color.ORANGE_RED

@export_subgroup("Indices", "debug_indices")
@export var debug_indices_enabled := false
@export_range(0.001, 0.1, 0.001, "or_greater") var debug_indices_size := 0.02
@export var debug_indices_color := Color("f2e86d")
#endregion

var root: Node:
	get:
		if target_mode == TargetMode.SIBLINGS:
			return get_parent()

		if Engine.is_editor_hint():
			return get_tree().edited_scene_root

		return get_tree().current_scene if target_mode == TargetMode.CURRENT_SCENE else get_tree().root


func _enter_tree() -> void:
	get_tree().node_added.connect(on_node_added)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(on_node_added)


func _ready() -> void:
	add_instances()


func on_node_added(node: Node) -> void:
	if enabled and node is MeshInstance3D:
		add_new_instance.call_deferred(node)


func add_new_instance(node: Node) -> void:
	if not enabled or not is_inside_tree():
		return

	if not is_instance_valid(node) or not root.is_ancestor_of(node):
		return

	if is_excluded(node) or not is_eligible(node):
		return

	add_instance(node)


func is_excluded(node: Node) -> bool:
	var ancestor := node

	while ancestor != root:
		if ancestor.is_in_group(exclude_group):
			return true

		ancestor = ancestor.get_parent()

	return false


## Idempotent - is_eligible skips anything already covered
func add_instances() -> void:
	if not enabled or not is_inside_tree():
		return

	for child in root.get_children():
		add_instances_under(child)

	push_settings()


func add_instances_under(node: Node) -> void:
	if node.is_in_group(exclude_group):
		return

	if node is MeshInstance3D and is_eligible(node):
		add_instance(node)

	for child in node.get_children():
		add_instances_under(child)


func is_eligible(mesh_instance: MeshInstance3D) -> bool:
	if not BlanketInstance.is_supported(mesh_instance.mesh):
		return false

	for child in mesh_instance.get_children():
		if child is BlanketInstance:
			return false

	return true


func add_instance(mesh_instance: MeshInstance3D) -> void:
	var instance := BlanketInstance.new()

	instance.name = "BlanketInstance"
	instance.material = material
	instance.depth = depth
	instance.max_slope_degrees = max_slope_degrees
	instance.min_crease_degrees = min_crease_degrees
	instance.debug_normals_enabled = debug_normals_enabled
	instance.debug_normals_length = debug_normals_length
	instance.debug_normals_color = debug_normals_color
	instance.debug_indices_enabled = debug_indices_enabled
	instance.debug_indices_size = debug_indices_size
	instance.debug_indices_color = debug_indices_color

	mesh_instance.add_child(instance)

	if debug_enabled:
		prints("Blanket cover:", self, mesh_instance.get_path())


func push_settings() -> void:
	if not enabled or not is_inside_tree():
		return

	for instance in get_tree().get_nodes_in_group(BlanketInstance.GROUP):
		if instance is not BlanketInstance or not root.is_ancestor_of(instance):
			continue

		instance.depth = depth
		instance.max_slope_degrees = max_slope_degrees
		instance.min_crease_degrees = min_crease_degrees


func change_depth(delta: int) -> void:
	depth = BlanketParams.DEFAULT_DEPTH if delta == 0 else depth + delta

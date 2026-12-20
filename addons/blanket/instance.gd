# SPDX-FileCopyrightText: © 2026 1hue
# SPDX-License-Identifier: MIT

## Blanket one mesh
##
## Add as child of [MeshInstance3D].[br]
## Adds an additional surface on that mesh and hands off the mesh buffers to compute shaders.[br]
## [Blanket] node adds these across a whole scene - place manually when a mesh needs its own depth or material.
@icon("res://addons/blanket/assets/blanket_instance.svg")
extends Node3D
class_name BlanketInstance

## Helps parent [Blanket] find us without a tree walk
const GROUP = &"blanket_instances"
const EPSILON = 0.0001
const MIN_REBAKE_DELAY = 0.03
const DEFAULT_MATERIAL: StandardMaterial3D = preload("res://addons/blanket/materials/snow_standard.tres")
## Used to hide when depth=0
const HIDDEN_MATERIAL: StandardMaterial3D = preload("res://addons/blanket/materials/hidden.tres")

#region Exports
@export var material: Material = DEFAULT_MATERIAL

@export_range(0, 3, 0.01, "or_greater") var depth := BlanketParams.DEFAULT_DEPTH:
	set(value):
		depth = value
		set_process(not is_equal_approx(depth, current_depth))

## Current [member depth] easing
@export_range(0.1, 20.0, 0.1, "or_greater") var smoothing := 6.0

## Steep surfaces shouldn't be blanketed. 90deg includes vertical walls.
@export_range(0.0, 90.0, 1.0, "degrees") var max_slope_degrees := BlanketParams.DEFAULT_MAX_SLOPE_DEGREES:
	set(value):
		if is_equal_approx(max_slope_degrees, value):
			return
		max_slope_degrees = value
		queue_rebake()

## When is an edge betwen two faces considered flat
@export_range(0.0, 90.0, 1.0, "degrees") var min_crease_degrees := BlanketParams.DEFAULT_MIN_CREASE_DEGREES:
	set(value):
		if is_equal_approx(min_crease_degrees, value):
			return
		min_crease_degrees = value
		queue_rebake()

## Rotating or scaling a mesh moves which faces point up so the selection (in compute) needs rebuilding
@export var rebake_on_transform := true:
	set(value):
		rebake_on_transform = value
		prev_basis = current_basis()

## Debounce. Dragging a rotation handle would otherwise rebake every frame.
@export_range(0.03, 1.0, 0.01, "or_greater") var rebake_delay := 0.2:
	set(value):
		rebake_delay = maxf(value, MIN_REBAKE_DELAY)

		if rebake_timer:
			rebake_timer.wait_time = rebake_delay

@export_group("Debug", "debug")
@export_subgroup("Normals", "debug_normals")
@export var debug_normals_enabled := false:
	set(value):
		debug_normals_enabled = value
		draw_normals.call_deferred()
@export_range(0, 2, 0.01, "or_greater", "prefer_slider") var debug_normals_length := 0.2:
	set(value):
		debug_normals_length = value
		draw_normals.call_deferred()
@export var debug_normals_color := Color.ORANGE_RED:
	set(value):
		debug_normals_color = value
		draw_normals.call_deferred()

@export_subgroup("Indices", "debug_indices")
@export var debug_indices_enabled := false:
	set(value):
		debug_indices_enabled = value
		draw_indices.call_deferred()
@export_range(0.001, 0.1, 0.001, "or_greater") var debug_indices_size := 0.02:
	set(value):
		debug_indices_size = value
		draw_indices.call_deferred()
@export var debug_indices_color := Color("f2e86d"):
	set(value):
		debug_indices_color = value
		draw_indices.call_deferred()

@onready var mesh_instance: MeshInstance3D = $".."
#endregion

var mesh: ArrayMesh:
	get: return mesh_instance.mesh as ArrayMesh if mesh_instance else null
var debug_normals_mesh: MeshInstance3D: set = set_debug_normals_mesh
var debug_indices_root: Node3D: set = set_debug_indices_root
var pipelines: Array[BlanketPipeline]
var current_depth := BlanketParams.DEFAULT_DEPTH
var prev_basis: Basis
var rebake_timer: Timer


## Triangles in an [ArrayMesh] only - primitives can't have the storage flag and other topologies have no faces
static func is_supported(source: Mesh) -> bool:
	if source is not ArrayMesh:
		return false

	if source.get_surface_count() == 0:
		return false

	for i in source.get_surface_count():
		if source.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			return false

	return true


func _ready() -> void:
	set_notify_transform(true)

	rebake_timer = Timer.new()
	rebake_timer.one_shot = true
	rebake_timer.wait_time = rebake_delay
	rebake_timer.timeout.connect(rebake)
	add_child(rebake_timer)

	setup()


func _enter_tree() -> void:
	add_to_group(GROUP)

	if is_node_ready():
		setup()


func _exit_tree() -> void:
	remove_from_group(GROUP)

	if mesh and mesh.changed.is_connected(on_mesh_changed):
		mesh.changed.disconnect(on_mesh_changed)

	debug_normals_mesh = null
	debug_indices_root = null
	pipelines.clear()


func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSFORM_CHANGED or not rebake_on_transform:
		return

	var next_basis := current_basis()

	if next_basis.is_equal_approx(prev_basis):
		return

	prev_basis = next_basis
	queue_rebake()


## Framerate-independent exponential ease. Lerp would tie the curve to framerate.
func _process(delta: float) -> void:
	if is_equal_approx(current_depth, depth):
		set_process(false)
		return

	current_depth = lerp(current_depth, depth, 1.0 - exp(-smoothing * delta))

	if absf(depth - current_depth) < EPSILON:
		current_depth = depth

	apply_depth()


func setup() -> void:
	if not BlanketShaders.is_driver_supported:
		return

	if not is_supported(mesh_instance.mesh):
		#push_warning("Blanket skipped %s - needs a triangle ArrayMesh" % mesh_instance.name)
		return

	convert_to_storage_buffer_mesh()

	if not has_normals():
		return

	mesh.changed.connect(on_mesh_changed)

	for i in mesh.get_surface_count():
		var pipeline := BlanketPipeline.new(mesh, i, mesh_instance.global_transform)

		pipeline.params.max_slope_degrees = max_slope_degrees
		pipeline.params.min_crease_degrees = min_crease_degrees
		pipelines.append(pipeline)

	for pipeline in pipelines:
		pipeline.bake()

	prev_basis = current_basis()
	current_depth = depth
	apply_depth()


func has_normals() -> bool:
	for i in mesh.get_surface_count():
		if mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_NORMAL == 0:
			push_warning("Blanket skipped %s - surface %d has no normals" % [mesh_instance.name, i])
			return false

	return true


func queue_rebake() -> void:
	if rebake_timer:
		rebake_timer.start()


func apply_depth() -> void:
	for pipeline in pipelines:
		pipeline.params.depth = current_depth
		pipeline.update()

	update_material()
	draw_debug.call_deferred()


## Zero depth still leaves a surface - set invisible material
func update_material() -> void:
	var shown := HIDDEN_MATERIAL if is_zero_approx(current_depth) else material

	for pipeline in pipelines:
		var idx := pipeline.surface.idx

		if idx > -1 and idx < mesh_instance.get_surface_override_material_count() \
				and mesh_instance.get_surface_override_material(idx) != shown:
			mesh_instance.set_surface_override_material(idx, shown)


func rebake() -> void:
	for pipeline in pipelines:
		pipeline.params.local_up = mesh_instance.global_transform.basis.inverse() * Vector3.UP
		pipeline.params.max_slope_degrees = max_slope_degrees
		pipeline.params.min_crease_degrees = min_crease_degrees
		pipeline.params.depth = current_depth
		pipeline.bake()

	draw_debug.call_deferred()


func current_basis() -> Basis:
	return global_transform.basis if is_inside_tree() else Basis()


func on_mesh_changed() -> void:
	if material:
		update_material()

	draw_debug.call_deferred()


func set_debug_normals_mesh(value: MeshInstance3D) -> void:
	if debug_normals_mesh:
		remove_child(debug_normals_mesh)
		debug_normals_mesh.queue_free()

	debug_normals_mesh = value

	if debug_normals_mesh:
		add_child(debug_normals_mesh)
		debug_normals_mesh.top_level = true


func set_debug_indices_root(value: Node3D) -> void:
	if debug_indices_root:
		remove_child(debug_indices_root)
		debug_indices_root.queue_free()

	debug_indices_root = value

	if debug_indices_root:
		add_child(debug_indices_root)
		debug_indices_root.top_level = true


func draw_debug() -> void:
	draw_normals()
	draw_indices()


func draw_normals() -> void:
	if not is_inside_tree() or not is_node_ready():
		return

	debug_normals_mesh = null

	if not debug_normals_enabled:
		return

	debug_normals_mesh = build_normal_lines()


func draw_indices() -> void:
	if not is_inside_tree() or not is_node_ready():
		return

	debug_indices_root = null

	if not debug_indices_enabled:
		return

	debug_indices_root = build_index_labels()


## One [Label3D] per vert
func build_index_labels() -> Node3D:
	var root := Node3D.new()

	for pipeline in pipelines:
		var idx := pipeline.surface.idx

		if idx < 0 or idx >= mesh.get_surface_count():
			continue

		var vertices: PackedVector3Array = mesh.surface_get_arrays(idx)[Mesh.ARRAY_VERTEX]

		for i in vertices.size():
			var label := Label3D.new()

			label.text = str(i)
			label.position = vertices[i]
			label.pixel_size = debug_indices_size * 0.1
			label.modulate = debug_indices_color
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true

			root.add_child(label)

	return root


func build_normal_lines() -> MeshInstance3D:
	var im := ImmediateMesh.new()
	var normals_material := ORMMaterial3D.new()
	normals_material.vertex_color_use_as_albedo = true
	normals_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	normals_material.no_depth_test = true
	normals_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	im.surface_begin(Mesh.PRIMITIVE_LINES, normals_material)

	for pipeline in pipelines:
		var idx := pipeline.surface.idx

		if idx < 0 or idx >= mesh.get_surface_count():
			continue

		var arrays := mesh.surface_get_arrays(idx)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]

		for i in vertices.size():
			im.surface_set_color(debug_normals_color)
			im.surface_add_vertex(vertices[i])
			im.surface_add_vertex(vertices[i] + normals[i] * debug_normals_length)

	im.surface_end()

	var mi := MeshInstance3D.new()
	mi.mesh = im
	return mi


## Need storage flag to access source mesh buffers
func convert_to_storage_buffer_mesh() -> void:
	var source_mesh := mesh

	if source_mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_STORAGE_BUFFER:
		return

	var new_mesh := ArrayMesh.new()

	for i in source_mesh.get_surface_count():
		var arrays := source_mesh.surface_get_arrays(i)

		# Handle meshes with no index buffer - assumed every 3 verts form a tri
		if source_mesh.surface_get_array_index_len(i) == 0:
			var surface_tool := SurfaceTool.new()
			surface_tool.create_from(source_mesh, i)
			surface_tool.index()
			arrays = surface_tool.commit_to_arrays()

		new_mesh.add_surface_from_arrays(
			Mesh.PRIMITIVE_TRIANGLES,
			arrays,
			[],
			{},
			Mesh.ARRAY_FLAG_USE_STORAGE_BUFFER
		)

		var source_material := source_mesh.surface_get_material(i)

		if source_material != null:
			new_mesh.surface_set_material(i, source_material)

	mesh_instance.mesh = new_mesh

@tool
extends Node

class_name OsmLoader

## Signals
signal roads_generated()
signal generation_failed(error_message: String)
signal location_changed(latitude: float, longitude: float)

## Constants
const EARTH_RADIUS: float = 6371000.0
const OVERPASS_URL: String = "https://overpass-api.de/api/interpreter"
const NOMINATIM_URL: String = "https://nominatim.openstreetmap.org/search"
const DEFAULT_LAT: float = 33.8935
const DEFAULT_LON: float = -5.5473
const DEFAULT_RADIUS: int = 600
const ROAD_WIDTH: float = 7.0
const ROAD_BORDER_WIDTH: float = 0.3
const GROUND_SIZE: float = 2000.0

## Exported variables
@export var auto_load_on_ready: bool = true
@export var search_radius: int = DEFAULT_RADIUS

## Internal state
var _latitude: float = DEFAULT_LAT
var _longitude: float = DEFAULT_LON
var _origin_lat: float = DEFAULT_LAT
var _origin_lon: float = DEFAULT_LON
var _http_request: HTTPRequest
var _roads_parent: Node3D
var _buildings_parent: Node3D
var _ground: Node3D
var _road_mesh_cache: Array[ArrayMesh] = []
var _building_mesh_cache: Array[ArrayMesh] = []
var _is_generating: bool = false

func _ready() -> void:
	_http_request = HTTPRequest.new()
	_http_request.request_completed.connect(_on_request_completed)
	add_child(_http_request)
	
	if auto_load_on_ready:
		await _load_roads_at(_latitude, _longitude)

func _on_request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	var json_text: String = body.get_string_from_utf8()
	var parse_result: Error
	var json_data: Variant = JSON.parse_string(json_text, parse_result)
	
	if parse_result != OK:
		generation_failed.emit("Failed to parse JSON: " + json_text.left(200))
		_is_generating = false
		return
	
	if response_code != 200:
		generation_failed.emit("HTTP error %d: %s" % [response_code, json_text.left(200)])
		_is_generating = false
		return
	
	if json_data.has("elements"):
		_process_osm_data(json_data)
	else:
		generation_failed.emit("Invalid OSM response format")
		_is_generating = false

func load_location(latitude: float, longitude: float, radius: int = -1) -> void:
	if _is_generating:
		return
	
	_latitude = latitude
	_longitude = longitude
	_origin_lat = latitude
	_origin_lon = longitude
	
	if radius > 0:
		search_radius = radius
	
	_clear_scene()
	_load_roads_at(latitude, longitude)

func search_and_load(query: String) -> void:
	if _is_generating:
		return
	
	var url: String = "%s?format=json&q=%s&limit=1" % [NOMINATIM_URL, HTTPRequest.url_encode(query)]
	var headers: PackedStringArray = ["User-Agent: TerraGTClone/1.0"]
	_http_request.request(url, headers, HTTPClient.METHOD_GET)

func _load_roads_at(latitude: float, longitude: float) -> void:
	_is_generating = true
	
	var bbox = _calculate_bbox(latitude, longitude, search_radius)
	var query: String = """
		[out:json][timeout:25];
		(
			way["highway"](%f,%f,%f,%f);
			way["building"](%f,%f,%f,%f);
		);
		out body;
		>;
		out skel qt;
	""" % [bbox.south, bbox.west, bbox.north, bbox.east, bbox.south, bbox.west, bbox.north, bbox.east]
	
	var headers: PackedStringArray = ["Content-Type: application/x-www-form-urlencoded"]
	_http_request.request(OVERPASS_URL, headers, HTTPClient.METHOD_POST, query.to_utf8_buffer())

func _calculate_bbox(lat: float, lon: float, radius_m: int) -> Dictionary:
	var lat_rad = deg_to_rad(lat)
	var dlat = radius_m / EARTH_RADIUS
	var dlon = radius_m / (EARTH_RADIUS * cos(lat_rad))
	
	return {
		"north": lat + rad_to_deg(dlat),
		"south": lat - rad_to_deg(dlat),
		"east": lon + rad_to_deg(dlon),
		"west": lon - rad_to_deg(dlon)
	}

func _process_osm_data(data: Dictionary) -> void:
	var nodes: Dictionary = {}
	var ways: Array = data["elements"]
	
	for element in ways:
		if element["type"] == "node":
			nodes[str(element["id"])] = Vector2(element["lon"], element["lat"])
	
	if not _roads_parent:
		_roads_parent = Node3D.new()
		_roads_parent.name = "Roads"
		add_child(_roads_parent)
	
	if not _buildings_parent:
		_buildings_parent = Node3D.new()
		_buildings_parent.name = "Buildings"
		add_child(_buildings_parent)
	
	if not _ground:
		_create_ground()
	
	var roads_created: int = 0
	var buildings_created: int = 0
	
	for element in ways:
		if element["type"] != "way":
			continue
		
		var tags: Dictionary = element.get("tags", {})
		var node_refs: Array = element.get("nodes", [])
		
		if node_refs.size() < 2:
			continue
		
		var points: Array[Vector3] = []
		for node_id in node_refs:
			var node_key: String = str(node_id)
			if nodes.has(node_key):
				var lon_lat: Vector2 = nodes[node_key]
				points.append(_gps_to_local(lon_lat.y, lon_lat.x))
		
		if points.size() < 2:
			continue
		
		if tags.has("highway"):
			_create_road(points, tags)
			roads_created += 1
		elif tags.has("building"):
			_create_building(points, tags)
			buildings_created += 1
	
	location_changed.emit(_latitude, _longitude)
	roads_generated.emit()
	print("Generated %d roads and %d buildings" % [roads_created, buildings_created])
	_is_generating = false

func _gps_to_local(lat: float, lon: float) -> Vector3:
	var lat_rad = deg_to_rad(_origin_lat)
	var x = (lon - _origin_lon) * deg_to_rad(1.0) * EARTH_RADIUS * cos(lat_rad)
	var z = (lat - _origin_lat) * deg_to_rad(1.0) * EARTH_RADIUS
	return Vector3(x, 0.05, -z)

func _create_road(points: Array[Vector3], tags: Dictionary) -> void:
	var road_type: String = tags.get("highway", "residential")
	var width = _get_road_width(road_type)
	var is_oneway: bool = tags.get("oneway", "no") == "yes"
	
	var st = SurfaceTool.new()
	var mesh = ArrayMesh.new()
	
	var vertices: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var colors: Array[Color] = []
	
	var road_color = Color(0.15, 0.15, 0.15, 1.0)
	var border_color = Color(0.95, 0.95, 0.95, 1.0)
	
	for i in range(points.size() - 1):
		var p1 = points[i]
		var p2 = points[i + 1]
		var dir = (p2 - p1).normalized()
		var right = Vector3(dir.z, 0, -dir.x)
		
		var half_width = width * 0.5
		var border_offset = ROAD_BORDER_WIDTH
		
		var v1_left = p1 - right * (half_width + border_offset)
		var v1_right = p1 + right * (half_width + border_offset)
		var v2_left = p2 - right * (half_width + border_offset)
		var v2_right = p2 + right * (half_width + border_offset)
		
		var v1_left_road = p1 - right * half_width
		var v1_right_road = p1 + right * half_width
		var v2_left_road = p2 - right * half_width
		var v2_right_road = p2 + right * half_width
		
		var uv_base = float(i) * 0.1
		
		# Left border
		st.begin(Mesh.PRIMITIVES_TRIANGLES)
		st.set_color(border_color)
		st.add_vertex(v1_left)
		st.add_vertex(v2_left)
		st.add_vertex(v1_left_road)
		
		st.add_vertex(v2_left)
		st.add_vertex(v2_left_road)
		st.add_vertex(v1_left_road)
		
		# Right border
		st.add_vertex(v1_right_road)
		st.add_vertex(v2_right_road)
		st.add_vertex(v1_right)
		
		st.add_vertex(v2_right_road)
		st.add_vertex(v2_right)
		st.add_vertex(v1_right)
		
		# Road surface
		st.set_color(road_color)
		st.add_vertex(v1_left_road)
		st.add_vertex(v2_left_road)
		st.add_vertex(v1_right_road)
		
		st.add_vertex(v2_left_road)
		st.add_vertex(v2_right_road)
		st.add_vertex(v1_right_road)
		
		# Center line for major roads
		if road_type in ["primary", "secondary", "trunk", "motorway"] and i % 10 == 0:
			var center_color = Color(0.95, 0.95, 0.95, 1.0)
			var line_width = 0.15
			st.set_color(center_color)
			st.add_vertex(p1 - right * line_width)
			st.add_vertex(p2 - right * line_width)
			st.add_vertex(p1 + right * line_width)
			
			st.add_vertex(p2 - right * line_width)
			st.add_vertex(p2 + right * line_width)
			st.add_vertex(p1 + right * line_width)
	
	st.commit(mesh)
	
	var road_node = MeshInstance3D.new()
	road_node.mesh = mesh
	road_node.name = "Road_%s" % [road_type]
	_roads_parent.add_child(road_node)
	
	# Create collision
	var collision_shape = CollisionShape3D.new()
	var trimesh = mesh.create_trimesh_shape()
	collision_shape.shape = trimesh
	road_node.add_child(collision_shape)
	
	_road_mesh_cache.append(mesh)

func _get_road_width(highway_type: String) -> float:
	match highway_type:
		"motorway", "trunk": return 14.0
		"primary": return 10.0
		"secondary": return 8.0
		"tertiary": return 7.0
		"residential", "unclassified": return 6.0
		"service", "track": return 4.0
		"path", "footway", "cycleway": return 2.5
		_: return ROAD_WIDTH

func _create_building(points: Array[Vector3], tags: Dictionary) -> void:
	if points.size() < 3:
		return
	
	var height: float = tags.get("height", "10").to_float()
	if height < 3:
		height = randf_range(6.0, 15.0)
	
	var levels: int = tags.get("building:levels", "0").to_int()
	if levels > 0:
		height = levels * 3.0
	
	height = clamp(height, 3.0, 50.0)
	
	var st = SurfaceTool.new()
	var mesh = ArrayMesh.new()
	
	# Find center
	var center = Vector3.ZERO
	for p in points:
		center += p
	center /= points.size()
	
	# Extrude walls
	for i in range(points.size()):
		var p1 = points[i]
		var p2 = points[(i + 1) % points.size()]
		
		var wall_color = Color(
			randf_range(0.6, 0.85),
			randf_range(0.55, 0.8),
			randf_range(0.5, 0.75),
			1.0
		)
		
		st.begin(Mesh.PRIMITIVES_TRIANGLES)
		st.set_color(wall_color)
		
		# Bottom triangle
		st.add_vertex(Vector3(p1.x, 0.05, p1.z))
		st.add_vertex(Vector3(p2.x, 0.05, p2.z))
		st.add_vertex(Vector3(p1.x, height, p1.z))
		
		# Top triangle
		st.add_vertex(Vector3(p2.x, 0.05, p2.z))
		st.add_vertex(Vector3(p2.x, height, p2.z))
		st.add_vertex(Vector3(p1.x, height, p1.z))
	
	# Roof
	var roof_color = Color(
		randf_range(0.3, 0.5),
		randf_range(0.25, 0.45),
		randf_range(0.2, 0.4),
		1.0
	)
	
	st.begin(Mesh.PRIMITIVES_TRIANGLES)
	st.set_color(roof_color)
	
	for i in range(1, points.size() - 1):
		st.add_vertex(Vector3(points[0].x, height, points[0].z))
		st.add_vertex(Vector3(points[i].x, height, points[i].z))
		st.add_vertex(Vector3(points[i + 1].x, height, points[i + 1].z))
	
	st.commit(mesh)
	
	var building_node = MeshInstance3D.new()
	building_node.mesh = mesh
	building_node.name = "Building"
	_buildings_parent.add_child(building_node)
	
	# Building collision
	var collision_shape = CollisionShape3D.new()
	var trimesh = mesh.create_trimesh_shape()
	collision_shape.shape = trimesh
	building_node.add_child(collision_shape)
	
	_building_mesh_cache.append(mesh)

func _create_ground() -> void:
	var st = SurfaceTool.new()
	var mesh = ArrayMesh.new()
	
	var half = GROUND_SIZE * 0.5
	var ground_color = Color(0.25, 0.45, 0.25, 1.0)
	
	st.begin(Mesh.PRIMITIVES_TRIANGLES)
	st.set_color(ground_color)
	
	# Large ground plane
	st.add_vertex(Vector3(-half, 0.0, -half))
	st.add_vertex(Vector3(half, 0.0, -half))
	st.add_vertex(Vector3(-half, 0.0, half))
	
	st.add_vertex(Vector3(half, 0.0, -half))
	st.add_vertex(Vector3(half, 0.0, half))
	st.add_vertex(Vector3(-half, 0.0, half))
	
	st.commit(mesh)
	
	_ground = MeshInstance3D.new()
	_ground.mesh = mesh
	_ground.name = "Ground"
	add_child(_ground)
	
	# Ground collision
	var ground_body = StaticBody3D.new()
	ground_body.name = "GroundBody"
	var ground_collision = CollisionShape3D.new()
	ground_collision.shape = BoxShape3D.new()
	ground_collision.shape.size = Vector3(GROUND_SIZE, 1.0, GROUND_SIZE)
	ground_body.add_child(ground_collision)
	ground_body.position = Vector3(0, -0.5, 0)
	add_child(ground_body)

func _clear_scene() -> void:
	if _roads_parent:
		for child in _roads_parent.get_children():
			child.queue_free()
	
	if _buildings_parent:
		for child in _buildings_parent.get_children():
			child.queue_free()
	
	_road_mesh_cache.clear()
	_building_mesh_cache.clear()

func get_latitude() -> float:
	return _latitude

func get_longitude() -> float:
	return _longitude

func is_generating() -> bool:
	return _is_generating
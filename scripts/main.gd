extends Node3D

@onready var car: Node = %Car
@onready var hud: Node = %HUD
@onready var osm_loader: Node = %OsmLoader

func _ready() -> void:
	# Connect signals
	if hud and hud.has_signal("location_search_requested"):
		hud.location_search_requested.connect(_on_location_search)
	
	if hud and hud.has_signal("car_reset_requested"):
		hud.car_reset_requested.connect(_on_car_reset)
	
	if osm_loader and osm_loader.has_signal("generation_failed"):
		osm_loader.generation_failed.connect(_on_generation_failed)
	
	if osm_loader and osm_loader.has_signal("location_changed"):
		osm_loader.location_changed.connect(_on_location_changed)
	
	# Give HUD reference to car
	if hud and hud.has_method("set_car"):
		hud.set_car(car)
	
	# Position car at origin slightly above ground
	if car:
		car.global_position = Vector3(0, 2, 0)

func _on_location_search(query: String) -> void:
	if osm_loader and osm_loader.has_method("search_and_load"):
		osm_loader.search_and_load(query)
		# Reposition car after search
		await _reposition_car()

func _on_car_reset() -> void:
	if car and car.has_method("reset_position"):
		car.reset_position()

func _on_generation_failed(error_message: String) -> void:
	print("OSM Generation failed: ", error_message)
	_show_error("Échec du chargement: " + error_message.left(100))

func _on_location_changed(lat: float, lon: float) -> void:
	print("Location changed to: ", lat, ", ", lon)
	await _reposition_car()

async func _reposition_car() -> void:
	# Wait a frame for collision to be ready
	await get_tree().process_frame
	await get_tree().process_frame
	
	if car and car.has_method("reset_position"):
		car.reset_position()

func _show_error(message: String) -> void:
	var dialog = AcceptDialog.new()
	dialog.dialog_text = message
	add_child(dialog)
	dialog.popup_centered()
	dialog.confirmed.connect(dialog.queue_free.bind())
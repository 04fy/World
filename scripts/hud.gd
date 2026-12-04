extends CanvasLayer
class_name HUD

## Signals
signal location_search_requested(query: String)
signal car_reset_requested()

## UI References
@onready var speed_label: Label = %SpeedLabel
@onready var steer_left_btn: TouchScreenButton = %SteerLeftBtn
@onready var steer_right_btn: TouchScreenButton = %SteerRightBtn
@onready var brake_btn: TouchScreenButton = %BrakeBtn
@onready var accelerate_btn: TouchScreenButton = %AccelerateBtn
@onready var reset_btn: Button = %ResetBtn
@onready var search_btn: Button = %SearchBtn
@onready var search_dialog: AcceptDialog = %SearchDialog
@onready var search_input: LineEdit = %SearchInput
@onready var gps_lat_input: LineEdit = %GPSLatInput
@onready var gps_lon_input: LineEdit = %GPSLonInput
@onready var load_gps_btn: Button = %LoadGPSBtn

## State
var _car: Node = null
var _osm_loader: Node = null
var _touch_active: bool = false
var _current_steer: float = 0.0
var _current_accel: float = 0.0

func _ready() -> void:
	_osm_loader = get_tree().get_first_node_in_group("OsmLoader")
	
	# Touch button signals
	steer_left_btn.pressed.connect(_on_steer_left_pressed)
	steer_left_btn.released.connect(_on_steer_released)
	steer_right_btn.pressed.connect(_on_steer_right_pressed)
	steer_right_btn.released.connect(_on_steer_released)
	
	brake_btn.pressed.connect(_on_brake_pressed)
	brake_btn.released.connect(_on_brake_released)
	accelerate_btn.pressed.connect(_on_accelerate_pressed)
	accelerate_btn.released.connect(_on_accelerate_released)
	
	reset_btn.pressed.connect(_on_reset_pressed)
	search_btn.pressed.connect(_on_search_pressed)
	load_gps_btn.pressed.connect(_on_load_gps_pressed)
	search_dialog.confirmed.connect(_on_search_confirmed)
	
	# Hide mouse cursor on Android
	if OS.get_name() == "Android":
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN

func set_car(car_node: Node) -> void:
	_car = car_node
	if _car and _car.has_signal("speed_changed"):
		_car.speed_changed.connect(_on_speed_changed)

func _process(delta: float) -> void:
	if _car and _touch_active:
		# Apply touch input to car
		if _car.has_method("set_input_values"):
			_car.set_input_values(_current_accel, _current_steer)

func _on_speed_changed(speed_kmh: float) -> void:
	speed_label.text = "%d km/h" % [int(speed_kmh)]

func _on_steer_left_pressed() -> void:
	_touch_active = true
	_current_steer = -1.0

func _on_steer_right_pressed() -> void:
	_touch_active = true
	_current_steer = 1.0

func _on_steer_released() -> void:
	_current_steer = 0.0
	_check_touch_active()

func _on_brake_pressed() -> void:
	_touch_active = true
	_current_accel = -1.0

func _on_brake_released() -> void:
	_current_accel = 0.0
	_check_touch_active()

func _on_accelerate_pressed() -> void:
	_touch_active = true
	_current_accel = 1.0

func _on_accelerate_released() -> void:
	_current_accel = 0.0
	_check_touch_active()

func _check_touch_active() -> void:
	_touch_active = steer_left_btn.pressed or steer_right_btn.pressed or brake_btn.pressed or accelerate_btn.pressed

func _on_reset_pressed() -> void:
	car_reset_requested.emit()
	if _car and _car.has_method("reset_position"):
		_car.reset_position()

func _on_search_pressed() -> void:
	search_dialog.popup_centered()
	search_input.grab_focus()

func _on_search_confirmed() -> void:
	var query = search_input.text
	if query.length() > 0:
		location_search_requested.emit(query)

func _on_load_gps_pressed() -> void:
	var lat_text = gps_lat_input.text
	var lon_text = gps_lon_input.text
	
	if lat_text.length() > 0 and lon_text.length() > 0:
		var lat = lat_text.to_float()
		var lon = lon_text.to_float()
		
		if lat >= -90 and lat <= 90 and lon >= -180 and lon <= 180:
			location_search_requested.emit("%f,%f" % [lat, lon])
		else:
			_show_error("Coordonnées GPS invalides")
	else:
		_show_error("Entrez latitude et longitude")

func _show_error(message: String) -> void:
	var dialog = AcceptDialog.new()
	dialog.dialog_text = message
	add_child(dialog)
	dialog.popup_centered()
	dialog.confirmed.connect(dialog.queue_free.bind())
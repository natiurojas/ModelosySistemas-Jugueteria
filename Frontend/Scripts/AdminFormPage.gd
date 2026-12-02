extends Control
class_name AdminFormPage

@export_enum("users", "offices", "cashboxes") var resource_type: String = "users"
@export_file("*.tscn") var list_scene: String = ""
@export_file("*.tscn") var admin_scene: String = "uid://ggduxe6vws0b"

const BG := Color("#FFFDF8")
const INK := Color("#27344A")
const MUTED := Color("#657084")
const PINK := Color("#F1859D")

var record_id := 0
var fields: Dictionary = {}
var save_button: Button
var status_label: Label

func _ready() -> void:
	record_id = int(get_tree().get_meta("admin_record_id", 0))
	_build_ui()
	if record_id > 0:
		await _load_record()

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	root.add_child(_make_topbar(_form_title()))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	body.add_theme_constant_override("margin_left", 28)
	body.add_theme_constant_override("margin_right", 28)
	body.add_theme_constant_override("margin_top", 24)
	body.add_theme_constant_override("margin_bottom", 24)
	scroll.add_child(body)

	var heading := Label.new()
	heading.text = "Información"
	heading.add_theme_color_override("font_color", INK)
	heading.add_theme_font_size_override("font_size", 22)
	body.add_child(heading)

	for spec in _field_specs():
		var label := Label.new()
		label.text = spec.label
		label.add_theme_color_override("font_color", MUTED)
		label.add_theme_font_size_override("font_size", 14)
		body.add_child(label)
		var control: Control
		if spec.get("options", []).size() > 0:
			var option := OptionButton.new()
			for value in spec.options:
				option.add_item(str(value))
			control = option
		else:
			var edit := LineEdit.new()
			edit.placeholder_text = spec.placeholder
			edit.custom_minimum_size.y = 48
			edit.add_theme_color_override("font_color", INK)
			edit.add_theme_color_override("font_placeholder_color", Color("#A5A5A5"))
			edit.add_theme_stylebox_override("normal", _input_style())
			edit.add_theme_stylebox_override("focus", _input_style())
			if spec.get("secret", false):
				edit.secret = true
			if spec.get("numeric", false):
				edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
			control = edit
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(control)
		fields[spec.key] = control

	save_button = Button.new()
	save_button.text = _save_label()
	save_button.custom_minimum_size.y = 52
	save_button.add_theme_color_override("font_color", Color.WHITE)
	save_button.add_theme_font_size_override("font_size", 17)
	var button_style := StyleBoxFlat.new()
	button_style.bg_color = PINK
	button_style.set_corner_radius_all(9)
	save_button.add_theme_stylebox_override("normal", button_style)
	save_button.add_theme_stylebox_override("hover", button_style)
	save_button.pressed.connect(_save_record)
	body.add_child(save_button)

	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", MUTED)
	body.add_child(status_label)

func _make_topbar(title_text: String) -> Control:
	var bar := PanelContainer.new()
	bar.custom_minimum_size.y = 62
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#F8E8E8")
	bar.add_theme_stylebox_override("panel", style)
	var line := HBoxContainer.new()
	bar.add_child(line)
	var back := Button.new()
	back.text = "‹"
	back.custom_minimum_size = Vector2(48, 48)
	back.add_theme_font_size_override("font_size", 32)
	back.flat = true
	back.pressed.connect(_go_back)
	line.add_child(back)
	var title := Label.new()
	title.text = title_text
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", INK)
	title.add_theme_font_size_override("font_size", 19)
	line.add_child(title)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 48
	line.add_child(spacer)
	return bar

func _input_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.border_color = Color("#E5E0D8")
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.set_content_margin_all(12)
	return style

func _form_title() -> String:
	var action := "Crear" if record_id == 0 else "Editar"
	match resource_type:
		"users": return "%s usuario" % action
		"offices": return "%s sucursal" % action
		"cashboxes": return "%s caja" % action
	return "Formulario"

func _save_label() -> String:
	match resource_type:
		"users": return "Guardar Usuario"
		"offices": return "Guardar Sucursal"
		"cashboxes": return "Guardar Caja"
	return "Guardar"

func _field_specs() -> Array:
	match resource_type:
		"users":
			var specs := [
				{"key":"username", "label":"Nombre de usuario", "placeholder":"Nombre de usuario"},
				{"key":"email", "label":"Correo electrónico", "placeholder":"Correo electrónico"},
				{"key":"password", "label":"Contraseña", "placeholder":"Contraseña", "secret":true},
				{"key":"role", "label":"Rol", "placeholder":"Rol", "options":["administrador", "gerente", "deposito", "cajero"]}
			]
			return specs
		"offices":
			return [
				{"key":"nombre", "label":"Nombre de sucursal", "placeholder":"Nombre de sucursal"},
				{"key":"domicilio", "label":"Domicilio", "placeholder":"Domicilio"},
				{"key":"razon_social", "label":"Razón social", "placeholder":"Razón social"}
			]
		"cashboxes":
			return [
				{"key":"sucursal", "label":"ID de sucursal", "placeholder":"ID de sucursal", "numeric":true},
				{"key":"nombre", "label":"Nombre de caja", "placeholder":"Nombre de caja"},
				{"key":"cajero", "label":"ID del cajero (opcional)", "placeholder":"ID del cajero (opcional)", "numeric":true},
				{"key":"hora_apertura", "label":"Hora de apertura (HH:mm)", "placeholder":"09:00"},
				{"key":"hora_cierre", "label":"Hora de cierre (HH:mm)", "placeholder":"18:00"}
			]
	return []

func _load_record() -> void:
	save_button.disabled = true
	status_label.text = "Cargando registro..."
	var response: Dictionary = {}
	match resource_type:
		"users": response = await BackendClient.get_usuarios()
		"offices": response = await BackendClient.get_sucursales()
		"cashboxes": response = await BackendClient.get_cajas()
	if not response.get("ok", false):
		status_label.text = "No se pudo cargar el registro: %s" % str(response.get("error", ""))
		save_button.disabled = false
		return
	var data: Variant = response.get("data", [])
	if data is Dictionary and data.has("results"):
		data = data.results
	if data is Array:
		for item in data:
			if item is Dictionary and int(item.get("id", 0)) == record_id:
				_fill_fields(item)
				break
	if resource_type == "users" and fields.has("password"):
		var password: LineEdit = fields.password
		password.editable = false
		password.placeholder_text = "La contraseña no se puede editar aquí"
	save_button.disabled = false
	status_label.text = ""

func _fill_fields(item: Dictionary) -> void:
	for key in fields:
		if key == "password":
			continue
		var control: Control = fields[key]
		var value := str(item.get(key, ""))
		if control is LineEdit:
			control.text = value
		elif control is OptionButton:
			var index := 0
			for i in control.item_count:
				if control.get_item_text(i) == value:
					index = i
					break
			control.select(index)

func _save_record() -> void:
	var payload: Dictionary = {}
	for key in fields:
		var control: Control = fields[key]
		if control is LineEdit:
			var value = control.text.strip_edges()
			if key == "cajero" and value.is_empty():
				payload[key] = null
			elif key == "sucursal" or key == "cajero":
				if not value.is_empty():
					payload[key] = int(value)
			else:
				payload[key] = value
		elif control is OptionButton:
			payload[key] = control.get_item_text(control.selected)
	if not _validate(payload):
		return
	save_button.disabled = true
	status_label.text = "Guardando..."
	var response: Dictionary = {}
	match resource_type:
		"users":
			if record_id == 0:
				response = await BackendClient.crear_usuario(payload)
			else:
				payload.erase("password")
				response = await BackendClient.actualizar_usuario(record_id, payload)
		"offices":
			if record_id == 0:
				response = await BackendClient.crear_sucursal(payload)
			else:
				response = await BackendClient.actualizar_sucursal(record_id, payload)
		"cashboxes":
			if record_id == 0:
				response = await BackendClient.crear_caja(payload)
			else:
				response = await BackendClient.actualizar_caja(record_id, payload)
	save_button.disabled = false
	if response.get("ok", false):
		get_tree().set_meta("admin_record_id", 0)
		get_tree().change_scene_to_file(list_scene)
	else:
		status_label.text = "%s (HTTP %s)" % [str(response.get("error", "No se pudo guardar.")), str(response.get("status", "?"))]

func _validate(payload: Dictionary) -> bool:
	var required: Array[String] = []
	match resource_type:
		"users":
			required = ["username", "email"]
			if record_id == 0:
				required.append("password")
			if record_id == 0 and str(payload.get("password", "")).length() < 8:
				status_label.text = "La contraseña debe tener al menos 8 caracteres."
				return false
		"offices":
			required = ["nombre", "domicilio", "razon_social"]
		"cashboxes":
			required = ["sucursal", "nombre", "hora_apertura", "hora_cierre"]
	for key in required:
		if not payload.has(key) or str(payload[key]).strip_edges().is_empty():
			status_label.text = "Completá los campos obligatorios."
			return false
	return true

func _go_back() -> void:
	get_tree().set_meta("admin_record_id", 0)
	get_tree().change_scene_to_file(list_scene)

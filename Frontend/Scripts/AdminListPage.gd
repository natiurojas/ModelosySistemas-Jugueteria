extends Control
class_name AdminListPage

@export_enum("users", "offices", "cashboxes") var resource_type: String = "users"
@export_file("*.tscn") var form_scene: String = ""
@export_file("*.tscn") var admin_scene: String = "res://AdminPage.tscn"

const BG := Color("#FFFDF8")
const INK := Color("#27344A")
const MUTED := Color("#657084")
const PINK := Color("#F1859D")
const PINK_DARK := Color("#BA375F")
const CARD := Color("#FFFCF3")

var list_box: VBoxContainer
var status_label: Label
var create_button: Button
var rows_container: VBoxContainer
var loading := false

func _ready() -> void:
	_build_ui()
	await _load_records()

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = BG
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	root.add_child(_make_topbar(_screen_title(), true))
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	body.add_theme_constant_override("margin_left", 24)
	body.add_theme_constant_override("margin_right", 24)
	body.add_theme_constant_override("margin_top", 22)
	body.add_theme_constant_override("margin_bottom", 18)
	root.add_child(body)

	create_button = _make_button(_create_label())
	create_button.pressed.connect(_on_create_pressed)
	body.add_child(create_button)
	status_label = Label.new()
	status_label.text = "Cargando información..."
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_color_override("font_color", MUTED)
	status_label.add_theme_font_size_override("font_size", 16)
	body.add_child(status_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	rows_container = VBoxContainer.new()
	rows_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_container.add_theme_constant_override("separation", 10)
	scroll.add_child(rows_container)

func _make_topbar(title_text: String, show_back: bool) -> Control:
	var bar := PanelContainer.new()
	bar.custom_minimum_size.y = 62
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#F8E8E8")
	bar.add_theme_stylebox_override("panel", style)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	bar.add_child(line)
	var back := Button.new()
	back.text = "‹"
	back.custom_minimum_size = Vector2(48, 48)
	back.add_theme_font_size_override("font_size", 32)
	back.add_theme_color_override("font_color", INK)
	back.flat = true
	back.pressed.connect(_go_back)
	line.add_child(back)
	var title := Label.new()
	title.text = title_text
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", INK)
	title.add_theme_font_size_override("font_size", 20)
	line.add_child(title)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 48
	line.add_child(spacer)
	return bar

func _make_button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 48
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_font_size_override("font_size", 15)
	var normal := StyleBoxFlat.new()
	normal.bg_color = PINK
	normal.set_corner_radius_all(9)
	var hover := normal.duplicate()
	hover.bg_color = PINK_DARK
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	return button

func _screen_title() -> String:
	match resource_type:
		"users": return "Usuarios"
		"offices": return "Sucursales"
		"cashboxes": return "Cajas"
	return "Administración"

func _create_label() -> String:
	match resource_type:
		"users": return "+ Crear Usuario"
		"offices": return "+ Crear Sucursal"
		"cashboxes": return "+ Crear Caja"
	return "+ Crear"

func _on_create_pressed() -> void:
	get_tree().set_meta("admin_record_id", 0)
	get_tree().change_scene_to_file(form_scene)

func _go_back() -> void:
	var home = load("res://Scenes/Home.tscn").instantiate()
	home.current_screen = "admin"
	get_tree().change_scene_to_node(home)

func _load_records() -> void:
	if loading:
		return
	loading = true
	create_button.disabled = true
	status_label.text = "Cargando información..."
	_clear_rows()
	var response: Dictionary = {}
	match resource_type:
		"users": response = await BackendClient.get_usuarios()
		"offices": response = await BackendClient.get_sucursales()
		"cashboxes": response = await BackendClient.get_cajas()
		_: response = {"ok": false, "status": -1, "error": "Tipo de administración desconocido"}
	loading = false
	create_button.disabled = false
	if not response.get("ok", false):
		status_label.text = _error_text(response, "No se pudo cargar la información.")
		return
	var data: Variant = response.get("data", [])
	if data is Dictionary and data.has("results"):
		data = data.results
	if not data is Array:
		status_label.text = "La respuesta del servidor tiene un formato inesperado."
		return
	if data.is_empty():
		status_label.text = _empty_text()
		return
	status_label.text = "%s disponibles: %d" % [_plural_name(), data.size()]
	for item in data:
		if item is Dictionary:
			_add_record_card(item)

func _add_record_card(item: Dictionary) -> void:
	var id := int(item.get("id", 0))
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = CARD
	style.set_corner_radius_all(12)
	style.set_content_margin_all(14)
	card.add_theme_stylebox_override("panel", style)
	rows_container.add_child(card)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 9)
	card.add_child(outer)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	outer.add_child(row)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)
	var title := Label.new()
	title.text = _record_title(item)
	title.add_theme_color_override("font_color", INK)
	title.add_theme_font_size_override("font_size", 17)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(title)
	var subtitle := Label.new()
	subtitle.text = _record_subtitle(item)
	subtitle.add_theme_color_override("font_color", MUTED)
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(subtitle)
	var extra_text := _record_extra(item)
	if not extra_text.is_empty():
		var extra := Label.new()
		extra.text = extra_text
		extra.add_theme_color_override("font_color", MUTED)
		extra.add_theme_font_size_override("font_size", 13)
		extra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(extra)
	var edit := Button.new()
	edit.text = "Editar"
	edit.custom_minimum_size = Vector2(72, 40)
	edit.pressed.connect(_edit_record.bind(id))
	row.add_child(edit)
	var delete := Button.new()
	delete.text = "Eliminar"
	delete.custom_minimum_size = Vector2(82, 40)
	delete.pressed.connect(_confirm_delete.bind(id, _record_title(item)))
	row.add_child(delete)
	if resource_type == "cashboxes":
		var reports := _make_button("Ver informes de cierre")
		reports.custom_minimum_size.y = 42
		reports.pressed.connect(_show_cashbox_closing_reports.bind(id, _record_title(item)))
		outer.add_child(reports)
		var achiques := _make_button("Ver achiques de esta caja")
		achiques.custom_minimum_size.y = 42
		achiques.pressed.connect(_show_cashbox_achiques.bind(id, _record_title(item)))
		outer.add_child(achiques)

func _show_cashbox_closing_reports(cashbox_id: int, cashbox_title: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Informes de cierre · " + cashbox_title
	dialog.ok_button_text = "Cerrar"
	dialog.dialog_text = "Consultando informes..."
	dialog.min_size = Vector2i(650, 520)
	add_child(dialog)
	dialog.popup_centered(Vector2i(700, 560))
	var response: Dictionary = await BackendClient.get_informes_cierre_caja(cashbox_id)
	if not is_instance_valid(dialog):
		return
	if not response.get("ok", false):
		dialog.dialog_text = _error_text(response, "No se pudieron cargar los informes de cierre.")
		return
	var reports: Variant = response.get("data", [])
	if reports is Dictionary and reports.has("results"):
		reports = reports.get("results", [])
	if not reports is Array:
		dialog.dialog_text = "El servidor devolvió un formato inesperado."
		return
	if reports.is_empty():
		dialog.dialog_text = "Esta caja todavía no tiene informes de cierre."
		return
	var lines := "Informes encontrados: %d

" % reports.size()
	for report: Variant in reports:
		if not report is Dictionary:
			continue
		lines += "CIERRE #%s · SESIÓN #%s
" % [str(report.get("id", "—")), str(report.get("sesion_id", "—"))]
		lines += "Fecha: %s
" % str(report.get("fecha", "No disponible"))
		lines += "Efectivo inicial: $ %s
" % _money_text(report.get("efectivo_inicial", 0))
		lines += "Ventas en efectivo: $ %s
" % _money_text(report.get("ventas_efectivo", 0))
		lines += "Ventas digitales: $ %s
" % _money_text(report.get("ventas_digital", 0))
		lines += "Ventas con voucher: $ %s
" % _money_text(report.get("ventas_voucher", 0))
		lines += "Achiques: $ %s
" % _money_text(report.get("achiques", 0))
		lines += "Efectivo esperado: $ %s
" % _money_text(report.get("efectivo_esperado", 0))
		lines += "Efectivo declarado: $ %s
" % _money_text(report.get("efectivo_declarado", 0))
		lines += "Diferencia: $ %s
" % _money_text(report.get("diferencia", 0))
		lines += "────────────────────────────

"
	dialog.dialog_text = lines



func _show_cashbox_achiques(cashbox_id: int, cashbox_title: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Achiques · " + cashbox_title
	dialog.ok_button_text = "Cerrar"
	dialog.dialog_text = "Consultando achiques..."
	dialog.min_size = Vector2i(650, 520)
	add_child(dialog)
	dialog.popup_centered(Vector2i(700, 560))
	var response: Dictionary = await BackendClient.get_achiques_caja(cashbox_id)
	if not is_instance_valid(dialog):
		return
	if not response.get("ok", false):
		dialog.dialog_text = _error_text(response, "No se pudieron cargar los achiques.")
		return
	var records: Variant = response.get("data", [])
	if records is Dictionary and records.has("results"):
		records = records.get("results", [])
	if not records is Array:
		dialog.dialog_text = "El servidor devolvió un formato inesperado."
		return
	if records.is_empty():
		dialog.dialog_text = "Esta caja no tiene achiques registrados."
		return
	var lines := "Achiques registrados: %d\\n\\n" % records.size()
	var total := 0.0
	for record: Variant in records:
		if not record is Dictionary:
			continue
		var amount := float(record.get("monto", 0))
		total += amount
		lines += "ACHIQUE #%s · SESIÓN #%s\\n" % [str(record.get("id", "—")), str(record.get("sesion_id", "—"))]
		lines += "Fecha: %s\\nUsuario: %s\\nMonto: $ %s\\nMotivo: %s\\n" % [
			str(record.get("fecha", "No disponible")),
			str(record.get("usuario", "Usuario")),
			_money_text(amount),
			str(record.get("motivo", "Sin motivo"))
		]
		lines += "────────────────────────────\\n\\n"
	lines += "TOTAL RETIRADO: $ %s" % _money_text(total)
	dialog.dialog_text = lines
func _money_text(value: Variant) -> String:
	return "%.2f" % float(value)

func _record_title(item: Dictionary) -> String:
	match resource_type:
		"users": return str(item.get("username", "Usuario"))
		"offices": return str(item.get("nombre", "Sucursal"))
		"cashboxes": return "Caja #%d · %s" % [int(item.get("id", 0)), str(item.get("nombre", ""))]
	return "Registro"

func _record_subtitle(item: Dictionary) -> String:
	match resource_type:
		"users": return str(item.get("email", ""))
		"offices": return str(item.get("domicilio", ""))
		"cashboxes": return "Sucursal ID: %s" % str(item.get("sucursal", ""))
	return ""

func _record_extra(item: Dictionary) -> String:
	match resource_type:
		"users": return "Rol: %s\nId: %s" % [str(item.get("role", "")), str(int(item.get("id", 0)))]
		"offices": return "Razón social: %s\nId: %s" % [str(item.get("razon_social", "")), str(int(item.get("id", 0)))]
		"cashboxes":
			var cashier := str(item.get("cajero_nombre", ""))
			var cashier_id := str(item.get("cajero", ""))
			var cashier_text := "Sin asignar" if cashier_id.is_empty() or cashier_id == "null" else cashier_id
			if not cashier.is_empty():
				cashier_text += " (%s)" % cashier
			return "Cajero: %s · %s–%s" % [cashier_text, str(item.get("hora_apertura", "")), str(item.get("hora_cierre", ""))]
	return ""

func _edit_record(id: int) -> void:
	get_tree().set_meta("admin_record_id", id)
	get_tree().change_scene_to_file(form_scene)

func _confirm_delete(id: int, title: String) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = "¿Eliminar %s?" % title
	dialog.ok_button_text = "Eliminar"
	dialog.cancel_button_text = "Cancelar"
	add_child(dialog)
	dialog.confirmed.connect(_delete_record.bind(id))
	dialog.canceled.connect(dialog.queue_free)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.popup_centered()

func _delete_record(id: int) -> void:
	var response: Dictionary = {}
	match resource_type:
		"users": response = await BackendClient.eliminar_usuario(id)
		"offices": response = await BackendClient.eliminar_sucursal(id)
		"cashboxes": response = await BackendClient.eliminar_caja(id)
	if response.get("ok", false):
		status_label.text = "Registro eliminado."
	else:
		status_label.text = _error_text(response, "No se pudo eliminar el registro.")
	await _load_records()

func _clear_rows() -> void:
	for child in rows_container.get_children():
		child.queue_free()

func _plural_name() -> String:
	match resource_type:
		"users": return "Usuarios"
		"offices": return "Sucursales"
		"cashboxes": return "Cajas"
	return "Registros"

func _empty_text() -> String:
	match resource_type:
		"users": return "No hay usuarios registrados."
		"offices": return "No hay sucursales registradas."
		"cashboxes": return "No hay cajas registradas."
	return "No hay registros."

func _error_text(response: Dictionary, fallback: String) -> String:
	var detail := str(response.get("error", ""))
	if detail.is_empty():
		var data: Variant = response.get("data", {})
		if data is Dictionary:
			detail = str(data.get("detail", data.get("error", data.get("message", ""))))
	if detail.is_empty():
		detail = fallback
	return "%s (HTTP %s)" % [detail, str(response.get("status", "?"))]

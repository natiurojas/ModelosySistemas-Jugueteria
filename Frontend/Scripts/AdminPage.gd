extends Control

const USERS_SCENE := "uid://dw5nm3jihqwq2"
const OFFICES_SCENE := "res://Scenes/AdminOfficesPage.tscn"
const CASHBOXES_SCENE := "res://Scenes/AdminCashboxesPage.tscn"

var report_date: LineEdit
var report_status: Label
var report_values: VBoxContainer

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#FFFDF8")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	root.position.y = 120
	var center := VBoxContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 14)
	center.add_theme_constant_override("margin_left", 32)
	center.add_theme_constant_override("margin_right", 32)
	center.add_theme_constant_override("margin_top", 28)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	scroll.add_child(center)
	var heading := Label.new()
	heading.text = "Panel de administración"
	heading.add_theme_color_override("font_color", Color("#27344A"))
	heading.add_theme_font_size_override("font_size", 24)
	center.add_child(heading)
	var description := Label.new()
	description.text = "Seleccioná qué parte del sistema querés administrar."
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_color_override("font_color", Color("#657084"))
	description.add_theme_font_size_override("font_size", 15)
	center.add_child(description)
	_add_menu_button(center, "Administrar Usuarios", USERS_SCENE)
	_add_menu_button(center, "Sucursal", OFFICES_SCENE)
	_add_menu_button(center, "Administrar Cajas", CASHBOXES_SCENE)
	_build_daily_reports(center)

func _add_menu_button(parent: VBoxContainer, caption: String, scene_path: String) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 54
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_font_size_override("font_size", 17)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#F1859D")
	normal.set_corner_radius_all(9)
	var hover := normal.duplicate()
	hover.bg_color = Color("#BA375F")
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.pressed.connect(func(): get_tree().change_scene_to_file(scene_path))
	parent.add_child(button)


func _build_daily_reports(parent: VBoxContainer) -> void:
	var separator := HSeparator.new()
	parent.add_child(separator)
	var title := Label.new()
	title.text = "Estadísticas de ventas"
	title.add_theme_color_override("font_color", Color("#27344A"))
	title.add_theme_font_size_override("font_size", 20)
	parent.add_child(title)
	var help := Label.new()
	help.text = "Consultá la recaudación y la ganancia estimada de una fecha."
	help.add_theme_color_override("font_color", Color("#657084"))
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(help)
	var date_row := HBoxContainer.new()
	parent.add_child(date_row)
	report_date = LineEdit.new()
	report_date.placeholder_text = "AAAA-MM-DD"
	report_date.text = Time.get_date_string_from_system()
	report_date.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	date_row.add_child(report_date)
	var query_button := Button.new()
	query_button.text = "Consultar día"
	query_button.custom_minimum_size.y = 44
	query_button.pressed.connect(_load_daily_reports)
	date_row.add_child(query_button)
	report_status = Label.new()
	report_status.text = ""
	report_status.add_theme_color_override("font_color", Color("#657084"))
	parent.add_child(report_status)
	report_values = VBoxContainer.new()
	report_values.add_theme_constant_override("separation", 6)
	parent.add_child(report_values)

func _load_daily_reports() -> void:
	var date_value := report_date.text.strip_edges()
	if date_value.length() != 10 or date_value.substr(4, 1) != "-" or date_value.substr(7, 1) != "-" or not date_value.replace("-", "").is_valid_int():
		report_status.text = "Ingresá una fecha válida con formato AAAA-MM-DD."
		return
	report_status.text = "Consultando informes..."
	for child in report_values.get_children():
		child.queue_free()
	var revenue_response: Dictionary = await BackendClient.get_reporte_recaudacion(date_value)
	var profit_response: Dictionary = await BackendClient.get_reporte_ganancia(date_value)
	if not revenue_response.get("ok", false) or not profit_response.get("ok", false):
		var error_text := str(revenue_response.get("error", profit_response.get("error", "No se pudieron consultar los informes.")))
		report_status.text = error_text
		return
	var revenue: Dictionary = revenue_response.get("data", {})
	var profit: Dictionary = profit_response.get("data", {})
	var revenue_label := Label.new()
	revenue_label.text = "Recaudación del día: $ %s · Ventas: %s" % ["%.2f" % float(revenue.get("recaudacion", 0)), str(revenue.get("ventas", 0))]
	revenue_label.add_theme_color_override("font_color", Color("#27344A"))
	report_values.add_child(revenue_label)
	var profit_label := Label.new()
	profit_label.text = "Ganancia estimada: $ %.2f" % float(profit.get("ganancia_estimada", 0))
	profit_label.add_theme_color_override("font_color", Color("#3A9D78"))
	report_values.add_child(profit_label)
	report_status.text = "Informes correspondientes al %s." % date_value

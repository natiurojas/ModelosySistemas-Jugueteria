
extends ControlCSS

const BG := Color("#FFFDF8")
const NAVY := Color("#27344A")
const MUTED := Color("#657084")
const PINK := Color("#F1859D")
const WHITE := Color("#FFFFFF")
const GREEN := Color("#3A9D78")
const RED := Color("#C75A65")

@onready var Monto: PanelCSS = %Monto
@onready var MontoTxt: LineEdit = %MontoTxt
@onready var SaveBtn: ButtonCSS = %SaveBtn
@onready var CancelBtn: ButtonCSS = %CancelBtn

var _content: VBoxContainer
var _status: Label
var _loading := false
var current_box: Dictionary = {}
var _reports_dialog: AcceptDialog

func _ready() -> void:
	super._ready()
	_build_ui()
	Monto.visible = false
	if Monto.get_parent() == self:
		remove_child(Monto)
	add_child(Monto)
	await _load_boxes()

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	move_child(bg, 0)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for key in ["margin_left", "margin_right"]: margin.add_theme_constant_override(key, 34)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 18)
	margin.add_child(page)
	var header := HBoxContainer.new()
	page.add_child(header)
	var title := Label.new()
	title.text = "Mis cajas"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", NAVY)
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var refresh := _button("Actualizar", NAVY)
	refresh.pressed.connect(_load_boxes)
	header.add_child(refresh)
	var subtitle := Label.new()
	subtitle.text = "Abrí una caja asignada para comenzar a facturar."
	subtitle.add_theme_font_size_override("font_size", 17)
	subtitle.add_theme_color_override("font_color", MUTED)
	page.add_child(subtitle)
	_status = Label.new()
	_status.add_theme_color_override("font_color", RED)
	page.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 14)
	scroll.add_child(_content)
	_reports_dialog = AcceptDialog.new()
	_reports_dialog.title = "Informes de cierre"
	_reports_dialog.dialog_text = ""
	_reports_dialog.min_size = Vector2i(680, 460)
	add_child(_reports_dialog)

func _load_boxes() -> void:
	if _loading: return
	_loading = true
	_status.text = "Cargando cajas..."
	for child in _content.get_children(): child.queue_free()
	var response: Dictionary = await BackendClient.get_cajas_cajero()
	_loading = false
	if not response.get("ok", false):
		_status.text = str(response.get("error", "No se pudieron cargar las cajas."))
		return
	var boxes: Variant = response.get("data", [])
	if not boxes is Array or boxes.is_empty():
		_status.text = "No tenés cajas asignadas. Pedile al administrador que te asigne una."
		return
	_status.text = ""
	for box: Variant in boxes:
		if box is Dictionary: _add_box_card(box)

func _add_box_card(box: Dictionary) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_card(card)
	_content.add_child(card)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	card.add_child(outer)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	outer.add_child(row)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var name_label := Label.new()
	name_label.text = str(box.get("nombre", "Caja"))
	name_label.add_theme_font_size_override("font_size", 23)
	name_label.add_theme_color_override("font_color", NAVY)
	info.add_child(name_label)
	var branch := Label.new()
	branch.text = str(box.get("sucursal", "Sucursal"))
	branch.add_theme_color_override("font_color", MUTED)
	info.add_child(branch)
	var hours := Label.new()
	hours.text = "Horario: %s - %s" % [str(box.get("hora_apertura", "09:00")).substr(0, 5), str(box.get("hora_cierre", "18:00")).substr(0, 5)]
	hours.add_theme_color_override("font_color", MUTED)
	info.add_child(hours)
	var is_open := str(box.get("estado", "cerrada")) == "abierta"
	var state := Label.new()
	state.text = "ABIERTA" if is_open else "CERRADA"
	state.add_theme_color_override("font_color", GREEN if is_open else MUTED)
	state.add_theme_font_size_override("font_size", 15)
	row.add_child(state)
	var action := _button("Continuar" if is_open else "Abrir caja", GREEN if is_open else PINK)
	action.pressed.connect(mostrar_monto.bind(box))
	row.add_child(action)
	var reports_row := HBoxContainer.new()
	reports_row.alignment = BoxContainer.ALIGNMENT_END
	outer.add_child(reports_row)
	var reports := _button("Ver Informes de Cierre", NAVY)
	reports.custom_minimum_size.x = 220
	reports.pressed.connect(_show_close_reports.bind(box))
	reports_row.add_child(reports)

func mostrar_monto(box: Dictionary) -> void:
	if not current_box.is_empty(): return
	# Una caja abierta ya tiene su monto inicial registrado: solo recuperamos
	# la sesión existente y continuamos, sin volver a pedir el importe.
	if str(box.get("estado", "cerrada")).to_lower() == "abierta":
		_status.text = ""
		await _open_box(box, 0.0)
		return
	current_box = box
	MontoTxt.text = ""
	Monto.get_node("AnimationPlayer").play("show")

func _on_save_btn_pressed() -> void:
	if current_box.is_empty(): return
	var amount := _parse_money(MontoTxt.text)
	if amount < 0:
		_status.text = "Ingresá un monto inicial válido y no negativo."
		return
	await _open_box(current_box, amount)

func _on_cancel_btn_pressed() -> void:
	current_box.clear()
	Monto.get_node("AnimationPlayer").play("quit")

func _open_box(box: Dictionary, opening_amount: float) -> void:
	_status.text = "Preparando caja..."
	var box_id := int(box.get("id", 0))
	var response: Dictionary = await BackendClient.abrir_caja_cajero(box_id, opening_amount)
	var data: Variant = response.get("data", {})
	if not response.get("ok", false) and int(response.get("status", 0)) != 409:
		_status.text = str(response.get("error", "No se pudo abrir la caja."))
		return
	if not data is Dictionary or not data.has("sesion_id"):
		_status.text = str(data.get("detail", "El backend no devolvió los datos de la sesión.")) if data is Dictionary else "El backend no devolvió los datos de la sesión."
		return
	var session := {
		"caja_id": box_id,
		"caja_nombre": str(box.get("nombre", "Caja")),
		"sucursal": str(box.get("sucursal", "")),
		"sesion_id": int(data.get("sesion_id", 0)),
		"scanner_token": str(data.get("scanner_token", "")),
		"monto_inicial": float(data.get("monto_inicial", opening_amount))
	}
	get_tree().set_meta("box_session", session)
	var packed := load("res://Scenes/BoxInvoicePage.tscn") as PackedScene
	if packed == null:
		_status.text = "No se encontró res://Scenes/BoxInvoicePage.tscn."
		return
	get_tree().change_scene_to_packed(packed)

func _show_close_reports(box: Dictionary) -> void:
	_status.text = "Consultando informes..."
	var response: Dictionary = await BackendClient.get_informes_cierre_caja(int(box.get("id", 0)))
	if not response.get("ok", false):
		_status.text = str(response.get("error", "No se pudieron cargar los informes."))
		return
	var reports: Variant = response.get("data", [])
	var lines := PackedStringArray()
	lines.append("Caja: %s" % str(box.get("nombre", "Caja")))
	lines.append("")
	if not reports is Array or reports.is_empty():
		lines.append("Esta caja todavía no tiene informes de cierre.")
	else:
		for report: Variant in reports:
			if not report is Dictionary: continue
			lines.append("CIERRE #%s · %s" % [str(report.get("id", "")), str(report.get("fecha", ""))])
			lines.append("Número de caja: %s · Sesión: %s" % [str(report.get("numero_caja", box.get("id", ""))), str(report.get("sesion_id", ""))])
			lines.append("Ventas en efectivo: $ %s" % _money(float(report.get("ventas_efectivo", 0))))
			lines.append("Ventas digitales: $ %s" % _money(float(report.get("ventas_digital", 0))))
			lines.append("Ventas en voucher: $ %s" % _money(float(report.get("ventas_voucher", 0))))
			lines.append("Efectivo inicial: $ %s" % _money(float(report.get("efectivo_inicial", 0))))
			lines.append("Achiques: $ %s" % _money(float(report.get("achiques", 0))))
			lines.append("Efectivo esperado: $ %s" % _money(float(report.get("efectivo_esperado", 0))))
			lines.append("Efectivo declarado: $ %s" % _money(float(report.get("efectivo_declarado", 0))))
			lines.append("Diferencia: $ %s" % _money(float(report.get("diferencia", 0))))
			lines.append("----------------------------------------")
	_reports_dialog.dialog_text = "\n".join(lines)
	_reports_dialog.popup_centered()
	_status.text = ""

func _parse_money(value: String) -> float:
	var normalized := value.strip_edges().replace(",", ".")
	if normalized.is_empty(): return 0.0
	if not normalized.is_valid_float(): return -1.0
	return snappedf(float(normalized), 0.01)
func _money(value: float) -> String: return "%0.2f" % value
func _label(text_value: String, size: int = 15, color: Color = NAVY) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
func _style_card(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = WHITE
	style.border_color = Color("#E9E5DF")
	style.set_border_width_all(1)
	style.set_corner_radius_all(16)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", style)
func _button(caption: String, color: Color) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(150, 48)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", WHITE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 14
	normal.content_margin_right = 14
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate()
	hover.bg_color = color.darkened(0.1)
	button.add_theme_stylebox_override("hover", hover)
	return button

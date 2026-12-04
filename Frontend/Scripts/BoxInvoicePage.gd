@tool
extends ControlCSS

const BG := Color("#FFFDF8")
const NAVY := Color("#27344A")
const MUTED := Color("#657084")
const PINK := Color("#F1859D")
const WHITE := Color("#FFFFFF")
const GREEN := Color("#3A9D78")
const RED := Color("#C75A65")

var session: Dictionary = {}
var cart: Dictionary = {}
var products_by_id: Dictionary = {}
var search_results: VBoxContainer
var cart_rows: VBoxContainer
var total_label: Label
var status_label: Label
var search_input: LineEdit
var payment_amount_input: LineEdit
var voucher_code_input: LineEdit
var voucher_status_label: Label
var voucher_row: HBoxContainer
var payment_amount_column: VBoxContainer
var payment_buttons: Dictionary = {}
var voucher_button: Button
var selected_payment_method := "efectivo"
var voucher_applied := false
var voucher_balance := 0.0
var voucher_code := ""
var voucher_applied_amount := 0.0
var qr_node: QRCodeRect
var poll_timer: Timer
var _busy := false
var scanner_state_label: Label

# Controles de diálogos (creación dinámica, sin depender de nodos de escena).
var _voucher_amount_field: LineEdit
var _voucher_method_option: OptionButton
var _achique_amount_field: LineEdit
var _achique_reason_field: LineEdit
var _close_cash_field: LineEdit
var _credit_invoice_field: LineEdit
var _credit_reason_field: LineEdit

var scanner_state := 0 # 0 desconectado, 1 conectado, 2 escaneando
var scanner_last_seen := 0.0
var scanner_timeout := 10.0

func _ready() -> void:
	if get_tree().has_meta("box_session"):
		session = get_tree().get_meta("box_session")
	_build_ui()
	if session.is_empty():
		_set_status("No se encontró una sesión de caja.", true)
		return
	_update_qr()
	poll_timer = Timer.new()
	poll_timer.wait_time = 1.0
	poll_timer.timeout.connect(_poll_scanner)
	add_child(poll_timer)
	poll_timer.start()
	_render_cart()
	_update_totals()

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	move_child(bg, 0)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var header := HBoxContainer.new()
	page.add_child(header)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	var title := _label("Facturación · %s" % str(session.get("caja_nombre", "Caja")), 29, NAVY)
	heading.add_child(title)
	heading.add_child(_label(str(session.get("sucursal", "")), 14, MUTED))
	var home_button := _button("Volver al inicio", NAVY)
	home_button.pressed.connect(_return_to_admin_home)
	header.add_child(home_button)
	var credit_button := _button("Anular venta", NAVY)
	credit_button.pressed.connect(_show_credit_dialog)
	header.add_child(credit_button)
	var close_button := _button("Cerrar caja", RED)
	close_button.pressed.connect(_show_close_dialog)
	header.add_child(close_button)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 14)
	page.add_child(columns)
	var left := PanelContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 2.2
	_style_panel(left)
	columns.add_child(left)
	var left_box := VBoxContainer.new()
	left_box.add_theme_constant_override("separation", 10)
	left.add_child(left_box)
	left_box.add_child(_label("Buscar productos", 20, NAVY))
	var search_row := HBoxContainer.new()
	left_box.add_child(search_row)
	search_input = LineEdit.new()
	search_input.placeholder_text = "Nombre, código o código de barras..."
	search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_input.custom_minimum_size.y = 44
	search_input.text_submitted.connect(_search_products)
	search_row.add_child(search_input)
	var search_button := _button("Buscar", NAVY)
	search_button.pressed.connect(_search_products.bind(""))
	search_row.add_child(search_button)
	var results_scroll := ScrollContainer.new()
	results_scroll.custom_minimum_size.y = 135
	results_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_box.add_child(results_scroll)
	search_results = VBoxContainer.new()
	search_results.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	results_scroll.add_child(search_results)
	left_box.add_child(HSeparator.new())
	left_box.add_child(_label("Factura actual", 20, NAVY))
	var cart_scroll := ScrollContainer.new()
	cart_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cart_scroll.custom_minimum_size.y = 170
	left_box.add_child(cart_scroll)
	cart_rows = VBoxContainer.new()
	cart_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cart_rows.add_theme_constant_override("separation", 7)
	cart_scroll.add_child(cart_rows)
	var total_row := HBoxContainer.new()
	left_box.add_child(total_row)
	total_row.add_child(_label("TOTAL", 19, NAVY))
	var total_spacer := Control.new()
	total_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	total_row.add_child(total_spacer)
	total_label = _label("$ 0,00", 25, NAVY)
	total_row.add_child(total_label)

	var right := PanelContainer.new()
	right.custom_minimum_size.x = 290
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style_panel(right)
	columns.add_child(right)
	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 10)
	right.add_child(right_box)
	right_box.add_child(_label("Lector desde el celular", 19, NAVY))
	var qr_help := _label("Escaneá este QR desde la app móvil para vincular el lector.", 13, MUTED)
	qr_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(qr_help)
	qr_node = $QRCodeRect
	remove_child(qr_node)
	right_box.add_child(qr_node)
	var qr_note := _label("La app móvil debe enviar el código leído al endpoint incluido en el QR, con la sesión autenticada.", 12, MUTED)
	qr_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(qr_note)
	scanner_state_label = _label("Lector desconectado", 13, RED)
	right_box.add_child(scanner_state_label)

	_build_payment_panel(page)
	var footer := HBoxContainer.new()
	page.add_child(footer)
	status_label = _label("", 14, RED)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(status_label)
	var finish := _button("Finalizar factura", GREEN)
	finish.pressed.connect(_finish_invoice)
	footer.add_child(finish)

func _return_to_admin_home() -> void:
	# No se cierra la caja ni se borra box_session: la sesión sigue activa en backend.
	var home = load("res://Scenes/Home.tscn").instantiate()
	home.current_screen = "admin"
	get_tree().change_scene_to_node(home)

func _build_payment_panel(page: VBoxContainer) -> void:
	var panel := PanelContainer.new()
	_style_panel(panel)
	page.add_child(panel)
	var payment := VBoxContainer.new()
	payment.add_theme_constant_override("separation", 8)
	panel.add_child(payment)
	var payment_row := HBoxContainer.new()
	payment_row.add_theme_constant_override("separation", 8)
	payment.add_child(payment_row)
	payment_row.add_child(_label("Medio de pago", 17, NAVY))
	for method in ["efectivo", "tarjeta", "transferencia"]:
		var caption = method.capitalize()
		var color := GREEN if method == "efectivo" else NAVY
		var button := _button(caption, color)
		button.toggle_mode = true
		button.button_pressed = method == selected_payment_method
		button.custom_minimum_size.x = 112
		button.pressed.connect(_select_payment_method.bind(method))
		payment_buttons[method] = button
		payment_row.add_child(button)
	voucher_button = _button("Voucher", PINK)
	voucher_button.toggle_mode = true
	voucher_button.pressed.connect(_toggle_voucher)
	payment_row.add_child(voucher_button)
	payment_amount_column = VBoxContainer.new()
	payment.add_child(payment_amount_column)
	payment_amount_column.add_child(_label("Importe a pagar con %s" % selected_payment_method.capitalize(), 13, MUTED))
	payment_amount_input = _money_input("0,00")
	payment_amount_column.add_child(payment_amount_input)
	voucher_row = HBoxContainer.new()
	voucher_row.visible = false
	payment.add_child(voucher_row)
	voucher_code_input = _money_input("Código de voucher")
	voucher_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	voucher_row.add_child(voucher_code_input)
	var apply := _button("Aplicar", NAVY)
	apply.text = "Aplicar el voucher"
	apply.custom_minimum_size.x = 155
	apply.pressed.connect(_apply_voucher)
	voucher_row.add_child(apply)
	voucher_status_label = _label("", 12, MUTED)
	payment.add_child(voucher_status_label)
	var actions := HBoxContainer.new()
	payment.add_child(actions)
	var create_voucher := _button("Crear Voucher", PINK)
	create_voucher.pressed.connect(_show_create_voucher_dialog)
	actions.add_child(create_voucher)
	var achique := _button("Hacer achique", NAVY)
	achique.pressed.connect(_show_achique_dialog)
	actions.add_child(achique)
	var help := _label("Elegí un medio principal. El voucher puede combinarse con ese medio; si su valor supera la compra, el excedente se pierde.", 11, MUTED)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	payment.add_child(help)

func _select_payment_method(method: String) -> void:
	selected_payment_method = method
	for key in payment_buttons:
		var method_button: Button = payment_buttons[key]
		method_button.button_pressed = key == method
	payment_amount_column.get_child(0).text = "Importe a pagar con %s" % method.capitalize()
	_refresh_payment_amount()

func _toggle_voucher() -> void:
	voucher_row.visible = voucher_button.button_pressed
	if not voucher_button.button_pressed:
		voucher_applied = false
		voucher_balance = 0.0
		voucher_applied_amount = 0.0
		voucher_code = ""
		voucher_status_label.text = ""
	_refresh_payment_amount()

func _apply_voucher() -> void:
	var code := voucher_code_input.text.strip_edges().to_upper()
	if code.is_empty():
		_set_status("Ingresá el código del voucher.", true)
		return
	_set_status("Validando voucher...")
	var response: Dictionary = await BackendClient.validar_voucher_cajero(code)
	if not response.get("ok", false):
		voucher_applied = false
		voucher_status_label.text = str(response.get("error", "No se pudo validar el voucher."))
		voucher_status_label.add_theme_color_override("font_color", RED)
		_set_status(voucher_status_label.text, true)
		return
	var data: Dictionary = response.get("data", {})
	voucher_code = str(data.get("codigo", code))
	voucher_balance = float(data.get("saldo", data.get("monto", 0)))
	voucher_applied = voucher_balance > 0.0
	if not voucher_applied:
		_set_status("El voucher no tiene saldo disponible.", true)
		return
	voucher_status_label.text = "Voucher válido · Saldo: $ %s" % _money(voucher_balance)
	voucher_status_label.add_theme_color_override("font_color", GREEN)
	_refresh_payment_amount()
	_set_status("Voucher aplicado. Se consumirá al confirmar la factura.", false)

func _refresh_payment_amount() -> void:
	if not is_instance_valid(payment_amount_input): return
	voucher_applied_amount = minf(voucher_balance, _cart_total()) if voucher_applied else 0.0
	var remainder := maxf(_cart_total() - voucher_applied_amount, 0.0)
	payment_amount_input.text = _money(remainder)

# PRODUCTOS / CARRITO ---------------------------------------------------
func _search_products(_submitted: String = "") -> void:
	var query := search_input.text.strip_edges()
	if query.is_empty(): return
	_set_status("Buscando productos...")
	var response: Dictionary = await BackendClient.get_productos(query, 30, 0)
	if not response.get("ok", false):
		_set_status(str(response.get("error", "No se pudo buscar.")), true)
		return
	for child in search_results.get_children(): child.queue_free()
	var products: Variant = response.get("data", [])
	if not products is Array or products.is_empty():
		search_results.add_child(_label("No se encontraron productos.", 14, MUTED))
		return
	for product: Variant in products:
		if not product is Dictionary: continue
		products_by_id[int(product.get("id", 0))] = product
		var row := HBoxContainer.new()
		search_results.add_child(row)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		details.add_child(_label(str(product.get("nombre", product.get("descripcion", "Producto"))), 15, NAVY))
		details.add_child(_label("$ %s · Stock: %s" % [_money(float(product.get("precio", 0))), str(product.get("stock", 0))], 12, MUTED))
		var add := _button("Añadir", PINK)
		add.custom_minimum_size.x = 90
		add.pressed.connect(_add_product.bind(product))
		row.add_child(add)

func _add_product(product: Dictionary) -> void:
	var product_id := int(product.get("id", 0))
	if product_id <= 0: return
	# El backend ya conserva costo y porcentajes; el POS calcula el mismo precio
	# final al agregarlo para que el importe de la factura sea transparente.
	var cost := float(product.get("precio_costo", 0))
	var profit := float(product.get("ganancia_porcentual", 0))
	var vat := float(product.get("iva", 0))
	if cost > 0:
		product["precio"] = snappedf(cost * (1.0 + profit / 100.0) * (1.0 + vat / 100.0), 0.01)
	else:
		product["precio"] = float(product.get("precio", product.get("precio_final", 0)))
	if cart.has(product_id):
		cart[product_id]["quantity"] = int(cart[product_id].get("quantity", 1)) + 1
	else:
		var item := product.duplicate(true)
		item["quantity"] = 1
		cart[product_id] = item
	_render_cart()
	_update_totals()

func _render_cart() -> void:
	for child in cart_rows.get_children(): child.queue_free()
	if cart.is_empty():
		cart_rows.add_child(_label("Todavía no agregaste productos.", 14, MUTED))
		return
	for product_id in cart.keys():
		var item: Dictionary = cart[product_id]
		var row := HBoxContainer.new()
		cart_rows.add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(_label(str(item.get("nombre", "Producto")), 14, NAVY))
		info.add_child(_label("$ %s c/u" % _money(float(item.get("precio", 0))), 12, MUTED))
		var quantity := SpinBox.new()
		quantity.min_value = 1
		quantity.max_value = 999
		quantity.step = 1
		quantity.value = int(item.get("quantity", 1))
		quantity.custom_minimum_size.x = 90
		quantity.value_changed.connect(_change_quantity.bind(int(product_id)))
		row.add_child(quantity)
		var remove := _button("Quitar", RED)
		remove.custom_minimum_size.x = 82
		remove.pressed.connect(_remove_product.bind(int(product_id)))
		row.add_child(remove)

func _change_quantity(value: float, product_id: int) -> void:
	if cart.has(product_id):
		cart[product_id]["quantity"] = int(value)
		_update_totals()
func _remove_product(product_id: int) -> void:
	cart.erase(product_id)
	_render_cart()
	_update_totals()
func _update_totals() -> void:
	if is_instance_valid(total_label): total_label.text = "$ " + _money(_cart_total())
	_refresh_payment_amount()
func _cart_total() -> float:
	var total := 0.0
	for product_id in cart:
		var item: Dictionary = cart[product_id]
		total += float(item.get("precio", 0)) * int(item.get("quantity", 1))
	return snappedf(total, 0.01)

func _finish_invoice() -> void:
	if _busy: return
	if cart.is_empty():
		_set_status("Agregá al menos un producto.", true)
		return
	var items: Array = []
	for product_id in cart:
		items.append({"productId": int(product_id), "quantity": int(cart[product_id].get("quantity", 1))})
	var amount := _parse_money(payment_amount_input.text)
	var total := _cart_total()
	var applied_voucher := voucher_applied_amount if voucher_applied else 0.0
	if amount < 0 or absf(amount + applied_voucher - total) > 0.009:
		_set_status("El importe del medio seleccionado más el voucher debe sumar $ %s." % _money(total), true)
		return
	if voucher_button.button_pressed and not voucher_applied:
		_set_status("Validá el código del voucher antes de finalizar.", true)
		return
	var payment := {"efectivo": 0.0, "tarjeta": 0.0, "transferencia": 0.0, "voucher": applied_voucher, "voucher_code": voucher_code if voucher_applied else ""}
	payment[selected_payment_method] = amount
	_busy = true
	_set_status("Registrando factura...")
	var response: Dictionary = await BackendClient.crear_venta_cajero(
		int(session.get("caja_id", 0)), int(session.get("sesion_id", 0)), items, payment
	)
	_busy = false
	if not response.get("ok", false):
		_set_status(str(response.get("error", "No se pudo registrar la factura.")), true)
		return
	var data: Dictionary = response.get("data", {})
	_set_status("Factura #%s registrada correctamente." % str(data.get("id", "")), false)
	cart.clear()
	voucher_applied = false
	voucher_balance = 0.0
	voucher_applied_amount = 0.0
	voucher_code = ""
	voucher_code_input.text = ""
	voucher_button.button_pressed = false
	voucher_row.visible = false
	voucher_status_label.text = ""
	_render_cart()
	_update_totals()

# CREAR VOUCHER / ACHIQUE / ANULACIÓN / CIERRE --------------------------
func _show_create_voucher_dialog() -> void:
	var win := _new_form_window("Crear Voucher", Vector2i(420, 260))
	var box := _dialog_body(win)
	box.add_child(_label("Monto precargado", 14, NAVY))
	_voucher_amount_field = _money_input("Ej. 5000,00")
	box.add_child(_voucher_amount_field)
	box.add_child(_label("Medio con el que se paga", 14, NAVY))
	_voucher_method_option = OptionButton.new()
	_voucher_method_option.add_item("Efectivo", 0)
	_voucher_method_option.add_item("Transferencia", 1)
	_voucher_method_option.add_item("Tarjeta", 2)
	_voucher_method_option.select(0)
	box.add_child(_voucher_method_option)
	var submit := _button("Crear voucher", GREEN)
	submit.pressed.connect(_submit_create_voucher)
	box.add_child(submit)
	win.popup_centered()
	_voucher_amount_field.grab_focus()

func _submit_create_voucher() -> void:
	var amount := _parse_money(_voucher_amount_field.text)
	if amount <= 0:
		_set_status("El monto del voucher debe ser mayor a cero.", true)
		return
	var methods := ["efectivo", "transferencia", "tarjeta"]
	var method = methods[_voucher_method_option.selected]
	var response: Dictionary = await BackendClient.crear_voucher_cajero(amount, method)
	if not response.get("ok", false):
		_set_status(str(response.get("error", "No se pudo crear el voucher.")), true)
		return
	var data: Dictionary = response.get("data", {})
	_set_status("Voucher creado exitosamente. Código: %s" % str(data.get("codigo", "")), false)
	_show_message("Voucher creado", "Se creó correctamente.\nCódigo: %s\nMonto: $ %s" % [str(data.get("codigo", "")), _money(float(data.get("monto", amount)))])

func _show_achique_dialog() -> void:
	var win := _new_form_window("Registrar achique", Vector2i(430, 270))
	var box := _dialog_body(win)
	box.add_child(_label("Monto a retirar", 14, NAVY))
	_achique_amount_field = _money_input("Monto")
	box.add_child(_achique_amount_field)
	box.add_child(_label("Motivo del achique", 14, NAVY))
	_achique_reason_field = LineEdit.new()
	_achique_reason_field.placeholder_text = "Motivo obligatorio"
	_achique_reason_field.custom_minimum_size.y = 40
	box.add_child(_achique_reason_field)
	var submit := _button("Registrar achique", RED)
	submit.pressed.connect(_submit_achique)
	box.add_child(submit)
	win.popup_centered()

func _submit_achique() -> void:
	var amount := _parse_money(_achique_amount_field.text)
	var reason := _achique_reason_field.text.strip_edges()
	if amount <= 0 or reason.is_empty():
		_set_status("Ingresá un monto positivo y el motivo del achique.", true)
		return
	var response: Dictionary = await BackendClient.crear_achique_cajero(int(session.get("caja_id", 0)), int(session.get("sesion_id", 0)), amount, reason)
	if not response.get("ok", false):
		_set_status(str(response.get("error", "No se pudo registrar el achique.")), true)
		return
	_set_status("Achique registrado: $ %s." % _money(amount), false)
	_show_message("Achique registrado", "Se registró un retiro de $ %s.\nMotivo: %s" % [_money(amount), reason])

func _show_close_dialog() -> void:
	var win := _new_form_window("Cierre y arqueo de caja", Vector2i(440, 230))
	var box := _dialog_body(win)
	box.add_child(_label("Declaración del efectivo físico presente en la caja", 14, NAVY))
	_close_cash_field = _money_input("Efectivo contado")
	box.add_child(_close_cash_field)
	box.add_child(_label("El sistema comparará el importe con el efectivo esperado. Se admite una diferencia máxima de $3000.", 12, MUTED))
	var submit := _button("Confirmar cierre", RED)
	submit.pressed.connect(_submit_close_box)
	box.add_child(submit)
	win.popup_centered()

func _submit_close_box() -> void:
	if _busy: return
	var declared := _parse_money(_close_cash_field.text)
	if declared < 0:
		_set_status("Ingresá un importe de efectivo válido y no negativo.", true)
		return
	_busy = true
	_set_status("Calculando cierre de caja...")
	var response: Dictionary = await BackendClient.cerrar_caja_con_arqueo(int(session.get("caja_id", 0)), int(session.get("sesion_id", 0)), declared)
	_busy = false
	if not response.get("ok", false):
		var data: Variant = response.get("data", {})
		var detail := str(response.get("error", "No se pudo cerrar la caja."))
		if data is Dictionary and data.has("efectivo_esperado"):
			detail += "\nEfectivo esperado: $ %s · Declarado: $ %s · Diferencia: $ %s" % [_money(float(data.get("efectivo_esperado", 0))), _money(float(data.get("efectivo_declarado", declared))), _money(float(data.get("diferencia", 0)))]
		_set_status(detail, true)
		return
	var data: Dictionary = response.get("data", {})
	_show_message("Caja cerrada", "Cierre registrado correctamente.\nEfectivo esperado: $ %s\nEfectivo declarado: $ %s\nDiferencia: $ %s\n\nEl informe quedó guardado." % [_money(float(data.get("efectivo_esperado", 0))), _money(float(data.get("efectivo_declarado", declared))), _money(float(data.get("diferencia", 0)))])
	get_tree().set_meta("box_session", {})
	var home_scene := load("res://Scenes/Home.tscn") as PackedScene
	if home_scene:
		var home := home_scene.instantiate()
		home.current_screen = "box"
		var tree := get_tree()
		var previous_scene := tree.current_scene
		tree.root.add_child(home)
		tree.current_scene = home
		if previous_scene:
			previous_scene.queue_free()

func _show_credit_dialog() -> void:
	var win := _new_form_window("Emitir nota de crédito", Vector2i(440, 260))
	var box := _dialog_body(win)
	box.add_child(_label("Número de factura a anular", 14, NAVY))
	_credit_invoice_field = LineEdit.new()
	_credit_invoice_field.placeholder_text = "ID de factura"
	_credit_invoice_field.custom_minimum_size.y = 40
	box.add_child(_credit_invoice_field)
	box.add_child(_label("Motivo de la anulación", 14, NAVY))
	_credit_reason_field = LineEdit.new()
	_credit_reason_field.placeholder_text = "Motivo obligatorio"
	_credit_reason_field.custom_minimum_size.y = 40
	box.add_child(_credit_reason_field)
	var submit := _button("Emitir nota de crédito", RED)
	submit.pressed.connect(_submit_credit_note)
	box.add_child(submit)
	win.popup_centered()

func _submit_credit_note() -> void:
	if not _credit_invoice_field.text.is_valid_int():
		_set_status("Ingresá un ID de factura válido.", true)
		return
	var invoice_id := int(_credit_invoice_field.text)
	var reason := _credit_reason_field.text.strip_edges()
	if invoice_id <= 0 or reason.is_empty():
		_set_status("El ID y el motivo son obligatorios.", true)
		return
	var response: Dictionary = await BackendClient.emitir_nota_credito_cajero(int(session.get("caja_id", 0)), invoice_id, int(session.get("sesion_id", 0)), reason)
	if not response.get("ok", false):
		_set_status(str(response.get("error", "No se pudo emitir la nota de crédito.")), true)
		return
	var data: Dictionary = response.get("data", {})
	_set_status("Nota de crédito #%s emitida para la factura #%s." % [str(data.get("id", "")), str(invoice_id)], false)
	_show_message("Nota de crédito emitida", "La venta original se conservó.\nFactura: #%s\nMotivo: %s" % [str(invoice_id), reason])

# LECTOR QR -------------------------------------------------------------
func _poll_scanner() -> void:
	if _busy or session.is_empty(): return
	var response: Dictionary = await BackendClient.get_codigo_escaner_pendiente(int(session.get("caja_id", 0)))
	if not response.get("ok", false): return
	var data: Variant = response.get("data", {})
	if not data is Dictionary: return
	if data.get("connected", false): scanner_last_seen = Time.get_ticks_msec() / 1000.0
	_update_scanner_state()
	if not data.get("pending", false): return
	var barcode := str(data.get("codigo_barra", "")).strip_edges()
	if barcode.is_empty(): return
	scanner_state = 2
	_update_scanner_state()
	var product_response: Dictionary = await BackendClient.get_producto_por_codigo(barcode)
	if not product_response.get("ok", false):
		_set_status("El código %s no corresponde a un producto activo." % barcode, true)
		return
	var product: Dictionary = product_response.get("data", {})
	product["precio"] = float(product.get("precio", product.get("precio_final", 0)))
	product["nombre"] = str(product.get("nombre", product.get("descripcion", "Producto")))
	_add_product(product)
	_set_status("Producto agregado desde el lector: %s" % str(product.get("nombre", "")), false)
	scanner_state = 1
	_update_scanner_state()

func _update_scanner_state() -> void:
	var previous := scanner_state
	if scanner_last_seen <= 0 or Time.get_ticks_msec() / 1000.0 - scanner_last_seen > scanner_timeout:
		scanner_state = 0
	elif scanner_state != 2:
		scanner_state = 1
	if previous == scanner_state: return
	"""
	match scanner_state:
		0:
			scan_state_label.text = "Lector desconectado"
			scan_state_label.add_theme_color_override("font_color", RED)
		1:
			scan_state_label.text = "Lector conectado"
			scan_state_label.add_theme_color_override("font_color", GREEN)
		2:
			scan_state_label.text = "Escaneando código..."
			scan_state_label.add_theme_color_override("font_color", PINK)
	"""

func _update_qr() -> void:
	if not is_instance_valid(qr_node): return
	var addresses := IP.get_local_addresses()
	var host := "127.0.0.1"
	for address in addresses:
		if address.contains(".") and not address.begins_with("127."):
			host = address
			break
	var base := "http://%s:8000" % host
	var scanner_token := str(session.get("scanner_token", ""))
	var payload := {
		"api_base_url": base,
		"method": "POST",
		"path": "/api/cajero/escaner/%s/" % scanner_token,
		"authorization": "Token <token de sesión de la app>",
		"body": {"codigo_barra": "<código leído>"}
	}
	qr_node.data = JSON.stringify(payload)

# UI HELPERS ------------------------------------------------------------
func _new_form_window(title_text: String, window_size: Vector2i) -> Window:
	var win := Window.new()
	win.title = title_text
	win.size = window_size
	win.min_size = window_size
	win.exclusive = true
	# En Godot, la X de la barra de título emite close_requested;
	# hay que manejarla explícitamente para cerrar la ventana.
	win.close_requested.connect(win.queue_free)
	add_child(win)
	return win
func _dialog_body(win: Window) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	win.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	margin.add_child(box)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(footer)
	var close_button := _button("Cerrar", NAVY)
	close_button.pressed.connect(win.queue_free)
	footer.add_child(close_button)
	return box
func _show_message(title_text: String, message: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = title_text
	dialog.dialog_text = message
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free, CONNECT_ONE_SHOT)
	dialog.popup_centered()
func _money_input(placeholder: String) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.custom_minimum_size.y = 40
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return field
func _parse_money(value: String) -> float:
	var normalized := value.strip_edges().replace(",", ".")
	if normalized.is_empty(): return 0.0
	if not normalized.is_valid_float(): return -1.0
	return snappedf(float(normalized), 0.01)
func _money(value: float) -> String: return "%0.2f" % value
func _set_status(message: String, is_error: bool = false) -> void:
	if is_instance_valid(status_label):
		status_label.text = message
		status_label.add_theme_color_override("font_color", RED if is_error else GREEN)
func _label(text_value: String, size: int = 15, color: Color = NAVY) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
func _button(caption: String, color: Color) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(110, 43)
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", WHITE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.set_corner_radius_all(9)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 7
	normal.content_margin_bottom = 7
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate()
	hover.bg_color = color.darkened(0.1)
	button.add_theme_stylebox_override("hover", hover)
	return button
func _style_panel(panel: PanelContainer) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = WHITE
	style.border_color = Color("#E9E5DF")
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)

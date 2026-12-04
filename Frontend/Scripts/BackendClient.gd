extends Node
## Cliente HTTP global para Django REST Framework.
## Registrar como Autoload con el nombre BackendClient.

signal request_started(method: String, endpoint: String)
signal request_completed(response: Dictionary)
signal request_failed(response: Dictionary)
signal login_completed(response: Dictionary)
signal logout_completed()
signal token_changed(token: String)

@export var base_url: String = "http://127.0.0.1:8000"
@export var request_timeout: float = 15.0
@export var save_token: bool = true
@export var config_path: String = "user://backend.cfg"

var token: String = ""
var username: String = ""
var role: String = ""

func _ready() -> void:
	_load_session()

# HTTP -----------------------------------------------------------------
func request(method: HTTPClient.Method, endpoint: String, body: Variant = null, query: Dictionary = {}) -> Dictionary:
	var final_endpoint := _build_endpoint(endpoint, query)
	var http := HTTPRequest.new()
	http.timeout = request_timeout
	add_child(http)
	var headers := PackedStringArray(["Accept: application/json"])
	if body != null:
		headers.append("Content-Type: application/json")
	if not token.is_empty():
		headers.append("Authorization: Token %s" % token)
	request_started.emit(_method_to_string(method), final_endpoint)
	var err := http.request(_build_url(final_endpoint), headers, method, "" if body == null else JSON.stringify(body))
	if err != OK:
		http.queue_free()
		var failed := _make_response(false, -1, {"detail": "No se pudo iniciar la petición: %s" % error_string(err)}, PackedStringArray(), final_endpoint)
		request_failed.emit(failed)
		return failed
	var result: Array = await http.request_completed
	http.queue_free()
	var transport_result := int(result[0])
	var status_code := int(result[1])
	var response_headers: PackedStringArray = result[2]
	if transport_result != HTTPRequest.RESULT_SUCCESS:
		var failed := _make_response(false, status_code, {"detail": _transport_error_message(transport_result)}, response_headers, final_endpoint)
		request_failed.emit(failed)
		return failed
	var parsed = _parse_body(result[3])
	var ok := status_code >= 200 and status_code < 300
	var response := _make_response(ok, status_code, parsed, response_headers, final_endpoint)
	if ok:
		request_completed.emit(response)
	else:
		request_failed.emit(response)
	return response

func get_endpoint(endpoint: String, query: Dictionary = {}) -> Dictionary:
	return await request(HTTPClient.METHOD_GET, endpoint, null, query)
func post(endpoint: String, body: Variant = null, query: Dictionary = {}) -> Dictionary:
	return await request(HTTPClient.METHOD_POST, endpoint, body, query)
func put(endpoint: String, body: Variant = null, query: Dictionary = {}) -> Dictionary:
	return await request(HTTPClient.METHOD_PUT, endpoint, body, query)
func patch(endpoint: String, body: Variant = null, query: Dictionary = {}) -> Dictionary:
	return await request(HTTPClient.METHOD_PATCH, endpoint, body, query)
func delete(endpoint: String, query: Dictionary = {}) -> Dictionary:
	return await request(HTTPClient.METHOD_DELETE, endpoint, null, query)

# AUTENTICACIÓN ---------------------------------------------------------
func login(email: String, password: String) -> Dictionary:
	var response := await post("/api/login/", {"email": email.strip_edges().to_lower(), "password": password})
	if response.ok and response.data is Dictionary:
		var data: Dictionary = response.data
		token = str(data.get("token", ""))
		username = str(data.get("usuario", email))
		role = str(data.get("role", ""))
		_save_session()
		token_changed.emit(token)
	login_completed.emit(response)
	return response
func register(user_data: Dictionary) -> Dictionary:
	return await post("/api/register/", user_data)
func logout() -> void:
	token = ""
	username = ""
	role = ""
	_clear_session()
	token_changed.emit("")
	logout_completed.emit()
func is_authenticated() -> bool:
	return not token.is_empty()
func set_token(new_token: String) -> void:
	token = new_token.strip_edges()
	if save_token: _save_session()
	token_changed.emit(token)
func set_base_url(url: String) -> void:
	base_url = url.strip_edges().trim_suffix("/")

# PRODUCTOS -------------------------------------------------------------
func get_productos(search: String = "", limit: int = 50, offset: int = 0) -> Dictionary:
	var query := {"limit": limit, "offset": offset}
	if not search.strip_edges().is_empty(): query["search"] = search.strip_edges()
	return await get_endpoint("/api/productos/", query)
func get_producto_por_codigo(codigo: String) -> Dictionary:
	return await get_endpoint("/api/productos/por-codigo/%s/" % codigo.uri_encode())
func get_producto(id: int) -> Dictionary:
	return await get_endpoint("/api/productos/%d/" % id)
func crear_producto(producto: Dictionary) -> Dictionary:
	var datos := producto.duplicate(true)
	var codigo := str(datos.get("codigo_barra", datos.get("codigo_barras", ""))).strip_edges()
	if codigo.is_empty():
		return _local_error("Debés ingresar el código de barras del producto.", "/api/productos/")
	if codigo.length() > 50:
		return _local_error("El código de barras no puede superar los 50 caracteres.", "/api/productos/")
	datos["codigo_barra"] = codigo
	return await post("/api/productos/", datos)
func actualizar_producto(id: int, producto: Dictionary) -> Dictionary:
	return await patch("/api/productos/%d/" % id, producto)
func reemplazar_producto(id: int, producto: Dictionary) -> Dictionary:
	return await put("/api/productos/%d/" % id, producto)
func eliminar_producto(id: int) -> Dictionary:
	return await delete("/api/productos/%d/" % id)

# VENTAS ---------------------------------------------------------------
func get_ventas(query: Dictionary = {}) -> Dictionary:
	return await get_endpoint("/api/ventas/", query)
func get_venta(id: int) -> Dictionary:
	return await get_endpoint("/api/ventas/%d/" % id)
func crear_venta(items: Array) -> Dictionary:
	return await post("/api/ventas/", {"items": items})

# CAJERO / POS ----------------------------------------------------------
func get_cajas_cajero() -> Dictionary:
	return await get_endpoint("/api/cajero/cajas/")
func abrir_caja_cajero(caja_id: int, monto_inicial: float = 0.0) -> Dictionary:
	return await post("/api/cajero/cajas/%d/abrir/" % caja_id, {"monto_inicial": monto_inicial})
func cerrar_caja_cajero(caja_id: int) -> Dictionary:
	## Cierre legado sin arqueo. Para el cierre de jornada usar cerrar_caja_con_arqueo().
	return await post("/api/cajero/cajas/%d/cerrar/" % caja_id, {})
func get_codigo_escaner_pendiente(caja_id: int) -> Dictionary:
	return await get_endpoint("/api/cajero/cajas/%d/escaner/siguiente/" % caja_id)
func crear_venta_cajero(caja_id: int, sesion_id: int, items: Array, pago: Dictionary) -> Dictionary:
	return await post("/api/ventas/", {"caja_id": caja_id, "sesion_id": sesion_id, "items": items, "pago": pago})
func crear_voucher_cajero(monto: float, medio_pago: String) -> Dictionary:
	return await post("/api/cajero/vouchers/crear/", {"monto": monto, "medio_pago": medio_pago})
func validar_voucher_cajero(codigo: String) -> Dictionary:
	return await post("/api/cajero/vouchers/validar/", {"codigo": codigo.strip_edges().to_upper()})
func crear_achique_cajero(caja_id: int, sesion_id: int, monto: float, motivo: String) -> Dictionary:
	return await post("/api/cajero/cajas/%d/achiques/" % caja_id, {"sesion_id": sesion_id, "monto": monto, "motivo": motivo})
func cerrar_caja_con_arqueo(caja_id: int, sesion_id: int, efectivo_declarado: float) -> Dictionary:
	return await post("/api/cajero/cajas/%d/cerrar-arqueo/" % caja_id, {"sesion_id": sesion_id, "efectivo_declarado": efectivo_declarado})
func get_informes_cierre_caja(caja_id: int) -> Dictionary:
	return await get_endpoint("/api/cajero/cajas/%d/informes-cierre/" % caja_id)
func get_achiques_caja(caja_id: int) -> Dictionary:
	return await get_endpoint("/api/admin/cajas/%d/achiques/" % caja_id)
func emitir_nota_credito_cajero(caja_id: int, factura_id: int, sesion_id: int, motivo: String) -> Dictionary:
	return await post("/api/cajero/cajas/%d/ventas/%d/nota-credito/" % [caja_id, factura_id], {"sesion_id": sesion_id, "motivo": motivo})

# ADMINISTRACIÓN - USUARIOS ---------------------------------------------
func get_usuarios() -> Dictionary: return await get_endpoint("/api/admin/usuarios/")
func crear_usuario(data: Dictionary) -> Dictionary: return await post("/api/admin/usuarios/", data)
func actualizar_usuario(id: int, data: Dictionary) -> Dictionary: return await patch("/api/admin/usuarios/%d/" % id, data)
func eliminar_usuario(id: int) -> Dictionary: return await delete("/api/admin/usuarios/%d/" % id)

# ADMINISTRACIÓN - SUCURSALES -------------------------------------------
func get_sucursales() -> Dictionary: return await get_endpoint("/api/admin/sucursales/")
func crear_sucursal(data: Dictionary) -> Dictionary: return await post("/api/admin/sucursales/", data)
func actualizar_sucursal(id: int, data: Dictionary) -> Dictionary: return await patch("/api/admin/sucursales/%d/" % id, data)
func eliminar_sucursal(id: int) -> Dictionary: return await delete("/api/admin/sucursales/%d/" % id)

# ADMINISTRACIÓN - CAJAS ------------------------------------------------
func get_cajas() -> Dictionary: return await get_endpoint("/api/admin/cajas/")
func crear_caja(data: Dictionary) -> Dictionary: return await post("/api/admin/cajas/", data)
func actualizar_caja(id: int, data: Dictionary) -> Dictionary: return await patch("/api/admin/cajas/%d/" % id, data)
func eliminar_caja(id: int) -> Dictionary: return await delete("/api/admin/cajas/%d/" % id)

# GERENTE ---------------------------------------------------------------
func get_configuracion_gerente() -> Dictionary: return await get_endpoint("/api/gerente/configuracion/")
func actualizar_configuracion_gerente(data: Dictionary) -> Dictionary: return await patch("/api/gerente/configuracion/", data)
func get_reporte_cajas(desde: String = "", hasta: String = "") -> Dictionary: return await _get_reporte("cajas", desde, hasta)
func get_reporte_productos(desde: String = "", hasta: String = "") -> Dictionary: return await _get_reporte("productos", desde, hasta)
func get_reporte_recaudacion(fecha: String) -> Dictionary: return await get_endpoint("/api/gerente/reportes/", {"tipo": "recaudacion", "fecha": fecha})
func get_reporte_ganancia(fecha: String) -> Dictionary: return await get_endpoint("/api/gerente/reportes/", {"tipo": "ganancia", "fecha": fecha})
func _get_reporte(tipo: String, desde: String = "", hasta: String = "") -> Dictionary:
	var q := {"tipo": tipo}
	if not desde.strip_edges().is_empty(): q["desde"] = desde
	if not hasta.strip_edges().is_empty(): q["hasta"] = hasta
	return await get_endpoint("/api/gerente/reportes/", q)

# CARRITO / PRUEBA ------------------------------------------------------
func get_carrito() -> Dictionary: return await get_endpoint("/api/carrito/")
func get_prueba() -> Dictionary: return await get_endpoint("/api/prueba/")

# UTILIDADES ------------------------------------------------------------
func _build_url(endpoint: String) -> String:
	var base := base_url.strip_edges().trim_suffix("/")
	var path := endpoint.strip_edges()
	if not path.begins_with("/"): path = "/" + path
	return base + path
func _build_endpoint(endpoint: String, query: Dictionary) -> String:
	if query.is_empty(): return endpoint
	var parts: Array[String] = []
	for key in query.keys():
		if query[key] == null: continue
		parts.append("%s=%s" % [str(key).uri_encode(), str(query[key]).uri_encode()])
	if parts.is_empty(): return endpoint
	return "%s%s%s" % [endpoint, "?" if not endpoint.contains("?") else "&", "&".join(parts)]
func _parse_body(body: PackedByteArray) -> Variant:
	if body.is_empty(): return {}
	var raw := body.get_string_from_utf8().strip_edges()
	if raw.is_empty(): return {}
	var json := JSON.new()
	if json.parse(raw) != OK: return {"detail": raw}
	return json.data
func _make_response(ok: bool, status: int, data: Variant, headers: PackedStringArray, endpoint: String) -> Dictionary:
	return {"ok": ok, "status": status, "data": data, "error": "" if ok else _extract_error(data, status), "headers": headers, "endpoint": endpoint}
func _local_error(message: String, endpoint: String) -> Dictionary:
	return _make_response(false, -1, {"detail": message}, PackedStringArray(), endpoint)
func _extract_error(data: Variant, status: int) -> String:
	if data is Dictionary:
		for key in ["detail", "error", "message"]:
			if data.has(key): return str(data[key])
		return JSON.stringify(data)
	if data is String and not data.is_empty(): return data
	return "Error HTTP %d" % status
func _method_to_string(method: HTTPClient.Method) -> String:
	match method:
		HTTPClient.METHOD_GET: return "GET"
		HTTPClient.METHOD_POST: return "POST"
		HTTPClient.METHOD_PUT: return "PUT"
		HTTPClient.METHOD_PATCH: return "PATCH"
		HTTPClient.METHOD_DELETE: return "DELETE"
		_: return str(method)
func _transport_error_message(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH: return "El tamaño del cuerpo recibido no coincide."
		HTTPRequest.RESULT_CANT_CONNECT: return "No se pudo conectar con el backend."
		HTTPRequest.RESULT_CANT_RESOLVE: return "No se pudo resolver la dirección del backend."
		HTTPRequest.RESULT_CONNECTION_ERROR: return "Se produjo un error de conexión."
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: return "Falló el handshake TLS/HTTPS."
		HTTPRequest.RESULT_NO_RESPONSE: return "El backend no respondió."
		HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED: return "La respuesta excede el tamaño permitido."
		HTTPRequest.RESULT_REQUEST_FAILED: return "La petición HTTP falló."
		_: return "Error de transporte HTTP (código %d)." % result
func _save_session() -> void:
	if not save_token: return
	var cfg := ConfigFile.new()
	cfg.set_value("auth", "token", token)
	cfg.set_value("auth", "username", username)
	cfg.set_value("auth", "role", role)
	cfg.save(config_path)
func _load_session() -> void:
	if not save_token: return
	var cfg := ConfigFile.new()
	if cfg.load(config_path) != OK: return
	token = str(cfg.get_value("auth", "token", ""))
	username = str(cfg.get_value("auth", "username", ""))
	role = str(cfg.get_value("auth", "role", ""))
func _clear_session() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("auth", "token", "")
	cfg.set_value("auth", "username", "")
	cfg.set_value("auth", "role", "")
	cfg.save(config_path)

extends Control

const USERS_SCENE := "uid://dw5nm3jihqwq2"
const OFFICES_SCENE := "res://Scenes/AdminOfficesPage.tscn"
const CASHBOXES_SCENE := "res://Scenes/AdminCashboxesPage.tscn"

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
	center.add_theme_constant_override("margin_top", 72)
	root.add_child(center)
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

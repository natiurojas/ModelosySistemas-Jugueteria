extends AdminListPage
func _ready() -> void:
	resource_type = "offices"
	form_scene = "res://Scenes/AdminOfficeFormPage.tscn"
	super._ready()

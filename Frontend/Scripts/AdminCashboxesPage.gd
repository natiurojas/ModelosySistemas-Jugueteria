extends AdminListPage
func _ready() -> void:
	resource_type = "cashboxes"
	form_scene = "res://Scenes/AdminCashboxFormPage.tscn"
	super._ready()

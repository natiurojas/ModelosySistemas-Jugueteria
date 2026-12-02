extends AdminFormPage
func _ready() -> void:
	resource_type = "offices"
	list_scene = "res://Scenes/AdminOfficesPage.tscn"
	super._ready()

## All smooth roofs as one mesh, in the building's own material.
class_name RoofRenderer
extends MeshInstance3D

var _shown := -1
var _solid := -1


func _init() -> void:
	material_override = ChunkRenderer.material


## Walls down hides roofs whole, so the rooms can be seen.
func sync(world: BuildWorld, walls_down: bool) -> void:
	visible = not walls_down
	if _shown == world.roof_version:
		return
	_shown = world.roof_version
	var data := RoofDef.mesh(world.roof_defs())
	mesh = null if data.is_empty() else data.to_mesh()


func make_solid() -> void:
	if _solid != _shown:
		_solid = _shown
		Solid.from_mesh(self)

## A picture with the mouse resting somewhere, for a before and after:
## godot --fixed-fps 60 <rendering flags> --path . -s <this file> -- <png> <scene> <tab> <x,y,z of what the mouse is on> [target x,y,z] [distance] [group]
extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var m: Node3D = load("res://demo/main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	m.open_scene(a[1])
	m.ui.tab = a[2]
	if a.size() > 6:
		m.ui.group[a[2]] = a[6]
	m.ui.rebuild_tools()
	if a.size() > 5:
		m.camera.target = _point(a[4])
		m.camera.dist = float(a[5])
		m.camera.look()
	await process_frame
	var move := InputEventMouseMotion.new()
	move.position = m.camera.unproject_position(_point(a[3]))
	move.global_position = move.position
	root.push_input(move, true)
	RenderingServer.render_loop_enabled = false  # needs --fixed-fps
	for i in 120:
		await process_frame
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[0])
	quit()


func _point(text: String) -> Vector3:
	var n := text.split_floats(",")
	return Vector3(n[0], n[1], n[2])

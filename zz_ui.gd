extends SceneTree
var t := TestRun.new()
func frames(n: int) -> void:
	for i in n: await process_frame
func settle(rv: RoomView) -> void:
	await frames(3)
	for i in 400:
		if rv._task < 0 and rv._wait < 0: break
		OS.delay_msec(5); await process_frame
	await frames(3)
func _initialize() -> void:
	OS.add_logger(t)
	var m: Main = load("res://demo/main.tscn").instantiate(); root.add_child(m)
	await frames(2)
	var rv := RoomView.new(); m.add_child(rv); var rp := RoomPanel.new(rv); m.ui.segment_panel.add_child(rp)
	var mo := RoomMoods.new(rv, rp); m.add_child(mo); mo.listener = m.player
	var edits := [0]
	mo.edited.connect(func() -> void: edits[0] += 1; m.changed(); mo.setup(m.world); rv.refresh(m.world, 0.0))
	mo.setup(m.world); rv.refresh(m.world, 0.0)
	await settle(rv)
	t.check(rv.rooms.list.size() == 1, "one room in the seed house")
	rp.select(rv.rooms.list[0])
	mo.controls._presets.get_child(3).pressed.emit()
	t.check(edits[0] == 1 and mo.mood_of(rp.selected) == RoomMood.clean(RoomMood.PRESETS[2].mood), "preset")
	t.check(mo.view._boxes > 0 and mo.sound._sound == "drone", "shown and heard")
	print("boxes ", mo.view._boxes)
	await frames(30)
	var d: RoomMoodView.Drawn = mo.view._drawn.values()[0]
	var probe := d.lights[0]
	var sl: HSlider = mo.controls._sliders.bright
	sl.value = 1.0
	t.check(edits[0] == 1 and is_instance_valid(probe) and probe.ambient_color_energy == 1.0, "slider previews on the same light")
	sl.drag_ended.emit(true)
	t.check(edits[0] == 2, "one step on release")
	await settle(rv)
	t.check(mo.mood_of(rp.selected).bright == 1.0 and is_instance_valid(probe) and d.lights[0] == probe, "kept after detection")
	m.world.undo(); m.changed(); mo.setup(m.world); rv.refresh(m.world, 0.0); await settle(rv)
	t.check(is_equal_approx(mo.mood_of(rp.selected).bright, 0.2) and is_equal_approx(sl.value, 0.2), "undo")
	# a wall changes the shape
	m.world.carve(BuilderOps.wall_run_keys(-8, -8, -6, -8, 1, 1, true)); m.changed(); mo.setup(m.world); rv.refresh(m.world, 0.0); await settle(rv)
	var file: Dictionary = JsonText.parse(BuildingExport.export_text(m.file))
	print("export ", file.rooms[0].get("mood"))
	t.check(file.rooms[0].mood.fog == "8fa3c4", "export")
	m.player.toggle(); mo.playing = true; await frames(40)
	print("play sound '", mo.sound._sound, "' camera ", m.camera.global_position)
	m.player.position = Vector3(0, 0.6, 0); await frames(40); t.check(mo.sound._sound == "drone", "heard inside in play"); m.player.position = Vector3(20, 0.6, 0); await frames(40); t.check(mo.sound._sound == "", "silent outside")
	mo.playing = false; m.player.stop(); await frames(3)
	m.day.keep_daylight = true; m.advance_segment(); await frames(200); t.check(m.day._hour == 10.0 and not m.day.is_processing(), "daylight kept")
	m.day.keep_daylight = false; await frames(200); t.check(m.day._hour == DayCycle.hour_of(1), "back to the clock")
	m.free(); OS.remove_logger(t); print(t.passed, " passed ", t.failed, " failed"); quit()

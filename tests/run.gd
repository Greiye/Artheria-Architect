## Runs every suite: godot --headless --path . -s tests/run.gd
## Names after "--" run only those, such as: -- nav logic
extends SceneTree

const SUITES := {
	"core": preload("core_tests.gd"),
	"features": preload("feature_tests.gd"),
	"trades": preload("trade_tests.gd"),
	"nav": preload("nav_tests.gd"),
	"ladders": preload("ladder_tests.gd"),
	"rooms": preload("room_tests.gd"),
	"logic": preload("logic_tests.gd"),
	"liquid": preload("liquid_tests.gd"),
	"select": preload("select_tests.gd"),
	"settings": preload("setting_tests.gd"),
	"houses": preload("house_gen_tests.gd"),
	"floors": preload("floor_drag_tests.gd"),
	"weather": preload("weather_tests.gd"),
	"reactions": preload("reaction_tests.gd"),
	"frames": preload("frame_tests.gd"),
	"trims": preload("trim_tests.gd"),
	"rotation": preload("rotation_tests.gd"),
	"clockwork": preload("clock_tests.gd"),
	"natural": preload("natural_tests.gd"),
	"traps": preload("trap_tests.gd"),
	"mechtraps": preload("mech_trap_tests.gd"),
	"workshop": preload("workshop_tests.gd"),
	"electric": preload("electric_tests.gd"),
	"flow": preload("flow_tests.gd"),
	"steam": preload("steam_tests.gd"),
	"conveyors": preload("conveyor_tests.gd"),
	"wires": preload("wire_tests.gd"),
	"movers": preload("mover_tests.gd"),
	"structures": preload("structure_tests.gd"),
	"cranes": preload("crane_tests.gd"),
	"faces": preload("face_tests.gd"),
	"examples": preload("example_tests.gd"),
	"table": preload("table_tests.gd"),
	"surfaces": preload("surface_tests.gd"),
	"paint": preload("paint_tests.gd"),
	"mood": preload("mood_tests.gd"),
	"stretch": preload("stretch_tests.gd"),
	"ruins": preload("ruin_tests.gd"),
	"hidden": preload("hidden_room_tests.gd"),
	"cutaway": preload("cutaway_tests.gd"),
	"budget": preload("budget_tests.gd"),
	"materials": preload("material_tests.gd"),
	"towers": preload("tower_tests.gd"),
	"braces": preload("brace_tests.gd"),
	"rooftops": preload("rooftop_tests.gd"),
}


func _init() -> void:
	var t := TestRun.new()
	OS.add_logger(t)
	var only := OS.get_cmdline_user_args()
	for name: String in SUITES:
		if only.is_empty() or name in only:
			SUITES[name].run(t)
	OS.remove_logger(t)
	print("\n%d passed, %d failed" % [t.passed, t.failed])
	quit(0 if t.failed == 0 and t.passed > 0 else 1)

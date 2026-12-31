## Line icons for the tools that have no model to take a picture of, on a 24 px grid. The
## shapes the web version has too are the same as there.
class_name ToolIcons

const PIXELS := 96
const COLOR := "#dfe6e6"
const DROP := '<path d="M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z"/>'
const SHAPES := {
	"use": '<path d="M7 3h10v18H7z"/><path d="M10 7h4v5h-4z"/>',
	"wire": '<path d="M3 18c6 0 3-12 9-12s3 12 9 12"/><circle cx="3" cy="18" r="1"/><circle cx="21" cy="18" r="1"/>',
	"rune": '<path d="M3 17h18"/><path d="M6 14l3-6M13 14l3-6M9 17v-3M16 17v-3"/>',
	"link": '<circle cx="5" cy="17" r="3"/><circle cx="19" cy="7" r="3"/><path d="m7.5 15.200 9-6.400"/>',
	"adjust": '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
	"attach": '<path d="M3 13h8v8H3z"/><path d="M13 3h8v8h-8z"/><path d="m9 15 6-6"/>',
	"paint": '<path d="M4 3h13v6H4z"/><path d="M17 6h3v6h-9v3"/><path d="M9.5 15h3v6h-3z"/>',
	"replace": '<path d="M3 3h8v8H3zM13 13h8v8h-8z"/><path d="M15 5h4v4M9 19H5v-4"/>',
	"stretch": '<path d="M8 8h8v8H8z"/><path d="M5 12H1M3 10l-2 2 2 2M19 12h4M21 10l2 2-2 2"/>',
	"decay": '<path d="M3 4h18v16H3z"/><path d="m9 4 2 5-3 3 4 3-1 5M11 9l5 2"/>',
	"overgrowth": '<path d="M20 4C10 4 5 8 5 14c0 3 2 5 5 5 6 0 10-5 10-15z"/><path d="M4 21c2-6 6-10 11-12"/>',
	"clean": '<path d="M10 3l2 6 6 2-6 2-2 6-2-6-6-2 6-2z"/><path d="M19 15v5M16.5 17.5h5"/>',
	"raise": '<path d="M2 20c5 0 5-9 10-9s5 9 10 9z"/><path d="M12 8V2M9 5l3-3 3 3"/>',
	"lower": '<path d="M2 11c5 0 5 9 10 9s5-9 10-9"/><path d="M12 2v7M9 6l3 3 3-3"/>',
	"flatten": '<path d="M2 18h20"/><path d="M12 4v9M8 9l4 4 4-4"/>',
	"smooth": '<path d="M2 15c3-5 6-5 10 0s7 5 10 0"/><path d="M2 9c3-5 6-5 10 0s7 5 10 0"/>',
	"foundation": '<path d="M4 7h16v9H4zM4 11.5h16M12 7v4.5M8 11.5V16M16 11.5V16"/><path d="m2 16 4 4h12l4-4"/>',
	"cellar": '<path d="M2 7h5v12h10V7h5"/><path d="M12 5v9M9 11l3 3 3-3"/>',
	"copy": '<path d="M8 8h12v12H8z"/><path d="M16 8V4H4v12h4"/>',
	"fill": '<path d="M3 6v14h18V6"/><path d="M3 11c3-2 6 2 9 0s6 2 9 0"/>',
	"pour": DROP,
	"reskin": DROP + '<path d="M12 8v9a3 3 0 0 0 3-3"/>',
	"drain": DROP + '<path d="M3 3l18 18"/>',
	"pin": '<path fill="#f2c14e" stroke="#7a5a10" stroke-width="1" d="m12 2 3 7 7 .5-5.5 4.5 2 7-6.5-4-6.5 4 2-7L2 9.5 9 9z"/>',
	"open": '<path d="m6 9 6 6 6-6"/>',
	"shut": '<path d="m9 6 6 6-6 6"/>',
	"up": '<path d="m6 15 6-6 6 6"/>',
	"any": '<path d="M3 11 12 4l9 7"/><path d="M5.5 9.5V20h13V9.5"/><path d="M10 20v-6h4v6"/>',
}

static var _made: Dictionary[String, Texture2D] = {}


## id: a shape above, or "#rrggbb" for a patch of that colour, for the ground brushes.
static func of(id: String, pixels := PIXELS) -> Texture2D:
	var name := "%s %d" % [id, pixels]
	if not _made.has(name):
		var shape: String = SHAPES.get(id, SHAPES.any)
		if id.begins_with("#"):
			shape = '<path fill="%s" d="M3 13c0-5 4-7 8-7s10 1 10 6-5 7-10 7-8-2-8-6z"/>' % id
		var image := Image.new()
		image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="%s" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">%s</svg>'
				% [COLOR, shape], pixels / 24.0)
		_made[name] = ImageTexture.create_from_image(image)
	return _made[name]

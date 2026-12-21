extends SceneTree
## Pre-rasterizes every assets/svg/**/*.svg frame into a PNG sequence under
## assets/textures/svg_frames/ using Godot's native SVG loader. Deterministic,
## export-safe: the game never parses SVG at runtime, only the baked frames.
## Run: godot --headless --path . -s tests/rasterize_svgs.gd

const SVG_DIR := "res://assets/svg"
const OUT_DIR := "res://assets/textures/svg_frames"
const FRAME_SIZE := Vector2i(256, 256)


func _initialize() -> void:
	var written := 0
	var stack: Array[String] = [SVG_DIR]
	while not stack.is_empty():
		var dir_path: String = stack.pop_back()
		var dir := DirAccess.open(dir_path)
		if dir == null:
			push_error("rasterize: cannot open %s" % dir_path)
			continue
		dir.list_dir_begin()
		var entry := dir.get_next()
		while entry != "":
			var full := dir_path + "/" + entry
			if dir.current_is_dir():
				stack.append(full)
			elif entry.ends_with(".svg"):
				if _rasterize(full):
					written += 1
			entry = dir.get_next()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	print("rasterized %d svg frames -> %s" % [written, OUT_DIR])
	quit(0 if written > 0 else 1)


func _rasterize(svg_path: String) -> bool:
	var text := FileAccess.get_file_as_string(svg_path)
	if text.is_empty():
		push_error("rasterize: empty %s" % svg_path)
		return false
	var img := Image.new()
	var err := img.load_svg_from_string(text)
	if err != OK:
		push_error("rasterize: load_svg failed %s (err %d)" % [svg_path, err])
		return false
	if img.get_size() != FRAME_SIZE:
		img.resize(FRAME_SIZE.x, FRAME_SIZE.y, Image.INTERPOLATE_LANCZOS)
	var rel := svg_path.trim_prefix(SVG_DIR + "/")
	var out_path := OUT_DIR + "/" + rel.replace(".svg", ".png")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_path.get_base_dir()))
	var serr := img.save_png(out_path)
	if serr != OK:
		push_error("rasterize: save failed %s (err %d)" % [out_path, serr])
		return false
	return true
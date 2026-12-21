extends SceneTree
## Probe: does this Godot build rasterize SVG natively? Used to decide the
## animated-SVG portal pipeline (runtime load vs. pre-rasterized frames).

func _initialize() -> void:
	var img := Image.new()
	print("SVG_LOAD_BUFFER=", img.has_method("load_svg_from_buffer"))
	print("SVG_LOAD_STRING=", img.has_method("load_svg_from_string"))
	quit(0)
extends Node
## AudioManager — bus layout, music state and SFX playback helpers.
## Real audio content lands in M12; this establishes the bus routing now so
## nothing has to be rewired later. Settings (loaded after this autoload)
## pushes saved volumes in via set_bus_volume_db().

const BUS_NAMES := ["Master", "Music", "SFX", "Voice", "Ambient", "UI"]

var _music_player: AudioStreamPlayer


func _ready() -> void:
	_ensure_buses()
	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music"
	add_child(_music_player)


func _ensure_buses() -> void:
	for bus_name in BUS_NAMES:
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			if bus_name != "Master":
				# Route everything under Master by default.
				AudioServer.set_bus_send(idx, "Master")
	# Starting volumes are pushed in by Settings._ready (autoloaded after us).


func set_bus_volume_db(bus_name: String, db: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, db)


func get_bus_volume_db(bus_name: String) -> float:
	var idx := AudioServer.get_bus_index(bus_name)
	return AudioServer.get_bus_volume_db(idx) if idx != -1 else 0.0


func play_music(stream: AudioStream, fade_sec: float = 2.0) -> void:
	if stream == null:
		return
	_music_player.stream = stream
	_music_player.play()
	if fade_sec > 0.0:
		var tween := create_tween()
		tween.tween_method(_set_music_volume, -80.0, 0.0, fade_sec)
	else:
		_set_music_volume(0.0)


func _set_music_volume(volume_db: float) -> void:
	_music_player.volume_db = volume_db


func stop_music(fade_sec: float = 2.0) -> void:
	if not _music_player.playing:
		return
	if fade_sec > 0.0:
		var tween := create_tween()
		tween.tween_method(_set_music_volume, _music_player.volume_db, -80.0, fade_sec)
		tween.tween_callback(_music_player.stop)
	else:
		_music_player.stop()


func play_sfx(stream: AudioStream, position_3d: Vector3 = Vector3.INF, bus: String = "SFX") -> void:
	if stream == null:
		return
	# Variant-typed so the 2D/3D player branches share the play/cleanup path
	# without fighting the static type checker.
	var player: Variant
	if position_3d != Vector3.INF:
		var p3 := AudioStreamPlayer3D.new()
		p3.global_position = position_3d
		player = p3
	else:
		player = AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


func play_sfx_path(path: String, position_3d: Vector3 = Vector3.INF, bus: String = "SFX") -> void:
	if not ResourceLoader.exists(path):
		push_warning("AudioManager: missing sfx resource %s" % path)
		return
	play_sfx(load(path) as AudioStream, position_3d, bus)
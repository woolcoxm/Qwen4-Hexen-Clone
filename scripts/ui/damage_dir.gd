extends Control
## Directional damage indicator (brief §3): arcs a wedge toward the hit source
## around screen centre and fades it out. Screen-up = damage from ahead.

const RADIUS := 150.0
const ARC_DEG := 46.0
const FADE_PER_SEC := 1.6

var _angle := 0.0
var _alpha := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	EventBus.player_damaged.connect(_on_damaged)


func _on_damaged(_amount: float, direction: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or direction == Vector3.ZERO:
		return
	var fwd := -cam.global_transform.basis.z
	var right := cam.global_transform.basis.x
	# atan2(right, forward): 0 = straight ahead, +90 = from the right.
	_angle = atan2(direction.dot(right), direction.dot(fwd))
	_alpha = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	if _alpha > 0.0:
		_alpha = maxf(0.0, _alpha - FADE_PER_SEC * delta)
		queue_redraw()


func _draw() -> void:
	if _alpha <= 0.0:
		return
	var center := size / 2.0
	var color := Color(0.85, 0.12, 0.08, _alpha * 0.85)
	var pts := PackedVector2Array()
	var steps := 14
	for i in range(steps + 1):
		var a := _angle - deg_to_rad(ARC_DEG * 0.5) + deg_to_rad(ARC_DEG) * float(i) / float(steps)
		pts.append(center + Vector2(sin(a), -cos(a)) * RADIUS)
	draw_polyline(pts, color, 7.0)
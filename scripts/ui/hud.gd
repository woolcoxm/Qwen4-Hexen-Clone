extends CanvasLayer
## HUD v1 (M2): ember/mana glass vials (SVG frame + clipped vertical fill),
## weapon name + charge/cooldown readout, interaction prompt, crosshair and
## the directional damage wedge. Diegetic vial art lands fully in M3+.

const VIAL_H := 64.0
const VIAL_W := 32.0
const POLL_INTERVAL := 0.15
const MANA_MAX := 50.0

@onready var _prompt_label: Label = $PromptLabel
@onready var _health_fill: TextureRect = $VitalsRoot/HealthVial/Fill
@onready var _mana_fill: TextureRect = $VitalsRoot/ManaVial/Fill
@onready var _charge_label: Label = $VitalsRoot/ChargeLabel
@onready var _numeric_label: Label = $VitalsRoot/NumericLabel

var _poll_accum := 0.0
var _weapon_controller: WeaponController


func _ready() -> void:
	EventBus.interactable_focused.connect(_on_focused)
	EventBus.interactable_unfocused.connect(_on_unfocused)
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		_weapon_controller = player.get_node_or_null("Weapons") as WeaponController
	_update_weapon_label()


func _process(delta: float) -> void:
	_poll_accum += delta
	if _poll_accum < POLL_INTERVAL:
		return
	_poll_accum = 0.0
	_update_vitals()


func _on_focused(target: Node) -> void:
	if target is BaseInteractable:
		_prompt_label.text = (target as BaseInteractable).get_prompt()
		_prompt_label.visible = true


func _on_unfocused(_target: Node) -> void:
	_prompt_label.visible = false


func _player_health() -> HealthComponent:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return null
	return player.get_node_or_null("Health") as HealthComponent


func _update_vitals() -> void:
	var hp := _player_health()
	if hp == null:
		return
	_set_fill(_health_fill, hp.health / maxf(1.0, hp.max_health))
	_set_fill(_mana_fill, GameState.mana / MANA_MAX)
	_numeric_label.text = "%d / %d     %d / %d" % [
		roundi(hp.health), roundi(hp.max_health), roundi(GameState.mana), roundi(MANA_MAX)]
	if _weapon_controller != null and not _weapon_controller.weapons.is_empty():
		var weapon := _weapon_controller.current()
		if weapon != null:
			var status := "RDY"
			var cd := weapon.cooldown_remaining()
			if cd > 0.0:
				status = "%.1fs" % cd
			elif weapon.charge_progress() > 0.0:
				status = "CHG %d%%" % int(weapon.charge_progress() * 100.0)
			_charge_label.text = "%s · %s" % [weapon.display_name(), status]


func _set_fill(rect: TextureRect, ratio: float) -> void:
	var clamped := clampf(ratio, 0.0, 1.0)
	rect.size = Vector2(VIAL_W, VIAL_H * clamped)
	rect.position = Vector2(0.0, VIAL_H * (1.0 - clamped))


func _update_weapon_label() -> void:
	if _weapon_controller == null or _weapon_controller.weapons.is_empty():
		return
	var weapon := _weapon_controller.current()
	if weapon != null:
		_charge_label.text = "%s · RDY" % weapon.display_name()
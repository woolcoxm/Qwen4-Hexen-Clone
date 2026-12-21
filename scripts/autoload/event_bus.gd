extends Node
## EventBus — global signal hub for decoupled communication.
## Systems emit here; listeners subscribe. Never call other systems directly
## across boundaries when a signal will do.

# World / progression
signal flag_changed(realm_id: String, key: String, value: Variant)
signal map_changed(map_id: String)
signal save_completed(slot_id: int, quick: bool)
signal load_completed(slot_id: int)
signal playtime_tick(seconds: float)

# Interaction
signal interactable_focused(target: Node3D)
signal interactable_unfocused(target: Node3D)

# Combat (wired up in M2)
signal damage_dealt(amount: float, source: Node3D, victim: Node3D, direction: Vector3)
signal enemy_killed(enemy_id: String, at_position: Vector3)
signal player_damaged(amount: float, from_direction: Vector3)
signal player_died

# Inventory / items (M4)
signal item_picked_up(item_id: String, count: int)
signal item_used(item_id: String, count: int)

# Quests / dialogue (M4)
signal quest_updated(quest_id: String)
signal dialogue_started(npc_id: String)
signal dialogue_ended

# Feel / presentation
signal footstep_requested(surface: String)
signal settings_changed(key: String, value: Variant)
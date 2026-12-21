-- VESPERFALL baseline schema (fresh installs).
-- Existing databases upgrade through plain .sql files in db/migrations,
-- applied in numeric filename order by SaveManager. Bump the schema version
-- in meta whenever this file changes shape.

CREATE TABLE IF NOT EXISTS meta (
	key TEXT PRIMARY KEY,
	value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS save_slot (
	slot_id INTEGER PRIMARY KEY,
	name TEXT NOT NULL,
	class_id TEXT NOT NULL DEFAULT '',
	difficulty TEXT NOT NULL DEFAULT 'veteran',
	current_map TEXT NOT NULL DEFAULT '',
	playtime_sec REAL NOT NULL DEFAULT 0,
	created_at TEXT NOT NULL,
	updated_at TEXT NOT NULL,
	screenshot_path TEXT NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS player_stats (
	slot_id INTEGER PRIMARY KEY REFERENCES save_slot(slot_id) ON DELETE CASCADE,
	level INTEGER NOT NULL DEFAULT 1,
	xp INTEGER NOT NULL DEFAULT 0,
	stat_points INTEGER NOT NULL DEFAULT 0,
	might INTEGER NOT NULL DEFAULT 10,
	focus INTEGER NOT NULL DEFAULT 10,
	agility INTEGER NOT NULL DEFAULT 10,
	vitality INTEGER NOT NULL DEFAULT 10,
	health REAL NOT NULL DEFAULT 100,
	mana REAL NOT NULL DEFAULT 50
);

-- Switches, levers, doors, puzzle state. Key is "realm:key".
CREATE TABLE IF NOT EXISTS flag_state (
	slot_id INTEGER NOT NULL REFERENCES save_slot(slot_id) ON DELETE CASCADE,
	realm_id TEXT NOT NULL,
	key TEXT NOT NULL,
	value TEXT NOT NULL,
	PRIMARY KEY (slot_id, realm_id, key)
);

CREATE TABLE IF NOT EXISTS kill_log (
	slot_id INTEGER NOT NULL REFERENCES save_slot(slot_id) ON DELETE CASCADE,
	enemy_id TEXT NOT NULL,
	kills INTEGER NOT NULL DEFAULT 0,
	PRIMARY KEY (slot_id, enemy_id)
);

CREATE TABLE IF NOT EXISTS inventory_item (
	slot_id INTEGER NOT NULL REFERENCES save_slot(slot_id) ON DELETE CASCADE,
	item_id TEXT NOT NULL,
	count INTEGER NOT NULL DEFAULT 0,
	PRIMARY KEY (slot_id, item_id)
);

CREATE TABLE IF NOT EXISTS quest_state (
	slot_id INTEGER NOT NULL REFERENCES save_slot(slot_id) ON DELETE CASCADE,
	quest_id TEXT NOT NULL,
	stage INTEGER NOT NULL DEFAULT 0,
	done INTEGER NOT NULL DEFAULT 0,
	PRIMARY KEY (slot_id, quest_id)
);

CREATE TABLE IF NOT EXISTS dialogue_flag (
	slot_id INTEGER NOT NULL REFERENCES save_slot(slot_id) ON DELETE CASCADE,
	key TEXT NOT NULL,
	value TEXT NOT NULL,
	PRIMARY KEY (slot_id, key)
);

CREATE TABLE IF NOT EXISTS unlocked_map (
	slot_id INTEGER NOT NULL REFERENCES save_slot(slot_id) ON DELETE CASCADE,
	map_id TEXT NOT NULL,
	PRIMARY KEY (slot_id, map_id)
);

CREATE TABLE IF NOT EXISTS secret_found (
	slot_id INTEGER NOT NULL REFERENCES save_slot(slot_id) ON DELETE CASCADE,
	map_id TEXT NOT NULL,
	secret_id TEXT NOT NULL,
	PRIMARY KEY (slot_id, map_id, secret_id)
);

CREATE TABLE IF NOT EXISTS equipment_slot (
	slot_id INTEGER NOT NULL REFERENCES save_slot(slot_id) ON DELETE CASCADE,
	slot_name TEXT NOT NULL,
	item_id TEXT NOT NULL DEFAULT '',
	PRIMARY KEY (slot_id, slot_name)
);

CREATE TABLE IF NOT EXISTS settings (
	key TEXT PRIMARY KEY,
	value TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_flag_slot ON flag_state(slot_id);
CREATE INDEX IF NOT EXISTS idx_kill_slot ON kill_log(slot_id);
CREATE INDEX IF NOT EXISTS idx_inv_slot ON inventory_item(slot_id);
extends Node

signal ammo_changed(current: int, reserve: int, weapon_name: String, reloading: bool)
signal hit_confirmed(is_kill: bool, target_name: String)
signal weapon_switched(weapon_name: String)

const IMPACT_POOL_SIZE := 16
const TRACER_POOL_SIZE := 10

var world_root: Node3D
var player_ctrl: Node

var weapon_defs := [
    {
        "id": "ar",
        "name": "AR-15",
        "damage": 24.0,
        "mag_size": 30,
        "reserve_start": 120,
        "fire_rate": 0.11,
        "reload_time": 1.9,
        "recoil_pitch": 0.014,
        "recoil_yaw": 0.007,
        "spread": 0.016,
        "range": 180.0,
        "pellets": 1,
        "auto": true,
        "color": Color(0.22, 0.24, 0.26),
        "length": 0.62
    },
    {
        "id": "pistol",
        "name": "9mm Pistol",
        "damage": 22.0,
        "mag_size": 12,
        "reserve_start": 60,
        "fire_rate": 0.24,
        "reload_time": 1.3,
        "recoil_pitch": 0.022,
        "recoil_yaw": 0.009,
        "spread": 0.014,
        "range": 95.0,
        "pellets": 1,
        "auto": false,
        "color": Color(0.32, 0.34, 0.38),
        "length": 0.34
    },
    {
        "id": "shotgun",
        "name": "Shotgun 12G",
        "damage": 15.0,
        "mag_size": 6,
        "reserve_start": 30,
        "fire_rate": 0.72,
        "reload_time": 2.3,
        "recoil_pitch": 0.052,
        "recoil_yaw": 0.020,
        "spread": 0.082,
        "range": 48.0,
        "pellets": 6,
        "auto": false,
        "color": Color(0.38, 0.25, 0.16),
        "length": 0.66
    },
    {
        "id": "sniper",
        "name": "Sniper Bolt",
        "damage": 95.0,
        "mag_size": 5,
        "reserve_start": 20,
        "fire_rate": 1.15,
        "reload_time": 2.6,
        "recoil_pitch": 0.064,
        "recoil_yaw": 0.012,
        "spread": 0.002,
        "range": 320.0,
        "pellets": 1,
        "auto": false,
        "color": Color(0.18, 0.28, 0.2),
        "length": 0.88
    }
]

var current_idx := 0
var mag_ammo: Array = []
var reserve_ammo: Array = []

var fire_cooldown := 0.0
var is_reloading := false
var reload_timer := 0.0
var is_holding_fire := false
var tap_consumed := false
var combat_enabled := false

var impact_pool: Array = []
var impact_timers: Array = []
var impact_cursor := 0

var tracer_pool: Array = []
var tracer_timers: Array = []
var tracer_cursor := 0

func setup(p_world_root: Node3D, p_player_ctrl: Node):
    world_root = p_world_root
    player_ctrl = p_player_ctrl
    _build_pools()
    reset_weapons()

func _build_pools():
    var imp_mat = StandardMaterial3D.new()
    imp_mat.albedo_color = Color(1.0, 0.82, 0.35)
    imp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

    var tr_mat = StandardMaterial3D.new()
    tr_mat.albedo_color = Color(1.0, 0.94, 0.6)
    tr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

    for i in range(IMPACT_POOL_SIZE):
        var mi = MeshInstance3D.new()
        var bm = BoxMesh.new()
        bm.size = Vector3(0.18, 0.18, 0.18)
        mi.mesh = bm
        mi.material_override = imp_mat
        mi.visible = false
        world_root.add_child(mi)
        impact_pool.append(mi)
        impact_timers.append(0.0)

    for j in range(TRACER_POOL_SIZE):
        var tmi = MeshInstance3D.new()
        var tbm = BoxMesh.new()
        tbm.size = Vector3(0.035, 0.035, 1.0)
        tmi.mesh = tbm
        tmi.material_override = tr_mat
        tmi.visible = false
        world_root.add_child(tmi)
        tracer_pool.append(tmi)
        tracer_timers.append(0.0)

func set_combat_enabled(enabled: bool):
    combat_enabled = enabled
    if not enabled:
        is_holding_fire = false
        tap_consumed = false

func reset_weapons():
    mag_ammo.clear()
    reserve_ammo.clear()
    for w in weapon_defs:
        mag_ammo.append(int(w["mag_size"]))
        reserve_ammo.append(int(w["reserve_start"]))
    current_idx = 0
    is_reloading = false
    reload_timer = 0.0
    fire_cooldown = 0.0
    is_holding_fire = false
    tap_consumed = false
    _sync_weapon_visual()
    _emit_ammo()

func _sync_weapon_visual():
    var w: Dictionary = weapon_defs[current_idx]
    if is_instance_valid(player_ctrl):
        player_ctrl.set_weapon_visual(w["color"], float(w["length"]))

func set_firing(active: bool):
    is_holding_fire = active
    if not active:
        tap_consumed = false

func switch_weapon() -> Dictionary:
    if not combat_enabled:
        return get_current_info()
    current_idx = (current_idx + 1) % weapon_defs.size()
    is_reloading = false
    reload_timer = 0.0
    tap_consumed = false
    _sync_weapon_visual()
    var w: Dictionary = weapon_defs[current_idx]
    weapon_switched.emit(String(w["name"]))
    _emit_ammo()
    return get_current_info()

func start_reload():
    if not combat_enabled or is_reloading:
        return
    var w: Dictionary = weapon_defs[current_idx]
    var cur: int = mag_ammo[current_idx]
    var res: int = reserve_ammo[current_idx]
    var max_mag: int = int(w["mag_size"])
    if cur >= max_mag or res <= 0:
        return
    is_reloading = true
    reload_timer = float(w["reload_time"])
    _emit_ammo()

func get_current_info() -> Dictionary:
    var w: Dictionary = weapon_defs[current_idx]
    return {
        "name": String(w["name"]),
        "current": int(mag_ammo[current_idx]),
        "reserve": int(reserve_ammo[current_idx]),
        "reloading": is_reloading
    }

func _emit_ammo():
    var w: Dictionary = weapon_defs[current_idx]
    ammo_changed.emit(int(mag_ammo[current_idx]), int(reserve_ammo[current_idx]), String(w["name"]), is_reloading)

func _process(dt: float):
    _update_pools(dt)
    if fire_cooldown > 0.0:
        fire_cooldown -= dt

    if is_reloading:
        reload_timer -= dt
        if reload_timer <= 0.0:
            _finish_reload()
        return

    if not combat_enabled or not is_holding_fire:
        return

    var w: Dictionary = weapon_defs[current_idx]
    var is_auto: bool = bool(w["auto"])
    if not is_auto and tap_consumed:
        return

    if fire_cooldown <= 0.0:
        _fire_shot()
        if not is_auto:
            tap_consumed = true

func _finish_reload():
    var w: Dictionary = weapon_defs[current_idx]
    var max_mag: int = int(w["mag_size"])
    var cur: int = mag_ammo[current_idx]
    var res: int = reserve_ammo[current_idx]
    var needed = max_mag - cur
    var take = mini(needed, res)
    mag_ammo[current_idx] = cur + take
    reserve_ammo[current_idx] = res - take
    is_reloading = false
    reload_timer = 0.0
    _emit_ammo()

func _fire_shot():
    var cur: int = mag_ammo[current_idx]
    if cur <= 0:
        start_reload()
        return

    var w: Dictionary = weapon_defs[current_idx]
    mag_ammo[current_idx] = cur - 1
    fire_cooldown = float(w["fire_rate"])

    if not is_instance_valid(player_ctrl):
        return
    var p_node: CharacterBody3D = player_ctrl.get_player_node()
    if not is_instance_valid(p_node):
        return

    var aim: Dictionary = player_ctrl.get_aim_origin_and_dir()
    var origin: Vector3 = aim["origin"]
    var base_dir: Vector3 = aim["direction"]
    var muzzle: Vector3 = player_ctrl.get_muzzle_position()
    var space = p_node.get_world_3d().direct_space_state
    var pellets: int = int(w["pellets"])
    var spread: float = float(w["spread"])
    var max_range: float = float(w["range"])
    var dmg: float = float(w["damage"])

    for p in range(pellets):
        var dir = base_dir
        if spread > 0.0:
            dir = (base_dir + Vector3(
                randf_range(-spread, spread),
                randf_range(-spread, spread),
                randf_range(-spread, spread)
            )).normalized()

        var target_end = origin + dir * max_range
        var q = PhysicsRayQueryParameters3D.create(origin, target_end)
        q.exclude = [p_node.get_rid()]
        var hit = space.intersect_ray(q)
        if not hit.is_empty():
            var hit_pos: Vector3 = hit["position"]
            _spawn_impact(hit_pos)
            if p == 0:
                _spawn_tracer(muzzle, hit_pos)
            var collider = hit["collider"]
            if is_instance_valid(collider) and collider.has_meta("entity_node"):
                var ent = collider.get_meta("entity_node")
                if is_instance_valid(ent) and ent.has_method("take_damage"):
                    var killed: bool = ent.take_damage(dmg, hit_pos, "PLAYER")
                    var tname = "TARGET"
                    if collider.has_meta("entity_type"):
                        tname = String(collider.get_meta("entity_type")).to_upper()
                    hit_confirmed.emit(killed, tname)
        else:
            if p == 0:
                _spawn_tracer(muzzle, target_end)

    var r_pitch: float = float(w["recoil_pitch"])
    var r_yaw: float = float(w["recoil_yaw"])
    player_ctrl.apply_recoil(r_pitch, randf_range(-r_yaw, r_yaw))

    _emit_ammo()
    if mag_ammo[current_idx] == 0 and reserve_ammo[current_idx] > 0:
        start_reload()

func _spawn_impact(pos: Vector3):
    var mi: MeshInstance3D = impact_pool[impact_cursor]
    if is_instance_valid(mi):
        mi.global_position = pos
        mi.visible = true
        impact_timers[impact_cursor] = 0.14
    impact_cursor = (impact_cursor + 1) % IMPACT_POOL_SIZE

func _spawn_tracer(from_pos: Vector3, to_pos: Vector3):
    var mi: MeshInstance3D = tracer_pool[tracer_cursor]
    if is_instance_valid(mi):
        var diff = to_pos - from_pos
        var dist = diff.length()
        if dist > 0.2:
            var mid = (from_pos + to_pos) * 0.5
            mi.global_position = mid
            mi.look_at(to_pos, Vector3.UP)
            mi.scale = Vector3(1.0, 1.0, minf(dist, 120.0))
            mi.visible = true
            tracer_timers[tracer_cursor] = 0.06
    tracer_cursor = (tracer_cursor + 1) % TRACER_POOL_SIZE

func _update_pools(dt: float):
    for i in range(IMPACT_POOL_SIZE):
        if impact_timers[i] > 0.0:
            impact_timers[i] -= dt
            if impact_timers[i] <= 0.0 and is_instance_valid(impact_pool[i]):
                impact_pool[i].visible = false
    for j in range(TRACER_POOL_SIZE):
        if tracer_timers[j] > 0.0:
            tracer_timers[j] -= dt
            if tracer_timers[j] <= 0.0 and is_instance_valid(tracer_pool[j]):
                tracer_pool[j].visible = false

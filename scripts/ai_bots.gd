extends Node

signal bot_count_changed(alive: int, total: int)
signal kills_changed(kills: int)
signal all_bots_defeated()

class BotEntity:
    extends CharacterBody3D

    var bot_name := "BOT"
    var max_hp := 100.0
    var hp := 100.0
    var is_alive := true
    var manager: Node
    var body_mesh: MeshInstance3D
    var mat_body: StandardMaterial3D
    var base_color := Color(0.85, 0.28, 0.16)
    var flash_timer := 0.0

    var patrol_target := Vector3.ZERO
    var patrol_timer := 0.0
    var shoot_cooldown := 1.0
    var ai_tick := 0.0
    var strafe_sign := 1.0

    func take_damage(amount: float, _hit_pos: Vector3, _source: String) -> bool:
        if not is_alive:
            return false
        hp -= amount
        flash_timer = 0.12
        if is_instance_valid(mat_body):
            mat_body.albedo_color = Color(1.0, 0.95, 0.9)
        if hp <= 0.0:
            is_alive = false
            visible = false
            collision_layer = 0
            collision_mask = 0
            if is_instance_valid(manager):
                manager._on_bot_killed(self)
            return true
        return false

class DummyEntity:
    extends StaticBody3D

    var max_hp := 60.0
    var hp := 60.0
    var is_down := false
    var respawn_timer := 0.0
    var target_mat: StandardMaterial3D
    var base_color := Color(0.92, 0.35, 0.18)
    var flash_timer := 0.0

    func take_damage(amount: float, _hit_pos: Vector3, _source: String) -> bool:
        if is_down:
            return false
        hp -= amount
        flash_timer = 0.12
        if is_instance_valid(target_mat):
            target_mat.albedo_color = Color(1.0, 1.0, 1.0)
        if hp <= 0.0:
            is_down = true
            respawn_timer = 3.0
            scale.y = 0.15
            return true
        return false

var world_root: Node3D
var player_ctrl: Node
var health_sys: Node
var height_fn: Callable

var bots: Array = []
var dummies: Array = []
var total_bots := 0
var alive_bots := 0
var kills := 0
var combat_active := false

const BOT_SPEED := 3.8
const BOT_DETECT_RANGE := 90.0
const BOT_SHOOT_RANGE := 55.0
const BOT_DAMAGE := 7.0
const BOT_FIRE_INTERVAL := 1.05
const BOT_ACCURACY_CHANCE := 0.42

func setup(p_world_root: Node3D, p_player_ctrl: Node, p_health_sys: Node, p_height_fn: Callable):
    world_root = p_world_root
    player_ctrl = p_player_ctrl
    health_sys = p_health_sys
    height_fn = p_height_fn

func set_combat_active(active: bool):
    combat_active = active

func clear_bots():
    for b in bots:
        if is_instance_valid(b):
            b.queue_free()
    bots.clear()
    total_bots = 0
    alive_bots = 0
    kills = 0
    bot_count_changed.emit(0, 0)
    kills_changed.emit(0)

func clear_dummies():
    for d in dummies:
        if is_instance_valid(d):
            d.queue_free()
    dummies.clear()

func clear_all():
    clear_bots()
    clear_dummies()

func get_alive_count() -> int:
    return alive_bots

func get_total_count() -> int:
    return total_bots

func get_kills() -> int:
    return kills

func spawn_dummies(center_xz: Vector2, count: int):
    clear_dummies()
    for i in range(count):
        var angle = -0.7 + (1.4 / float(maxi(count - 1, 1))) * float(i)
        var dist = 14.0 + float(i % 2) * 8.0
        var x = center_xz.x + sin(angle) * dist
        var z = center_xz.y - cos(angle) * dist
        var y = 0.0
        if height_fn.is_valid():
            y = float(height_fn.call(x, z))
        var d = _create_dummy(Vector3(x, y, z), i + 1)
        world_root.add_child(d)
        dummies.append(d)

func _create_dummy(pos: Vector3, idx: int) -> DummyEntity:
    var dummy = DummyEntity.new()
    dummy.name = "TargetDummy_%d" % idx
    dummy.position = pos
    dummy.set_meta("entity_node", dummy)
    dummy.set_meta("entity_type", "dummy")

    var cs = CollisionShape3D.new()
    var box_s = BoxShape3D.new()
    box_s.size = Vector3(0.9, 1.8, 0.4)
    cs.shape = box_s
    cs.position = Vector3(0.0, 0.9, 0.0)
    dummy.add_child(cs)

    var mat = StandardMaterial3D.new()
    mat.albedo_color = dummy.base_color
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    dummy.target_mat = mat

    var board = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = Vector3(0.85, 1.5, 0.16)
    board.mesh = bm
    board.material_override = mat
    board.position = Vector3(0.0, 1.0, 0.0)
    dummy.add_child(board)

    var bull_mat = StandardMaterial3D.new()
    bull_mat.albedo_color = Color(0.95, 0.95, 0.95)
    bull_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    var bull = MeshInstance3D.new()
    var bull_m = BoxMesh.new()
    bull_m.size = Vector3(0.32, 0.32, 0.2)
    bull.mesh = bull_m
    bull.material_override = bull_mat
    bull.position = Vector3(0.0, 1.22, 0.0)
    dummy.add_child(bull)

    var post_mat = StandardMaterial3D.new()
    post_mat.albedo_color = Color(0.35, 0.24, 0.14)
    post_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    var post = MeshInstance3D.new()
    var pm = BoxMesh.new()
    pm.size = Vector3(0.14, 0.5, 0.14)
    post.mesh = pm
    post.material_override = post_mat
    post.position = Vector3(0.0, 0.25, 0.0)
    dummy.add_child(post)

    var lbl = Label3D.new()
    lbl.text = "DUMMY"
    lbl.position = Vector3(0.0, 2.05, 0.0)
    lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    lbl.font_size = 40
    lbl.pixel_size = 0.008
    lbl.modulate = Color(1.0, 0.95, 0.4)
    dummy.add_child(lbl)

    return dummy

func spawn_bots(center_xz: Vector2, count: int):
    clear_bots()
    total_bots = count
    alive_bots = count
    kills = 0
    for i in range(count):
        var angle = (TAU / float(maxi(count, 1))) * float(i) + randf_range(-0.25, 0.25)
        var dist = randf_range(24.0, 62.0)
        var x = center_xz.x + cos(angle) * dist
        var z = center_xz.y + sin(angle) * dist
        var y = 2.0
        if height_fn.is_valid():
            y = float(height_fn.call(x, z)) + 1.5
        var b = _create_bot(Vector3(x, y, z), i + 1)
        world_root.add_child(b)
        bots.append(b)
    bot_count_changed.emit(alive_bots, total_bots)
    kills_changed.emit(kills)

func _create_bot(pos: Vector3, idx: int) -> BotEntity:
    var bot = BotEntity.new()
    bot.name = "BOT_%d" % idx
    bot.bot_name = "BOT %d" % idx
    bot.manager = self
    bot.position = pos
    bot.strafe_sign = -1.0 if idx % 2 == 0 else 1.0
    bot.shoot_cooldown = randf_range(0.6, 1.4)
    bot.patrol_target = pos
    bot.set_meta("entity_node", bot)
    bot.set_meta("entity_type", "bot")

    var cs = CollisionShape3D.new()
    var cap = CapsuleShape3D.new()
    cap.radius = 0.42
    cap.height = 1.8
    cs.shape = cap
    cs.position.y = 0.9
    bot.add_child(cs)

    var mat_b = StandardMaterial3D.new()
    mat_b.albedo_color = bot.base_color
    mat_b.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    bot.mat_body = mat_b

    var torso = MeshInstance3D.new()
    var tm = BoxMesh.new()
    tm.size = Vector3(0.58, 0.68, 0.34)
    torso.mesh = tm
    torso.material_override = mat_b
    torso.position = Vector3(0.0, 1.08, 0.0)
    bot.add_child(torso)
    bot.body_mesh = torso

    var head_mat = StandardMaterial3D.new()
    head_mat.albedo_color = Color(0.22, 0.22, 0.24)
    head_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    var head = MeshInstance3D.new()
    var hm = BoxMesh.new()
    hm.size = Vector3(0.36, 0.36, 0.36)
    head.mesh = hm
    head.material_override = head_mat
    head.position = Vector3(0.0, 1.6, 0.0)
    bot.add_child(head)

    var leg_mat = StandardMaterial3D.new()
    leg_mat.albedo_color = Color(0.18, 0.16, 0.16)
    leg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    var legs = MeshInstance3D.new()
    var lm = BoxMesh.new()
    lm.size = Vector3(0.46, 0.72, 0.26)
    legs.mesh = lm
    legs.material_override = leg_mat
    legs.position = Vector3(0.0, 0.36, 0.0)
    bot.add_child(legs)

    var lbl = Label3D.new()
    lbl.text = "BOT"
    lbl.position = Vector3(0.0, 2.15, 0.0)
    lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    lbl.font_size = 44
    lbl.pixel_size = 0.009
    lbl.modulate = Color(1.0, 0.35, 0.25)
    bot.add_child(lbl)

    return bot

func _on_bot_killed(bot: BotEntity):
    kills += 1
    alive_bots = maxi(0, alive_bots - 1)
    bot_count_changed.emit(alive_bots, total_bots)
    kills_changed.emit(kills)
    if is_instance_valid(health_sys) and randf() < 0.45:
        health_sys.drop_medkit_at(bot.global_position + Vector3(0.0, 0.65, 0.0))
    if alive_bots <= 0 and total_bots > 0:
        all_bots_defeated.emit()

func _physics_process(dt: float):
    for d in dummies:
        if not is_instance_valid(d):
            continue
        if d.flash_timer > 0.0:
            d.flash_timer -= dt
            if d.flash_timer <= 0.0 and is_instance_valid(d.target_mat):
                d.target_mat.albedo_color = d.base_color
        if d.is_down:
            d.respawn_timer -= dt
            if d.respawn_timer <= 0.0:
                d.is_down = false
                d.hp = d.max_hp
                d.scale.y = 1.0

    if not combat_active or not is_instance_valid(player_ctrl):
        return
    var p_node: CharacterBody3D = player_ctrl.get_player_node()
    if not is_instance_valid(p_node):
        return
    var p_pos: Vector3 = p_node.global_position
    var space = p_node.get_world_3d().direct_space_state

    for b in bots:
        if not is_instance_valid(b) or not b.is_alive:
            continue
        if b.flash_timer > 0.0:
            b.flash_timer -= dt
            if b.flash_timer <= 0.0 and is_instance_valid(b.mat_body):
                b.mat_body.albedo_color = b.base_color

        var to_p = p_pos - b.global_position
        var flat_to_p = Vector3(to_p.x, 0.0, to_p.z)
        var dist = flat_to_p.length()

        var move_dir = Vector3.ZERO
        if dist < BOT_DETECT_RANGE:
            var dir_to_p = flat_to_p.normalized() if dist > 0.01 else Vector3.FORWARD
            b.look_at(Vector3(p_pos.x, b.global_position.y, p_pos.z), Vector3.UP)
            if dist > 18.0:
                move_dir = dir_to_p
            elif dist < 9.0:
                move_dir = -dir_to_p
            else:
                move_dir = Vector3(-dir_to_p.z, 0.0, dir_to_p.x) * b.strafe_sign

            b.shoot_cooldown -= dt
            if dist < BOT_SHOOT_RANGE and b.shoot_cooldown <= 0.0:
                b.shoot_cooldown = BOT_FIRE_INTERVAL + randf_range(-0.2, 0.35)
                _try_bot_shoot(b, p_node, space)
        else:
            b.patrol_timer -= dt
            if b.patrol_timer <= 0.0:
                b.patrol_timer = randf_range(3.0, 6.0)
                var px = b.global_position.x + randf_range(-18.0, 18.0)
                var pz = b.global_position.z + randf_range(-18.0, 18.0)
                b.patrol_target = Vector3(px, b.global_position.y, pz)
            var to_pat = Vector3(b.patrol_target.x - b.global_position.x, 0.0, b.patrol_target.z - b.global_position.z)
            if to_pat.length() > 1.5:
                move_dir = to_pat.normalized()
                b.look_at(Vector3(b.patrol_target.x, b.global_position.y, b.patrol_target.z), Vector3.UP)

        b.velocity.x = move_dir.x * BOT_SPEED
        b.velocity.z = move_dir.z * BOT_SPEED
        if b.is_on_floor():
            b.velocity.y = 0.0
        else:
            b.velocity.y -= 20.0 * dt
        b.move_and_slide()

func _try_bot_shoot(bot: BotEntity, p_node: CharacterBody3D, space: PhysicsDirectSpaceState3D):
    if not is_instance_valid(health_sys):
        return
    if health_sys.is_dead:
        return
    var from_pos = bot.global_position + Vector3(0.0, 1.35, 0.0)
    var to_pos = p_node.global_position + Vector3(0.0, 1.15, 0.0)
    var q = PhysicsRayQueryParameters3D.create(from_pos, to_pos)
    q.exclude = [bot.get_rid()]
    var hit = space.intersect_ray(q)
    if hit.is_empty():
        return
    if hit["collider"] == p_node:
        if randf() <= BOT_ACCURACY_CHANCE:
            health_sys.take_damage(BOT_DAMAGE, bot.bot_name)

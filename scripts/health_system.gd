extends Node

signal health_changed(hp: float, max_hp: float)
signal medkits_changed(count: int)
signal heal_state_changed(is_healing: bool, progress: float)
signal player_died(killer_name: String)

const MAX_HP := 100.0
const MAX_MEDKITS := 5
const HEAL_AMOUNT := 45.0
const HEAL_DURATION := 1.6
const PICKUP_RADIUS := 2.4

var world_root: Node3D
var player_ctrl: Node
var height_fn: Callable

var hp := MAX_HP
var medkits := 2
var is_dead := false
var is_healing := false
var heal_timer := 0.0
var active := false

var medkit_nodes: Array = []

func setup(p_world_root: Node3D, p_player_ctrl: Node, p_height_fn: Callable):
    world_root = p_world_root
    player_ctrl = p_player_ctrl
    height_fn = p_height_fn

func set_active(p_active: bool):
    active = p_active
    if not active:
        cancel_heal()

func reset_for_match():
    hp = MAX_HP
    medkits = 2
    is_dead = false
    is_healing = false
    heal_timer = 0.0
    health_changed.emit(hp, MAX_HP)
    medkits_changed.emit(medkits)
    heal_state_changed.emit(false, 0.0)

func respawn_player():
    hp = MAX_HP
    is_dead = false
    is_healing = false
    heal_timer = 0.0
    health_changed.emit(hp, MAX_HP)
    heal_state_changed.emit(false, 0.0)

func take_damage(amount: float, killer_name: String = "BOT"):
    if not active or is_dead or amount <= 0.0:
        return
    hp = maxf(0.0, hp - amount)
    health_changed.emit(hp, MAX_HP)
    if hp <= 0.0:
        is_dead = true
        cancel_heal()
        player_died.emit(killer_name)

func start_heal() -> bool:
    if not active or is_dead or is_healing:
        return false
    if medkits <= 0 or hp >= MAX_HP:
        return false
    is_healing = true
    heal_timer = 0.0
    heal_state_changed.emit(true, 0.0)
    return true

func cancel_heal():
    if not is_healing:
        return
    is_healing = false
    heal_timer = 0.0
    heal_state_changed.emit(false, 0.0)

func clear_medkits():
    for m in medkit_nodes:
        if is_instance_valid(m):
            m.queue_free()
    medkit_nodes.clear()

func spawn_medkits(center_xz: Vector2, count: int):
    clear_medkits()
    for i in range(count):
        var angle = (TAU / float(maxi(count, 1))) * float(i) + randf_range(-0.3, 0.3)
        var dist = randf_range(8.0, 32.0)
        var x = center_xz.x + cos(angle) * dist
        var z = center_xz.y + sin(angle) * dist
        var y = 0.8
        if height_fn.is_valid():
            y = float(height_fn.call(x, z)) + 0.7
        drop_medkit_at(Vector3(x, y, z))

func drop_medkit_at(pos: Vector3):
    var root = Node3D.new()
    root.name = "MedkitPickup"
    root.position = pos

    var white_mat = StandardMaterial3D.new()
    white_mat.albedo_color = Color(0.95, 0.95, 0.95)
    white_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

    var red_mat = StandardMaterial3D.new()
    red_mat.albedo_color = Color(0.9, 0.16, 0.16)
    red_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

    var box = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = Vector3(0.55, 0.32, 0.45)
    box.mesh = bm
    box.material_override = white_mat
    root.add_child(box)

    var cross_a = MeshInstance3D.new()
    var cma = BoxMesh.new()
    cma.size = Vector3(0.28, 0.35, 0.09)
    cross_a.mesh = cma
    cross_a.material_override = red_mat
    root.add_child(cross_a)

    var cross_b = MeshInstance3D.new()
    var cmb = BoxMesh.new()
    cmb.size = Vector3(0.09, 0.35, 0.28)
    cross_b.mesh = cmb
    cross_b.material_override = red_mat
    root.add_child(cross_b)

    world_root.add_child(root)
    medkit_nodes.append(root)

func _process(dt: float):
    if not active or is_dead:
        return

    if is_healing:
        heal_timer += dt
        var prog = clampf(heal_timer / HEAL_DURATION, 0.0, 1.0)
        heal_state_changed.emit(true, prog)
        if heal_timer >= HEAL_DURATION:
            medkits = maxi(0, medkits - 1)
            hp = minf(MAX_HP, hp + HEAL_AMOUNT)
            is_healing = false
            heal_timer = 0.0
            medkits_changed.emit(medkits)
            health_changed.emit(hp, MAX_HP)
            heal_state_changed.emit(false, 0.0)

    if not is_instance_valid(player_ctrl):
        return
    var p_pos: Vector3 = player_ctrl.get_player_position()
    for i in range(medkit_nodes.size() - 1, -1, -1):
        var m = medkit_nodes[i]
        if not is_instance_valid(m):
            medkit_nodes.remove_at(i)
            continue
        m.rotate_y(dt * 1.8)
        if medkits < MAX_MEDKITS and m.global_position.distance_to(p_pos) < PICKUP_RADIUS:
            medkits += 1
            medkits_changed.emit(medkits)
            m.queue_free()
            medkit_nodes.remove_at(i)

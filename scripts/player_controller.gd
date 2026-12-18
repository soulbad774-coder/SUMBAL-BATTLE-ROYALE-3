extends Node

const WALK_SPEED := 6.0
const SPRINT_SPEED := 10.5
const CROUCH_SPEED := 3.2
const ACCEL := 14.0
const DECEL := 16.0
const GRAVITY := 20.0
const JUMP_VEL := 7.2

const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.15
const STAND_EYE_Y := 1.6
const CROUCH_EYE_Y := 0.98

const TPS_OFFSET := Vector3(0.65, 0.45, 3.6)

var world_root: Node3D
var player: CharacterBody3D
var col_shape: CollisionShape3D
var capsule: CapsuleShape3D
var cam: Camera3D
var body_root: Node3D
var fp_gun: MeshInstance3D
var tps_gun: MeshInstance3D

var input_enabled := false
var move_vec := Vector2.ZERO
var yaw := 0.0
var pitch := 0.0
var recoil_pitch := 0.0
var recoil_yaw := 0.0

var jump_req := false
var is_sprinting := false
var is_crouching := false
var is_tps := false

var cur_eye_y := STAND_EYE_Y
var cur_speed := 0.0

func setup(p_world_root: Node3D, initial_spawn: Vector3):
    world_root = p_world_root
    player = CharacterBody3D.new()
    player.name = "Player"
    player.set_meta("entity_type", "player")

    col_shape = CollisionShape3D.new()
    capsule = CapsuleShape3D.new()
    capsule.radius = 0.4
    capsule.height = STAND_HEIGHT
    col_shape.shape = capsule
    col_shape.position.y = STAND_HEIGHT * 0.5
    player.add_child(col_shape)

    body_root = _build_lowpoly_body()
    body_root.visible = false
    player.add_child(body_root)

    cam = Camera3D.new()
    cam.name = "PlayerCamera"
    cam.position = Vector3(0.0, STAND_EYE_Y, 0.0)
    cam.far = 1500.0
    player.add_child(cam)

    fp_gun = _make_box_mesh(Vector3(0.09, 0.11, 0.55), Color(0.18, 0.2, 0.22))
    fp_gun.position = Vector3(0.28, -0.22, -0.45)
    cam.add_child(fp_gun)

    player.position = initial_spawn
    world_root.add_child(player)

func _build_lowpoly_body() -> Node3D:
    var root = Node3D.new()
    root.name = "PlayerBodyVisual"

    var torso = _make_box_mesh(Vector3(0.55, 0.65, 0.3), Color(0.18, 0.45, 0.72))
    torso.position = Vector3(0.0, 1.08, 0.0)
    root.add_child(torso)

    var head = _make_box_mesh(Vector3(0.32, 0.32, 0.32), Color(0.86, 0.72, 0.58))
    head.position = Vector3(0.0, 1.58, 0.0)
    root.add_child(head)

    var helmet = _make_box_mesh(Vector3(0.35, 0.14, 0.35), Color(0.15, 0.28, 0.18))
    helmet.position = Vector3(0.0, 1.72, 0.0)
    root.add_child(helmet)

    var leg_l = _make_box_mesh(Vector3(0.2, 0.72, 0.22), Color(0.22, 0.24, 0.28))
    leg_l.position = Vector3(-0.14, 0.38, 0.0)
    root.add_child(leg_l)

    var leg_r = _make_box_mesh(Vector3(0.2, 0.72, 0.22), Color(0.22, 0.24, 0.28))
    leg_r.position = Vector3(0.14, 0.38, 0.0)
    root.add_child(leg_r)

    var arm_l = _make_box_mesh(Vector3(0.16, 0.56, 0.18), Color(0.18, 0.45, 0.72))
    arm_l.position = Vector3(-0.36, 1.06, 0.0)
    root.add_child(arm_l)

    var arm_r = _make_box_mesh(Vector3(0.16, 0.56, 0.18), Color(0.18, 0.45, 0.72))
    arm_r.position = Vector3(0.36, 1.06, -0.08)
    root.add_child(arm_r)

    tps_gun = _make_box_mesh(Vector3(0.08, 0.1, 0.55), Color(0.18, 0.2, 0.22))
    tps_gun.position = Vector3(0.36, 1.06, -0.45)
    root.add_child(tps_gun)

    return root

func _make_box_mesh(sz: Vector3, col: Color) -> MeshInstance3D:
    var mi = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = sz
    mi.mesh = bm
    var mat = StandardMaterial3D.new()
    mat.albedo_color = col
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mi.material_override = mat
    return mi

func set_weapon_visual(col: Color, length_z: float):
    if is_instance_valid(fp_gun):
        var bm_fp = fp_gun.mesh as BoxMesh
        if bm_fp != null:
            bm_fp.size = Vector3(0.09, 0.11, length_z)
        var mat_fp = fp_gun.material_override as StandardMaterial3D
        if mat_fp != null:
            mat_fp.albedo_color = col
    if is_instance_valid(tps_gun):
        var bm_tps = tps_gun.mesh as BoxMesh
        if bm_tps != null:
            bm_tps.size = Vector3(0.08, 0.1, length_z)
        var mat_tps = tps_gun.material_override as StandardMaterial3D
        if mat_tps != null:
            mat_tps.albedo_color = col

func set_input_enabled(enabled: bool):
    input_enabled = enabled
    if not enabled:
        move_vec = Vector2.ZERO
        is_sprinting = false
        jump_req = false

func set_move_vector(vec: Vector2):
    move_vec = vec.limit_length(1.0)

func add_look_delta(dx: float, dy: float):
    yaw -= dx * 0.004
    pitch = clampf(pitch - dy * 0.004, -1.35, 1.35)

func request_jump():
    if input_enabled and not is_crouching:
        jump_req = true

func set_sprinting(active: bool):
    is_sprinting = active

func toggle_crouch() -> bool:
    is_crouching = not is_crouching
    if is_crouching:
        is_sprinting = false
    return is_crouching

func toggle_camera_mode() -> bool:
    is_tps = not is_tps
    if is_instance_valid(body_root):
        body_root.visible = is_tps
    if is_instance_valid(fp_gun):
        fp_gun.visible = not is_tps
    return is_tps

func apply_recoil(pitch_kick: float, yaw_kick: float):
    recoil_pitch = clampf(recoil_pitch + pitch_kick, -0.25, 0.25)
    recoil_yaw = clampf(recoil_yaw + yaw_kick, -0.15, 0.15)

func get_aim_origin_and_dir() -> Dictionary:
    if not is_instance_valid(cam):
        return {"origin": Vector3.ZERO, "direction": Vector3.FORWARD}
    var dir = -cam.global_transform.basis.z
    return {
        "origin": cam.global_position,
        "direction": dir.normalized()
    }

func get_muzzle_position() -> Vector3:
    if is_instance_valid(fp_gun) and fp_gun.visible:
        return fp_gun.global_position + (-cam.global_transform.basis.z * 0.25)
    if is_instance_valid(tps_gun) and tps_gun.visible:
        return tps_gun.global_position + (-player.global_transform.basis.z * 0.25)
    return cam.global_position

func reset_to_spawn(pos: Vector3):
    if not is_instance_valid(player):
        return
    player.position = pos
    player.velocity = Vector3.ZERO
    yaw = 0.0
    pitch = 0.0
    recoil_pitch = 0.0
    recoil_yaw = 0.0
    is_crouching = false
    is_sprinting = false
    jump_req = false
    move_vec = Vector2.ZERO

func get_player_position() -> Vector3:
    if is_instance_valid(player):
        return player.global_position
    return Vector3.ZERO

func get_camera_node() -> Camera3D:
    return cam

func get_player_node() -> CharacterBody3D:
    return player

func _physics_process(dt: float):
    if not is_instance_valid(player) or not is_instance_valid(cam):
        return

    recoil_pitch = lerpf(recoil_pitch, 0.0, clampf(dt * 12.0, 0.0, 1.0))
    recoil_yaw = lerpf(recoil_yaw, 0.0, clampf(dt * 12.0, 0.0, 1.0))

    var target_h = CROUCH_HEIGHT if is_crouching else STAND_HEIGHT
    capsule.height = lerpf(capsule.height, target_h, clampf(dt * 12.0, 0.0, 1.0))
    col_shape.position.y = capsule.height * 0.5

    var target_eye = CROUCH_EYE_Y if is_crouching else STAND_EYE_Y
    cur_eye_y = lerpf(cur_eye_y, target_eye, clampf(dt * 12.0, 0.0, 1.0))

    if is_instance_valid(body_root):
        var body_scale_y = 0.68 if is_crouching else 1.0
        body_root.scale.y = lerpf(body_root.scale.y, body_scale_y, clampf(dt * 12.0, 0.0, 1.0))

    player.rotation.y = yaw + recoil_yaw
    cam.rotation.x = clampf(pitch + recoil_pitch, -1.4, 1.4)

    _update_camera_position(dt)

    var inp = Vector2.ZERO
    if input_enabled:
        inp = (move_vec + Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")).limit_length(1.0)
        if Input.is_action_just_pressed("ui_accept"):
            request_jump()

    var target_speed = WALK_SPEED
    if is_crouching:
        target_speed = CROUCH_SPEED
    elif is_sprinting and inp.length() > 0.1:
        target_speed = SPRINT_SPEED

    var desired_speed = target_speed * inp.length()
    var rate = ACCEL if desired_speed > cur_speed else DECEL
    cur_speed = lerpf(cur_speed, desired_speed, clampf(dt * rate, 0.0, 1.0))

    var move_dir = Vector3.ZERO
    if inp.length() > 0.01:
        move_dir = (player.global_transform.basis * Vector3(inp.x, 0.0, inp.y)).normalized()

    player.velocity.x = move_dir.x * cur_speed
    player.velocity.z = move_dir.z * cur_speed

    if player.is_on_floor():
        player.velocity.y = 0.0
        if jump_req and input_enabled:
            player.velocity.y = JUMP_VEL
    else:
        player.velocity.y -= GRAVITY * dt
    jump_req = false

    player.move_and_slide()

func _update_camera_position(dt: float):
    if not is_tps:
        cam.position = cam.position.lerp(Vector3(0.0, cur_eye_y, 0.0), clampf(dt * 18.0, 0.0, 1.0))
        return

    var desired_local = Vector3(TPS_OFFSET.x, cur_eye_y + TPS_OFFSET.y, TPS_OFFSET.z)
    var pivot_world = player.global_position + Vector3(0.0, cur_eye_y, 0.0)
    var desired_world = player.to_global(desired_local)

    var space = player.get_world_3d().direct_space_state
    var q = PhysicsRayQueryParameters3D.create(pivot_world, desired_world)
    q.exclude = [player.get_rid()]
    var hit = space.intersect_ray(q)
    if not hit.is_empty():
        var hit_pos: Vector3 = hit["position"]
        var safe_world = hit_pos + (pivot_world - desired_world).normalized() * 0.25
        cam.global_position = cam.global_position.lerp(safe_world, clampf(dt * 20.0, 0.0, 1.0))
    else:
        cam.position = cam.position.lerp(desired_local, clampf(dt * 18.0, 0.0, 1.0))

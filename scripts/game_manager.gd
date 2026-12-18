extends Node

const OFFLINE_BOT_COUNT := 8
const TRAINING_DUMMY_COUNT := 5
const MEDKIT_SPAWN_COUNT := 6

enum State { MENU, PLAYING, DEAD, RESULT }

var world_root: Node3D
var player_ctrl: Node
var weapon_sys: Node
var health_sys: Node
var bot_mgr: Node
var hud: CanvasLayer
var spawn_pos := Vector3.ZERO

var state := State.MENU
var current_mode := "OFFLINE"

var move_id := -1
var look_id := -1
var sprint_id := -1
var fire_id := -1
var move_start := Vector2.ZERO

func setup(
    p_world_root: Node3D,
    p_player_ctrl: Node,
    p_weapon_sys: Node,
    p_health_sys: Node,
    p_bot_mgr: Node,
    p_hud: CanvasLayer,
    initial_spawn: Vector3
):
    world_root = p_world_root
    player_ctrl = p_player_ctrl
    weapon_sys = p_weapon_sys
    health_sys = p_health_sys
    bot_mgr = p_bot_mgr
    hud = p_hud
    spawn_pos = initial_spawn

    weapon_sys.ammo_changed.connect(_on_ammo_changed)
    weapon_sys.hit_confirmed.connect(_on_hit_confirmed)
    health_sys.health_changed.connect(_on_health_changed)
    health_sys.medkits_changed.connect(_on_medkits_changed)
    health_sys.heal_state_changed.connect(_on_heal_state_changed)
    health_sys.player_died.connect(_on_player_died)
    bot_mgr.bot_count_changed.connect(_on_bot_count_changed)
    bot_mgr.kills_changed.connect(_on_kills_changed)
    bot_mgr.all_bots_defeated.connect(_on_all_bots_defeated)

    hud.play_offline_pressed.connect(_start_offline_match)
    hud.training_pressed.connect(_start_training)
    hud.respawn_pressed.connect(_respawn)
    hud.play_again_pressed.connect(_play_again)
    hud.menu_pressed.connect(_go_to_menu)

    _go_to_menu()

func _reset_touches():
    move_id = -1
    look_id = -1
    sprint_id = -1
    fire_id = -1
    if is_instance_valid(player_ctrl):
        player_ctrl.set_move_vector(Vector2.ZERO)
        player_ctrl.set_sprinting(false)
    if is_instance_valid(weapon_sys):
        weapon_sys.set_firing(false)
    if is_instance_valid(hud):
        hud.set_button_active("RUN", false)
        hud.set_button_active("FIRE", false)

func _go_to_menu():
    state = State.MENU
    _reset_touches()
    player_ctrl.set_input_enabled(false)
    weapon_sys.set_combat_enabled(false)
    health_sys.set_active(false)
    bot_mgr.set_combat_active(false)
    bot_mgr.clear_all()
    health_sys.clear_medkits()
    hud.show_start_menu()

func _start_offline_match():
    current_mode = "OFFLINE"
    state = State.PLAYING
    _reset_touches()
    player_ctrl.reset_to_spawn(spawn_pos)
    weapon_sys.reset_weapons()
    health_sys.reset_for_match()

    var xz = Vector2(spawn_pos.x, spawn_pos.z)
    bot_mgr.spawn_dummies(xz, 2)
    bot_mgr.spawn_bots(xz, OFFLINE_BOT_COUNT)
    health_sys.spawn_medkits(xz, MEDKIT_SPAWN_COUNT)

    player_ctrl.set_input_enabled(true)
    weapon_sys.set_combat_enabled(true)
    health_sys.set_active(true)
    bot_mgr.set_combat_active(true)

    hud.set_mode_label("%s | OFFLINE BOTS" % ("TPS" if player_ctrl.is_tps else "FPS"))
    hud.set_button_active("CROUCH", false)
    hud.show_playing_hud(true)

func _start_training():
    current_mode = "TRAINING"
    state = State.PLAYING
    _reset_touches()
    player_ctrl.reset_to_spawn(spawn_pos)
    weapon_sys.reset_weapons()
    health_sys.reset_for_match()

    var xz = Vector2(spawn_pos.x, spawn_pos.z)
    bot_mgr.clear_bots()
    bot_mgr.spawn_dummies(xz, TRAINING_DUMMY_COUNT)
    health_sys.spawn_medkits(xz, 3)

    player_ctrl.set_input_enabled(true)
    weapon_sys.set_combat_enabled(true)
    health_sys.set_active(true)
    bot_mgr.set_combat_active(false)

    hud.set_mode_label("%s | TRAINING" % ("TPS" if player_ctrl.is_tps else "FPS"))
    hud.set_button_active("CROUCH", false)
    hud.show_playing_hud(false)

func _play_again():
    if current_mode == "TRAINING":
        _start_training()
    else:
        _start_offline_match()

func _respawn():
    if state != State.DEAD:
        return
    state = State.PLAYING
    _reset_touches()
    player_ctrl.reset_to_spawn(spawn_pos)
    weapon_sys.reset_weapons()
    health_sys.respawn_player()
    player_ctrl.set_input_enabled(true)
    weapon_sys.set_combat_enabled(true)
    health_sys.set_active(true)
    hud.set_button_active("CROUCH", false)
    hud.show_playing_hud(current_mode == "OFFLINE")

func _on_ammo_changed(current: int, reserve: int, weapon_name: String, reloading: bool):
    hud.update_ammo(current, reserve, weapon_name, reloading)

func _on_hit_confirmed(is_kill: bool, _target_name: String):
    hud.flash_hitmarker(is_kill)

func _on_health_changed(hp: float, max_hp: float):
    hud.update_health(hp, max_hp)

func _on_medkits_changed(count: int):
    hud.update_medkits(count)

func _on_heal_state_changed(is_healing: bool, progress: float):
    hud.update_heal_progress(is_healing, progress)

func _on_bot_count_changed(alive: int, total: int):
    hud.update_bots(alive, total, bot_mgr.get_kills())

func _on_kills_changed(kills: int):
    hud.update_bots(bot_mgr.get_alive_count(), bot_mgr.get_total_count(), kills)

func _on_player_died(killer_name: String):
    _reset_touches()
    player_ctrl.set_input_enabled(false)
    weapon_sys.set_combat_enabled(false)
    health_sys.set_active(false)
    if current_mode == "OFFLINE":
        state = State.RESULT
        bot_mgr.set_combat_active(false)
        hud.show_result_screen(
            false,
            "OFFLINE BOTS",
            bot_mgr.get_kills(),
            bot_mgr.get_alive_count(),
            bot_mgr.get_total_count()
        )
    else:
        state = State.DEAD
        hud.show_death_screen(killer_name, true)

func _on_all_bots_defeated():
    if current_mode != "OFFLINE" or state != State.PLAYING:
        return
    state = State.RESULT
    _reset_touches()
    player_ctrl.set_input_enabled(false)
    weapon_sys.set_combat_enabled(false)
    health_sys.set_active(false)
    bot_mgr.set_combat_active(false)
    hud.show_result_screen(
        true,
        "OFFLINE BOTS",
        bot_mgr.get_kills(),
        bot_mgr.get_alive_count(),
        bot_mgr.get_total_count()
    )

func handle_input(e: InputEvent):
    if state != State.PLAYING:
        return
    var half = hud.get_screen_half_x()

    if e is InputEventScreenTouch:
        if e.pressed:
            var btn = hud.hit_test_button(e.position)
            if btn != "":
                _handle_button_down(btn, e.index)
                return
            if e.position.x < half and move_id == -1:
                move_id = e.index
                move_start = e.position
            elif e.position.x >= half and look_id == -1:
                look_id = e.index
        else:
            if e.index == fire_id:
                fire_id = -1
                weapon_sys.set_firing(false)
                hud.set_button_active("FIRE", false)
            if e.index == sprint_id:
                sprint_id = -1
                player_ctrl.set_sprinting(false)
                hud.set_button_active("RUN", false)
            if e.index == move_id:
                move_id = -1
                player_ctrl.set_move_vector(Vector2.ZERO)
            if e.index == look_id:
                look_id = -1
    elif e is InputEventScreenDrag:
        if e.index == move_id:
            player_ctrl.set_move_vector((e.position - move_start) / 140.0)
        elif e.index == look_id:
            player_ctrl.add_look_delta(e.relative.x, e.relative.y)

func _handle_button_down(btn: String, finger_id: int):
    match btn:
        "JUMP":
            player_ctrl.request_jump()
        "RUN":
            sprint_id = finger_id
            player_ctrl.set_sprinting(true)
            hud.set_button_active("RUN", true)
        "CROUCH":
            var crouching = player_ctrl.toggle_crouch()
            hud.set_button_active("CROUCH", crouching)
            if crouching:
                hud.set_button_active("RUN", false)
        "CAM":
            var tps = player_ctrl.toggle_camera_mode()
            hud.update_cam_label(tps)
        "FIRE":
            fire_id = finger_id
            weapon_sys.set_firing(true)
            hud.set_button_active("FIRE", true)
        "RELOAD":
            weapon_sys.start_reload()
        "WEAP":
            weapon_sys.switch_weapon()
        "HEAL":
            health_sys.start_heal()

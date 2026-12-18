extends CanvasLayer

signal play_offline_pressed()
signal training_pressed()
signal respawn_pressed()
signal play_again_pressed()
signal menu_pressed()

var vp := Vector2(1280, 720)
var buttons: Dictionary = {}
var button_bgs: Dictionary = {}

var hud_root: Control
var menu_overlay: Control
var death_overlay: Control
var result_overlay: Control

var title_lbl: Label
var bots_lbl: Label
var mode_lbl: Label
var weapon_lbl: Label
var ammo_lbl: Label
var hp_fill: ColorRect
var hp_text: Label
var medkit_lbl: Label
var heal_bar_bg: ColorRect
var heal_bar_fill: ColorRect
var crosshair_parts: Array = []
var hitmarker_timer := 0.0

var death_detail_lbl: Label
var respawn_btn: Button
var result_title_lbl: Label
var result_stats_lbl: Label

func setup(house_count: int):
    vp = get_viewport().get_visible_rect().size
    _build_gameplay_hud(house_count)
    _build_start_menu()
    _build_death_overlay()
    _build_result_overlay()
    show_start_menu()

func get_screen_half_x() -> float:
    return vp.x * 0.5

func hit_test_button(pos: Vector2) -> String:
    for btn_name in buttons.keys():
        var r: Rect2 = buttons[btn_name]
        if r.has_point(pos):
            return String(btn_name)
    return ""

func set_button_active(btn_name: String, active: bool):
    if not button_bgs.has(btn_name):
        return
    var bg: ColorRect = button_bgs[btn_name]
    if not is_instance_valid(bg):
        return
    if btn_name == "FIRE":
        bg.color = Color(0.95, 0.3, 0.2, 0.58) if active else Color(0.85, 0.22, 0.16, 0.35)
    else:
        bg.color = Color(0.25, 0.78, 0.42, 0.52) if active else Color(1.0, 1.0, 1.0, 0.24)

func _add_touch_button(parent: Control, btn_name: String, r: Rect2, label_txt: String, font_sz: int, base_col: Color):
    var bg = ColorRect.new()
    bg.color = base_col
    bg.position = r.position
    bg.size = r.size
    bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(bg)

    var lb = Label.new()
    lb.text = label_txt
    lb.position = r.position
    lb.size = r.size
    lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    lb.add_theme_font_size_override("font_size", font_sz)
    lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(lb)

    buttons[btn_name] = r
    button_bgs[btn_name] = bg

func _build_gameplay_hud(house_count: int):
    hud_root = Control.new()
    hud_root.size = vp
    hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(hud_root)

    title_lbl = Label.new()
    title_lbl.text = "SUMBAL | houses: %d (satellite-detected, approximate)" % house_count
    title_lbl.position = Vector2(20, 10)
    title_lbl.add_theme_font_size_override("font_size", 24)
    title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(title_lbl)

    mode_lbl = Label.new()
    mode_lbl.text = "FPS | OFFLINE"
    mode_lbl.position = Vector2(20, 40)
    mode_lbl.add_theme_font_size_override("font_size", 22)
    mode_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(mode_lbl)

    bots_lbl = Label.new()
    bots_lbl.text = "BOTS ALIVE: 0/0 | KILLS: 0"
    bots_lbl.position = Vector2(20, 70)
    bots_lbl.add_theme_font_size_override("font_size", 26)
    bots_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
    bots_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(bots_lbl)

    weapon_lbl = Label.new()
    weapon_lbl.text = "AR-15"
    weapon_lbl.position = Vector2(vp.x - 290, 14)
    weapon_lbl.size = Vector2(270, 32)
    weapon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    weapon_lbl.add_theme_font_size_override("font_size", 26)
    weapon_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(weapon_lbl)

    ammo_lbl = Label.new()
    ammo_lbl.text = "30 / 120"
    ammo_lbl.position = Vector2(vp.x - 290, 44)
    ammo_lbl.size = Vector2(270, 38)
    ammo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    ammo_lbl.add_theme_font_size_override("font_size", 32)
    ammo_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(ammo_lbl)

    var hp_bg = ColorRect.new()
    hp_bg.color = Color(0.1, 0.1, 0.1, 0.7)
    hp_bg.position = Vector2(vp.x * 0.5 - 160, vp.y - 72)
    hp_bg.size = Vector2(320, 28)
    hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(hp_bg)

    hp_fill = ColorRect.new()
    hp_fill.color = Color(0.22, 0.82, 0.38, 0.95)
    hp_fill.position = Vector2(vp.x * 0.5 - 158, vp.y - 70)
    hp_fill.size = Vector2(316, 24)
    hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(hp_fill)

    hp_text = Label.new()
    hp_text.text = "HP 100 / 100"
    hp_text.position = Vector2(vp.x * 0.5 - 160, vp.y - 74)
    hp_text.size = Vector2(320, 30)
    hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    hp_text.add_theme_font_size_override("font_size", 20)
    hp_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(hp_text)

    medkit_lbl = Label.new()
    medkit_lbl.text = "MEDKITS: 2"
    medkit_lbl.position = Vector2(vp.x * 0.5 - 160, vp.y - 102)
    medkit_lbl.size = Vector2(320, 26)
    medkit_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    medkit_lbl.add_theme_font_size_override("font_size", 20)
    medkit_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(medkit_lbl)

    heal_bar_bg = ColorRect.new()
    heal_bar_bg.color = Color(0.05, 0.05, 0.05, 0.75)
    heal_bar_bg.position = Vector2(vp.x * 0.5 - 100, vp.y * 0.5 + 42)
    heal_bar_bg.size = Vector2(200, 14)
    heal_bar_bg.visible = false
    heal_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(heal_bar_bg)

    heal_bar_fill = ColorRect.new()
    heal_bar_fill.color = Color(0.3, 0.9, 0.55, 0.95)
    heal_bar_fill.position = Vector2(vp.x * 0.5 - 98, vp.y * 0.5 + 44)
    heal_bar_fill.size = Vector2(0, 10)
    heal_bar_fill.visible = false
    heal_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(heal_bar_fill)

    var cx = vp.x * 0.5
    var cy = vp.y * 0.5
    var c_rects = [
        Rect2(cx - 12, cy - 1.5, 8, 3),
        Rect2(cx + 4, cy - 1.5, 8, 3),
        Rect2(cx - 1.5, cy - 12, 3, 8),
        Rect2(cx - 1.5, cy + 4, 3, 8)
    ]
    for cr in c_rects:
        var p = ColorRect.new()
        p.color = Color(1.0, 1.0, 1.0, 0.85)
        p.position = cr.position
        p.size = cr.size
        p.mouse_filter = Control.MOUSE_FILTER_IGNORE
        hud_root.add_child(p)
        crosshair_parts.append(p)

    var at = Label.new()
    at.text = "Map: OpenStreetMap contributors (ODbL) | Buildings: Microsoft (ODbL) | Terrain: SRTM via AWS"
    at.position = Vector2(20, vp.y - 34)
    at.add_theme_font_size_override("font_size", 18)
    at.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_root.add_child(at)

    _add_touch_button(hud_root, "FIRE", Rect2(vp.x - 190, vp.y - 330, 155, 155), "FIRE", 30, Color(0.85, 0.22, 0.16, 0.35))
    _add_touch_button(hud_root, "JUMP", Rect2(vp.x - 175, vp.y - 160, 140, 115), "JUMP", 26, Color(1, 1, 1, 0.24))
    _add_touch_button(hud_root, "CROUCH", Rect2(vp.x - 335, vp.y - 160, 140, 115), "CROUCH", 24, Color(1, 1, 1, 0.24))
    _add_touch_button(hud_root, "RELOAD", Rect2(vp.x - 335, vp.y - 290, 130, 110), "RELOAD", 22, Color(1, 1, 1, 0.24))
    _add_touch_button(hud_root, "WEAP", Rect2(vp.x - 270, 96, 120, 74), "WEAP", 22, Color(1, 1, 1, 0.24))
    _add_touch_button(hud_root, "CAM", Rect2(vp.x - 135, 96, 115, 74), "CAM", 22, Color(1, 1, 1, 0.24))
    _add_touch_button(hud_root, "RUN", Rect2(32, vp.y - 270, 125, 100), "RUN", 26, Color(1, 1, 1, 0.24))
    _add_touch_button(hud_root, "HEAL", Rect2(32, vp.y - 155, 125, 96), "HEAL", 24, Color(0.2, 0.65, 0.35, 0.35))

func _build_start_menu():
    menu_overlay = Control.new()
    menu_overlay.size = vp
    add_child(menu_overlay)

    var bg = ColorRect.new()
    bg.color = Color(0.05, 0.08, 0.12, 0.82)
    bg.size = vp
    menu_overlay.add_child(bg)

    var title = Label.new()
    title.text = "SUMBAL BATTLE ROYALE"
    title.position = Vector2(0, vp.y * 0.18)
    title.size = Vector2(vp.x, 70)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 46)
    menu_overlay.add_child(title)

    var sub = Label.new()
    sub.text = "Offline Mode (AI Bots only - Sumbal, Bandipora)"
    sub.position = Vector2(0, vp.y * 0.28)
    sub.size = Vector2(vp.x, 38)
    sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    sub.add_theme_font_size_override("font_size", 24)
    sub.add_theme_color_override("font_color", Color(0.82, 0.88, 0.95))
    menu_overlay.add_child(sub)

    var play_btn = Button.new()
    play_btn.text = "PLAY OFFLINE (8 BOTS)"
    play_btn.position = Vector2(vp.x * 0.5 - 200, vp.y * 0.44)
    play_btn.size = Vector2(400, 82)
    play_btn.add_theme_font_size_override("font_size", 28)
    play_btn.pressed.connect(_on_play_offline)
    menu_overlay.add_child(play_btn)

    var train_btn = Button.new()
    train_btn.text = "TRAINING (DUMMIES)"
    train_btn.position = Vector2(vp.x * 0.5 - 200, vp.y * 0.60)
    train_btn.size = Vector2(400, 82)
    train_btn.add_theme_font_size_override("font_size", 28)
    train_btn.pressed.connect(_on_training)
    menu_overlay.add_child(train_btn)

func _build_death_overlay():
    death_overlay = Control.new()
    death_overlay.size = vp
    death_overlay.visible = false
    add_child(death_overlay)

    var bg = ColorRect.new()
    bg.color = Color(0.28, 0.04, 0.04, 0.78)
    bg.size = vp
    death_overlay.add_child(bg)

    var t = Label.new()
    t.text = "YOU DIED"
    t.position = Vector2(0, vp.y * 0.22)
    t.size = Vector2(vp.x, 70)
    t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    t.add_theme_font_size_override("font_size", 48)
    death_overlay.add_child(t)

    death_detail_lbl = Label.new()
    death_detail_lbl.text = "Eliminated by BOT"
    death_detail_lbl.position = Vector2(0, vp.y * 0.34)
    death_detail_lbl.size = Vector2(vp.x, 40)
    death_detail_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    death_detail_lbl.add_theme_font_size_override("font_size", 26)
    death_overlay.add_child(death_detail_lbl)

    respawn_btn = Button.new()
    respawn_btn.text = "RESPAWN"
    respawn_btn.position = Vector2(vp.x * 0.5 - 170, vp.y * 0.48)
    respawn_btn.size = Vector2(340, 78)
    respawn_btn.add_theme_font_size_override("font_size", 28)
    respawn_btn.pressed.connect(_on_respawn)
    death_overlay.add_child(respawn_btn)

    var menu_btn = Button.new()
    menu_btn.text = "MAIN MENU"
    menu_btn.position = Vector2(vp.x * 0.5 - 170, vp.y * 0.64)
    menu_btn.size = Vector2(340, 72)
    menu_btn.add_theme_font_size_override("font_size", 26)
    menu_btn.pressed.connect(_on_menu)
    death_overlay.add_child(menu_btn)

func _build_result_overlay():
    result_overlay = Control.new()
    result_overlay.size = vp
    result_overlay.visible = false
    add_child(result_overlay)

    var bg = ColorRect.new()
    bg.color = Color(0.06, 0.1, 0.14, 0.85)
    bg.size = vp
    result_overlay.add_child(bg)

    result_title_lbl = Label.new()
    result_title_lbl.text = "VICTORY"
    result_title_lbl.position = Vector2(0, vp.y * 0.20)
    result_title_lbl.size = Vector2(vp.x, 74)
    result_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    result_title_lbl.add_theme_font_size_override("font_size", 52)
    result_overlay.add_child(result_title_lbl)

    result_stats_lbl = Label.new()
    result_stats_lbl.text = ""
    result_stats_lbl.position = Vector2(0, vp.y * 0.34)
    result_stats_lbl.size = Vector2(vp.x, 80)
    result_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    result_stats_lbl.add_theme_font_size_override("font_size", 26)
    result_overlay.add_child(result_stats_lbl)

    var again_btn = Button.new()
    again_btn.text = "PLAY AGAIN"
    again_btn.position = Vector2(vp.x * 0.5 - 180, vp.y * 0.50)
    again_btn.size = Vector2(360, 78)
    again_btn.add_theme_font_size_override("font_size", 28)
    again_btn.pressed.connect(_on_play_again)
    result_overlay.add_child(again_btn)

    var menu_btn = Button.new()
    menu_btn.text = "MAIN MENU"
    menu_btn.position = Vector2(vp.x * 0.5 - 180, vp.y * 0.66)
    menu_btn.size = Vector2(360, 72)
    menu_btn.add_theme_font_size_override("font_size", 26)
    menu_btn.pressed.connect(_on_menu)
    result_overlay.add_child(menu_btn)

func show_start_menu():
    menu_overlay.visible = true
    hud_root.visible = false
    death_overlay.visible = false
    result_overlay.visible = false

func show_playing_hud(show_bots: bool):
    menu_overlay.visible = false
    hud_root.visible = true
    death_overlay.visible = false
    result_overlay.visible = false
    bots_lbl.visible = show_bots

func show_death_screen(killer_name: String, can_respawn: bool):
    menu_overlay.visible = false
    hud_root.visible = false
    death_overlay.visible = true
    result_overlay.visible = false
    death_detail_lbl.text = "Eliminated by %s" % killer_name
    respawn_btn.visible = can_respawn

func show_result_screen(victory: bool, mode_name: String, kills: int, bots_alive: int, bots_total: int):
    menu_overlay.visible = false
    hud_root.visible = false
    death_overlay.visible = false
    result_overlay.visible = true
    result_title_lbl.text = "VICTORY" if victory else "DEFEAT"
    result_title_lbl.add_theme_color_override("font_color", Color(0.35, 0.95, 0.45) if victory else Color(0.95, 0.35, 0.3))
    result_stats_lbl.text = "Mode: %s | Kills: %d | Bots Alive: %d / %d" % [mode_name, kills, bots_alive, bots_total]

func update_health(hp: float, max_hp: float):
    var ratio = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
    hp_fill.size.x = 316.0 * ratio
    if ratio > 0.5:
        hp_fill.color = Color(0.22, 0.82, 0.38, 0.95)
    elif ratio > 0.25:
        hp_fill.color = Color(0.95, 0.72, 0.18, 0.95)
    else:
        hp_fill.color = Color(0.92, 0.2, 0.18, 0.95)
    hp_text.text = "HP %d / %d" % [int(ceilf(hp)), int(max_hp)]

func update_medkits(count: int):
    medkit_lbl.text = "MEDKITS: %d" % count

func update_heal_progress(is_healing: bool, progress: float):
    heal_bar_bg.visible = is_healing
    heal_bar_fill.visible = is_healing
    if is_healing:
        heal_bar_fill.size.x = 196.0 * clampf(progress, 0.0, 1.0)

func update_ammo(current: int, reserve: int, weapon_name: String, reloading: bool):
    weapon_lbl.text = weapon_name
    if reloading:
        ammo_lbl.text = "RELOADING..."
    else:
        ammo_lbl.text = "%d / %d" % [current, reserve]

func update_bots(alive: int, total: int, kills: int):
    bots_lbl.text = "BOTS ALIVE: %d / %d | KILLS: %d" % [alive, total, kills]

func set_mode_label(mode_text: String):
    mode_lbl.text = mode_text

func update_cam_label(is_tps: bool):
    var mode_part = "TPS" if is_tps else "FPS"
    var parts = mode_lbl.text.split(" | ")
    if parts.size() >= 2:
        mode_lbl.text = "%s | %s" % [mode_part, parts[1]]
    else:
        mode_lbl.text = mode_part

func flash_hitmarker(is_kill: bool):
    hitmarker_timer = 0.16 if is_kill else 0.10
    var col = Color(1.0, 0.2, 0.2, 1.0) if is_kill else Color(1.0, 0.9, 0.2, 1.0)
    for p in crosshair_parts:
        if is_instance_valid(p):
            p.color = col

func _process(dt: float):
    if hitmarker_timer > 0.0:
        hitmarker_timer -= dt
        if hitmarker_timer <= 0.0:
            for p in crosshair_parts:
                if is_instance_valid(p):
                    p.color = Color(1.0, 1.0, 1.0, 0.85)

func _on_play_offline():
    play_offline_pressed.emit()

func _on_training():
    training_pressed.emit()

func _on_respawn():
    respawn_pressed.emit()

func _on_play_again():
    play_again_pressed.emit()

func _on_menu():
    menu_pressed.emit()

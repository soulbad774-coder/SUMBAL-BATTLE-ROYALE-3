extends Node3D

const CLAT := 34.2329
const CLON := 74.6373
var sun_dir := Vector3(0.4, 0.8, 0.45).normalized()
var walls := [Color(0.78, 0.7, 0.6), Color(0.85, 0.82, 0.75), Color(0.7, 0.62, 0.55), Color(0.8, 0.76, 0.66)]
var roofs := [Color(0.55, 0.25, 0.2), Color(0.4, 0.45, 0.5), Color(0.5, 0.32, 0.22)]
var H: Array
var N := 257
var EXT := 2000.0
var HMIN := 0.0
var player: CharacterBody3D
var cam: Camera3D
var move_id := -1
var look_id := -1
var sprint_id := -1
var move_start := Vector2.ZERO
var move_vec := Vector2.ZERO
var yaw := 0.0
var pitch := 0.0
var jump_req := false
var jump_rect := Rect2()
var sprint_rect := Rect2()
var spawn_xz := Vector2.ZERO
var best_d := 1.0e9

func _ready():
    var hm = _read("res://map_data/heightmap.json")
    H = hm["heights"]
    N = hm["size"]
    EXT = hm["extent_m"]
    HMIN = hm["min"]
    make_env()
    build_terrain()
    var count = build_features()
    make_player()
    make_hud(count)

func _read(path):
    return JSON.parse_string(FileAccess.get_file_as_string(path))

func to_xz(lat, lon) -> Vector2:
    return Vector2((lon - CLON) * 111320.0 * cos(deg_to_rad(CLAT)), -(lat - CLAT) * 111320.0)

func hgt(x, z) -> float:
    var step = EXT / (N - 1)
    var fx = clampf((x + EXT / 2) / step, 0.0, N - 1.001)
    var fz = clampf((z + EXT / 2) / step, 0.0, N - 1.001)
    var i = int(fx)
    var j = int(fz)
    var dx = fx - i
    var dz = fz - j
    var a = lerpf(H[j][i], H[j][i + 1], dx)
    var b = lerpf(H[j + 1][i], H[j + 1][i + 1], dx)
    return lerpf(a, b, dz) - HMIN

func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color):
    var n = (b - a).cross(c - a)
    var k = 0.7
    if n.length() > 0.0001:
        k = 0.45 + 0.55 * absf(n.normalized().dot(sun_dir))
    var cc = Color(col.r * k, col.g * k, col.b * k)
    for v in [a, b, c]:
        st.set_color(cc)
        st.add_vertex(v)

func make_mat() -> StandardMaterial3D:
    var m = StandardMaterial3D.new()
    m.vertex_color_use_as_albedo = true
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.cull_mode = BaseMaterial3D.CULL_DISABLED
    return m

func add_solid(mesh: Mesh):
    var mi = MeshInstance3D.new()
    mi.mesh = mesh
    mi.material_override = make_mat()
    add_child(mi)
    var body = StaticBody3D.new()
    var cs = CollisionShape3D.new()
    var shp = mesh.create_trimesh_shape()
    shp.backface_collision = true
    cs.shape = shp
    body.add_child(cs)
    add_child(body)

func make_env():
    var we = WorldEnvironment.new()
    var env = Environment.new()
    var sky = Sky.new()
    sky.sky_material = ProceduralSkyMaterial.new()
    env.sky = sky
    env.background_mode = Environment.BG_SKY
    we.environment = env
    add_child(we)

func build_terrain():
    var st = SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var step = EXT / (N - 1)
    var s = 2
    var col = Color(0.32, 0.5, 0.22)
    for j in range(0, N - s, s):
        for i in range(0, N - s, s):
            var x0 = -EXT / 2 + i * step
            var x1 = -EXT / 2 + (i + s) * step
            var z0 = -EXT / 2 + j * step
            var z1 = -EXT / 2 + (j + s) * step
            var p00 = Vector3(x0, H[j][i] - HMIN, z0)
            var p10 = Vector3(x1, H[j][i + s] - HMIN, z0)
            var p01 = Vector3(x0, H[j + s][i] - HMIN, z1)
            var p11 = Vector3(x1, H[j + s][i + s] - HMIN, z1)
            tri(st, p00, p10, p01, col)
            tri(st, p10, p11, p01, col)
    add_solid(st.commit())

func ribbon(st: SurfaceTool, pts: PackedVector2Array, w: float, col: Color, lift: float):
    for k in range(pts.size() - 1):
        var a = pts[k]
        var b = pts[k + 1]
        var d = b - a
        if d.length() < 0.01:
            continue
        var nrm = Vector2(-d.y, d.x).normalized() * w * 0.5
        var a1 = Vector3(a.x + nrm.x, hgt(a.x + nrm.x, a.y + nrm.y) + lift, a.y + nrm.y)
        var a2 = Vector3(a.x - nrm.x, hgt(a.x - nrm.x, a.y - nrm.y) + lift, a.y - nrm.y)
        var b1 = Vector3(b.x + nrm.x, hgt(b.x + nrm.x, b.y + nrm.y) + lift, b.y + nrm.y)
        var b2 = Vector3(b.x - nrm.x, hgt(b.x - nrm.x, b.y - nrm.y) + lift, b.y - nrm.y)
        tri(st, a1, b1, b2, col)
        tri(st, a1, b2, a2, col)

func flat_poly(st: SurfaceTool, pts: PackedVector2Array, y: float, col: Color):
    var idx = Geometry2D.triangulate_polygon(pts)
    for t in range(0, idx.size(), 3):
        var a = pts[idx[t]]
        var b = pts[idx[t + 1]]
        var c = pts[idx[t + 2]]
        tri(st, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), col)

func building(st: SurfaceTool, ring: Array):
    var pts = PackedVector2Array()
    for c in ring:
        pts.append(to_xz(c[1], c[0]))
    if pts.size() > 1 and pts[0].is_equal_approx(pts[pts.size() - 1]):
        pts.remove_at(pts.size() - 1)
    if pts.size() < 3:
        return
    var cen = Vector2.ZERO
    for p in pts:
        cen += p
    cen /= pts.size()
    var hs = int(absf(cen.x * 7.0 + cen.y * 13.0))
    var base = hgt(cen.x, cen.y) - 0.5
    var top = base + 4.0 + float(hs % 3)
    var wall: Color = walls[hs % 4]
    var roof: Color = roofs[hs % 3]
    for k in range(pts.size()):
        var a = pts[k]
        var b = pts[(k + 1) % pts.size()]
        var a0 = Vector3(a.x, base, a.y)
        var b0 = Vector3(b.x, base, b.y)
        var a1 = Vector3(a.x, top, a.y)
        var b1 = Vector3(b.x, top, b.y)
        tri(st, a0, b0, b1, wall)
        tri(st, a0, b1, a1, wall)
    flat_poly(st, pts, top, roof)

func build_features() -> int:
    var st = SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var bst = SurfaceTool.new()
    bst.begin(Mesh.PRIMITIVE_TRIANGLES)
    var osm = _read("res://map_data/osm_raw.json")
    for el in osm["elements"]:
        if not el.has("geometry"):
            continue
        var tags = el.get("tags", {})
        var pts = PackedVector2Array()
        for g in el["geometry"]:
            pts.append(to_xz(g["lat"], g["lon"]))
        if tags.has("highway"):
            var w = 6.0
            if tags["highway"] in ["footway", "path", "track", "steps"]:
                w = 2.5
            ribbon(st, pts, w, Color(0.35, 0.35, 0.37), 0.6)
            for p in pts:
                var d = p.length()
                if d < best_d:
                    best_d = d
                    spawn_xz = p
        elif tags.get("natural", "") == "water" and pts.size() > 3:
            var cen = Vector2.ZERO
            for p in pts:
                cen += p
            cen /= pts.size()
            flat_poly(st, pts, hgt(cen.x, cen.y) + 0.4, Color(0.15, 0.35, 0.6))
        elif tags.has("waterway"):
            ribbon(st, pts, 4.0, Color(0.15, 0.35, 0.6), 0.4)
    var gj = _read("res://map_data/buildings_ms.geojson")
    var count = 0
    for f in gj["features"]:
        if f["geometry"]["type"] == "Polygon":
            building(bst, f["geometry"]["coordinates"][0])
            count += 1
    var mi = MeshInstance3D.new()
    mi.mesh = st.commit()
    mi.material_override = make_mat()
    add_child(mi)
    add_solid(bst.commit())
    return count

func make_player():
    player = CharacterBody3D.new()
    var cs = CollisionShape3D.new()
    var cap = CapsuleShape3D.new()
    cap.radius = 0.4
    cap.height = 1.8
    cs.shape = cap
    cs.position.y = 0.9
    player.add_child(cs)
    cam = Camera3D.new()
    cam.position.y = 1.6
    cam.far = 1500.0
    player.add_child(cam)
    player.position = Vector3(spawn_xz.x, hgt(spawn_xz.x, spawn_xz.y) + 3.0, spawn_xz.y)
    add_child(player)

func add_button(cl: CanvasLayer, r: Rect2, txt: String):
    var bg = ColorRect.new()
    bg.color = Color(1, 1, 1, 0.25)
    bg.position = r.position
    bg.size = r.size
    bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    cl.add_child(bg)
    var lb = Label.new()
    lb.text = txt
    lb.position = r.position
    lb.size = r.size
    lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    lb.add_theme_font_size_override("font_size", 34)
    lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
    cl.add_child(lb)

func make_hud(count: int):
    var vs = get_viewport().get_visible_rect().size
    var cl = CanvasLayer.new()
    var lb = Label.new()
    lb.text = "SUMBAL | houses: %d (satellite-detected, approximate)" % count
    lb.position = Vector2(20, 12)
    lb.add_theme_font_size_override("font_size", 32)
    cl.add_child(lb)
    var at = Label.new()
    at.text = "Map: OpenStreetMap contributors (ODbL) | Buildings: Microsoft (ODbL) | Terrain: SRTM via AWS"
    at.position = Vector2(20, vs.y - 40)
    at.add_theme_font_size_override("font_size", 22)
    cl.add_child(at)
    jump_rect = Rect2(vs.x - 250, vs.y - 300, 180, 180)
    sprint_rect = Rect2(vs.x - 470, vs.y - 220, 160, 160)
    add_button(cl, jump_rect, "JUMP")
    add_button(cl, sprint_rect, "RUN")
    add_child(cl)

func _physics_process(dt):
    var inp = move_vec + Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
    inp = inp.limit_length(1.0)
    player.rotation.y = yaw
    cam.rotation.x = pitch
    var speed = 6.0
    if sprint_id != -1:
        speed = 10.0
    var dir = player.global_transform.basis * Vector3(inp.x, 0, inp.y)
    player.velocity.x = dir.x * speed
    player.velocity.z = dir.z * speed
    if player.is_on_floor():
        player.velocity.y = 0.0
        if jump_req:
            player.velocity.y = 7.0
    else:
        player.velocity.y -= 20.0 * dt
    jump_req = false
    player.move_and_slide()

func _input(e):
    var half = get_viewport().get_visible_rect().size.x * 0.5
    if e is InputEventScreenTouch:
        if e.pressed:
            if jump_rect.has_point(e.position):
                jump_req = true
                return
            if sprint_rect.has_point(e.position):
                sprint_id = e.index
                return
            if e.position.x < half and move_id == -1:
                move_id = e.index
                move_start = e.position
            elif e.position.x >= half and look_id == -1:
                look_id = e.index
        else:
            if e.index == sprint_id:
                sprint_id = -1
            if e.index == move_id:
                move_id = -1
                move_vec = Vector2.ZERO
            if e.index == look_id:
                look_id = -1
    elif e is InputEventScreenDrag:
        if e.index == move_id:
            move_vec = ((e.position - move_start) / 140.0).limit_length(1.0)
        elif e.index == look_id:
            yaw -= e.relative.x * 0.004
            pitch = clampf(pitch - e.relative.y * 0.004, -1.4, 1.4)

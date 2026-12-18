extends Node3D

const CLAT := 34.2329
const CLON := 74.6373
var H: Array
var N := 257
var EXT := 2000.0
var HMIN := 0.0
var player: CharacterBody3D
var cam: Camera3D
var move_id := -1
var look_id := -1
var move_start := Vector2.ZERO
var move_vec := Vector2.ZERO
var yaw := 0.0
var pitch := 0.0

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
    for v in [a, b, c]:
        st.set_color(col)
        st.add_vertex(v)

func make_mat() -> StandardMaterial3D:
    var m = StandardMaterial3D.new()
    m.vertex_color_use_as_albedo = true
    m.cull_mode = BaseMaterial3D.CULL_DISABLED
    return m

func make_env():
    var we = WorldEnvironment.new()
    var env = Environment.new()
    var sky = Sky.new()
    sky.sky_material = ProceduralSkyMaterial.new()
    env.sky = sky
    env.background_mode = Environment.BG_SKY
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    we.environment = env
    add_child(we)
    var sun = DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-50, 30, 0)
    add_child(sun)

func build_terrain():
    var st = SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var step = EXT / (N - 1)
    var s = 2
    var col = Color(0.32, 0.47, 0.22)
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
    st.generate_normals()
    var mesh = st.commit()
    var mi = MeshInstance3D.new()
    mi.mesh = mesh
    mi.material_override = make_mat()
    add_child(mi)
    var body = StaticBody3D.new()
    var cs = CollisionShape3D.new()
    cs.shape = mesh.create_trimesh_shape()
    body.add_child(cs)
    add_child(body)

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
    var base = hgt(cen.x, cen.y) - 0.5
    var top = base + 4.5
    var wall = Color(0.78, 0.7, 0.6)
    for k in range(pts.size()):
        var a = pts[k]
        var b = pts[(k + 1) % pts.size()]
        var a0 = Vector3(a.x, base, a.y)
        var b0 = Vector3(b.x, base, b.y)
        var a1 = Vector3(a.x, top, a.y)
        var b1 = Vector3(b.x, top, b.y)
        tri(st, a0, b0, b1, wall)
        tri(st, a0, b1, a1, wall)
    flat_poly(st, pts, top, Color(0.55, 0.25, 0.2))

func build_features() -> int:
    var st = SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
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
            building(st, f["geometry"]["coordinates"][0])
            count += 1
    st.generate_normals()
    var mi = MeshInstance3D.new()
    mi.mesh = st.commit()
    mi.material_override = make_mat()
    add_child(mi)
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
    player.position = Vector3(0, hgt(0, 0) + 3.0, 0)
    add_child(player)

func make_hud(count: int):
    var cl = CanvasLayer.new()
    var lb = Label.new()
    lb.text = "SUMBAL | houses: %d (satellite-detected, approximate)\nMap: OpenStreetMap contributors (ODbL) | Buildings: Microsoft (ODbL) | Terrain: SRTM via AWS" % count
    lb.position = Vector2(10, 10)
    lb.add_theme_font_size_override("font_size", 14)
    cl.add_child(lb)
    add_child(cl)

func _physics_process(dt):
    var inp = move_vec + Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
    inp = inp.limit_length(1.0)
    player.rotation.y = yaw
    cam.rotation.x = pitch
    var dir = player.global_transform.basis * Vector3(inp.x, 0, inp.y)
    player.velocity.x = dir.x * 6.0
    player.velocity.z = dir.z * 6.0
    if player.is_on_floor():
        player.velocity.y = 0.0
    else:
        player.velocity.y -= 20.0 * dt
    player.move_and_slide()

func _input(e):
    var half = get_viewport().get_visible_rect().size.x * 0.5
    if e is InputEventScreenTouch:
        if e.pressed:
            if e.position.x < half and move_id == -1:
                move_id = e.index
                move_start = e.position
            elif e.position.x >= half and look_id == -1:
                look_id = e.index
        else:
            if e.index == move_id:
                move_id = -1
                move_vec = Vector2.ZERO
            if e.index == look_id:
                look_id = -1
    elif e is InputEventScreenDrag:
        if e.index == move_id:
            move_vec = ((e.position - move_start) / 100.0).limit_length(1.0)
        elif e.index == look_id:
            yaw -= e.relative.x * 0.004
            pitch = clampf(pitch - e.relative.y * 0.004, -1.4, 1.4)

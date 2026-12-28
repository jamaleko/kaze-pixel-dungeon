extends Node2D

const TILE = 16
const MAP_W = 24
const MAP_H = 30

# Koordinat ubin 16x16 Kenney Tiny Dungeon (12 kolom x 11 baris)
const UV_WALL = Vector2(4, 1)
const UV_FLOOR = Vector2(0, 4)
const UV_STAIRS = Vector2(5, 3)
const UV_POTION = Vector2(7, 9)
const UV_HERO = Vector2(0, 7)
const UV_ENEMY = Vector2(1, 10)

var tex: Texture
var tile_set: TileSet
var map_seen: TileMap
var map_vis: TileMap
var entity_node: Node2D
var hero_sp: Sprite

var sfx = {}
var grid = []
var fog = []
var depth = 1
var hero_pos = Vector2(2, 2)
var hero_hp = 20
var hero_max_hp = 20
var potions = 2
var enemies = []
var items = []
var path_queue = []
var step_timer = 0.0
var is_dead = false

var cam: Camera2D
var lbl_top: Label
var lbl_log: Label
var game_over_box: ColorRect

func _ready():
	randomize()
	setup_ui()
	tex = load_raw_png("res://assets/tilemap_packed.png")
	setup_tilemaps()
	setup_audio()
	entity_node = Node2D.new()
	add_child(entity_node)
	hero_sp = make_sprite(UV_HERO)
	add_child(hero_sp)
	cam = Camera2D.new()
	cam.current = true
	add_child(cam)
	generate_floor()

func load_raw_png(path: String) -> Texture:
	if ResourceLoader.exists(path):
		var t = load(path)
		if t != null:
			return t
	var f = File.new()
	var img = Image.new()
	if f.open(path, File.READ) == OK:
		var buf = f.get_buffer(f.get_len())
		f.close()
		img.load_png_from_buffer(buf)
		var itex = ImageTexture.new()
		itex.create_from_image(img, 0)
		return itex
	return null

func setup_tilemaps():
	tile_set = TileSet.new()
	var uvs = [UV_WALL, UV_FLOOR, UV_STAIRS]
	for i in range(uvs.size()):
		tile_set.create_tile(i)
		tile_set.tile_set_texture(i, tex)
		tile_set.tile_set_region(i, Rect2(uvs[i].x * TILE, uvs[i].y * TILE, TILE, TILE))

	map_seen = TileMap.new()
	map_seen.tile_set = tile_set
	map_seen.cell_size = Vector2(TILE, TILE)
	map_seen.modulate = Color(0.42, 0.42, 0.52)
	add_child(map_seen)

	map_vis = TileMap.new()
	map_vis.tile_set = tile_set
	map_vis.cell_size = Vector2(TILE, TILE)
	add_child(map_vis)

func make_sprite(uv: Vector2) -> Sprite:
	var sp = Sprite.new()
	sp.texture = tex
	sp.centered = false
	sp.region_enabled = true
	sp.region_rect = Rect2(uv.x * TILE, uv.y * TILE, TILE, TILE)
	return sp
func generate_floor():
	grid.clear()
	fog.clear()
	enemies.clear()
	items.clear()
	path_queue.clear()
	map_seen.clear()
	map_vis.clear()

	for y in range(MAP_H):
		var row = []
		var frow = []
		for x in range(MAP_W):
			row.append(0)
			frow.append(0)
		grid.append(row)
		fog.append(frow)

	var rooms = []
	for _i in range(14):
		var rw = 4 + (randi() % 4)
		var rh = 4 + (randi() % 4)
		var rx = 1 + (randi() % (MAP_W - rw - 2))
		var ry = 1 + (randi() % (MAP_H - rh - 2))
		var rect = Rect2(rx, ry, rw, rh)
		var overlap = false
		for r in rooms:
			if rect.grow(1).intersects(r):
				overlap = true
				break
		if not overlap:
			rooms.append(rect)
			for y in range(ry, ry + rh):
				for x in range(rx, rx + rw):
					grid[y][x] = 1

	for i in range(1, rooms.size()):
		var a = rooms[i - 1].position + (rooms[i - 1].size / 2)
		var b = rooms[i].position + (rooms[i].size / 2)
		carve_corridor(Vector2(int(a.x), int(a.y)), Vector2(int(b.x), int(b.y)))

	var start_c = rooms[0].position + (rooms[0].size / 2)
	hero_pos = Vector2(int(start_c.x), int(start_c.y))
	var end_c = rooms[rooms.size() - 1].position + (rooms[rooms.size() - 1].size / 2)
	grid[int(end_c.y)][int(end_c.x)] = 2

	for i in range(1, rooms.size()):
		var rc = rooms[i].position + (rooms[i].size / 2)
		var epos = Vector2(int(rc.x), int(rc.y))
		if grid[int(epos.y)][int(epos.x)] == 1:
			enemies.append({"pos": epos, "hp": 6 + depth * 2, "dmg": 2 + depth})
		if randf() < 0.55:
			var ipos = Vector2(int(rooms[i].position.x + 1), int(rooms[i].position.y + 1))
			if ipos != epos and grid[int(ipos.y)][int(ipos.x)] == 1:
				items.append({"pos": ipos})

	update_fov()
	refresh_view("Lantai " + str(depth) + ": Ketuk lantai untuk jalan!")

func carve_corridor(a: Vector2, b: Vector2):
	var cx = int(a.x)
	var cy = int(a.y)
	while cx != int(b.x):
		if grid[cy][cx] == 0:
			grid[cy][cx] = 1
		cx += 1 if b.x > cx else -1
	while cy != int(b.y):
		if grid[cy][cx] == 0:
			grid[cy][cx] = 1
		cy += 1 if b.y > cy else -1

func update_fov():
	map_vis.clear()
	for y in range(MAP_H):
		for x in range(MAP_W):
			if fog[y][x] == 2:
				fog[y][x] = 1
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var tx = int(hero_pos.x) + dx
			var ty = int(hero_pos.y) + dy
			if tx >= 0 and tx < MAP_W and ty >= 0 and ty < MAP_H:
				if dx * dx + dy * dy <= 18:
					fog[ty][tx] = 2
					map_seen.set_cell(tx, ty, grid[ty][tx])
					map_vis.set_cell(tx, ty, grid[ty][tx])

func _process(delta):
	cam.position = cam.position.linear_interpolate(hero_pos * TILE + Vector2(8, 16), delta * 12.0)
	if is_dead or path_queue.empty():
		return
	step_timer -= delta
	if step_timer <= 0.0:
		step_timer = 0.12
		var next_step = path_queue.pop_front()
		if not try_hero_step(next_step - hero_pos):
			path_queue.clear()

func try_hero_step(dir: Vector2) -> bool:
	var target = hero_pos + dir
	var tx = int(target.x)
	var ty = int(target.y)
	if tx < 0 or tx >= MAP_W or ty < 0 or ty >= MAP_H or grid[ty][tx] == 0:
		return false

	for i in range(enemies.size()):
		if enemies[i]["pos"] == target:
			var dmg = 4 + (depth - 1)
			enemies[i]["hp"] -= dmg
			path_queue.clear()
			play_sfx("hit")
			if enemies[i]["hp"] <= 0:
				enemies.remove(i)
				refresh_view("Musuh kalah! (-" + str(dmg) + " HP)")
			else:
				process_enemy_turns("Serang musuh (-" + str(dmg) + " HP)")
			return false

	hero_pos = target
	play_sfx("step")
	var msg = "Menjelajah..."
	if grid[ty][tx] == 2:
		msg = "Menemukan tangga! Tekan TURUN."
	for i in range(items.size() - 1, -1, -1):
		if items[i]["pos"] == hero_pos:
			potions += 1
			items.remove(i)
			play_sfx("potion")
			msg = "Dapat Ramuan Penyembuh (+1)!"

	update_fov()
	process_enemy_turns(msg)
	return true
func process_enemy_turns(msg: String):
	for e in enemies:
		var dist = hero_pos - e["pos"]
		if abs(dist.x) + abs(dist.y) == 1:
			hero_hp -= e["dmg"]
			play_sfx("hit")
			msg = "Diserang musuh (-" + str(e["dmg"]) + " HP)!"
		elif fog[int(e["pos"].y)][int(e["pos"].x)] == 2 and dist.length() < 5.0:
			var step = Vector2(sign(dist.x), 0) if abs(dist.x) > abs(dist.y) else Vector2(0, sign(dist.y))
			var np = e["pos"] + step
			if grid[int(np.y)][int(np.x)] != 0 and np != hero_pos and not is_enemy_at(np):
				e["pos"] = np

	if hero_hp <= 0:
		hero_hp = 0
		is_dead = true
		game_over_box.visible = true
		msg = "Kamu gugur di Lantai " + str(depth) + "!"
	refresh_view(msg)

func is_enemy_at(p: Vector2) -> bool:
	for e in enemies:
		if e["pos"] == p:
			return true
	return false

func _unhandled_input(event):
	if is_dead:
		return
	if event is InputEventScreenTouch and event.pressed:
		if event.position.y < 18 or event.position.y > 284:
			return
		var wpos = get_canvas_transform().affine_inverse().xform(event.position)
		var gx = int(floor(wpos.x / TILE))
		var gy = int(floor(wpos.y / TILE))
		if gx >= 0 and gx < MAP_W and gy >= 0 and gy < MAP_H and fog[gy][gx] > 0 and grid[gy][gx] != 0:
			path_queue = find_path(hero_pos, Vector2(gx, gy))
			step_timer = 0.0

func find_path(start: Vector2, goal: Vector2) -> Array:
	var queue = [start]
	var came_from = {start: null}
	while not queue.empty():
		var cur = queue.pop_front()
		if cur == goal:
			break
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var nxt = cur + d
			var nx = int(nxt.x)
			var ny = int(nxt.y)
			if nx >= 0 and nx < MAP_W and ny >= 0 and ny < MAP_H:
				if not came_from.has(nxt) and fog[ny][nx] > 0 and grid[ny][nx] != 0:
					came_from[nxt] = cur
					queue.append(nxt)
	if not came_from.has(goal):
		return []
	var res = []
	var c = goal
	while c != start:
		res.push_front(c)
		c = came_from[c]
	return res

func refresh_view(msg: String):
	for c in entity_node.get_children():
		c.queue_free()
	for it in items:
		if fog[int(it["pos"].y)][int(it["pos"].x)] > 0:
			var sp = make_sprite(UV_POTION)
			sp.position = it["pos"] * TILE
			entity_node.add_child(sp)
	for e in enemies:
		if fog[int(e["pos"].y)][int(e["pos"].x)] == 2:
			var sp = make_sprite(UV_ENEMY)
			sp.position = e["pos"] * TILE
			entity_node.add_child(sp)

	hero_sp.position = hero_pos * TILE
	lbl_top.text = "HP: " + str(hero_hp) + "/" + str(hero_max_hp) + " | Lt: " + str(depth) + " | Ramuan: " + str(potions)
	lbl_log.text = msg

func setup_ui():
	var cl = CanvasLayer.new()
	add_child(cl)
	var top = ColorRect.new()
	top.color = Color8(20, 20, 28, 220)
	top.rect_size = Vector2(180, 18)
	cl.add_child(top)
	lbl_top = Label.new()
	lbl_top.rect_position = Vector2(4, 2)
	lbl_top.rect_scale = Vector2(0.75, 0.75)
	top.add_child(lbl_top)

	var bot = ColorRect.new()
	bot.color = Color8(20, 20, 28, 230)
	bot.rect_position = Vector2(0, 284)
	bot.rect_size = Vector2(180, 36)
	cl.add_child(bot)

	lbl_log = Label.new()
	lbl_log.rect_position = Vector2(4, 2)
	lbl_log.rect_scale = Vector2(0.72, 0.72)
	bot.add_child(lbl_log)

	var actions = [["DIAM", "_on_wait"], ["MINUM", "_on_drink"], ["TURUN", "_on_descend"]]
	for i in range(actions.size()):
		var b = Button.new()
		b.text = actions[i][0]
		b.rect_position = Vector2(4 + i * 58, 14)
		b.rect_size = Vector2(54, 19)
		b.connect("pressed", self, actions[i][1])
		bot.add_child(b)

	game_over_box = ColorRect.new()
	game_over_box.color = Color8(15, 15, 22, 235)
	game_over_box.rect_position = Vector2(20, 110)
	game_over_box.rect_size = Vector2(140, 90)
	game_over_box.visible = false
	cl.add_child(game_over_box)
	var b_retry = Button.new()
	b_retry.text = "MAIN LAGI"
	b_retry.rect_position = Vector2(25, 32)
	b_retry.rect_size = Vector2(90, 26)
	b_retry.connect("pressed", self, "_on_restart")
	game_over_box.add_child(b_retry)

func _on_wait():
	if not is_dead:
		path_queue.clear()
		process_enemy_turns("Diam 1 giliran...")

func _on_drink():
	if is_dead:
		return
	path_queue.clear()
	if potions <= 0:
		lbl_log.text = "Ramuan habis!"
	elif hero_hp >= hero_max_hp:
		lbl_log.text = "HP sudah penuh!"
	else:
		potions -= 1
		hero_hp = min(hero_max_hp, hero_hp + 10)
		play_sfx("potion")
		process_enemy_turns("Minum ramuan (+10 HP)!")

func _on_descend():
	if is_dead:
		return
	path_queue.clear()
	if grid[int(hero_pos.y)][int(hero_pos.x)] == 2:
		depth += 1
		play_sfx("stairs")
		generate_floor()
	else:
		lbl_log.text = "Berdiri di tangga untuk turun!"

func _on_restart():
	depth = 1
	hero_hp = hero_max_hp
	potions = 2
	is_dead = false
	game_over_box.visible = false
	generate_floor()

func setup_audio():
	var names = ["step", "hit", "potion", "stairs", "bgm"]
	for n in names:
		var path = "res://assets/" + n + ".wav"
		var stream = load(path) if ResourceLoader.exists(path) else null
		if stream == null:
			var f = File.new()
			if f.open(path, File.READ) == OK:
				var buf = f.get_buffer(f.get_len())
				f.close()
				if buf.size() > 44:
					var s = AudioStreamSample.new()
					s.format = AudioStreamSample.FORMAT_16_BITS
					s.mix_rate = 22050
					s.stereo = false
					s.data = buf.subarray(44, buf.size() - 1)
					stream = s
		if stream != null:
			if n == "bgm" and stream is AudioStreamSample:
				stream.loop_mode = AudioStreamSample.LOOP_FORWARD
				stream.loop_end = int(stream.get_length() * stream.mix_rate)
			var p = AudioStreamPlayer.new()
			p.stream = stream
			add_child(p)
			sfx[n] = p
	if sfx.has("bgm"):
		sfx["bgm"].play()

func play_sfx(name: String):
	if sfx.has(name):
		sfx[name].play()

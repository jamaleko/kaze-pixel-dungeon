extends Node2D

const TILE = 16
const MAP_W = 24
const MAP_H = 30

# Koordinat ubin 16x16 pada Kenney Tiny Dungeon (12 kolom x 11 baris)
const UV_FLOOR = Vector2(0, 4)
const UV_WALL = Vector2(4, 1)
const UV_DOOR = Vector2(1, 3)
const UV_STAIRS = Vector2(5, 3)
const UV_POTION = Vector2(7, 9)
const UV_HERO = Vector2(0, 7)
const UV_ENEMY = Vector2(1, 10)

var tex: Texture
var grid = []        # 0=dinding, 1=lantai, 2=pintu, 3=tangga
var fog = []         # 0=gelap, 1=pernah dilihat, 2=terlihat sekarang
var depth = 1
var hero_pos = Vector2(2, 2)
var hero_hp = 20
var hero_max_hp = 20
var potions = 2
var enemies = []     # array of dict {pos, hp, dmg}
var items = []       # array of dict {pos, type}
var path_queue = []
var step_timer = 0.0
var is_dead = false

var cam: Camera2D
var world_node: Node2D
var lbl_top: Label
var lbl_log: Label
var game_over_box: ColorRect

func _ready():
	randomize()
	world_node = Node2D.new()
	add_child(world_node)
	cam = Camera2D.new()
	cam.current = true
	add_child(cam)
	setup_ui()
	tex = load_raw_png("res://assets/tilemap_packed.png")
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

func generate_floor():
	grid.clear()
	fog.clear()
	enemies.clear()
	items.clear()
	path_queue.clear()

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
	grid[int(end_c.y)][int(end_c.x)] = 3

	for i in range(1, rooms.size()):
		var rc = rooms[i].position + (rooms[i].size / 2)
		var epos = Vector2(int(rc.x), int(rc.y))
		if grid[int(epos.y)][int(epos.x)] == 1:
			enemies.append({"pos": epos, "hp": 6 + depth * 2, "dmg": 2 + depth})
		if randf() < 0.55:
			var ipos = Vector2(int(rooms[i].position.x + 1), int(rooms[i].position.y + 1))
			if ipos != epos and grid[int(ipos.y)][int(ipos.x)] == 1:
				items.append({"pos": ipos, "type": "potion"})

	update_fov()
	refresh_view("Lantai " + str(depth) + ": Jelajahi dungeon!")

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

func _process(delta):
	cam.position = cam.position.linear_interpolate(hero_pos * TILE + Vector2(8, 16), delta * 10.0)
	if is_dead or path_queue.empty():
		return
	step_timer -= delta
	if step_timer <= 0.0:
		step_timer = 0.13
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
			if enemies[i]["hp"] <= 0:
				enemies.remove(i)
				refresh_view("Musuh kalah! (+" + str(dmg) + " dmg)")
			else:
				process_enemy_turns("Menyerang musuh (-" + str(dmg) + " HP)")
			return false

	hero_pos = target
	for i in range(items.size() - 1, -1, -1):
		if items[i]["pos"] == hero_pos:
			potions += 1
			items.remove(i)
			lbl_log.text = "Mendapat Ramuan Penyembuh!"

	update_fov()
	process_enemy_turns(lbl_log.text)
	return true

func process_enemy_turns(msg: String):
	for e in enemies:
		var dist = hero_pos - e["pos"]
		if abs(dist.x) + abs(dist.y) == 1:
			hero_hp -= e["dmg"]
			msg = "Terkena serangan (-" + str(e["dmg"]) + " HP)!"
		elif fog[int(e["pos"].y)][int(e["pos"].x)] == 2 and dist.length() < 5.0:
			var step = Vector2(sign(dist.x), 0) if abs(dist.x) > abs(dist.y) else Vector2(0, sign(dist.y))
			var np = e["pos"] + step
			if grid[int(np.y)][int(np.x)] != 0 and np != hero_pos and not is_enemy_at(np):
				e["pos"] = np

	if hero_hp <= 0:
		hero_hp = 0
		is_dead = true
		game_over_box.visible = true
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
	for c in world_node.get_children():
		c.queue_free()
	for y in range(MAP_H):
		for x in range(MAP_W):
			if fog[y][x] == 0:
				continue
			var shade = Color(1, 1, 1) if fog[y][x] == 2 else Color(0.45, 0.45, 0.55)
			var uv = UV_WALL if grid[y][x] == 0 else UV_FLOOR
			add_tile(Vector2(x, y), uv, shade)
			if grid[y][x] == 3:
				add_tile(Vector2(x, y), UV_STAIRS, shade)

	for it in items:
		if fog[int(it["pos"].y)][int(it["pos"].x)] > 0:
			add_tile(it["pos"], UV_POTION, Color(1, 1, 1))
	for e in enemies:
		if fog[int(e["pos"].y)][int(e["pos"].x)] == 2:
			add_tile(e["pos"], UV_ENEMY, Color(1, 1, 1))
	add_tile(hero_pos, UV_HERO, Color(1, 1, 1))

	lbl_top.text = "HP: " + str(hero_hp) + "/" + str(hero_max_hp) + " | Lantai: " + str(depth) + " | Ramuan: " + str(potions)
	lbl_log.text = msg

func add_tile(gpos: Vector2, uv: Vector2, mod: Color):
	var sp = Sprite.new()
	sp.texture = tex
	sp.centered = false
	sp.region_enabled = true
	sp.region_rect = Rect2(uv.x * TILE, uv.y * TILE, TILE, TILE)
	sp.position = gpos * TILE
	sp.modulate = mod
	world_node.add_child(sp)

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
	bot.rect_position = Vector2(0, 286)
	bot.rect_size = Vector2(180, 34)
	cl.add_child(bot)

	lbl_log = Label.new()
	lbl_log.rect_position = Vector2(4, 2)
	lbl_log.rect_scale = Vector2(0.72, 0.72)
	bot.add_child(lbl_log)

	var actions = [["TUNGGU", "_on_wait"], ["MINUM", "_on_drink"], ["TURUN", "_on_descend"]]
	for i in range(actions.size()):
		var b = Button.new()
		b.text = actions[i][0]
		b.rect_position = Vector2(4 + i * 58, 14)
		b.rect_size = Vector2(54, 18)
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
		process_enemy_turns("Menunggu 1 giliran...")

func _on_drink():
	if not is_dead and potions > 0 and hero_hp < hero_max_hp:
		potions -= 1
		hero_hp = min(hero_max_hp, hero_hp + 10)
		process_enemy_turns("Meminum ramuan (+10 HP)!")

func _on_descend():
	if not is_dead and grid[int(hero_pos.y)][int(hero_pos.x)] == 3:
		depth += 1
		generate_floor()

func _on_restart():
	depth = 1
	hero_hp = hero_max_hp
	potions = 2
	is_dead = false
	game_over_box.visible = false
	generate_floor()

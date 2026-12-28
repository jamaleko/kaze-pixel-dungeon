extends Node2D

const TILE = 16
const MAP_W = 24
const MAP_H = 30
const MAX_DEPTH = 10
const SAVE_PATH = "user://kaze_pd_save.json"

const UV_WALL = Vector2(4, 1)
const UV_FLOOR = Vector2(0, 4)
const UV_STAIRS = Vector2(5, 3)
const UV_POTION = Vector2(7, 9)
const UV_CHEST = Vector2(5, 7)
const UV_AMULET = Vector2(8, 10)
const UV_HERO = Vector2(0, 7)
const UV_ENEMY = Vector2(1, 10)
const UV_BOSS = Vector2(3, 10)

var tex: Texture
var tile_set: TileSet
var map_seen: TileMap
var map_vis: TileMap
var entity_node: Node2D
var hero_sp: Sprite

var sfx = {}
var bgm_enabled = true
var state = "TITLE"

var grid = []
var fog = []
var depth = 1
var hero_pos = Vector2(2, 2)
var hero_hp = 24
var hero_max_hp = 24
var hero_atk = 4
var hero_lv = 1
var hero_xp = 0
var potions = 2
var enemies = []
var items = []
var path_queue = []
var step_timer = 0.0

var cam: Camera2D
var hud_top: Panel
var hud_bot: Panel
var lbl_top: Label
var lbl_log: Label
var title_panel: Panel
var btn_continue: Button
var pause_panel: Panel
var btn_bgm_pause: Button
var dead_panel: Panel
var ending_panel: Panel
var lbl_ending: Label
var cine_timer = 0.0
var small_font: Font

func _ready():
	randomize()
	get_tree().set_auto_accept_quit(false)
	get_tree().set_quit_on_go_back(false)
	build_small_font()
	tex = load_raw_png("res://assets/tilemap_packed.png")
	setup_tilemaps()
	entity_node = Node2D.new()
	add_child(entity_node)
	hero_sp = make_sprite(UV_HERO)
	hero_sp.visible = false
	add_child(hero_sp)
	cam = Camera2D.new()
	cam.current = true
	add_child(cam)
	setup_audio()
	setup_all_ui()
	load_settings()
	show_title_screen()

func build_small_font():
	var base = Control.new().get_font("font")
	if base is DynamicFont:
		var df = base.duplicate()
		df.size = 9
		small_font = df
	else:
		small_font = base

func _notification(what):
	if what == MainLoop.NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == "PLAY":
			open_pause_menu()
		elif state == "PAUSE":
			close_pause_menu()
	elif what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST or what == MainLoop.NOTIFICATION_APP_PAUSED:
		if state == "PLAY" or state == "PAUSE":
			save_game()
		if what == MainLoop.NOTIFICATION_WM_QUIT_REQUEST and state != "PLAY" and state != "PAUSE":
			get_tree().quit()

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.scancode == KEY_BACK or event.scancode == KEY_ESCAPE:
			get_tree().set_input_as_handled()
			if state == "PLAY":
				open_pause_menu()
			elif state == "PAUSE":
				close_pause_menu()
func refresh_view(msg: String):
	for c in entity_node.get_children():
		c.queue_free()
	for it in items:
		if fog[int(it["pos"].y)][int(it["pos"].x)] > 0:
			var uv = UV_POTION
			if it["type"] == "chest":
				uv = UV_CHEST
			elif it["type"] == "amulet":
				uv = UV_AMULET
			var sp = make_sprite(uv)
			sp.position = it["pos"] * TILE
			entity_node.add_child(sp)
	for e in enemies:
		if fog[int(e["pos"].y)][int(e["pos"].x)] == 2:
			var sp = make_sprite(UV_BOSS if e.get("boss", false) else UV_ENEMY)
			sp.position = e["pos"] * TILE
			entity_node.add_child(sp)

	hero_sp.position = hero_pos * TILE
	lbl_top.text = "Lv" + str(hero_lv) + " HP:" + str(hero_hp) + "/" + str(hero_max_hp) + " Lt:" + str(depth) + " Ramuan:" + str(potions)
	lbl_log.text = msg

func make_style(bg: Color, border: Color, rad: int = 3) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(rad)
	return sb

func style_btn(b: Button, bg: Color = Color8(48, 52, 68), border: Color = Color8(165, 145, 95)):
	b.add_stylebox_override("normal", make_style(bg, border, 3))
	b.add_stylebox_override("hover", make_style(bg.lightened(0.15), border, 3))
	b.add_stylebox_override("pressed", make_style(bg.darkened(0.2), Color8(245, 210, 90), 3))
	if small_font != null:
		b.add_font_override("font", small_font)

func setup_all_ui():
	var cl = CanvasLayer.new()
	add_child(cl)

	hud_top = Panel.new()
	hud_top.rect_size = Vector2(180, 20)
	hud_top.add_stylebox_override("panel", make_style(Color8(22, 24, 34, 235), Color8(90, 85, 70), 0))
	cl.add_child(hud_top)

	lbl_top = Label.new()
	lbl_top.rect_position = Vector2(3, 4)
	lbl_top.rect_scale = Vector2(0.58, 0.58)
	hud_top.add_child(lbl_top)

	var btn_p = Button.new()
	btn_p.text = "II"
	btn_p.rect_position = Vector2(161, 2)
	btn_p.rect_size = Vector2(16, 16)
	style_btn(btn_p, Color8(60, 55, 50), Color8(180, 155, 90))
	btn_p.connect("pressed", self, "open_pause_menu")
	hud_top.add_child(btn_p)

	hud_bot = Panel.new()
	hud_bot.rect_position = Vector2(0, 286)
	hud_bot.rect_size = Vector2(180, 34)
	hud_bot.add_stylebox_override("panel", make_style(Color8(22, 24, 34, 240), Color8(90, 85, 70), 0))
	cl.add_child(hud_bot)

	lbl_log = Label.new()
	lbl_log.rect_position = Vector2(5, 2)
	lbl_log.rect_scale = Vector2(0.62, 0.62)
	hud_bot.add_child(lbl_log)

	var acts = [["DIAM", "_on_wait"], ["MINUM", "_on_drink"], ["TURUN", "_on_descend"]]
	for i in range(acts.size()):
		var b = Button.new()
		b.text = acts[i][0]
		b.rect_position = Vector2(12 + i * 54, 15)
		b.rect_size = Vector2(48, 15)
		style_btn(b)
		b.connect("pressed", self, acts[i][1])
		hud_bot.add_child(b)

	# 1. TITLE SCREEN (Rata Tengah)
	title_panel = Panel.new()
	title_panel.rect_size = Vector2(180, 320)
	title_panel.add_stylebox_override("panel", make_style(Color8(16, 18, 26), Color8(140, 120, 75), 0))
	cl.add_child(title_panel)

	var lbl_title = Label.new()
	lbl_title.text = "KAZE\nPIXEL DUNGEON"
	lbl_title.align = Label.ALIGN_CENTER
	lbl_title.rect_position = Vector2(0, 52)
	lbl_title.rect_size = Vector2(180, 50)
	lbl_title.add_color_override("font_color", Color8(245, 205, 85))
	title_panel.add_child(lbl_title)

	var lbl_sub = Label.new()
	lbl_sub.text = "Taklukkan 10 Lantai\n& Rebut Jimat Kuno"
	lbl_sub.align = Label.ALIGN_CENTER
	lbl_sub.rect_position = Vector2(0, 102)
	lbl_sub.rect_size = Vector2(180, 36)
	if small_font != null:
		lbl_sub.add_font_override("font", small_font)
	lbl_sub.add_color_override("font_color", Color8(190, 195, 210))
	title_panel.add_child(lbl_sub)

	var btn_new = Button.new()
	btn_new.text = "MULAI BARU"
	btn_new.rect_position = Vector2(35, 162)
	btn_new.rect_size = Vector2(110, 24)
	style_btn(btn_new, Color8(45, 85, 55), Color8(140, 210, 140))
	btn_new.connect("pressed", self, "_on_new_game")
	title_panel.add_child(btn_new)

	btn_continue = Button.new()
	btn_continue.text = "LANJUTKAN"
	btn_continue.rect_position = Vector2(35, 196)
	btn_continue.rect_size = Vector2(110, 24)
	style_btn(btn_continue, Color8(50, 65, 95), Color8(140, 175, 230))
	btn_continue.connect("pressed", self, "_on_continue_game")
	title_panel.add_child(btn_continue)

	# 2. PAUSE MENU
	pause_panel = Panel.new()
	pause_panel.rect_position = Vector2(22, 85)
	pause_panel.rect_size = Vector2(136, 145)
	pause_panel.visible = false
	pause_panel.add_stylebox_override("panel", make_style(Color8(20, 22, 32, 245), Color8(200, 170, 95), 4))
	cl.add_child(pause_panel)

	var lbl_pause = Label.new()
	lbl_pause.text = "JEDA PERMAINAN"
	lbl_pause.align = Label.ALIGN_CENTER
	lbl_pause.rect_position = Vector2(0, 14)
	lbl_pause.rect_size = Vector2(136, 20)
	if small_font != null:
		lbl_pause.add_font_override("font", small_font)
	pause_panel.add_child(lbl_pause)

	var btn_res = Button.new()
	btn_res.text = "LANJUT MAIN"
	btn_res.rect_position = Vector2(18, 42)
	btn_res.rect_size = Vector2(100, 22)
	style_btn(btn_res)
	btn_res.connect("pressed", self, "close_pause_menu")
	pause_panel.add_child(btn_res)

	btn_bgm_pause = Button.new()
	btn_bgm_pause.text = "BGM: ON"
	btn_bgm_pause.rect_position = Vector2(18, 72)
	btn_bgm_pause.rect_size = Vector2(100, 22)
	style_btn(btn_bgm_pause)
	btn_bgm_pause.connect("pressed", self, "_on_toggle_bgm")
	pause_panel.add_child(btn_bgm_pause)

	var btn_quit_title = Button.new()
	btn_quit_title.text = "MENU UTAMA"
	btn_quit_title.rect_position = Vector2(18, 102)
	btn_quit_title.rect_size = Vector2(100, 22)
	style_btn(btn_quit_title, Color8(90, 45, 45), Color8(210, 120, 120))
	btn_quit_title.connect("pressed", self, "_on_save_and_title")
	pause_panel.add_child(btn_quit_title)

	# 3. GAME OVER PANEL
	dead_panel = Panel.new()
	dead_panel.rect_position = Vector2(22, 105)
	dead_panel.rect_size = Vector2(136, 100)
	dead_panel.visible = false
	dead_panel.add_stylebox_override("panel", make_style(Color8(28, 16, 20, 245), Color8(210, 85, 85), 4))
	cl.add_child(dead_panel)

	var lbl_dead = Label.new()
	lbl_dead.text = "KAMU GUGUR!"
	lbl_dead.align = Label.ALIGN_CENTER
	lbl_dead.rect_position = Vector2(0, 18)
	lbl_dead.rect_size = Vector2(136, 22)
	dead_panel.add_child(lbl_dead)

	var btn_retry = Button.new()
	btn_retry.text = "KE MENU UTAMA"
	btn_retry.rect_position = Vector2(18, 54)
	btn_retry.rect_size = Vector2(100, 24)
	style_btn(btn_retry)
	btn_retry.connect("pressed", self, "show_title_screen")
	dead_panel.add_child(btn_retry)

	# 4. SCENE SINEMATIK TAMAT (Rata Tengah & Font Kecil Rapi)
	ending_panel = Panel.new()
	ending_panel.rect_size = Vector2(180, 320)
	ending_panel.visible = false
	ending_panel.add_stylebox_override("panel", make_style(Color8(12, 14, 22, 248), Color8(235, 195, 85), 0))
	cl.add_child(ending_panel)

	lbl_ending = Label.new()
	lbl_ending.align = Label.ALIGN_CENTER
	lbl_ending.valign = Label.VALIGN_CENTER
	lbl_ending.autowrap = true
	lbl_ending.rect_position = Vector2(16, 24)
	lbl_ending.rect_size = Vector2(148, 210)
	if small_font != null:
		lbl_ending.add_font_override("font", small_font)
	lbl_ending.add_color_override("font_color", Color8(250, 235, 190))
	ending_panel.add_child(lbl_ending)

	var btn_end_menu = Button.new()
	btn_end_menu.text = "KEMBALI KE MENU"
	btn_end_menu.rect_position = Vector2(30, 250)
	btn_end_menu.rect_size = Vector2(120, 24)
	style_btn(btn_end_menu, Color8(55, 75, 45), Color8(220, 195, 95))
	btn_end_menu.connect("pressed", self, "show_title_screen")
	ending_panel.add_child(btn_end_menu)

func update_hud_visibility():
	var playing = (state == "PLAY" or state == "PAUSE")
	hud_top.visible = playing
	hud_bot.visible = playing
	hero_sp.visible = (playing or state == "ENDING")
	map_seen.visible = playing
	map_vis.visible = playing
	entity_node.visible = playing

func show_title_screen():
	state = "TITLE"
	title_panel.visible = true
	pause_panel.visible = false
	dead_panel.visible = false
	ending_panel.visible = false
	update_hud_visibility()
	btn_continue.visible = File.new().file_exists(SAVE_PATH)
	if bgm_enabled and sfx.has("bgm") and not sfx["bgm"].playing:
		sfx["bgm"].play()

func _on_new_game():
	depth = 1
	hero_lv = 1
	hero_xp = 0
	hero_max_hp = 24
	hero_hp = 24
	hero_atk = 4
	potions = 2
	title_panel.visible = false
	state = "PLAY"
	update_hud_visibility()
	generate_floor()

func _on_continue_game():
	if load_game():
		title_panel.visible = false
		state = "PLAY"
		update_hud_visibility()
		rebuild_tilemaps_from_save()
		refresh_view("Melanjutkan di Lantai " + str(depth) + "...")

func open_pause_menu():
	state = "PAUSE"
	path_queue.clear()
	btn_bgm_pause.text = "BGM: " + ("ON" if bgm_enabled else "OFF")
	pause_panel.visible = true
	save_game()

func close_pause_menu():
	pause_panel.visible = false
	state = "PLAY"

func _on_toggle_bgm():
	bgm_enabled = not bgm_enabled
	btn_bgm_pause.text = "BGM: " + ("ON" if bgm_enabled else "OFF")
	save_settings()
	if sfx.has("bgm"):
		if bgm_enabled:
			sfx["bgm"].play()
		else:
			sfx["bgm"].stop()

func _on_save_and_title():
	save_game()
	show_title_screen()

func start_ending_cinematic():
	state = "ENDING"
	cine_timer = 0.0
	delete_save()
	if sfx.has("bgm"):
		sfx["bgm"].stop()
	update_hud_visibility()
	ending_panel.visible = true
	lbl_ending.text = "SELAMAT, KAMU TAMAT!\n\nRaja Iblis telah tumbang dan Jimat Kuno berhasil direbut dari Lantai 10.\n\nLevel Akhir: " + str(hero_lv) + "\nSerangan: " + str(hero_atk) + "\n\nKedamaian kembali ke kerajaan!"

func _on_wait():
	if state == "PLAY":
		path_queue.clear()
		process_enemy_turns("Diam 1 giliran...")

func _on_drink():
	if state != "PLAY":
		return
	path_queue.clear()
	if potions <= 0:
		lbl_log.text = "Ramuan habis!"
	elif hero_hp >= hero_max_hp:
		lbl_log.text = "HP sudah penuh!"
	else:
		potions -= 1
		hero_hp = min(hero_max_hp, hero_hp + 12)
		play_sfx("potion")
		process_enemy_turns("Minum ramuan (+12 HP)!")

func _on_descend():
	if state != "PLAY":
		return
	path_queue.clear()
	if grid[int(hero_pos.y)][int(hero_pos.x)] == 2 and depth < MAX_DEPTH:
		depth += 1
		play_sfx("stairs")
		generate_floor()
	else:
		lbl_log.text = "Berdiri di tangga untuk turun!"

func save_settings():
	var f = File.new()
	if f.open("user://kaze_pd_cfg.json", File.WRITE) == OK:
		f.store_string(to_json({"bgm": bgm_enabled}))
		f.close()

func load_settings():
	var f = File.new()
	if f.file_exists("user://kaze_pd_cfg.json") and f.open("user://kaze_pd_cfg.json", File.READ) == OK:
		var d = parse_json(f.get_as_text())
		if typeof(d) == TYPE_DICTIONARY:
			bgm_enabled = bool(d.get("bgm", true))
		f.close()

func save_game():
	var edata = []
	for e in enemies:
		edata.append({"x": e["pos"].x, "y": e["pos"].y, "hp": e["hp"], "dmg": e["dmg"], "boss": e.get("boss", false), "name": e.get("name", "Monster")})
	var idata = []
	for it in items:
		idata.append({"x": it["pos"].x, "y": it["pos"].y, "type": it["type"]})
	var data = {
		"depth": depth, "hx": hero_pos.x, "hy": hero_pos.y,
		"hp": hero_hp, "mhp": hero_max_hp, "atk": hero_atk,
		"lv": hero_lv, "xp": hero_xp, "pot": potions,
		"grid": grid, "fog": fog, "enemies": edata, "items": idata
	}
	var f = File.new()
	if f.open(SAVE_PATH, File.WRITE) == OK:
		f.store_string(to_json(data))
		f.close()

func load_game() -> bool:
	var f = File.new()
	if not f.file_exists(SAVE_PATH):
		return false
	if f.open(SAVE_PATH, File.READ) != OK:
		return false
	var d = parse_json(f.get_as_text())
	f.close()
	if typeof(d) != TYPE_DICTIONARY:
		return false
	depth = int(d.get("depth", 1))
	hero_pos = Vector2(int(d.get("hx", 2)), int(d.get("hy", 2)))
	hero_hp = int(d.get("hp", 24))
	hero_max_hp = int(d.get("mhp", 24))
	hero_atk = int(d.get("atk", 4))
	hero_lv = int(d.get("lv", 1))
	hero_xp = int(d.get("xp", 0))
	potions = int(d.get("pot", 2))
	grid = d.get("grid", [])
	fog = d.get("fog", [])
	enemies.clear()
	for e in d.get("enemies", []):
		enemies.append({"pos": Vector2(int(e["x"]), int(e["y"])), "hp": int(e["hp"]), "dmg": int(e["dmg"]), "boss": bool(e["boss"]), "name": str(e["name"])})
	items.clear()
	for it in d.get("items", []):
		items.append({"pos": Vector2(int(it["x"]), int(it["y"])), "type": str(it["type"])})
	return true

func rebuild_tilemaps_from_save():
	map_seen.clear()
	map_vis.clear()
	for y in range(MAP_H):
		for x in range(MAP_W):
			if fog[y][x] > 0:
				map_seen.set_cell(x, y, int(grid[y][x]))
			if fog[y][x] == 2:
				map_vis.set_cell(x, y, int(grid[y][x]))
	cam.position = hero_pos * TILE + Vector2(8, 16)

func delete_save():
	var dir = Directory.new()
	if dir.file_exists(SAVE_PATH):
		dir.remove(SAVE_PATH)

func setup_audio():
	var names = ["step", "hit", "potion", "stairs", "win", "bgm"]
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
				stream.loop_begin = 0
				stream.loop_end = int(stream.data.size() / 2)
			var p = AudioStreamPlayer.new()
			p.stream = stream
			if n == "bgm":
				p.volume_db = -2.5
			elif n == "step":
				p.volume_db = 6.0
			add_child(p)
			sfx[n] = p

func play_sfx(name: String):
	if sfx.has(name):
		sfx[name].play()

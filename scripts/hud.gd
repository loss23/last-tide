extends Control
## Everything flat: menu, lobby, bars, inventory, crafting, goals, chat and the end screen.

const D = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")
const Minimap = preload("res://scripts/minimap.gd")

const INK: Color = Color("2a2036")
const CREAM: Color = Color("fff6df")
const CORAL: Color = Color("ff7a59")
const SEA: Color = Color("12465c")
const SAVE: String = "user://settings.cfg"

var world: Node3D

var _menu: Control
var _lobby: Control
var _game: Control
var _end: Control
var _leave: Control

var _name_edit: LineEdit
var _ip_edit: LineEdit
var _menu_note: Label
var _hero: TextureRect
var _swatches: Array[Button] = []
var _roles: Array[Button] = []
var _role_note: Label
var _craft_role: int = -1
var _boss: VBoxContainer
var _boss_bar: ProgressBar
var _lobby_list: VBoxContainer
var _lobby_note: Label
var _start: Button
var _bars: Dictionary = {}
var _clock: Label
var _lives: Label
var _goal: VBoxContainer
var _hint: Label
var _bag: HBoxContainer
var _craft: PanelContainer
var _craft_rows: Dictionary = {}
var _toasts: VBoxContainer
var _chat: LineEdit
var _red: ColorRect
var _end_title: Label
var _end_text: Label
var _end_again: Button

var _bag_dirty: bool = true
var _goal_dirty: bool = true
var _last_hp: float = 100.0


func setup(the_world: Node3D) -> void:
	world = the_world
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()
	_build_game()
	_build_menu()
	_build_lobby()
	_build_end()
	_build_leave()
	_load_settings()
	world.session_changed.connect(_on_session)
	world.quest_changed.connect(func() -> void: _goal_dirty = true)
	world.inventory_changed.connect(func() -> void: _bag_dirty = true)
	world.toast.connect(_on_toast)
	world.ended.connect(_on_ended)
	world.closed.connect(_on_closed)
	_on_session()


# ---------------------------------------------------------------- looks

func _box(color: Color, radius: int, border: int, pad: int) -> StyleBoxFlat:
	var b: StyleBoxFlat = StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.set_border_width_all(border)
	b.border_color = INK
	b.content_margin_left = pad + 4
	b.content_margin_right = pad + 4
	b.content_margin_top = pad
	b.content_margin_bottom = pad
	return b


func _make_theme() -> Theme:
	var t: Theme = Theme.new()
	t.default_font_size = 24
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 6)
	t.set_stylebox("panel", "PanelContainer", _box(Color(SEA, 0.90), 14, 4, 12))
	t.set_stylebox("normal", "Button", _box(Color("1f6a82"), 12, 4, 6))
	t.set_stylebox("hover", "Button", _box(Color("2a86a2"), 12, 4, 6))
	t.set_stylebox("pressed", "Button", _box(Color("174f63"), 12, 4, 6))
	t.set_stylebox("disabled", "Button", _box(Color("35505c"), 12, 4, 6))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", CREAM)
	t.set_color("font_disabled_color", "Button", Color("a9bcc4"))
	t.set_stylebox("normal", "LineEdit", _box(CREAM, 10, 4, 6))
	t.set_stylebox("focus", "LineEdit", _box(Color(1, 1, 1, 0.0), 10, 4, 6))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color("8a7f95"))
	t.set_stylebox("background", "ProgressBar", _box(Color("0c2f40"), 9, 3, 0))
	return t


func _label(text: String, size_px: int = 24, color: Color = CREAM) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, action: Callable, bright: bool = false) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 52)
	if bright:
		b.add_theme_stylebox_override("normal", _box(CORAL, 12, 4, 6))
		b.add_theme_stylebox_override("hover", _box(Color("ff9474"), 12, 4, 6))
		b.add_theme_stylebox_override("pressed", _box(Color("d95f41"), 12, 4, 6))
		b.add_theme_color_override("font_color", INK)
		b.add_theme_color_override("font_hover_color", INK)
		b.add_theme_color_override("font_pressed_color", INK)
	b.pressed.connect(func() -> void: world.click())
	b.pressed.connect(action)
	return b


func _icon(id: String, px: float) -> TextureRect:
	var r: TextureRect = TextureRect.new()
	r.texture = Art.tex("i_" + id)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(px, px)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _page() -> Control:
	var c: Control = Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


func _centered(page: Control) -> VBoxContainer:
	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer = PanelContainer.new()
	center.add_child(panel)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.custom_minimum_size = Vector2(500, 0)
	panel.add_child(col)
	return col


func _clear(box: Node) -> void:
	for c: Node in box.get_children():
		box.remove_child(c)
		c.queue_free()


# ---------------------------------------------------------------- menu

func _build_menu() -> void:
	_menu = _page()
	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	center.add_child(row)

	var col: VBoxContainer = VBoxContainer.new()
	col.custom_minimum_size = Vector2(500, 0)
	col.add_theme_constant_override("separation", 8)
	row.add_child(col)
	var title: Label = _label("LAST TIDE", 84, Color("ffe05c"))
	title.add_theme_constant_override("outline_size", 20)
	col.add_child(title)
	col.add_child(_label("Build the boat. Escape the island.", 26))

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Your name"
	_name_edit.max_length = 14
	col.add_child(_name_edit)
	var colors: HBoxContainer = HBoxContainer.new()
	colors.add_theme_constant_override("separation", 8)
	col.add_child(colors)
	for i: int in range(D.COLORS.size()):
		var b: Button = _button("", _pick_color.bind(i))
		b.custom_minimum_size = Vector2(74, 36)
		b.add_theme_stylebox_override("normal", _box(D.COLORS[i], 10, 4, 4))
		b.add_theme_stylebox_override("hover", _box(D.COLORS[i].lightened(0.25), 10, 4, 4))
		b.add_theme_stylebox_override("pressed", _box(D.COLORS[i].darkened(0.15), 10, 4, 4))
		colors.add_child(b)
		_swatches.append(b)
	var jobs: HBoxContainer = HBoxContainer.new()
	jobs.add_theme_constant_override("separation", 6)
	col.add_child(jobs)
	for i: int in range(D.ROLES.size()):
		var j: Button = _button(D.ROLES[i]["name"], _pick_role.bind(i))
		j.custom_minimum_size = Vector2(118, 44)
		jobs.add_child(j)
		_roles.append(j)
	_role_note = _label("", 24, Color("ffe9a8"))
	col.add_child(_role_note)
	col.add_child(_button("Play alone", _on_solo, true))
	col.add_child(_button("Host for friends", _on_host))
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	col.add_child(line)
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "Host address"
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_ip_edit)
	line.add_child(_button("Join", _on_join))
	_menu_note = _label("", 24, Color("ffd0a8"))
	_menu_note.custom_minimum_size = Vector2(500, 30)
	_menu_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_menu_note)
	col.add_child(_label("WASD walk   E use   Space attack   Shift dodge\nC craft and build   T chat   Esc leave", 24))

	_hero = TextureRect.new()
	_hero.custom_minimum_size = Vector2(300, 420)
	_hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_hero)


func _pick_color(i: int) -> void:
	world.my_color = i
	_hero.texture = Art.tex("player_%d_0" % i)
	for k: int in range(_swatches.size()):
		_swatches[k].modulate = Color.WHITE if k == i else Color(0.72, 0.72, 0.72)


func _pick_role(i: int) -> void:
	world.my_role = i
	_role_note.text = D.ROLES[i]["info"]
	for k: int in range(_roles.size()):
		_roles[k].modulate = Color.WHITE if k == i else Color(0.62, 0.62, 0.62)


func _take_name() -> void:
	var n: String = _name_edit.text.strip_edges()
	world.my_name = n if n != "" else "Castaway"
	var file: ConfigFile = ConfigFile.new()
	file.set_value("player", "name", _name_edit.text)
	file.set_value("player", "color", world.my_color)
	file.set_value("player", "role", world.my_role)
	file.set_value("player", "address", _ip_edit.text)
	file.save(SAVE)


func _load_settings() -> void:
	var file: ConfigFile = ConfigFile.new()
	var color: int = 0
	var role: int = 0
	if file.load(SAVE) == OK:
		_name_edit.text = str(file.get_value("player", "name", ""))
		_ip_edit.text = str(file.get_value("player", "address", ""))
		color = clampi(int(file.get_value("player", "color", 0)), 0, D.COLORS.size() - 1)
		role = clampi(int(file.get_value("player", "role", 0)), 0, D.ROLES.size() - 1)
	_pick_color(color)
	_pick_role(role)


func _on_solo() -> void:
	_take_name()
	world.play_solo()


func _on_host() -> void:
	_take_name()
	_menu_note.text = world.host()


func _on_join() -> void:
	_take_name()
	var address: String = _ip_edit.text.strip_edges()
	_menu_note.text = world.join(address if address != "" else "127.0.0.1")


# ---------------------------------------------------------------- lobby

func _build_lobby() -> void:
	_lobby = _page()
	var col: VBoxContainer = _centered(_lobby)
	col.add_child(_label("The crew", 40, Color("ffe05c")))
	_lobby_list = VBoxContainer.new()
	col.add_child(_lobby_list)
	_lobby_note = _label("")
	_lobby_note.custom_minimum_size = Vector2(500, 0)
	_lobby_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_lobby_note)
	_start = _button("Start", func() -> void: world.start_round(), true)
	col.add_child(_start)
	col.add_child(_button("Back", func() -> void: world.leave()))


func _addresses() -> String:
	var out: PackedStringArray = PackedStringArray()
	for a: String in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("100.") or a.begins_with("172."):
			out.append(a)
	return ", ".join(out)


func _on_session() -> void:
	var phase: String = world.phase
	_menu.visible = phase == "menu"
	_lobby.visible = phase == "lobby" or phase == "connecting"
	_game.visible = phase == "play" or phase == "over"
	if phase != "over":
		_end.visible = false
	if phase == "menu":
		_leave.visible = false
		_craft.visible = false
		_close_chat()
	_goal_dirty = true
	_bag_dirty = true
	if phase == "play" and _craft_role != world.role_of(world.my_id()):
		_build_craft()
	if not _lobby.visible:
		return
	_clear(_lobby_list)
	if phase == "connecting":
		_lobby_note.text = "Connecting..."
		_start.visible = false
		return
	for id: int in world.crew:
		_lobby_list.add_child(_label("%s   %s" % [world.crew[id]["name"], D.ROLES[world.crew[id]["role"]]["name"]], 28, D.COLORS[world.crew[id]["color"]].lightened(0.2)))
	_start.visible = world.is_host()
	if world.is_host():
		_lobby_note.text = "Friends on your network join with:\n%s\nUp to %d players. They can also join later." % [_addresses(), D.MAX_PLAYERS]
	else:
		_lobby_note.text = "Waiting for the host to start."


# ---------------------------------------------------------------- in the game

func _build_game() -> void:
	_game = _page()
	_red = ColorRect.new()
	_red.color = Color(0.9, 0.1, 0.15, 0.0)
	_red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(_red)
	_red.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var left: VBoxContainer = VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_constant_override("separation", 6)
	_game.add_child(left)
	left.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	_add_bar(left, "hp", "heart", Color("f0476a"))
	_add_bar(left, "food", "cooked", Color("f0a03c"))
	_add_bar(left, "water", "water", Color("4fc3e8"))
	_craft = PanelContainer.new()
	_craft.visible = false
	left.add_child(_craft)

	var top: VBoxContainer = VBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 10)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_clock = _label("", 30)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_clock)
	_lives = _label("", 24, Color("ffd0da"))
	_lives.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_lives)
	_boss = VBoxContainer.new()
	_boss.visible = false
	_boss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_boss)
	var foe: Label = _label("The Tide Warden", 26, Color("8ff0e2"))
	foe.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss.add_child(foe)
	_boss_bar = ProgressBar.new()
	_boss_bar.show_percentage = false
	_boss_bar.max_value = 1.0
	_boss_bar.step = 0.001
	_boss_bar.custom_minimum_size = Vector2(440, 24)
	_boss_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_bar.add_theme_stylebox_override("fill", _box(Color("2fb5a8"), 9, 3, 0))
	_boss.add_child(_boss_bar)
	_toasts = VBoxContainer.new()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_toasts)

	var right: PanelContainer = PanelContainer.new()
	_game.add_child(right)
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_goal = VBoxContainer.new()
	_goal.custom_minimum_size = Vector2(350, 0)
	right.add_child(_goal)

	var map: Control = Minimap.new()
	map.world = world
	map.custom_minimum_size = Vector2(170, 170)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(map)
	map.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 18)
	map.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	map.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var bottom: VBoxContainer = VBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 12)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint = _label("", 28, Color("ffe05c"))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(_hint)
	_chat = LineEdit.new()
	_chat.placeholder_text = "Say something, then press Enter"
	_chat.max_length = 90
	_chat.custom_minimum_size = Vector2(480, 0)
	_chat.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_chat.visible = false
	_chat.text_submitted.connect(_on_chat)
	bottom.add_child(_chat)
	_bag = HBoxContainer.new()
	_bag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bag.alignment = BoxContainer.ALIGNMENT_CENTER
	_bag.add_theme_constant_override("separation", 4)
	_bag.custom_minimum_size = Vector2(0, 66)
	bottom.add_child(_bag)

	var open: Button = _button("Craft (C)", toggle_craft, true)
	_game.add_child(open)
	open.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	open.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _add_bar(box: Container, id: String, icon: String, color: Color) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	row.add_child(_icon(icon, 36))
	var bar: ProgressBar = ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(210, 24)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("fill", _box(color, 9, 3, 0))
	row.add_child(bar)
	_bars[id] = bar


func _build_craft() -> void:
	_craft_role = world.role_of(world.my_id())
	_clear(_craft)
	_craft_rows.clear()
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	_craft.add_child(col)
	for r: Dictionary in D.RECIPES:
		var id: String = r["id"]
		var b: Button = _button("", _on_craft.bind(id))
		b.custom_minimum_size = Vector2(430, 35)
		b.tooltip_text = r["info"]
		col.add_child(b)
		var row: HBoxContainer = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
		row.offset_left = 10
		row.offset_right = -10
		row.add_child(_icon(id, 28))
		var title: Label = _label(r["name"], 24)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		var cost: Dictionary = D.price(id, _craft_role)
		for item: String in cost:
			row.add_child(_label(str(cost[item]), 24))
			row.add_child(_icon(item, 26))
		_craft_rows[id] = b


func _on_craft(id: String) -> void:
	world.craft(id)
	if world.placing != "":
		_craft.visible = false


func toggle_craft() -> void:
	_craft.visible = not _craft.visible


func toggle_leave() -> void:
	if world.phase == "play":
		_leave.visible = not _leave.visible


func _fill_bag() -> void:
	_bag_dirty = false
	_clear(_bag)
	for item: String in D.ITEMS:
		var n: int = int(world.inventory.get(item, 0))
		if n <= 0:
			continue
		var b: Button = _button("", func() -> void: world.use_item(item))
		b.custom_minimum_size = Vector2(60, 60)
		b.tooltip_text = "%s\nRight click: give one to a friend nearby" % D.ITEMS[item]["name"]
		b.gui_input.connect(_on_bag_input.bind(item))
		_bag.add_child(b)
		var pic: TextureRect = _icon(item, 42)
		b.add_child(pic)
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
		var count: Label = _label(str(n), 24)
		b.add_child(count)
		count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 3)
		count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		count.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if _craft_rows.is_empty():
		return
	for r: Dictionary in D.RECIPES:
		var ok: bool = true
		var cost: Dictionary = D.price(r["id"], _craft_role)
		for item: String in cost:
			if int(world.inventory.get(item, 0)) < cost[item]:
				ok = false
		_craft_rows[r["id"]].modulate = Color.WHITE if ok else Color(1, 1, 1, 0.5)


func _on_bag_input(event: InputEvent, item: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		world.give_item(item)


func _fill_goal() -> void:
	_goal_dirty = false
	_clear(_goal)
	var stage: int = clampi(world.quest["stage"], 0, 3)
	_goal.add_child(_label("%d/4  %s" % [stage + 1, D.STAGES[stage]["name"]], 28, Color("ffe05c")))
	var need: Dictionary = world.quest["need"]
	var have: Dictionary = world.quest["have"]
	for item: String in need:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_child(_icon(item, 34))
		var got: int = int(have.get(item, 0))
		row.add_child(_label("%d / %d" % [got, need[item]], 24, Color("a6f08a") if got >= need[item] else CREAM))
		_goal.add_child(row)
	if stage == 3:
		_goal.add_child(_wrapped("Push off, hold the beach and beat what comes out of the sea."))
	else:
		_goal.add_child(_wrapped("Carry these to the boat on the south beach."))
	for m: String in D.MARKS:
		var info: Dictionary = D.MARKS[m]
		var found: bool = world.quest["parts"].has(info["part"])
		if stage == 3:
			continue
		var line: HBoxContainer = HBoxContainer.new()
		line.add_child(_icon(info["part"], 34))
		line.add_child(_wrapped("Found" if found else "%s, %s" % [info["name"], world.island.mark_where[m]], Color("a6f08a") if found else CREAM, 312))
		_goal.add_child(line)
	var charms: HBoxContainer = HBoxContainer.new()
	for r: String in world.quest["relics"]:
		charms.add_child(_icon(r, 40))
	_goal.add_child(charms)


func _wrapped(text: String, color: Color = CREAM, width: float = 350.0) -> Label:
	var l: Label = _label(text, 24, color)
	l.custom_minimum_size = Vector2(width, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _process(dt: float) -> void:
	if world == null or not _game.visible:
		return
	if _bag_dirty:
		_fill_bag()
	if _goal_dirty:
		_fill_goal()
	_boss.visible = world.boss_hp >= 0.0
	_boss_bar.value = world.boss_hp
	_bars["hp"].max_value = 100.0 + (30.0 if D.ROLES[world.role_of(world.my_id())]["id"] == "hunter" else 0.0) + (20.0 if world.quest["relics"].has("sun") else 0.0)
	for id: String in _bars:
		_bars[id].value = world.stats[id]
		var low: bool = world.stats[id] < 25.0
		_bars[id].modulate = Color(1.5, 1.5, 1.5) if low and fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.3 else Color.WHITE
	if world.stats["hp"] < _last_hp - 4.0:
		_red.color.a = 0.4
	_last_hp = world.stats["hp"]
	_red.color.a = maxf(_red.color.a - dt, 0.0)

	var day: int = int(world.clock / D.DAY_LENGTH) + 1
	var part: float = D.day_part(world.clock)
	var daytime: String = "Morning"
	if D.is_night(world.clock):
		daytime = "Night"
	elif part >= 0.55 and part <= D.NIGHT_FROM:
		daytime = "Evening"
	elif part >= 0.3 and part < 0.55:
		daytime = "Afternoon"
	if world.launch >= 0.0:
		_clock.text = "Hold the beach: %d" % ceili(world.launch) if world.launch > 0.0 else "Finish the Warden!" if world.boss_hp >= 0.0 else "Everyone to the boat!"
	else:
		_clock.text = "Day %d of %d   %s" % [mini(day, D.DAYS), D.DAYS, daytime]
	_lives.text = "Lives left: %d" % world.lives

	var hint: String = ""
	if world.phase == "play" and not world.can_move() and world.actors.has(world.my_id()):
		if not world.actors[world.my_id()].visible:
			hint = "You are lost. The crew carries on without you."
		elif world.crew.size() > 1:
			hint = "You are down. A friend can help you up."
		else:
			hint = "You black out..."
	elif world.placing != "":
		hint = "E   Place it here      Right click   Cancel"
	elif not world.target.is_empty():
		hint = "E   %s" % world.target["text"]
	_hint.text = hint


func _on_toast(text: String, tone: int) -> void:
	var color: Color = [CREAM, Color("ffb08a"), Color("bfe8ff")][clampi(tone, 0, 2)]
	var l: Label = _wrapped(text, color, 520.0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toasts.add_child(l)
	if _toasts.get_child_count() > 4:
		var old: Node = _toasts.get_child(0)
		_toasts.remove_child(old)
		old.queue_free()
	var tw: Tween = l.create_tween()
	tw.tween_interval(4.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)


# ---------------------------------------------------------------- chat, end, leaving

func open_chat() -> void:
	if world.phase != "play" or _chat.visible:
		return
	_chat.visible = true
	_chat.text = ""
	world.typing = true
	_chat.grab_focus.call_deferred()


func _on_chat(text: String) -> void:
	if text.strip_edges() != "":
		world.chat.rpc_id(1, text)
	_close_chat()


func _close_chat() -> void:
	world.typing = false
	_chat.visible = false


func _input(event: InputEvent) -> void:
	if world != null and world.typing and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_close_chat()
		get_viewport().set_input_as_handled()


func _build_end() -> void:
	_end = _page()
	_end.visible = false
	var col: VBoxContainer = _centered(_end)
	_end_title = _label("", 52, Color("ffe05c"))
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_end_title)
	_end_text = _label("", 26)
	_end_text.custom_minimum_size = Vector2(500, 0)
	_end_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_end_text)
	_end_again = _button("New island", func() -> void: world.start_round(), true)
	col.add_child(_end_again)
	col.add_child(_button("Main menu", func() -> void: world.leave()))


func _on_ended(win: bool, reason: String, days: float) -> void:
	_close_chat()
	_craft.visible = false
	_leave.visible = false
	_end_title.text = "YOU ESCAPED!" if win else "NO ESCAPE"
	_end_text.text = "%s\nTime on the island: %.1f days." % [reason, days]
	_end_again.visible = world.is_host()
	if not world.is_host():
		_end_text.text += "\nThe host can start a new island."
	_end.visible = true


func _build_leave() -> void:
	_leave = _page()
	_leave.visible = false
	var col: VBoxContainer = _centered(_leave)
	col.add_child(_label("Leave the island?", 40, Color("ffe05c")))
	col.add_child(_label("The game keeps running meanwhile."))
	col.add_child(_button("Keep playing", toggle_leave, true))
	col.add_child(_button("Main menu", func() -> void: world.leave()))


func _on_closed(reason: String) -> void:
	_menu_note.text = reason

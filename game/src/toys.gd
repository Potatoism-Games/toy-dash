extends "res://src/field.gd"
## The toys and the block rail round the arena.
## Sheets come from tools/pack_toys.cjs. Every toy stands on the same spot of its cell and looks right.

const TOYS := ["duck", "bear", "plane", "robot", "dino", "elephant", "soldier", "truck", "penguin", "bunny", "turtle", "kangaroo",
	"octopus", "horse", "matryoshka"]
## Heroes still waiting for their own model are drawn from a stand-in toy in their colour: [stand-in, colour].
## Once art/toys holds all six of <id>.webp, <id>_light.webp, <id>_face.webp, <id>_face_light.webp, <id>_menu.webp and <id>_menu_light.webp
## (release/영웅_작업지시서.md) the hero's own sheets are drawn as they are, with nothing to change here.
const STAND_INS := {"penguin": ["duck", "#7f9cc8"], "bunny": ["bear", "#ffc8dc"], "turtle": ["truck", "#56b89a"],
	"kangaroo": ["dino", "#d9a066"], "octopus": ["robot", "#b88cf0"], "horse": ["elephant", "#ffd27a"], "matryoshka": ["soldier", "#ff8a7a"]}
## How much of the stand-in's colour lies flat over it, so it never passes for the toy it borrows.
const HERO_WASH := .3
## Cells of the fight sheet, 8 across: 12 idle, 6 winding up, 5 flying, 9 bouncing back, 16 falling over.
const IDLE := 0
const WIND := 12
const FLY := 18
const BACK := 23
const FALL := 32
## The big sheet for menus, 7 across: 12 idle, 16 of the toy's own trick.
const TRICK := 12
## A toy cell is this much wider than the size asked for, and its feet sit this far below the middle.
const TOY_SCALE := 1.3
const TOY_FOOT := .21
const FOOT_LINE := .32

## Enemies that are toys already. The others still use their stand-in picture.
const MOBS := {"sword": "teeth", "archer": "card", "heavy": "monkey", "boss_mage": "box_giant", "lancer": "train", "guard": "crab", "bomber": "frog",
	"alchemist": "croc", "crossbow": "jack", "priest": "musicbox", "powder": "balloon", "twin": "yoyo", "spike": "top", "boss_guard": "king_giant", "king_card": "card_king",
	"lancer_big": "train_giant", "tincan": "tincan"}
## Tall bosses are shot in a wider cell with their feet lower. [cell size against the others, foot below the middle]
const TALL := {"card_king": [1.3, .3], "king_giant": [1.3, .3], "box_giant": [1.3, .3], "train_giant": [1.3, .3],
	"top_king": [1.3, .3], "monkey_drum": [1.3, .3], "musicbox_queen": [1.3, .3], "croc_captain": [1.3, .3], "crab_giant": [1.3, .3],
	"tincan_giant": [1.3, .3], "balloon_giant": [1.3, .3]}
## Cells of an enemy sheet, 8 across: 12 idle, 8 warning, 12 attacking, 12 falling over, 8 walking.
const WARN := 12
const STRIKE := 20
const DROP := 32
const WALK := 44
## The walk loop shows this long after the enemy last stepped, so a short stop does not flicker.
const WALK_HOLD := .2
## A cell is 5 units wide. This many pixels for each pixel of the enemy's radius, feet a quarter below the middle.
const MOB_SCALE := 5.2
const MOB_FOOT := .25
## The king's shield is drawn from 32 sides. Cell 0 faces right, then clockwise.
const SHIELD_TURNS := 32

## The camera looks down at 35 degrees: depth shrinks by the sine, height by the cosine. 30 pixels to a unit.
const DEPTH := .5736
const RISE := .8192
const RAIL_WIDE := 10.8
## Themed rails, one sheet per arena from tools/pack_props.cjs: rows of light blocks, mid blocks and corner posts,
## each shot from 16 sides. Cell 0 runs to the right, then clockwise on the ground. [cell width, height, floor x, floor y]
const RAIL_SHEETS := ["forest", "desert", "sky", "sea", "autumn", "night"]
const RAIL_CELL := [47.0, 34.0, 23.5, 22.5]
const RAIL_TURNS := 16
const RAIL_PIECE := 43.0

## The cartoon light, see shaders/toon.gdshader. Toys get a line, the arena does not, so toys stand out.
const TOON_FILE := "res://art/toon.json"

var looks := {}
var toons := {}


## Lets go of a cartoon look. The pen holds it until no layer uses it (pen.gd let_go).
func drop_toon(key: String) -> void:
	if toons.has(key):
		if pen:
			pen.let_go(toons[key])
		toons.erase(key)


var flat_look: ShaderMaterial
var toy_sheets := {}
var toy_faces := {}
var mob_sheets := {}
var rails := {}
var rail_sheets := {}
## The rail blocks of this frame in depth order, which of them are drawn, and whose sheet they use.
var rail_now: Array = []
var rail_next := 0
var rail_look := 0
## Where the rail flexes after a bounce (effects.gd adds them, drawing only): {x, y on screen, nx, ny into the
## field, age, power px}. The blocks within FLEX_REACH bow out and spring back.
const FLEX_REACH := 70.0
const FLEX_LIFE := .45
var flexes: Array[Dictionary] = []
var was_dashing := false
var fly_from := -9.0
var back_from := -9.0


func read_toon() -> void:
	looks = (ResourceLoader.load(TOON_FILE, "", ResourceLoader.CACHE_MODE_REPLACE) as JSON).data.duplicate(true)
	apply_toon()


func write_toon() -> bool:
	var file := FileAccess.open(TOON_FILE, FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify(looks, "\t", false) + "\n")


func apply_toon() -> void:
	for file: String in toons:
		_tune(file)
	rails.clear()


func _tune(file: String) -> void:
	var look: ShaderMaterial = toons[file]
	# The toy icons get the same cartoon light and line as the toys.
	# Props (obstacles, doors, items, rails) are toys on the floor too, so they get the toys' light and line.
	var kind: String = "toy" if file.get_file().get_slice("_", 0) in TOYS + MOBS.values() or file.begins_with("ui/") or file.begins_with("props/") else "map"
	for key: String in looks[kind]:
		var value: Variant = looks[kind][key]
		look.set_shader_parameter(key, Color.html(value) if value is String else value)
	# An enemy sheet is shown at a different size per texel than a hero, so its line is scaled to look as thick on screen.
	if file.begins_with("foes/"):
		look.set_shader_parameter("line", looks.toy.line * _mob_line(file.get_file()))
	# Prop sheets hold two texels per game pixel.
	if file.begins_with("props/"):
		look.set_shader_parameter("line", hero_line() * 2)
	# A rail is drawn twice: its ink silhouette, then the blocks with no line (see _rail_art).
	if file.begins_with("props/rail_"):
		var ink := file.ends_with("#ink")
		look.set_shader_parameter("silhouette", 1.0 if ink else 0.0)
		if not ink:
			look.set_shader_parameter("line", 0.0)
			look.set_shader_parameter("inner", 0.0)
	# The big menu cells are shown larger, so their line is thinner in the sheet and the border gets smoothed.
	if file.ends_with("_menu"):
		look.set_shader_parameter("line", looks.toy.line * .6)
		look.set_shader_parameter("soft", maxf(looks.toy.soft, .035))
		look.set_shader_parameter("ease", 1.0)
	# The line was tuned on 384 texel cells (576 for the menu sheets). A hero sheet stored smaller keeps the same line
	# on screen, so the web download can carry sheets no sharper than a phone shows them.
	if file.begins_with("toys/") and not file.ends_with("_face"):
		var menu := file.ends_with("_menu")
		var sheet: Texture2D = load("res://art/%s.webp" % file)
		var edge := sheet.get_width() / (7.0 if menu else 8.0)
		look.set_shader_parameter("line", looks.toy.line * (.6 if menu else 1.0) * edge / (576.0 if menu else 384.0))


## How wide a starting hero's line is on screen, in game pixels.
func hero_line() -> float:
	return looks.toy.line * 77.0 * TOY_SCALE / 384.0


## How much thinner, in sheet texels, an enemy's line must be to match a hero's on screen.
## A hero of the starting size shows 77 * TOY_SCALE pixels over a 384 texel cell; an enemy shows its body radius * MOB_SCALE.
func _mob_line(id: String) -> float:
	var big: bool = TALL.has(id) or id.begins_with("king_giant")
	var r: float = 32.0 if big else 19.0
	var tall: float = TALL.get(id, [1.0])[0]
	var cell: float = mob_sheet(id).get_width() / 8.0
	return (77.0 * TOY_SCALE / 384.0) / (r * MOB_SCALE * tall / cell)


## Turns the cartoon light on for one picture. Its light lies beside it, as name_light.webp.
func toon(file: String) -> void:
	pen.shader(toon_look(file).get_rid())


func toon_look(file: String) -> ShaderMaterial:
	if not toons.has(file):
		var out := ShaderMaterial.new()
		out.shader = load("res://shaders/toon.gdshader")
		out.set_shader_parameter("guide", load("res://art/%s_light.webp" % file.get_slice("#", 0)))
		toons[file] = out
		_tune(file)
	return toons[file]


## The sheets a hero is drawn from: its own once they are all there, else its stand-in's. Looked up once a hero.
var toy_arts := {}


func toy_art(id: String) -> String:
	if not toy_arts.has(id):
		var own := true
		if STAND_INS.has(id):
			for part in ["", "_light", "_face", "_face_light", "_menu", "_menu_light"]:
				own = own and ResourceLoader.exists("res://art/toys/%s%s.webp" % [id, part])
		toy_arts[id] = id if own else STAND_INS[id][0]
	return toy_arts[id]


## A stand-in's colour, multiplied in. Its own sheet is drawn as it is.
func toy_tint(id: String) -> Color:
	return Color.WHITE if toy_art(id) == id else Color.html(STAND_INS[id][1]).lerp(Color.WHITE, .2)


## The light flat wash of a stand-in's colour over it, or nothing.
func toy_wash(id: String) -> Color:
	return Color(Color.html(STAND_INS[id][1]), HERO_WASH) if toy_art(id) != id else Color(1, 1, 1, 0)


func toy_sheet(id: String, big: bool) -> Texture2D:
	id = toy_art(id)
	var key := id + ("_menu" if big else "")
	if not toy_sheets.has(key):
		# A sheet is large, so only the toy on screen stays in memory.
		for old: String in toy_sheets.keys():
			if old.trim_suffix("_menu") != id:
				toy_sheets.erase(old)
				drop_toon("toys/" + old)
		# On the web only the duck comes in the first download; the others arrive with the fight's pictures.
		if not ResourceLoader.exists("res://art/toys/%s.webp" % key):
			return null
		toy_sheets[key] = load("res://art/toys/%s.webp" % key)
	return toy_sheets[key]


func toy_face(id: String) -> Texture2D:
	id = toy_art(id)
	if not toy_faces.has(id):
		toy_faces[id] = load("res://art/toys/%s_face.webp" % id)
	return toy_faces[id]


## A hero's face picture in its toon light, its stand-in coloured.
func face_picture(id: String, x: float, y: float, w: float, h: float) -> void:
	toon("toys/" + toy_art(id) + "_face")
	pen.picture(toy_face(id), x, y, w, h, toy_tint(id))
	var wash := toy_wash(id)
	if wash.a > 0:
		pen.shader(flat_look.get_rid())
		pen.picture(toy_face(id), x, y, w, h, wash)
	pen.shader(RID())


func toy(id: String, cell: int, x: float, y: float, size: float, flip := false, big := false, flat: Variant = null) -> void:
	var across := 7 if big else 8
	var sheet := toy_sheet(id, big)
	var w := size * TOY_SCALE
	if not sheet:
		# Until the sheet arrives the toy shows its face picture, which is always there.
		face_picture(id, x - w * .3, y + size * FOOT_LINE - w * .62, w * .6, w * .6)
		return
	var edge := sheet.get_width() / float(across)
	pen.save()
	pen.translate(x, y + size * FOOT_LINE - w * TOY_FOOT)
	if flip:
		pen.scale(-1, 1)
	if flat == null:
		toon("toys/" + toy_art(id) + ("_menu" if big else ""))
	else:
		pen.shader(flat_look.get_rid())
	@warning_ignore("integer_division")
	var from := Rect2(cell % across * edge, cell / across * edge, edge, edge)
	pen.part(sheet, from, -w / 2, -w / 2, w, w, toy_tint(id) if flat == null else flat)
	var wash := toy_wash(id)
	if flat == null and wash.a > 0:
		pen.shader(flat_look.get_rid())
		pen.part(sheet, from, -w / 2, -w / 2, w, w, wash)
	pen.shader(RID())
	pen.restore()


func mob_sheet(id: String) -> Texture2D:
	if not mob_sheets.has(id):
		# On the web the enemies arrive after the title (main.gd _fetch_more_art).
		if not ResourceLoader.exists("res://art/foes/%s.webp" % id):
			return null
		mob_sheets[id] = load("res://art/foes/%s.webp" % id)
	return mob_sheets[id]


## The bosses are large and rare, so they leave the memory after their fight.
## Those the new wave still shows stay: they were read during the rest before it (warm_big).
const BIG_FOES := ["king_giant", "king_giant_shield", "box_giant", "card_king", "train_giant", "top_king", "monkey_drum", "musicbox_queen",
	"croc_captain", "crab_giant", "tincan_giant", "balloon_giant"]


func drop_king() -> void:
	var keep := big_sheets(room)
	for id: String in BIG_FOES:
		if not keep.has(id):
			mob_sheets.erase(id)
			drop_toon("foes/" + id)


## The hero's big menu sheet is only for menus; a fight draws the smaller one.
## The painted rooms behind the capsule draw, the hero shop and the board (ToyStudio Capsule/Shop and Backgrounds,
## 840 x 1640 art kept at 630 x 1230 in art/ui/back_<id>.webp). One is held at a time, read when its screen first
## draws, and let go with the menu toys when a run starts.
var room_pics := {}


## Whether room id's picture is in the build. The newer rooms (result, pause, settings) may not be yet; their screens
## keep their old look until the file is there. Looked up once a room.
var room_have := {}


func has_room(id: String) -> bool:
	if not room_have.has(id):
		room_have[id] = ResourceLoader.exists("res://art/ui/back_%s.webp" % id)
	return room_have[id]


## Draws room id over the whole 420 x 820 screen. Its proportions are the screen's, so nothing is cut.
func room_back(id: String) -> void:
	if not room_pics.has(id):
		room_pics.clear()
		room_pics[id] = load("res://art/ui/back_%s.webp" % id)
	pen.picture(room_pics[id], 0, 0, W, H)


func drop_menu() -> void:
	room_pics.clear()
	for key: String in toy_sheets.keys():
		if key.ends_with("_menu"):
			toy_sheets.erase(key)
			drop_toon("toys/" + key)


## The sheet a new boss kind is drawn from: its own once art/foes holds it (see release/보스_작업지시서.md), else the
## stand-in. Looked up once a kind.
var form_sheets := {}


func form_sheet(form: String) -> String:
	if not form_sheets.has(form):
		var own: String = FORMS[form][4]
		form_sheets[form] = own if ResourceLoader.exists("res://art/foes/%s.webp" % own) and ResourceLoader.exists("res://art/foes/%s_light.webp" % own) else FORMS[form][2]
	return form_sheets[form]


## The stand-in's colour. Its own sheet is drawn as it is.
func form_tint(form: String) -> Color:
	return Color.WHITE if form_sheet(form) == FORMS[form][4] else Color.html(FORMS[form][3]).lerp(Color.WHITE, .25)


## A new boss kind in its sheet. A stand-in gets its colour twice: multiplied in, and a light flat wash over it, so it
## does not pass for the enemy it borrows. Its own sheet is drawn as it is.
func form_mob(form: String, cell: int, x: float, y: float, size: float, flip := false, hit := false) -> void:
	var own: bool = form_sheet(form) == FORMS[form][4]
	var col := Color.html(FORMS[form][3])
	mob(form_sheet(form), cell, x, y, size, flip, .78 if hit else 0.0 if own else FORM_WASH, Color(1, .97, .9) if hit else col, form_tint(form))


const FORM_WASH := .34


## The large sheets wave n shows: its boss, or its mini bosses and their partner (see summon).
func big_sheets(n: int) -> Array:
	if boss_wave(n):
		var kind := boss_kind(n)
		var out: Array = ["king_giant", "king_giant_shield"] if kind == "king" else ["box_giant"] if kind == "box" else ["card_king"] if kind == "card" else ["train_giant"] if kind == "train" else kind_sheets(kind)
		# The big one that walks in beside it (combat.gd _escort).
		if kind == "king" and n >= KING_RING_FROM or kind == "card" and n >= 25:
			out.append("train_giant")
		elif kind == "box" and n >= 20 or kind != "king" and kind != "card" and n >= 25:
			out.append("card_king")
		return out
	var out := []
	for kind: String in [mini_kind(n) if n % 5 == 3 or n >= 26 else "", partner_kind(n)]:
		for id: String in kind_sheets(kind):
			if not out.has(id):
				out.append(id)
	return out


## The big crab robot's own claw shield (release/큰집게_재작업지시서.md) once both its sheets are in, else the small
## crab's. Looked up once.
var giant_claws := ""


func crab_shield_sheet(form: String) -> String:
	if form != "crab":
		return "crab_shield"
	if giant_claws.is_empty():
		var own := ResourceLoader.exists("res://art/foes/crab_giant_shield.webp") and ResourceLoader.exists("res://art/foes/crab_giant_shield_light.webp")
		giant_claws = "crab_giant_shield" if own else "crab_shield"
	return giant_claws


## The sheets a boss or mini boss kind is drawn from.
func kind_sheets(kind: String) -> Array:
	if FORMS.has(kind):
		return [form_sheet(kind)] + ([crab_shield_sheet(kind)] if kind == "crab" else [])
	return {"train": ["train_giant"], "card": ["card_king"], "frog": ["frog"]}.get(kind, [])


## Pictures read ahead one a frame while nothing is fighting, so an enemy or an effect does not stall
## the fight the first time it shows. Reading a sheet takes 25 to 60 ms on a phone. main.gd warm_step reads them.
## An entry is "mob:id", "vfx:id", "extra:id", "tg:id", or a toon look's file.
var warm_list: Array[String] = []
## The engine frame warm_step last ran in. A test that steps the game by hand never runs it.
var warm_frame := -9
## Where there are threads (the PC build) a waiting picture is read on another thread and put in place when ready, so
## no frame stalls on it. The web build has none: there a picture is read whole in one frame, so that frame is one
## the player is not aiming or dashing in (main.gd _warm_wait).
var load_threads := OS.has_feature("threads")
## The entry of warm_list being read on another thread ("-" once a return to the lobby no longer wants it).
var warm_job := ""


## Whether a warm_list entry is waiting or being read.
func warming(job: String) -> bool:
	return warm_job == job or warm_list.has(job)


## The rest before wave n reads its bosses and every enemy it can bring (the special ones come from all waves so far,
## see _special_spawn), the sheet and its light on separate frames.
func warm_big(n: int) -> void:
	var ids: Array = big_sheets(n)
	for type: int in wave_types(n):
		ids += _type_sheets(type)
	ids.reverse()
	for id: String in ids:
		if not mob_sheets.has(id):
			warm_list.push_front("foes/" + id)
			warm_list.push_front("mob:" + id)


## The ordinary enemy types wave n can bring: the three plain ones, each wave's newcomer so far, and its partner.
## The twins (12) come only as their own wave's newcomer (combat.gd _special_spawn leaves them out), so their sheet
## is read for that wave and let go after it (art.gd release_for).
func wave_types(n: int) -> Array:
	var out := [1, 2, 3]
	for wave: int in INTRO:
		if wave <= n and not (INTRO[wave] in ONE_WAVE_TYPES and n > wave + 1):
			out.append(INTRO[wave])
	if partner(n) > 0:
		out.append(partner(n))
	return out


## Enemy types that only ever walk in on the wave that brings them in (see wave_types).
const ONE_WAVE_TYPES := [12]


## Queues the sheets of ordinary enemy type at the end of warm_list.
func _warm_mob(type: int) -> void:
	for id: String in _type_sheets(type):
		if not warm_list.has("foes/" + id):
			warm_list += ["mob:" + id, "foes/" + id]


## An ordinary enemy's sheets: the crab's shield and the dizzy top are their own sheets.
func _type_sheets(type: int) -> Array:
	if type <= 0 or not MOBS.has(FOE_ART[type]):
		return []
	var id: String = MOBS[FOE_ART[type]]
	return [id] + (["crab_shield"] if id == "crab" else ["top_dizzy"] if id == "top" else [])


const MOB_TALL := [1.0, MOB_FOOT]


## x and y are where it stands, size is its radius.
func mob(id: String, cell: int, x: float, y: float, size: float, flip := false, white := 0.0, glow := Color(1, .97, .9), tint := Color.WHITE) -> void:
	var sheet := mob_sheet(id)
	if not sheet:
		return
	var edge := sheet.get_width() / 8.0
	var tall: Array = TALL.get(id, MOB_TALL)
	var w: float = size * MOB_SCALE * tall[0]
	var foot: float = tall[1]
	var at := Transform2D(Vector2(-1 if flip else 1, 0), Vector2(0, 1), Vector2(x, y))
	@warning_ignore("integer_division")
	var part := Rect2(cell % 8 * edge, cell / 8 * edge, edge, edge)
	var to := Rect2(-w / 2, -w * (.5 + foot), w, w)
	toon("foes/" + id)
	pen.part_at(sheet, part, at, to, tint)
	if white > 0:
		pen.shader(flat_look.get_rid())
		pen.part_at(sheet, part, at, to, Color(glow, white))
	pen.shader(RID())


## The warning follows the real countdown, so the picture never lies about when it strikes.
func mob_cell(e: Foe, wind: float) -> int:
	if e.fallen >= 0:
		return DROP + mini(11, int(e.fallen * 12))
	if wind > 0:
		return WARN + mini(7, int(wind * 11))
	if e.rush:
		return STRIKE + 2
	var since := time - e.struck
	if since >= 0 and since < .74:
		return STRIKE + mini(11, int(since * 16))
	if walking(e):
		# Each enemy starts its steps at its own point of the loop, so a crowd does not march in step.
		return WALK + posmod(int(e.stride * 8) + hash(e.get_instance_id()), 8)
	return IDLE + int((time + e.full * .37 + e.side * .2) * 8) % 12


## An enemy walks while its stride grows and it really goes somewhere. The note lives on the enemy as a
## picture-only meta value [stride, x, y, when it last stepped], so the rules never see it.
func walking(e: Foe) -> bool:
	if e.dazed > 0:
		return false
	if not e.has_meta("walk"):
		e.set_meta("walk", [e.stride, e.x, e.y, -9.0])
	var m: Array = e.get_meta("walk")
	if e.stride != m[0]:
		if absf(e.x - m[1]) + absf(e.y - m[2]) > .01:
			m[3] = time
		m[0] = e.stride
		m[1] = e.x
		m[2] = e.y
	var gap: float = time - m[3]
	return gap >= 0 and gap < WALK_HOLD


## Which picture the hero shows in a fight.
func hero_cell() -> int:
	if demise.size():
		return FALL + clampi(int((ui_time - demise.t - .1) * 12), 0, 15)
	if drag:
		return WIND + clampi(int(hypot(drag.b.x - drag.a.x, drag.b.y - drag.a.y) / full_pull() * 6), 0, 5)
	var flying := dash != null
	if flying != was_dashing:
		was_dashing = flying
		if flying:
			fly_from = time
			fly_at = Vector2(p.x, p.y)
			fly_armed = armed
			fly_left = dash.path.size() > 0 and dash.path[0].b.x < p.x
		else:
			back_from = time
	if flying:
		return FLY + clampi(int((time - fly_from) * 30), 0, 4)
	var since := time - back_from
	if since >= 0 and since < .36:
		return BACK + int(since * 25)
	return IDLE + int(time * 8) % 12


# Skill casts (release/스킬연출_작업지시서.md). Drawing only: use_skill() stamps cast_t, and the hero plays a short
# pose. The hero's own cast sheet art/toys/<id>_cast.webp (+ _light), CAST_CELLS cells of the fight sheet's size in
# one row, is used as soon as it is there; until then the fight sheet cells in CAST_REUSE stand in.
# Cell CAST_MARK of a pose is where the hit lands: the cells before it spread over the wait before the hit (only the
# bear waits, HUG_WAIT), the rest run at CAST_FPS. The other skills hit on the button's frame, so they start on it.
const CAST_FPS := 24.0
const CAST_CELLS := 8
const CAST_REUSE := {
	"duck": [15, 16, 17, 16, 15, 25, 27, 29, 31],
	"bear": [12, 13, 14, 15, 15, 15, 18, 19, 23, 26, 29, 31],
	"plane": [12, 13, 14, 15, 15, 14, 13, 12],
	"robot": [16, 17, 17, 16, 15, 23, 25, 27, 29, 31],
	"dino": [30, 31, 31, 24, 25, 26, 27],
	"elephant": [17, 17, 16, 16, 15, 25, 27, 29, 31],
	"soldier": [14, 15, 14, 13, 25, 27, 29, 31],
	"truck": [14, 15, 16, 17, 16, 25, 28, 31],
	# The seven newer heroes have no cast sheet yet: a wind-up from their dash, then its bounce back.
	"penguin": [14, 15, 16, 17, 16, 15, 25, 27, 29, 31], "bunny": [15, 16, 17, 17, 16, 24, 26, 28, 31],
	"turtle": [14, 15, 16, 17, 17, 16, 25, 28, 31], "kangaroo": [16, 17, 20, 20, 19, 25, 27, 29, 31],
	"octopus": [15, 16, 17, 17, 16, 25, 27, 29, 31], "horse": [14, 15, 16, 17, 16, 15, 25, 27, 29, 31],
	"matryoshka": [15, 16, 17, 16, 25, 28, 31]}
const CAST_MARK := {"bear": 6}
## The bounce over the pose, drawing only: hop up, squash, kick back away from where the hero looks (game px).
const CAST_BOB := {"duck": [9.0, .08, 0.0], "bear": [0.0, .14, 0.0], "plane": [5.0, .03, 2.0], "robot": [3.0, .1, 0.0],
	"dino": [2.0, .2, 0.0], "elephant": [0.0, .1, 5.0], "soldier": [3.0, .08, 4.0], "truck": [5.0, .1, 0.0],
	"penguin": [4.0, .1, 0.0], "bunny": [10.0, .12, 0.0], "turtle": [0.0, .12, 4.0], "kangaroo": [3.0, .08, 5.0],
	"octopus": [2.0, .14, 0.0], "horse": [4.0, .06, 3.0], "matryoshka": [3.0, .12, 0.0]}
const CAST_BOB_TIME := .4
var cast_t := -9.0
var cast_wait := 0.0
## The x the hero turns to while casting (NAN: as usual), and the angle a turned cast effect points along.
var cast_look := NAN
var cast_angle := 0.0
var cast_sheets := {}
## Where and when the last dash started, and whether it carried an armed skill (the duck's drops fall there).
var fly_at := Vector2()
var fly_armed := false
var fly_left := false


func cast_sheet(id: String) -> Texture2D:
	if not cast_sheets.has(id):
		# Only the hero in the fight keeps its cast sheet.
		for old: String in cast_sheets.keys():
			cast_sheets.erase(old)
			drop_toon("toys/%s_cast" % old)
		var path := "res://art/toys/%s_cast.webp" % id
		cast_sheets[id] = load(path) if ResourceLoader.exists(path) else null
	return cast_sheets[id]


## The cell of the cast pose now, counted from 0, or -1 when no cast plays.
func cast_frame(n: int, mark: int) -> int:
	var age := time - cast_t
	if age < 0 or dash or drag or demise.size():
		return -1
	var f := mark + floori((age - cast_wait) * CAST_FPS) if age >= cast_wait else floori(age / cast_wait * mark)
	return f if f < n else -1


## While a cast plays the hero stays turned to what it hits.
func cast_on() -> bool:
	var age := time - cast_t
	return age >= 0 and age < cast_wait + .5 and not dash and not drag and not demise.size()


## The hero's cast pose in place of hero_cell(). False when no cast plays.
func cast_toy(id: String, x: float, y: float, size: float, flip := false, flat: Variant = null) -> bool:
	if time - cast_t > 2 or not CAST_REUSE.has(id):
		return false
	var sheet := cast_sheet(id)
	var mark: int = CAST_MARK.get(id, 0)
	if not sheet:
		var cells: Array = CAST_REUSE[id]
		var g := cast_frame(cells.size(), mark)
		if g < 0:
			return false
		toy(id, cells[g], x, y, size, flip, false, flat)
		return true
	var f := cast_frame(CAST_CELLS, mark)
	if f < 0:
		return false
	var w := size * TOY_SCALE
	var edge := float(sheet.get_height())
	pen.save()
	pen.translate(x, y + size * FOOT_LINE - w * TOY_FOOT)
	if flip:
		pen.scale(-1, 1)
	if flat == null:
		toon("toys/%s_cast" % id)
	else:
		pen.shader(flat_look.get_rid())
	pen.part(sheet, Rect2(f * edge, 0, edge, edge), -w / 2, -w / 2, w, w, Color.WHITE if flat == null else flat)
	pen.shader(RID())
	pen.restore()
	return true


## [lift, stretch across, stretch up, kick back] of the cast bounce now. The bear swells while it pulls, then
## every hero squashes on the hit and springs back.
func cast_bob(id: String) -> Array:
	var age := time - cast_t
	if age < 0 or age >= cast_wait + CAST_BOB_TIME or dash or drag or demise.size() or not CAST_BOB.has(id):
		return [0.0, 1.0, 1.0, 0.0]
	var o: Array = CAST_BOB[id]
	if age < cast_wait:
		var k := age / cast_wait
		return [0.0, 1 + .07 * k, 1 + .04 * k, 0.0]
	var u := (age - cast_wait) / CAST_BOB_TIME
	var s: float = o[1] * (1 - u) * (1 - u) * cos(u * PI * 2.5)
	var hop: float = o[0] * sin(minf(1, u * 1.6) * PI) * (1 - u)
	return [hop, 1 + s, 1 - s, o[2] * (1 - u) * (1 - u)]


## Two rounds of standing still, then the toy shows off.
func menu_cell(show_off := true) -> int:
	if not show_off:
		return int(ui_time * 8) % 12
	var t := fmod(ui_time, 4.6)
	return int(t * 8) % 12 if t < 3 else TRICK + mini(15, int((t - 3) * 10))


# The rail. Its inner face is the line a dash bounces off.

static func _ring(at: Vector2, along: Vector2, half: float, wide: float, round_by: float, inset: float, z: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var side := Vector2(-along.y, along.x)
	var r := maxf(.5, round_by - inset)
	for i in 4:
		var sx := -1.0 if i == 1 or i == 2 else 1.0
		var sy := -1.0 if i >= 2 else 1.0
		for j in 4:
			var v := Vector2.from_angle(PI / 2 * (i + j / 3.0)) * r
			var q := along * (sx * (half - inset - r) + v.x) + side * (sy * (wide - inset - r) + v.y)
			out.append(Vector2(at.x + q.x, at.y + q.y * DEPTH - z * RISE))
	return out


static func _hull(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	var hull := Geometry2D.convex_hull(a + b)
	hull.remove_at(hull.size() - 1)
	return hull


## Blocks and corner posts of the rail, far ones first, with one soft shadow under each side.
## A part: [middle on the ground, half length, row, facing]. Rows 0 and 1 are the two block tones, row 2 the corner post.
## A block faces along its side, a post halfway between its two sides.
func _rail_layout() -> Array:
	var shade := Pen.Stamp.new()
	var parts := []
	var n := 0
	for i in edges.size():
		var w := edges[i]
		# Work on the ground, where nothing is squashed.
		var a := Vector2(w.x, w.y / DEPTH)
		var b := Vector2(w.u, w.v / DEPTH)
		var d := b - a
		var along := d.normalized()
		var out := Vector2(along.y, -along.x)
		var count := maxi(1, roundi(d.length() / 43.5))
		# One soft shadow under the whole side, so the blocks do not stain each other.
		var foot := _ring(Vector2((w.x + w.u) / 2, (w.y + w.v) / 2) + Vector2(out.x, out.y * DEPTH) * RAIL_WIDE / 2, along, d.length() / 2, RAIL_WIDE / 2, 3, 0, 0)
		var cast := PackedVector2Array()
		for q in foot:
			cast.append(q + Vector2(7, 3.5))
		shade.add(_hull(foot, cast), Color(.2, .12, .34, .42))
		for j in count:
			parts.append([a + d * ((j + .5) / count) + out * RAIL_WIDE / 2, d.length() / count / 2, n % 2, along])
			n += 1
		var before := edges[i - 1]
		var last := Vector2(before.u - before.x, (before.v - before.y) / DEPTH).normalized()
		var corner := (out + Vector2(last.y, -last.x)).normalized()
		var face := along + last
		parts.append([a + corner * RAIL_WIDE * .62, 10.0, 2, face.normalized() if face.length() > .01 else along])
	parts.sort_custom(func(p1: Array, p2: Array) -> bool: return p1[0].y < p2[0].y)
	return [shade, parts]


## The themed rail of an arena, drawn from its sheet. Each part uses the nearest of the 16 sides it was shot from,
## and a block stretches along its own side when the side does not hold a whole number of them.
## Two passes: first the whole rail in ink and a little wider (_rail_ink), then the blocks without a line on top
## (rail_upto), so only the outer edge of the rail as a whole keeps a line and the seams between blocks stay clean.
func _rail_parts(sheet: Texture2D, parts: Array) -> void:
	var w: float = RAIL_CELL[0]
	var h: float = RAIL_CELL[1]
	var to := Rect2(-RAIL_CELL[2], -RAIL_CELL[3], w, h)
	# Only the blocks near a flexing spot are worked out again.
	var near := Rect2()
	if flexes.size():
		near = Rect2(flexes[0].x, flexes[0].y, 0, 0)
		for f in flexes:
			near = near.expand(Vector2(f.x, f.y))
		near = near.grow(FLEX_REACH)
	for o: Array in parts:
		# Where a part stands and which cell it shows are worked out once per layout and kept on the part.
		if o.size() < 5:
			var face: Vector2 = o[3]
			var turn := posmod(roundi(face.angle() / TAU * RAIL_TURNS), RAIL_TURNS)
			var row: int = o[2]
			var at := Transform2D(0, Vector2(o[0].x, o[0].y * DEPTH))
			if row < 2:
				var run := face.angle()
				at = at.scaled_local(Vector2(1, DEPTH)).rotated_local(run).scaled_local(Vector2(o[1] * 2 / RAIL_PIECE, 1)) \
					.rotated_local(-run).scaled_local(Vector2(1, 1 / DEPTH))
			o.append(at)
			o.append(Rect2(turn * w * 2, row * h * 2, w * 2, h * 2))
		var place: Transform2D = o[4]
		if flexes.size() and near.has_point(place.origin):
			place = place.translated(rail_push(place.origin))
		pen.part_at(sheet, o[5], place, to)


## How far a rail block at this spot is bowed out by the bounces now: a quick bulge out, one spring back past
## rest, then still. Strongest at the spot of the hit, nothing past FLEX_REACH.
func rail_push(at: Vector2) -> Vector2:
	var out := Vector2.ZERO
	for f in flexes:
		var dx: float = at.x - f.x
		var dy: float = at.y - f.y
		if absf(dx) >= FLEX_REACH or absf(dy) >= FLEX_REACH:
			continue
		var d := sqrt(dx * dx + dy * dy)
		if d >= FLEX_REACH or f.age >= FLEX_LIFE:
			continue
		var u := 1 - d / FLEX_REACH
		out -= Vector2(f.nx, f.ny) * flex_now(f) * u * u * (3 - 2 * u)
	return out


static func flex_now(f: Dictionary) -> float:
	var t: float = f.age
	# Starts part way into the bulge, so the rail gives on the contact frame itself.
	return f.power * exp(-t * 9.0) * sin(t * TAU * 5.5 + .6)


## The rail's shadow goes on the floor. Its blocks stand in depth order with the toys (rail_upto), so a toy behind
## the near side is covered by it and a toy in front of the far side covers it.
func draw_rail() -> void:
	rail_next = 0
	if morph.is_empty():
		if not rails.has(field):
			rails[field] = _rail_layout()
		var plan: Array = rails[field]
		pen.stamp(plan[0])
		rail_now = plan[1]
		rail_look = field
		_rail_ink()
		return
	# While the arena bends, the parts follow the moving sides and the old rail gives way to the new one halfway.
	var k := morph_ease()
	var bent := _rail_layout()
	pen.mesh_once(bent[0])
	rail_now = bent[1]
	rail_look = morph.from if k < .5 else field
	_rail_ink()


## The ink of the whole rail goes down with the floor in one piece, so the outer line never breaks where toys
## stand between blocks; the blocks themselves come later, in depth order.
func _rail_ink() -> void:
	var name: String = RAIL_SHEETS[rail_look]
	if not rail_sheets.has(name):
		rail_sheets[name] = load("res://art/props/rail_%s.webp" % name)
	toon("props/rail_%s#ink" % name)
	_rail_parts(rail_sheets[name], rail_now)
	pen.shader(RID())


## Draws the rail blocks that stand further up the screen than y and are not drawn yet.
func rail_upto(y: float) -> void:
	var from := rail_next
	while rail_next < rail_now.size() and rail_now[rail_next][0].y * DEPTH < y:
		rail_next += 1
	if rail_next > from:
		var name: String = RAIL_SHEETS[rail_look]
		toon("props/rail_" + name)
		_rail_parts(rail_sheets[name], rail_now.slice(from, rail_next))
		pen.shader(RID())

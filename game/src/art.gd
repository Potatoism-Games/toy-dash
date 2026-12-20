extends "res://src/toys.gd"
## Pictures: sprites, props, shields, icons and the arena itself.

const FRAMES := 6
const CELL := 256.0
const MAPS := ["forest", "desert", "sky", "sea", "autumn", "night"]
const STILL := ["home", "ready", "shop", "board", "pause", "lost"]
const ELEMENT := ["#93e6c6", "#ff9167", "#e7a9e6", "#9bcdf4", "#ffa978", "#a2e6b6", "#88ebdd", "#ffd571", "#d8afff", "#ffc15e", "#c0b2ff", "#8ad5ff", "#ff9a83", "#ffe884", "#ffe2af"]

## Cut from the same crystal as the shards: dark rim, lit upper left, shaded lower right.
const HEART := [
	["#4a1230", 0, -6.4, 4, -10.4, 8.4, -10.4, 12.4, -6.4, 12.4, -.8, 0, 12.4, -12.4, -.8, -12.4, -6.4, -8.4, -10.4, -4, -10.4],
	["#ff5f7f", 0, -3.8, 4.7, -8.5, 7.6, -8.5, 10.5, -5.6, 10.5, -1.5, 0, 9.8, -10.5, -1.5, -10.5, -5.6, -7.6, -8.5, -4.7, -8.5],
	["#ff9aae", -10.5, -5.6, -7.6, -8.5, -4.7, -8.5, 0, -3.8, 0, 1.4, -5.6, -1.6],
	["#ffe3e6", -10.5, -5.6, -7.6, -8.5, -4.7, -8.5, -5.6, -4.2],
	["#ffc1cb", -10.5, -5.6, -5.6, -4.2, -5.6, -1.6, -10.5, -1.5],
	["#ff8299", 4.7, -8.5, 7.6, -8.5, 10.5, -5.6, 5.6, -4.2],
	["#d93462", 10.5, -5.6, 10.5, -1.5, 0, 9.8, 0, 1.4, 5.6, -1.6, 5.6, -4.2],
	["#b3224f", 10.5, -1.5, 0, 9.8, 0, 5.4]]
const MAGNET := [
	["#12304f", -12, -11, -2.6, -11, -2.6, 1, -1.2, 2.6, 1.2, 2.6, 2.6, 1, 2.6, -11, 12, -11, 12, 3, 6.2, 11, -6.2, 11, -12, 3],
	["#3f9df0", -10.2, -9.2, -4.4, -9.2, -4.4, 1.6, -2, 4.4, 2, 4.4, 4.4, 1.6, 4.4, -9.2, 10.2, -9.2, 10.2, 2.4, 5.3, 9.2, -5.3, 9.2, -10.2, 2.4],
	["#8fd0ff", -10.2, -4.4, -7.3, -4.4, -7.3, 2, -3.6, 6.8, -5.3, 9.2, -10.2, 2.4],
	["#6ab9fb", -7.3, -4.4, -4.4, -4.4, -4.4, 1.6, -2, 4.4, -3.6, 6.8, -7.3, 2],
	["#1f6fc0", 10.2, -4.4, 7.3, -4.4, 7.3, 2, 3.6, 6.8, 5.3, 9.2, 10.2, 2.4],
	["#2a7fd2", -3.6, 6.8, 3.6, 6.8, 5.3, 9.2, -5.3, 9.2],
	["#fffdf0", -10.2, -9.2, -4.4, -9.2, -4.4, -4.4, -10.2, -4.4], ["#ffe6a8", -7.3, -9.2, -4.4, -9.2, -4.4, -4.4, -7.3, -4.4],
	["#fff3cf", 4.4, -9.2, 10.2, -9.2, 10.2, -4.4, 4.4, -4.4], ["#e8b768", 7.3, -9.2, 10.2, -9.2, 10.2, -4.4, 7.3, -4.4]]

## Each row is a hand-drawn 12 pixel inventory sprite. h takes the augment's colour.
const RELICS := {
	8: [".....www...", "....whhhw..", "..wwwhaha..", ".whhhwhhh..", ".whahwwhh..", ".whhhhw.h..", ".whhhhw....", ".hh.h.h...."],
	11: ["...www.....", "..whhhw....", "..whhhw....", "...aaa.....", "......ww...", "..yy.wyyw..", ".yyy.wyyw..", "......aa..."],
	12: [".....y.....", "...wwwww...", "..whhyhhw..", "..wh.y.hw..", ".yyyyyyyyy.", "..wh.y.hw..", "..whhyhhw..", "...wwwww...", ".....y....."],
	13: [".....y.....", "....yyy....", ".wwwwywwww.", "..whhhhhw..", "...whhhw...", "..whhyhhw..", "..wha.ahw..", ".wa.....aw."],
	14: [".....w.....", ".....ww....", "....whw....", "..w.whhw...", "..whhhhw.w.", ".whhyyhhhw.", ".whyyyyhhw.", ".ahyyyyhha.", "..ahyyhha..", "...aaaaa..."],
	0: ["...........", "..www...ww.", "..wha...hw.", "...ahh.hh..", "....ahhh...", ".....ah....", "....hha....", "...hha.....", "..hha......", ".hha.......", "..........."],
	1: ["....y......", "....yw...y.", "...yww..yy.", "..ywhhyhy..", "y.hwhhhhy..", "yhwhwwwyhh.", ".hhhwwwhhy.", ".ahhwyhhha.", "..ahhhhha..", "...aaaaa...", "..........."],
	2: [".....w.....", "....www....", ".....w.....", ".y.wwwww.y.", "yy.whhhw.yy", ".y.whhhw.y.", "...waaaw...", ".....w.....", "....www....", ".....w....."],
	3: ["........whh", "......whhh.", "....wwhhh..", "...whhhh.w.", "..whhhh.h..", ".wwwhha....", "wyywwah....", "yhyywa.....", "yhhya......", ".yya.......", "..........."],
	5: [".....www...", "....wwwwh..", "...wwhwhha.", "....whhhaa.", "....yhaaa..", "...yy.aa...", "..yy.......", ".yy....y...", "yy...yyyyy.", ".......y..."],
	7: ["...wyy.....", "....yhyy...", ".ww.yhhhy..", "..wyyhhha..", "...whhhha..", "...whhhhaa.", "..hhhaahhh.", "..aaahhhhh.", "..yyyyyyyy.", "..aaaaaaaa.", "..........."],
	9: [".......h...", "..w....wh..", "..ww...h...", "..whw..hhh.", "..whhw...h.", "..whhhw..h.", "..whhhwa...", "..whhwa....", "..whwa.....", "..wwa......", "..wa......."],
	10: ["....www....", "..wwhhhww..", "wwhhhyhhhww", "whhayyyahhw", "whahhyhhahw", "whahhyhhahw", ".whahyhahw.", ".awhahhhwa.", "..awhhhwa..", "...awhwa...", "....awa...."],
	"cup": ["..yyyyyyy..", "yywyyyyyayy", "y.wyyyyya.y", "y.wyyyyya.y", ".yywyyyaay.", "...yyyyy...", "....yay....", "....yay....", "...aaaaa...", "..aaaaaaa.."],
	"dash": [".....w.....", "....www....", "...wwhww...", "..wwhhhww..", ".wwhhhhhaa.", "....hhh....", "....hha....", "...........", "....hhh....", "....aaa....", "..........."],
	"skip": ["..w........", "..awwwhh...", "..awwhhhhh.", "..awhhhhhh.", "..ahhhhhhh.", "..ahhhh.aa.", "..a........", "..a........", "..a........", ".aaa.......", "..........."],
	"gold": ["...yyyyy...", "..ywwyyya..", ".ywyyyyyya.", ".ywyyayyya.", ".yyyyayyya.", ".yyyyayyya.", ".yyyyayyya.", ".yyyyyyyaa.", "..yyyyyaa..", "...aaaaa...", "..........."],
	"sound": ["...........", ".....w.....", "....ww..w..", "...www...w.", ".wwwww.w.w.", ".wwwww.w.w.", ".wwwww.w.w.", "...www...w.", "....ww..w..", ".....w.....", "..........."],
	"music": ["...........", "....wwwwww.", "....wwwwww.", "....w....w.", "....w....w.", "....w....w.", "....w....w.", "..www..www.", ".wwww.wwww.", ".wwww.wwww.", "..ww...ww.."],
	"score": [".....w.....", "....wwh....", "....whh....", "wwwwwhhhhha", ".wwhhhhhha.", "..whhhhha..", "..whhhhha..", ".wwhhahhha.", ".whaa.aaha.", ".a.......a.", "..........."]}

## Where the crab robot holds its claws, from its middle.
const CRAB_REACH := 26.0
const CRAB_LIFT := 12.0
const SHIELDS := {
	6: {"r": 30.0, "tall": 27.0, "lift": 3.0, "thick": 4.0, "rim": [226, 238, 246], "face": [74, 128, 186], "mark": [255, 209, 104], "edge": "#1d2c47"},
	4: {"r": 47.0, "tall": 41.0, "lift": 7.0, "thick": 6.0, "rim": [250, 199, 96], "face": [176, 48, 66], "mark": [255, 232, 164], "edge": "#3b1626"}}

var sprites := {}
## Backdrops by arena index, read when first shown. Only the two a change of arena shows stay in memory.
var arenas := {}
## Map props from ToyStudio, shot by 시안/맵3D/map_props.py and packed by tools/pack_props.cjs.
## [cell width, cell height, floor x, floor y, cells across] in game pixels. What a dash bounces off or enters is shot
## deeper by 1 / sin 35 degrees, so its foot on screen is exactly the round or square hit area; only height rises above it.
const PROPS := {"pond": [168, 176, 84, 94, 4], "door_a": [53, 78, 26.5, 51.5, 8], "door_b": [53, 78, 26.5, 51.5, 8],
	"heart": [29, 33, 14.5, 31.5, 8], "magnet": [27, 36, 13.5, 33.5, 8], "spawn": [44, 50, 22, 37.5, 8],
	"wall": [28, 58, 14, 43.5, 8], "pillar": [63, 96, 31.5, 63, 1]}
## Loops are shot at 16 frames a second and keep every other frame, so they play at 8.
var prop_sheets := {}
## Both doors open their lids when a dash goes through.
var door_seen := 0
var door_time := -9.0
var outline_look: ShaderMaterial
var stamps := {}


static func picture_at(path: String) -> Texture2D:
	for ext in [".webp", ".png"]:
		if ResourceLoader.exists(path + ext):
			return load(path + ext)
	push_error("missing art: " + path)
	return null


## Pixel art keeps hard edges without a separate canvas item.
static func crisp(texture: Texture2D) -> CanvasTexture:
	var out := CanvasTexture.new()
	out.diffuse_texture = texture
	out.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return out


func load_art() -> void:
	read_toon()
	for id in FOE_ART:
		if id and not MOBS.has(id):
			sprites[id] = picture_at("res://art/units/" + id)
	outline_look = ShaderMaterial.new()
	outline_look.shader = load("res://shaders/outline.gdshader")
	add_look = CanvasItemMaterial.new()
	add_look.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flat_look = ShaderMaterial.new()
	flat_look.shader = load("res://shaders/flat.gdshader")
	var isle: FontFile = load("res://fonts/GongGothicBold.woff")
	isle.fallbacks = [load("res://fonts/flash.woff")]
	# Words picks the language's own face to go with it (src/words.gd).
	Words.dress(pen, isle)


static func fade(color: String, a: float) -> Color:
	return Color(Color.html(color), a)


func frame_of() -> int:
	return int((ui_time if mode in STILL else time) * 8) % FRAMES


## Enemies still use the stand-in cells. Toys on a menu play their own show.
func unit(id: String, x: float, y: float, size: float, flip := false) -> void:
	if TOYS.has(id):
		toy(id, menu_cell(mode != "lost"), x, y, size, flip, true)
		return
	if MOBS.has(id):
		mob(MOBS[id], IDLE + int(ui_time * 8) % 12, x, y + size * .32, size / 3.93, flip)
		return
	pen.save()
	pen.translate(x, y)
	if flip:
		pen.scale(-1, 1)
	pen.part(sprites[id], Rect2(frame_of() * CELL, 0, CELL, CELL), -size / 2, -size / 2, size, size)
	pen.restore()


## The sheet a foe is drawn from, for its height.
func foe_sheet(e: Foe) -> String:
	return form_sheet(e.form) if e.form else MOBS.get(foe_sprite(e), "")


func foe_sprite(e: Foe) -> String:
	return "boss_guard" if e.guard else "king_card" if e.mini and e.type == 9 else "lancer_big" if e.mini and e.type == 5 else FOE_ART[e.type]


## How far an enemy is into its wind-up. 0 is idle, 1 is the moment of release.
func windup(e: Foe) -> float:
	if e.leap:
		return 0
	if e.swing:
		return clampf(1 - e.t / .65, 0, 1)
	if e.type == 2 or e.guard:
		return clampf(1 - e.t / .58, 0, 1)
	return clampf(1 - e.t / .9, 0, 1) if e.aim else 0.0


## White when it has just been hit. A stand-in also carries a red outline.
func draw_foe(e: Foe, flip: bool) -> void:
	var id := foe_sprite(e)
	if MOBS.has(id):
		var sheet: String = MOBS[id]
		var cell := mob_cell(e, windup(e))
		# A new boss kind stands in an old enemy's sheet in its own colour until its own sheet comes.
		if e.form:
			form_mob(e.form, cell, e.x, e.y + e.r * .8, e.r, flip, e.blink > .05)
			return
		# A knocked top wobbles on its own short loop until it falls.
		if e.dizzy:
			sheet = "top_dizzy" if e.fallen < 0 else "top"
			cell = posmod(int(time * 8) + e.side * 3, 12) if e.fallen < 0 else cell
		if e.gold and e.blink <= .05:
			mob(sheet, cell, e.x, e.y + e.r * .8, e.r, flip, .62 + .1 * sin(time * 9), Color(1, .76, .12))
		else:
			mob(sheet, cell, e.x, e.y + e.r * .8, e.r, flip, .78 if e.blink > .05 else 0.0)
		return
	var size := e.r * 3.93
	var rim := 3.0 if e.mini or e.type == 4 else 2.0
	var m := rim / size
	var a := size / 2 + rim
	var left := -m
	var right := 1 + m
	if flip:
		left = 1 + m
		right = -m
	pen.shader(outline_look.get_rid())
	pen.textured(
		PackedVector2Array([Vector2(e.x - a, e.y - 4 - a), Vector2(e.x + a, e.y - 4 - a), Vector2(e.x + a, e.y - 4 + a), Vector2(e.x - a, e.y - 4 + a)]),
		PackedVector2Array([Vector2(left, -m), Vector2(right, -m), Vector2(right, 1 + m), Vector2(left, 1 + m)]),
		sprites[id], Color(.78 if e.blink > .05 else 0.0, m, frame_of() / 8.0, pen.alpha))
	pen.shader(RID())


func hero_art(x: float, y: float, size: float, flip := false) -> void:
	var cell := hero_cell()
	if not cast_toy(CAST[hero][1], x, y, size, flip):
		toy(CAST[hero][1], cell, x, y, size, flip)


## The hero's shape in one flat colour.
func shade_hero(color: String, a: float, size: float) -> void:
	var cell := hero_cell()
	if not cast_toy(CAST[hero][1], 0, 0, size, false, fade(color, a)):
		toy(CAST[hero][1], cell, 0, 0, size, false, false, fade(color, a))


func diamond(x: float, y: float, r: float, color: Variant) -> void:
	var d := r * sqrt(2)
	pen.convex(PackedVector2Array([Vector2(x, y - d), Vector2(x + d, y), Vector2(x, y + d), Vector2(x - d, y)]), color)


func star(x: float, y: float, r: float, a: float, color: Variant, edge: Variant = null) -> void:
	if r <= 0:
		return
	if edge != null:
		var points := PackedVector2Array()
		for j in 10:
			points.append(Vector2(x, y) + Vector2.from_angle(a + j * PI / 5 - PI / 2) * r * (.48 if j % 2 else 1.0))
		pen.stroke(points, edge, r * .26, true)
	pen.kept_shape("star", STAR, Transform2D(a, Vector2(r, r), 0, Vector2(x, y)), color)


## A star of radius 1 pointing up, and a four-pointed glint.
static var STAR := _star_points()
const GLINT := [Vector2(0, -1), Vector2(.21, -.21), Vector2(.77, 0), Vector2(.21, .21), Vector2(0, 1), Vector2(-.21, .21), Vector2(-.77, 0), Vector2(-.21, -.21)]


static func _star_points() -> PackedVector2Array:
	var out := PackedVector2Array()
	for j in 10:
		out.append(Vector2.from_angle(j * PI / 5 - PI / 2) * (.48 if j % 2 else 1.0))
	return out


func glint(x: float, y: float, r: float, color: Variant) -> void:
	if r <= 0:
		return
	pen.kept_shape("glint", GLINT, Transform2D(0, Vector2(r, r), 0, Vector2(x, y)), color)


## A block with a lit top and a darker face below it.
func tile(x: float, y: float, w: float, h: float, z: float, top: String, face: String, edge := "#ffffff24") -> void:
	pen.rect(x, y + z, w, h, face)
	pen.rect(x, y, w, h, top)
	pen.rect(x, y, w, 1.5, edge)
	pen.rect(x, y, 1.5, h, edge)
	pen.rect(x + w - 2, y, 2, h + z, "#00000018")


func block(x: float, y: float, w: float, top: String, face: String) -> void:
	w = maxf(1, w)
	pen.rect(x - w / 2, y - w / 2 + w * .35, w, w, face)
	pen.rect(x - w / 2, y - w / 2, w, w, top)


## A soft shadow on the ground under a thing, w wide at its widest. h is how high the thing floats: higher is smaller and fainter.
func ground_shadow(x: float, y: float, w: float, h := 0.0) -> void:
	var k := clampf(1.0 - h / 110.0, .45, 1.0)
	pen.mesh_raw(_shadow_mesh(), Transform2D(Vector2(w * k, 0), Vector2(0, w * k), Vector2(x, y)), Color(1, 1, 1, k * pen.alpha))


## Many ground_shadow() at once, each [x, y, w, h], in one draw call.
func ground_shadows(list: Array) -> void:
	var at: Array[Transform2D] = []
	var tint: Array[Color] = []
	for o: Array in list:
		var k := clampf(1.0 - o[3] / 110.0, .45, 1.0)
		at.append(Transform2D(Vector2(o[2] * k, 0), Vector2(0, o[2] * k), Vector2(o[0], o[1])))
		tint.append(Color(1, 1, 1, k * pen.alpha))
	pen.mesh_raw_many(_shadow_mesh(), at, tint)


func _shadow_mesh() -> RID:
	# Both ovals in one kept mesh: the wide faint one, then the small darker one over it.
	var mesh := pen.kept_mesh("shadow")
	if not mesh.is_valid():
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var index := PackedInt32Array()
		for part in [[1.0, .36, .16], [.68, .25, .2]]:
			var base := points.size()
			for i in 48:
				var q := Vector2.from_angle(TAU * i / 48.0)
				points.append(Vector2(q.x * part[0], q.y * part[1]))
				colors.append(Color(.12, .08, .2, part[2]))
			for i in 46:
				index.append_array([base, base + i + 1, base + i + 2])
		mesh = pen.keep_mesh("shadow", index, points, colors)
	return mesh


func footing(x: float, y: float, r: float, big := false) -> void:
	pen.oval(x + 3, y + r * .81, r * .95, r * .3, "#10282385")
	if big:
		pen.rect(x - 17, y + 14, 34, 5, "#f4c75555")


func pedestal(id: String, x: float, y: float, on: bool) -> void:
	pen.oval(x, y + 21, 23, 6, "#0d231f80")
	var s := 70.0
	face_picture(id, x - s / 2, y + 22 - s * .87 + (2 * sin(ui_time * 5) if on else 0.0), s, s)


func chest(x: float, y: float) -> void:
	pen.save()
	pen.translate(x, y)
	tile(-14, -9, 28, 14, 6, "#b56132", "#743522")
	tile(-14, -12, 28, 6, 4, "#eea04d", "#a84428")
	for d in [-11, 6]:
		tile(d, -12, 5, 19, 3, "#ffda72", "#dd852f")
	tile(-3, -4, 6, 6, 2, "#fff4aa", "#c07b29")
	pen.rect(-1, -3, 2, 4, "#663c26")
	pen.restore()


func _cut(facets: Array, turn := 0.0) -> Pen.Stamp:
	var out := Pen.Stamp.new()
	for facet in facets:
		out.add(Transform2D(turn, Vector2.ZERO) * pen.points_of(facet.slice(1)), Color.html(facet[0]))
	return out


func stamp_of(key: String) -> Pen.Stamp:
	if stamps.has(key):
		return stamps[key]
	var out: Pen.Stamp
	if key == "heart":
		out = _cut(HEART)
	elif key == "magnet":
		out = _cut(MAGNET, -.3)
	elif key.begins_with("half"):
		# One side of the heart, broken along a zigzag.
		var d := 1.0 if key == "half1" else -1.0
		var side := PackedVector2Array([Vector2(0, -14), Vector2(2.7, -6.3), Vector2(-2.7, -1.4), Vector2(2.7, 4.2), Vector2(0, 14), Vector2(d * 17, 14), Vector2(d * 17, -14)])
		out = Pen.Stamp.new()
		for facet in HEART:
			for piece in Geometry2D.intersect_polygons(pen.points_of(facet.slice(1)), side):
				out.add(piece, Color.html(facet[0]))
	else:
		var style := int(key)
		out = _cut([["#153f32", 0, -9, 7, -1, 0, 10, -7, -1], [["#a9ed43", "#70ec79", "#a5f96e"][style], 0, -7, 5, -1, 0, 8, -5, -1],
			["#eaff94", 0, -7, 5, -1, -5, -1], ["#fffff0", 0, -7, 0, -1, -5, -1], ["#2ba95f", 0, 8, 0, -1, 5, -1]], (style - 1) * .18)
	stamps[key] = out
	return out


func put(key: String, x: float, y: float, r: float) -> void:
	pen.stamp(stamp_of(key), Transform2D(Vector2(r / 14, 0), Vector2(0, r / 14), Vector2(x, y)))


func shard(g: Gem, x: float, y: float, scale := 1.0) -> void:
	vfx("gem", x, y + 5, time + g.x * .01, 0, (1.15 if g.v > .25 else .95) * scale)


## Many shards at once, each [gem, x, y, scale] as shard() takes them: every glow, then every gem, two layers (pen) in
## all instead of two or three for each. A fight with fire leaves dozens on the floor.
func shards(list: Array) -> void:
	if list.is_empty():
		return
	pen.shader(add_look.get_rid())
	for glow: bool in [true, false]:
		if not glow:
			pen.shader(vfx_look("gem"))
		for o: Array in list:
			var g: Gem = o[0]
			vfx_layer("gem", o[1], o[2] + 5, time + g.x * .01, 0, (1.15 if g.v > .25 else .95) * o[3], glow)
	pen.shader(RID())


## "flat" is the drawn look. "toy" builds the UI from rendered toy plastic parts in art/ui/kit.
var ui_skin := "flat"
var kit_parts := {}


func kit_part(id: String) -> Array:
	if not kit_parts.has(id):
		var tex: Texture2D = load("res://art/ui/kit/%s.webp" % id)
		kit_parts[id] = [tex, Rect2(tex.get_image().get_used_rect())]
	return kit_parts[id]


## A rendered bar or button stretched sideways: the round ends keep their shape.
func kit_bar(id: String, x: float, y: float, w: float, h: float, tint := Color.WHITE) -> void:
	var o := kit_part(id)
	var r: Rect2 = o[1]
	var cap_src := r.size.y * .56
	var cap := minf(cap_src * h / r.size.y, w / 2)
	var src_cap := cap * r.size.y / h
	pen.part(o[0], Rect2(r.position.x, r.position.y, src_cap, r.size.y), x, y, cap, h, tint)
	pen.part(o[0], Rect2(r.position.x + src_cap, r.position.y, r.size.x - 2 * src_cap, r.size.y), x + cap, y, w - 2 * cap, h, tint)
	pen.part(o[0], Rect2(r.end.x - src_cap, r.position.y, src_cap, r.size.y), x + w - cap, y, cap, h, tint)


## A rendered panel stretched both ways: the corners keep their shape.
func kit_panel(id: String, x: float, y: float, w: float, h: float, corner: float, tint := Color.WHITE) -> void:
	var o := kit_part(id)
	var r: Rect2 = o[1]
	var c := minf(corner, minf(w, h) / 2)
	var s := r.size.x * .3
	var xs := [r.position.x, r.position.x + s, r.end.x - s, r.end.x]
	var ys := [r.position.y, r.position.y + s, r.end.y - s, r.end.y]
	var xd := [x, x + c, x + w - c, x + w]
	var yd := [y, y + c, y + h - c, y + h]
	for i in 3:
		for j in 3:
			pen.part(o[0], Rect2(xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j]), xd[i], yd[j], xd[i + 1] - xd[i], yd[j + 1] - yd[j], tint)


## A panel box: the drawn rounded box, or in the toy look a rendered tray.
func panel_box(x: float, y: float, w: float, h: float, r: float, fill: Variant = null, edge: Variant = null, thick := 1.0) -> void:
	if ui_skin != "toy":
		pen.box(x, y, w, h, r, fill, edge, thick)
		return
	var tone := Color.WHITE
	if edge is String and fill is String and (fill as String).length() == 9 and (fill as String).ends_with("3d"):
		tone = Color.html(edge).lerp(Color.WHITE, .78)
	kit_panel("card", x, y, w, h + 6, maxf(r * 1.3, 14), tone)


## Where each icon sits in the rendered toy icon sheet, 8 across and 8 down.
## 0-31 are modelled in 시안/맵3D/icons.py, 32 on are GPT's models rendered by gpt_icons.py with the same toon passes.
## Augments 15-21 use GPT's own upgrade icons (aug_*).
const ICON_CELLS := {0: 0, 1: 1, 2: 2, 3: 3, 5: 4, 7: 5, 8: 6, 9: 7, 10: 8, 11: 9, 12: 10, 13: 11, 14: 12,
	15: 32, 16: 33, 17: 34, 18: 35, 19: 36, 20: 37, 21: 38,
	"dash": 13, "skip": 14, "gold": 61, "sound": 16, "music": 17, "cup": 18, "chest": 19, "heart": 20, "score": 21,
	# Button icons (see icon_button in screens.gd). "bag" is GPT's shop bag.
	"back": 22, "close": 23, "gear": 24, "home": 25, "play": 26, "retry": 27, "rank": 28, "profile": 29,
	"calendar": 30, "pause": 31, "bag": 39,
	# Shop, currency and capsule icons, named as cap_icon names them.
	"aug_chain": 32, "aug_firework": 33, "aug_split": 34, "aug_greed": 35, "aug_shieldbreak": 36, "aug_combo": 37,
	"aug_harvest": 38, "shop": 39, "mission": 40, "capsule_btn": 41, "odds": 42, "pity": 43,
	"attend": 44, "gift": 45, "lock": 46, "soon": 47, "ticket": 48, "coin_pack_s": 49,
	"coin_pack_m": 50, "coin_pack_l": 51, "dia_pack_s": 52, "dia_pack_m": 53, "dia_pack_l": 54, "shard_2": 55,
	"shard_3": 56, "shard_4": 57, "rank_2": 58, "rank_3": 59, "rank_4": 60, "coin": 61,
	"diamond": 62}
var icon_sheet: Texture2D


func icon(k: Variant, x: float, y: float, color: String) -> void:
	if ICON_CELLS.has(k):
		if icon_sheet == null:
			icon_sheet = load("res://art/ui/icons.webp")
		var edge := icon_sheet.get_width() / 8.0
		var cell: int = ICON_CELLS[k]
		toon("ui/icons")
		@warning_ignore("integer_division")
		pen.part(icon_sheet, Rect2(cell % 8 * edge, cell / 8 * edge, edge, edge), x - 25, y - 25, 50, 50)
		pen.shader(RID())
		return
	pixel_icon(k, x, y, color)


## The old pixel drawing, kept for any icon the toy sheet lacks.
func pixel_icon(k: Variant, x: float, y: float, color: String) -> void:
	var key := "icon%s%s" % [k, color]
	if not stamps.has(key):
		var out := Pen.Stamp.new()
		var tones := {"h": Color.html(color), "a": Color.html("#73503a"), "w": Color.html("#fffbe3"), "y": Color.html("#ffc04a")}
		for shadow in [true, false]:
			for i in RELICS[k].size():
				var row: String = RELICS[k][i]
				for j in row.length():
					if row[j] == ".":
						continue
					if shadow:
						out.add_rect(j * 4 - 1, i * 4 - 1, 6, 6, Color.html("#15130f"))
					else:
						out.add_rect(j * 4, i * 4, 4, 4, tones[row[j]])
		stamps[key] = out
	pen.stamp(stamps[key], Transform2D(0, Vector2(roundf(x) - 22, roundf(y) - 22)))


static func lit(rgb: Array, k: float) -> Color:
	return Color(clampf(rgb[0] * k / 255, 0, 1), clampf(rgb[1] * k / 255, 0, 1), clampf(rgb[2] * k / 255, 0, 1))


## A curved shield standing upright on the ground circle around its owner.
## The wall is cut into plates. Plates facing away show their wooden back and are drawn behind the owner.
func shield_art(e: Foe, front: bool) -> void:
	if e.guard or e.type == 6:
		if (sin(e.angle) >= 0) == front:
			var side := posmod(roundi(e.angle / TAU * SHIELD_TURNS), SHIELD_TURNS)
			var reach := 47.0 if e.guard else CRAB_REACH * e.r / 19.0
			mob("king_giant_shield" if e.guard else crab_shield_sheet(e.form), side, e.x + reach * cos(e.angle), e.y + reach * sin(e.angle) * (1.0 if front else .72) + (16.0 if e.guard else CRAB_LIFT * e.r / 19.0), e.r)
		return
	var kit: Dictionary = SHIELDS[e.type]
	var r: float = kit.r
	var n := 8
	# Height runs 0 to 1. The top edge crowns and the bottom closes to a point.
	var top := func(u: float) -> float: return 1 - .13 * u * u
	var foot := func(u: float) -> float: return .34 * pow(absf(u), 1.7)
	var at := func(u: float, v: float, d := 0.0) -> Vector2:
		var t := e.angle + u * SHIELD_SPAN
		var s := sin(t)
		# The far side sits a little closer, so it never floats off the owner's head.
		return Vector2(e.x + (r - d) * cos(t), e.y + (r - d) * s * (.72 if s < 0 else 1.0) - kit.lift - v * kit.tall)
	# A hair of overlap hides the seams between plates.
	var quad := func(u: float, w: float, low0: float, low1: float, high0: float, high1: float, color: Color, d := 0.0) -> void:
		pen.shape(PackedVector2Array([at.call(u, low0, d), at.call(w + .02, low1, d), at.call(w + .02, high1, d), at.call(u, high0, d)]), color)
	var plates := []
	for i in n:
		var u := -1 + 2.0 * i / n
		var w := u + 2.0 / n
		var t := e.angle + (u + w) / 2 * SHIELD_SPAN
		if (sin(t) >= 0) == front:
			plates.append([u, w, t])
	if plates.is_empty():
		return
	plates.sort_custom(func(a: Array, b: Array) -> bool: return sin(a[2]) < sin(b[2]))
	for o in plates:
		for d in [0.0, kit.thick]:
			pen.stroke(PackedVector2Array([at.call(o[0], foot.call(o[0]), d), at.call(o[1], foot.call(o[1]), d), at.call(o[1], top.call(o[1]), d), at.call(o[0], top.call(o[0]), d)]), kit.edge, 3.5, true)
	for o in plates:
		var u: float = o[0]
		var w: float = o[1]
		var f0: float = foot.call(u)
		var f1: float = foot.call(w)
		var t0: float = top.call(u)
		var t1: float = top.call(w)
		# Key light from the upper left.
		var light := .86 - .26 * cos(o[2]) + .1 * sin(o[2])
		if front:
			quad.call(u, w, f0, f1, t0, t1, lit(kit.rim, light))
			if absf(u + w) / 2 <= 1 - 1.5 / n:
				quad.call(u, w, f0 + .13, f1 + .13, t0 - .11, t1 - .11, lit(kit.face, light))
				quad.call(u, w, .52, .52, t0 - .11, t1 - .11, lit(kit.face, light * 1.2))
		else:
			quad.call(u, w, f0, f1, t0, t1, lit([134, 88, 58], light), kit.thick)
			quad.call(u, w, .52, .52, .66, .66, lit([84, 52, 42], light), kit.thick)
		pen.shape(PackedVector2Array([at.call(u, t0), at.call(w + .02, t1), at.call(w + .02, t1, kit.thick), at.call(u, t0, kit.thick)]), lit(kit.rim, 1.12))
	# The emblem wraps round the middle plates, so it narrows as the shield turns.
	if front and sin(e.angle) > .12:
		pen.shape(PackedVector2Array([at.call(0, .86, -1), at.call(.3, .55, -1), at.call(0, .2, -1), at.call(-.3, .55, -1)]), kit.edge)
		var inner := [at.call(0, .78, -1), at.call(.21, .55, -1), at.call(0, .29, -1), at.call(-.21, .55, -1)]
		for i in 4:
			pen.shape(PackedVector2Array([inner[i], inner[(i + 1) % 4], at.call(0, .55, -1)]), lit(kit.mark, [.92, .72, .84, 1.1][i]))


## The open side, where a hit counts.
func weak_spot(x: float, y: float) -> void:
	vfx("weak", x, y, ui_time, 0, 1.2)


# Toy effects from art/vfx/toy (tools/pack_vfx.cjs). Each has a body and a glow the ground gets first.

const VFX := preload("res://art/vfx/toy/list.gd").LIST
const VFX_FPS := 24.0
var vfx_sheets := {}
var add_look: CanvasItemMaterial
## Pre-lit effects that are really objects (the XP shard) get a line like the toys. One material per effect.
const EDGED := ["gem"]
## What enemies throw gets a thicker red line instead, so it reads as an attack at a glance.
const DANGER := ["shot_ball", "shot_card", "shot_block", "extra_tin_lid"]
var edge_looks := {}


func vfx_sheet(id: String) -> Array:
	if not vfx_sheets.has(id):
		# On the web the effects arrive after the title (main.gd _fetch_more_art). Until then there is nothing to draw.
		if not ResourceLoader.exists("res://art/vfx/toy/%s.webp" % id):
			return []
		vfx_sheets[id] = [load("res://art/vfx/toy/%s.webp" % id), load("res://art/vfx/toy/%s_light.webp" % id)]
	return vfx_sheets[id]


## Draws effect id t seconds after it began. a turns the ones that fly along +x, k scales it.
## False once a one-off effect is over.
## What vfx() reads from VFX on every call, kept as a list: frames, loop, game, ox, oy, aim, edged, its shader.
var vfx_specs := {}
const VFX_NONE := []


func _vfx_spec(id: String) -> Array:
	var o: Array = vfx_specs.get(id, VFX_NONE)
	if o.is_empty():
		var v: Dictionary = VFX[id]
		o = [v.frames, v.loop, v.game, v.ox, v.oy, v.aim, EDGED.has(id) or DANGER.has(id), null]
		vfx_specs[id] = o
	return o


func vfx(id: String, x: float, y: float, t: float, a := 0.0, k := 1.0) -> bool:
	var o := _vfx_spec(id)
	var n: int = o[0]
	var f := floori(t * VFX_FPS)
	if o[1]:
		f = posmod(f, n)
	elif t < 0 or f >= n:
		return false
	var pair := vfx_sheet(id)
	if pair.is_empty():
		return false
	var body: Texture2D = pair[0]
	var cell: float = body.get_height()
	var game: float = o[2]
	var w: float = game * k
	var from := Rect2(f * cell, 0, cell, cell)
	var at := Transform2D(a if o[5] else 0.0, Vector2(x, y))
	var to := Rect2(-w * o[3], -w * o[4], w, w)
	if o[7] == null:
		o[7] = _edge_look(id, game, cell) if o[6] else RID()
	pen.shader(add_look.get_rid())
	# The glow is soft, so its sheet is stored at half the body's size.
	var g: float = pair[1].get_height() / cell
	pen.part_at(pair[1], Rect2(from.position * g, from.size * g), at, to)
	pen.shader(o[7])
	pen.part_at(body, from, at, to)
	pen.shader(RID())
	return true


## The shader vfx() draws id's body with: the toy line for EDGED and DANGER, else none (also until its sheet is in).
func vfx_look(id: String) -> RID:
	var o := _vfx_spec(id)
	if o[7] == null:
		var pair := vfx_sheet(id)
		if pair.is_empty():
			return RID()
		o[7] = _edge_look(id, o[2], (pair[0] as Texture2D).get_height()) if o[6] else RID()
	return o[7]


## One layer of vfx(), for drawing many of one effect in two passes: every glow under pen.shader(add_look), then
## every body under pen.shader(vfx_look(id)), two layers in all instead of two or three for each.
func vfx_layer(id: String, x: float, y: float, t: float, a: float, k: float, glow: bool) -> void:
	var o := _vfx_spec(id)
	var n: int = o[0]
	var f := floori(t * VFX_FPS)
	if o[1]:
		f = posmod(f, n)
	elif t < 0 or f >= n:
		return
	var pair := vfx_sheet(id)
	if pair.is_empty():
		return
	var body: Texture2D = pair[0]
	var cell: float = body.get_height()
	var w: float = o[2] * k
	var from := Rect2(f * cell, 0, cell, cell)
	var at := Transform2D(a if o[5] else 0.0, Vector2(x, y))
	var to := Rect2(-w * o[3], -w * o[4], w, w)
	if glow:
		var g: float = pair[1].get_height() / cell
		pen.part_at(pair[1], Rect2(from.position * g, from.size * g), at, to)
	else:
		pen.part_at(body, from, at, to)


func _edge_look(id: String, game: float, cell: float) -> RID:
	if not edge_looks.has(id):
		var look := ShaderMaterial.new()
		look.shader = load("res://shaders/edge.gdshader")
		var danger := DANGER.has(id)
		look.set_shader_parameter("line", hero_line() * cell / game * (1.7 if danger else 1.0))
		look.set_shader_parameter("dark", looks.toy.dark)
		look.set_shader_parameter("own", 0.0 if danger else 1.0)
		edge_looks[id] = look
	return (edge_looks[id] as ShaderMaterial).get_rid()


# Boss and elite extras from art/vfx/extra (tools/pack_extras.cjs): lit sheets with two texels to a game pixel, drawn
# as they are. Objects get the toy line; floor marks and clouds do not.

const EXTRA := preload("res://art/vfx/extra/list.gd").LIST
const EXTRA_EDGED := ["tin_lid", "card_stand", "ember"]
var extra_sheets := {}


func extra_sheet(id: String) -> Texture2D:
	if not extra_sheets.has(id):
		if not ResourceLoader.exists("res://art/vfx/extra/%s.webp" % id):
			return null
		extra_sheets[id] = load("res://art/vfx/extra/%s.webp" % id)
	return extra_sheets[id]


## Cell f (from 0) of extra id with its origin at x, y. a turns it, k scales it.
func extra(id: String, f: int, x: float, y: float, a := 0.0, k := 1.0) -> void:
	var sheet := extra_sheet(id)
	if not sheet:
		return
	var o: Dictionary = EXTRA[id]
	var w: float = o.w
	var pad: float = o.pad
	pen.save()
	pen.translate(x, y)
	pen.rotate(a)
	pen.scale(k / 2, k / 2)
	pen.shader(_edge_look("extra_" + id, w / 2, w) if EXTRA_EDGED.has(id) or DANGER.has("extra_" + id) else RID())
	pen.part(sheet, Rect2(clampi(f, 0, o.frames - 1) * (w + 2 * pad) + pad, pad, w, o.h), -o.ox, -o.oy, w, o.h)
	pen.shader(RID())
	pen.restore()


## The cell t seconds into the stretch of cells first to last (from 0) at the sheet's speed: round and round, or
## held on the last one.
func extra_cell(id: String, t: float, first: int, last: int, loop: bool) -> int:
	var f := floori(t * EXTRA[id].fps)
	return first + (posmod(f, last - first + 1) if loop else clampi(f, 0, last - first))


## Track the big train lays from x, y to bx, by, in cell f of its sheets, w either side of the line (the hurt reach,
## core.gd TRACK_W). Seen from above, the sheet's top runs along the track. The sheet is 28 game pixels wide at its
## own size, so it is scaled up to 2 w, sleepers and all. A closed end piece sits past each end, so the pieces reach
## about w past both ends like the hurt does; full pieces fill the middle and the last one is cut to fit.
func track_art(x: float, y: float, bx: float, by: float, f: int, w := 14.0) -> void:
	var u := w / 14.0
	var d := hypot(bx - x, by - y) * 2 / u
	var tex := extra_sheet("track")
	var ends := extra_sheet("track_end")
	var o: Dictionary = EXTRA.track
	var pad: float = o.pad
	var left: float = f * (o.w + 2 * pad) + pad
	pen.save()
	pen.translate(x, y)
	pen.rotate(atan2(bx - x, y - by))
	# From here on one unit is one sheet texel and up is along the track.
	pen.scale(.5 * u, .5 * u)
	var s := 2.0
	while s < d - 2:
		var piece := minf(o.h, d - 2 - s)
		pen.part(tex, Rect2(left, pad + o.h - piece, o.w, piece), -o.w / 2, -s - piece, o.w, piece)
		s += piece
	var e: Dictionary = EXTRA.track_end
	pen.part(ends, Rect2(left, pad, e.w, e.h), -e.w / 2, -d + 2 - e.h, e.w, e.h)
	pen.scale(1, -1)
	pen.part(ends, Rect2(left, pad, e.w, e.h), -e.w / 2, 2 - e.h, e.w, e.h)
	pen.restore()


func arena_picture(index: int) -> Texture2D:
	if not arenas.has(index):
		if arenas.size() >= 2:
			var old: int = arenas.keys()[0]
			arenas.erase(old)
			drop_toon("arenas/" + MAPS[old])
		arenas[index] = picture_at("res://art/arenas/" + MAPS[index])
	return arenas[index]


## Lets go, in the rest before wave n and once nothing on the field shows them, of the sheets the fight is done with:
## bosses wave n does not bring, the backdrop and rail of the arena just left, and the menu toy (the pause screen
## reads it again). A phone holds about one wave's pictures at a time this way.
## The wave whose rest has let go already (main.gd warm_step). A new run starts it again (combat.gd start).
var released_for := -1


## Says whether it ran: main.gd warm_step calls it once a rest, not every frame, so a sheet read in the rest stays.
func release_for(n: int) -> bool:
	if foes.size() or corpses.size():
		return false
	var keep := big_sheets(n)
	for id: String in BIG_FOES:
		if mob_sheets.has(id) and not keep.has(id):
			mob_sheets.erase(id)
			drop_toon("foes/" + id)
	# An ordinary enemy no wave from n on can bring (the twins after their wave, a mini boss before its type is a
	# newcomer). The plain three always stay.
	for type: int in wave_types(n):
		keep += _type_sheets(type)
	for id: String in mob_sheets.keys():
		if not keep.has(id) and not id in BIG_FOES:
			mob_sheets.erase(id)
			drop_toon("foes/" + id)
	drop_menu()
	if morph.is_empty():
		for old: int in arenas.keys():
			if old != field:
				arenas.erase(old)
				drop_toon("arenas/" + MAPS[old])
		for name: String in rail_sheets.keys():
			if name != RAIL_SHEETS[field]:
				rail_sheets.erase(name)
				drop_toon("props/rail_%s#ink" % name)
				drop_toon("props/rail_" + name)
		for f: int in FIELD_PROPS:
			if f != field:
				_drop_props(FIELD_PROPS[f])
	return true


func _drop_props(ids: Array) -> void:
	for id: String in ids:
		prop_sheets.erase(id)
		drop_toon("props/" + id)


## Props only one arena has. They are read with it (warm_field) and go when the arena is left.
const FIELD_PROPS := {4: ["pond"], 5: ["door_a", "door_b"]}


## Set while a run's pictures are held. Back in the lobby they go and the lobby reads the first waves' again.
var fight_sheets := false


func release_fight() -> void:
	fight_sheets = false
	var keep := []
	for type: int in [1, 2, 3]:
		keep += _type_sheets(type)
	for id: String in mob_sheets.keys():
		if not keep.has(id):
			mob_sheets.erase(id)
			drop_toon("foes/" + id)
	for old: int in arenas.keys():
		arenas.erase(old)
		drop_toon("arenas/" + MAPS[old])
	for name: String in rail_sheets.keys():
		rail_sheets.erase(name)
		drop_toon("props/rail_%s#ink" % name)
		drop_toon("props/rail_" + name)
	for f: int in FIELD_PROPS:
		_drop_props(FIELD_PROPS[f])


## Reads arena i's backdrop, rail and own props, a piece a frame, as the bend into it starts (combat.gd rest_now).
func warm_field(i: int) -> void:
	if arenas.has(i):
		return
	var name: String = RAIL_SHEETS[i]
	var jobs: Array[String] = []
	# Its pond or doors grow from nothing as the bend starts, so they come first.
	for id: String in FIELD_PROPS.get(i, []):
		jobs += ["prop:" + id, "props/" + id]
	jobs += ["arena:%d" % i, "arenas/" + MAPS[i], "rail:" + name, "props/rail_%s#ink" % name, "props/rail_" + name]
	jobs.reverse()
	for job: String in jobs:
		warm_list.push_front(job)


func draw_map(index: int) -> void:
	toon("arenas/" + MAPS[index])
	pen.picture(arena_picture(index), 0, 0, W, H)
	pen.shader(RID())


## The floor: backdrop and the block rail.
func board_floor() -> void:
	# While the arena bends, the next backdrop fades in over the last one.
	var k := 1.0 if morph.is_empty() else morph_ease()
	var from: int = field if morph.is_empty() else morph.from
	draw_map(from)
	# The new backdrop is read in the first frames of the bend (warm_field); it is still clear until then.
	if morph.size() and (k >= .25 or arenas.has(field) and toons.has("arenas/" + MAPS[field])):
		pen.save()
		pen.alpha = k
		draw_map(field)
		pen.restore()
	floor_dress(field if k > .5 else from)
	draw_rail()


## Each floor's light board squares, ground marks and drifting cloud shadows.
## Tints per map: board square, ground mark, its darker side, cloud shadow.
const DRESS := [
	["#ffffff12", "#5f9a3e", "#3f7a2c", "#1d3a1c14"],
	["#ffffff14", "#c99a52", "#a87a3a", "#5a3a1814"],
	["#ffffff16", "#ffffff", "#c9b6ec", "#5a4a9010"],
	["#ffffff12", "#ffffff", "#5fb6c4", "#1a4a6014"],
	["#ffffff12", "#5f9a6a", "#d98a4a", "#2a3a2014"],
	["#ffffff0e", "#fff4c2", "#a99ae0", "#10103010"]]
const SQUARE_W := 44.0
const SQUARE_H := 39.0
var dress_marks := {}


## A fixed pseudo random value, so the dressing never touches the game's own random numbers.
func _hash(n: float) -> float:
	return fposmod(sin(n * 127.1 + 311.7) * 43758.5453, 1.0)


func _floor_shape() -> PackedVector2Array:
	var points := PackedVector2Array()
	for e in edges:
		points.append(Vector2(e.x, e.y))
	return points


func _ground_marks(f: int) -> Array:
	if dress_marks.has(f):
		return dress_marks[f]
	var list := []
	for i in 26:
		var x := 50 + _hash(i * 3.1 + f) * 320
		var y := 150 + _hash(i * 7.7 + f * 2) * 500
		# The middle stays clear, where the fight happens.
		if absf(x - 210) < 70 and absf(y - 400) < 110:
			continue
		list.append([x, y, _hash(i * 1.9 + f * 5)])
	dress_marks[f] = list
	return list


## Which board squares and ground marks lie inside the fence. The fence only moves while the arena bends,
## so the answer is kept per floor and worked out again only then.
var dress_fit := {}


func _dress_fit(f: int) -> Array:
	var key := "%d %d" % [f, field]
	if morph.is_empty() and dress_fit.has(key):
		return dress_fit[key]
	var shape := _floor_shape()
	var inside := func(x: float, y: float) -> bool: return shape.size() < 3 or Geometry2D.is_point_in_polygon(Vector2(x, y), shape)
	var squares := PackedVector2Array()
	for col in 8:
		for row in 14:
			if (col + row) % 2:
				continue
			var x := 34 + col * SQUARE_W
			var y := 128 + row * SQUARE_H
			if inside.call(x + 2, y + 2) and inside.call(x + SQUARE_W - 2, y + 2) and inside.call(x + 2, y + SQUARE_H - 2) and inside.call(x + SQUARE_W - 2, y + SQUARE_H - 2):
				squares.append(Vector2(x, y))
	var marks := []
	for o in _ground_marks(f):
		if inside.call(o[0], o[1]):
			marks.append(o)
	var out := [squares, marks]
	if morph.is_empty():
		dress_fit[key] = out
	return out


func floor_dress(f: int) -> void:
	var tint: Array = DRESS[f]
	var fit := _dress_fit(f)
	# Board squares, like the printed board the arena stands on. Kept as one mesh while the fence stands still.
	var squares: PackedVector2Array = fit[0]
	if morph.is_empty():
		var key := "squares %d %d" % [f, field]
		var mesh := pen.kept_mesh(key)
		if not mesh.is_valid():
			var points := PackedVector2Array()
			var index := PackedInt32Array()
			for q in squares:
				var at := points.size()
				points.append_array([q, q + Vector2(SQUARE_W, 0), q + Vector2(SQUARE_W, SQUARE_H), q + Vector2(0, SQUARE_H)])
				index.append_array([at, at + 1, at + 2, at, at + 2, at + 3])
			mesh = pen.keep_mesh(key, index, points)
		if squares.size():
			pen.mesh_raw(mesh, Transform2D.IDENTITY, pen.tone(tint[0]))
	else:
		for q: Vector2 in squares:
			pen.box(q.x, q.y, SQUARE_W, SQUARE_H, 0, tint[0])
	# A few ground marks, never in a ring and never in the middle.
	for o in fit[1]:
		var x: float = o[0]
		var y: float = o[1]
		var h: float = o[2]
		match f:
			0, 4:
				# Grass tufts, now and then a flower. Their blades never move, so their ends are worked out once.
				if o.size() < 4:
					var blades := []
					for j in 3:
						var a := (j - 1) * .5
						blades.append(pen.line_ends(x + j * 4 - 4, y, x + j * 4 - 4 + sin(a) * 6, y - 7 + absf(j - 1) * 2, 2.4))
					o.append(blades)
				var ends: Array = o[3]
				for j in 3:
					var blade: Array = ends[j]
					if blade.size():
						pen.line_raw(blade[0], blade[1], tint[2] if j != 1 else tint[1], 2.4)
				if h > .7:
					pen.disc(x + 7, y - 5, 2.6, "#fff4d6" if f == 0 else "#ffcf6a")
			1:
				pen.oval(x, y, 5 + h * 4, 3 + h * 2, tint[2])
				pen.oval(x - 1, y - 1, 4 + h * 4, 2.4 + h * 2, tint[1])
			2, 5:
				var twinkle := .5 + .5 * sin(time * 2.2 + h * 9)
				pen.save()
				pen.alpha = .35 + .5 * twinkle
				star(x, y, 3 + 2.5 * twinkle * h, 0, tint[1], tint[2])
				pen.restore()
			3:
				var drift := fposmod(time * 6 + h * 40, 40)
				pen.ring(x, y - drift * .6, 2.4 + h * 2, "#ffffffaa", 1.6)
	# Cloud shadows drift slowly across the whole board.
	for i in 2:
		var span := 680.0
		var cx := -130 + fposmod(time * (9 + i * 4) + i * 300, span)
		var cy := 260 + i * 250
		pen.oval(cx, cy, 120 - i * 20, 46 - i * 6, tint[3])
		pen.oval(cx + 60, cy + 14, 76, 32, tint[3])


func prop_sheet(id: String) -> Texture2D:
	if not prop_sheets.has(id):
		prop_sheets[id] = load("res://art/props/%s.webp" % id)
	return prop_sheets[id]


## One cell of a prop sheet with its floor point at x, y.
func prop(id: String, cell: int, x: float, y: float, size := 1.0) -> void:
	var c: Array = PROPS[id]
	var across: int = c[4]
	var w: float = c[0]
	var h: float = c[1]
	toon("props/" + id)
	@warning_ignore("integer_division")
	pen.part(prop_sheet(id), Rect2(cell % across * w * 2, cell / across * h * 2, w * 2, h * 2), x - c[2] * size, y - c[3] * size, w * size, h * size)
	pen.shader(RID())


## Pillars, the pond and doors are objects, never part of a backdrop. While the arena bends they grow and shrink.
func board_things() -> void:
	for r in rocks:
		if r.barrier:
			continue
		if r.hw:
			# Only its shadow lies on the floor here. The tower stands among the toys: see pillar_art.
			pen.box(r.x - r.hw + 6, r.y - r.hh + 6, r.hw * 2, r.hh * 2, 8, "#331f5755")
		else:
			pen.oval(r.x + 5, r.y + 5, r.r, r.r, "#331f5744")
			prop("pond", int(time * 8) % 8, r.x, r.y, r.r / 82)
	var through := 0
	if dash:
		for s in dash.history:
			if s.exit:
				through += 1
	if through > door_seen:
		door_time = time
	door_seen = through
	var open := time - door_time
	for i in gates.size():
		var g := gates[i]
		prop("door_a" if i == 0 else "door_b", 8 + int(open * 16) if open < .5 else int(time * 8) % 8, g.x, g.y, g.r / 25)


## A lighthouse pillar, drawn in depth order with the toys so the ones behind it stay behind it.
func pillar_art(r: Rock) -> void:
	prop("pillar", 0, r.x, r.y, r.hw / 29.5)


func draw_barrier() -> void:
	var t := barrier.t
	var up := barrier.up
	var owner := barrier.owner
	var parts := barrier.parts
	# Cells: 0-7 the blinking outline while it is coming, 8-13 rising, 14 standing, 15-21 sinking.
	# It is solid from the moment it is up, so it rises and sinks at double speed.
	var cell := int((1 - t) * 16) % 8
	if up:
		cell = 15 + mini(6, int((7 / 32.0 - t) * 32)) if t < 7 / 32.0 else mini(14, 8 + int((3 - t) * 32))
	else:
		pen.dash = 4
		pen.gap = 6
		pen.line(owner.x, owner.y, parts[1].x, parts[1].y, "#dcc0ffa6", 2)
		pen.dash = 0
	for o in parts:
		if up:
			pen.box(o.x - o.hw + 4, o.y - o.hh + 4, o.hw * 2, o.hh * 2, 4, "#20153166")
		prop("wall", cell, o.x, o.y, o.hw / 12)

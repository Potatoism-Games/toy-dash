extends "res://src/art.gd"
## Feedback: burning paths, bounce bursts, attack poses, hits and the defeat sequence.
## Bursts run on field time, so aiming and hit stop freeze them.

const BUMPS := {
	"wall": {"life": .17, "cols": ["#f7ead0", "#e2cfa8", "#b89c76"], "chips": 3, "spread": 2.3, "reach": 20.0, "flat": .2},
	"enemy": {"life": .22, "cols": ["#fff7dc", "#ffdc83", "#f0a040"], "chips": 5, "spread": 1.9, "reach": 30.0, "flat": .27},
	"shield": {"life": .24, "cols": ["#f4fbff", "#b4d6ee", "#6f9cc4"], "chips": 4, "spread": 2.2, "reach": 26.0, "flat": .32},
	"kill": {"life": .36, "cols": ["#fffbe8", "#ffcf62", "#f58a34"], "chips": 11, "spread": 4.4, "reach": 46.0, "flat": .31}}
const SQUASH_TIME := .15
const ACT_LIFE := {"aug": .5, "level": .6, "muzzle": .2, "ring": .3, "slash": .24, "blast": .55, "splash": .5, "warpOut": .32, "warpIn": .5, "dust": .36, "cut": .2, "heart": .75, "cards": .75, "spit_land": .42, "shell_bits": .55, "wave": .55}
const DEATH_HOLD := .6
const DEATH_LAND := 1.02

var bumps: Array = []
var bump_seed := 0
var squash_age := 9.0
var squash_flat := 0.0
var squash_angle := 0.0
var act_seed := 0
var red_edge: Texture2D
## Hit feel, drawing only: a camera push along the blow, a zoom kick on kills and a warm edge on a big sweep.
## None of it touches the fight or the shared random numbers.
var feel_x := 0.0
var feel_y := 0.0
var feel_zoom := 0.0
var feel_edge := 0.0
## ui_time of the last contact, so the HIT counter can pop.
var hit_beat := -9.0
var blows: Array[Dictionary] = []
## The hero's last few hurts for the hurt strips: where, which way the blow threw it, and when (ui_time, so they
## also play while the fight stops for the hurt and the fall).
var hurts: Array[Dictionary] = []


## The same unordered number for the same input.
static func spot(n: float) -> float:
	n = sin(n * 127.1 + 11.7) * 43758.5453
	return n - floorf(n)


## A burst of little toy chips flying out to about r, in place of the old rings (no circles on the field).
## t runs 0 to 1. Every chip comes from seed, so it never draws the shared random numbers.
func chips(x: float, y: float, r: float, col: Variant, t: float, seed: float) -> void:
	var n := clampi(int(r / 9), 5, 12)
	var out := 1 - (1 - t) ** 3
	var s := (2.5 + minf(4, r / 22)) * (1 - t * .75)
	var ink := Color(col)
	for i in n:
		var a := (i + spot(seed + i) * .6) * TAU / n
		var d := r * (.25 + .8 * out) * (.75 + .25 * spot(seed * 3 + i))
		var lift := 12 * sin(t * PI) * spot(seed + i * 7)
		var top := ink if i % 2 else Color("#fffbe6")
		pen.save()
		pen.translate(x + cos(a) * d, y + sin(a) * d * .8 - lift)
		pen.rotate(a + t * 4 * (1 if i % 2 else -1))
		pen.rect(-s, -s + s * .5, 2 * s, 2 * s, top.darkened(.3))
		pen.rect(-s, -s, 2 * s, 2 * s, top)
		pen.restore()


## The duck's 물보라: a ring of water as wide as the splash hurts (core.gd SPLASH_R), drops thrown out over it and the
## splash picture large in the middle. Drawn in code, so it shows before more.pck is in too. No shared random numbers.
func water_wave(x: float, y: float, r: float, t: float, seed: float, age: float) -> void:
	var out := 1 - (1 - t) ** 3
	var fade := 1 - t
	var ink := Color(SKILL_INK[0])
	pen.save()
	pen.translate(x, y)
	pen.scale(1, .8)
	pen.disc(0, 0, r * (.35 + .65 * out), Color(ink, .22 * fade * fade))
	pen.ring(0, 0, r * (.3 + .7 * out), Color(ink, .9 * fade), 3 + 9 * fade)
	pen.ring(0, 0, r * (.3 + .7 * out) - 2 - 3 * fade, Color(1, 1, 1, .75 * fade), 2 + 2 * fade)
	pen.restore()
	var keep := pen.alpha
	pen.alpha = keep * minf(1, fade * 2.5)
	for i in 12:
		var a := (i + spot(seed + i) * .5) * TAU / 12
		var d := r * (.15 + .9 * out) * (.7 + .3 * spot(seed * 5 + i))
		var lift := (18 + 16 * spot(seed + i * 3)) * sin(minf(1, t * 1.3) * PI)
		_bit("drop", x + cos(a) * d, y + sin(a) * d * .8 - lift, (3 + 3 * spot(seed * 7 + i)) * (1 - t * .5), SKILL_INK[0], i)
	pen.alpha = keep
	vfx("splash", x, y, age, 0, 1 + r / 60.0)


## A flat hexagon, one plate of the turtle's shell.
func hex(x: float, y: float, s: float, turn: float, col: Variant, squash := 1.0) -> void:
	var pts := PackedVector2Array()
	for i in 6:
		var a := turn + i * TAU / 6
		pts.append(Vector2(x + cos(a) * s, y + sin(a) * s * squash))
	pen.convex(pts, col)


## The turtle's shell bursting: its plates fly out, turning, and fall. No ring.
func shell_bits(x: float, y: float, r: float, t: float, seed: float) -> void:
	var n := clampi(int(r / 12), 5, 10)
	var out := 1 - (1 - t) ** 3
	var s := (5.0 + minf(5, r / 24)) * (1 - t * .5)
	var ink := Color(SKILL_INK[10])
	for i in n:
		var a := (i + spot(seed + i) * .6) * TAU / n
		var d := r * (.2 + .8 * out) * (.75 + .25 * spot(seed * 3 + i))
		var lift := 22 * sin(t * PI) * (.5 + .5 * spot(seed + i * 7)) - 18 * t * t
		var cx := x + cos(a) * d
		var cy := y + sin(a) * d * .8 - lift
		var turn := a + t * 5 * (1 if i % 2 else -1)
		pen.save()
		pen.alpha *= minf(1, (1 - t) * 3)
		hex(cx, cy + s * .35, s, turn, ink.darkened(.35), .75)
		hex(cx, cy, s, turn, ink if i % 3 else ink.lightened(.35), .75)
		hex(cx - s * .2, cy - s * .2, s * .38, turn, Color(1, 1, 1, .45), .75)
		pen.restore()


static func js_round(n: float) -> float:
	return floorf(n + .5)


func add_fx(kind: String, x: float, y: float) -> Fx:
	var o := Fx.new(x, y)
	o.kind = kind
	fx.append(o)
	return o


func sprite_effect(x: float, y: float, sheet: int, size: float) -> void:
	var o := add_fx("sheet", x, y)
	o.sheet = sheet
	o.size = size


func particles(x: float, y: float, col: String, n := 14) -> void:
	for i in n:
		var a: float = rnd.call() * TAU
		var v: float = 40 + rnd.call() * 160
		var o := add_fx("dot", x, y)
		o.vx = v * cos(a)
		o.vy = v * sin(a)
		o.col = col


## Sparks fly from a hit. (Its ring is gone: no circles on the field.)
func impact(x: float, y: float, n: int, color: String) -> void:
	for i in mini(22, 6 + n * 2):
		var a: float = TAU * rnd.call()
		var v: float = 95 + rnd.call() * 170
		var o := add_fx("spark", x, y)
		o.vx = v * cos(a)
		o.vy = v * sin(a)
		o.col = WHITE if i % 2 else color


# Burning path

## combat.gd burns an enemy whose circle comes within FIRE_EDGE (core.gd) of the path while the trail lives. The floor
## draws exactly that band, and a crowd of flames stands across it: two rows, either side of the middle, each flame
## about as wide as the band. The three flame sheets are the fire's stages: big while it is young, then middle, then
## small as it dies down. Each flame is one glow and one body stamp, so a trail holds at most FLAME_MAX of them.
## Width of each flame model at scale 1, from VFX_추가.md, so a flame can be scaled to fit the band.
const FLAME_MESH := {"flame_s": 24.0, "flame_m": 36.0, "flame_l": 48.0}
const FLAME_KINDS := ["flame_s", "flame_m", "flame_l"]
## A flame's width, as a share of the band, for each stage.
const FLAME_WIDE := {"flame_s": 1.15, "flame_m": 1.35, "flame_l": 1.5}
const FLAME_STEP := 11.0
const FLAME_MAX := 72
const FIRE_FLOOR := ["#9a3a26", "#d9542f", "#ff9a3c"]


## Flames are tall, so a path going up and down gets wider gaps than a flat one. Placement is from spot(), never the
## shared random numbers.
func _plant_flames(trail: Fire) -> void:
	trail.planted = true
	var out := trail.flames
	var total := 0.0
	for s in trail.segs:
		total += s.d
	var step := maxf(FLAME_STEP, total / FLAME_MAX)
	var k := 1 + trail.segs.size() * 7
	var run := 0.0
	var left := 4.0
	var side := 1.0
	for s in trail.segs:
		if s.d < .5:
			continue
		var ux := (s.b.x - s.a.x) / s.d
		var uy := (s.b.y - s.a.y) / s.d
		while left < s.d and out.size() < FLAME_MAX:
			var across := side * FIRE_EDGE * (.3 + .25 * spot(k + .13))
			var x := s.a.x + ux * left - uy * across
			var y := s.a.y + uy * left + ux * across
			out.append({"x": x, "y": y, "size": .85 + .3 * spot(k + .31), "phase": spot(k + .73) * 8,
				"stage": spot(k + .57) * .2, "wait": .1 * (run + left) / maxf(1.0, total)})
			side = -side
			k += 1
			left += step * (1 + .3 * absf(uy)) * (.8 + .4 * spot(k + .17))
		left -= s.d
		run += s.d
	out.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p.y < q.y)


## Big, then middle, then small, as the trail burns down. stage shifts each flame a little so they do not all change
## on the same frame.
func _flame_kind(q: float, stage: float) -> String:
	if q > .45 + stage:
		return "flame_l"
	if q > .15 + stage * .5:
		return "flame_m"
	return "flame_s"


func draw_fire() -> void:
	if fires.is_empty():
		return
	pen.save()
	pen.alpha = .3 if drag else 1.0
	# The burning floor first, for every trail, so flames of one trail never sit under the floor of another. It
	# narrows only in the trail's last moment.
	for trail in fires:
		if trail.t <= 0:
			continue
		var fade := clampf(trail.t / .25, 0, 1)
		for pass_ in 3:
			var r: float = FIRE_EDGE * [1.0, .72, .38][pass_] * (.5 + .5 * fade)
			for s in trail.segs:
				if s.d > .5:
					pen.line(s.a.x, s.a.y, s.b.x, s.b.y, FIRE_FLOOR[pass_], r * 2)
				else:
					pen.disc(s.a.x, s.a.y, r, FIRE_FLOOR[pass_])
	# Each flame is a glow (added light) and a body. Every glow goes first and then every body, in two layers (pen)
	# instead of two for each flame: with two trails up that was over 250 layers a frame, each a draw call, and on a
	# phone the fight slowed while a trail burned. The bodies keep their order, top of the screen first.
	var stamps := []
	for trail in fires:
		if trail.t <= 0:
			continue
		if not trail.planted:
			_plant_flames(trail)
		var age := trail.life - trail.t
		var q := trail.t / maxf(.01, trail.life)
		for f in trail.flames:
			# A flame pops up just after the floor and shrinks away in the trail's last moment, never after it.
			var grow := clampf((age - f.wait) / .1, 0, 1) * clampf(trail.t / .15, 0, 1)
			if grow <= 0:
				continue
			var kind := _flame_kind(q, f.stage)
			var wide: float = FIRE_EDGE * 2 * FLAME_WIDE[kind] * f.size
			stamps.append([kind, f.x, f.y, time + f.phase / 12.0, wide / FLAME_MESH[kind] * (.35 + .65 * grow)])
	pen.shader(add_look.get_rid())
	for glow: bool in [true, false]:
		if not glow:
			pen.shader(RID())
		for o: Array in stamps:
			vfx_layer(o[0], o[1], o[2], o[3], 0, o[4], glow)
	pen.restore()


# Lightning jumps

## A lightning jump from o to o.to, o.size wide (연쇄 번개 sets BOLT_W, the width it hits; the treasure thunder and
## the golem's first-hit zap hit only their target and draw BOLT_THIN). A chunky toy bolt: zigzag kinks about every
## BOLT_KINK, a dark blue edge, a light body and a white core, together as wide as o.size. The kinks jump to new spots
## every other frame (from spot(), never the shared random numbers) and the bolt thins out over its last moments.
## The skill_bolt strip is a thin scribble inside a wide cell, so scaling it up only widens the zigzag; the golem's
## skill keeps it.
const BOLT_THIN := 24.0
const BOLT_KINK := 19.0
const BOLT_INK := [["#2f56b8", .5], ["#9fd0ff", .34], ["#ffffff", .15]]


func bolt_art(o: Fx) -> void:
	var d := hypot(o.to.x - o.x, o.to.y - o.y)
	if d < 1:
		return
	var w := (o.size if o.size > 0 else BOLT_THIN) * lerpf(.45, 1, clampf(o.t / .15, 0, 1))
	var ux := (o.to.x - o.x) / d
	var uy := (o.to.y - o.y) / d
	var n := maxi(2, roundi(d / BOLT_KINK))
	var flick := floori((.4 - o.t) * 12)
	var seed := o.x * .131 + o.y * .071 + flick * 7.7
	var pts := [Vector2(o.x, o.y)]
	for i in range(1, n):
		var off := (1.0 if i % 2 else -1.0) * w * (.26 + .2 * spot(seed + i * 3.1))
		pts.append(Vector2(o.x + ux * d * i / n - uy * off, o.y + uy * d * i / n + ux * off))
	pts.append(Vector2(o.to.x, o.to.y))
	for ink in BOLT_INK:
		for i in pts.size() - 1:
			pen.line(pts[i].x, pts[i].y, pts[i + 1].x, pts[i + 1].y, ink[0], w * ink[1])


# Bounce bursts. The normal points from the surface to the player.

func bump(x: float, y: float, nx: float, ny: float, power: int, kind: String) -> void:
	bump_seed = (bump_seed + 17) % 997
	if bumps.size() >= 16:
		bumps.pop_front()
	bumps.append({"age": 0.0, "x": x, "y": y, "angle": atan2(ny, nx), "power": power, "kind": kind, "seed": bump_seed})
	squash_age = 0
	squash_angle = atan2(ny, nx)
	squash_flat = BUMPS[kind].flat + .012 * mini(power, 6)
	# The hero's spring: flat against what it hit, then it springs back past round (bumper car).
	hero_k = squash_flat + .1 + .015 * mini(power, 6)
	hero_kv = 0
	bump_sound(kind, power, x)
	var s := clampf(.5 + .1 * mini(power, 6) + (.35 if kind == "kill" else 0.0), .4, 1.4)
	boing_sound(kind, power, s, x)
	if kind == "enemy" or kind == "kill":
		_blow(x, y, nx, ny, power, kind == "kill")
	else:
		# A wall or a shield shoves the view a little into it.
		_shove(-nx, -ny, 3.5 + .5 * mini(power, 6))
		feel_zoom = maxf(feel_zoom, .006)
		_rebound(x, y, nx, ny, s, kind)


## Stretch along the dash, then one jelly wobble.
func launch(dx: float, dy: float) -> void:
	squash_age = 0
	squash_angle = atan2(dy, dx)
	squash_flat = -.2
	hero_k = -.2
	hero_kv = 0


func step_bumps(dt: float) -> void:
	# The springs play on through the hit stop, so the squash is what fills the held frames.
	step_springs(dt)
	# The contact frame holds through hit stop.
	if stun > 0:
		return
	for o in bumps:
		o.age += dt
	squash_age += dt
	for o in blows:
		o.age += dt
	blows = blows.filter(func(o: Dictionary) -> bool: return o.age < o.life)
	var calm := exp(-dt * 15)
	feel_x *= calm
	feel_y *= calm
	feel_zoom *= exp(-dt * 10)
	feel_edge = maxf(0, feel_edge - dt / .45)


func reset_bumps() -> void:
	bumps.clear()
	hurts.clear()
	squash_age = 9
	blows.clear()
	feel_x = 0
	feel_y = 0
	feel_zoom = 0
	feel_edge = 0
	reset_springs()


## [angle, stretch along it, stretch across it]
func squash() -> Array:
	# Flat on contact, a stretched overshoot and a smaller wobble, then rest (step_springs).
	var k := clampf(hero_k, -.3, .42)
	return [squash_angle, 1 - k, 1 + k * .72]


func bump_art() -> void:
	for o in bumps:
		var kind: Dictionary = BUMPS[o.kind]
		if o.age >= kind.life:
			continue
		var k := 1 + .08 * mini(o.power - 1, 5)
		# The hit strips take over from the sparkle (blow_art draws them) and the shield bonk.
		if o.kind == "enemy" and skill_sheet("hit_pop") or o.kind == "kill" and skill_sheet("hit_big"):
			continue
		if o.kind == "shield" and skill_sheet("hit_block"):
			turned_piece("hit_block", skill_cell("hit_block", o.age, false), o.x, o.y, o.angle, k)
			continue
		# A longer chain of hits throws a bigger burst.
		vfx("hit_" + o.kind, o.x, o.y, o.age, o.angle, k)
	blow_art()
	bursts_art()
	dents_art()
	hurt_art()


func _shove(dx: float, dy: float, n: float) -> void:
	feel_x = clampf(feel_x + dx * n, -16, 16)
	feel_y = clampf(feel_y + dy * n, -16, 16)


## One body blow of a dash. n is its hit number, the normal points from the enemy to the hero.
func _blow(x: float, y: float, nx: float, ny: float, n: int, dead: bool) -> void:
	var e: Foe = null
	var a := atan2(-ny, -nx)
	var banks := 0
	if dash and dash.history.size() and dash.history[-1].foe:
		var s: Seg = dash.history[-1]
		e = s.foe
		banks = s.banks
		if s.d > 0:
			a = atan2(s.b.y - s.a.y, s.b.x - s.a.x)
	var boss := e != null and (e.type == 4 or e.mini or e.r >= 30)
	var kos: int = dash.kos if dash else 1
	var step := mini(n, 8) - 1
	_shove(cos(a), sin(a), (7.0 if dead else 4.5) + 1.1 * step + (6.0 if boss else 0.0))
	feel_zoom = maxf(feel_zoom, (.02 + .005 * mini(kos, 6) if dead else .007 + .002 * step) + (.016 if boss else 0.0))
	if dead and kos >= 5:
		feel_edge = 1
	hit_beat = ui_time
	if blows.size() >= 12:
		blows.pop_front()
	var ex: float = e.x if e else x
	var ey: float = e.y if e else y
	var er: float = e.r if e else 19.0
	blows.append({"x": x, "y": y, "ex": ex, "ey": ey, "r": er, "a": a, "n": n, "kos": kos, "dead": dead, "boss": boss, "age": 0.0,
		"life": .56 if boss or dead else .4})
	blow_sound(n, dead, boss, kos, x)
	_smack(e, x, y, a, n, dead, boss)
	if dead:
		shout_kill(e, x, y, kos, banks)


## Drawn toy effects only, no shapes from code: a spark thrown along the blow from the third hit, a confetti pop
## on a kill and a burst of tin and coins on a boss. Each one grows with the hit number of the dash.
func blow_art() -> void:
	for o in blows:
		var n: int = o.n
		pen.save()
		pen.alpha = .3 if drag else 1.0
		var id: String = "hit_boss" if o.boss else "hit_big" if o.dead or n >= 3 else "hit_pop"
		if skill_sheet(id):
			var o2: Array = SKILL_ART[id]
			if o.age < o2[2] / float(o2[5]):
				turned_piece(id, skill_cell(id, o.age, false), o.x, o.y, o.a, 1 + .06 * mini(n - 1, 5))
			if o.dead:
				vfx("pop", o.ex, o.ey - o.r * .3, o.age, 0, (.26 + .025 * mini(o.kos, 8)) * (1.6 if o.boss else 1.0))
			pen.restore()
			continue
		if n >= 3 or o.boss:
			vfx("hit_kill", o.x, o.y, o.age, o.a, (.8 + .08 * mini(n, 8)) * (1.5 if o.boss else 1.0))
		if o.dead:
			vfx("pop", o.ex, o.ey - o.r * .3, o.age, 0, (.26 + .025 * mini(o.kos, 8)) * (1.6 if o.boss else 1.0))
		if o.boss:
			vfx("tin_burst", o.x, o.y, o.age, 0, .42 if o.dead else .32)
		pen.restore()


# Run card effects (증강_작업지시서.md): one strip per effect in art/vfx/aug (webp, or png), square cells side by side, 24 a second,
# the effect's outer edge at AUG_FX_FILL of a cell. A strip is used as soon as its file is there (on the web it comes
# with more.pck); until then each card draws its rings, so no code change is needed when the art arrives.
const AUG_FX_FPS := 24.0
const AUG_FX_FILL := .9
var aug_sheets := {}


func aug_sheet(id: String) -> Texture2D:
	if not aug_sheets.has(id):
		var path := "res://art/vfx/aug/%s.webp" % id
		if not ResourceLoader.exists(path):
			path = path.get_basename() + ".png"
			if not ResourceLoader.exists(path):
				return null
		aug_sheets[id] = load(path)
	return aug_sheets[id]


## Plays strip id at x, y so its outer edge meets radius r. False, with nothing added, while the strip is missing.
func aug_fx(id: String, x: float, y: float, r: float) -> bool:
	var sheet := aug_sheet(id)
	if sheet == null:
		return false
	@warning_ignore("integer_division")
	var n := maxi(1, sheet.get_width() / sheet.get_height())
	act("aug", x, y, {"r": r, "n": n, "col": id, "life": n / AUG_FX_FPS})
	return true


func _aug_frame(o: Act) -> void:
	var sheet := aug_sheet(o.col)
	if sheet == null:
		return
	var cell := float(sheet.get_height())
	var w := 2 * o.r / AUG_FX_FILL
	pen.part(sheet, Rect2(mini(o.n - 1, floori(o.age * AUG_FX_FPS)) * cell, 0, cell, cell), o.x - w / 2, o.y - w / 2, w, w)


# Attack telegraphs, releases and hits

func act(kind: String, x: float, y: float, extra := {}) -> void:
	if acts.size() >= 40:
		acts.pop_front()
	act_seed = (act_seed + 13) % 991
	var o := Act.new(x, y)
	o.kind = kind
	o.life = ACT_LIFE[kind]
	o.seed = act_seed
	o.age = -extra.get("delay", 0.0)
	for key in extra:
		if key != "delay":
			o.set(key, extra[key])
	acts.append(o)


func step_acts(dt: float) -> void:
	for o in acts:
		o.age += dt
	acts = acts.filter(func(o: Act) -> bool: return o.age < o.life)
	for o in corpses:
		if o.age == 0:
			o.life = maxf(o.life, ROLL_LIFE * (1.3 if o.life > .4 else 1.0))
		o.age += dt
		var k := exp(-dt * ROLL_DRAG)
		o.e.x += o.vx * dt
		o.e.y += o.vy * dt
		o.vx *= k
		o.vy *= k
		var free := Vector2(o.e.x, o.e.y)
		keep(o.e, body_pad(o.e, 8))
		_roll_bounce(o, Vector2(o.e.x, o.e.y) - free)
		_billiard(o)
		if o.age >= o.life:
			sprite_effect(o.e.x, o.e.y, 2, o.e.r * 4.4)
			rolled.erase(o)
	corpses = corpses.filter(func(o: Corpse) -> bool: return o.age < o.life)


func cast_colour(e: Foe) -> String:
	if e.type == 4:
		return "#ffcf6a" if e.guard else "#c79bff"
	return KINDS[e.type][1] if KINDS.has(e.type) else "#ff9a6b"


const POSE_REST := {"x": 0.0, "y": 0.0, "sx": 1.0, "sy": 1.0, "a": 1.0}


## Crouch and tremble before an attack, snap forward on release.
func pose(e: Foe) -> Dictionary:
	var k := windup(e)
	# Most toys most of the time stand as they are; they share one pose that nobody changes.
	if not k and e.pop <= 0 and not e.leap and e.enter <= 0:
		return POSE_REST
	var o := {"x": 0.0, "y": 0.0, "sx": 1.0, "sy": 1.0, "a": 1.0}
	# A toy winds up and snaps by itself.
	var own := MOBS.has(foe_sprite(e))
	if k:
		if not own:
			o.sx = 1 + .15 * k
			o.sy = 1 - .17 * k
		o.x = -5 * k * cos(e.angle) + (1.5 * sin(time * 75) if k > .5 else 0.0)
		o.y = -3 * k * sin(e.angle)
	if e.pop > 0:
		var u := e.pop / .2
		var s := sin(u * PI)
		if not own:
			o.sx = 1 - .13 * u
			o.sy = 1 + .2 * u
		o.x = 11 * s * cos(e.angle)
		o.y = 11 * s * sin(e.angle)
	if e.leap:
		var u := (1 - e.leap.t / WARP_TIME) ** 2
		o.sx = 1 - .88 * u
		o.sy = 1 + .5 * u
		o.a = 1 - .35 * u
	elif e.enter > 0:
		var u := e.enter / .22
		o.sx = 1 - .7 * u
		o.sy = 1 + .55 * u - .25 * sin((1 - u) * PI)
		o.a = 1 - .5 * u
	return o


## Sparks pulled into the body, then a glint on the last beat.
func cast_art(e: Foe) -> void:
	var k := windup(e)
	if not k:
		return
	var col := cast_colour(e)
	var n := 11 if e.type == 4 else 8 if e.mini else 6
	pen.save()
	pen.alpha = .75 * k
	pen.glow(e.x, e.y, e.r * 2, col + "cc")
	for i in n:
		var u := fmod(k * 2.4 + float(i) / n + spot(i + e.r), 1)
		var a := i * TAU / n + spot(i * 3.1) * .8 + u * .7
		var d := e.r * .5 + (1 - u) * (e.r + 24)
		var w := 2 + 3 * u
		var x := e.x + cos(a) * d - w / 2
		var y := e.y + sin(a) * d - w / 2
		pen.alpha = minf(1, u * 2) * minf(1, k * 3)
		pen.rect(x - 1, y - 1, w + 2, w + 2, "#2a1420")
		pen.rect(x, y, w, w, col if i % 3 else "#fff6da")
	pen.restore()


func cast_glint(e: Foe) -> void:
	var k := windup(e)
	if k < .74:
		return
	var s := (20 if e.type == 4 else 13) * sin((k - .74) / .26 * PI)
	glint(e.x + e.r * .45, e.y - e.r * .75, s + 3, "#5a2a1c")
	glint(e.x + e.r * .45, e.y - e.r * .75, s, "#fffbe6")


## A thrown bomb or flask lands exactly when the circle closes.
func lob_art(e: Foe, to: Pt = null) -> void:
	var k := windup(e)
	if k < .45:
		return
	if not to:
		to = e.aim
	var u := (k - .45) / .55
	var x := e.x + (to.x - e.x) * u
	var y := e.y + (to.y - e.y) * u
	var h := 66 * sin(u * PI) + 14 * (1 - u)
	ground_shadow(x, y + 4, 10 + 4 * u, h)
	# The crocodile lobs a water drop, the others a toy bomb.
	vfx("shot_ball" if e.type == 8 else "bomb", x, y - h + 8, time, 0, 1.0 if e.type == 8 else 1.25)


## Where the boss is about to appear.
func warp_mark(e: Foe) -> void:
	var q := e.leap
	var k := 1 - q.t / WARP_TIME
	var r := e.r + 13
	pen.save()
	pen.alpha = .35 + .5 * k
	pen.glow(q.x, q.y, 58, "#ffcf6a99")
	pen.alpha = 1
	pen.ring(q.x, q.y, r, "#2a142066")
	pen.ring(q.x, q.y, r, "#3b1626", 6)
	pen.ring(q.x, q.y, r, "#ffcf6a", 3, k)
	pen.ring(q.x, q.y, r * (1 - k) + 4, "#fff1c4", 2)
	for i in 6:
		var a := i * TAU / 6 + k * 2.4
		diamond(q.x + (r + 9) * cos(a), q.y + (r + 9) * sin(a), 4.5 * minf(1, k * 3), "#ffcf6a" if i % 2 else "#e5566a")
	var n := int(span(e, q) / 20)
	for i in range(1, n):
		if float(i) / n < k * 1.3:
			pen.alpha = .7 * (1 - float(i) / n * .5)
			diamond(e.x + (q.x - e.x) * i / n, e.y + (q.y - e.y) * i / n, 2.5, "#ffdf9c")
	pen.restore()


func act_art() -> void:
	var base := .2 if drag else 1.0
	for o in acts:
		if o.age < 0:
			continue
		var t := o.age / o.life
		var out := 1 - (1 - t) ** 3
		var x := o.x
		var y := o.y
		var col: String = o.col if o.col else GOLD
		pen.save()
		pen.alpha = base
		match o.kind:
			"muzzle":
				vfx("muzzle", x, y, o.age, o.a, o.size)
			"level":
				vfx("level_up", x, y, o.age)
			"aug":
				_aug_frame(o)
			"ring":
				# Called ring for the old circle; it is a burst of chips now.
				chips(x, y, o.r, col, t, o.seed)
			"shell_bits":
				shell_bits(x, y, o.r, t, o.seed)
			"slash":
				# The toy swing is drawn for a reach of 20.
				vfx("slash", x, y, o.age, o.a, o.r / 20.0)
			"blast":
				vfx("blast", x, y, o.age, 0, o.r / 85.0)
			"splash":
				vfx("splash", x, y, o.age)
			"wave":
				water_wave(x, y, o.r, t, o.seed, o.age)
			"warpOut", "warpIn":
				vfx("warp_in" if o.kind == "warpIn" else "warp_out", x, y, o.age)
			"dust":
				vfx("dust", x, y + 8, o.age)
			"cards":
				# The card king's row goes off: each card bursts into confetti as its blast reaches it (main.gd _card_row).
				for j in o.n + 1:
					var age := o.age - j * .03
					var f := 6 if age < 0 else extra_cell("card_stand", age, 14, 21, false)
					if age < 8 / 16.0:
						extra("card_stand", f, x + cos(o.a) * o.r * j / o.n, y + sin(o.a) * o.r * j / o.n)
			"spit_land":
				# As wide as the spot it hurt (the sheet's ring is 34 px across at its widest), a little low like "dust".
				extra("spit_land", extra_cell("spit_land", o.age, 0, 9, false), x, y + 8, 0, o.r / 17.0)
			"heart":
				if skill_sheet("heart_break"):
					if o.age < 8 / 24.0:
						skill_piece("heart_break", skill_cell("heart_break", o.age, false), x, y)
					pen.restore()
					continue
				# The lost heart jumps up and splits.
				var hop := 34 * sin(minf(1, t * 1.5) * PI * .5)
				var split := clampf((t - .2) / .8, 0, 1)
				var s := 21 * (1 + .35 * maxf(0, 1 - t * 6))
				pen.alpha = (.35 if drag else 1.0) * minf(1, (1 - t) * 3)
				for d in [-1, 1]:
					pen.save()
					pen.translate(x + d * 15 * split, y - hop + 46 * split * split)
					pen.rotate(d * .85 * split)
					put("half%d" % d, 0, 0, s)
					pen.restore()
		pen.restore()


## A beaten enemy is thrown along the hit before it bursts.
func corpse_art() -> void:
	for o in corpses:
		var t := o.age / o.life
		o.e.blink = .13 if t < .3 else 0.0
		pen.save()
		pen.alpha = .3 if drag else 1.0
		pen.translate(o.e.x, o.e.y - 26 * sin(t * PI))
		# A toy tips over by itself, so it hardly spins.
		o.e.fallen = t
		# It swells for a moment, stretched along its flight, then shrinks away.
		var fly := atan2(o.vy, o.vx)
		var go := .34 * maxf(0, 1 - t * 3)
		pen.rotate(fly)
		pen.scale(1 + go, 1 - go * .55)
		pen.rotate(-fly)
		pen.rotate(o.spin * t * (.2 if MOBS.has(foe_sprite(o.e)) else 1.0))
		var pop := (1 + .28 * maxf(0, 1 - t * 4)) * (1 - .35 * t * t)
		pen.scale(pop, pop)
		pen.translate(-o.e.x, -o.e.y)
		draw_foe(o.e, p.x < o.e.x)
		pen.restore()


func vignette(k: float) -> void:
	if k <= .01:
		return
	if not red_edge:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0, .44, .7, 1])
		ramp.colors = PackedColorArray([Color.html("#e0202000"), Color.html("#e0202000"), Color.html("#dc1f2488"), Color.html("#a80a16f2")])
		var disc := GradientTexture2D.new()
		disc.gradient = ramp
		disc.fill = GradientTexture2D.FILL_RADIAL
		disc.fill_from = Vector2(.5, .5)
		disc.fill_to = Vector2(.5 + 74 / 105.0, .5)
		disc.width = 105
		disc.height = 182
		red_edge = disc
	pen.picture(red_edge, 0, 92, W, H - 92, Color(1, 1, 1, minf(1, k)))


# Defeat: freeze on the cause, fall, settle.

func death_art() -> void:
	var x: float = demise.x
	var y: float = demise.y
	var src: Pt = demise.src
	var why: String = demise.why
	var t: float = ui_time - demise.t
	var body := Pt.new(x, y)
	var cause := src if src else body
	var foe: Foe = null
	var pool := false
	if src:
		for e in foes:
			if e.h > 0 and span(e, src) < e.r + 8:
				foe = e
				break
		pool = not foe and pools.any(func(o: Pool) -> bool: return span(o, src) < 10)
	var r := foe.r * 1.5 + 6 if foe else 58.0 if pool else 34.0
	var ease := 1 - (1 - clampf(t / .22, 0, 1)) ** 3
	var fall := clampf((t - DEATH_HOLD) / (DEATH_LAND - DEATH_HOLD), 0, 1)
	var settled := clampf((t - DEATH_LAND) / .4, 0, 1)
	pen.save()
	# The field goes dark except for the thing that hit.
	for layer in [[16.0, .36], [5.0, .46 + .2 * settled]]:
		pen.alpha = layer[1] * ease
		pen.outside(cause.x, cause.y, r + layer[0], "#07131a")
	pen.alpha = 1
	if foe:
		var s := 1.12 + .34 * (1 - ease)
		pen.save()
		pen.translate(foe.x, foe.y)
		pen.scale(s, s)
		pen.translate(-foe.x, -foe.y)
		draw_foe(foe, p.x < foe.x)
		pen.restore()
	var close := r + 3 + 34 * (1 - ease)
	pen.ring(cause.x, cause.y, close, "#3d1216", 7)
	pen.ring(cause.x, cause.y, close, RED, 3)
	# Steps from the attacker to the player.
	var gap := span(cause, body)
	if gap > r + 40:
		var n := int((gap - r - 34) / 13)
		var shown := ceili(n * clampf((t - .1) / .2, 0, 1))
		pen.alpha = 1 - fall
		for i in shown:
			var d := r + 14 + i * 13
			var u := js_round(cause.x + (x - cause.x) / gap * d)
			var v := js_round(cause.y + (y - cause.y) / gap * d)
			pen.rect(u - 4, v - 4, 8, 10, "#3d1216")
			pen.rect(u - 3, v - 3, 6, 6, RED)
		pen.alpha = 1
	# The player is thrown away from the hit and lands flat.
	var away := -1 if cause.x > x else 1
	var size := hero_size()
	var to := clampf(x + away * 36, 52, W - 52)
	var hop := 30 * sin(fall * PI) if fall < 1 else 7 * sin(clampf((t - DEATH_LAND) / .16, 0, 1) * PI)
	var hx := x + (to - x) * (1 - (1 - fall) ** 2)
	var hy := y - 7 + 15 * fall - hop
	var tremble := 3 * sin(t * 95) * (1 - t / .26) if t < .26 else 0.0
	pen.save()
	footing(hx, y + 4 * fall, 22)
	if t > DEATH_LAND:
		vfx("land", hx, y + 10, t - DEATH_LAND, 0, 1.1)
	pen.translate(hx + tremble, hy)
	# The toy falls over by itself. A short squash marks the landing.
	var press := .16 * maxf(0, 1 - (t - DEATH_LAND) / .14) if t > DEATH_LAND else 0.0
	pen.scale(1 + press, 1 - press)
	if cause.x < x:
		pen.scale(-1, 1)
	hero_art(0, 0, size)
	if t < .1:
		shade_hero("#fff7e6", .92, size)
	elif t < DEATH_HOLD:
		shade_hero("#e8423c", .42, size)
	elif settled:
		shade_hero("#16242c", .34 * settled, size)
	pen.restore()
	if settled:
		for i in 3:
			var a := t * 4.4 + i * TAU / 3
			star(hx + away * 25 + 15 * cos(a), y - 17 + 5 * sin(a), 5 * settled, a * .5, GOLD, "#6b3a24")
	# Cause beside the thing that did it. The revive window repeats it in its own text.
	var show := clampf((t - .12) / .12, 0, 1)
	if why and show and mode != "revive":
		var w := pen.measure(why, 21) + 30
		var above := cause.y - r - 31 > 118 and not (src and y < cause.y and absf(x - cause.x) < w / 2 + 30 and gap < r + 90)
		pen.alpha = show
		pen.translate(clampf(cause.x, w / 2 + 12, W - w / 2 - 12), cause.y + (-1 if above else 1) * (r + 27) + (1 if above else -1) * 8 * (1 - show))
		pen.box(-w / 2, -19, w, 38, 10, "#4a171bf5")
		pen.text(why, 0, 1, 21, WHITE)
	pen.restore()


# Dash trail, kill pops and landing. Kept below live targets, warnings and pickups.

## Outer colour and core colour of one piece of a trail look. The plain look follows the augments and the combo.
func trail_ink(style: int, j: int, col: String) -> Array:
	match style:
		1: return ["#7df0c2", WHITE]
		2: return ["#ffb3d9" if posmod(j, 6) < 3 else "#a9dcff", WHITE]
		3: return ["#ff7a3c", "#ffe08a"]
		4: return ["#ffd15c", CREAM]
		5: return [Color.from_hsv(fposmod(j * .05 - ui_time * .6, 1), .5, 1), WHITE]
		# The fever trail, whatever trail is worn: the wheel turns faster.
		FEVER_TRAIL: return [Color(FEVER_STEPS[posmod((j >> 1) - floori(ui_time * FEVER_RATE), FEVER_STEPS.size())]), WHITE]
		6: return ["#8fdcf5" if posmod(j, 8) < 4 else "#b9e8ff", WHITE]
		7: return ["#8a5236", "#ffe3b8"]
		8: return ["#ff8fb1", "#fff0f5"]
		9: return ["#5fbf5a" if posmod(j, 10) < 5 else "#7fd36a", "#e9ffd8"]
	return [col, CREAM]


## One piece of trail along +x, d long and w thick on each side.
func trail_piece(style: int, index: int, d: float, w: float, t: float, col: String) -> void:
	var ink := trail_ink(style, index, col)
	pen.rect(-.5, -w, d + 1, w * 2, ink[0])
	pen.rect(-.5, -w * .37, d + 1, w * .74, ink[1])
	for side in [-1, 1]:
		pen.rect(0, side * w, d + .5, 2, "#94432e" if side == 1 else WHITE)
		if index % 4 == 0:
			var y: float = side * (w + 7 + 14 * (1 - t))
			if style == 4:
				star(-4, y, 5 + 2 * t, index, GOLD, "#7a4a1c")
			elif style == 6:
				pen.disc(-4, y, 2 + 2 * t, "#e9fbff")
			elif style == 8:
				pen.text("♥", -4, y, 9 + 4 * t, "#ff5c8a")
			elif style == 9:
				var turn: float = side * .6
				pen.save()
				pen.translate(-4, y)
				pen.rotate(turn)
				pen.poly([-6, 0, -2, -3.5, 5, 0, -2, 3.5], "#4aa84a")
				pen.restore()
			elif style == FEVER_TRAIL:
				glint(-4, y, 4 + 3 * t, Color(FEVER_STEPS[posmod(index + 3, FEVER_STEPS.size())]))
			elif style == 7:
				var bit: String = ["#ff7a9a", "#7fd9ff", "#ffe066", "#9ee87a"][posmod(index >> 2, 4)]
				pen.poly([-7, y - 1.5, 3, y - 1.5, 3, y + 1.5, -7, y + 1.5], bit)
			else:
				pen.poly([-14, y, 0, y - 3 * t, 7, y, 0, y + 3 * t], GOLD)


func rush_art(col: String) -> void:
	if drag:
		return
	for j in trail.size():
		var a := trail[j]
		var b: Pt = trail[j + 1] if j + 1 < trail.size() else p
		var t := a.t / .24
		var d := span(a, b)
		if not d:
			continue
		var w := (11 + mini(5, burst) * 1.7) * sqrt(maxf(0, t)) * minf(1, (a.index + 1) / 5.0)
		pen.save()
		pen.translate(a.x, a.y)
		pen.rotate(atan2(b.y - a.y, b.x - a.x))
		pen.alpha = t * .84
		trail_piece(FEVER_TRAIL if fever > 0 else trail_style, a.index, d, w, t, col)
		pen.restore()
	if dash and trail.size() > 3:
		for echo in [[8, .13], [4, .29]]:
			if trail.size() >= echo[0]:
				var q := trail[-echo[0]]
				pen.save()
				pen.alpha = echo[1]
				hero_art(q.x, q.y - 7, hero_size() - 6, p.x < q.x)
				pen.restore()
	if not dash and land.size():
		_landing()
	for o in pops:
		var f := 1 - o.life / .44
		var u := 1 - (1 - f) ** 3
		pen.save()
		pen.translate(o.x, o.y)
		pen.rotate(o.angle)
		pen.alpha = minf(1, (1 - f) * 1.7)
		for j in 6:
			var a := j * TAU / 6 + o.n * .58
			var d := 12 + (j % 3 * 10 + 19) * u
			var w := (8 if j % 2 else 6) * (1 - f * .7)
			pen.save()
			pen.translate(cos(a) * d, sin(a) * d)
			pen.rotate(a + f * 3)
			tile(-w / 2, -w / 2, w, w, 2, o.col if j % 2 else CREAM, "#934b3c" if j % 2 else "#c77a35")
			pen.restore()
		pen.restore()
		if not o.badge:
			continue
		pen.save()
		pen.translate(o.badge.x, o.badge.y - 9 * u)
		var s := 1 + .15 * sin(f * PI * 4) * (1 - f)
		pen.scale(s, s)
		pen.alpha = minf(1, (1 - f) * 2.7)
		pen.ring(0, 2, 15, "#502836")
		pen.ring(0, 0, 14, "#b73452" if o.n >= 5 else "#903f22")
		pen.ring(0, 0, 14, o.col, 2)
		pen.text(str(o.n), 0, 0, 11 if o.n > 99 else 16, WHITE)
		if o.n == 3 or o.n % 5 == 0:
			star(11, -11, 7, .3, GOLD, "#904626")
		pen.restore()


func _landing() -> void:
	var u: float = (time - land.t) / .29
	if u > 1:
		land = {}
		return
	var at := Vector2(land.x, land.y)
	pen.save()
	pen.alpha = (1 - u) * .74
	var r := 27 + 30 * sqrt(maxf(0, u))
	if land.count >= 2:
		for j in 8:
			pen.save()
			pen.translate(at.x, at.y)
			pen.rotate(j * PI / 4)
			pen.scale(1, maxf(.01, 1 - u))
			pen.poly([r - 6, 0, r + 3, -5, r + 13, 0, r + 3, 5], "#ff91a0" if land.count >= 5 else "#ffbd50")
			diamond(r + 3, 0, 2, WHITE)
			pen.restore()
	for j in 6:
		glint(at.x + r * cos(j * PI / 3), at.y + r * sin(j * PI / 3), 7 * (1 - u), GOLD)
	pen.restore()


## The dump truck's pile: toy blocks that drop in, lose the top one for every stopped shot and sink when time is up.
## The fourth spot is for mastery Lv 5 (pile_blocks() 4); a pile never holds more than these spots.
const PILE_SPOTS := [[-35.0, 4.0], [35.0, 4.0], [0.0, 32.0], [0.0, -26.0]]
const PILE_INK := [["#ffd45c", "#d98f2b"], ["#7fd0ff", "#3f86c4"], ["#ff8f7e", "#c9534a"], ["#9be07a", "#55a046"]]


func draw_piles() -> void:
	for o in piles:
		pen.save()
		pen.alpha = (.35 if drag else 1.0) * clampf(o.t / .3, 0, 1)
		pen.oval(o.x, o.y + 20, 48, 14, "#10282355")
		for i in mini(o.n, PILE_SPOTS.size()):
			# Each block falls a little after the one before it.
			var fall := clampf((o.age - i * .06) / .16, 0, 1)
			var x: float = o.x + PILE_SPOTS[i][0]
			var y: float = o.y + PILE_SPOTS[i][1] - 34 * (1 - fall * fall)
			block(x, y, 22, PILE_INK[i][0], PILE_INK[i][1])
			pen.disc(x, y - 1, 4, "#ffffff55")
		pen.restore()


## Skill art from art/vfx/skill (work order release/스킬_작업지시서.md, packed like the extras: one row of cells at two
## texels a game pixel, a SKILL_PAD gutter round each). Until a sheet is there the pen shapes below stand in.
## w, h: a cell in texels. frames. ox, oy: the point drawn at the spot. fps.
const SKILL_ART := {
	"skill_jet": [152, 96, 8, 76, 48, 24],
	"skill_jet_end": [152, 96, 8, 76, 48, 24],
	"skill_bolt": [48, 64, 6, 24, 32, 24],
	"skill_quake": [192, 192, 8, 96, 96, 24],
	"skill_pull": [192, 192, 8, 96, 96, 24],
	# Casts (스킬연출_작업지시서.md). cast_ and armed_ stand on the hero's feet and turn with it; cast_robot and
	# cast_elephant sit on its middle and point along the skill. drop_duck and puff_plane stay where they start.
	"cast_duck": [192, 192, 8, 96, 168, 24],
	"armed_duck": [160, 128, 8, 80, 112, 12],
	"drop_duck": [160, 96, 6, 80, 80, 24],
	"cast_robot": [192, 192, 8, 96, 96, 24],
	"armed_plane": [160, 128, 8, 80, 112, 12],
	"puff_plane": [96, 96, 6, 48, 48, 24],
	"cast_elephant": [128, 128, 6, 64, 64, 24],
	"cast_soldier": [160, 160, 8, 80, 144, 24],
	"cast_truck": [192, 192, 10, 96, 168, 24],
	# Hits and hurts (피격_작업지시서.md). hit_ strips start where the dash meets the enemy and point along the blow
	# (hit_block: back off the shield). hurt_bonk points where the blow throws the hero. hurt_parts and heart_break
	# only mirror.
	"hit_pop": [160, 128, 6, 48, 64, 24],
	"hit_big": [224, 160, 8, 64, 80, 24],
	"hit_block": [160, 128, 6, 48, 64, 24],
	"hit_boss": [256, 192, 8, 72, 96, 24],
	"hurt_bonk": [192, 192, 6, 96, 96, 24],
	"hurt_parts": [224, 192, 8, 112, 112, 24],
	"heart_break": [128, 128, 8, 64, 100, 24],
}
## The heroes' middle, where cast_robot and cast_elephant sit: this far above the feet at the starting size.
const CAST_MIDDLE := 30.0
const SKILL_PAD := 6
var skill_sheets := {}


func skill_sheet(id: String) -> Texture2D:
	if not skill_sheets.has(id):
		var path := "res://art/vfx/skill/%s.webp" % id
		# On the web these come in more.pck: a sheet asked for before it is there is looked for again next time
		# (the code stand-ins draw meanwhile), not kept missing for the rest of the session.
		if not ResourceLoader.exists(path):
			return null
		skill_sheets[id] = load(path)
	return skill_sheets[id]


## The cell of a skill sheet t seconds in: round and round, or held on the last one.
func skill_cell(id: String, t: float, loop: bool) -> int:
	var o: Array = SKILL_ART[id]
	var f := floori(maxf(0, t) * o[5])
	return posmod(f, o[2]) if loop else mini(f, o[2] - 1)


## One cell of a skill sheet with its origin at x, y, turned by a and scaled by k (1 is the size it was made for).
func skill_piece(id: String, f: int, x: float, y: float, a := 0.0, k := 1.0) -> bool:
	var sheet := skill_sheet(id)
	if not sheet:
		return false
	var o: Array = SKILL_ART[id]
	pen.save()
	pen.translate(x, y)
	pen.rotate(a)
	pen.scale(k / 2, k / 2)
	pen.part(sheet, Rect2(f * (o[0] + 2 * SKILL_PAD) + SKILL_PAD, SKILL_PAD, o[0], o[1]), -o[3], -o[4], o[0], o[1])
	pen.restore()
	return true


## A sheet laid end to end from x, y to bx, by (its top runs along the way), w game pixels wide, with an optional
## head piece at the far end. The first taper game pixels start narrow and widen. False while the sheet is not there.
func skill_strip(id: String, head: String, x: float, y: float, bx: float, by: float, f: int, w: float, taper := 0.0) -> bool:
	var sheet := skill_sheet(id)
	if not sheet:
		return false
	var o: Array = SKILL_ART[id]
	var k: float = w * 2 / o[0]
	var d := hypot(bx - x, by - y) * 2 / k
	var left: float = f * (o[0] + 2 * SKILL_PAD) + SKILL_PAD
	var cap := skill_sheet(head) if head else null
	pen.save()
	pen.translate(x, y)
	pen.rotate(atan2(bx - x, y - by))
	pen.scale(k / 2, k / 2)
	var s := 0.0
	var end: float = d - (o[1] if cap else 0.0)
	var thin := taper * 2 / k
	while s < end - .5:
		# Inside the taper the strip goes in thin slices, each a little wider than the last.
		# Rows go on from where the last piece stopped, so the sheet still joins end to end.
		var row := fmod(s, o[1])
		var piece := minf(o[1] - row, end - s)
		if s < thin:
			piece = minf(piece, 6.0)
		var wide: float = o[0] * (lerpf(.4, 1, smoothstep(0, 1, (s + piece / 2) / thin)) if s < thin else 1.0)
		pen.part(sheet, Rect2(left, SKILL_PAD + o[1] - row - piece, o[0], piece), -wide / 2, -s - piece, wide, piece)
		s += piece
	if cap:
		var h: Array = SKILL_ART[head]
		pen.part(cap, Rect2(f % h[2] * (h[0] + 2 * SKILL_PAD) + SKILL_PAD, SKILL_PAD, h[0], h[1]), -h[0] / 2.0, -d, h[0], h[1])
	pen.restore()
	return true


## use_skill() calls this after the skill went off: the pose starts on this frame (nothing waits for it), and the
## hero turns to the first foe of the chain, the jet or the volley. Drawing only, no shared random numbers.
func cast_begin() -> void:
	var id: String = CAST[hero][1]
	cast_t = time
	cast_wait = HUG_WAIT if hero == 1 else 0.0
	cast_look = NAN
	cast_angle = 0.0 if p.x < 210 else PI
	match hero:
		3:
			for b in bombs:
				if b.kind == "link" and b.t == b.fuse and b.x == p.x and b.y == p.y:
					cast_angle = atan2(b.to.y - p.y, b.to.x - p.x)
					cast_look = b.to.x
					break
		5:
			if jet.size():
				cast_angle = jet.a
				cast_look = p.x + cos(cast_angle) * 100
		6:
			var best: Foe = null
			for e in foes:
				if e.h > 0 and (not best or span(p, e) < span(p, best)):
					best = e
			if best:
				cast_look = best.x
	if hero == 0:
		act("wave", p.x, p.y, {"r": 46.0})
	if hero == 6 and not skill_sheet("cast_soldier"):
		act("muzzle", p.x, p.y - 20, {"a": -PI / 2, "size": 1.4})


## One cell of a cast sheet at x, y, mirrored when the hero looks left.
func _cast_piece(id: String, f: int, x: float, y: float, flip: bool, k: float) -> void:
	pen.save()
	pen.translate(x, y)
	if flip:
		pen.scale(-1, 1)
	skill_piece(id, f, 0, 0, 0, k)
	pen.restore()


## Until a hero's cast_ sheet is there: a small burst that fits it, never a ring. [kind, pieces, inks, way out
## (the hero looking right, up is -PI / 2; NAN: along the skill), spread, speed, fall, height above the feet].
const CAST_BITS := {
	"duck": ["drop", 7, ["#7fd0ff", "#e6f7ff"], -PI / 2, 3.0, 130.0, 520.0, 20.0],
	"bear": ["drop", 5, ["#ffb35c", "#fff9ea"], -PI / 2, 2.2, 90.0, 420.0, 24.0],
	"plane": ["puff", 4, ["#fff9ea", "#ffd9cf"], PI, 1.2, 70.0, 0.0, 30.0],
	"robot": ["chip", 6, ["#8fb8ff", "#ffffff"], NAN, 1.1, 190.0, 0.0, 30.0],
	"dino": ["chip", 7, ["#c9a06b", "#9fe36b"], -PI / 2, 2.6, 120.0, 560.0, 2.0],
	"elephant": ["drop", 6, ["#5fc4ff", "#d9f4ff"], NAN, .6, 210.0, 160.0, 30.0],
	"soldier": ["puff", 4, ["#fff9ea", "#e8dccb"], -PI / 2, 1.3, 55.0, -60.0, 58.0],
	"truck": ["block", 5, ["#ffd45c", "#7fd0ff", "#ff8f7e", "#9be07a"], -PI / 2 - .7, 1.1, 140.0, 620.0, 34.0]}
const CAST_BITS_TIME := .42


## One piece of a cast burst: a water or honey drop, a block chip, a puff of smoke or a little block.
func _bit(kind: String, x: float, y: float, s: float, ink: String, i: int) -> void:
	match kind:
		"drop":
			pen.disc(x, y, s, ink)
			pen.disc(x - s * .3, y - s * .3, s * .38, "#ffffffb0")
		"chip":
			pen.save()
			pen.translate(x, y)
			pen.rotate(i * 1.3 + s)
			pen.rect(-s, -s * .5, 2 * s, 2 * s, Color(ink).darkened(.3))
			pen.rect(-s, -s, 2 * s, 2 * s, ink)
			pen.restore()
		"puff":
			pen.disc(x, y + s * .25, s, Color(ink).darkened(.12))
			pen.disc(x, y, s, ink)
		"block":
			var dark: String = PILE_INK[i % PILE_INK.size()][1]
			block(x, y, s * 2, ink, dark)


## A small carrot: an orange point down and two green leaves, tipped by turn.
func _carrot(x: float, y: float, s: float, turn: float) -> void:
	pen.save()
	pen.translate(x, y)
	pen.rotate(turn)
	pen.convex(PackedVector2Array([Vector2(-s * .75, -s * .55), Vector2(s * .75, -s * .55), Vector2(s * .12, s * 1.5), Vector2(-s * .12, s * 1.5)]), "#d9772a")
	pen.convex(PackedVector2Array([Vector2(-s * .75, -s * .7), Vector2(s * .7, -s * .7), Vector2(s * .1, s * 1.2), Vector2(-s * .2, s * 1.2)]), "#ff9a3c")
	pen.oval(-s * .3, -s * .2, s * .18, s * .4, "#ffd29a")
	pen.oval(-s * .3, -s * 1.15, s * .22, s * .55, "#4fb85a")
	pen.oval(s * .3, -s * 1.15, s * .22, s * .55, "#6fd46a")
	pen.restore()


## The burst of a cast without its sheet, age seconds after the hit, from the hero's feet at x, y.
func _cast_bits(id: String, age: float, x: float, y: float, flip: bool, k: float) -> void:
	var o: Array = CAST_BITS[id]
	var u := age / CAST_BITS_TIME
	var n: int = o[1]
	var along := is_nan(o[3])
	var way: float = cast_angle if along else (PI - o[3] if flip else o[3])
	var from := Vector2(x, y - o[7] * k)
	if along:
		# Along the skill the burst leaves the hero's middle a little way out, clear of its face.
		from += Vector2(cos(way), sin(way)) * 16 * k
	for i in n:
		var side := i / maxf(1, n - 1.0) - .5
		if o[4] > 2.5:
			# A wide burst goes out both sides and leaves the middle, over the face, empty.
			side = signf(side - .01) * (.18 + .64 * absf(side))
		var a: float = way + side * o[4] + (spot(i + n) - .5) * .25
		var v: float = o[5] * (.7 + .3 * spot(i * 5 + 1)) * k
		# Each piece starts a little way out along its own line, so none sits on the hero's face.
		var at := from + Vector2(cos(a), sin(a)) * ((20.0 if o[0] == "puff" else 12.0) * k + v * age) + Vector2(0, .5 * o[6] * age * age * k)
		var s: float = (3.6 if o[0] != "puff" else 5.5 + 5 * u) * k * (1 - u * .8)
		_bit(o[0], at.x, at.y, s, o[2][i % o[2].size()], i)


## Cast art round the hero, drawn just after it so whatever stands in front still covers it: the armed duck's drops
## and plane's bombs while it waits, the drops falling where the armed dash starts, and the cast burst.
## Mirrored when the hero looks left. cast_robot and cast_elephant turn to the skill instead (mirrored first when
## that is to the left, so their light stays on top). Without their sheets the pen draws small stand-ins, no rings.
func hero_cast_art(flip: bool) -> void:
	if hp <= 0 or demise.size():
		return
	var id: String = CAST[hero][1]
	var k := hero_size() / 77.0
	var x := p.x
	var y := p.y - 7 + hero_size() * FOOT_LINE
	pen.save()
	pen.alpha = .35 if drag else 1.0
	if armed and not dash and (hero == 0 or hero == 2):
		var loop := "armed_" + id
		if skill_sheet(loop):
			_cast_piece(loop, skill_cell(loop, time - cast_t, true), x, y, flip, k)
		else:
			# Two drops under the duck's wings, two little bombs under the plane's.
			for side in [-1, 1]:
				var bob := 2.0 * sin(time * 7 + side)
				var bx: float = x + side * (19 if hero == 0 else 17) * k
				var by := y - (20 if hero == 0 else 14) * k + bob
				if hero == 0:
					_bit("drop", bx, by, 4.2 * k, SKILL_INK[0], 0)
				else:
					vfx("bomb", bx, by, time, 0, .42 * k)
	if armed and not dash and hero == 9:
		# Two little carrots hopping beside the bunny while its next dash is armed, like the duck's drops.
		for side in [-1, 1]:
			var hop := absf(sin(time * 6 + side * .8)) * 6 * k
			_carrot(x + side * 22 * k, y - 18 * k - hop, 6.5 * k, side * .35)
	if hero == 0 and fly_armed:
		var age := time - fly_from
		var o: Array = SKILL_ART["drop_duck"]
		var fy := fly_at.y - 7 + hero_size() * FOOT_LINE
		if skill_sheet("drop_duck"):
			if age >= 0 and age < o[2] / float(o[5]):
				_cast_piece("drop_duck", skill_cell("drop_duck", age, false), fly_at.x, fy, fly_left, k)
		elif age >= 0 and age < .3:
			# The two drops fall where the dash began and go flat.
			for side in [-1, 1]:
				var u := age / .3
				var drop := minf(1, u * 1.6)
				var s := 4.2 * k * (1 - maxf(0, u - .62) * 2)
				pen.save()
				pen.translate(fly_at.x + side * 19 * k, fy - 20 * k * (1 - drop * drop))
				pen.scale(1 + (.8 if drop >= 1 else 0.0), 1 - (.6 if drop >= 1 else 0.0))
				_bit("drop", 0, 0, s, SKILL_INK[0], 0)
				pen.restore()
	var burst := "cast_" + id
	var age := time - cast_t - cast_wait
	if skill_sheet(burst):
		if age >= 0 and age < SKILL_ART[burst][2] / float(SKILL_ART[burst][5]):
			var f := skill_cell(burst, age, false)
			if hero == 3 or hero == 5:
				turned_piece(burst, f, x, y - CAST_MIDDLE * k, cast_angle, k)
			else:
				_cast_piece(burst, f, x, y, flip, k)
	elif age >= 0 and age < CAST_BITS_TIME and CAST_BITS.has(id) and time - cast_t < 2:
		_cast_bits(id, age, x, y, flip, k)
	pen.restore()


## One cell of a sheet pointed along a: the cell's right is the way. Toward the left it is mirrored first and turned
## less than a half turn, so its top and its light stay up.
func turned_piece(id: String, f: int, x: float, y: float, a: float, k := 1.0) -> void:
	pen.save()
	pen.translate(x, y)
	if cos(a) < 0:
		pen.rotate(a - PI)
		pen.scale(-1, 1)
	else:
		pen.rotate(a)
	skill_piece(id, f, 0, 0, 0, k)
	pen.restore()


const HURT_SIDE := 14.0


## hurt() calls this when a heart is lost: the blow throws the hero away from src (or along angle). Drawing only.
func hurt_burst(src: Pt, angle: float) -> void:
	# -99 is combat.gd NONE: no angle given, so the blow came from src.
	var a := angle if angle != -99.0 else atan2(p.y - src.y, p.x - src.x) if src and span(p, src) > 1 else PI / 2
	if hurts.size() >= 4:
		hurts.pop_front()
	# On the side the blow came from, HURT_SIDE from the middle, so the face stays clear.
	var k := hero_size() / 77.0
	hurts.append({"x": p.x - cos(a) * HURT_SIDE * k, "y": p.y - 7 + hero_size() * FOOT_LINE - (CAST_MIDDLE + sin(a) * HURT_SIDE) * k, "a": a, "t": ui_time})


## The hurt strips on the side of the hero where the blow landed: a bonk along the blow and toy bits thrown off.
## Until they are there the white and red flash, the red bits and the split heart do the job.
func hurt_art() -> void:
	for o in hurts:
		var age: float = ui_time - o.t
		var k := hero_size() / 77.0
		pen.save()
		pen.alpha = .3 if drag else 1.0
		if skill_sheet("hurt_parts") and age < 8 / 24.0:
			pen.translate(o.x, o.y)
			if cos(o.a) < 0:
				pen.scale(-1, 1)
			skill_piece("hurt_parts", skill_cell("hurt_parts", age, false), 0, 0, 0, k)
			pen.restore()
			pen.save()
			pen.alpha = .3 if drag else 1.0
		if skill_sheet("hurt_bonk") and age < 6 / 24.0:
			turned_piece("hurt_bonk", skill_cell("hurt_bonk", age, false), o.x, o.y, o.a, k)
		pen.restore()


## The later heroes' skills on the field: frozen foes in ice, the punch fan, the turtle's shell, the carousel.
func _draw_new_skills() -> void:
	var dim := .35 if drag else 1.0
	for e in foes:
		if e.h > 0 and e.chill > 0:
			pen.alpha = dim * minf(1, e.chill * 4)
			var s := e.r * 1.2
			pen.box(e.x - s, e.y - s * 1.45, s * 2, s * 2, 8, "#bfeaff55", "#e8f8ff", 2)
			pen.line(e.x - s * .6, e.y - s * 1.05, e.x - s * .1, e.y - s * 1.3, "#ffffffcc", 3)
			pen.line(e.x + s * .35, e.y + s * .2, e.x + s * .6, e.y + s * .05, "#ffffff99", 2)
	if fan_fx.size() and time >= fan_fx.t and time - fan_fx.t < .35:
		var k: float = (time - fan_fx.t) / .35
		var x: float = fan_fx.x
		var y: float = fan_fx.y
		var long := FAN_LONG * minf(1, k * 3)
		pen.alpha = dim * (1 - k * k)
		var pts := PackedVector2Array([Vector2(x, y)])
		for i in 9:
			var a: float = fan_fx.a - FAN_HALF + 2 * FAN_HALF * i / 8.0
			pts.append(Vector2(x + cos(a) * long, y + sin(a) * long))
		pen.convex(pts, Color(SKILL_INK[11], .32))
		for i in 3:
			var a: float = fan_fx.a + (i - 1) * FAN_HALF * .6
			pen.line(x + cos(a) * long * .3, y + sin(a) * long * .3, x + cos(a) * long, y + sin(a) * long, "#fff3e0", 5 * (1 - k) + 1)
	if hp <= 0:
		return
	if shell_t > 0:
		# A see-through shell over the hero: a soft green body and seven hex plates, no outline. It pops up when cast
		# and shivers in its last second before it bursts into plates (shell_bits).
		var grow := clampf((SHELL_TIME - shell_t) / .25, 0, 1)
		grow = grow * grow * (3 - 2 * grow)
		var end := clampf(1 - shell_t / 1.2, 0, 1)
		var r := SHELL_R * (.6 + .4 * grow) * (1 + .025 * sin(ui_time * 5))
		var c := Color(SKILL_INK[10])
		var cy := p.y - 8
		pen.alpha = dim * minf(1, shell_t * 2) * (1 - .35 * end * (.5 + .5 * sin(ui_time * 30)))
		pen.glow(p.x, cy, r * 1.3, Color("#f2fff6", .55))
		var plates := [Vector2(0, -.08)]
		for j in 6:
			var a := j * TAU / 6 + PI / 6
			plates.append(Vector2(cos(a) * .55, sin(a) * .55 * .8 - .08))
		for j in plates.size():
			var v: Vector2 = plates[j]
			var shake := Vector2(sin(ui_time * 37 + j * 2.3), cos(ui_time * 41 + j * 1.7)) * 2.5 * end
			var q := Vector2(p.x, cy) + v * r + shake
			var s := r * (.3 if j == 0 else .27)
			hex(q.x, q.y + s * .1, s, 0, Color("#3f9a6c", .42), .8)
			hex(q.x, q.y - s * .04, s * .86, 0, Color(c.lightened(.35), .5), .8)
			hex(q.x - s * .12, q.y - s * .2, s * .4, 0, Color(1, 1, 1, .35), .8)
		# The light on its top, off to one side like on the toys.
		pen.oval(p.x - r * .32, cy - r * .5, r * .2, r * .09, Color(1, 1, 1, .4))
	if ride_t > 0:
		pen.alpha = dim * minf(1, ride_t * 3)
		var back := -signf(RIDE_TURN)
		for k in RIDE_PONIES:
			# A short dotted trail of hoof prints behind each pony instead of the old circle.
			for j in range(1, 5):
				var a := time * RIDE_TURN + k * TAU / RIDE_PONIES + back * j * .2
				pen.save()
				pen.alpha *= .8 * (1 - j / 5.0)
				pen.oval(p.x + cos(a) * RIDE_R, p.y + sin(a) * RIDE_R + 12, 3.6, 2.0, "#b98a3c")
				pen.restore()
		for k in RIDE_PONIES:
			var q := ride_spot(k)
			var bob := sin(time * 9 + k * 2.1) * 4
			pen.oval(q.x, q.y + 12, 13, 4, "#10282366")
			pen.line(q.x, q.y - 40, q.x, q.y + 8, "#f2d38a", 3)
			face_picture(CAST[hero][1], q.x - 19, q.y - 30 + bob, 38, 38)


## Hero skills on the field: bombs on their fuse, blocks falling, the bear's closing pull, the golem's links and the
## elephant's jet. No shared random numbers.
func draw_skill() -> void:
	pen.save()
	for b in bombs:
		var k := clampf(1 - b.t / maxf(.01, b.fuse), 0, 1)
		var age := b.fuse - b.t
		pen.alpha = .35 if drag else 1.0
		match b.kind:
			"bomb":
				# A puff of air where the bomb leaves the plane.
				if age < SKILL_ART.puff_plane[2] / float(SKILL_ART.puff_plane[5]):
					skill_piece("puff_plane", skill_cell("puff_plane", age, false), b.x, b.y)
				pen.oval(b.x, b.y + 7, 11, 4, "#10282366")
				vfx("bomb", b.x, b.y + 4, age, 0, .8)
			"block":
				var fall := k * k
				var y := b.y - 170 * (1 - fall)
				pen.oval(b.x, b.y + 12, 10 + 10 * k, 3 + 3 * k, "#10282366")
				var ink: Array = PILE_INK[int(absf(b.x)) % PILE_INK.size()]
				block(b.x, y, 24, ink[0], ink[1])
			"slam":
				var r := lerpf(HUG_R, b.r * .55, k)
				if not skill_piece("skill_pull", skill_cell("skill_pull", age, true), b.x, b.y, 0, r / 48.0):
					# Honey drops drawn in from the reach, no ring.
					for j in 6:
						var a := j * TAU / 6 + .3 + spot(j * 3) * .7
						var d := r * (.8 + .2 * spot(j))
						pen.disc(b.x + cos(a) * d, b.y + sin(a) * d * .8, 5, SKILL_INK[1])
						pen.disc(b.x + cos(a) * d - 1.5, b.y + sin(a) * d * .8 - 1.5, 1.8, "#fff9ea")
			"link":
				pen.alpha *= minf(1, b.t / .12)
				if not skill_strip("skill_bolt", "", b.x, b.y, b.to.x, b.to.y, skill_cell("skill_bolt", age, true), 24):
					var m := Vector2((b.x + b.to.x) / 2 + 12, (b.y + b.to.y) / 2 - 12)
					for w in [8, 3]:
						pen.line(b.x, b.y, m.x, m.y, "#70adff99" if w == 8 else WHITE, w)
						pen.line(m.x, m.y, b.to.x, b.to.y, "#70adff99" if w == 8 else WHITE, w)
			"quake":
				skill_piece("skill_quake", skill_cell("skill_quake", age, false), b.x, b.y, 0, b.r / 48.0)
			"doll":
				# A small doll hops from where the hero stood onto its foe.
				var to := Vector2(b.foe.x, b.foe.y) if b.foe and b.foe.h > 0 else Vector2(b.x, b.y)
				var at := Vector2(b.to.x, b.to.y).lerp(to, k)
				var up := 70.0 * 4 * k * (1 - k)
				pen.oval(at.x, at.y + 10, 10, 4, "#10282366")
				face_picture(CAST[hero][1], at.x - 17, at.y - 30 - up, 34, 34)
	if jet.size() and time >= jet.t and time - jet.t < .45:
		var k: float = (time - jet.t) / .45
		var a: float = jet.a
		var x: float = jet.x
		var y: float = jet.y
		var long := JET_LONG * minf(1, k * 4)
		pen.alpha = (.35 if drag else 1.0) * (1 - k * k)
		if not skill_strip("skill_jet", "skill_jet_end", x, y, x + cos(a) * long, y + sin(a) * long, skill_cell("skill_jet", time - jet.t, true), JET_HALF * 2, 28):
			pen.line(x, y, x + cos(a) * long, y + sin(a) * long, Color(SKILL_INK[5], .5), JET_HALF * 2 * (1 - .4 * k))
			pen.line(x, y, x + cos(a) * long, y + sin(a) * long, "#d9f4ff", 10 * (1 - k) + 2)
	_draw_new_skills()
	pen.restore()


const FEVER_TRAIL := 99


# Fever (combat.gd start_fever): a soft rainbow glow and sheen on the hero, the sparkles it sheds, a rainbow trail,
# a short banner and a bar of the time left. Drawing only: colours come from the clock and each sparkle's number,
# nothing from rnd, and every piece is a few flat shapes or the glow texture already in use.

## A soft rainbow colour, k in turns round the wheel.
func fever_ink(k: float, s := .55) -> Color:
	return Color.from_hsv(fposmod(k, 1.0), s, 1.0)


## 1 while a fever runs, blinking in its last FEVER_WARN seconds, 0 without one.
func fever_lit() -> float:
	if fever <= 0:
		return 0.0
	if fever > FEVER_WARN:
		return 1.0
	return 1.0 if fposmod(fever, .2) > .08 else .22


## The colours the hero steps through in a fever, our own bright set once round the wheel, and how many steps a
## second: quick while it runs, slower in its last FEVER_WARN seconds, where every other step is left out.
const FEVER_STEPS := ["#ff5f7e", "#ff9a3d", "#ffd93b", "#72e06a", "#3fd6e6", "#5c8dff", "#b46cff", "#ff6fd1"]
const FEVER_RATE := 11.0
const FEVER_RATE_END := 5.0


## Where the hero is in its colour steps: the step (whole part) and how far into it (fraction).
func fever_beat() -> float:
	return ui_time * (FEVER_RATE_END if fever <= FEVER_WARN else FEVER_RATE)


## The hero's colour this moment and how strongly it covers the sprite; 0 between the blinks of the last second.
func fever_tint() -> Array:
	if fever <= 0:
		return [WHITE, 0.0]
	var s := fever_beat()
	var i := floori(s)
	var a := .6
	if fever <= FEVER_WARN:
		a = 0.0 if i % 2 else .6 * (.55 + .45 * fever / FEVER_WARN)
	return [FEVER_STEPS[posmod(i, FEVER_STEPS.size())], a]


## Behind the hero: one soft glow in its colour of the moment (no ring).
func fever_glow() -> void:
	var tint := fever_tint()
	if tint[1] > 0:
		pen.glow(p.x, p.y - 16, 64, fade(tint[0], .5))


## Over the hero, in its own transform: the sprite itself takes the colour of the step, with a white pop as each
## step comes in. Two more draws of the hero, nothing over the screen.
func fever_sheen() -> void:
	var tint := fever_tint()
	if tint[1] <= 0:
		return
	shade_hero(tint[0], tint[1], hero_size())
	var into := fever_beat() - floorf(fever_beat())
	if into < .4:
		shade_hero(WHITE, .32 * (1 - into / .4), hero_size())


## The sparkles the hero sheds: four-pointed glints that grow, drift up and shrink.
func fever_art() -> void:
	if drag:
		return
	for o in fever_sparks:
		var u: float = o.t / .55
		var r: float = (8.0 + o.k % 3 * 2.5) * sin(u * PI)
		glint(o.x, o.y, r, Color(FEVER_STEPS[posmod(o.k * 3, FEVER_STEPS.size())]))
		glint(o.x, o.y, r * .45, Color(1, 1, 1, .9))


## "피버 타임!" in letters of their own colours, outlined like a sticker, popping in at the start.
func fever_banner() -> void:
	var u := time - fever_from
	# Only over the fight: a fever lit by the last kill of a wave would sit on the rest's wave banner.
	if fever <= 0 or u > 1.3 or drag or mode != "play":
		return
	var pop := clampf(u / .2, 0, 1)
	var s := 1.55 - .55 * (1 - (1 - pop) ** 3) + .05 * sin(u * 18) * (1 - pop)
	pen.save()
	pen.alpha = clampf((1.3 - u) / .3, 0, 1)
	pen.translate(210, 330)
	pen.scale(s, s)
	pen.rotate(-.05)
	# Drawn letter by letter, so the words are looked up whole first (src/words.gd); a longer one is drawn smaller.
	var t := Words.say("피버 타임!")
	var big := minf(44.0, 44.0 * 360.0 / maxf(1.0, pen.measure(t, 44.0)))
	var x := -pen.measure(t, big) / 2
	for i in t.length():
		var c := t[i]
		var w := pen.measure(c, big)
		if c != " ":
			var cx := x + w / 2
			pen.text(c, cx, 4, big, "#4a2418")
			for k in 8:
				var v := Vector2.from_angle(k * PI / 4) * 3.2
				pen.text(c, cx + v.x, v.y, big, "#4a2418")
			pen.text(c, cx, 0, big, fever_ink(i * .14 + ui_time * .5, .45))
		x += w
	var line := "무적   점수 2배"
	for k in 8:
		var v := Vector2.from_angle(k * PI / 4) * 2.2
		pen.text(line, v.x, 40 + v.y, 17, "#4a2418")
	pen.text(line, 0, 40, 17, CREAM)
	pen.restore()


## The edges of the field in a fever: a soft vignette (the low-heart one's shape, in white, tinted) whose colour
## drifts slowly round the wheel, with the two sides a third of the wheel apart. It breathes, and in the last
## second it fades instead of flashing: a large area changing colour fast is hard on the eyes.
var fever_edge_tex: GradientTexture2D


func fever_edge() -> void:
	if fever <= 0 or drag:
		return
	if not fever_edge_tex:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0, .5, .76, 1])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, .45), Color(1, 1, 1, .95)])
		fever_edge_tex = GradientTexture2D.new()
		fever_edge_tex.gradient = ramp
		fever_edge_tex.fill = GradientTexture2D.FILL_RADIAL
		fever_edge_tex.fill_from = Vector2(.5, .5)
		fever_edge_tex.fill_to = Vector2(.5 + 74 / 105.0, .5)
		fever_edge_tex.width = 105
		fever_edge_tex.height = 182
	var k := (.82 + .18 * sin(ui_time * 5)) * clampf(fever / FEVER_WARN, 0, 1)
	var h := ui_time * .35
	pen.picture(fever_edge_tex, 0, 92, W, H - 92, Color(fever_ink(h, .6), .62 * k))
	var l := Color(fever_ink(h + .33, .6), .5 * k)
	var r := Color(fever_ink(h + .66, .6), .5 * k)
	pen.side_fade(0, 92, 40, H - 92, l, Color(l, 0))
	pen.side_fade(W - 40, 92, 40, H - 92, Color(r, 0), r)


## The bar that takes the combo's place: what is left of the fever, in rainbow pieces, blinking at the end.
func fever_bar() -> void:
	var lit := fever_lit()
	# It pops from its right end, which stays clear of the skill button (x 335), and grows to the left only.
	var s := 1.0 if drag else 1 + .08 * maxf(0, 1 - (time - fever_from) / .3)
	pen.save()
	pen.translate(334, 749)
	pen.scale(s, s)
	pen.translate(-150, 0)
	pen.box(-150, -29, 300, 58, 13, "#102823f5")
	pen.text("피버 타임", -132, -3, 25, fever_ink(ui_time * .5, .45), "left")
	pen.text("점수 2배", 132, -3, 15, ICE, "right")
	pen.box(-132, 13, 264, 8, 4, "#3b5348")
	var left := 264 * clampf(fever / FEVER_TIME, 0, 1)
	pen.save()
	pen.alpha = lit
	# A rounded strip, then square pieces of the wheel inside its round ends.
	pen.box(-132, 13, left, 8, 4, fever_ink(-ui_time * .4, .5))
	var x := 4.0
	var i := 1
	while x < left - 4:
		pen.rect(-132 + x, 13, minf(22.0, left - 4 - x), 8, fever_ink(i * .083 - ui_time * .4, .5))
		x += 22
		i += 1
	pen.restore()
	pen.restore()


# Bumper feel: springs, knocks, rolling toys, star bursts, damage bursts and a capped shake. Drawing and sound only:
# nothing here moves a live toy in the fight, reads the shared random numbers or holds time. The springs run on
# the frame's time (step_springs), so they also play while the field holds after a hit, and stop while aiming.

## The hero's squash spring (rad/s, damping ratio): about three wobbles, still in about .35 s.
const HERO_SPRING := 28.0
const HERO_DAMP := .26
## A struck toy springs off its spot along the blow and back, squashes and tips a little.
const JOLT_SPRING := 16.0
const JOLT_DAMP := .34
const JOLT_PUSH := 40.0
const JOLT_MAX := 30.0
const JOLT_TURN := 5.5
## Share of the knock shown on the contact frame itself.
const JOLT_START := .35
## How long the big smack star sits on the contact point (no time is held for it).
const SMACK_TIME := .09
## Knocked-out toys roll further than before and bounce off the rail.
const ROLL_LIFE := .5
const ROLL_DRAG := 3.6
const ROLL_KEEP := .62
## A rolling toy knocks at most this many live toys, and each of those nudges one neighbour: a bounded chain.
const ROLL_KNOCKS := 3
const BURST_MAX := 8
const DENT_MAX := 6
const DENT_LIFE := .62
## Strongest screen shake from the bumper feel, in pixels either way.
const SHAKE_CAP := 6.0

var hero_k := 0.0
var hero_kv := 0.0
## Foe > {x, y, vx, vy offset spring; k, kv squash spring; dir; a, av tip spring}
var jolts := {}
## Corpse > the live toys it has knocked.
var rolled := {}
var bursts: Array[Dictionary] = []
var dents: Array[Dictionary] = []
var quake := 0.0
## Life of the multi-hit toys at the start of the frame, so a hit can show what it took.
var seen_h := {}


## One step of a damped spring: [value, speed].
static func spring(x: float, v: float, w: float, z: float, dt: float) -> Array:
	v += (-w * w * x - 2 * z * w * v) * dt
	return [x + v * dt, v]


func step_springs(dt: float) -> void:
	if dt <= 0:
		return
	var left := dt
	while left > 0:
		var q := minf(left, 1 / 120.0)
		left -= q
		var h := spring(hero_k, hero_kv, HERO_SPRING, HERO_DAMP, q)
		hero_k = h[0]
		hero_kv = h[1]
		for e in jolts:
			var j: Dictionary = jolts[e]
			var sx := spring(j.x, j.vx, JOLT_SPRING, JOLT_DAMP, q)
			var sy := spring(j.y, j.vy, JOLT_SPRING, JOLT_DAMP, q)
			var sk := spring(j.k, j.kv, 30.0, .3, q)
			var sa := spring(j.a, j.av, 17.0, .3, q)
			j.x = sx[0]
			j.vx = sx[1]
			j.y = sy[0]
			j.vy = sy[1]
			j.k = sk[0]
			j.kv = sk[1]
			j.a = sa[0]
			j.av = sa[1]
	if absf(hero_k) + absf(hero_kv) * .02 < .002:
		hero_k = 0
		hero_kv = 0
	for e: Foe in jolts.keys():
		var j: Dictionary = jolts[e]
		j.age += dt
		# Never further than JOLT_MAX, and the drawn toy stays inside the rail and off the pillars.
		var off := Vector2(j.x, j.y).limit_length(JOLT_MAX)
		var q := keep(Pt.new(e.x + off.x, e.y + off.y), body_pad(e, 6))
		j.x = q.x - e.x
		j.y = q.y - e.y
		var still: float = absf(j.x) + absf(j.y) + absf(j.k) * 40 + absf(j.a) * 40 + (absf(j.vx) + absf(j.vy)) * .02
		if e.h <= 0 or j.age > 1.5 or j.age > .1 and still < .15:
			jolts.erase(e)
	for o in flexes:
		o.age += dt
	flexes = flexes.filter(func(o: Dictionary) -> bool: return o.age < FLEX_LIFE)
	for o in bursts:
		o.age += dt
	bursts = bursts.filter(func(o: Dictionary) -> bool: return o.age < o.life)
	for o in dents:
		o.age += dt
	dents = dents.filter(func(o: Dictionary) -> bool: return o.age < DENT_LIFE)
	step_shout(dt)
	quake = maxf(0, quake * exp(-dt * 16) - dt * 2)
	var life := {}
	for e in foes:
		if e.full > 1 and e.h > 0:
			life[e] = e.h
	seen_h = life


func reset_springs() -> void:
	hero_k = 0
	hero_kv = 0
	jolts.clear()
	rolled.clear()
	bursts.clear()
	dents.clear()
	flexes.clear()
	quake = 0
	seen_h = {}
	shout = {}


## Shakes the view by up to a pixels, never past SHAKE_CAP.
func quake_add(a: float) -> void:
	if not calm_view:
		quake = minf(SHAKE_CAP, maxf(quake, a))


## This frame's shake offset, from the frame's own clock (never the shared random numbers).
func quake_offset() -> Vector2:
	if quake <= .05 or calm_view:
		return Vector2.ZERO
	return (Vector2(spot(ui_time * 61.3) - .5, spot(ui_time * 47.9 + 3.1) - .5) * 2 * quake).limit_length(quake)


## Knocks a live toy along dir: it springs off its spot, squashes flat against the blow and tips. Heavy toys
## (bosses, minis, guards) move less.
func jolt(e: Foe, dir: Vector2, power: float) -> void:
	if e == null or e.h <= 0:
		return
	var mass := clampf(e.r / 19.0, 1, 3) * (2.2 if e.type == 4 or e.guard or e.mini else 1.0)
	var j: Dictionary = jolts.get(e, {"x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "k": 0.0, "kv": 0.0, "dir": 0.0, "a": 0.0, "av": 0.0, "age": 0.0})
	var v := JOLT_PUSH * power / mass * JOLT_SPRING * 1.7
	# With no hit stop the toy must already be off its spot on the contact frame: a third of the knock at once.
	j.x += dir.x * JOLT_PUSH * power / mass * JOLT_START
	j.y += dir.y * JOLT_PUSH * power / mass * JOLT_START
	j.vx += dir.x * v
	j.vy += dir.y * v
	j.k = clampf(.3 * power / sqrt(mass), 0, .38)
	j.kv = 0
	j.dir = dir.angle()
	j.av += (1.0 if dir.x >= 0 else -1.0) * JOLT_TURN * power / mass
	j.age = 0
	jolts[e] = j


## [x, y, squash, its angle, tip] of a knocked toy, or [] when it stands still.
func jolt_of(e: Foe) -> Array:
	if not jolts.has(e):
		return []
	var j: Dictionary = jolts[e]
	return [j.x, j.y, clampf(j.k, -.3, .38), j.dir, clampf(j.a, -.45, .45)]


## The hero's blow on a toy: the struck toy jolts (or rolls away when it falls, combat.gd makes the corpse),
## stars fly from the contact sized to the blow, a damage number bursts on a multi-hit toy, and the view shakes.
func _smack(e: Foe, x: float, y: float, a: float, n: int, dead: bool, boss: bool) -> void:
	var s := clampf(.5 + .1 * mini(n, 6) + (.35 if dead else 0.0) + (.3 if boss else 0.0), .4, 1.5)
	var dir := Vector2.from_angle(a)
	if e and not dead:
		jolt(e, dir, s)
	star_burst(x, y, a + PI, 4 + mini(n, 5) + (3 if dead else 0) + (3 if boss else 0), s, "star", PI)
	quake_add(minf(SHAKE_CAP, 1.4 + .45 * mini(n, 6) + (1.2 if dead else 0.0) + (2.2 if boss else 0.0)))
	if e and e.full > 1:
		var took: int = int(seen_h.get(e, e.full)) - maxi(e.h, 0)
		if took > 0:
			dent(e, took, dead or boss)
			seen_h[e] = maxi(e.h, 0)


## A wall or shield bounce: the rail flexes where the hero hit it, chips puff off it and the hero bursts back.
func _rebound(x: float, y: float, nx: float, ny: float, s: float, kind: String) -> void:
	if kind == "shield":
		star_burst(x, y, atan2(ny, nx), 5 + roundi(s * 3), s, "block", 2.4)
		var e: Foe = dash.history[-1].foe if dash and dash.history.size() else null
		if e:
			jolt(e, Vector2(-nx, -ny), s * .55)
		quake_add(1.6 + s)
		return
	flex_at(x, y, nx, ny, 6 + 4 * s)
	star_burst(x, y, atan2(ny, nx), 3 + roundi(s * 3), s * .8, "chip", 2.6)
	quake_add(.8 + .8 * s)


## Bows the rail out at this spot (toys.gd draws it).
func flex_at(x: float, y: float, nx: float, ny: float, power: float) -> void:
	if flexes.size() >= 3:
		flexes.pop_front()
	flexes.append({"x": x, "y": y, "nx": nx, "ny": ny, "age": 0.0, "power": power})


## A rolling knocked-out toy that hits the rail bounces off it (a little slower) and the rail flexes.
func _roll_bounce(o: Corpse, moved: Vector2) -> void:
	if moved.length() < .5:
		return
	var n := moved.normalized()
	var v := Vector2(o.vx, o.vy)
	var into := v.dot(n)
	if into >= -40:
		return
	v = (v - 2 * into * n) * ROLL_KEEP
	o.vx = v.x
	o.vy = v.y
	var s := clampf(-into / 500.0, .3, 1.0)
	var at := Vector2(o.e.x, o.e.y) - n * o.e.r
	flex_at(at.x, at.y, n.x, n.y, 3 + 3 * s)
	star_burst(at.x, at.y, n.angle(), 3 + roundi(s * 2), s * .7, "chip", 2.6)
	clack_sound(s, at.x, 0)


## A rolling knocked-out toy that runs into a live one knocks it like a billiard ball: the live one takes the part
## of the roll along the line between them and jolts (it does not move in the fight and takes no damage), the
## rolling one keeps the rest and turns off. Each struck toy nudges one close neighbour, more gently.
func _billiard(o: Corpse) -> void:
	var v := Vector2(o.vx, o.vy)
	if v.length() < 90:
		return
	var hit: Array = rolled.get(o, [])
	if hit.size() >= ROLL_KNOCKS:
		return
	for f in foes:
		if f.h <= 0 or hit.has(f):
			continue
		var d := Vector2(f.x - o.e.x, f.y - o.e.y)
		var reach := f.r + o.e.r * .8
		if d.length_squared() > reach * reach:
			continue
		var n := d.normalized() if d.length() > .5 else v.normalized()
		var along := v.dot(n)
		if along <= 0:
			continue
		var s := clampf(along / 420.0, .6, 1.2)
		jolt(f, n, s)
		v -= n * along * .8
		o.vx = v.x
		o.vy = v.y
		hit.append(f)
		var at := Vector2(o.e.x, o.e.y) + n * o.e.r
		star_burst(at.x, at.y, n.angle(), 3 + roundi(s * 3), s, "clack", PI)
		clack_sound(s, at.x, hit.size())
		quake_add(1 + 1.2 * s)
		for g in foes:
			if g != f and g.h > 0 and not hit.has(g) and Vector2(g.x - f.x, g.y - f.y).length() < g.r + f.r + 8:
				jolt(g, Vector2(g.x - f.x, g.y - f.y).normalized(), s * .45)
				hit.append(g)
				break
		rolled[o] = hit
		return


## A burst of n little stars (or rail chips, shield blocks, clack sparks) from x, y, fanned over spread radians
## around angle, flying further and bigger with s. From spot(), never the shared random numbers.
func star_burst(x: float, y: float, angle: float, n: int, s: float, kind: String, spread: float) -> void:
	bump_seed = (bump_seed + 17) % 997
	if bursts.size() >= BURST_MAX:
		bursts.pop_front()
	bursts.append({"x": x, "y": y, "a": angle, "n": clampi(n, 3, 7), "s": s, "kind": kind, "spread": spread,
		"age": 0.0, "life": .2 + .08 * minf(s, 1.2), "seed": float(bump_seed)})


const BURST_INK := {"star": ["#ffd84f", "#fff4cf", "#ff9f43"], "chip": ["#f3e2bf", "#d6b98a", "#fff8e6"],
	"block": ["#e6f6ff", "#9fd0f0", "#ffffff"], "clack": ["#fff8e0", "#ffd166", "#ffffff"]}


func bursts_art() -> void:
	for o in bursts:
		var t: float = o.age / o.life
		# Already a third of the way out on the contact frame, so the hit reads on that frame.
		var out := .32 + .68 * (1 - pow(1 - t, 3))
		var ink: Array = BURST_INK[o.kind]
		var seed: float = o.seed
		pen.save()
		pen.alpha = (.3 if drag else 1.0) * minf(1, (1 - t) * 4)
		if o.age < SMACK_TIME and o.kind != "chip":
			# A big flat smack star on the contact point for the first few frames, sized to the blow.
			var q: float = 1 - o.age / SMACK_TIME
			var big: float = (11 + 11 * minf(o.s, 1.4)) * (.55 + .45 * q)
			star(o.x, o.y, big, o.a + PI / 5, ink[1])
			star(o.x, o.y, big * .58, o.a + PI / 5, ink[0])
		for i in o.n:
			var a: float = o.a + (spot(seed + i * 1.3) - .5) * o.spread
			var d: float = (18 + 40 * o.s) * out * (.55 + .6 * spot(seed * 3 + i))
			var lift := 9 * sin(t * PI) * spot(seed + i * 7)
			var px: float = o.x + cos(a) * d
			var py: float = o.y + sin(a) * d * .85 - lift
			var r: float = (4.5 + 4 * minf(o.s, 1.2)) * (1.15 - t * .85) * (.7 + .5 * spot(seed + i * 5))
			var col: String = ink[i % 3]
			var turn: float = a + t * 5 * (1 if i % 2 else -1)
			if o.kind == "star" or o.kind == "clack":
				star(px, py, r * 1.25, turn, col)
			else:
				# A little block: its darker side, then its face, as two quads (no saved pen state).
				var u := Vector2.from_angle(turn) * r
				var w := Vector2(-u.y, u.x)
				var c := Vector2(px, py)
				pen.convex(PackedVector2Array([c - u - w + Vector2(0, r * .5), c + u - w + Vector2(0, r * .5), c + u + w + Vector2(0, r * .5), c - u + w + Vector2(0, r * .5)]), Color(col).darkened(.3))
				pen.convex(PackedVector2Array([c - u - w, c + u - w, c + u + w, c - u + w]), col)
		pen.restore()


## A damage number that bursts up over a multi-hit toy with a springy bounce, then floats and fades.
func dent(e: Foe, n: int, big: bool) -> void:
	if dents.size() >= DENT_MAX:
		dents.pop_front()
	var side := 1.0 if int(e.x + e.y) % 2 else -1.0
	dents.append({"x": clampf(e.x + side * (e.r + 16), 30, W - 30), "y": maxf(120, e.y - e.r * .7), "n": n, "big": big, "age": 0.0})


func dents_art() -> void:
	for o in dents:
		var age: float = o.age
		var grow := minf(1, age / .05)
		var k := grow * (1 + .5 * exp(-age * 9) * cos(age * 30))
		var y: float = o.y - 20 * (1 - exp(-age * 6))
		var size := 32.0 if o.big else 26.0
		pen.save()
		pen.alpha = (.3 if drag else 1.0) * clampf((DENT_LIFE - age) / .16, 0, 1)
		pen.translate(o.x, y)
		pen.scale(k, k)
		var t := str(o.n)
		pen.text(t, 0, 3, size, "#4a2418")
		pen.text(t, -2, 0, size, "#4a2418")
		pen.text(t, 2, 0, size, "#4a2418")
		pen.text(t, 0, 0, size, "#ffb23d" if o.big else CREAM)
		pen.restore()


# Judgement words: a short word on a dash's second kill and up, or on a kill after a wall bank, like the PERFECT
# of a rhythm game or a cushion shot in billiards. It snaps in fast and leaves fast; one at a time. Drawing only.

## Kills in one dash: 2, 3, 4, 5 and up.
const SHOUT_KOS := ["좋아!", "멋져!", "최고!", "싹쓸이!"]
## A first kill after one wall bank, after two or more.
const SHOUT_BANK := ["원 쿠션!", "투 쿠션!"]
const SHOUT_LIFE := .62
## {t word, x, y, big, age, side}, or empty.
var shout := {}


## The word a kill earns, or "": kos kills so far in the dash, banks walls struck before this blow.
static func shout_for(kos: int, banks: int) -> String:
	if kos >= 2:
		return SHOUT_KOS[mini(kos, 5) - 2]
	if banks >= 1:
		return SHOUT_BANK[mini(banks, 2) - 1]
	return ""


func shout_kill(e: Foe, x: float, y: float, kos: int, banks: int) -> void:
	var t := shout_for(kos, banks)
	if t.is_empty():
		return
	var ex: float = e.x if e else x
	var ey: float = e.y if e else y
	var er: float = e.r if e else 19.0
	# Above the toy and to the side away from the hero, so the hit count (hero side) and the word do not meet.
	var side := 1.0 if ex >= p.x else -1.0
	shout = {"t": t, "x": clampf(ex + side * 18, 70, W - 70), "y": clampf(ey - er - 30, 132, 690), "big": kos >= 4 or banks >= 2,
		"age": 0.0, "side": side}


func step_shout(dt: float) -> void:
	if shout.size():
		shout.age += dt
		if shout.age >= SHOUT_LIFE:
			shout = {}


func shout_art() -> void:
	if shout.is_empty():
		return
	var age: float = shout.age
	# In within .08 s, a little past full, then settled; out over the last .16 s, drifting up.
	var u := minf(1, age / .08)
	var k := u * (1 + .3 * exp(-age * 14) * cos(age * 26))
	var out := clampf((SHOUT_LIFE - age) / .16, 0, 1)
	var size := 30.0 if shout.big else 25.0
	var fill: String = "#ff8fa8" if shout.big else "#ffd15c"
	pen.save()
	pen.alpha = (.3 if drag else 1.0) * out
	var t: String = shout.t
	# A word wider than the Korean (other languages) is kept whole on screen: the 70 px margin fits Korean only.
	var half := pen.measure(t, size) * .5 + 8
	pen.translate(clampf(shout.x, minf(half, W * .5), maxf(W - half, W * .5)), shout.y - 14 * (1 - out) - 6 * u)
	pen.scale(k, k)
	pen.rotate(-.1 * shout.side)
	# The sticker look of the hit count, with four outline passes instead of eight.
	pen.text(t, 0, 3.5, size, "#4a2418")
	for o in [Vector2(-2.4, 0), Vector2(2.4, 0), Vector2(0, -2.4), Vector2(0, 2.4)]:
		pen.text(t, o.x, o.y, size, "#4a2418")
	pen.text(t, 0, 0, size, fill)
	pen.restore()

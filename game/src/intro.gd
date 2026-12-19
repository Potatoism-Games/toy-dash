extends RefCounted
## The story before the first run (release/인트로_기획안.md, A안), told as a comic: three pages, panels popping in one
## after another. The big star, the clockwork king, the toys that can only move by being pulled back and let go, and the
## star pieces the expedition goes after. About 34 s.
## Each panel is a little scene drawn in game space and framed by a camera; a tap shows the next panel or turns the page,
## 건너뛰기 always shows. It plays once on the first launch (screens.gd enter_lobby) and again from the settings.
## Drawing only: it reads ui_time, never the fight clock or the fight's shared random source.
## It draws from the first download only: the forest, desert, sky and sea boards, the duck's sheet, every hero's face
## picture and the star icon. Enemies come in more.pck; until it is there they are eyes in the dark.
## The arena cache holds two boards, so no page shows more than two at once.

## A panel: its corners on the page (top left, top right, bottom right, bottom left), its picture, its scene, the scene's seconds it plays [from, to], the camera [left, top, width]
## over game space, seconds before the next panel, then what is written on it: a narration box, a speech bubble
## [text, speaker in game space, bubble centre on the panel, seconds in] and a sound word [text, on the panel, tilt].
## With the painted picture, art_to and art_bubble put the bubble on the picture instead, and aim says which part
## of a picture that is cropped stays in view (0 to 1 each way).
## Panel positions are from the panel's box, the smallest rectangle round its corners.
## The picture is art/intro/<art>.webp, painted from the scene (release/인트로_기획안.md); without it the scene is drawn.
## Shapes meet at wedge gaps, so no panel's box reaches into another panel's shape: the scene is clipped to the box
## and the paper is painted back outside the shape.
const PAGES := [
	[
		{"at": [14, 74, 406, 74, 406, 330, 14, 364], "art": "p1a", "aim": Vector2(.5, .2), "scene": "home", "t": [0.0, 99.0], "cam": [0.0, 62.0, 420.0], "dur": 4.5,
			"say": "큰 별이 모두의 태엽을 감아 주는 장난감 마을"},
		{"at": [14, 376, 226, 376, 190, 574, 14, 574], "art": "p1b", "scene": "theft", "t": [.8, 2.5], "cam": [96.0, 40.0, 228.0], "dur": 3.0,
			"say": "어느 밤, 태엽 왕이!", "bubble": ["별은 내 거다!", Vector2(210, 150), Vector2(108, 174), .9], "art_to": Vector2(104, 112)},
		{"at": [238, 376, 406, 376, 406, 560, 238, 574], "art": "p1c", "scene": "theft", "t": [2.5, 4.2], "cam": [40.0, 10.0, 340.0], "dur": 2.5,
			"sfx": ["와장창!", Vector2(96, 140), -.16], "cue": "boss_slam"},
		{"at": [14, 600, 406, 586, 406, 770, 14, 770], "art": "p1d", "scene": "theft", "t": [3.0, 99.0], "cam": [0.0, 186.0, 420.0], "dur": 3.5,
			"say": "상자 속 졸개들이 쏟아져 나왔어요"},
	],
	[
		{"at": [14, 74, 406, 74, 406, 300, 14, 280], "art": "p2a", "scene": "stop", "t": [0.0, 99.0], "cam": [0.0, 392.0, 420.0], "dur": 3.5,
			"say": "태엽이 멈춰 버렸어요", "bubble": ["어라? 못 움직여!", Vector2(104, 436), Vector2(196, 56), 1.2], "art_to": Vector2(82, 138),
			"art_bubble": Vector2(150, 98)},
		{"at": [14, 312, 160, 312, 140, 560, 14, 560], "art": "p2b", "scene": "dash", "t": [0.0, 1.95], "cam": [120.0, 420.0, 188.0], "dur": 2.5,
			"say": "오리를 뒤로 쭈욱", "sfx": ["끼릭끼릭", Vector2(95, 212), -.1]},
		{"at": [172, 312, 406, 312, 406, 540, 172, 560], "art": "p2c", "scene": "dash", "t": [1.95, 2.36], "cam": [50.0, 210.0, 270.0], "dur": 1.6,
			"sfx": ["쌩!", Vector2(140, 210), .14]},
		{"at": [14, 572, 406, 572, 406, 770, 14, 770], "art": "p2d", "scene": "dash", "t": [2.3, 99.0], "cam": [0.0, 180.0, 420.0], "dur": 3.6,
			"say": "당겼다 놓으면 움직일 수 있어!", "sfx": ["쾅!", Vector2(330, 120), .2]},
	],
	[
		{"at": [14, 74, 406, 74, 406, 372, 14, 400], "art": "p3a", "scene": "lands", "t": [0.0, 99.0], "cam": [0.0, 40.0, 420.0], "dur": 5.0,
			"say": "흩어진 별 조각을 찾으러 가요"},
		{"at": [14, 412, 406, 412, 406, 770, 14, 770], "art": "p3b", "scene": "team", "t": [0.0, 99.0], "cam": [0.0, 330.0, 420.0], "dur": 4.6,
			"sfx": ["튕겨라 탐험대, 출발!", Vector2(196, 50), -.05], "cue": "ui_record"},
	],
]
## The friends round the duck: [hero, x, feet y]. Faces only, so the first download holds them all.
const FRIENDS := [["bear", 90.0, 476.0], ["plane", 336.0, 470.0], ["robot", 62.0, 570.0], ["dino", 358.0, 570.0],
	["elephant", 140.0, 634.0], ["soldier", 286.0, 638.0], ["truck", 270.0, 414.0]]
## The king's helpers: [sheet, where they stop, radius]. In the dash the duck knocks the first two away.
const GANG := [["teeth", Vector2(206, 326), 19.0], ["card", Vector2(126, 288), 19.0], ["monkey", Vector2(302, 300), 19.0],
	["card", Vector2(334, 234), 19.0], ["teeth", Vector2(254, 244), 19.0]]
## Where the star pieces fly, and where they glint on the boards. Uneven on purpose.
const PIECES := [Vector2(-1.0, -.55), Vector2(-.7, .35), Vector2(.25, -1.0), Vector2(.95, -.2), Vector2(.6, .75)]
## The duck's dash, seconds after the release and where it is.
const DASH := [[0.0, Vector2(214, 548)], [.22, Vector2(206, 356)], [.4, Vector2(126, 316)], [.6, Vector2(50, 240)],
	[1.0, Vector2(150, 418)]]
const RELEASE := 2.0
const STAR_AT := Vector2(210, 176)
const DUCK_AT := Vector2(214, 548)
const NIGHT := "#1b1446"
## The page and its ink: paper, panel frames, narration boxes, bubbles, sound words. Dark green like the menus.
const PAPER := "#f3ead2"
const INK := "#24453c"
const NOTE := "#ffe7a3"
const POP := .28

var g
var page := 0
## Panels shown on this page, and when each came up.
var shown: Array[float] = []
var done: Callable
var _cued := {}
var _arts := {}
## Only the scenes, full panels, no frames or words: for the reference pictures the panels are painted from.
var bare := false


func _init(game, then: Callable) -> void:
	g = game
	done = then
	_turn(0)


func _turn(to: int) -> void:
	page = to
	shown = [g.ui_time]
	_cued.clear()
	_cue("ui_page")


## A tap: the next panel, or the next page once this one is full.
func next() -> void:
	if page >= PAGES.size():
		return
	if shown.size() < PAGES[page].size():
		_show()
	elif page + 1 < PAGES.size():
		_turn(page + 1)
	else:
		finish()


func _show() -> void:
	shown.append(g.ui_time)
	var o: Dictionary = PAGES[page][shown.size() - 1]
	_cue("pop%d" % shown.size(), "ui_tap")
	if o.has("cue"):
		_cue(o.cue)


func finish() -> void:
	if page >= PAGES.size():
		return
	page = PAGES.size()
	done.call()


func draw() -> void:
	if page >= PAGES.size():
		return
	# Panels come up by themselves too.
	var last: Dictionary = PAGES[page][shown.size() - 1]
	if g.ui_time - shown[-1] >= last.dur:
		next()
		if page >= PAGES.size():
			return
	var pen = g.pen
	pen.rect(0, 0, g.W, g.H, PAPER)
	for i in shown.size():
		_panel(PAGES[page][i], g.ui_time - shown[i])
	# Where the story is, and that a tap goes on.
	for i in PAGES.size():
		pen.disc(210 + (i - 1) * 16, 790, 4 if i == page else 3, INK if i == page else "#24453c55")
	pen.text("누르면 다음", 210, 808, 12, "#24453caa")
	# Each page opens from black, the story closes to black.
	var since: float = g.ui_time - shown[0]
	var dim := 1.0 - clampf(since / (.6 if page == 0 else .25), 0, 1)
	if page == PAGES.size() - 1 and shown.size() == PAGES[page].size():
		dim = maxf(dim, clampf((g.ui_time - shown[-1] - last.dur + .6) / .6, 0, 1))
	if dim > 0:
		pen.rect(0, 0, g.W, g.H, Color(0, 0, 0, dim))
	# 건너뛰기 first, so it wins over the tap anywhere that goes on.
	g.pill(300, 16, 106, 40, "건너뛰기", finish, false)
	g.button(0, 0, g.W, g.H, next)


## One panel, age seconds after it came up: it pops in, its scene plays inside the frame, then the words on top.
func _panel(o: Dictionary, age: float) -> void:
	var pen = g.pen
	var pts: PackedVector2Array = pen.points_of(o.at)
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	var k := _ease(clampf(age / POP, 0, 1)) if not bare else 1.0
	var s := .9 + .1 * k + .03 * sin(k * PI)
	pen.save()
	pen.alpha = k
	pen.translate(r.get_center().x, r.get_center().y)
	pen.scale(s, s)
	pen.translate(-r.get_center().x, -r.get_center().y)
	var cam: Array = o.cam
	var zoom: float = r.size.x / cam[2]
	var art := _art(o.art)
	if not bare:
		var drop := pts.duplicate()
		for i in drop.size():
			drop[i] += Vector2(3, 4)
		pen.shape(drop, "#24453c33")
	if art:
		# The painted panel fills the shape, cropped to fill the box and drifting in a little.
		var fit := maxf(r.size.x / art.get_width(), r.size.y / art.get_height()) * (1.0 + .035 * clampf(age / 6, 0, 1))
		var seen := r.size / fit / Vector2(art.get_width(), art.get_height())
		var uvs := PackedVector2Array()
		for p in pts:
			uvs.append((Vector2.ONE - seen) * (o.get("aim", Vector2(.5, .5)) as Vector2) + (p - r.position) / r.size * seen)
		pen.textured(pts, uvs, art, Color(1, 1, 1, pen.alpha))
	else:
		pen.save()
		pen.clip(r.position.x, r.position.y, r.size.x, r.size.y)
		pen.translate(r.position.x, r.position.y)
		pen.scale(zoom, zoom)
		pen.translate(-cam[0], -cam[1])
		var t: float = minf(o.t[0] + age, o.t[1])
		match o.scene:
			"home": _home(t)
			"theft": _theft(t)
			"stop": _stop(t)
			"dash": _dash(t)
			"lands": _lands(t)
			"team": _team(t)
		pen.restore()
		if not bare:
			_trim(pts, r)
	if bare:
		pen.restore()
		return
	pen.stroke(pts, INK, 3.0, true)
	if o.has("say"):
		var w: float = pen.measure(o.say, 15) + 20
		pen.box(r.position.x + 8, r.position.y + 8, w, 28, 8, NOTE, INK, 2.0)
		pen.text(o.say, r.position.x + 8 + w / 2, r.position.y + 22, 15, INK)
	if o.has("bubble") and age >= o.bubble[3]:
		var at: Vector2 = r.position + ((o.bubble[1] as Vector2) - Vector2(cam[0], cam[1])) * zoom
		var c: Vector2 = r.position + o.bubble[2]
		if art and o.has("art_to"):
			at = r.position + o.art_to
			c = r.position + o.get("art_bubble", o.bubble[2])
		_bubble(o.bubble[0], c, at, _ease(clampf((age - o.bubble[3]) / .2, 0, 1)))
	if o.has("sfx"):
		var p: Vector2 = r.position + o.sfx[1]
		pen.save()
		pen.translate(p.x, p.y)
		var a := _ease(clampf((age - .1) / .2, 0, 1))
		pen.rotate(o.sfx[2] + .04 * sin(age * 9))
		pen.scale(.6 + .4 * a + .15 * sin(a * PI), .6 + .4 * a + .15 * sin(a * PI))
		pen.alpha *= a
		_word(o.sfx[0], 30 if o.sfx[0].length() < 6 else 26)
		pen.restore()
	pen.restore()


## Paper back over the box outside the shape: one strip per side, between the side and the box.
func _trim(p: PackedVector2Array, r: Rect2) -> void:
	var a := r.position
	var b := r.end
	var pen = g.pen
	pen.convex(PackedVector2Array([a, Vector2(b.x, a.y), p[1], p[0]]), PAPER)
	pen.convex(PackedVector2Array([Vector2(b.x, a.y), b, p[2], p[1]]), PAPER)
	pen.convex(PackedVector2Array([b, Vector2(a.x, b.y), p[3], p[2]]), PAPER)
	pen.convex(PackedVector2Array([Vector2(a.x, b.y), a, p[0], p[3]]), PAPER)


## The painted panel, if it is there. Looked up once.
func _art(name: String) -> Texture2D:
	if not _arts.has(name):
		var path := "res://art/intro/%s.webp" % name
		_arts[name] = load(path) if ResourceLoader.exists(path) else null
	return _arts[name]


## A speech bubble at c with its tail to the speaker, popping in by k.
func _bubble(t: String, c: Vector2, to: Vector2, k: float) -> void:
	var pen = g.pen
	var w: float = pen.measure(t, 15) + 26
	var h := 34.0
	var side := 1.0 if to.x > c.x else -1.0
	var root := c + Vector2(side * w * .18, 0)
	var tip := c + (to - c).limit_length(maxf(h, (to - c).length() - 18))
	pen.save()
	pen.translate(c.x, c.y)
	pen.scale(k, k)
	pen.translate(-c.x, -c.y)
	var tail := [root.x - 9, root.y, root.x + 9, root.y, tip.x, tip.y]
	pen.poly([root.x - 12, root.y - 1, root.x + 12, root.y - 1, tip.x + (tip - c).normalized().x * 3,
		tip.y + (tip - c).normalized().y * 3], INK)
	pen.box(c.x - w / 2 - 2, c.y - h / 2 - 2, w + 4, h + 4, h / 2 + 2, INK)
	pen.poly(tail, "#ffffff")
	pen.box(c.x - w / 2, c.y - h / 2, w, h, h / 2, "#ffffff")
	pen.text(t, c.x, c.y, 15, INK)
	pen.restore()


## A sound word: gold letters with a thick dark edge, centred on the pen.
func _word(t: String, n: float) -> void:
	var pen = g.pen
	for j in 12:
		var a := j * TAU / 12
		pen.text(t, cos(a) * 3.2, sin(a) * 3.2, n, INK)
	pen.text(t, 0, 2.5, n, "#b8571f")
	pen.text(t, 0, 0, n, g.GOLD)


# The scenes, in game space. t is the scene's own seconds.

## The village in the daytime, the toys gathered under the star.
func _home(t: float) -> void:
	g.draw_map(0)
	_star(STAR_AT, 1.7, t)
	var lift := 205.0
	for i in FRIENDS.size():
		var o: Array = FRIENDS[i]
		_face(o[0], o[1], o[2] - lift + (24.0 if i == 6 else 0.0), 58, _hop(t, i), 0.0)
	_duck(DUCK_AT - Vector2(0, lift), int(t * 8) % 12)


func _theft(t: float) -> void:
	g.draw_map(0)
	_night(clampf(t / 1.0, 0, 1) * .5)
	var king := _king_at(t)
	# The king steps out of the cave, takes the star and breaks it.
	if t < 2.6:
		var held := clampf((t - 2.0) / .4, 0, 1)
		_star(STAR_AT.lerp(king + Vector2(0, -70), held), 1.9 - .4 * held, t)
	else:
		_burst(STAR_AT + Vector2(0, -30), t - 2.6)
	if t >= .8:
		_king(king, t, clampf((t - .8) / .5, 0, 1))
	# The helpers pour out after it.
	for i in GANG.size():
		var start := 3.0 + i * .45
		if t >= start:
			var k := clampf((t - start) / 1.6, 0, 1)
			_helper(i, Vector2(210, 122).lerp(GANG[i][1], _ease(k)), t, k < 1)
	var shiver := sin(t * 46) * 1.6 if t > 2.6 else 0.0
	for i in FRIENDS.size():
		var o: Array = FRIENDS[i]
		_face(o[0], o[1] + shiver, o[2], 64, 0.0, 0.0)
	_duck(DUCK_AT + Vector2(shiver, 0), int(t * 8) % 12)
	if t >= .8:
		_cue("boss_intro")


func _stop(t: float) -> void:
	g.draw_map(0)
	_night(.5 - .15 * clampf(t / 5, 0, 1))
	_king(_king_at(9.0), t + 9, 1.0)
	for i in GANG.size():
		_helper(i, GANG[i][1] + Vector2(0, 26 * clampf(t / 4.5, 0, 1)), t + 10, true)
	# One after another the toys run down and tip over.
	for i in FRIENDS.size():
		var o: Array = FRIENDS[i]
		var k := _ease(clampf((t - .3 - i * .16) / .5, 0, 1))
		_face(o[0], o[1], o[2] + 5 * k, 64, 0.0, (.42 if i % 2 else -.42) * k)
	_duck(DUCK_AT, g.FALL + mini(15, int(t * 10)))
	_cue("hero_down")


func _dash(t: float) -> void:
	g.draw_map(0)
	_night(.35 * (1 - clampf((t - RELEASE) / .6, 0, 1)))
	_king(_king_at(9.0), t + 14, 1.0)
	var go := t - RELEASE
	# The first two helpers are knocked away as the duck passes them.
	for i in GANG.size():
		var at: Vector2 = GANG[i][1] + Vector2(0, 26)
		var hit_at: float = DASH[i + 1][0] if i < 2 else -1.0
		if hit_at >= 0 and go >= hit_at:
			_knocked(i, at, go - hit_at)
			continue
		_helper(i, at + Vector2(sin(t * 40 + i) * 1.4 if go > 0 else 0.0, 0), t + 15, false)
	for i in FRIENDS.size():
		var o: Array = FRIENDS[i]
		# They get up again once the duck has shown the way.
		var up := _ease(clampf((go - 1.0 - i * .1) / .4, 0, 1))
		_face(o[0], o[1], o[2] + 5 * (1 - up), 64, _hop(go - 1.0, i) * up, (.42 if i % 2 else -.42) * (1 - up))
	if go < 0:
		# Pulled back like a pull-back toy: it winds up and slides back down, the aim showing where it will go.
		var pull := _ease(clampf(t / 1.4, 0, 1))
		for j in 3:
			var d := 30.0 + j * 26
			g.pen.disc(DUCK_AT.x - 2 * j, DUCK_AT.y - 60 - d * pull, 4.5 - j, Color(1, .95, .8, .85 * pull))
		_duck(DUCK_AT + Vector2(0, 26 * pull), g.WIND + mini(5, int(t * 4)), 1 + .12 * pull, 1 - .1 * pull)
		_cue("skill_button")
		return
	var at := _dash_at(go)
	if go < DASH[-1][0]:
		_duck(at, g.FLY + int(go * 14) % 5, 1.0, 1.0, 0.0, _dash_at(go + .02).x < at.x)
	else:
		_duck(at, g.BACK + mini(8, int((go - DASH[-1][0]) * 12)) if go < DASH[-1][0] + .75 else int(go * 8) % 12, 1.0, 1.0, 0.0, true)
	_cue("hero_dash")
	if go >= DASH[1][0]:
		_cue("hit_enemy")
	if go >= DASH[2][0]:
		_cue("hit_kill")
	if go >= DASH[3][0]:
		_cue("hit_wall")


## Over the desert, the sky and the sea, a star piece glinting on each and the team hopping after it.
func _lands(t: float) -> void:
	var at := clampi(int(t / 1.6), 0, 2)
	var k := clampf((t - at * 1.6) / .5, 0, 1) if at > 0 else 1.0
	if k < 1:
		g.draw_map(at)
	g.pen.save()
	g.pen.alpha *= k
	g.draw_map(at + 1)
	g.pen.restore()
	if at > 0:
		_cue("field_morph%d" % at, "field_morph")
	var spot: Vector2 = Vector2(250, 150) + PIECES[at + 1] * Vector2(70, 50)
	_star(spot, 1.0, t * 1.6 + at)
	var front := 24.0 + 60 * clampf(t / 5, 0, 1)
	for i in FRIENDS.size():
		_face(FRIENDS[i][0], front + 42 * (i + 1), 316 + 18 * (i % 2), 54, _hop(t * 1.4, i) * 1.3, 0.0)
	_duck(Vector2(front, 320), g.FLY + int(t * 10) % 5 if fmod(t, 1.2) < .5 else int(t * 8) % 12)


func _team(t: float) -> void:
	g.draw_map(0)
	var row := ["bear", "plane", "robot", "dino"]
	for i in row.size():
		_face(row[i], 75 + 90 * i, 520, 70, _wave(t, i), 0.0)
	var front := ["elephant", "", "soldier", "truck"]
	for i in front.size():
		if front[i]:
			_face(front[i], [92.0, 0.0, 300.0, 368.0][i], 630, 70, _wave(t, i + 4), 0.0)
	_duck(Vector2(196, 610), int(t * 8) % 12 if t < 1.6 else g.FLY + int(t * 10) % 5, 1.15, 1.15, _wave(t, 1) * 1.4)


# Pieces

func _night(a: float) -> void:
	if a > 0:
		g.pen.rect(0, 0, g.W, g.H, Color(Color.html(NIGHT), a))


## The big star: the star icon, bobbing, with glints that come and go round it.
func _star(at: Vector2, size: float, t: float) -> void:
	var pen = g.pen
	pen.save()
	pen.translate(at.x, at.y + sin(t * 2.4) * 4)
	pen.rotate(sin(t * 1.3) * .12)
	pen.scale(size, size)
	g.icon("score", 0, 0, g.GOLD)
	pen.restore()
	for j in 3:
		var u := fmod(t * .9 + j * .37, 1.0)
		var off: Vector2 = [Vector2(-38, -26), Vector2(40, -8), Vector2(-14, 34)][j] * size / 1.9
		g.glint(at.x + off.x, at.y + off.y, 7 * size / 1.9 * sin(u * PI), Color(1, .97, .82, .9))


## The star breaks: five pieces fly off, each its own way.
func _burst(at: Vector2, t: float) -> void:
	var pen = g.pen
	for j in PIECES.size():
		var dir: Vector2 = PIECES[j]
		var d := 520 * _ease(clampf(t / 1.3, 0, 1)) * (.8 + .12 * j)
		var p := at + dir * d + Vector2(0, -60 * sin(clampf(t / 1.3, 0, 1) * PI))
		pen.save()
		pen.translate(p.x, p.y)
		pen.rotate(t * (3 + j))
		pen.scale(.7, .7)
		g.icon("score", 0, 0, g.GOLD)
		pen.restore()
	if t < .3:
		g.glint(at.x, at.y, 60 * (1 - t / .3), Color(1, .96, .8, .9))


func _king_at(t: float) -> Vector2:
	return Vector2(210, 118).lerp(Vector2(210, 186), _ease(clampf((t - .8) / 1.2, 0, 1)))


## The clockwork king, or two eyes in the cave until the enemies' pictures are there.
func _king(at: Vector2, t: float, grow: float) -> void:
	if g.mob_sheet("king_giant"):
		g.ground_shadow(at.x, at.y, 70 * grow)
		var cell: int = g.WALK + int(t * 8) % 8 if t < 2.0 else (g.STRIKE + mini(11, int((t - 2.0) * 16)) if t < 2.8 else int(t * 8) % 12)
		g.pen.save()
		g.pen.translate(at.x, at.y)
		g.pen.scale(grow, grow)
		g.mob("king_giant", cell, 0, 0, 32)
		g.pen.restore()
	else:
		_eyes(Vector2(210, 84), 1.4 * grow, t)


func _helper(i: int, at: Vector2, t: float, walking: bool) -> void:
	var o: Array = GANG[i]
	var r: float = o[2]
	if g.mob_sheet(o[0]):
		g.ground_shadow(at.x, at.y, r * 2)
		var cell: int = g.WALK + int(t * 8 + i * 3) % 8 if walking else int(t * 8 + i * 5) % 12
		g.mob(o[0], cell, at.x, at.y, r, at.x > 210)
	else:
		g.ground_shadow(at.x, at.y, r * 2.2)
		_eyes(at + Vector2(0, -r), .8, t + i)


## Knocked away by the duck: spun off, white for a moment, with a few stars where it was hit.
func _knocked(i: int, at: Vector2, t: float) -> void:
	var o: Array = GANG[i]
	var away := Vector2(-.8 - .3 * i, -1).normalized() * 700 * t
	var pen = g.pen
	if t < .8:
		pen.save()
		pen.translate(at.x + away.x, at.y + away.y)
		pen.rotate(t * 14)
		if g.mob_sheet(o[0]):
			g.mob(o[0], g.DROP + mini(11, int(t * 16)), 0, 0, o[2], false, .8 if t < .1 else 0.0)
		else:
			_eyes(Vector2(0, -o[2]), .8, t)
		pen.restore()
	# Stars thrown off the hit, uneven so they never sit in a circle.
	for j in 4:
		var a: float = -2.4 + j * 1.1 + .3 * (j % 2) + i
		var d := (30 + 14 * j) * _ease(clampf(t / .5, 0, 1))
		var s := 7.0 * (1 - clampf(t / .6, 0, 1))
		g.star(at.x + cos(a) * d, at.y - o[2] + sin(a) * d, s, t * 6, g.GOLD if j % 2 else g.CREAM)


## Eyes in the dark, blinking now and then.
func _eyes(at: Vector2, size: float, t: float) -> void:
	var pen = g.pen
	var open := 0.15 if fmod(t, 2.3) < .12 else 1.0
	for side in [-1, 1]:
		pen.oval(at.x + side * 9 * size, at.y, 5 * size, 6 * size * open, "#fff4d6")
		pen.oval(at.x + side * 9 * size + 1.5 * size, at.y + size, 2.4 * size, 3 * size * open, "#1b1446")


## A friend from its face picture, feet at y, squashed as it lands and tipped by tilt.
func _face(id: String, x: float, y: float, size: float, hop: float, tilt: float) -> void:
	var squash := .06 if hop < 1 else 0.0
	g.ground_shadow(x, y + 2, size * .5, hop)
	var pen = g.pen
	pen.save()
	pen.translate(x, y - hop)
	pen.rotate(tilt)
	pen.scale(1 + squash, 1 - squash)
	g.face_picture(id, -size / 2, -size * .88, size, size)
	pen.restore()


## The duck from its fight sheet (always in the first download). at is its feet.
func _duck(at: Vector2, cell: int, sx := 1.0, sy := 1.0, hop := 0.0, flip := false) -> void:
	var size := 70.0
	g.ground_shadow(at.x, at.y + 2, size * .55, hop)
	var pen = g.pen
	pen.save()
	pen.translate(at.x, at.y - hop)
	pen.scale(sx, sy)
	g.toy("duck", cell, 0, -size * g.FOOT_LINE, size, flip)
	pen.restore()


func _dash_at(go: float) -> Vector2:
	for j in DASH.size() - 1:
		var a: Array = DASH[j]
		var b: Array = DASH[j + 1]
		if go <= b[0]:
			return (a[1] as Vector2).lerp(b[1], (go - a[0]) / (b[0] - a[0]))
	return DASH[-1][1]


static func _hop(t: float, i: int) -> float:
	return absf(sin(t * 3.4 + i * 1.3)) * 9


## One after another along the line, like a wave going through the team.
static func _wave(t: float, i: int) -> float:
	return maxf(0, sin(t * 5 - i * .7)) * 16


static func _ease(k: float) -> float:
	return 1 - (1 - k) * (1 - k)


## Each sound once a page. key lets one sound be cued again under another name.
func _cue(key: String, name := "") -> void:
	if _cued.has(key):
		return
	_cued[key] = true
	g.cue(name if name else key)

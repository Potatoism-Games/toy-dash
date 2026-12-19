extends "res://src/sound.gd"
## Walls, pillars, doors and the path a dash takes through them.
## The aiming guide and the motion use the same segments.

const FIELDS := ["장난감 숲", "장난감 사막", "장난감 하늘", "장난감 바다", "가을 숲", "밤하늘"]
## Two waves per arena. Pillars arrive on wave 3, then open and blocked arenas alternate.
const TOUR := [0, 3, 1, 4, 2, 5]
const YARD := [[34, 128], [386, 128], [386, 674], [34, 674]]
const FLOORS := {
	1: [[167, 128], [253, 128], [386, 600], [386, 674], [34, 674], [34, 600]],
	2: [[210, 128], [386, 230], [386, 572], [210, 674], [34, 572], [34, 230]]}
## The open yard with the same corners in the same order, so a floor can bend to and from it.
const UNFOLDED := {
	1: [[34, 128], [386, 128], [386, 600], [386, 674], [34, 674], [34, 600]],
	2: [[210, 128], [386, 128], [386, 674], [210, 674], [34, 674], [34, 128]]}
const MORPH_TIME := 1.15
## How far each shield reaches to either side, in radians.
const SHIELD_SPAN := .98
## The crab robot holds up only its two claws, so its guard is narrower: just the claws.
const CRAB_SPAN := .62
## How far the middle of a heart or magnet, and of an XP shard, stays off the fence and the pillars.
const ITEM_PAD := 16.0
const GEM_PAD := 10.0


## The arena of a wave. With a deal (the run's, or a daily's) each round of six arenas comes in its own order:
## open and blocked ones still take turns, so no arena follows itself, and a run always opens in the forest.
## Without one the old tour stays.
func index_for(wave: int, deal := -2) -> int:
	if deal == -2:
		deal = boss_deal
	@warning_ignore("integer_division")
	var leg := maxi(0, wave - 1) / 2
	if deal < 0:
		return TOUR[leg % TOUR.size()]
	@warning_ignore("integer_division")
	var lap := leg / TOUR.size()
	var at := leg % TOUR.size()
	var group: Array = [0, 1, 2] if at % 2 == 0 else [3, 4, 5]
	var score := func(f: int) -> int: return -1 if lap == 0 and f == 0 else deal_hash(deal, 4, lap * 8 + f)
	group.sort_custom(func(a: int, b: int) -> bool: return score.call(a) < score.call(b))
	@warning_ignore("integer_division")
	return group[at / 2]


func _rock(x: float, y: float, r: float, hw := 0.0, hh := 0.0) -> Rock:
	var o := Rock.new(x, y)
	o.r = r
	o.hw = hw
	o.hh = hh
	return o


func pillars(f: int) -> Array[Rock]:
	if f == 3:
		return [_rock(138, 311, 12, 29.5, 34.25), _rock(282, 491, 12, 29.5, 34.25)]
	if f == 4:
		return [_rock(210, 400, 82)]
	return []


func doors(f: int) -> Array[Rock]:
	if f == 5:
		return [_rock(105, 258, 25), _rock(315, 544, 25)]
	return []


func fence(points: Array) -> Array[Edge]:
	var out: Array[Edge] = []
	for i in points.size():
		var a: Array = points[i]
		var b: Array = points[(i + 1) % points.size()]
		var o := Edge.new(a[0], a[1])
		o.u = b[0]
		o.v = b[1]
		o.l = hypot(o.u - o.x, o.v - o.y)
		o.nx = (o.y - o.v) / o.l
		o.ny = (o.u - o.x) / o.l
		out.append(o)
	return out


func morph_ease() -> float:
	var t := clampf(morph.t / MORPH_TIME, 0, 1)
	return t * t * (3 - 2 * t)


func begin_morph(to: int) -> void:
	morph = {"from": field, "to": to, "t": 0.0}
	field = to
	fires = []
	if not cue("field_morph"): chime([392, 523, 659], .085, .032)


## Everything that stands on the floor, after the walls or pillars moved. The hero keeps its own line.
func keep_all() -> void:
	keep(p)
	for o in items:
		keep(o, ITEM_PAD)
	for o in gems:
		keep(o, GEM_PAD)
	for e in foes:
		keep(e, body_pad(e))
	for o in portals:
		keep(o, body_r(o.type, o.mini))


## The arena bends into the next one during the rest. Walls and pillars are solid all the way.
func step_morph(dt: float) -> void:
	# A dash already under way keeps the walls it was aimed at.
	if morph.is_empty() or dash or ghost:
		return
	morph.t += dt
	var from: int = morph.from
	var to: int = morph.to
	var k := morph_ease()
	var a: Array = FLOORS.get(from, UNFOLDED.get(to, YARD))
	var b: Array = FLOORS.get(to, UNFOLDED.get(from, YARD))
	var points := []
	for i in a.size():
		points.append([a[i][0] + (b[i][0] - a[i][0]) * k, a[i][1] + (b[i][1] - a[i][1]) * k])
	edges = fence(points)
	var blend := func(make: Callable) -> Array[Rock]:
		var out: Array[Rock] = []
		for side in [[from, 1 - k], [to, k]]:
			for o: Rock in make.call(side[0]):
				o.r *= side[1]
				o.hw *= side[1]
				o.hh *= side[1]
				if o.r > .5:
					out.append(o)
		return out
	rocks = blend.call(pillars)
	gates = blend.call(doors)
	keep_all()
	if morph.t >= MORPH_TIME:
		morph = {}


func rebuild() -> void:
	barrier = null
	wall_delay = .8
	wall_row = 0
	morph = {}
	field = index_for(room)
	edges = fence(FLOORS.get(field, YARD))
	rocks = pillars(field)
	gates = doors(field)
	fires = []
	prize = {}
	keep_all()


func rock_size(r: Rock) -> float:
	return r.r + maxf(r.hw, r.hh)


func rock_gap(o: Pt, r: Rock) -> float:
	var x := absf(o.x - r.x) - r.hw
	var y := absf(o.y - r.y) - r.hh
	return (hypot(maxf(x, 0), maxf(y, 0)) if x > 0 or y > 0 else maxf(x, y)) - r.r


## First touch of a ray with a pillar: [distance, normal x, normal y], or empty.
func ray_rock(r: Rock, o: Pt, dx: float, dy: float) -> Array:
	var hit := []
	var w := r.hw
	var h := r.hh
	if w:
		if dx:
			var n := -1.0 if dx > 0 else 1.0
			var t := (r.x + n * (w + r.r) - o.x) / dx
			if t > -.5 and absf(o.y + dy * t - r.y) <= h:
				hit = [maxf(0, t), n, 0.0]
		if dy:
			var n := -1.0 if dy > 0 else 1.0
			var t := (r.y + n * (h + r.r) - o.y) / dy
			if t > -.5 and absf(o.x + dx * t - r.x) <= w and (hit.is_empty() or maxf(0, t) < hit[0]):
				hit = [maxf(0, t), 0.0, n]
	for i in ([-1, 1] if w else [0]):
		for j in ([-1, 1] if w else [0]):
			var u : float = o.x - r.x - i * w
			var v : float = o.y - r.y - j * h
			var b : float = u * dx + v * dy
			var q : float = b * b - u * u - v * v + r.r * r.r
			# Sliding along a body it already touches is not a new hit.
			if q <= 0 or b >= -.5:
				continue
			var t := maxf(0, -b - sqrt(q))
			var z := hypot(u + dx * t, v + dy * t)
			if z == 0:
				z = 1
			if hit.is_empty() or t < hit[0]:
				hit = [t, (u + dx * t) / z, (v + dy * t) / z]
	return hit


func inset(o: Pt, w: Edge) -> float:
	return (o.x - w.x) * w.nx + (o.y - w.y) * w.ny


## A foe's body radius. Its middle keeps this far off the fence and the pillars, so none of it shows past the rail.
func body_r(type: int, big: bool) -> float:
	return 32.0 if type == 4 or big else 19.0 * (TWIST_GIANT_SIZE if type < 4 and twisted("giant") else 1.0)


func body_pad(e: Foe, least := 0.0) -> float:
	return maxf(least, e.r)


## Push a point back inside the walls and out of the pillars, `pad` clear of both.
## Only the part of the move that points into a wall is taken away, so things slide along it.
## The fence goes last: if a pillar stands too close to it, the fence wins.
func keep(o: Pt, pad := 0.0) -> Pt:
	var settled := _fence_in(o, pad)
	for i in (3 if rocks.size() else 0):
		# Clear of every pillar and settled inside the fence: each later round would leave it where it is.
		if not _rocks_out(o, pad) and settled:
			break
		settled = _fence_in(o, pad)
	# Too big for the gap between a pillar and the fence: it goes round the pillar to the nearest spot with room.
	if rocks.size() and _in_rock(o, pad):
		_squeeze_out(o, pad)
	return o


func _in_rock(o: Pt, pad: float) -> bool:
	for r in rocks:
		if rock_gap(o, r) < pad - .01:
			return true
	return false


func _squeeze_out(o: Pt, pad: float) -> void:
	var best: Pt = null
	for r in rocks:
		if rock_gap(o, r) >= pad - .01:
			continue
		var ring := hypot(r.hw, r.hh) + r.r + pad + 1
		for k in 32:
			var a := TAU * k / 32
			var q := Pt.new(r.x + cos(a) * ring, r.y + sin(a) * ring)
			_fence_in(q, pad)
			if not _in_rock(q, pad) and (not best or hypot(q.x - o.x, q.y - o.y) < hypot(best.x - o.x, best.y - o.y)):
				best = q
	if best:
		o.x = best.x
		o.y = best.y


## True once a pass moves nothing (the point is inside), false if the six passes run out first.
func _fence_in(o: Pt, pad: float) -> bool:
	for i in 6:
		# A pass that moves nothing leaves every later pass nothing to do: the same answer, without them.
		# While the arena bends every gem and foe goes through here each step.
		var moved := false
		for w in edges:
			var d := pad - inset(o, w)
			if d > 0:
				o.x += w.nx * d
				o.y += w.ny * d
				moved = true
		if not moved:
			return true
	return false


## Whether any pillar pushed the point.
func _rocks_out(o: Pt, pad: float) -> bool:
	var moved := false
	for r in rocks:
		if rock_gap(o, r) >= pad:
			continue
		moved = true
		var n := r.r + pad
		var u := o.x - r.x
		var v := o.y - r.y
		var x := u - clampf(u, -r.hw, r.hw)
		var y := v - clampf(v, -r.hh, r.hh)
		var d := hypot(x, y)
		if d:
			o.x += x * (n / d - 1)
			o.y += y * (n / d - 1)
		# Deep inside: leave through the nearest face.
		elif r.hw - absf(u) <= r.hh - absf(v):
			o.x = r.x + (-1 if u < 0 else 1) * (r.hw + n)
		else:
			o.y = r.y + (-1 if v < 0 else 1) * (r.hh + n)
	return moved


## Distance from a point to a stretch of path.
func near(e: Pt, a: Pt, b: Pt, d: float) -> float:
	var h := clampf(((e.x - a.x) * (b.x - a.x) + (e.y - a.y) * (b.y - a.y)) / (d * d), 0, 1)
	return hypot(e.x - a.x - h * (b.x - a.x), e.y - a.y - h * (b.y - a.y))


func ward(e: Foe) -> Foe:
	if e.type != 10 and e.type != 12:
		for o in foes:
			if o.type == 10 and o.h > 0 and span(e, o) < 126:
				return o
	return null


func vulnerable(e: Foe, source: Pt) -> bool:
	if e.type == 13:
		return false
	if not shield(e) or breaking:
		return true
	var dx := source.x - e.x
	var dy := source.y - e.y
	# Only the drawn shield blocks, plus a sliver for its edge.
	return dx * cos(e.angle) + dy * sin(e.angle) < cos(guard_span(e) + .1) * hypot(dx, dy)


func guard_span(e: Foe) -> float:
	return CRAB_SPAN if e.type == 6 else SHIELD_SPAN


func direct_damage(e: Foe, s: Seg) -> int:
	var weak := (s.a.x - e.x) * cos(e.angle) + (s.a.y - e.y) * sin(e.angle) < 0
	var n: int = base_damage() + combo_bonus() + (s.banks + (bank_bonus() if s.banks > 0 else 0) if power() == 2 else 0) + (levels[12] if weak else 0) + (2 if leads(e) and s.ric else 0)
	n += (1 if twisted("fog") else 0) + (s.banks if twisted("bank") else 0)
	if relics.is_empty():
		return n
	n += (1 if relic(RELIC_GLASS) else 0) + (1 if relic(RELIC_FULL) and hp >= cap else 0)
	# banks counts wall bounces since the last enemy, so above 0 means the first hit after a wall.
	if relic(RELIC_BANK):
		n = n * 2 if s.banks > 0 else maxi(1, n - 1)
	return n


## The dash's angle as the aim line eases after the finger (combat.gd aim_follow), or NAN while the line is glued
## to the finger, as it is on the high sensitivity.
func eased_turn() -> float:
	return drag.turn if drag and not is_nan(drag.turn) and (SENSE[sense][2] > 0 or easy) else NAN


## The pull of the finger as the first step of a dash, or null when it is too short.
func pull(turn := 0.0) -> Step:
	if not drag:
		return null
	var x := drag.a.x - drag.b.x
	var y := drag.a.y - drag.b.y
	var len := hypot(x, y)
	if len < CANCEL_R:
		return null
	x /= len
	y /= len
	var eased := eased_turn()
	if not is_nan(eased):
		x = cos(eased)
		y = sin(eased)
	if turn:
		var a := atan2(y, x) + turn
		x = cos(a)
		y = sin(a)
	var o := Step.new()
	o.x = x
	o.y = y
	o.left = reach() * minf(1, len / full_pull())
	return o


## What is left of a step is stopping distance, so it behaves like energy under constant friction.
## A preview runs to the end and remembers damage. Without it only `most` segments are worked out.
func path(state: Step, origin: Pt, preview := false, most := 1) -> Array[Seg]:
	var out: Array[Seg] = []
	if not state:
		return out
	var len := hypot(state.x, state.y)
	var x := state.x / len
	var y := state.y / len
	var left := state.left
	var health := {}
	var a := Pt.new(origin.x, origin.y)
	var warped := state.warped
	var ric := state.ric
	var banks := state.banks
	var touch := state.near
	var through: Array = state.through.duplicate()
	var limit := 18 if preview else most
	for j in 18:
		if left <= .01 or out.size() >= limit:
			break
		var d := left
		var kind := ""
		var nx := 0.0
		var ny := 0.0
		var foe: Foe = null
		var rock: Rock = null
		for w in edges:
			var dot := x * w.nx + y * w.ny
			if dot >= -1e-7:
				continue
			var t := maxf(0, -inset(a, w) / dot)
			if t < d:
				d = t
				kind = "wall"
				nx = w.nx
				ny = w.ny
		for r in rocks:
			var h := ray_rock(r, a, x, y)
			if h.size() and h[0] < d:
				d = h[0]
				kind = "rock"
				rock = r
				nx = h[1]
				ny = h[2]
		if not warped:
			for g in gates:
				var h := _touch(a, x, y, g, g.r, 0, d)
				if h.size():
					d = h[0]
					kind = "gate"
					rock = g
					nx = h[1]
					ny = h[2]
		var wide := width()
		for e in foes:
			if health.get(e, e.h) <= 0 or through.has(e):
				continue
			var h := _touch(a, x, y, e, e.r + wide, .001, d)
			if h.size():
				d = h[0]
				# Blocked only where the dash actually meets the guard, not by where it set off from.
				kind = "enemy" if vulnerable(e, Pt.new(a.x + x * d, a.y + y * d)) and not ward(e) else "shield"
				foe = e
				rock = null
				nx = h[1]
				ny = h[2]
		var seg := Seg.new()
		seg.a = a
		seg.b = Pt.new(a.x + x * d, a.y + y * d)
		seg.d = d
		seg.ric = ric
		seg.kind = kind
		seg.foe = foe
		seg.rock = rock
		seg.energy = left
		seg.banks = banks
		seg.nx = nx
		seg.ny = ny
		if d > .0001:
			out.append(seg)
		if preview and kind == "enemy" and foe.type != 12:
			health[foe] = health.get(foe, foe.h) - direct_damage(foe, seg)
		a = seg.b
		left -= d
		if kind.is_empty() or left < .001:
			break
		if kind == "enemy" and fever > 0:
			# A fever dash strikes the foe and runs on straight through it, losing a little.
			through.append(foe)
			banks = 0
			left *= 1 - FEVER_DRAG
		elif kind == "gate":
			warped = true
			touch = null
			var g := gates[0] if gates[0] != rock else gates[1]
			a = Pt.new(g.x, g.y)
			seg.exit = a
		else:
			# Three contacts in a row with almost no travel between them: wedged.
			# The sum of the last two normals points away from both surfaces.
			var gap := (touch.gap if touch else 0.0) + d
			var tight := touch.n + 1 if touch and gap < 30 else 1
			if tight >= 3:
				var ex := nx + touch.nx
				var ey := ny + touch.ny
				if hypot(ex, ey) < .05:
					var side := -1.0 if y * nx - x * ny < 0 else 1.0
					ex = -ny * side
					ey = nx * side
				var l := hypot(ex, ey)
				x = ex / l
				y = ey / l
				seg.pinned = true
			else:
				var dot := x * nx + y * ny
				x -= 2 * dot * nx
				y -= 2 * dot * ny
			# Only a straight run passes through: after a bounce the same foe can be struck again.
			through = []
			touch = Near.new()
			touch.nx = nx
			touch.ny = ny
			touch.n = 0 if seg.pinned else tight
			ric = true
			seg.bounced = true
			seg.wall = kind == "wall" or rock != null and rock.barrier
			if kind == "enemy":
				banks = 0
			elif seg.wall:
				banks = mini(3, banks + 1)
			left *= minf(.99, .82 + .035 * levels[0] + .03 * (1 if field == 1 or field == 2 else 0)) if seg.wall else .90 if kind == "enemy" else .78
		if left <= 2:
			break
		var next := Step.new()
		next.x = x
		next.y = y
		next.left = left
		next.warped = warped
		next.ric = ric
		next.banks = banks
		next.near = touch
		next.through = through
		seg.next = next
	return out


func _touch(a: Pt, x: float, y: float, o: Pt, r: float, least: float, d: float) -> Array:
	var u := a.x - o.x
	var v := a.y - o.y
	var b := u * x + v * y
	var q := b * b - u * u - v * v + r * r
	# Sliding along a body it already touches is not a new hit.
	if q <= 0 or b >= -.5:
		return []
	var t := maxf(least, -b - sqrt(q))
	if t >= d:
		return []
	var z := hypot(u + x * t, v + y * t)
	if z == 0:
		z = 1
	return [t, (u + x * t) / z, (v + y * t) / z]

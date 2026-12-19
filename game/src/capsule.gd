extends RefCounted
## The hero capsule: what it holds, the odds shown to the player, the pity counter and the reveal timing.
## Paid in diamonds. It never touches the fight's shared random source; the caller passes its own.
## Three tiers and the timing follow the RevealMove art (ToyStudio/Capsule/RevealMove/적용.md).
## A draw of a hero already owned gives that hero's shards; shards and coins level the hero (core.gd LEVEL_*).

const COST_ONE := 30
const COST_TEN := 270
## With nothing 에픽 or better in this many draws, this draw is 에픽 or better.
const PITY := 10
## 일반 blue and plain, 에픽 purple with one star, 전설 gold with three stars and a red band.
const GRADES := ["일반", "에픽", "전설"]
## The tier's colour: the capsule's top, its light and its badge.
const GRADE_INK := ["#5fb4ff", "#b07cff", "#ffc94a"]
## The art's sheet name for each tier.
const SHEET := ["blue", "purple", "gold"]
## The capsule's bottom half.
const CREAM := "#fff4d6"
## What a repeat turned into before shards. No longer paid; a hero at the top level turns shards into coins instead.
const DUPE_COINS := [50, 80, 120]
## Shards a draw gives once its hero is owned, by grade. The first draw of a hero brings the hero itself.
## Rarer heroes give more, so each hero gets about the same shards from the capsule over time.
const SHARDS := [10, 20, 40]
## kind, hero index, weight out of 1000, grade. Weights out of 1000 keep every shown percent exact.
## Every draw is a hero. 일반 holds the duck and the heroes sold for coins, so every hero can level from the capsule.
## A "coin" kind (coins in place of the hero) still works if one is added back.
const POOL := [
	["hero", 0, 190, 0],
	["hero", 1, 190, 0],
	["hero", 5, 190, 0],
	["hero", 7, 190, 0],
	["hero", 2, 70, 1],
	["hero", 6, 70, 1],
	["hero", 4, 60, 1],
	["hero", 3, 40, 2]]
## Heroes found only in the capsule. The rest are bought with coins.
const HEROES := [2, 6, 4, 3]

# Reveal timing. The machine and the capsule run at 24 frames a second, the heroes at 20.
const FPS := 24.0
const HERO_FPS := 20.0
## One draw: the machine plays its frames 25 to 60 from the start, and the capsule's own frame 1 comes 25 frames in.
const MACHINE_FIRST := 25
const MACHINE_FRAMES := 36
const ONE_LEAD := 25
## The capsule's own frames: 1-14 it flies in, 15-38 it glows and shakes, 39-48 it opens, 49 it rests.
const APPROACH := 14
const GLOW := 15
const OPEN := 39
const REST := 49
## The hero stands up at capsule frame 41 and plays its 32 frames from 44.
const HERO_IN := 41
const HERO_GO := 44
const HERO_FRAMES := 32
## The prize's name and the button come up at this capsule frame.
const NAME_AT := 56
## Ten draws: the machine pours for 36 frames, the capsules gather for 18, then each opens 2 frames after the last,
## starting from its frame 14. A 전설 waits 11 frames more and rests 7 frames at its frame 37.
const TEN_POUR := 36
const TEN_GATHER := 18
const TEN_GAP := 2
const LEGEND_WAIT := 11
const LEGEND_HOLD_AT := 37
const LEGEND_HOLD := 7


static func weight_sum(sure: bool) -> int:
	var n := 0
	for o in POOL:
		if not sure or o[3] >= 1:
			n += o[2]
	return n


## Percent of one entry, as a player reads it. sure: the pity draw, 에픽 or better only.
static func percent(i: int, sure := false) -> float:
	if sure and POOL[i][3] < 1:
		return 0.0
	return 100.0 * POOL[i][2] / weight_sum(sure)


static func grade_percent(g: int) -> float:
	var n := 0
	for o in POOL:
		if o[3] == g:
			n += o[2]
	return 100.0 * n / weight_sum(false)


## One draw. pity is how many draws in a row gave nothing 에픽 or better before this one.
static func roll(rng: RandomNumberGenerator, pity: int) -> int:
	var sure := pity + 1 >= PITY
	var at := rng.randi_range(0, weight_sum(sure) - 1)
	for i in POOL.size():
		if sure and POOL[i][3] < 1:
			continue
		at -= POOL[i][2]
		if at < 0:
			return i
	return POOL.size() - 1


static func grade_of_hero(hero: int) -> int:
	for o in POOL:
		if o[0] == "hero" and o[1] == hero:
			return o[3]
	return 0


## The hero's frame, 0 to 31, at capsule frame c.
static func hero_frame(c: float) -> int:
	return mini(HERO_FRAMES - 1, roundi(maxf(0, c - HERO_GO) * HERO_FPS / FPS))


## Seconds from the start of a single draw until the name is up.
static func one_reveal() -> float:
	return (ONE_LEAD + NAME_AT) / FPS


## When each of ten capsules starts playing from its frame 14, in frames from the start, by slot.
## They open in slot order, every 전설 after the rest; the last 전설 waits a beat more.
static func ten_starts(grades: Array) -> Array:
	var order := []
	for k in grades.size():
		order.append(k)
	order.sort_custom(func(a: int, b: int) -> bool: return (100 if grades[a] >= 2 else 0) + a < (100 if grades[b] >= 2 else 0) + b)
	var out := []
	out.resize(grades.size())
	for i in order.size():
		var k: int = order[i]
		out[k] = TEN_POUR + TEN_GATHER + i * TEN_GAP + (LEGEND_WAIT if grades[k] >= 2 else 0)
	return out


## Capsule frame at frame f of a ten-draw, for a capsule that starts at s. A 전설 rests at frame 37 for a moment.
static func ten_frame(f: float, s: int, legend: bool) -> float:
	# Until its turn it waits at frame 14, full size and still cream.
	var c := maxf(APPROACH, APPROACH + f - s)
	if legend and c > LEGEND_HOLD_AT:
		c = maxf(LEGEND_HOLD_AT, c - LEGEND_HOLD)
	return c


## Seconds from the start of ten draws until the summary is up.
static func ten_reveal(grades: Array) -> float:
	var last := 0.0
	var starts := ten_starts(grades)
	for k in grades.size():
		last = maxf(last, starts[k] + NAME_AT - APPROACH + (LEGEND_HOLD if grades[k] >= 2 else 0))
	return last / FPS

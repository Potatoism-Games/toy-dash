extends RefCounted
## Treasures (보물): kept for good, a few worn at a time, and each changes how a run plays more than how strong it is.
## They come from the treasure draw (coins or diamonds) and from chapter-star gifts. A copy already held levels it up.
## The in-run picks after a chapter boss are 유물 (RELIC_INFO in core.gd), a different thing.
## Nothing here touches the fight's shared random source; the caller passes its own.

## id (save key and art name), name, grade (0 레어, 1 에픽, 2 전설), kind, one value table per level 1-5,
## and the stand-in: a cell of art/ui/icons.webp, or "magnet" for the magnet prop, until art/ui/treasure/<id>.webp exists.
## The table's values are the ones the fight reads (core.gd tre_value), so the line on screen is the rule.
## Raised so a grade is a clear step (레어 changes a rule, 에픽 adds damage, 전설 a big hit or a saved heart). Level 1 was:
## bird every 4.0 s, rocket 80 px 2 dmg, bomb 44 px 1 dmg, lunch 1 heart at level 2, hammer 1 dmg after 3 in a dash,
## thunder 1 dmg.
const LIST := [
	["bird", "태엽 새", 1, "공격", [3.2, 2.9, 2.6, 2.3, 2.0], [1, 1, 1, 1, 1], 3],
	["hammer", "장난감 망치", 2, "공격", [90, 100, 110, 120, 130], [2, 2, 2, 3, 3], 4],
	["rocket", "왕관 폭죽", 1, "공격", [90, 100, 110, 120, 130], [3, 3, 4, 4, 5], 33],
	["bomb", "깜짝 폭탄", 1, "공격", [56, 62, 68, 74, 80], [2, 2, 2, 3, 3], 1],
	["thunder", "천둥 구슬", 2, "공격", [3, 3, 4, 4, 5], [2, 2, 3, 3, 4], 11],
	["bubble", "비눗방울", 2, "생존", [3, 2, 2, 1, 1], [0, 0, 1, 1, 2], 7],
	["doll", "오뚝이", 2, "생존", [1, 1, 2, 2, 3], [1.5, 2.5, 2.5, 3.5, 3.5], 38],
	["wheel", "보조 바퀴", 0, "규칙", [30, 40, 50, 60, 70], [0, 0, 0, 0, 0], 13],
	["key", "태엽 열쇠", 0, "규칙", [4, 5, 6, 7, 8], [0, 0, 0, 0, 0], 14],
	["spring", "용수철 신발", 0, "규칙", [10, 13, 16, 20, 25], [0, 0, 0, 0, 0], 8],
	["rattle", "딸랑이", 0, "규칙", [.3, .5, .7, .9, 1.2], [0, 0, 0, 0, 0], 37],
	["magnet", "말굽 자석", 0, "수집", [0, 3, 6, 9, 12], [0, 0, 0, 0, 0], "magnet"],
	["pig", "돼지 저금통", 0, "수집", [10, 15, 20, 25, 30], [0, 0, 0, 0, 0], 50],
	["lunch", "도시락", 1, "생존", [1, 2, 2, 3, 3], [5, 10, 10, 15, 20], 20]]
const BIRD := 0
const HAMMER := 1
const ROCKET := 2
const BOMB := 3
const THUNDER := 4
const BUBBLE := 5
const DOLL := 6
const WHEEL := 7
const KEY := 8
const SPRING := 9
const RATTLE := 10
const MAGNET := 11
const PIG := 12
const LUNCH := 13

## The hammer's quake needs this many foes struck in one dash. The bomb goes off this long after the dash leaves it.
const HAMMER_HITS := 2
const BOMB_FUSE := .6
## The bubble's pop reaches this far. The pig counts combos from this size.
const BUBBLE_R := 110.0
const PIG_FROM := 5

## Copies held for level 1-5. A copy past the last is paid out in coins by grade instead.
const LEVEL_AT := [1, 2, 3, 5, 8]
const SPARE_COINS := [60, 120, 300]
## Slots to wear them in: the first is open, the others open at this many chapter stars.
const SLOT_STARS := [0, 6, 18]
## Gifts for chapter stars: [stars, treasure]. A gift already held is one more copy.
const GIFTS := [[3, BIRD], [8, SPRING], [15, BUBBLE], [24, HAMMER], [36, DOLL], [50, THUNDER]]

## The draw. Weights out of 1000 keep every shown percent exact: 레어 6 x 100, 에픽 4 x 75, 전설 4 x 25.
const WEIGHT := [100, 75, 25]
## The same names as the hero capsule. The first was 일반; a grade is never saved, so old saves read the same.
const GRADES: Array = preload("res://src/capsule.gd").GRADES
## With no 전설 in this many draws, the next one is 전설.
const PITY := 30
const COIN_ONE := 300
const COIN_TEN := 2700
const DIA_ONE := 20
const DIA_TEN := 180


static func count() -> int:
	return LIST.size()


static func index_of(id: String) -> int:
	for i in LIST.size():
		if LIST[i][0] == id:
			return i
	return -1


## The level that many copies give, 0 for none.
static func level(copies: int) -> int:
	var lv := 0
	for need in LEVEL_AT:
		if copies >= need:
			lv += 1
	return lv


## Copies still needed for the next level, or 0 at the top.
static func to_next(copies: int) -> int:
	for need in LEVEL_AT:
		if copies < need:
			return need - copies
	return 0


static func weight_sum(sure: bool) -> int:
	var n := 0
	for o in LIST:
		if not sure or o[2] == 2:
			n += WEIGHT[o[2]]
	return n


## Percent of one treasure as a player reads it. sure: the pity draw, 전설 only.
static func percent(i: int, sure := false) -> float:
	if sure and LIST[i][2] != 2:
		return 0.0
	return 100.0 * WEIGHT[LIST[i][2]] / weight_sum(sure)


static func grade_percent(g: int) -> float:
	var n := 0
	for o in LIST:
		if o[2] == g:
			n += WEIGHT[g]
	return 100.0 * n / weight_sum(false)


## One draw. pity is how many draws in a row gave no 전설 before this one.
static func roll(rng: RandomNumberGenerator, pity: int) -> int:
	var sure := pity + 1 >= PITY
	var at := rng.randi_range(0, weight_sum(sure) - 1)
	for i in LIST.size():
		if sure and LIST[i][2] != 2:
			continue
		at -= WEIGHT[LIST[i][2]]
		if at < 0:
			return i
	return LIST.size() - 1


## What treasure i does at level lv (1-5), in one short line. The numbers are the fight's own.
static func line(i: int, lv: int) -> String:
	var a: Variant = LIST[i][4][lv - 1]
	var b: Variant = LIST[i][5][lv - 1]
	match i:
		BIRD:
			return "%s초마다 유도탄 1발" % _num(a)
		HAMMER:
			return "%d명 이상 치면 착지 쿵  범위 %d 피해 %d" % [HAMMER_HITS, a, b]
		ROCKET:
			return "왕관 적과 미니 보스가 펑  범위 %d 피해 %d" % [a, b]
		BOMB:
			return "돌진한 자리에 폭탄  범위 %d 피해 %d" % [a, b]
		THUNDER:
			return "웨이브 첫 타격이 번개로  %d명 피해 %d" % [a, b]
		BUBBLE:
			return ("매 웨이브" if a == 1 else "%d웨이브마다" % a) + " 공격 한 번 막기" + ("  터지면 피해 %d" % b if b else "")
		DOLL:
			return "한 판 한 번 하트 %d칸으로 부활  무적 %s초" % [a, _num(b)]
		WHEEL:
			return "마지막 하트일 때 충전 %d%% 빨리" % a
		KEY:
			return "웨이브 시작 %d초 동안 충전 2배" % a
		SPRING:
			return "벽에 튕기면 돌진 %d%% 충전" % a
		RATTLE:
			return "콤보 시간 +%s초" % _num(a)
		MAGNET:
			return "웨이브 끝에 경험치 모두 끌어오기" + ("  경험치 +%d%%" % a if a else "")
		PIG:
			return "콤보 %d 이상이 끝나면 콤보의 %d%% 코인" % [PIG_FROM, a]
		LUNCH:
			return "챕터 보스를 잡으면 하트 %d칸  가득하면 %d 코인" % [a, b]
	return ""


static func _num(v: Variant) -> String:
	return str(int(v)) if float(v) == floorf(float(v)) else "%.1f" % float(v)

extends "res://src/effects.gd"
## Leaderboard data. Every run is kept on this device; on the web, signed-in players also send their best to the
## online board (src/online.gd, release/firestore.rules scores and weeks), and the local board is the offline fallback.

const BOARD_KEEP := 200
const NAME_MAX := 8
const NOBODY := "탐험가"

## id, name, line. The day picks one.
const DAILY_RULES := [
	["dash", "돌진 +1", "돌진을 한 번 더 쓸 수 있어요"],
	["augs", "증강 2개", "증강 둘을 들고 시작해요"],
	["glass", "하트 2칸", "하트는 적지만 점수 +50%"],
	["rich", "코인 2배", "모으는 코인이 두 배예요"],
	["crowd", "적이 우르르", "적이 1.5배, 점수 +30%"],
	["quick", "빠른 충전", "돌진이 두 배 빨리 차올라요"],
	["trick", "묘기 잔치", "연속 처치, 반사 처치 점수 3배"],
	["boss", "보스 연전", "모든 웨이브에 보스가 나와요"]]
## Achievements are ladders: each step has a higher goal and pays diamonds once, in order, so a player claims the
## same achievement again and again as they climb. id (what counts, also the save key), title (%s is the goal),
## tab (0 fight, 1 growth), goals, and the old one-time achievements by step: a save that was paid one of those
## (feats_paid, coins) has that step and every step under it claimed, so nothing pays twice.
## skills, coins and stamps are new counts and start from zero; the rest read counts the save already kept.
const LADDERS := [
	["kills", "적 %s마리 처치", 0, [50, 500, 2000, 5000, 10000, 20000, 40000, 70000, 100000], {"k50": 0, "k500": 1}],
	["wave", "웨이브 %s 도달", 0, [5, 10, 15, 20, 25, 30, 40, 50], {"w5": 0, "w15": 2, "w25": 4}],
	# A combo stops at FEVER_AT (20), so its ladder tops out there; the steps past it went to the fever ladder.
	["combo", "%s 콤보", 0, [5, 8, 12, 16, 20], {"c5": 0, "c12": 2}],
	["fevers", "피버 타임 %s번", 0, [1, 5, 20, 60, 150], {}],
	["bosses", "보스 %s번 처치", 0, [1, 10, 30, 60, 100, 200, 400], {"b1": 0, "b10": 1}],
	["elites", "엘리트 %s마리 처치", 0, [10, 50, 150, 400, 1000, 2500], {"e10": 0}],
	["dodges", "아슬아슬 %s번", 0, [10, 50, 150, 400, 1000], {"v10": 0}],
	["sweeps", "왕관 쓸어 담기 %s번", 0, [1, 5, 20, 60, 150], {"s1": 0}],
	["skills", "스킬 %s번 쓰기", 0, [10, 50, 200, 500, 1500, 4000], {}],
	["pairs", "궁합 %s쌍 모으기", 0, [1, 2, 3, 4], {"p1": 0}],
	["coins", "코인 %s개 줍기", 1, [1000, 5000, 20000, 60000, 150000, 400000], {}],
	["chests", "보물 상자 %s번", 1, [5, 20, 60, 150, 400], {"t5": 0}],
	["buys", "상인 거래 %s번", 1, [3, 15, 50, 150, 400], {"m3": 0}],
	["heroes", "친구 %s명 모으기", 1, [4, 8, 12, 15], {"h4": 0, "h8": 1}],
	["levels", "레벨 업 %s번", 1, [5, 15, 30, 60, 100, 150], {}],
	["draws", "뽑기 %s번", 1, [10, 30, 100, 300, 1000], {}],
	["dailies", "오늘의 도전 %s번 성공", 1, [1, 3, 7, 15, 30, 60, 100], {"d3": 1}],
	["runs", "탐험 %s번", 1, [10, 50, 150, 400, 1000, 2000], {}],
	["stamps", "출석 도장 %s개", 1, [7, 14, 30, 60, 100, 200, 365], {}]]
## Diamonds for each step, by step. Goals grow about 2-3 times a step, so the pay slows down fast after the first weeks.
const LADDER_DIA := [3, 5, 5, 8, 10, 15, 20, 25, 30]
const LADDER_TABS := ["전투", "성장"]
## The stamp board: seven days, then it starts again. A missed day does not reset it: the next visit stamps the next day.
## [diamonds, coins] for days 1-7: 65 diamonds and 450 coins a week. Day 7 is diamonds only (the card's big diamond).
const STAMP_GIFTS := [[5, 0], [0, 100], [5, 0], [0, 150], [5, 0], [0, 200], [50, 0]]
const DAILY_STARTS := [1, 3, 5, 7, 9, 11]
const DAILY_WAVES := 5
const DAILY_PRIZE := 100
## Each day in a row adds this much, up to the cap.
const DAILY_STEP := 20
const DAILY_STEPS := 5

## Days since 1970 in local time. Tests replace it.
var day_now: Callable = func() -> int:
	return floori((Time.get_unix_time_from_system() + Time.get_time_zone_from_system().bias * 60) / 86400.0)
## Seconds since 1970 in local time. Tests replace it.
var local_now: Callable = func() -> float:
	return Time.get_unix_time_from_system() + Time.get_time_zone_from_system().bias * 60
var board_data: Dictionary = {}
## Achievements already done, so each is announced once per launch.
var feats_known := {}
## The last claim, for a short flash on its row: ladder id ("" for 모두 받기), when, diamonds.
var feat_flash := {}
## When today's stamp went down, for its little drop.
var stamp_at := -9.0
var board_run: Dictionary = {}
var board_note := ""
## Words a name may not hold (data only).
const Names := preload("res://src/names.gd")
## Look-alike digits and marks read as Latin letters, and Cyrillic or Greek letters that look Latin.
const LEET := {"0": "o", "1": "i", "!": "i", "|": "i", "3": "e", "4": "a", "@": "a", "5": "s", "$": "s", "7": "t", "+": "t",
	"8": "b", "9": "g", "6": "g", "2": "z"}
const LOOKS := {"а": "a", "е": "e", "о": "o", "р": "p", "с": "c", "х": "x", "у": "y", "к": "k", "м": "m", "т": "t", "н": "h",
	"в": "b", "і": "i", "ѕ": "s", "ο": "o", "α": "a", "ν": "v", "τ": "t", "ι": "i", "κ": "k"}
## A Hangul syllable's initial consonant, in Unicode order.
const LEADS := "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"

## Hits taken in this run (combat.gd hurt), sent with the run's stats.
var run_hits := 0

## A name that holds a bad word or looks official (src/names.gd). Spacing, digits, marks, look-alike letters
## and full-width letters do not hide a word; bare jamo shorthand (ㅅㅂ, ㅅ발) counts, clean syllables (수박) do not.
static func name_bad(v: Variant) -> bool:
	var ko := ""
	var heads := ""
	var bare := false
	var en := ""
	var plain := ""
	var flat := ""
	for one in str(v if v != null else "").to_lower():
		var ch: String = one
		var c := ch.unicode_at(0)
		if c >= 0xff01 and c <= 0xff5e:
			ch = String.chr(c - 0xfee0).to_lower()
		ch = LOOKS.get(ch, ch)
		c = ch.unicode_at(0)
		if c >= 0xac00 and c <= 0xd7a3:
			ko += ch
			@warning_ignore("integer_division")
			heads += LEADS[(c - 0xac00) / 588]
		elif c >= 0x3131 and c <= 0x318e:
			ko += ch
			heads += ch
			bare = true
		elif c >= 97 and c <= 122:
			en += ch
			plain += ch
		elif LEET.has(ch):
			en += LEET[ch]
		if c > 32 and ch != "　":
			flat += ch
	for w in Names.KO:
		if ko.contains(w):
			return true
	if bare:
		for w in Names.JAMO:
			if heads.contains(w):
				return true
	for w in Names.EN:
		if en.contains(w) or plain.contains(w):
			return true
	if en in Names.EN_WHOLE or plain in Names.EN_WHOLE:
		return true
	for w in Names.RESERVED:
		if ko.contains(w) or en.contains(w) or plain.contains(w):
			return true
	for w in Names.RESERVED_START:
		var rest := flat.substr(w.length(), 1)
		if flat.begins_with(w) and not (rest >= "a" and rest <= "z" and rest.length() == 1):
			return true
	return false


static func clean_name(v: Variant) -> String:
	var out := ""
	for ch in str(v if v != null else ""):
		out += " " if ch.unicode_at(0) <= 32 or ch.unicode_at(0) == 127 or ch == " " or ch == "　" else "" if ch.unicode_at(0) in [0x200b, 0x200c, 0x200d, 0xfeff] else ch
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges().left(NAME_MAX).strip_edges()


## The same challenge for everyone on the same day: a start wave, so an arena, and one rule.
static func daily_of(day: int) -> Dictionary:
	var h := (day * 2654435761 + 1013904223) & 0xFFFFFFFF
	var mix := func() -> int:
		h = ((h ^ (h >> 15)) * 2246822519 + 3266489917) & 0xFFFFFFFF
		return h >> 8
	var start: int = DAILY_STARTS[mix.call() % DAILY_STARTS.size()]
	var rule: Array = DAILY_RULES[mix.call() % DAILY_RULES.size()]
	var pool := range(LIMIT.size()).filter(func(k: int) -> bool: return LIMIT[k] > 0)
	var a: int = pool.pop_at(mix.call() % pool.size())
	var b: int = pool[mix.call() % pool.size()]
	return {"day": day, "start": start, "goal": start + DAILY_WAVES, "rule": rule[0], "title": rule[1], "line": rule[2], "augs": [a, b]}


## Today's record, cleared when the date has changed.
func daily_today() -> Dictionary:
	var day: int = day_now.call()
	if daily_day != day:
		daily_day = day
		daily_best = 0
		daily_paid = false
	return daily_of(day)


func feat_value(kind: String) -> int:
	match kind:
		"kills": return life_kills
		"combo": return best_combo
		"wave": return best
		"bosses": return life_bosses
		"dodges": return life_dodges
		"heroes": return owned.size()
		"dailies": return daily_wins
		"elites": return life_elites
		"pairs": return best_pairs
		"chests": return life_chests
		"sweeps": return life_sweeps
		"buys": return life_buys
		"skills": return life_skills
		"coins": return life_coins
		"fevers": return life_fevers
		"stamps": return stamp_count
		"draws": return draws
		"runs": return plays
		"levels":
			var n := 0
			for lv in hero_lv:
				n += lv - 1
			return n
	return 0


## 12,345. (Was in screens.gd; the ladders need it here.)
static func commas(n: int) -> String:
	var t := str(n)
	var i := t.length() - 3
	while i > 0:
		t = t.insert(i, ",")
		i -= 3
	return t


static func ladder_of(id: String) -> Array:
	for l in LADDERS:
		if l[0] == id:
			return l
	return []


## Steps of ladder l already claimed. All claimed: the ladder is done. An old one-time achievement in feats_paid
## counts as its step claimed, with every step under it, so old saves and cloud merges never pay one twice.
func feat_step(l: Array) -> int:
	var s := whole(feat_tier.get(l[0], 0))
	for old in l[4]:
		if feats_paid.has(old):
			s = maxi(s, l[4][old] + 1)
	return mini(s, l[3].size())


## The goal of the next step, or 0 once every step is claimed.
func feat_goal(l: Array) -> int:
	var s := feat_step(l)
	return l[3][s] if s < l[3].size() else 0


## The step after the claimed ones is reached and waits to be claimed.
func feat_ready(l: Array) -> bool:
	var goal := feat_goal(l)
	return goal > 0 and feat_value(l[0]) >= goal


## Steps reached and not yet claimed, over every ladder (each can wait more than one).
func feats_ready(tab := -1) -> int:
	var n := 0
	for l in LADDERS:
		if tab < 0 or l[2] == tab:
			var have := feat_value(l[0])
			for s in range(feat_step(l), l[3].size()):
				if have >= l[3][s]:
					n += 1
	return n


## Every step claimed so far, and every step there is.
func feats_claimed() -> int:
	var n := 0
	for l in LADDERS:
		n += feat_step(l)
	return n


func feats_total() -> int:
	var n := 0
	for l in LADDERS:
		n += l[3].size()
	return n


static func feat_title(l: Array, goal: int) -> String:
	return l[1] % commas(goal)


## Announces steps reached since the last look. Quiet the first time, at launch.
func feats_check(quiet := false) -> void:
	for l in LADDERS:
		var have := feat_value(l[0])
		for s in l[3].size():
			var key := "%s%d" % [l[0], s]
			if have >= l[3][s] and s >= feat_step(l) and not feats_known.has(key):
				feats_known[key] = true
				# A new enemy tip on screen keeps its place.
				if not quiet and not (msg.get("line", "") and msg.end > clock):
					note("업적 달성  %s" % feat_title(l, l[3][s]), ICE)
					chime([784, 1046], .05, .03)


## The next unreached step closest to done, as [ladder, goal], or [] when all are reached.
func feat_next() -> Array:
	var near: Array = []
	var most := -1.0
	for l in LADDERS:
		var goal := feat_goal(l)
		if goal and not feat_ready(l):
			var part := feat_value(l[0]) / float(goal)
			if part > most:
				most = part
				near = [l, goal]
	return near


## One line for the result screen: rewards waiting, or the next achievement.
func feat_line() -> String:
	var ready := feats_ready()
	if ready:
		return "받을 업적 보상 %d개" % ready
	var f := feat_next()
	return "다음 업적  %s  %s / %s" % [feat_title(f[0], f[1]), commas(mini(feat_value(f[0][0]), f[1])), commas(f[1])] if f.size() else ""


## Claims the next step of one ladder. A step that was an old achievement is also kept in feats_paid, so an older
## build or a cloud merge never pays it again. Gives the diamonds paid, 0 when nothing was ready.
func feat_claim(id: String) -> int:
	var l := ladder_of(id)
	if l.is_empty() or not feat_ready(l):
		return 0
	var s := feat_step(l)
	feat_tier[id] = s + 1
	for old in l[4]:
		if l[4][old] == s and not feats_paid.has(old):
			feats_paid.append(old)
	var gift: int = LADDER_DIA[mini(s, LADDER_DIA.size() - 1)]
	dia += gift
	feat_flash = {"id": id, "at": ui_time, "dia": gift}
	save()
	if not cue("ui_claim"):
		sample("handleCoins", .16)
		chime([523, 659, 784], .055, .03)
	return gift


## Claims every step waiting on one tab, in ladder order. Gives the diamonds paid.
func feat_claim_all(tab: int) -> int:
	var paid := 0
	for l in LADDERS:
		if l[2] == tab:
			while feat_ready(l):
				var s := feat_step(l)
				feat_tier[l[0]] = s + 1
				for old in l[4]:
					if l[4][old] == s and not feats_paid.has(old):
						feats_paid.append(old)
				paid += LADDER_DIA[mini(s, LADDER_DIA.size() - 1)]
	if paid:
		dia += paid
		feat_flash = {"id": "", "at": ui_time, "dia": paid}
		save()
		if not cue("ui_claim"):
			sample("handleCoins", .16)
			chime([523, 659, 784, 1046], .055, .03)
	return paid



## The streak as it stands today: still alive if the last clear was today or yesterday.
func daily_run() -> int:
	return daily_streak if daily_last_win >= day_now.call() - 1 else 0


## Three different missions for the day, the same for everyone.
static func missions_of(day: int) -> Array:
	var h := (day * 1103515245 + 12345) & 0x7FFFFFFF
	var pool := range(MISSIONS.size())
	var out := []
	for i in 3:
		h = (h * 1103515245 + 12345) & 0x7FFFFFFF
		out.append(pool.pop_at((h >> 8) % pool.size()))
	return out


## Start a fresh set of missions when the date has changed.
func missions_today() -> Array:
	var day: int = day_now.call()
	if mission_day != day:
		mission_day = day
		mission_got = [0, 0, 0]
		mission_paid = [false, false, false]
	return missions_of(day)


## How long until today's challenge turns into tomorrow's.
func daily_left() -> String:
	var left := 86400 - posmod(floori(local_now.call()), 86400)
	@warning_ignore("integer_division")
	var hours := left / 3600
	@warning_ignore("integer_division")
	var minutes := left % 3600 / 60
	if hours:
		return "새 도전까지 %d시간 %d분" % [hours, minutes]
	return "새 도전까지 %d분" % maxi(1, minutes)


## What clearing today pays. Today's clear already counts once it is in.
func daily_prize() -> int:
	var n := daily_run() if daily_paid else daily_run() + 1
	return DAILY_PRIZE + DAILY_STEP * mini(n - 1, DAILY_STEPS)


## Diamonds for a rewarded ad from the lobby: AD_DIA each, AD_DIA_MAX a day, counted again from each new day
## (day_now, the same day as attendance and the daily challenge). The no-ads pack pays them without an ad.
const AD_DIA := 5
const AD_DIA_MAX := 6
var ad_dia_at := -9.0


## Ad diamonds still to take today.
func ad_dia_left() -> int:
	if ad_dia_day != day_now.call():
		return AD_DIA_MAX
	return clampi(AD_DIA_MAX - ad_dia_n, 0, AD_DIA_MAX)


## Pays one ad's diamonds. False when today's are all taken.
func ad_dia_pay() -> bool:
	if ad_dia_left() <= 0:
		return false
	var day: int = day_now.call()
	ad_dia_n = ad_dia_n + 1 if ad_dia_day == day else 1
	ad_dia_day = day
	dia += AD_DIA
	ad_dia_at = ui_time
	save()
	if not cue("ui_claim"):
		sample("handleCoins", .16)
		chime([523, 659, 784], .055, .03)
	return true


## Today has no stamp yet.
func stamp_due() -> bool:
	return attend_day != day_now.call()


## Stamps today's box on the board and pays its gift. True when it stamped just now; once a day.
## attend_day keeps its old meaning (the last day attendance paid), so a save that already took today's
## attendance under the old banner cannot stamp again today.
func stamp() -> bool:
	if not stamp_due():
		return false
	var gift: Array = STAMP_GIFTS[stamp_count % STAMP_GIFTS.size()]
	attend_day = day_now.call()
	stamp_count += 1
	dia += gift[0]
	bank += gift[1]
	stamp_at = ui_time
	save()
	return true


## The board as it stands: the total stamps when this board began, and how many of its boxes are stamped.
## A board whose 7th box was stamped today stays full until tomorrow, then a fresh one begins.
func stamp_board() -> Array:
	var n := STAMP_GIFTS.size()
	var start := stamp_count - stamp_count % n
	if not stamp_due() and stamp_count > 0 and stamp_count % n == 0:
		start -= n
	return [start, stamp_count - start]


## Which board this is, from 1.
func stamp_week() -> int:
	@warning_ignore("integer_division")
	return stamp_board()[0] / STAMP_GIFTS.size() + 1


## The 30-day pass (store.gd "pass30"): its diamonds at once when bought, then PASS_DAILY on the first visit of
## each of PASS_DAYS days. Missed days are gone, like a calendar. Buying again while it runs adds PASS_DAYS more.
## No server keeps time, so the device clock decides, but a day pays only after pass_day (the last day paid, or the day
## before the pass began) and before pass_end:
## turning the clock back pays nothing, and turning it forward pays one day early and then nothing until the clock
## passes that day again. However the clock moves, one purchase pays at most PASS_DAYS days.
## Attendance (stamp_due) only refuses a second stamp on the same day; the pass goes forward only.
const PASS_DAILY := 30
const PASS_DAYS := 30


## A purchase: 30 more days, from today or from the end of the days still running. A pass that starts now begins
## after yesterday, so a clock turned back from here finds no earlier day to pay.
func pass_add() -> void:
	var from := maxi(day_now.call(), pass_day + 1)
	if pass_end <= from:
		pass_day = from - 1
		pass_end = from
	pass_end += PASS_DAYS


## Today's diamonds are waiting.
func pass_due() -> bool:
	var today: int = day_now.call()
	return today > pass_day and today < pass_end


## Days the pass still pays, today included while today is unpaid. 0 when it has run out.
func pass_left() -> int:
	return maxi(0, pass_end - maxi(day_now.call(), pass_day + 1))


## Takes today's diamonds. True when it paid just now; once a day.
func pass_take() -> bool:
	if not pass_due():
		return false
	pass_day = day_now.call()
	dia += PASS_DAILY
	save()
	return true


## The first clear of each boss wave (5, 10, 15 ...) pays diamonds once. Daily runs do not count.
## Nothing here touches the fight: no random draw, no score, no hearts.
func boss_cleared() -> void:
	if room % 5 or room <= boss_paid or run_kit.has("daily"):
		return
	boss_paid = room
	dia += BOSS_DIA
	run_dia += BOSS_DIA


static func board_before(a: Dictionary, b: Dictionary) -> bool:
	if a.score != b.score:
		return a.score > b.score
	if a.wave != b.wave:
		return a.wave > b.wave
	return a.at < b.at


func board_open() -> Dictionary:
	if board_data.size():
		return board_data
	board_data = {"name": "", "runs": []}
	var v: Variant = read_json(board_path)
	if not v is Dictionary:
		return board_data
	board_data.name = clean_name(v.get("name"))
	if v.get("runs") is Array:
		for r in v.runs:
			var row := board_clean(r)
			if row.size():
				row.at = str(r.get("at", ""))
				row.daily = whole(r.get("daily"))
				board_data.runs.append(row)
	return board_data


## A save older than the board file can hold a best score the board never saw (the board came later, or its file is
## newer than the save). That best goes in as this device's record, so the ranking is not empty for a player who has
## played. Local only: it is not sent online (only board_submit sends, for a run just played). Called once at start,
## right after the save loads, so a score from a run played since never counts as an old best. A best that some
## record (a daily one too) already reaches is left alone.
func board_seed() -> void:
	if high <= 0:
		return
	for r in board_open().runs:
		if r.score >= high:
			return
	board_open().runs.append({"name": board_me(), "score": high, "wave": best, "hero": clampi(hero, 0, CAST.size() - 1), "lv": 0, "tre": [], "at": "",
		"daily": 0})
	board_open().runs.sort_custom(board_before)


## One record read from the local file or the online board, cleaned: {} when it cannot be shown.
static func board_clean(r: Variant) -> Dictionary:
	if not r is Dictionary or whole(r.get("score")) <= 0 or whole(r.get("hero")) >= CAST.size():
		return {}
	var title := clean_name(r.get("name"))
	return {"name": title if title and not name_bad(title) else NOBODY, "score": whole(r.score), "wave": whole(r.get("wave")), "hero": whole(r.get("hero")),
		"lv": board_lv(r.get("lv")), "tre": board_tre(r.get("tre"))}


## A record's hero level, 0 when it is missing or broken (records from before levels were kept).
static func board_lv(v: Variant) -> int:
	var lv := whole(v)
	return lv if lv >= 1 and lv <= LEVEL_MAX else 0


## A record's worn treasures as "id:level" ("bird:3"), the same ids the save uses, so a new treasure or a new order
## never changes an old record. Unknown ids, bad levels, repeats and anything past the slot count are dropped.
static func board_tre(v: Variant) -> Array:
	var out := []
	if not v is Array:
		return out
	var seen := {}
	for t in v:
		if out.size() >= Treasure.SLOT_STARS.size():
			break
		var part: PackedStringArray = str(t).split(":") if t is String else PackedStringArray()
		if part.size() != 2 or seen.has(part[0]) or Treasure.index_of(part[0]) < 0 or not part[1] in ["1", "2", "3", "4", "5"]:
			continue
		seen[part[0]] = true
		out.append(t)
	return out


## A record's treasures as [index, level] pairs, in the order they were worn.
static func board_worn(r: Dictionary) -> Array:
	return r.get("tre", []).map(func(t: String) -> Array:
		var part := t.split(":")
		return [Treasure.index_of(part[0]), int(part[1])])


## What one finished run sends to the online board: small, and only what the rules allow (release/firestore.rules
## scores). The server stamps the time; the account is the document's id. Daily runs are not sent.
## run: the run's stats for tools/review_board.cjs (fight seconds, kills, dashes, hits taken, skill uses, coins);
## online.gd adds the game version and web/online.js the check sum. Records from before the stats go up without one.
## A name the filter refuses goes up as the default name, so the run is not refused for it.
static func board_payload(r: Dictionary) -> Dictionary:
	var title := clean_name(r.get("name"))
	var out := {"name": title if title and not name_bad(title) else NOBODY, "score": int(r.score), "wave": int(r.wave), "hero": int(r.hero)}
	if r.get("run") is Dictionary:
		var run := {}
		for k in ["time", "kills", "dashes", "hits", "skills", "coins"]:
			run[k] = whole(r.run.get(k))
		out.run = run
	if r.get("lv", 0):
		out.lv = int(r.lv)
	if r.get("tre", []).size():
		out.tre = (r.tre as Array).duplicate()
	return out


func board_save() -> void:
	var d := board_open()
	d.runs.sort_custom(board_before)
	if d.runs.size() > BOARD_KEEP:
		d.runs.resize(BOARD_KEEP)
	write_json(board_path, d)


## One line per name: the best run of each. Friends can share a phone by changing the name.
## Daily runs only count on their own day's list.
func board_list(day := 0) -> Array:
	var seen := {}
	var runs: Array = board_open().runs.filter(func(r: Dictionary) -> bool: return r.daily == day)
	runs.sort_custom(board_before)
	return runs.filter(func(r: Dictionary) -> bool:
		if seen.has(r.name):
			return false
		seen[r.name] = true
		return true)


## This device's best run under its current name, daily runs left out, or {}.
func board_best() -> Dictionary:
	var mine := board_list().filter(func(r: Dictionary) -> bool: return r.name == board_me())
	return mine[0] if mine.size() else {}


func board_me() -> String:
	var title: String = board_open().name
	return title if title else NOBODY


## Called once when a run is over.
func board_submit() -> void:
	if board_run.size() or score <= 0:
		return
	var day: int = run_kit.get("daily", {}).get("day", 0)
	# The level and treasures this run was played with. tre_lv holds the ones worn at the start, in slot order.
	var worn := []
	for i in tre_lv:
		worn.append("%s:%d" % [Treasure.LIST[i][0], tre_lv[i]])
	board_run = {"name": board_me(), "score": score, "wave": room, "hero": hero, "at": Time.get_datetime_string_from_system(true) + "Z", "daily": day,
		"lv": board_lv(hero_lv[hero]), "tre": board_tre(worn),
		"run": {"time": floori(run_time), "kills": kills, "dashes": swipes, "hits": run_hits, "skills": skill_uses, "coins": earned}}
	if day and day == daily_day:
		daily_best = maxi(daily_best, score)
		save()
	board_open().runs.append(board_run)
	board_save()
	if not day:
		online.submit_score(board_payload(board_run))


## Where this run stands, and the next name above it.
func board_place() -> Dictionary:
	if board_run.is_empty():
		return {}
	var ahead := board_list(board_run.daily).filter(func(r: Dictionary) -> bool: return r.name != board_me() and board_before(r, board_run))
	var own: Array = board_open().runs.filter(func(r: Dictionary) -> bool: return not is_same(r, board_run) and r.name == board_run.name and r.daily == board_run.daily)
	return {"rank": ahead.size() + 1, "next": ahead[-1] if ahead.size() else {}, "record": own.size() > 0 and own.all(func(r: Dictionary) -> bool: return r.score < board_run.score)}


func board_rename(v: String) -> void:
	var title := clean_name(v)
	if title.is_empty() or name_bad(title):
		return
	var d := board_open()
	# The first name claims the nameless runs. Later changes only touch the run just played.
	for r in d.runs:
		if is_same(r, board_run) or d.name.is_empty() and r.name == NOBODY:
			r.name = title
	d.name = title
	board_save()
	online.rename_score(title)
	board_note = "방금 기록에 이름을 적었어요" if board_run.size() else "이제 이 이름으로 기록해요"


# Chapter goals

## The chapter a wave belongs to: waves 1 to 5 are chapter 1.
static func chapter_of(wave: int) -> int:
	@warning_ignore("integer_division")
	return maxi(0, wave - 1) / CHAPTER_WAVES + 1


## One dash that hits this many, in an odd chapter.
static func star_hits(c: int) -> int:
	@warning_ignore("integer_division")
	return STAR_HITS[mini((c - 1) / 2, STAR_HITS.size() - 1)]


## The whole chapter inside this many seconds of fight time, in an even chapter.
static func star_secs(c: int) -> int:
	@warning_ignore("integer_division")
	return STAR_SECS[mini(c / 2 - 1, STAR_SECS.size() - 1)]


## What goal k of chapter c asks, in a few words.
static func goal_line(c: int, k: int) -> String:
	if k == 0:
		return "보스 물리치기"
	if k == 1:
		return "보스 무피해"
	return "한 번에 %d마리 맞히기" % star_hits(c) if c % 2 else "%d초 안에 돌파" % star_secs(c)


## The stars of chapter c as bits; anything out of range has none.
func star_bits(c: int) -> int:
	return stars[c - 1] if c >= 1 and c <= stars.size() else 0


func star_count(c: int) -> int:
	var bits := star_bits(c)
	return (bits & 1) + (bits >> 1 & 1) + (bits >> 2 & 1)


## The next goal not yet reached, as [chapter, goal]: the first one missing up to the furthest chapter reached,
## else the first goal of the chapter after it. [0, 0] once every chapter is full.
func next_goal() -> Array:
	var reach := clampi(chapter_of(best), 1, CHAPTERS)
	for c in range(1, reach + 1):
		for k in 3:
			if not star_bits(c) & 1 << k:
				return [c, k]
	return [reach + 1, 0] if reach < CHAPTERS else [0, 0]


## Daily runs and the first dash of a first run do not count.
func goals_on() -> bool:
	return not first and not run_kit.has("daily")


## Goal k of chapter c was reached in this run. The first time ever it lights a star, pays once and shows a note.
func earn_star(c: int, k: int) -> void:
	if not goals_on() or c < 1 or c > stars.size():
		return
	for r: Array in run_stars:
		if r[0] == c and r[1] == k:
			return
	var new := not star_bits(c) & 1 << k
	run_stars.append([c, k, new])
	if not new:
		return
	stars[c - 1] = star_bits(c) | 1 << k
	bank += STAR_GOLD
	earned += STAR_GOLD
	# Notes that come together show one after another.
	var at := ui_time
	if star_notes.size():
		at = maxf(at, star_notes[-1].at + STAR_NOTE_TIME)
	star_notes.append({"c": c, "k": k, "at": at})
	chime([784, 1047, 1568], .06, .04)
	save()


## A boss wave that ends a chapter was cleared: the boss, maybe without a scratch, maybe in time.
func chapter_clear() -> void:
	if room % CHAPTER_WAVES:
		return
	var c := chapter_of(room)
	earn_star(c, 0)
	if not wave_hurt:
		earn_star(c, 1)
	if c % 2 == 0 and chapter_from >= 0 and run_time - chapter_from <= star_secs(c):
		earn_star(c, 2)


## A dash just landed after touching n enemies.
func chapter_dash(n: int) -> void:
	var c := chapter_of(room)
	if c % 2 and n >= star_hits(c):
		earn_star(c, 2)


## Stars lit for the first time in this run, and what they paid.
func run_new_stars() -> int:
	return run_stars.filter(func(r: Array) -> bool: return r[2]).size()


## The time star's clock turns red with this many seconds left.
const STAR_WARN := 20.0


## Seconds left on an even chapter's time star while it can still be lit in this run, else -1: odd chapters, a star
## already lit, a chapter not begun in this run, the rest after its boss, or the time run out.
func chapter_left() -> float:
	if not goals_on() or room < 1 or rest > 0 and room % CHAPTER_WAVES == 0:
		return -1.0
	var c := chapter_of(room)
	if c % 2 or c > CHAPTERS or chapter_from < 0 or star_bits(c) & 4:
		return -1.0
	var left := star_secs(c) - (run_time - chapter_from)
	return left if left > 0 else -1.0


## The best wave when this run began. The first wave past it gets a gold tag on its banner and a chime.
var best_before := 0


func record_wave(wave: int) -> bool:
	return best_before > 0 and wave == best_before + 1 and not first and not run_kit.has("daily")

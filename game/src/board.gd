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
## id, title, what counts, goal, coins.
const FEATS := [
	["k50", "첫 사냥", "kills", 50, 20],
	["k500", "장난감 청소부", "kills", 500, 60],
	["c5", "5 콤보", "combo", 5, 20],
	["c12", "12 콤보", "combo", 12, 80],
	["w5", "웨이브 5", "wave", 5, 20],
	["w15", "웨이브 15", "wave", 15, 60],
	["w25", "웨이브 25", "wave", 25, 150],
	["b1", "태엽 왕 쓰러뜨리기", "bosses", 1, 40],
	["b10", "보스 10번 처치", "bosses", 10, 150],
	["h4", "친구 넷", "heroes", 4, 50],
	["h8", "장난감 상자 완성", "heroes", 8, 150],
	["d3", "오늘의 도전 3번 성공", "dailies", 3, 80],
	["v10", "아슬아슬 10번", "dodges", 10, 50],
	["e10", "왕관 사냥꾼", "elites", 10, 60],
	["p1", "첫 궁합", "pairs", 1, 30],
	["t5", "보물 상자 5번", "chests", 5, 60],
	["s1", "왕관 쓸어 담기", "sweeps", 1, 60],
	["m3", "상인 단골", "buys", 3, 60]]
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
	return 0


func feat_done(f: Array) -> bool:
	return feat_value(f[2]) >= f[3]


func feats_ready() -> int:
	return FEATS.filter(func(f: Array) -> bool: return feat_done(f) and not feats_paid.has(f[0])).size()


## Announces achievements finished since the last look. Quiet the first time, at launch.
func feats_check(quiet := false) -> void:
	for f in FEATS:
		if feat_done(f) and not feats_known.has(f[0]):
			feats_known[f[0]] = true
			# A new enemy tip on screen keeps its place.
			if not quiet and not (msg.get("line", "") and msg.end > clock):
				note("업적 달성  %s" % f[1], ICE)
				chime([784, 1046], .05, .03)


## The unfinished achievement closest to done, or [] when all are done.
func feat_next() -> Array:
	var near: Array = []
	var most := -1.0
	for f in FEATS:
		if not feat_done(f):
			var part := feat_value(f[2]) / float(f[3])
			if part > most:
				most = part
				near = f
	return near


## One line for the result screen: rewards waiting, or the next achievement.
func feat_line() -> String:
	var ready := feats_ready()
	if ready:
		return "받을 업적 보상 %d개" % ready
	var f := feat_next()
	return "다음 업적  %s  %d / %d" % [f[1], mini(feat_value(f[2]), f[3]), f[3]] if f.size() else ""


func feat_claim(id: String) -> void:
	for f in FEATS:
		if f[0] == id and feat_done(f) and not feats_paid.has(id):
			feats_paid.append(id)
			bank += f[4]
			save()
			sample("handleCoins", .16)
			chime([523, 659, 784], .055, .03)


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


## The first visit of a day pays a few diamonds. True when it paid just now.
func attend() -> bool:
	var day: int = day_now.call()
	if attend_day == day:
		return false
	attend_day = day
	dia += ATTEND_DIA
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

extends "res://src/combat.gd"
## Menus and the screens around a run. The fight itself is drawn in main.gd.

const TITLE := ["튕겨라", "탐험대"]
## The drawn game logo in the language on screen (Words.logo). Without the file the title is plain text, as before.
var logo_art: Texture2D
var logo_path := "-"


## Draws the logo centred on cx with its top at y and returns true, or returns false when there is no logo file.
## It is w wide, or narrower if that would make it taller than tall: the logos differ in shape from one language to another.
## A language picked in the settings shows its own logo on the next frame.
func title_logo(cx: float, y: float, w: float, tall := INF) -> bool:
	var path := Words.logo()
	if path != logo_path:
		logo_path = path
		logo_art = load(path) if path else null
	if not logo_art:
		return false
	var h := w * logo_art.get_height() / logo_art.get_width()
	if h > tall:
		w *= tall / h
		h = tall
	pen.picture(logo_art, cx - w / 2, y, w, h)
	return true
const Intro := preload("res://src/intro.gd")
var intro_show: Intro
## One-run items, bought with coins on the departure screen. A heart is added here, after the run starts, so the fight rules stay as they are.
const GEAR_PRICE := {"dash": 30, "aug": 15, "skip": 40, "gold": 20, "score": 20, "heart": 25}
const GEAR_ITEMS := [["dash", "돌진 +1"], ["heart", "하트 +1"], ["skip", "웨이브 5부터"], ["gold", "코인 +50%"], ["score", "점수 +30%"]]
const GEAR_SKIP_WAVE := 5
const GEAR_RED := "#ff9a8f"
## Panel colour is the level a pick reaches. The last one is always the final level.
const TIERS := ["#6fe0b4", "#74b8ff", "#c39bff", "#ff9d7a", "#ffd15c"]
const BOARD_ROWS := 8
const AUG_LINES := {
	0: "벽에 튕길 때마다 충격파가 퍼져요", 1: "착지하면 주변 적에게 폭발 피해", 2: "몸이 커져 더 넓게 부딪혀요", 3: "돌진 시작과 벽 반사 때 유도탄 발사",
	5: "처음 맞힌 적 자리에 쿵! 주변을 밀쳐요", 7: "출발할 때 돌풍이 주변 적을 밀어내요", 8: "비스듬한 방향으로 분신도 돌진해요", 9: "돌진에 닿은 탄환을 적에게 되돌려요",
	10: "착지 직후 잠깐 공격을 받지 않아요", 11: "맞은 적이 밀려나 옆 적을 들이받아요", 12: "적의 등 뒤를 치면 피해가 늘어요", 13: "완벽한 돌진이면 유도탄 4발 발사",
	14: "지나간 길이 불타 적에게 피해", 15: "돌진으로 처치하면 번개가 옆 적에게 튀어요", 16: "돌진으로 처치한 적이 펑 터져요",
	17: "처음 맞힌 적에서 작은 조각이 갈라져 날아가요", 18: "하트 한 칸 대신 코인과 점수가 늘어요", 19: "방패에 튕겨도 피해를 주고 껍질을 뚫어요",
	20: "콤보 5마다 유도탄이 날아가요", 21: "한 번에 여럿 처치하면 하트 1칸 회복"}
## Card colours for augments added after the art sheet's colour list.
const NEW_INK := ["#a8d8ff", "#ffb35c", "#9fe6ff", "#ffd15c", "#ffc98a", "#ff93ad", "#ff8fa8"]

var gear_picks := {}
var gear_note := ""
var gear_spin := -1.0
var revive_seen := -1.0
var revive_at := 0.0
var shop_from := "home"
var buying := -1
var toast := ""
var confirm_at := 0.0
var board_from := "home"
var name_box: CanvasLayer
## 0 shows all-time runs, a day number shows that day's challenge runs.
var board_day := 0
## With the online board on: "all" the all-time list, "week" this week's. Daily runs stay on this device.
var board_net := "all"
## 0 characters, 1 trail looks.
var shop_tab := 0
## The grade page the hero tab shows: 레어, 에픽 or 전설. Opening the shop turns to the chosen hero's page.
var shop_grade := 0
var trail_buying := -1
const DIA_INK := "#9fe6ff"
## The capsule's own random source. The fight's rnd is never used for a draw.
var capsule_rng := RandomNumberGenerator.new()
var capsule_from := "home"
## "" shows the machine, "odds" the odds, "store" the coming-soon diamond store.
var capsule_panel := ""
## The draw on screen: when it began, the prizes, which one leads the show, sounds played, and the ten-prize grid.
var cap_show := {}


# Pieces

func button(x: float, y: float, w: float, h: float, go: Callable, kind := "normal", row := 0) -> void:
	var b := Hit.new()
	b.x = x
	b.y = y
	b.w = w
	b.h = h
	b.go = go
	b.kind = kind
	b.row = row
	buttons.append(b)


## How fast a held button squashes, and how long it wobbles once let go.
const PRESS_IN := .07
const SPRING_TIME := .26


## Starts a pressable panel. The caller draws it, then calls pen.restore().
## Held, it squashes a little, more in height than in width; let go, it springs back past its size and wobbles once.
## Small buttons move more than wide panels. Only the drawing moves: the tap area and the action stay as they are.
func down(x: float, y: float, w: float, h: float) -> bool:
	var held: bool = pressed.size() > 0 and pressed.b.x == x and pressed.b.y == y and pressed.in
	pen.save()
	var give := .075 * clampf(sqrt(110.0 / maxf(w, h)), .45, 1.0)
	var d := 0.0
	if held:
		var u := clampf((ui_time - pressed.t) / PRESS_IN, 0, 1)
		d = -give * (1 - (1 - u) * (1 - u))
	elif ripple.size() and ripple.mode == mode and ripple.x0 == x and ripple.y0 == y:
		var t: float = ui_time - ripple.t
		if t < SPRING_TIME:
			d = -give * exp(-t / .085) * cos(t * TAU / .17)
	if d != 0.0:
		pen.translate(x + w / 2, y + h / 2 + (3.0 * d / -give if held else 0.0))
		pen.scale(1 + d * .6, 1 + d * 1.2)
		pen.translate(-x - w / 2, -y - h / 2)
	return held


## Popups spring open: a little small and faint at first, a touch too big, then still. They close at once.
const POP_TIME := .24
## By popup: when it opened and when it was last drawn, in ui_time. A popup not drawn for a moment opens afresh.
var _pops := {}


## Call right after a popup's dim, with the popup's centre, and pen.restore() once the popup is drawn.
func pop_in(key: String, cx: float, cy: float) -> void:
	pen.save()
	var o: Array = _pops.get(key, [])
	if o.is_empty() or ui_time - float(o[1]) > .25 or ui_time < float(o[0]):
		o = [ui_time, ui_time]
		_pops[key] = o
	o[1] = ui_time
	var t: float = ui_time - float(o[0])
	if t >= POP_TIME:
		return
	var s := 1 - .13 * exp(-t / .07) * cos(t * TAU / .22)
	pen.alpha *= minf(1, .3 + t / .08)
	pen.translate(cx, cy)
	pen.scale(s, s)
	pen.translate(-cx, -cy)


func pill(x: float, y: float, w: float, h: float, label: String, go: Callable, lit := true, kind := "normal") -> void:
	var held := down(x, y, w, h)
	if ui_skin == "toy":
		# A rendered toy button that sinks a little while pressed.
		var sink := 3.0 if held else 0.0
		kit_bar("pill_gold" if lit else "pill_green", x - 4, y - 2 + sink, w + 8, h + 10 - sink, Color(.92, .92, .92) if held else Color.WHITE)
		pen.text(label, x + w / 2, y + h / 2 - 2 + sink, (28 if h > 70 else 21) if lit else 18, "#4a2a08" if lit else WHITE)
	else:
		pen.box(x, y, w, h, 12, ("#edac54" if held else "#ffcb70") if lit else "#41675b" if held else "#294940")
		pen.text(label, x + w / 2, y + h / 2, (28 if h > 70 else 21) if lit else 18, "#26221c" if lit else WHITE)
	pen.restore()
	button(x, y, w, h, go, kind)


## The names under the round icon buttons. The fight's pause has none: the HUD is tight and its icon is known.
const ICON_NAMES := {"back": "뒤로", "gear": "설정", "sound": "소리", "music": "음악", "profile": "프로필", "home": "홈", "rank": "랭킹", "retry": "다시", 5: "공방"}


## A button with a toy icon. (x, y) is its top-left corner.
## No label: a round 48px icon button for navigation and toggles, tapped anywhere in 52x52. on = false dims it and crosses it out. dot marks something waiting inside.
## With a label: a bar with the icon left of a short label, 48px tall, or 52px and gold when lit (the screen's main action). w = 0 fits the label.
func icon_button(x: float, y: float, id: Variant, go: Callable, label := "", w := 0.0, lit := false, on := true, dot := false) -> void:
	if label == "":
		# The round icon sits in the top of the square and its name under it, both inside the 52px tap area, so
		# nothing below the top row moves.
		var held := down(x - 2, y - 2, 52, 52)
		var name: String = ICON_NAMES.get(id, "")
		var cy := y + 19.0 if name else y + 24.0
		var r := 19.0 if name else 24.0
		if ui_skin == "toy":
			panel_box(x + 24 - r, cy - r, r * 2, r * 2, r, "#ffffff3d" if held else "#0d1f2399", "#ffffff38", 1.5)
		else:
			pen.disc(x + 24, cy, r, "#41675b" if held else "#0d1f23b3")
		pen.save()
		pen.translate(x + 24, cy)
		pen.scale(r / 24 * .7, r / 24 * .7)
		pen.alpha = 1.0 if on else .38
		icon(id, 0, 0, CREAM)
		pen.restore()
		if not on:
			pen.line(x + 24 - r * .46, cy + r * .46, x + 24 + r * .46, cy - r * .46, CREAM, 3)
		if name:
			pen.text(name, x + 24, y + 46, 11.5, CREAM if on else "#b9cfc6")
		if dot:
			pen.disc(x + 24 + r * .72, cy - r * .72, 6, "#ff6b5e")
		pen.restore()
		button(x - 2, y - 2, 52, 52, go)
		return
	var h := 52.0 if lit else 48.0
	var size := 21.0 if lit else 18.0
	var gap := 38.0 if lit else 30.0
	if w <= 0:
		w = pen.measure(label, size) + gap + 40
	var held := down(x, y, w, h)
	if ui_skin == "toy":
		var sink := 3.0 if held else 0.0
		kit_bar("pill_gold" if lit else "pill_green", x - 4, y - 2 + sink, w + 8, h + 10 - sink, Color(.92, .92, .92) if held else Color.WHITE)
		pen.translate(0, sink - 2)
	else:
		pen.box(x, y, w, h, 14, ("#edac54" if held else "#ffcb70") if lit else "#41675b" if held else "#294940")
	# A long label shrinks rather than spill out of the bar.
	size = minf(size, size * (w - gap - 24) / pen.measure(label, size))
	var start := x + (w - pen.measure(label, size) - gap) / 2
	if lit:
		# On gold the icon sits on a small dark disc, so cream and yellow icons still read.
		pen.disc(start + 14, y + h / 2, 17, "#2b4a40")
	pen.save()
	pen.translate(start + (14 if lit else 11), y + h / 2)
	pen.scale(.5 if lit else .56, .5 if lit else .56)
	icon(id, 0, 0, CREAM)
	pen.restore()
	pen.text(label, start + gap, y + h / 2, size, ("#4a2a08" if ui_skin == "toy" else "#26221c") if lit else WHITE, "left")
	pen.restore()
	button(x, y, w, h, go)


## Text that shrinks to fit a width.
func fit(t: String, x: float, y: float, n: float, w: float, color: Variant, align := "left") -> void:
	if t:
		pen.text(t, x, y, minf(n, n * w / pen.measure(t, n)), color, align)


func curtain() -> void:
	pen.fade_rect(0, 0, W, H, "#204438", "#0b201e")


func not_stored(y: float, n := 14.0) -> void:
	if not stored:
		pen.text("창을 닫으면 기록이 사라져요", W / 2, y, n, RED)


func menu_back(dim: bool) -> void:
	draw_map(0)
	pen.fade_rect(0, 0, W, 300, "#0b2420e0", "#0b242000")
	pen.fade_rect(0, 520, W, 300, "#0b242000", "#0b2420f2")
	if dim:
		pen.rect(0, 0, W, H, "#0a1d1bb8")


## The round toggles of the top row. x is the left edge of the old 46px squares, so callers keep their numbers.
func _switch(x: float, id: String, on: bool, go: Callable, y := 15.0) -> void:
	icon_button(x - 1, y, id, go, "", 0, false, on)


func sound_switches(x := 301.0, y := 15.0) -> void:
	_switch(x, "sound", sound, toggle_sound, y)
	_switch(x + 57, "music", music, toggle_music, y)


## The round back arrow in the top-left corner of a menu.
func back_button(go: Callable) -> void:
	icon_button(14, 15, "back", go)


func coin_text(x: float, y: float) -> void:
	pen.save()
	pen.translate(x + 13, y)
	pen.scale(.6, .6)
	icon("gold", 0, 0, GOLD)
	pen.restore()
	pen.text(str(bank), x + 32, y + 1, 20, GOLD, "left")
	dia_text(x + 32 + pen.measure(str(bank), 20) + 16, y)


# Home and departure

func home_ui() -> void:
	menu_back(false)
	_home_purse(74)
	sound_switches()
	online.draw_switch(244)
	# Below the labels of the buttons at the top, and above the best line when there is one.
	if not title_logo(210, 72, 230, 150.0 if best else 180.0):
		for i in TITLE.size():
			pen.text(TITLE[i], 210, 112 + 68 * i, 66, WHITE)
	if best:
		pen.text("최고 웨이브 %d     최고 점수 %d" % [best, high], 210, 240, 17, CREAM)
		down(22, 256, 376, 44)
		_mission_chips(264)
		pen.restore()
		button(22, 256, 376, 44, open_missions)
	# The chosen character stands in the field, between the two button columns. Tapping it opens the shop.
	down(85, 340, 250, 250)
	var hop := absf(sin(ui_time * 2.2)) * 7
	pen.oval(210, 570, 84 - hop, 19, "#0c2a2266")
	unit(CAST[hero][1], 210, 450 - hop, 330)
	pen.restore()
	button(85, 340, 250, 250, tut_locked_tap.bind(1) if tutor == 0 else open_shop)
	pen.text(CAST[hero][0], 210, 606, 28, WHITE)
	mastery_badge(210 + pen.measure(CAST[hero][0], 28) / 2 + 10, 607, mastery_level(), 14)
	chapter_row(652)
	icon_button(50, 740, "play", start_tap, "탐험 시작", 320, true)
	daily_today()
	_profile_switch()
	# Every menu is one tile in the two columns down the sides. A dot marks something new or waiting inside.
	_stamp_switch()
	_ad_dia_switch()
	home_tab(4, "오늘의 도전", open_daily, _tab_icon.bind("calendar"), null, not daily_paid)
	home_tab(5, "랭킹", open_board, _tab_icon.bind("rank"))
	home_tab(7, "업적", open_feats, _tab_icon.bind("cup"), null, feats_ready() > 0)
	home_tab(1, "상점", open_shop, _tab_icon.bind("bag"), null, unseen(shop_keys(0) + shop_keys(1), shop_seen))
	_capsule_switch()
	_workshop_switch()
	_treasure_switch()
	not_stored(812)


## The lobby's menu tiles stand in two columns down the screen's sides, beside the hero, four to a side:
## left 출석, 오늘의 도전, 랭킹, 업적; right 상점, 뽑기, 공방, 보물. Slot ids stay what callers pass:
## 0 공방, 1 상점, 2 뽑기, 3 보물, 4 오늘의 도전, 5 랭킹, 6 출석, 7 업적. Each slot is [column, row].
## 8, the ad diamonds, stands alone over 출석, left of the logo and above the mission chips.
const TAB_SLOTS := {8: [0, -2], 6: [0, 0], 4: [0, 1], 5: [0, 2], 7: [0, 3], 1: [1, 0], 2: [1, 1], 0: [1, 2], 3: [1, 3]}
const TAB_COLS := [6.0, 350.0]
const TAB_TOP := 312.0
const TAB_W := 64.0
const TAB_GAP := 8.0
func home_tab(i: int, label: String, go: Callable, art: Callable, edge: Variant = null, dot := false) -> void:
	var x: float = TAB_COLS[TAB_SLOTS[i][0]]
	var y: float = TAB_TOP + TAB_SLOTS[i][1] * (TAB_W + TAB_GAP)
	# Locked before the first run ends (TUT_LOCKED): dimmed with a lock, and a tap only says when it opens.
	# Opening after it, each pops a little past full size and back while its lock lifts away.
	var pop := tut_pop(i)
	# A tile still waiting to open looks locked, but a tap already opens it.
	var shut := tut_shut(i) or pop == 0
	if tut_shut(i):
		go = tut_locked_tap.bind(i)
	if shut:
		edge = null
		dot = false
	var held := down(x, y, TAB_W, 64)
	var cx := x + TAB_W / 2
	if pop > 0 and pop < 1:
		var s := lerpf(.82, 1, _back_out(pop))
		pen.translate(cx, y + 32)
		pen.scale(s, s)
		pen.translate(-cx, -y - 32)
	elif tut_tap.size() and tut_tap.i == i and ui_time - tut_tap.t < .3:
		pen.translate(sin((ui_time - tut_tap.t) * 40) * 3 * (1 - (ui_time - tut_tap.t) / .3), 0)
	panel_box(x, y, TAB_W, 64, 16, "#ffffff3d" if held else "#0d1f23cc", edge if edge else "#ffffff38", 2.0 if edge else 1.5)
	pen.save()
	pen.translate(cx, y + 25)
	if shut:
		pen.alpha *= .3
	art.call()
	pen.restore()
	fit(label, cx, y + 50, 14, TAB_W - 6, "#9fb5ab" if shut else WHITE, "center")
	if shut or pop > 0 and pop < 1:
		pen.save()
		pen.alpha *= 1 - pop if pop > 0 else 1.0
		pen.translate(cx, y + 24 - 26 * maxf(pop, 0))
		pen.scale(.46, .46)
		icon("lock", 0, 0, CREAM)
		pen.restore()
	if dot:
		new_dot(x + TAB_W - 7, y + 7)
	pen.restore()
	button(x, y, TAB_W, 64, go)


func _tab_icon(id: Variant) -> void:
	pen.scale(.56, .56)
	icon(id, 0, 0, CREAM)


func go_home() -> void:
	buttons = []
	mode = "home"


func open_missions() -> void:
	sample("bookFlip1", .15)
	buttons = []
	mode = "missions"


## Today's three missions, larger, with what each pays and when they change.
func missions_ui() -> void:
	menu_back(true)
	back_button(go_home)
	coin_text(74, 39)
	pen.text("오늘의 임무", 210, 120, 36, WHITE)
	pen.text("모두 끝내면 +%d 코인" % MISSION_ALL, 210, 160, 16, CREAM)
	var list := missions_today()
	for i in 3:
		var m: Array = MISSIONS[list[i]]
		var y := 200.0 + i * 112
		var done: bool = mission_paid[i]
		_daily_card(y, 96)
		if done:
			pen.box(19, y, 382, 96, 16, "#a4ebd226", ICE, 2)
		pen.text(m[3], 44, y + 30, 21, WHITE, "left")
		var part := clampf(float(mission_got[i]) / m[2], 0, 1)
		pen.box(44, y + 58, 230, 8, 4, "#35544b")
		pen.box(44, y + 58, 230 * part, 8, 4, ICE if done else GOLD)
		pen.text("%d / %d" % [mission_got[i], m[2]], 286, y + 62, 15, "#b9cfc6", "left")
		pen.text("완료" if done else "+%d 코인" % MISSION_GOLD, 378, y + 30, 18, ICE if done else GOLD, "right")
	pen.text(daily_left().replace("새 도전까지", "새 임무까지"), 210, 560, 16, CREAM)


func open_feats() -> void:
	sample("bookFlip1", .15)
	buttons = []
	mode = "feats"
	feats_from = ""
	# Opens on the tab with a reward waiting.
	if not feats_ready(feat_tab):
		for k in LADDER_TABS.size():
			if feats_ready(k):
				feat_tab = k
				break


## Where the achievements' back arrow goes: the profile when they were opened from it.
var feats_from := ""
func feats_back() -> void:
	if feats_from == "profile":
		open_profile()
	else:
		go_home()


func _feats_from_profile() -> void:
	open_feats()
	feats_from = "profile"


## Today's three missions in a row of small chips.
func _mission_chips(y: float) -> void:
	var list := missions_today()
	if not mission_paid.has(false):
		panel_box(22, y, 376, 28, 14, "#1d4a3fe6", GOLD, 1.5)
		star(128, y + 14, 9, 0, GOLD, "#5a3418")
		pen.text("오늘의 임무 모두 완료", 218, y + 14, 14, GOLD)
		return
	for i in 3:
		var m: Array = MISSIONS[list[i]]
		var x := 22.0 + i * 128
		var done: bool = mission_paid[i]
		panel_box(x, y, 120, 28, 14, "#1d4a3fe6" if done else "#0d1f23a6", ICE if done else null, 1.5)
		var t := "%s 완료" % m[1] if done else "%s %d/%d" % [m[1], mission_got[i], m[2]]
		fit(t, x + 60, y + 14, 14, 110, ICE if done else CREAM, "center")


func feats_ui() -> void:
	ladders_ui()


func open_daily() -> void:
	sample("bookFlip1", .15)
	buttons = []
	mode = "daily"


func begin_daily() -> void:
	if not more_or_wait(begin_daily):
		return
	sample("handleCoins", .12)
	plays += 1
	start({"daily": daily_today()})
	online.log_event("run_start", {"hero": hero, "mode": "daily"})
	online.log_event("daily_start", {"day": daily_day})
	save()


## The result screen's retry plays the same kind of run again.
func again() -> void:
	if run_kit.get("daily", {}).size():
		begin_daily()
	else:
		begin_run()


func _daily_card(y: float, h: float) -> void:
	pen.box(19, y, 382, h, 16, "#0d1f23a6")
	pen.box(19, y, 382, h, 16, "#ffffff14", "#ffffff38", 1.5)


func daily_ui() -> void:
	var d := daily_today()
	var date := Time.get_date_dict_from_unix_time(d.day * 86400)
	menu_back(true)
	pen.text("오늘의 도전", 210, 96, 38, WHITE)
	pen.text("%d월 %d일" % [date.month, date.day], 210, 136, 16, CREAM)
	back_button(go_home)
	coin_text(74, 39)
	sound_switches()
	_daily_card(172, 84)
	icon("skip", 53, 214, CREAM)
	pen.text(FIELDS[index_for(d.start, int(d.day) & 0xFFFF)], 87, 200, 20, WHITE, "left")
	pen.text("웨이브 %d부터 시작" % d.start, 87, 230, 15, "#d0e3d8", "left")
	_daily_card(266, 84)
	if d.rule == "augs":
		icon(d.augs[0], 45, 308, aug_ink(d.augs[0]))
		icon(d.augs[1], 63, 308, aug_ink(d.augs[1]))
	else:
		icon("dash" if d.rule in ["dash", "crowd", "quick"] else "gold" if d.rule == "rich" else "score", 53, 308, CREAM)
	pen.text(d.title, 87, 294, 20, WHITE, "left")
	var line: String = d.line if d.rule != "augs" else "%s, %s" % [AUGMENTS[d.augs[0]], AUGMENTS[d.augs[1]]]
	fit(line, 87, 324, 15, 300, "#d0e3d8")
	_daily_card(360, 84)
	icon("gold", 53, 402, GOLD)
	pen.text("웨이브 %d 도달" % d.goal, 87, 388, 20, WHITE, "left")
	var streak := daily_run()
	pen.text("연속 성공 %d일" % streak if streak else "하루 한 번 보상", 87, 418, 15, GOLD if streak > 1 else "#d0e3d8", "left")
	pen.text("받음" if daily_paid else "%d 코인" % daily_prize(), 385, 402, 20, ICE if daily_paid else GOLD, "right")
	if not daily_paid and streak:
		pen.text("이어 가면 +%d 코인" % (daily_prize() - DAILY_PRIZE), 385, 426, 13, GOLD, "right")
	if daily_best:
		pen.text("오늘 최고 %s점" % commas(daily_best), 210, 476, 17, CREAM)
	pen.text(daily_left(), 210, 504, 16, CREAM)
	unit(CAST[hero][1], 210, 580, 140)
	icon_button(50, 690, "play", begin_daily, "도전 시작", 320, true)


func go_ready() -> void:
	buttons = []
	gear_note = ""
	mode = "ready"


func _gear_total() -> int:
	var n := 0
	for k in gear_picks:
		n += GEAR_PRICE[k]
	return n


func _gear_pool() -> Array:
	return range(LIMIT.size()).filter(func(k: int) -> bool: return LIMIT[k] > 0 and k != gear_aug)


## Red means short of gold, here and in the message line.
func _gear_ink(k: String) -> String:
	return GEAR_RED if _gear_total() + GEAR_PRICE[k] > bank else GOLD


func _refuse(t: String) -> void:
	gear_note = t
	sample("error_001", .105, 1.08)


func _gear_toggle(k: String, title: String) -> void:
	if gear_picks.erase(k):
		gear_note = ""
		sample("bookFlip1", .11, 1.1)
		return
	if k == "skip" and best < GEAR_SKIP_WAVE:
		_refuse("웨이브 %d에 도달하면 열려요. 지금 최고 %d" % [GEAR_SKIP_WAVE, best])
		return
	var short: int = _gear_total() + GEAR_PRICE[k] - bank
	if short > 0:
		_refuse("%s까지 %d 코인 부족해요" % [title, short])
		return
	gear_picks[k] = true
	gear_note = ""
	chime([659, 880], .061, .034)


## Paid and saved at once, so closing the game cannot lose or refund the result.
func _gear_roll() -> void:
	if ui_time < gear_spin:
		return
	var short: int = _gear_total() + GEAR_PRICE.aug - bank
	if short > 0:
		_refuse("증강 뽑기까지 %d 코인 부족해요" % short)
		return
	var pool := _gear_pool()
	bank -= GEAR_PRICE.aug
	gear_aug = pool[int(rnd.call() * pool.size())]
	gear_note = ""
	gear_spin = ui_time + .5
	save()
	sample("roll", .6)
	sample("reveal", .6, 1, .044, "reveal", 0, .5)


## On the web the enemies' and effects' pictures come in a second download (main.gd _fetch_more_art). These say
## whether it is there, how far it got, and which run waits for it.
var more_ready := true
var more_failed := false
var more_get: HTTPRequest
var more_wait := Callable()
var more_wait_on := ""


func more_progress() -> float:
	if fight_ready():
		return 1.0
	if not more_get or more_get.get_body_size() <= 0:
		return 0.0
	return clampf(float(more_get.get_downloaded_bytes()) / more_get.get_body_size(), 0, 1)


## True when the run can start now. Otherwise the run is kept and starts by itself when the pictures arrive.
func more_or_wait(run: Callable) -> bool:
	if fight_ready():
		return true
	more_wait = run
	more_wait_on = mode
	sample("bookFlip1", .12)
	return false


## The fight's pictures are there, and the chosen hero's sheet (on the web only the duck is in the first download,
## the others come in heroes.pck right after more.pck).
func fight_ready() -> bool:
	return more_ready and ResourceLoader.exists("res://art/toys/%s.webp" % toy_art(CAST[hero][1]))


func more_arrived() -> void:
	more_ready = true
	pack_arrived()


## Called as each download arrives: a waiting run starts once everything it needs is there.
func pack_arrived() -> void:
	if not fight_ready():
		return
	# The run starts by itself only if the player is still on the screen that asked for it.
	if more_wait.is_valid() and mode == more_wait_on:
		var run := more_wait
		more_wait = Callable()
		run.call()
	more_wait = Callable()


## A small card over the screen while a run waits for its pictures.
func more_card() -> void:
	if not more_wait.is_valid() or fight_ready() or mode != more_wait_on:
		return
	pen.box(0, 0, W, H, 0, "#08131299")
	pen.box(70, 360, 280, 110, 18, "#10231cf2")
	pen.text("전투 준비 중" if not more_failed else "불러오지 못했어요", 210, 400, 22, WHITE)
	pen.box(100, 424, 220, 12, 6, "#ffffff22")
	var k := more_progress()
	if k > 0:
		pen.box(100, 424, maxf(12, 220 * k), 12, 6, "#48e8bc")
	else:
		# The server may not say how large the file is. Then a short piece runs along the bar.
		pen.box(100 + (220 - 60) * (.5 + .5 * sin(ui_time * 3)), 424, 60, 12, 6, "#48e8bc")
	var note := "새로고침해 주세요" if more_failed else "%d%%" % floori(k * 100) if k > 0 else "조금만 기다려 주세요"
	pen.text(note, 210, 456, 14, CREAM)


func begin_run() -> void:
	if not more_or_wait(begin_run):
		return
	var cost := _gear_total()
	if bank < cost:
		_refuse("")
		return
	var kit := {"aug": gear_aug}
	for o in GEAR_ITEMS:
		kit[o[0]] = gear_picks.has(o[0])
	if cost:
		sample("handleCoins", .16)
	bank -= cost
	gear_aug = -1
	gear_picks.clear()
	gear_note = ""
	plays += 1
	var guided := tutor == 0 or tut_replay
	tut_replay = false
	start(kit)
	tut_begin(guided)
	if kit.heart:
		cap += 1
		hp = cap
	online.log_event("run_start", {"hero": hero, "mode": "skip" if kit.get("skip", false) else "normal"})
	save()
	# A first-ever run goes straight in; after that every run opens on three start boons.
	if plays > 1 and not guided:
		offer_boons()


func _gear_card(x: float, y: float, w: float, on: bool, go: Callable, h := 84.0) -> void:
	var held := down(x, y, w, h)
	pen.box(x, y, w, h, 16, "#0d1f23a6")
	pen.box(x, y, w, h, 16, ICE + ("66" if held else "40") if on else "#ffffff30" if held else "#ffffff14", ICE if on else "#ffffff38", 2.0 if on else 1.5)
	button(x, y, w, h, go)


func _gear_roll_card(y: float) -> void:
	var spin := ui_time < gear_spin
	var have := gear_aug >= 0
	var pool := _gear_pool()
	var k: int = pool[int(ui_time * 18) % pool.size()] if spin else gear_aug
	_gear_card(19, y, 382, have, _gear_roll)
	if have:
		icon(k, 53, y + 42, aug_ink(k))
	else:
		pen.save()
		pen.translate(53, y + 42)
		icon("chest", 0, 0, CREAM)
		pen.restore()
	pen.text("뽑는 중" if spin else AUGMENTS[k] if have else "증강 뽑기", 87, y + 28, 20, WHITE, "left")
	if spin or have:
		fit("어떤 증강이 나올까요" if spin else AUG_LINES[k], 87, y + 58, 15, 206, "#d0e3d8")
	pen.text("다시 뽑기" if have else "뽑기", 385, y + 28, 16, WHITE, "right")
	pen.text("%d 코인" % GEAR_PRICE.aug, 385, y + 58, 17, _gear_ink("aug"), "right")
	pen.restore()


## A one-run item, three to a row: picture, name, price.
func _gear_item_card(k: String, title: String, x: float, y: float) -> void:
	var on := gear_picks.has(k)
	var shut := k == "skip" and best < GEAR_SKIP_WAVE
	_gear_card(x, y, 124, on, _gear_toggle.bind(k, title), 100)
	if shut:
		pen.alpha = .5
	pen.save()
	pen.translate(x + 62, y + 29)
	pen.scale(.68, .68)
	icon(k, 0, 0, CREAM)
	pen.restore()
	fit(title, x + 62, y + 64, 16, 112, WHITE, "center")
	if shut:
		fit("웨이브 %d 도달" % GEAR_SKIP_WAVE, x + 62, y + 86, 13, 112, WHITE, "center")
	else:
		pen.text("선택" if on else "%d 코인" % GEAR_PRICE[k], x + 62, y + 86, 15, ICE if on else _gear_ink(k))
	pen.restore()


## The sixth card: the hero going on this run. Tapping it opens the characters.
func _gear_hero_card(x: float, y: float) -> void:
	_gear_card(x, y, 124, false, open_shop, 100)
	pen.save()
	pen.translate(x + 62, y + 26)
	pen.scale(.6, .6)
	pedestal(CAST[hero][1], 0, 0, true)
	pen.restore()
	fit(CAST[hero][0], x + 62, y + 64, 16, 112, WHITE, "center")
	pen.text("바꾸기", x + 62, y + 86, 15, ICE)
	pen.restore()


func ready_ui() -> void:
	menu_back(true)
	pen.text("출발 준비", 210, 96, 38, WHITE)
	back_button(go_home)
	coin_text(74, 39)
	sound_switches()
	_gear_roll_card(170)
	for i in GEAR_ITEMS.size():
		@warning_ignore("integer_division")
		_gear_item_card(GEAR_ITEMS[i][0], GEAR_ITEMS[i][1], 19 + i % 3 * 129, 268 + i / 3 * 108)
	_gear_hero_card(19 + 2 * 129, 376)
	var cost := _gear_total()
	var warn := gear_note if gear_note else "시작까지 %d 코인 부족해요" % (cost - bank) if cost > bank else ""
	_tre_ready_row(494)
	fit(warn, 210, 570, 16, 380, GEAR_RED, "center")
	unit(CAST[hero][1], 210, 634, 116)
	icon_button(50, 690, "play", begin_run, "출발" + ("   %d 코인" % cost if cost else ""), 320, bank >= cost)


# Title and profile

## "" shows the title, "soon" the coming-soon sign-in panel.
var title_panel := ""
var title_from := 0.0


## Any tap off the buttons, or the guest button, goes to the lobby. A first visit becomes a guest on this device.
func enter_lobby() -> void:
	# The very first time, the story plays first and comes back here when it ends.
	if not intro_seen:
		play_intro(enter_lobby)
		return
	if not account or online.signed_in:
		account = account if account else "guest"
		save()
	title_panel = ""
	sample("handleCoins", .12)
	go_home()
	stamps_on_entry()


## The story (src/intro.gd) over whatever screen this is, then back to it. The first time, and from the settings.
func play_intro(then: Callable) -> void:
	var was := mode
	intro_show = Intro.new(self, func() -> void:
		intro_show = null
		intro_seen = true
		save()
		mode = was
		then.call())
	mode = "intro"


func _title_soon(which: String) -> void:
	title_panel = which
	sample("bookFlip1", .12)


func title_back() -> void:
	if title_panel:
		title_panel = ""
	else:
		quit_twice()


func title_ui() -> void:
	menu_back(false)
	pen.fade_rect(0, 0, W, 260, "#0b2420f0", "#0b242000")
	if not title_logo(210, 34, 320):
		for i in TITLE.size():
			pen.text(TITLE[i], 210, 132 + 78 * i, 76, WHITE)
	# Two friends beside the chosen hero. Only one full toy sheet stays in memory, so they use their face pictures.
	var side := [[CAST[(hero + 1) % CAST.size()][1], 92.0, -1.0], [CAST[(hero + 5) % CAST.size()][1], 328.0, 1.0]]
	for o in side:
		var hop := absf(sin(ui_time * 2.2 + o[2])) * 5
		pen.save()
		pen.translate(o[1], 470 - hop)
		pen.scale(1.7, 1.7)
		pedestal(o[0], 0, -21, false)
		pen.restore()
	var hop0 := absf(sin(ui_time * 2.2)) * 7
	pen.oval(210, 508, 76 - hop0, 17, "#0c2a2266")
	unit(CAST[hero][1], 210, 400 - hop0, 290)
	# With the sign-in buttons up, they say how to start; the blinking line only shows without them.
	var signs := online.signed_in or not account or online.ready
	if not signs:
		pen.alpha = .55 + .45 * sin(ui_time * 3.4)
		pen.text("터치해서 시작", 210, 556, 22, CREAM)
		pen.alpha = 1
	# Google sign-in works only on the web build once Firebase is loaded. Elsewhere it opens "준비 중".
	if online.signed_in:
		_brand_button(40, 656, 340, 54, "google", "%s 님으로 계속" % online.user_name, enter_lobby)
	elif not account or online.ready:
		# No Apple sign-in at launch: it needs an Apple developer account and only matters for an iOS build.
		_brand_button(40, 623, 340, 54, "guest", "게스트로 시작", enter_lobby)
		_brand_button(40, 689, 340, 54, "google", "Google로 로그인", online.sign_in_google if online.ready else _title_soon.bind("google"))
	if title_panel:
		buttons = []
		pen.rect(0, 0, W, H, "#0a1415e6")
		pop_in("title_soon", 210, 400)
		pen.box(36, 250, 348, 300, 18, "#1d3d35")
		pen.text("Google로 로그인" if title_panel == "google" else "Apple로 로그인", 210, 296, 22, WHITE)
		cap_icon("soon", 210, 360, 56)
		pen.text("준비 중이에요", 210, 422, 24, GOLD)
		pen.text("지금은 게스트로 시작해요", 210, 458, 15, CREAM)
		pill(110, 482, 200, 50, "닫기", _title_soon.bind(""), false)
		pen.restore()
		return
	# Anywhere else starts. Buttons above come first.
	button(0, 0, W, H, enter_lobby)


## Sign-in buttons in each brand's own look: Google white with the four-colour G, Apple black with the white apple.
## The marks are drawn in code. A store release should swap them for the official files from each branding kit.
func _brand_button(x: float, y: float, w: float, h: float, kind: String, label: String, go: Callable) -> void:
	if kind == "guest":
		# The way most players start, so it is the game's own gold start bar with the play mark, as 탐험 시작 in the
		# lobby: a live first choice, not a grey one beside the two brand buttons. 52 high, centred in the 54 row.
		icon_button(x, y + (h - 52) / 2, "play", go, label, w, true)
		return
	var held := down(x, y, w, h)
	if kind == "google":
		pen.box(x, y, w, h, 8, "#ececec" if held else "#ffffff", "#747775", 1)
	else:
		pen.box(x, y, w, h, 8, "#2a2a2a" if held else "#000000")
	var n := 19.0
	var mark := 22.0
	var gap := 12.0
	var left := x + (w - mark - gap - pen.measure(label, n)) / 2
	if kind == "google":
		google_mark(left + mark / 2, y + h / 2, mark)
	else:
		apple_mark(left + mark / 2, y + h / 2 + 1, mark)
	pen.text(label, left + mark + gap, y + h / 2, n, "#1f1f1f" if kind == "google" else "#ffffff", "left")
	pen.restore()
	button(x, y, w, h, go)


## A ring piece with square ends.
func _ring_piece(x: float, y: float, outer: float, inner: float, from: float, to: float, color: Variant) -> void:
	var pts := PackedVector2Array()
	var n := maxi(4, ceili(absf(to - from) * 12))
	for i in n + 1:
		pts.append(Vector2(x, y) + Vector2.from_angle(lerpf(from, to, float(i) / n)) * outer)
	for i in range(n, -1, -1):
		pts.append(Vector2(x, y) + Vector2.from_angle(lerpf(from, to, float(i) / n)) * inner)
	pen.shape(pts, color)


## The Google G: blue bar and right side, green bottom, yellow left, red top, open at the upper right.
func google_mark(x: float, y: float, size: float) -> void:
	var r := size / 2
	var inner := r * .6
	_ring_piece(x, y, r, inner, deg_to_rad(-44), deg_to_rad(-180 + 38), "#ea4335")
	_ring_piece(x, y, r, inner, deg_to_rad(-142), deg_to_rad(-218), "#fbbc05")
	_ring_piece(x, y, r, inner, deg_to_rad(142), deg_to_rad(46), "#34a853")
	_ring_piece(x, y, r, inner, deg_to_rad(46), 0, "#4285f4")
	pen.rect(x - r * .02, y - r * .2, r * 1.0, r * .4, "#4285f4")


const APPLE_BODY := [0.0, -.255, .1, -.305, .22, -.33, .34, -.31, .44, -.25, .5, -.13, .52, .04, .5, .2, .45, .34, .37, .47, .28, .56, .18, .62, .09, .61, 0.0, .575, -.09, .61, -.18, .62, -.28, .56, -.37, .47, -.45, .34, -.5, .2, -.52, .04, -.5, -.11, -.44, -.23, -.34, -.305, -.22, -.33, -.1, -.305]


## The Apple mark: a bitten apple with a leaf, in white on the black button.
func apple_mark(x: float, y: float, size: float) -> void:
	var s := size * .92
	var body := PackedVector2Array()
	for i in range(0, APPLE_BODY.size(), 2):
		body.append(Vector2(x + APPLE_BODY[i] * s * .94, y + APPLE_BODY[i + 1] * s))
	pen.shape(body, "#ffffff")
	# The bite takes a round piece out of the right side.
	pen.disc(x + .6 * s, y - .02 * s, .22 * s, "#000000")
	# The leaf leans to the right above the dip.
	var leaf := PackedVector2Array()
	var a := Vector2(x + .02 * s, y - .38 * s)
	var b := Vector2(x + .27 * s, y - .66 * s)
	var side := (b - a).orthogonal().normalized() * .1 * s
	for i in 13:
		var t := float(i) / 12
		leaf.append(a.lerp(b, t) + side * sin(PI * t))
	for i in range(11, 0, -1):
		var t := float(i) / 12
		leaf.append(a.lerp(b, t) - side * sin(PI * t))
	pen.shape(leaf, "#ffffff")


func open_profile() -> void:
	sample("bookFlip1", .15)
	buttons = []
	mode = "profile"


## The profile button in the top-left corner, where the back arrow sits on the other screens.
func _profile_switch() -> void:
	# The 업적 tile on the lobby carries the reward dot now.
	icon_button(14, 15, "profile", open_profile)


func _profile_stat(label: String, value: String, x: float, y: float) -> void:
	panel_box(x, y, 120, 72, 14, "#0d1f23a6", "#ffffff22", 1)
	pen.text(label, x + 60, y + 22, 14, CREAM)
	fit(value, x + 60, y + 50, 22, 108, GOLD, "center")


func profile_ui() -> void:
	menu_back(true)
	back_button(go_home)
	coin_text(74, 39)
	pen.text("내 정보", 210, 108, 36, WHITE)
	panel_box(19, 140, 382, 96, 16, "#0d1f23a6", "#ffffff22", 1)
	fit(board_me(), 40, 176, 26, 210, WHITE)
	pen.text("Google 계정" if online.signed_in else "게스트", 40, 212, 15, CREAM, "left")
	icon_button(262, 164, "profile", edit_name, "이름 바꾸기", 126)
	panel_box(19, 250, 382, 150, 16, "#0d1f23a6", "#ffffff22", 1)
	unit(CAST[hero][1], 88, 318, 130)
	fit(CAST[hero][0], 160, 290, 24, 112, WHITE)
	fit(CAST[hero][3], 160, 322, 14, 222, CREAM)
	if hero_best[hero]:
		pen.text("이 친구 최고 웨이브 %d" % hero_best[hero], 160, 350, 14, GOLD, "left")
	icon_button(282, 262, "bag", open_shop, "바꾸기", 104)
	var stats := [["최고 웨이브", str(best)], ["최고 점수", commas(high)], ["플레이", "%d판" % plays],
		["업적", "%d / %d" % [feats_claimed(), feats_total()]], ["친구", "%d / %d" % [owned.size(), CAST.size()]], ["쓰러뜨린 적", commas(life_kills)]]
	for i in stats.size():
		# 업적 gets its own tappable tile below.
		if i == 3:
			continue
		@warning_ignore("integer_division")
		_profile_stat(stats[i][0], stats[i][1], 19 + i % 3 * 131, 416 + i / 3 * 84)
	# The achievements tile opens them: a mint rim says it can be tapped, a dot that a reward waits.
	var held := down(19, 500, 120, 72)
	panel_box(19, 500, 120, 72, 14, "#ffffff3d" if held else "#a4ebd226", ICE, 2)
	pen.text("업적 보기", 79, 522, 14, ICE)
	fit("%d / %d" % [feats_claimed(), feats_total()], 79, 550, 22, 108, GOLD, "center")
	pen.restore()
	if feats_ready():
		new_dot(132, 506)
	button(19, 500, 120, 72, _feats_from_profile)
	not_stored(806)


# Workshop: account-wide talents bought with coins (TALENTS in core.gd)

## When the last level was bought and which row, for the double-tap guard and a short flash.
var talent_at := -9.0
var talent_last := -1
var workshop_note := ""
var workshop_bad := false
const TALENT_GUARD := .35


func open_workshop() -> void:
	sample("bookFlip1", .15)
	buttons = []
	workshop_note = ""
	talent_last = -1
	mode = "workshop"


## The next level's price, or 0 once a talent is full.
func talent_price(i: int) -> int:
	var prices: Array = TALENTS[i][3]
	return prices[talents[i]] if talents[i] < prices.size() else 0


## Whether some talent can be bought right now, for the dot on the home button.
func talent_ready() -> bool:
	for i in TALENTS.size():
		var price := talent_price(i)
		if price and bank >= price:
			return true
	return false


## One tap buys the next level. Another tap right after is ignored, so a double tap pays once.
func buy_talent(i: int) -> void:
	var price := talent_price(i)
	if not price or ui_time - talent_at < TALENT_GUARD:
		return
	if bank < price:
		workshop_note = "%d 코인 부족해요" % (price - bank)
		workshop_bad = true
		sample("error_001", .105, 1.08)
		return
	talent_at = ui_time
	talent_last = i
	bank -= price
	talents[i] += 1
	save()
	workshop_note = "%s %d단계" % [TALENTS[i][1], talents[i]]
	workshop_bad = false
	online.log_event("shop_buy", {"item": "talent", "id": TALENTS[i][0], "price": price})
	if not cue("ui_buy"):
		sample("handleCoins", .16)
		chime([523, 659, 784, 1046] if talents[i] == TALENTS[i][3].size() else [659, 880], .061, .034)


func talent_line(i: int, lv: int) -> String:
	return TALENTS[i][2] % (TALENT_STEP[i] * lv)


## Each talent's picture, from art the game already has.
func talent_icon(i: int, x: float, y: float) -> void:
	match TALENTS[i][0]:
		"xp":
			vfx("gem", x, y + 4, ui_time, 0, 1.7)
			return
		"reach":
			prop("magnet", int(ui_time * 8) % 8, x, y + 21, 1.25)
			return
	pen.save()
	pen.translate(x, y)
	pen.scale(.72, .72)
	icon({"heart": "heart", "charge": 13, "coin": "gold", "reroll": "retry", "dash": "dash"}[TALENTS[i][0]], 0, 0, CREAM)
	pen.restore()


## Rows in the order shown: hearts, dashes and charge first, then the rest.
const TALENT_ORDER := [0, 6, 1, 2, 3, 4, 5]
const TALENT_ROW := 78.0


func _talent_row(i: int, y: float) -> void:
	var lv: int = talents[i]
	var top: int = TALENTS[i][3].size()
	var full := lv >= top
	var price := talent_price(i)
	var can := not full and bank >= price
	var h := TALENT_ROW
	var held := down(19, y, 382, h)
	panel_box(19, y, 382, h, 16, "#ffffff30" if held else "#0d1f23a6", ICE if full else "#ffffff22", 2.0 if full else 1.0)
	var lit := ui_time - talent_at
	if talent_last == i and lit < .5:
		pen.box(19, y, 382, h, 16, ICE + "%02x" % int(90 * (1 - lit / .5)))
	talent_icon(i, 56, y + h / 2)
	pen.text(TALENTS[i][1], 94, y + 24, 20, WHITE, "left")
	var px := 94 + pen.measure(TALENTS[i][1], 20) + 14
	var gap := 15.0 if top <= 5 else 12.0
	for k in top:
		pen.disc(px + k * gap, y + 25, 5 if top <= 5 else 4.5, GOLD if k < lv else "#35544b")
	var line := talent_line(i, lv) if full else ("%s   다음 %s" % [talent_line(i, lv), talent_line(i, lv + 1).split(" ")[-1]] if lv else "다음 " + talent_line(i, 1))
	fit(line, 94, y + 54, 15, 196, "#d0e3d8")
	if full:
		pen.text("최대", 366, y + h / 2, 18, ICE, "center")
	else:
		pen.box(300, y + h / 2 - 20, 88, 40, 12, "#ffcb70" if can else "#294940")
		fit("%d 코인" % price, 344, y + h / 2, 17, 78, "#26221c" if can else GEAR_RED, "center")
	pen.restore()
	if not full:
		button(19, y, 382, h, buy_talent.bind(i))


func workshop_ui() -> void:
	menu_back(true)
	back_button(go_home)
	coin_text(74, 39)
	pen.text("공방", 210, 104, 36, WHITE)
	look(work_keys(), work_seen)
	for j in TALENT_ORDER.size():
		_talent_row(TALENT_ORDER[j], 164 + j * (TALENT_ROW + 5))
	fit(workshop_note, 210, 768, 17, 380, GEAR_RED if workshop_bad else GOLD, "center")
	not_stored(806)


## The workshop button under the capsule. A dot shows while a level can be bought.
func _workshop_switch() -> void:
	# The dot shows only for a level that came within reach since the last visit.
	home_tab(0, "공방", open_workshop, _tab_icon.bind(5), null, unseen(work_keys(), work_seen))
	# Only once a level can be bought, so the tap leads somewhere. The line sits low, at the hero's feet and above its
	# name, clear of its face and of the best-score row under the title; the hand points at the tile.
	if talent_ready() and hint_up("work", 6.0):
		var t := "코인으로 공방에서 강해져요!"
		# 550 to 586: clear of the name (28 px at 606, its top near 592).
		hint_box(t, 550, TAB_COLS[1] - 8 - minf(pen.measure(t, 15) + 56, 404) / 2)
		var u: float = hint_on.shown
		pen.save()
		pen.alpha = clampf(minf(u / .2, (6.0 - u) / .4), 0, 1)
		tut_hand(TAB_COLS[1] - 6 - 6 * absf(sin(ui_time * 5)), TAB_TOP + 2 * (TAB_W + TAB_GAP) + 32, false, PI / 2)
		pen.restore()


# Hero mastery (MASTERY_* in core.gd): level badges, the XP bar and what the next level gives

const MASTERY_ROW := 36.0


## A gold badge "Lv n" from x, centred on y. Gives its width.
func mastery_badge(x: float, y: float, lv: int, n := 14.0) -> float:
	var t := "Lv %d" % lv
	var w := pen.measure(t, n) + n
	pen.box(x, y - n * .85, w, n * 1.7, n * .85, "#ffcb70")
	pen.text(t, x + w / 2, y + 1, n, "#26221c")
	return w


func mastery_bar(x: float, y: float, w: float, h: float, k: float) -> void:
	pen.box(x, y, w, h, h / 2, "#294940")
	if k > 0:
		pen.box(x, y, maxf(h, w * minf(k, 1)), h, h / 2, GOLD)


## How far n shards of a hero are toward its next level, 0 to 1. Full at the top level.
func mastery_part(n: float, who := -1) -> float:
	var need: int = level_cost(hero if who < 0 else who)[0]
	return 1.0 if need <= 0 else n / need


## What reaching a level gives, short. Every level also gives coins +1% in that hero's runs.
func mastery_gift(who: int, lv: int) -> String:
	if MASTERY_UP.has(lv):
		return MASTERY_SKILL[who][MASTERY_UP.find(lv)]
	return "다이아 +%d" % MASTERY_DIA[lv] if MASTERY_DIA[lv] else "코인 +%d%%" % roundi(100 * LEVEL_COIN_UP)


func mastery_next(who: int) -> String:
	var lv := mastery_level(who)
	return "모든 보상을 받았어요" if lv >= LEVEL_MAX else "다음 Lv %d   %s" % [lv + 1, mastery_gift(who, lv + 1)]


## The skill boosts a hero holds and its coin bonus, as one line.
func mastery_held(who: int) -> String:
	var lv := mastery_level(who)
	var bits := []
	for k in MASTERY_UP.size():
		if lv >= MASTERY_UP[k]:
			bits.append(MASTERY_SKILL[who][k])
	if lv > 1:
		bits.append("코인 +%d%%" % roundi(100 * LEVEL_COIN_UP * (lv - 1)))
	return "   ".join(bits)


## What a hero's grade adds, as one line, or "" for 레어.
func grade_bonus(who: int) -> String:
	var g := Capsule.grade_of_hero(who)
	if g == 0:
		return ""
	return "%s 하트 +%d  충전 %d%%  스킬 %d%% 빨라요" % [Capsule.GRADES[g], GRADE_HEARTS[g], roundi(100 * GRADE_QUICK[g]), roundi(100 * GRADE_SKILL[g])]


## A hero's skill as one line: its name in gold, then what it does. Shrinks to fit w.
func skill_line(who: int, x: float, y: float, n: float, w: float, align := "left") -> void:
	var name: String = SKILLS[who][0]
	var line: String = SKILLS[who][1]
	var full := pen.measure(name, n) + n * .6 + pen.measure(line, n)
	var size := minf(n, n * w / full)
	var left := x - full * size / n / 2 if align == "center" else x
	pen.text(name, left, y, size, GOLD, "left")
	pen.text(line, left + pen.measure(name, size) + size * .6, y, size, WHITE, "left")


## "+20" after the shard icon of a grade, centred on x.
func shard_gain(_who: int, grade: int, n: int, x: float, y: float, size: float) -> void:
	var t := "조각 +%d" % n if size >= 16 else "+%d" % n
	var w := size * 1.1 + 4 + pen.measure(t, size)
	cap_icon("shard_%d" % (grade + 1), x - w / 2 + size * .55, y - 1, size * 1.1)
	pen.text(t, x - w / 2 + size * 1.1 + 4, y, size, GOLD, "left")


## A hero's level badge (or its shard icon), its shard bar toward the next level and the count, from x on a row
## centred at y.
func shard_meter(who: int, x: float, y: float, w: float, badge := true) -> void:
	var bw := 20.0
	if badge:
		bw = mastery_badge(x, y, mastery_level(who), 13)
	else:
		cap_icon("shard_%d" % (Capsule.grade_of_hero(who) + 1), x + 9, y - 1, 18)
	var need: int = level_cost(who)[0]
	var t := "최고 Lv" if need <= 0 else "%d / %d" % [hero_shards[who], need]
	var tw := pen.measure(t, 14)
	mastery_bar(x + bw + 8, y - 5, w - bw - 16 - tw, 10, mastery_part(hero_shards[who], who))
	pen.text(t, x + w, y + 1, 14, ICE if can_level(who) else "#b0d4c4", "right")


## The level-up button: the coin price, gold when it can be paid, dim with what is missing when not.
func _level_button(who: int, x: float, y: float, w: float, h: float) -> void:
	var cost := level_cost(who)
	var can := can_level(who) and ui_time >= level_guard_until
	var held := down(x, y, w, h)
	pen.box(x, y, w, h, 12, ("#edac54" if held else "#ffcb70") if can else "#294940")
	pen.text("Lv 업", x + w / 2, y + h * .32, 16, "#26221c" if can else WHITE)
	var t := str(cost[1])
	var tw := pen.measure(t, 15) + 20
	pen.save()
	pen.translate(x + w / 2 - tw / 2 + 8, y + h * .72)
	pen.scale(.32, .32)
	icon("gold", 0, 0, GOLD)
	pen.restore()
	pen.text(t, x + w / 2 - tw / 2 + 20, y + h * .73, 15, "#26221c" if can else (GOLD if bank >= cost[1] else "#ff8a7a"), "left")
	pen.restore()
	button(x, y, w, h, tap_level.bind(who), "buy")


var level_guard_until := 0.0


## One tap levels the hero once. A tap right after is ignored, so a double tap pays once.
func tap_level(who: int) -> void:
	if ui_time < level_guard_until:
		return
	if not level_up(who):
		var cost := level_cost(who)
		toast = "조각이 %d개 모자라요" % (cost[0] - hero_shards[who]) if hero_shards[who] < cost[0] else "%d 코인 남았어요" % (cost[1] - bank)
		sample("error_001", .105, 1.08)
		return
	level_guard_until = ui_time + LEVEL_GUARD
	toast = "%s Lv %d 달성   %s" % [CAST[who][0], hero_lv[who], mastery_gift(who, hero_lv[who])]
	save()
	online.log_event("hero_level", {"hero": who, "level": hero_lv[who]})
	if not cue("ui_level"):
		sample("handleCoins", .16)
		chime([523, 659, 784, 1046], .07, .045)


## The shop's panel under the cards: the chosen hero's grade, name and level, its skill in one line, the shard bar
## and the level-up button. Everything else is on the detail card (자세히).
func _mastery_panel(y: float) -> void:
	var lv := mastery_level()
	pen.box(17, y, 386, 136, 14, "#1c3933")
	var name: String = CAST[hero][0]
	cap_icon("rank_%d" % (Capsule.grade_of_hero(hero) + 1), 42, y + 24, 20)
	fit(name, 58, y + 24, 17, 190, ICE, "left")
	mastery_badge(58 + minf(190, pen.measure(name, 17)) + 10, y + 24, lv, 13)
	var held := down(307, y + 2, 88, 44)
	pen.box(313, y + 8, 76, 32, 12, "#3d6759" if held else "#294940")
	pen.text("자세히", 351, y + 24, 14, WHITE)
	pen.restore()
	button(307, y + 2, 88, 44, open_hero_info.bind(hero))
	skill_line(hero, 33, y + 58, 16, 354)
	var by := y + 104
	if lv >= LEVEL_MAX:
		mastery_bar(33, by - 5, 250, 10, 1.0)
		pen.text("최고 Lv", 387, by + 1, 15, ICE, "right")
		return
	shard_meter(hero, 33, by, 244, false)
	_level_button(hero, 289, by - 23, 98, 46)
	# Said once, over the skill line inside this panel: above it, it covered the last card row. The result only
	# says the shards are in, so two notes never stack there.
	if hint_up("level"):
		hint_box("조각을 모아 영웅 Lv 업. Lv 5와 10엔 스킬 강화", y + 40)


## The hero whose detail card is open over the shop, or -1.
var hero_info := -1


func open_hero_info(who: int) -> void:
	hero_info = who
	sample("bookFlip1", .11, 1.3)


func close_hero_info() -> void:
	hero_info = -1


## The detail card: what the panel and the cards leave out. A tap anywhere closes it.
func _hero_info_card() -> void:
	var i := hero_info
	buttons = []
	button(0, 0, W, H, close_hero_info)
	pen.rect(0, 0, W, H, "#0a1415dc")
	pop_in("hero_info", 210, 400)
	pen.box(29, 150, 362, 500, 18, "#1d3d35")
	var g := Capsule.grade_of_hero(i)
	pen.text(CAST[i][0], 210, 194, 28, WHITE)
	var tag := "%s 영웅" % Capsule.GRADES[g]
	var tw := pen.measure(tag, 15)
	cap_icon("rank_%d" % (g + 1), 210 - tw / 2 - 4, 226, 18)
	pen.text(tag, 210 - tw / 2 + 8, 227, 15, Capsule.GRADE_INK[g], "left")
	pen.save()
	pen.translate(210, 312)
	pen.scale(1.4, 1.4)
	pedestal(CAST[i][1], 0, 0, true)
	pen.restore()
	skill_line(i, 210, 380, 16, 330, "center")
	fit(CAST[i][3], 210, 406, 14, 330, "#b0d4c4", "center")
	var stats := "돌진 %d회     충전 %s초" % [BASE_SLOTS[i], num(snappedf(base_delay(i), .01))]
	if hero_best[i]:
		stats += "     최고 웨이브 %d" % hero_best[i]
	fit(stats, 210, 440, 15, 330, WHITE, "center")
	var y := 472.0
	for line: Array in [[grade_bonus(i), Capsule.GRADE_INK[g]], [mastery_held(i), GOLD], [mastery_next(i), CREAM]]:
		if line[0]:
			fit(line[0], 210, y, 15, 330, line[1], "center")
			y += 28
	pill(110, 580, 200, 52, "닫기", close_hero_info, false)
	pen.restore()


## The result's shard row: the level badge, the bar filling with this run's shards and how many it was.
func _mastery_result(y: float) -> void:
	var m := run_mastery
	var k := smooth((ui_time - float(m.at) - .5) / 1.3)
	var n: float = lerpf(m.from, m.to, k)
	var lv := mastery_level(m.who)
	panel_box(19, y, 382, MASTERY_ROW, 14, "#0d1f23a6", "#ffffff22")
	var w := mastery_badge(31, y + MASTERY_ROW / 2, lv, 14)
	var label := "+%d 코인" % m.coins if m.coins else "조각 +%d" % m.xp
	var lw := pen.measure(label, 15)
	pen.text(label, 387, y + MASTERY_ROW / 2, 15, GOLD, "right")
	if not m.coins:
		cap_icon("shard_%d" % (Capsule.grade_of_hero(m.who) + 1), 387 - lw - 12, y + MASTERY_ROW / 2 - 1, 18)
		lw += 22
	var bx := 31 + w + 12
	mastery_bar(bx, y + MASTERY_ROW / 2 - 5, 387 - lw - 14 - bx, 10, mastery_part(n, m.who))
	var need: int = level_cost(m.who)[0]
	if need > 0 and m.to >= need and n >= need:
		_mastery_up(m)


## The line over the hero once the bar fills: the shards for the next level are in, level up in the shop.
func _mastery_up(m: Dictionary) -> void:
	if not m.has("up_at"):
		m.up_at = ui_time
		if not cue("ui_level"): chime([523, 659, 784, 1046], .07, .045)
	var line := "Lv %d 조각이 모였어요   상점에서 Lv 업" % (mastery_level(m.who) + 1)
	var pw := minf(pen.measure(line, 15) + 34, 390)
	pen.save()
	pen.alpha = clampf((ui_time - float(m.up_at)) / .25, 0, 1)
	panel_box(210 - pw / 2, 111, pw, 30, 15, "#1d4a3fe6", GOLD, 1.5)
	fit(line, 210, 126, 15, pw - 26, WHITE, "center")
	pen.restore()


# Character shop

func open_shop() -> void:
	sample("bookFlip1", .15)
	shop_grade = Capsule.grade_of_hero(hero)
	shop_from = mode
	hero_info = -1
	buying = -1
	trail_buying = -1
	toast = ""
	mode = "shop"


func close_shop() -> void:
	buying = -1
	mode = shop_from


func select(i: int, confirm := false) -> void:
	if not owned.has(i) and Capsule.HEROES.has(i):
		open_capsule()
		return
	var title: String = CAST[i][0]
	var price: int = CAST[i][2]
	var purchase := not owned.has(i)
	if purchase:
		if bank < price:
			toast = "%s 구매까지 %d 코인 남았어요" % [title, price - bank]
			buying = -1
			sample("error_001", .105, 1.08)
			return
		if not confirm or buying != i:
			ripple = {}
			buying = i
			confirm_at = ui_time + .31
			toast = ""
			sample("bookFlip1", .11, 1.3)
			return
		sample("handleCoins", .16)
		bank -= price
		owned.append(i)
		online.log_event("shop_buy", {"item": "hero", "id": i, "price": price})
		feats_check(true)
	hero = i
	online.log_event("hero_select", {"hero": i})
	save()
	buying = -1
	toast = title + " 선택 완료"
	var at := shop_card(i)
	ripple = {"mode": "shop", "x": at.x + 49, "y": at.y + 48, "t": ui_time, "x0": at.x, "y0": at.y}
	if not purchase:
		chime([659, 880], .061, .034)
	elif not cue("ui_buy"):
		chime([523, 659, 784, 1046], .061, .034)


## The hero cards: two across, four rows a page, one page a grade.
const HERO_CARD_H := 96.0
## 211 leaves the grade tabs above 57 to tap (44 CSS px on a 360 x 640 phone).
const HERO_CARD_TOP := 211.0
const HERO_CARD_STEP := 103.0


## The heroes of the open grade page, in capsule order (the coin heroes of 레어 among them).
func shop_page() -> Array:
	var out := []
	for o: Array in Capsule.POOL:
		if o[0] == "hero" and o[3] == shop_grade and not out.has(o[1]):
			out.append(o[1])
	# A hero in no capsule entry (none today) shows on the 레어 page.
	if shop_grade == 0:
		for i in CAST.size():
			if not Capsule.POOL.any(func(o: Array) -> bool: return o[0] == "hero" and o[1] == i):
				out.append(i)
	return out


## Where hero i's card is on its page.
func shop_card(i: int) -> Vector2:
	var k := maxi(0, shop_page().find(i))
	@warning_ignore("integer_division")
	return Vector2(17.0 + k % 2 * 197, HERO_CARD_TOP + k / 2 * HERO_CARD_STEP)


## The three grade pages: name, how many heroes, in the grade's colour. A dot on a page with a hero to level.
func _grade_tabs() -> void:
	for g in Capsule.GRADES.size():
		var x := 17.0 + g * 130
		var on := g == shop_grade
		var held := down(x, 155, 126, 44)
		var ink: String = Capsule.GRADE_INK[g]
		panel_box(x, 162, 126, 32, 11, fade(ink, .42) if on else "#41675b" if held else "#0d1f2399", ink if on else "#ffffff22", 2 if on else 1)
		var t := "%s %d" % [Capsule.GRADES[g], Capsule.grade_count(g)]
		var tw := pen.measure(t, 15) + 24
		cap_icon("rank_%d" % (g + 1), x + 63 - tw / 2 + 9, 177, 18)
		pen.text(t, x + 63 - tw / 2 + 24, 178, 15, WHITE if on else ink, "left")
		if not on and range(CAST.size()).any(func(i: int) -> bool: return Capsule.grade_of_hero(i) == g and can_level(i)):
			new_dot(x + 120, 163)
		pen.restore()
		button(x, 155, 126, 44, _shop_grade.bind(g))


func _shop_grade(g: int) -> void:
	if g == shop_grade:
		return
	shop_grade = g
	buying = -1
	ripple = {}
	toast = ""
	sample("click_001", .1)


func _cancel_buy() -> void:
	buying = -1
	ripple = {}


func shop_ui() -> void:
	room_back("shop")
	pen.text("탐험대 상점", 26, 89, 31, WHITE, "left")
	back_button(close_shop)
	coin_text(74, 39)
	_board_tab(22, "캐릭터", shop_tab == 0, _shop_show.bind(0), 117, 80, 10)
	_board_tab(108, "꼬리", shop_tab == 1, _shop_show.bind(1), 117, 80, 10)
	# The other tab gets a dot for what is new there; the open one counts as seen.
	var other := 1 - shop_tab
	if unseen(shop_keys(other), shop_seen):
		new_dot(96 + 86 * other, 121)
	look(shop_keys(shop_tab), shop_seen)
	_board_tab(194, "뽑기", false, open_capsule, 117, 80, 10)
	if shop_tab == 1:
		_trail_shop()
		return
	_grade_tabs()
	for i: int in shop_page():
		var at := shop_card(i)
		var x := at.x
		var y := at.y
		var on := i == hero
		var have := owned.has(i)
		var held := down(x, y, 189, HERO_CARD_H)
		pen.box(x, y, 189, HERO_CARD_H, 14, "#3d6759" if held else "#315b49" if on else "#1c3933", ICE if on else null, 2)
		# The toy stands a little low, so the level badge above it stays clear of its head.
		pedestal(CAST[i][1], x + 44, y + 60, held or on)
		if have:
			mastery_badge(x + 9, y + 15, mastery_level(i), 12)
			# A dot once its shards and the coins pay for the next level; the counts are in the panel below.
			if can_level(i):
				new_dot(x + 181, y + 9)
		# Only the name over the chip; dashes, charge and best wave are on the hero's detail card.
		fit(CAST[i][0], x + 132, y + 36, 19, 94, WHITE, "center")
		# What a tap does, as a chip: chosen, choose, the price, or the capsule that gives it.
		var chip := "선택 중" if on else "선택" if have else "%d 코인" % CAST[i][2]
		var fill: Variant = ICE if on else "#41675b" if have else "#ffcb70"
		var ink: String = "#10302a" if on else WHITE if have else "#26221c"
		var rim: Variant = null
		if not have and Capsule.HEROES.has(i):
			var g := Capsule.grade_of_hero(i)
			chip = "%s 캡슐" % Capsule.GRADES[g]
			fill = fade(Capsule.GRADE_INK[g], .3)
			rim = Capsule.GRADE_INK[g]
			ink = WHITE
		pen.box(x + 84, y + 67, 96, 24, 12, fill, rim, 1.5)
		fit(chip, x + 132, y + 79, 15, 86, ink, "center")
		pen.restore()
		button(x, y, 189, HERO_CARD_H, select.bind(i), "hero", i)
	# The chosen hero's skill stays on screen under the cards, with its real numbers.
	pen.text(toast, 210, 619, 15, GOLD)
	_mastery_panel(640)
	not_stored(812, 13)
	if hero_info >= 0:
		_hero_info_card()
		return
	if buying < 0:
		return
	buttons = []
	var i := buying
	var price: int = CAST[i][2]
	pen.rect(0, 0, W, H, "#0a1415dc")
	pen.box(29, 190, 362, 421, 18, "#1d3d35")
	pen.text(CAST[i][0], 210, 237, 28, WHITE)
	pen.save()
	pen.translate(210, 333)
	pen.scale(1.56, 1.56)
	pedestal(CAST[i][1], 0, 0, true)
	pen.restore()
	skill_line(i, 210, 399, 16, 330, "center")
	fit(CAST[i][3], 210, 423, 13, 330, "#b0d4c4", "center")
	pen.text("구매 후 잔액", 210, 451, 15, ICE)
	pen.text("%d 코인" % (bank - price), 210, 484, 23, GOLD)
	icon_button(50, 531, "close", _cancel_buy, "취소", 121)
	icon_button(181, 529, "gold", select.bind(i, true), "%d 코인으로 구매" % price, 189, true)
	buttons[-1].kind = "buy"
	if ui_time < confirm_at:
		buttons.pop_back()
		pen.box(181, 527, 189, 60, 10, "#70453244")


func _shop_show(tab: int) -> void:
	shop_tab = tab
	hero_info = -1
	buying = -1
	trail_buying = -1
	toast = ""
	sample("click_001", .1)


## A straight piece of trail for the shop, drawn the way the dash draws it.
func trail_sample(style: int, x: float, y: float, length: float, w: float) -> void:
	var pieces := ceili(length / 12)
	for j in pieces:
		var t := 1 - .55 * j / pieces
		pen.save()
		pen.translate(x + length - (j + 1) * 12, y)
		pen.alpha = .3 + .7 * t
		trail_piece(style, j + int(ui_time * 10), 12, w * sqrt(t), t, ICE)
		pen.restore()


func pick_trail(i: int) -> void:
	var title: String = TRAILS[i][0]
	var price: int = TRAILS[i][1]
	if trails_owned.has(i):
		trail_style = i
		trail_buying = -1
		save()
		toast = title + " 꼬리 선택 완료"
		chime([659, 880], .061, .034)
		return
	if bank < price:
		trail_buying = -1
		toast = "%s 꼬리까지 %d 코인 남았어요" % [title, price - bank]
		sample("error_001", .105, 1.08)
		return
	if trail_buying != i:
		trail_buying = i
		toast = "한 번 더 누르면 %d 코인으로 구매해요" % price
		sample("bookFlip1", .11, 1.3)
		return
	bank -= price
	trails_owned.append(i)
	online.log_event("shop_buy", {"item": "trail", "id": i, "price": price})
	trail_style = i
	trail_buying = -1
	save()
	toast = title + " 꼬리 구매 완료"
	if not cue("ui_buy"):
		sample("handleCoins", .16)
		chime([523, 659, 784, 1046], .061, .034)


func _trail_shop() -> void:
	for i in TRAILS.size():
		@warning_ignore("integer_division")
		var y := 166.0 + i / 2 * 68
		var x := 17.0 + i % 2 * 197
		var on := i == trail_style
		var have := trails_owned.has(i)
		var held := down(x, y, 189, 64)
		pen.box(x, y, 189, 64, 14, "#3d6759" if held else "#315b49" if on else "#1c3933", ICE if on else GOLD if trail_buying == i else null, 2)
		pen.save()
		# The sample keeps to the lower band, under the name and the price.
		pen.clip(x + 6, y + 31, 177, 28)
		trail_sample(i, x + 14, y + 46, 158, 7)
		pen.restore()
		fit(TRAILS[i][0], x + 16, y + 19, 18, 100, WHITE)
		var state := "선택 중" if on else "선택" if have else "구매" if trail_buying == i else "%d 코인" % TRAILS[i][1]
		pen.text(state, x + 173, y + 19, 16, ICE if have else GOLD, "right")
		pen.restore()
		button(x, y, 189, 64, pick_trail.bind(i))
	var show := trail_buying if trail_buying >= 0 else trail_style
	pen.box(17, 512, 386, 96, 14, "#1c3933")
	pen.save()
	pen.clip(23, 518, 374, 84)
	trail_sample(show, 40, 560, 250, 15)
	hero_art(318, 560, hero_size(), false)
	pen.restore()
	pen.text(toast if toast else "돌진 꼬리 모양만 바뀌어요", 210, 637, 15, GOLD)
	not_stored(661, 13)


## Up to two decimals, without trailing zeros.
static func num(v: float) -> String:
	return String.num(v, 2).trim_suffix(".0")


# Capsule draw. Diamonds buy capsules; the odds are always one tap away.
# The art in 뽑기_아이콘_작업지시서.md drops in by name: icons as art/ui/capsule/<name>.webp,
# effects through tools/pack_vfx.cjs into art/vfx/toy. Until then each name has a drawn stand-in here.

var cap_icons := {}
## When the pity counter last went up, for its small tick on the machine screen.
var pity_tick_at := -9.0
const Reveal := preload("res://art/ui/capsule/reveal/list.gd")
## Placement measured from the RevealMove videos (840 wide, so halved here).
## The machine: its source cell's top centre lands at MACHINE_AT, at MACHINE_G game px per source px.
const MACHINE_AT := Vector2(209, 131)
const MACHINE_G := .52
## The pouring machine of ten sits a little smaller in its wider cell.
const MACHINE_TEN_G := .455
## The single capsule leaves the hole, drops to CAP_DROP_Y, then rests at CAP_REST, at CAP_G game px per source px.
const HOLE := Vector2(209, 476)
const CAP_DROP_Y := 541.0
const CAP_REST := Vector2(210, 415)
const CAP_G := .66
## The bowl's light, below the capsule's centre.
const BOWL_DY := 52.0
## Ten capsules lie in two rows of five after the pour, then gather in rows of three, four and three.
const CAP_POUR_G := .22
const CAP_TEN_G := .2585
const TEN_FLOOR := [[52.0, 489.0], [130.0, 489.0], [209.0, 489.0], [287.0, 489.0], [365.0, 489.0], [52.0, 574.0], [130.0, 574.0], [209.0, 574.0], [287.0, 574.0], [365.0, 574.0]]
const TEN_GRID := [[87.0, 215.0], [209.0, 215.0], [333.0, 215.0], [59.0, 424.0], [163.0, 424.0], [261.0, 424.0], [359.0, 424.0], [87.0, 632.0], [209.0, 632.0], [333.0, 632.0]]
## The dark behind the reveal.
## Capsule frame where the tier-up stars start over a 에픽 or 전설 (its colour turns 8.5 frames later).
const RISE_AT := 4.0
const CAP_FX := {"cap_shine": "fx_shine", "cap_floor": "fx_floor", "cap_rise": "fx_rise", "cap_dupe": "fx_dupe", "cap_new": "fx_new", "pity_tick": "fx_pity"}
const VEIL := "#0f1a2a"
var reveal_tex := {}


func open_capsule() -> void:
	sample("bookFlip1", .15)
	if mode != "capsule":
		capsule_from = mode
	buying = -1
	capsule_panel = ""
	cap_show = {}
	toast = ""
	buttons = []
	mode = "capsule"


func close_capsule() -> void:
	cap_show = {}
	reveal_tex.clear()
	capsule_panel = ""
	toast = ""
	buttons = []
	mode = capsule_from if capsule_from == "shop" else "home"


func _capsule_panel(which: String) -> void:
	capsule_panel = which
	sample("bookFlip1", .12)


## The back button: a panel first, then a running show, then the screen.
func capsule_back() -> void:
	if capsule_panel:
		capsule_panel = ""
	elif cap_show.size():
		cap_skip() if ui_time - cap_show.t0 < _cap_reveal(cap_show) else cap_done()
	else:
		close_capsule()


## Pays and draws n capsules, saves, then starts the show. The draw uses its own random source.
func draw_capsules(n: int) -> Array:
	var cost := Capsule.COST_TEN if n >= 10 else Capsule.COST_ONE
	if dia < cost:
		toast = "다이아가 %d개 모자라요" % (cost - dia)
		sample("error_001", .105, 1.08)
		return []
	dia -= cost
	var out := []
	for k in n:
		var i := Capsule.roll(capsule_rng, pity, legend_pity)
		var o: Array = Capsule.POOL[i]
		var r := {"slot": i, "grade": o[3], "hero": -1, "coins": 0, "new": false, "shards": 0}
		draws += 1
		# Pity counts draws since the last 에픽 or better.
		pity = 0 if o[3] >= 1 else pity + 1
		legend_pity = 0 if o[3] >= 2 else legend_pity + 1
		if o[0] == "hero":
			r.hero = o[1]
			# The first draw of a hero brings the hero; after that its shards, or coins once it is at the top.
			if owned.has(o[1]):
				r.coins = add_shards(o[1], Capsule.SHARDS[o[3]])
				r.shards = 0 if r.coins else Capsule.SHARDS[o[3]]
			else:
				owned.append(o[1])
				r.new = true
		else:
			r.coins = o[1]
			bank += r.coins
		out.append(r)
	feats_check(true)
	save()
	online.log_event("capsule_draw", {"count": n, "cost": cost, "heroes": out.filter(func(a: Dictionary) -> bool: return a.hero >= 0).map(func(a: Dictionary) -> int: return a.hero)})
	var lead := 0
	for k in out.size():
		var a: Dictionary = out[k]
		var b: Dictionary = out[lead]
		if a.grade > b.grade or a.grade == b.grade and a.new and not b.new:
			lead = k
	var grades := out.map(func(a: Dictionary) -> int: return a.grade)
	var ten := out.size() > 1
	# Load the sheets now, so the show never stops halfway to read one.
	for a: Dictionary in out:
		_rv("cap_%s%s" % [Capsule.SHEET[a.grade], "_s" if ten else ""])
		_rv("pop_%d" % (a.grade + 1))
		if a.hero >= 0:
			_rv("hero_%s%s" % [CAST[a.hero][1], "_s" if ten else ""])
	for fx: String in ["fx_floor", "fx_dupe", "fx_new"]:
		_rv(fx)
	if not ten and out[0].grade > 0:
		# A single 에픽 or 전설 starts as a blue capsule and turns at the rise.
		_rv("cap_blue")
		_rv("fx_rise")
	if ten:
		_rv("machine_ten_a")
		_rv("machine_ten_b")
	cap_show = {"t0": ui_time, "list": out, "lead": lead, "cue": 0, "ten": ten, "grades": grades, "starts": Capsule.ten_starts(grades) if ten else []}
	toast = ""
	sample("handleCoins", .16)
	chime([523, 659, 784, 1046], .061, .034)
	return out


func _cap_lead(show: Dictionary) -> Dictionary:
	return show.list[show.lead]


## Seconds from the start of a show until the prize's name is up.
func _cap_reveal(show: Dictionary) -> float:
	return Capsule.ten_reveal(show.grades) if show.ten else Capsule.one_reveal()


## Jumps to the prize, with only its own sound. The hero keeps playing its move from there.
func cap_skip() -> void:
	if cap_show.is_empty():
		return
	cap_show.t0 = ui_time - _cap_reveal(cap_show)
	cap_show.cue = _cap_cues(cap_show).size() - 1


## Back to the machine. A draw with nothing 에픽 or better ticks the pity counter there.
func cap_done() -> void:
	if cap_show.size() and pity > 0 and cap_show.list.back().grade < 1:
		pity_tick_at = ui_time
	cap_show = {}
	_rv_forget()


## When each sound of the show plays, in seconds. Frame numbers are the art's, at 24 a second.
func _cap_cues(show: Dictionary) -> Array:
	var fps := Capsule.FPS
	var out := [[0.0, "turn"]]
	if show.ten:
		out.append([6 / fps, "clack"])
		out.append([12 / fps, "clack"])
		for k in 10:
			out.append([(8 + k * 2.6) / fps, "bounce"])
		out.append([Capsule.TEN_POUR / fps, "rise"])
		var starts: Array = show.starts
		var first: int = starts.min()
		for k in 3:
			out.append([(first + 4 + k * 8) / fps, "shake"])
		for k in starts.size():
			var opens: float = starts[k] + Capsule.OPEN - Capsule.APPROACH + (Capsule.LEGEND_HOLD if show.grades[k] >= 2 else 0)
			out.append([opens / fps, "open" if show.grades[k] >= 1 else "pop"])
	else:
		var lead := float(Capsule.ONE_LEAD)
		out.append([8 / fps, "clack"])
		out.append([16 / fps, "clack"])
		out.append([(lead - 3) / fps, "bounce"])
		out.append([(lead + 2) / fps, "rise"])
		for c in [18, 24, 30, 36]:
			out.append([(lead + c) / fps, "shake"])
		out.append([(lead + Capsule.OPEN) / fps, "open"])
	out.append([_cap_reveal(show) - .2, "prize"])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


func _cap_sound(kind: String, lead: Dictionary) -> void:
	match kind:
		"turn":
			if not cue("cap_turn"): sample("roll", .12, 1.1)
		"clack":
			if not cue("cap_clack"): sample("lock_01", .1, 1.15)
		"bounce": sample("bounce", .08, 1.25)
		"shake":
			if not cue("cap_shake", 0, 1 + .1 * lead.grade): sample("click_001", .11, 1.2 + .1 * lead.grade)
		"rise": chime([523, 659, 784], .04, .03)
		"pop": sample("click_001", .09, 1.5)
		"open":
			if not cue("cap_open"): sample("reveal", .14)
		"prize":
			if lead.hero >= 0 and cue(["cap_rare", "cap_epic", "cap_legend"][clampi(lead.grade, 0, 2)]):
				pass
			elif lead.hero >= 0:
				chime([[523, 659, 784, 1046], [523, 659, 784, 1046, 1318], [392, 523, 659, 784, 1046, 1318, 1568]][lead.grade], .07, .05)
			else:
				sample("handleCoins", .16)


# Named art with drawn stand-ins

## An icon from the brief: coin, diamond, ticket, shard_1-4, rank_1-4, odds, pity, lock, soon.
func cap_icon(id: String, x: float, y: float, size: float) -> void:
	if not cap_icons.has(id):
		var path := "res://art/ui/capsule/%s.webp" % id
		cap_icons[id] = load(path) if ResourceLoader.exists(path) else null
	var pic: Texture2D = cap_icons[id]
	if pic:
		pen.picture(pic, x - size / 2, y - size / 2, size, size)
		return
	var r := size / 2
	var tier := clampi(int(id.right(1)) - 1, 0, 2)
	var base := id.left(-2) if id.right(2).begins_with("_") else id
	# The modelled icons on the shared sheet. Their tier numbers start at 2, after the art's cap_pop names.
	var key := "%s_%d" % [base, tier + 2] if base in ["rank", "shard"] else id
	if ICON_CELLS.has(key):
		pen.save()
		pen.translate(x, y)
		pen.scale(size / 50, size / 50)
		icon(key, 0, 0, WHITE)
		pen.restore()
		return
	match base:
		"coin":
			pen.save()
			pen.translate(x, y)
			pen.scale(size / 50, size / 50)
			icon("gold", 0, 0, GOLD)
			pen.restore()
		"diamond":
			dia_icon(x, y, r * .9)
		"rank":
			var ink := Color.html(Capsule.GRADE_INK[tier])
			var shield := PackedVector2Array([Vector2(x - r * .8, y - r * .75), Vector2(x + r * .8, y - r * .75), Vector2(x + r * .8, y), Vector2(x, y + r * .9), Vector2(x - r * .8, y)])
			pen.stroke(shield, ink.darkened(.5), maxf(1.5, r * .14), true)
			pen.convex(shield, ink)
			pen.convex(PackedVector2Array([Vector2(x - r * .8, y - r * .75), Vector2(x, y - r * .75), Vector2(x, y + r * .9), Vector2(x - r * .8, y)]), ink.lightened(.25))
			for k in tier + 1:
				star(x + (k - tier / 2.0) * r * .42, y - r * .1, r * .24, 0, "#ffffff", ink.darkened(.45))
		"lock":
			pen.arc(x, y - r * .2, r * .42, PI, TAU, "#c9b07a", r * .2)
			pen.box(x - r * .65, y - r * .25, r * 1.3, r * 1.05, r * .25, "#ffcb3d")
			pen.box(x - r * .65, y - r * .25, r * 1.3, r * .3, r * .15, "#ffe08a")
			pen.disc(x, y + r * .25, r * .14, "#6b4a1e")
		"pity":
			capsule_art(x, y + r * .1, r * .7, 2)
			star(x + r * .62, y - r * .55, r * .3, 0, GOLD, "#5a3418")
		"odds":
			pen.box(x - r * .7, y - r * .55, r * 1.4, r * 1.1, r * .2, "#fff0c8")
			pen.oval(x - r * .7, y, r * .22, r * .55, "#e8d6a8")
			pen.oval(x + r * .7, y, r * .22, r * .55, "#e8d6a8")
		"soon":
			pen.convex(PackedVector2Array([Vector2(x - r * .6, y - r * .8), Vector2(x + r * .6, y - r * .8), Vector2(x, y)]), "#8fd0ff")
			pen.convex(PackedVector2Array([Vector2(x, y), Vector2(x + r * .6, y + r * .8), Vector2(x - r * .6, y + r * .8)]), "#8fd0ff")
			pen.convex(PackedVector2Array([Vector2(x - r * .3, y + r * .8), Vector2(x + r * .3, y + r * .8), Vector2(x, y + r * .4)]), "#ffcb3d")
			pen.box(x - r * .8, y - r * .98, r * 1.6, r * .22, r * .1, "#c98a1e")
			pen.box(x - r * .8, y + r * .76, r * 1.6, r * .22, r * .1, "#c98a1e")
		"ticket":
			pen.box(x - r, y - r * .55, r * 2, r * 1.1, r * .25, "#ffcb70")
			capsule_art(x, y - r * .05, r * .32, 1)
		"shard":
			pen.box(x - r * .6, y - r * .6, r * 1.2, r * 1.2, r * .25, Capsule.GRADE_INK[tier])
			pen.disc(x + r * .6, y, r * .26, Capsule.GRADE_INK[tier])
			pen.disc(x, y - r * .6, r * .26, Capsule.GRADE_INK[tier])


## An effect from the brief by name, tier 0 to 3 for the four-colour ones, -1 for the rest.
## False once a one-off effect is over.
func cap_vfx(base: String, tier: int, x: float, y: float, t: float, k := 1.0) -> bool:
	# The capsule effects of ToyStudio/Extras, packed with the reveal. k 1 is their own size (two sheet px a game px).
	if base == "cap_shine":
		soft_shine(x, y, 150 * k, tier, t)
		return true
	var fx: String = CAP_FX.get(base, "")
	if fx and Reveal.SHEETS.has(fx):
		var m: Dictionary = Reveal.SHEETS[fx]
		var n: int = m.frames
		var f := floori(t * Capsule.FPS)
		if base == "cap_shine" or base == "cap_new":
			f = posmod(f, n)
		elif t < 0 or f >= n:
			return false
		var half: float = (m.src as Array)[0] / 2.0
		return rv_frame(fx, f, half, half, x, y, .5 * k, Color(1, 1, 1, pen.alpha))
	var id := base if tier < 0 else "%s_%d" % [base, tier + 1]
	if VFX.has(id):
		return vfx(id, x, y, t, 0, k)
	if t < 0:
		return false
	match base:
		"cap_pop":
			return vfx("pop", x, y, t, 0, k * [200.0, 240.0, 280.0, 320.0][tier] / 302)
		"cap_floor":
			return vfx("land", x, y, t, 0, k * 160 / 125)
		"cap_rise":
			var u := t / .5
			if u >= 1:
				return false
			for j in 3:
				star(x + (j - 1) * 20 * k, y - (24 + u * 56 + (1 - absf(j - 1)) * 10) * k, 8 * k * (1 - u * .5), u * 3, GOLD, "#5a3418")
			return true
		"cap_dupe":
			var u := t / .75
			if u >= 1:
				return false
			for j in 6:
				var a := -PI / 2 + (j - 2.5) * .45
				var out := minf(1, u * 2.2)
				var pull := smooth((u - .45) / .55)
				var px := x + cos(a) * 56 * k * out * (1 - pull)
				var py := y + sin(a) * 50 * k * out - 70 * k * pull
				pen.save()
				pen.translate(px, py)
				pen.scale(.34 * k * (1 - pull * .7), .34 * k * (1 - pull * .7))
				icon("gold", 0, 0, GOLD)
				pen.restore()
			return true
		"cap_new":
			var hop := absf(sin(t * PI * 2)) * 7 * k
			var c := y - hop
			pen.convex(PackedVector2Array([Vector2(x, c), Vector2(x - 17 * k, c - 10 * k), Vector2(x - 17 * k, c + 10 * k)]), "#ff7aa8")
			pen.convex(PackedVector2Array([Vector2(x, c), Vector2(x + 17 * k, c - 10 * k), Vector2(x + 17 * k, c + 10 * k)]), "#ff7aa8")
			pen.disc(x, c, 6 * k, "#ffd1e0")
			return true
		"pity_tick":
			var u := t / .33
			if u >= 1:
				return false
			capsule_art(x, y, 8 * k * (1 + .5 * sin(u * PI)), 2)
			return true
	return false


## A small two-tone capsule for icons and lists: 레어 plain blue, 에픽 purple with a star, 전설 gold with three stars and a red band.
## open 0 to 1 flings the top away, squash presses the bottom.
func capsule_art(x: float, y: float, r: float, grade: int, tilt := 0.0, open := 0.0, squash := 1.0) -> void:
	grade = clampi(grade, 0, 2)
	var ink := Color.html(Capsule.GRADE_INK[grade])
	var cream := Color.html(Capsule.CREAM)
	pen.oval(x + 2, y + r * .92, r * .86, r * .22, "#0a1d1b66")
	pen.save()
	pen.translate(x, y + r)
	pen.scale(1 + (1 - squash) * .6, squash)
	pen.translate(0, -r)
	pen.rotate(tilt)
	pen.sector(0, 0, r, 0, PI, cream.darkened(.2))
	pen.sector(-r * .08, -r * .02, r * .88, .15, PI, cream)
	pen.box(-r, -r * .07, r * 2, r * .16, r * .08, "#ff5e4e" if grade == 2 else cream.darkened(.35))
	if open < 1:
		pen.save()
		pen.translate(open * r * 1.3, -open * r * 2.6 + open * open * r * 1.4)
		pen.rotate(open * 1.9)
		pen.alpha = clampf((1 - open) * 2.5, 0, 1)
		pen.sector(0, -r * .06, r, PI, TAU, ink.darkened(.28))
		pen.sector(-r * .08, -r * .1, r * .88, PI, TAU - .15, ink)
		pen.oval(-r * .36, -r * .55, r * .2, r * .12, ink.lightened(.5))
		if grade == 1:
			star(r * .1, -r * .56, r * .24, 0, "#fff4d6", ink.darkened(.45))
		elif grade == 2:
			for j in 3:
				star((j - 1) * r * .42, -r * (.62 if j == 1 else .44), r * .19, 0, "#fff4d6", ink.darkened(.45))
		pen.restore()
	pen.restore()


# The reveal art: machine, capsules, bursts and the heroes' own moves, packed by tools/pack_capsule.gd.

func _rv(name: String) -> Texture2D:
	if not reveal_tex.has(name):
		var path := "res://art/ui/capsule/reveal/%s.webp" % name
		# On the web this art comes in a second file after the game starts (main.gd _fetch_capsule_art).
		# Until it is there the show draws its plain shapes, and a later look finds the art.
		if not ResourceLoader.exists(path):
			return null
		reveal_tex[name] = load(path)
	return reveal_tex[name]


## The sheets are big, so only the machine stays once a show is over.
func _rv_forget() -> void:
	for name: String in reveal_tex.keys():
		if name != "machine":
			reveal_tex.erase(name)


## Frame f of a reveal sheet, with the source cell's point (sx, sy) at (x, y) and g game px per source px.
func rv_frame(name: String, f: int, sx: float, sy: float, x: float, y: float, g: float, tint := Color.WHITE) -> bool:
	var m: Dictionary = Reveal.SHEETS.get(name, {})
	var tex: Texture2D = _rv(name) if m.size() else null
	if not tex:
		return false
	f = clampi(f, 0, m.frames - 1)
	var w: float = m.w
	var h: float = m.h
	var k: float = g / m.s
	var cols: int = m.cols
	pen.part(tex, Rect2(f % cols * w, floori(float(f) / cols) * h, w, h), x + (m.x0 - sx) * g, y + (m.y0 - sy) * g, w * k, h * k, tint)
	return true


## The capsule machine at its frame f: the single sheet (frames 25-60) or, for ten, the pouring sheet (105-140).
func machine_sprite(f: int, ten := false, tint := Color.WHITE) -> void:
	if ten:
		rv_frame("machine_ten_a" if f < 18 else "machine_ten_b", f % 18, 450, 78, MACHINE_AT.x, MACHINE_AT.y, MACHINE_TEN_G, tint)
	else:
		rv_frame("machine", f, 300, 21, MACHINE_AT.x, MACHINE_AT.y, MACHINE_G, tint)


## A capsule of the reveal at its own frame number c (1-49), source centre (360, 720) at (x, y).
func rv_capsule(grade: int, c: float, x: float, y: float, g: float, small: bool) -> void:
	var name: String = "cap_%s%s" % [Capsule.SHEET[grade], "_s" if small else ""]
	rv_frame(name, clampi(int(c) - 1, 0, Capsule.REST - 1), 360, 720, x, y, g)


## A hero's own move from the capsule at capsule frame c. Its first pose's sole stands on (x, y).
func rv_hero(hero: int, c: float, x: float, y: float, g: float, small: bool) -> void:
	var id: String = CAST[hero][1]
	var a: Array = Reveal.ANCHORS.get(id, [288.0, 500.0, 400.0])
	var fit_k := minf(286.0 / a[2], .688 if small else .89)
	if rv_frame("hero_" + id + ("_s" if small else ""), Capsule.hero_frame(c), a[0], a[1], x, y, g * fit_k):
		return
	# A hero with no capsule move yet (a new one, or before the web's second file is in) stands in its menu pose.
	var s := 250.0 * g * fit_k
	if small:
		# Ten at once: only one big menu sheet stays in memory (toy_sheet), and two stand-ins on different sheets
		# would throw each other out mid-frame and draw as blank squares. The face picture is always there.
		var w := s * 1.3
		face_picture(id, x - w / 2, y - w * .98, w, w)
		return
	toy(id, menu_cell(), x, y - s * FOOT_LINE, s, false, true)


## The burst of confetti and stars as the lid comes off, centred on the capsule.
func rv_pop(grade: int, f: float, x: float, y: float, g: float) -> void:
	var name := "pop_%d" % (grade + 1)
	var m: Dictionary = Reveal.SHEETS.get(name, {})
	if f >= 0 and m.size() and f < m.frames:
		rv_frame(name, int(f), m.src[0] / 2.0, m.src[1] / 2.0, x, y, g)


## Light added on top: a soft round glow.
func rv_light(x: float, y: float, r: float, color: Color) -> void:
	if color.a <= .005:
		return
	pen.shader(add_look.get_rid())
	pen.glow(x, y, r, color)
	pen.shader(RID())


## The light behind a prize: a soft glow in its tier colour that breathes, and for 에픽 and 전설 a few glints drifting
## round it. It replaced the petal rays of fx_shine, which looked cheap behind the heroes.
func soft_shine(x: float, y: float, r: float, tier: int, t: float) -> void:
	var c := Color.html(Capsule.GRADE_INK[tier])
	var k := clampf(t / .3, 0, 1)
	if k <= 0:
		return
	var breathe := .9 + .1 * sin(ui_time * 2.4)
	rv_light(x, y, r * breathe, Color(c, .42 * k))
	rv_light(x, y, r * .5, Color(c.lightened(.55), .3 * k))
	var n: int = [0, 3, 5][clampi(tier, 0, 2)]
	for j in n:
		var a := ui_time * .6 + j * TAU / n
		var d := r * (.6 + .07 * sin(ui_time * 1.7 + j * 2.1))
		var tw := .5 + .5 * sin(ui_time * 3.6 + j * 1.9)
		pen.save()
		pen.alpha = k * (.45 + .55 * tw)
		glint(x + cos(a) * d, y + sin(a) * d * .75, r * (.035 + .025 * tw), c.lightened(.6))
		pen.restore()


## The diamond: a round candy gem, pink and sky blue, wide on top and pointed below, so it never reads as the mint XP crystal.
func dia_icon(x: float, y: float, r: float) -> void:
	if ICON_CELLS.has("diamond"):
		# The modelled candy gem fills about four fifths of its cell.
		pen.save()
		pen.translate(x, y)
		pen.scale(r / 21, r / 21)
		icon("diamond", 0, 0, DIA_INK)
		pen.restore()
		return
	var p := func(u: float, v: float) -> Vector2: return Vector2(x + u * r, y + v * r)
	var outline := PackedVector2Array([p.call(-1, -.2), p.call(-.7, -.68), p.call(-.25, -.74), p.call(0, -.5), p.call(.25, -.74), p.call(.7, -.68), p.call(1, -.2), p.call(.12, .9), p.call(-.12, .9)])
	pen.stroke(outline, "#5b3566", maxf(1.5, r * .2), true)
	pen.shape(outline, "#ff8cc0")
	pen.convex(PackedVector2Array([p.call(0, -.5), p.call(.25, -.74), p.call(.7, -.68), p.call(1, -.2), p.call(.12, .9), p.call(0, .2)]), "#8fd0ff")
	pen.convex(PackedVector2Array([p.call(-1, -.2), p.call(-.7, -.68), p.call(-.25, -.74), p.call(0, -.5), p.call(0, .2)]), "#ffb3d6")
	pen.convex(PackedVector2Array([p.call(0, -.5), p.call(.25, -.74), p.call(.7, -.68), p.call(1, -.2), p.call(0, .2)]), "#bfe6ff")
	pen.oval(x - r * .48, y - r * .42, r * .2, r * .12, "#ffffff")


## Diamonds and their count.
func dia_text(x: float, y: float, n := 20.0) -> void:
	dia_icon(x + 11, y, n * .55)
	pen.text(str(dia), x + 26, y + 1, n, DIA_INK, "left")


## The capsule on the home screen. Its rim lights up once a draw is affordable.
func _capsule_switch() -> void:
	var ready := dia >= Capsule.COST_ONE
	home_tab(2, "뽑기", open_capsule, func() -> void: capsule_art(0, sin(ui_time * 3) * 2, 15, 2, sin(ui_time * 2.4) * .12), GOLD if ready else null)


func _draw_pill(x: float, y: float, w: float, h: float, title: String, cost: int, n: int) -> void:
	var can := dia >= cost
	var held := down(x, y, w, h)
	pen.box(x, y, w, h, 12, ("#edac54" if held else "#ffcb70") if can else "#41675b" if held else "#294940")
	pen.text(title, x + w / 2, y + h * .35, 21, "#26221c" if can else WHITE)
	var t := str(cost)
	var tw := pen.measure(t, 18) + 24
	dia_icon(x + w / 2 - tw / 2 + 9, y + h * .71, 9)
	pen.text(t, x + w / 2 - tw / 2 + 24, y + h * .72, 18, "#26221c" if can else DIA_INK, "left")
	pen.restore()
	button(x, y, w, h, draw_capsules.bind(n), "buy")


func capsule_ui() -> void:
	room_back("capsule")
	# The shop's awning is bright: a dark band keeps the title and the coins readable.
	pen.fade_rect(0, 0, W, 150, "#0b2420e6", "#0b242000")
	# The machine stands where the reveal art has it, so the text sits above it and the lineup below.
	pen.text("캡슐 뽑기", 26, 100, 28, WHITE, "left")
	coin_text(74, 39)
	if cap_show.size():
		_cap_show()
		return
	back_button(close_capsule)
	icon_button(276, 15, "odds", _capsule_panel.bind("odds"), "확률 정보", 130)
	machine_sprite(0)
	# Only the machine and the buttons: every chance and the pity count are behind 확률 정보.
	_draw_pill(24, 650, 180, 64, "1번 뽑기", Capsule.COST_ONE, 1)
	_draw_pill(216, 650, 180, 64, "10번 뽑기", Capsule.COST_TEN, 10)
	if toast:
		pen.text(toast, 210, 726, 14, GOLD)
	icon_button(24, 744, "diamond", _capsule_panel.bind("store"), "다이아 충전", 372)
	not_stored(806)
	if capsule_panel == "odds":
		_odds_panel()
	elif capsule_panel == "store":
		_store_panel()


## Every item and its chance, the pity rule and what a repeat turns into. Shown before any draw is paid.
func _odds_panel() -> void:
	buttons = []
	pen.rect(0, 0, W, H, "#0a1415e6")
	pop_in("odds", 210, 420)
	pen.box(20, 60, 380, 720, 18, "#1d3d35")
	cap_icon("odds", 132, 100, 30)
	pen.text("확률 정보", 222, 100, 28, WHITE)
	pen.text("한 번 뽑을 때마다 같은 확률이에요", 210, 134, 14, CREAM)
	pen.text("영웅", 50, 160, 13, "#b9cfc6", "left")
	pen.text("등급", 218, 160, 13, "#b9cfc6")
	pen.text("조각", 290, 160, 13, "#b9cfc6")
	pen.text("확률", 372, 160, 13, "#b9cfc6", "right")
	for i in Capsule.POOL.size():
		var o: Array = Capsule.POOL[i]
		var y := 184.0 + i * 24
		capsule_art(56, y - 2, 8, o[3])
		pen.text(CAST[o[1]][0] if o[0] == "hero" else "%d 코인" % o[1], 74, y, 15, WHITE, "left")
		pen.text(Capsule.GRADES[o[3]], 218, y, 14, Capsule.GRADE_INK[o[3]])
		if o[0] == "hero":
			cap_icon("shard_%d" % (o[3] + 1), 276, y - 1, 16)
			pen.text(str(Capsule.SHARDS[o[3]]), 288, y, 14, WHITE, "left")
		pen.text("%s%%" % num(Capsule.percent(i)), 372, y, 15, GOLD, "right")
	var sums := []
	for g in Capsule.GRADES.size():
		sums.append("%s %s%%" % [Capsule.GRADES[g], num(Capsule.grade_percent(g))])
	fit("   ".join(sums), 210, 550, 15, 340, CREAM, "center")
	# On a pity draw every hero of a grade still has the same chance as the others of it.
	var epic := Capsule.POOL.find(Capsule.POOL.filter(func(o: Array) -> bool: return o[3] == 1)[0])
	var legend := Capsule.POOL.find(Capsule.POOL.filter(func(o: Array) -> bool: return o[3] == 2)[0])
	fit("%d번 안에 에픽 이상이 없으면 %d번째는 에픽 이상 확정" % [Capsule.PITY - 1, Capsule.PITY], 210, 576, 14, 350, GOLD, "center")
	fit("그때 에픽 영웅 각 %s%%, 전설 영웅 각 %s%%" % [num(Capsule.percent(epic, true)), num(Capsule.percent(legend, true))], 210, 598, 14, 350, WHITE, "center")
	fit("%d번 안에 전설이 없으면 %d번째는 전설 확정" % [Capsule.PITY_LEGEND - 1, Capsule.PITY_LEGEND], 210, 622, 14, 350, GOLD, "center")
	fit("그때 전설 영웅 각 %s%%" % num(Capsule.percent(legend, false, true)), 210, 644, 14, 350, WHITE, "center")
	pen.text("처음 나온 영웅은 바로 함께해요. 다시 나오면 조각", 210, 668, 14, CREAM)
	pen.text("Lv %d 영웅은 조각 1개당 %d 코인" % [LEVEL_MAX, SHARD_COIN], 210, 690, 14, GOLD)
	# This player's own pity count.
	var t1 := "에픽 확정까지 %d번" % (Capsule.PITY - pity)
	var t2 := "전설 확정까지 %d번" % (Capsule.PITY_LEGEND - legend_pity)
	var pw := 26 + pen.measure(t1, 14) + 24 + pen.measure(t2, 14)
	var px := 210 - pw / 2
	cap_icon("pity", px + 10, 711, 20)
	cap_vfx("pity_tick", -1, px + 10, 711, ui_time - pity_tick_at, 1.0)
	pen.text(t1, px + 26, 712, 14, CREAM, "left")
	pen.text(t2, px + 50 + pen.measure(t1, 14), 712, 14, GOLD, "left")
	pill(110, 724, 200, 52, "닫기", _capsule_panel.bind(""), false)
	pen.restore()


## The picture for each pack in the diamond store.
const STORE_ICON := {"dia_s": "dia_pack_s", "dia_m": "dia_pack_m", "dia_l": "dia_pack_l", "dia_xl": "dia_pack_l",
	"starter": "gift", "pass30": "calendar", "noads": "ticket"}


## Diamond packs. In the Android app a price opens Play's payment sheet; elsewhere the packs are only shown.
func _store_panel() -> void:
	buttons = []
	pen.rect(0, 0, W, H, "#0a1415e6")
	pop_in("store", 210, 425)
	pen.box(20, 64, 380, 722, 18, "#1d3d35")
	pen.text("다이아 충전", 210, 104, 28, WHITE)
	var have_w := pen.measure(str(dia), 20) + 26
	dia_text(210 - have_w / 2, 140)
	var sell := store.can_buy()
	for i in store.PRODUCTS.size():
		var p: Array = store.PRODUCTS[i]
		var y := 160.0 + i * 64
		var id: String = p[0]
		var have: bool = p[3] == "once" and store.owned(id)
		panel_box(36, y, 348, 56, 14, "#2b5a4b" if id == "starter" and not have else "#163029", "#ffffff22")
		cap_icon(STORE_ICON[id], 70, y + 28, 42)
		var title := "다이아 %d" % p[1]
		var line := ""
		if id == "starter":
			title = "첫 구매 꾸러미"
			line = "다이아 %d  코인 %d  한 번만" % [p[1], p[2]]
		elif id == "noads":
			title = "광고 없이 보상"
			line = "부활, 코인 2배, 다이아를 바로 받아요"
		elif id == "pass30":
			title = "30일 패스"
			var left := pass_left()
			line = "%d일 남음  매일 다이아 %d" % [left, PASS_DAILY] if left else "바로 %d  매일 %d씩 %d일" % [p[1], PASS_DAILY, PASS_DAYS]
		elif p[4]:
			line = "%d%% 더 많이" % p[4]
		fit(title, 100, y + (19 if line else 28), 19, 152, WHITE, "left")
		if line:
			fit(line, 100, y + 39, 13, 152, GOLD if p[4] else CREAM, "left")
		if have:
			pen.text("보유", 322, y + 28, 18, ICE)
		elif store.busy == id:
			pen.text("결제 중", 322, y + 28, 16, CREAM)
		else:
			pill(260, y + 8, 116, 40, store.price(id), store.buy.bind(id) if sell else _store_off, sell)
	var tip := ""
	if store.note and ui_time - store.note_at < 3:
		tip = store.note
	elif not sell and not OS.has_feature("android"):
		tip = "결제는 Android 앱에서 할 수 있어요"
	elif not sell:
		tip = "Play 스토어에 연결하고 있어요"
	pen.text(tip, 210, 626, 16, GOLD)
	pen.text("결제 후 7일 안에 쓰지 않은 상품은 환불할 수 있어요", 210, 654, 13, "#b9cfc6")
	pen.text("미성년자는 보호자 동의를 받고 구매해 주세요", 210, 676, 13, "#b9cfc6")
	pill(110, 712, 200, 52, "닫기", _capsule_panel.bind(""), false)
	pen.restore()


## A price tapped where nothing can be bought.
func _store_off() -> void:
	store.note = "결제는 Android 앱에서 할 수 있어요" if not OS.has_feature("android") else "Play 스토어에 연결하고 있어요"
	store.note_at = ui_time


func _cap_show() -> void:
	var show := cap_show
	var t: float = ui_time - show.t0
	var cues := _cap_cues(show)
	while show.cue < cues.size() and t >= cues[show.cue][0]:
		_cap_sound(cues[show.cue][1], _cap_lead(show))
		show.cue += 1
	if show.ten:
		_cap_ten(show, t)
	else:
		_cap_one(show, t)
	if t < _cap_reveal(show):
		pen.text("화면을 누르면 넘어가요", 210, 798, 14, "#b9cfc6")
		button(0, 0, W, H, cap_skip)


## The art's blurred, darkened background without a per-frame blur: four faint copies of the machine around it, then the dark.
func _cap_veil(k: float, f: int, ten: bool) -> void:
	if k <= 0:
		return
	for o: Vector2 in [Vector2(-5, 0), Vector2(5, 0), Vector2(0, -5), Vector2(0, 5)]:
		pen.save()
		pen.translate(o.x * k, o.y * k)
		machine_sprite(f, ten, Color(1, 1, 1, .3 * k))
		pen.restore()
	pen.rect(0, 0, W, H, Color(Color.html(VEIL), .74 * k))


## The light of one capsule at its frame c: a halo while it glows, a flash as it opens, and its tier's light in the bowl after.
## size is 1 for the single capsule.
func _cap_light(grade: int, c: float, x: float, y: float, size: float) -> void:
	var ink := Color.html(Capsule.GRADE_INK[grade])
	if c >= Capsule.GLOW and c < Capsule.OPEN + 2:
		var u := clampf((c - Capsule.GLOW) / (Capsule.OPEN - Capsule.GLOW), 0, 1)
		rv_light(x, y, (140 + 40 * u) * size, Color(ink, (.25 + .45 * u) * (.85 + .15 * sin(c * .9))))
	var flash := 1 - absf(c - Capsule.OPEN - 1) / 5
	if flash > 0:
		rv_light(x, y, 230 * size, Color(1, 1, .95, .85 * flash))
	if c >= Capsule.OPEN + 1:
		rv_light(x, y + BOWL_DY * size, 150 * size, Color(ink, .3 * clampf((c - Capsule.OPEN - 1) / 4, 0, 1)))


## The tier's light filling the open bowl, drawn over the bowl and under the hero. It stays on the result.
func _bowl_light(grade: int, c: float, x: float, y: float, size: float) -> void:
	if c < Capsule.OPEN + 1:
		return
	var ink := Color.html(Capsule.GRADE_INK[grade])
	var k := clampf((c - Capsule.OPEN - 1) / 4, 0, 1)
	var by := y + BOWL_DY * size
	# Painted, not added: added light on the white bowl would only stay white.
	pen.oval(x, by, 90 * size, 19 * size, Color(ink, .8 * k))
	pen.oval(x, by + 1 * size, 64 * size, 12 * size, Color(ink.lightened(.4), .85 * k))
	pen.oval(x, by + 2 * size, 34 * size, 6 * size, Color(ink.lightened(.75), .8 * k))
	rv_light(x, by - 8 * size, 90 * size, Color(ink, .3 * k))


## One draw, as in the art: the handle turns and a capsule drops, flies up to the front as the room goes dark,
## glows and shakes in its tier's colour, opens in a burst, and the hero plays its own move in the bowl's light.
func _cap_one(show: Dictionary, t: float) -> void:
	var lead := _cap_lead(show)
	var g: int = lead.grade
	var f := t * Capsule.FPS
	var c := f - Capsule.ONE_LEAD
	var mf := mini(int(f), Capsule.MACHINE_FRAMES - 1)
	machine_sprite(mf)
	_cap_veil(smooth(clampf(c / 12, 0, 1)), mf, false)
	if c < -5:
		return
	var x := CAP_REST.x
	var y := CAP_REST.y
	var gk := CAP_G
	if c < 0:
		# Out of the hole and down to the front of the machine.
		var u := (c + 5) / 5
		y = lerpf(HOLE.y, CAP_DROP_Y, u * u)
		gk = CAP_G * lerpf(.25, 1, u * u)
	else:
		y = lerpf(CAP_DROP_Y, CAP_REST.y, smooth(clampf(c / 11, 0, 1)))
	_cap_light(g, c, x, y, 1)
	if c >= Capsule.HERO_IN:
		# The tier's rays turn slowly behind the hero.
		pen.alpha = .8 * clampf((c - Capsule.HERO_IN) / 8, 0, 1)
		cap_vfx("cap_shine", g, x, y - 96, (c - Capsule.HERO_IN) / Capsule.FPS, 1.15)
		pen.alpha = 1
	# A 에픽 or 전설 comes out blue and turns its own colour as the stars rise.
	var shown := 0 if g > 0 and c < RISE_AT + 8.5 else g
	rv_capsule(shown, maxf(1, c), x, y, gk, false)
	_bowl_light(g, c, x, y, 1)
	if g > 0:
		cap_vfx("cap_rise", -1, x, y - 100, (c - RISE_AT) / Capsule.FPS, 1.2)
	cap_vfx("cap_floor", -1, x, CAP_DROP_Y + 40, c / Capsule.FPS, .8)
	if c >= Capsule.HERO_IN:
		var p := clampf((c - Capsule.HERO_IN) / 6, 0, 1)
		var q := p - 1
		var grow := maxf(.1, 1 + 2.7 * q * q * q + 1.7 * q * q)
		if lead.hero >= 0:
			rv_hero(lead.hero, c, x, y + 28 * CAP_G, CAP_G * grow, false)
		else:
			cap_icon("coin", x, y - 40 - 50 * p, 110 * grow)
	rv_pop(g, c - Capsule.OPEN, x, y, CAP_G)
	if c < Capsule.NAME_AT:
		return
	var ink: String = Capsule.GRADE_INK[g]
	var k2 := clampf((c - Capsule.NAME_AT) / 6, 0, 1)
	pen.alpha = k2
	if lead.hero >= 0:
		pen.text(CAST[lead.hero][0], 210, 612, 34, WHITE)
		var tag := "%s 영웅" % Capsule.GRADES[g]
		cap_icon("rank_%d" % (g + 1), 210 - pen.measure(tag, 17) / 2 - 18, 650, 22)
		pen.text(tag, 210, 650, 17, ink)
		if lead.new or lead.coins:
			pen.text("새 친구!" if lead.new else "최고 Lv이라 코인으로  +%d 코인" % lead.coins, 210, 680, 16, ICE if lead.new else GOLD)
		else:
			shard_gain(lead.hero, g, lead.shards, 210, 682, 20)
			shard_meter(lead.hero, 110, 712, 200)
		pen.alpha = 1
		if lead.new:
			cap_vfx("cap_new", -1, x, y - 222, (c - Capsule.NAME_AT) / Capsule.FPS, 1.1)
		else:
			cap_vfx("cap_dupe", -1, x, y - 70, (c - Capsule.NAME_AT) / Capsule.FPS, 1.3)
	else:
		pen.text("+%d 코인" % lead.coins, 210, 618, 34, GOLD)
		pen.text(Capsule.GRADES[g], 210, 654, 17, ink)
	pen.alpha = 1
	if k2 >= 1:
		pill(110, 752, 200, 52, "확인", cap_done)


## Ten draws, as in the art: ten cream capsules pour out, gather in front in rows of three, four and three,
## then glow and open one after another, every 전설 last. Each hero plays its move on its own capsule's time.
func _cap_ten(show: Dictionary, t: float) -> void:
	var f := t * Capsule.FPS
	var list: Array = show.list
	if f < Capsule.TEN_POUR:
		machine_sprite(int(f), true)
		return
	# After the pour the machine stands empty behind the dark.
	var mf := Capsule.MACHINE_FRAMES - 1
	machine_sprite(mf)
	_cap_veil(smooth(clampf((f - Capsule.TEN_POUR) / 12, 0, 1)), mf, false)
	var u := smooth(clampf((f - Capsule.TEN_POUR) / Capsule.TEN_GATHER, 0, 1))
	var fresh := 0
	var coins := 0
	var bits_shards := 0
	var all_named := true
	for k in list.size():
		var r: Dictionary = list[k]
		var from: Array = TEN_FLOOR[k]
		var to: Array = TEN_GRID[k]
		var x := lerpf(from[0], to[0], u)
		var y := lerpf(from[1], to[1], u) - sin(u * PI) * 24
		var gk := lerpf(CAP_POUR_G, CAP_TEN_G, u)
		var c: float = Capsule.ten_frame(f, show.starts[k], r.grade >= 2)
		var size := gk / CAP_G
		_cap_light(r.grade, c, x, y, size)
		if r.grade > 0 and c >= Capsule.HERO_IN:
			pen.alpha = .65 * clampf((c - Capsule.HERO_IN) / 8, 0, 1)
			cap_vfx("cap_shine", r.grade, x, y - 36, (c - Capsule.HERO_IN) / Capsule.FPS, .45)
			pen.alpha = 1
		cap_vfx("cap_floor", -1, x, y + 22, (f - Capsule.TEN_POUR - Capsule.TEN_GATHER + 3) / Capsule.FPS, .3)
		rv_capsule(r.grade, c, x, y, gk, true)
		_bowl_light(r.grade, c, x, y, size)
		fresh += 1 if r.new else 0
		coins += r.coins
		bits_shards += r.shards
		if c >= Capsule.HERO_IN:
			var p := clampf((c - Capsule.HERO_IN) / 6, 0, 1)
			var q := p - 1
			var grow := maxf(.1, 1 + 2.7 * q * q * q + 1.7 * q * q)
			if r.hero >= 0:
				rv_hero(r.hero, c, x, y + 28 * gk, gk * grow, true)
			else:
				cap_icon("coin", x, y - 16 - 18 * p, 44 * grow)
		rv_pop(r.grade, c - Capsule.OPEN, x, y, gk)
		if c < Capsule.NAME_AT - 6:
			all_named = false
			continue
		pen.alpha = clampf((c - Capsule.NAME_AT + 6) / 6, 0, 1)
		if r.hero >= 0 and not r.new:
			cap_vfx("cap_dupe", -1, x, y - 26, (c - Capsule.NAME_AT + 6) / Capsule.FPS, .5)
		if r.hero >= 0:
			fit(CAST[r.hero][0], x, y + 62, 13, 80, WHITE, "center")
			if r.new or r.coins:
				pen.text("새로" if r.new else "+%d" % r.coins, x, y + 78, 13, ICE if r.new else GOLD)
			else:
				shard_gain(r.hero, r.grade, r.shards, x, y + 79, 13)
		else:
			pen.text("+%d" % r.coins, x, y + 62, 14, GOLD)
			pen.text(Capsule.GRADES[r.grade], x, y + 78, 12, Capsule.GRADE_INK[r.grade])
		pen.alpha = 1
	if t < _cap_reveal(show) or not all_named:
		return
	var bits := []
	if fresh:
		bits.append("새 친구 %d" % fresh)
	if bits_shards:
		bits.append("조각 +%d" % bits_shards)
	if coins:
		bits.append("코인 +%d" % coins)
	pen.text("     ".join(bits), 210, 742, 17, GOLD)
	pill(110, 760, 200, 46, "확인", cap_done)


# Treasures (보물, src/treasure.gd): kept for good, worn in a few slots, drawn with coins or diamonds, given for stars.
# Their art drops in as one sheet, art/ui/treasure/icons.webp: 8 across, 192 px cells, cell = index in Treasure.LIST
# (release/보물_작업지시서.md). Until it is there each has a stand-in from the toy icon sheet.

## "" the collection, "draw" the draw, "odds" the odds, "gifts" the star gifts.
var tre_panel := ""
var tre_pick := -1
var tre_from := "home"
var tre_note := ""
var tre_bad := false
## The last draw on screen: when it began and what came out.
var tre_show := {}
var tre_at := -9.0
var tre_sheet: Texture2D
var tre_sheet_read := false
## The draw's own random source. The fight's rnd is never used for a draw.
var tre_rng := RandomNumberGenerator.new()
const TRE_GUARD := .35
const TRE_SHEET := "res://art/ui/treasure/icons.webp"


func open_treasure(from := "home") -> void:
	sample("bookFlip1", .15)
	buttons = []
	tre_from = from
	tre_panel = ""
	tre_note = ""
	tre_show = {}
	if tre_pick < 0 and tre_on.size():
		tre_pick = tre_on[0]
	mode = "treasure"


func close_treasure() -> void:
	buttons = []
	tre_panel = ""
	tre_show = {}
	if tre_from == "ready":
		go_ready()
	else:
		go_home()


## Back closes an open panel first.
func treasure_back() -> void:
	if tre_panel:
		_tre_panel("")
	else:
		close_treasure()


func _tre_panel(which: String) -> void:
	buttons = []
	tre_panel = which
	tre_note = ""
	if which != "draw":
		tre_show = {}
	sample("bookFlip1", .12)


## A treasure's picture centred on (x, y), size across: its cell of the treasure sheet when it is there,
## else a toy icon or prop.
func tre_icon(i: int, x: float, y: float, size: float) -> void:
	if not tre_sheet_read:
		tre_sheet_read = true
		tre_sheet = load(TRE_SHEET) if ResourceLoader.exists(TRE_SHEET) else null
	if tre_sheet:
		var cell := tre_sheet.get_width() / 8.0
		@warning_ignore("integer_division")
		pen.part(tre_sheet, Rect2(i % 8 * cell, i / 8 * cell, cell, cell), x - size / 2, y - size / 2, size, size)
		return
	var cell: Variant = Treasure.LIST[i][6]
	if cell is String:
		prop(cell, int(ui_time * 8) % 8, x, y + size * .42, size / 40)
		return
	if icon_sheet == null:
		icon_sheet = load("res://art/ui/icons.webp")
	var edge := icon_sheet.get_width() / 8.0
	toon("ui/icons")
	@warning_ignore("integer_division")
	pen.part(icon_sheet, Rect2(int(cell) % 8 * edge, int(cell) / 8 * edge, edge, edge), x - size / 2, y - size / 2, size, size)
	pen.shader(RID())


func tre_level(i: int) -> int:
	return Treasure.level(tre_have[i])


## The first star gift that can be taken now, or -1.
func tre_gift_ready() -> int:
	var got := stars_lit()
	for k in Treasure.GIFTS.size():
		var g: Array = Treasure.GIFTS[k]
		if got >= g[0] and not tre_gifts.has(g[0]):
			return k
	return -1


## One copy of treasure i: a new one, a level up, or past the top, coins. Returns what happened.
func tre_gain(i: int) -> Dictionary:
	var grade: int = Treasure.LIST[i][2]
	var r := {"i": i, "grade": grade, "new": tre_have[i] == 0, "from": tre_level(i), "to": 0, "coins": 0}
	if tre_have[i] >= Treasure.LEVEL_AT[-1]:
		r.coins = Treasure.SPARE_COINS[grade]
		bank += r.coins
	else:
		tre_have[i] += 1
	r.to = tre_level(i)
	# The first treasure ever goes straight into the open slot.
	if r.new and tre_on.size() < tre_slots():
		tre_on.append(i)
	return r


func claim_gift(k: int) -> void:
	var g: Array = Treasure.GIFTS[k]
	if stars_lit() < g[0] or tre_gifts.has(g[0]) or ui_time - tre_at < TRE_GUARD:
		return
	tre_at = ui_time
	tre_gifts.append(g[0])
	var r := tre_gain(g[1])
	save()
	tre_pick = g[1]
	tre_note = "%s  %s" % [Treasure.LIST[g[1]][1], "획득" if r.new else "Lv.%d" % r.to if r.to > r.from else "+%d 코인" % r.coins]
	tre_bad = false
	if not cue("ui_claim"): chime([523, 659, 784, 1046], .061, .034)


## n draws, paid in coins or diamonds. Paid and saved before anything shows, so closing the game loses nothing.
func draw_treasures(n: int, coins: bool) -> Array:
	if ui_time - tre_at < TRE_GUARD:
		return []
	var cost: int = (Treasure.COIN_TEN if n >= 10 else Treasure.COIN_ONE) if coins else (Treasure.DIA_TEN if n >= 10 else Treasure.DIA_ONE)
	var have := bank if coins else dia
	if have < cost:
		tre_note = "코인이 %d 모자라요" % (cost - have) if coins else "다이아가 %d개 모자라요" % (cost - have)
		tre_bad = true
		sample("error_001", .105, 1.08)
		return []
	tre_at = ui_time
	if coins:
		bank -= cost
	else:
		dia -= cost
	var out := []
	for k in n:
		var i := Treasure.roll(tre_rng, tre_pity)
		tre_draws += 1
		tre_pity = 0 if Treasure.LIST[i][2] == 2 else tre_pity + 1
		out.append(tre_gain(i))
	save()
	tre_show = {"t0": ui_time, "list": out}
	tre_note = ""
	tre_bad = false
	tre_pick = out[0].i
	sample("handleCoins", .16)
	chime([523, 659, 784, 1046] if out.any(func(r: Dictionary) -> bool: return r.grade == 2) else [659, 880], .061, .034)
	return out


func equip_treasure(i: int) -> void:
	if ui_time - tre_at < TRE_GUARD:
		return
	tre_at = ui_time
	if tre_on.has(i):
		tre_on.erase(i)
		tre_note = "%s  해제" % Treasure.LIST[i][1]
	elif tre_on.size() >= tre_slots():
		tre_note = "칸이 가득해요. 하나를 빼요"
		tre_bad = true
		sample("error_001", .105, 1.08)
		return
	else:
		tre_on.append(i)
		tre_note = "%s  장착" % Treasure.LIST[i][1]
	tre_bad = false
	save()
	chime([659, 880], .061, .034)


## A worn slot shows its treasure below.
func _tre_slot_tap(s: int) -> void:
	if s < tre_on.size() and s < tre_slots():
		_tre_pick(tre_on[s])


func _tre_pick(i: int) -> void:
	tre_pick = i
	tre_note = ""
	sample("bookFlip1", .1, 1.1)


## The lobby tab. Gold while a coin draw is affordable; a dot while a star gift waits.
func _treasure_switch() -> void:
	home_tab(3, "보물", open_treasure.bind("home"), _tab_icon.bind("chest"), GOLD if bank >= Treasure.COIN_ONE else null, tre_gift_ready() >= 0)


## One wearing slot: the treasure worn there, an open slot, or a lock with the stars it needs.
func _tre_slot(s: int, x: float, y: float, w: float, h: float, go: Callable) -> void:
	var open := s < tre_slots()
	var i: int = tre_on[s] if s < tre_on.size() and open else -1
	var held := down(x, y, w, h)
	var ink: String = Capsule.GRADE_INK[Treasure.LIST[i][2]] if i >= 0 else "#ffffff30"
	panel_box(x, y, w, h, 14, "#ffffff30" if held else "#0d1f23a6", ink, 2.0 if i >= 0 else 1.5)
	var size := minf(h - 14, 44)
	if i >= 0:
		tre_icon(i, x + 10 + size / 2, y + h / 2, size)
		fit(Treasure.LIST[i][1], x + 18 + size, y + h / 2 - 9, 14, w - size - 24, WHITE)
		pen.text("Lv.%d" % tre_level(i), x + 18 + size, y + h / 2 + 11, 13, GOLD, "left")
	elif open:
		pen.text("빈 칸", x + w / 2, y + h / 2, 15, "#b9cfc6")
	else:
		pen.save()
		pen.translate(x + 22, y + h / 2)
		pen.scale(.42, .42)
		icon("lock", 0, 0, CREAM)
		pen.restore()
		pen.save()
		pen.translate(x + 50, y + h / 2)
		star(0, 0, 7, 0, GOLD, "#7a4c14")
		pen.restore()
		pen.text(str(Treasure.SLOT_STARS[s]), x + 61, y + h / 2, 15, CREAM, "left")
	pen.restore()
	button(x, y, w, h, go)


## A treasure in the collection: picture, name and level; dim until it is found (the dimming says it, no label).
func _tre_card(i: int, x: float, y: float, w: float, h: float) -> void:
	var lv := tre_level(i)
	var grade: int = Treasure.LIST[i][2]
	var ink: String = Capsule.GRADE_INK[grade]
	var held := down(x, y, w, h)
	var on := tre_pick == i
	panel_box(x, y, w, h, 14, "#ffffff3d" if held or on else "#0d1f23a6", ink if lv else "#ffffff22", 2.5 if on else 1.5 if lv else 1.0)
	pen.alpha = 1.0 if lv else .35
	tre_icon(i, x + w / 2, y + 36, 50)
	pen.alpha = 1
	fit(Treasure.LIST[i][1], x + w / 2, y + h - 30, 14, w - 10, WHITE if lv else "#b9cfc6", "center")
	if lv:
		for k in Treasure.LEVEL_AT.size():
			pen.disc(x + w / 2 + (k - 2) * 11, y + h - 12, 3.5, GOLD if k < lv else "#35544b")
	if tre_on.has(i):
		pen.box(x + w - 40, y + 6, 34, 18, 9, ICE)
		pen.text("장착", x + w - 23, y + 15, 11, "#12352c")
	pen.restore()
	button(x, y, w, h, _tre_pick.bind(i))


## The chosen treasure: what it does now and at the next level, and the button to wear or take it off.
func _tre_detail(y: float) -> void:
	panel_box(19, y, 382, 90, 16, "#0d1f23cc", "#ffffff22")
	if tre_pick < 0:
		pen.text("보물을 눌러 보세요", 210, y + 45, 16, CREAM)
		return
	var i := tre_pick
	var lv := tre_level(i)
	var grade: int = Treasure.LIST[i][2]
	tre_icon(i, 58, y + 45, 60)
	var name: String = Treasure.LIST[i][1]
	pen.text(name, 98, y + 19, 19, WHITE, "left")
	var tag := "%s  %s" % [Treasure.GRADES[grade], Treasure.LIST[i][3]]
	pen.text(tag, 98 + pen.measure(name, 19) + 10, y + 20, 13, Capsule.GRADE_INK[grade], "left")
	var said := ("Lv.%d  " % lv if lv else "Lv.1  ") + Treasure.line(i, maxi(1, lv))
	# A long line breaks at its double space, so the numbers keep their size.
	var cut := said.find("  ", 6)
	if pen.measure(said, 14) > 200 and cut > 0:
		fit(said.left(cut), 98, y + 42, 14, 200, "#e4efe8")
		fit(said.substr(cut + 2), 98, y + 60, 14, 200, "#e4efe8")
	else:
		fit(said, 98, y + 46, 14, 200, "#e4efe8")
	var next := ""
	if lv >= Treasure.LEVEL_AT.size():
		next = "최고 레벨"
	elif lv:
		next = "다음 Lv.%d  %d개 더" % [lv + 1, Treasure.to_next(tre_have[i])]
	else:
		next = "뽑기나 별 보상에서 나와요"
	fit(next, 98, y + 79, 13, 200, ICE if lv else "#b9cfc6")
	if lv:
		var worn := tre_on.has(i)
		pill(310, y + 21, 80, 48, "해제" if worn else "장착", equip_treasure.bind(i), not worn)


func treasure_ui() -> void:
	menu_back(true)
	back_button(close_treasure)
	coin_text(74, 39)
	pen.text("보물", 210, 96, 36, WHITE)
	for s in Treasure.SLOT_STARS.size():
		var x := 19.0 + s * 129
		_tre_slot(s, x, 150, 124, 64, _tre_slot_tap.bind(s))
	for i in Treasure.count():
		@warning_ignore("integer_division")
		_tre_card(i, 19 + i % 4 * 96.0, 228 + i / 4 * 102.0, 90, 96)
	_tre_detail(642)
	if tre_note:
		fit(tre_note, 210, 744, 15, 380, GEAR_RED if tre_bad else GOLD, "center")
	icon_button(19, 756, "chest", _tre_panel.bind("draw"), "보물 뽑기", 236, true)
	icon_button(265, 758, "gift", _tre_panel.bind("gifts"), "별 보상", 136, false, true, tre_gift_ready() >= 0)
	if tre_gift_ready() >= 0:
		new_dot(394, 764)
	not_stored(812)
	match tre_panel:
		"draw":
			_tre_draw_panel()
		"odds":
			_tre_odds_panel()
		"gifts":
			_tre_gift_panel()


func _tre_buy(x: float, y: float, w: float, title: String, n: int, coins: bool) -> void:
	var cost: int = (Treasure.COIN_TEN if n >= 10 else Treasure.COIN_ONE) if coins else (Treasure.DIA_TEN if n >= 10 else Treasure.DIA_ONE)
	var can := (bank if coins else dia) >= cost
	var h := 60.0
	var held := down(x, y, w, h)
	pen.box(x, y, w, h, 12, ("#edac54" if held else "#ffcb70") if can else "#41675b" if held else "#294940")
	pen.text(title, x + w / 2, y + 20, 18, "#26221c" if can else WHITE)
	var t := str(cost)
	var tw := pen.measure(t, 17) + 24
	if coins:
		pen.save()
		pen.translate(x + w / 2 - tw / 2 + 9, y + 42)
		pen.scale(.36, .36)
		icon("gold", 0, 0, GOLD)
		pen.restore()
	else:
		dia_icon(x + w / 2 - tw / 2 + 9, y + 42, 8)
	pen.text(t, x + w / 2 - tw / 2 + 24, y + 42, 17, "#26221c" if can else (GOLD if coins else DIA_INK), "left")
	pen.restore()
	button(x, y, w, h, draw_treasures.bind(n, coins), "buy")


func _tre_draw_panel() -> void:
	buttons = []
	pen.rect(0, 0, W, H, "#0a1415e6")
	pop_in("tre_draw", 210, 420)
	pen.box(20, 60, 380, 720, 18, "#1d3d35")
	pen.text("보물 뽑기", 210, 100, 28, WHITE)
	coin_text(46, 136)
	pen.text("%s %s%%   %s %s%%   %s %s%%" % [Treasure.GRADES[0], num(Treasure.grade_percent(0)), Treasure.GRADES[1], num(Treasure.grade_percent(1)), Treasure.GRADES[2], num(Treasure.grade_percent(2))], 210, 170, 15, CREAM)
	pen.text("전설 확정까지 %d번" % (Treasure.PITY - tre_pity), 210, 194, 15, GOLD)
	_tre_buy(36, 214, 168, "1번 뽑기", 1, true)
	_tre_buy(216, 214, 168, "10번 뽑기", 10, true)
	_tre_buy(36, 284, 168, "1번 뽑기", 1, false)
	_tre_buy(216, 284, 168, "10번 뽑기", 10, false)
	var list: Array = tre_show.get("list", [])
	if list.is_empty():
		pen.save()
		pen.translate(210, 440 + sin(ui_time * 2.4) * 4)
		pen.scale(2.2, 2.2)
		icon("chest", 0, 0, CREAM)
		pen.restore()
		pen.text("같은 보물이 또 나오면 레벨이 올라요", 210, 540, 15, CREAM)
		pen.text("최고 레벨 뒤에는 코인으로 바뀌어요", 210, 564, 15, CREAM)
	else:
		var t: float = ui_time - tre_show.t0
		var ten := list.size() > 1
		for k in list.size():
			var r: Dictionary = list[k]
			@warning_ignore("integer_division")
			var at := Vector2(210, 450) if not ten else Vector2(68 + k % 5 * 71, 392 + k / 5 * 118)
			var u := clampf((t - k * .07) / .22, 0, 1)
			var size := (110.0 if not ten else 54.0) * (.6 + .4 * (1 - pow(1 - u, 3)))
			pen.alpha = u
			var ink: String = Capsule.GRADE_INK[r.grade]
			pen.disc(at.x, at.y, size * .62, ink + "33")
			pen.ring(at.x, at.y, size * .62, ink, 2)
			tre_icon(r.i, at.x, at.y, size)
			var label := "새 보물" if r.new else "Lv.%d → %d" % [r.from, r.to] if r.to > r.from else "+%d 코인" % r.coins if r.coins else "Lv.%d +1개" % r.to
			if ten:
				fit(Treasure.LIST[r.i][1], at.x, at.y + 44, 13, 68, WHITE, "center")
				fit(label, at.x, at.y + 62, 12, 68, GOLD if r.new else ICE, "center")
			else:
				pen.text(Treasure.LIST[r.i][1], 210, 540, 22, WHITE)
				pen.text(Treasure.GRADES[r.grade], 210, 568, 15, ink)
				pen.text(label, 210, 594, 17, GOLD if r.new else ICE)
			pen.alpha = 1
	if tre_note:
		fit(tre_note, 210, 640, 15, 340, GEAR_RED if tre_bad else GOLD, "center")
	icon_button(36, 660, "odds", _tre_panel.bind("odds"), "확률 보기", 348)
	pill(110, 718, 200, 48, "닫기", _tre_panel.bind(""), false)
	pen.restore()


## Every treasure and its chance, the pity rule and what a copy past the top turns into. One tap before any draw.
func _tre_odds_panel() -> void:
	buttons = []
	pen.rect(0, 0, W, H, "#0a1415e6")
	pop_in("tre_odds", 210, 420)
	pen.box(20, 40, 380, 760, 18, "#1d3d35")
	pen.text("보물 확률", 210, 76, 26, WHITE)
	pen.text("한 번 뽑을 때마다 같은 확률이에요", 210, 106, 14, CREAM)
	for i in Treasure.count():
		var o: Array = Treasure.LIST[i]
		var y := 140.0 + i * 31
		tre_icon(i, 54, y, 26)
		pen.text(o[1], 76, y, 16, WHITE, "left")
		pen.text(Treasure.GRADES[o[2]], 262, y, 14, Capsule.GRADE_INK[o[2]])
		pen.text("%s%%" % num(Treasure.percent(i)), 372, y, 16, GOLD, "right")
	pen.text("%s %s%%   %s %s%%   %s %s%%" % [Treasure.GRADES[0], num(Treasure.grade_percent(0)), Treasure.GRADES[1], num(Treasure.grade_percent(1)), Treasure.GRADES[2], num(Treasure.grade_percent(2))], 210, 584, 15, CREAM)
	pen.text("%d번 안에 전설이 없으면" % Treasure.PITY, 210, 614, 15, GOLD)
	pen.text("%d번째는 전설 확정, 전설 넷 각 %s%%" % [Treasure.PITY, num(Treasure.percent(Treasure.HAMMER, true))], 210, 636, 15, GOLD)
	pen.text("최고 레벨 보물이 또 나오면 코인", 210, 668, 15, CREAM)
	pen.text("%s %d   %s %d   %s %d 코인" % [Treasure.GRADES[0], Treasure.SPARE_COINS[0], Treasure.GRADES[1], Treasure.SPARE_COINS[1], Treasure.GRADES[2], Treasure.SPARE_COINS[2]], 210, 690, 14, GOLD)
	pill(110, 718, 200, 52, "닫기", _tre_panel.bind("draw"), false)
	pen.restore()


## Gifts for chapter stars, and the slots that open with them.
func _tre_gift_panel() -> void:
	buttons = []
	var got := stars_lit()
	pen.rect(0, 0, W, H, "#0a1415e6")
	pop_in("tre_gift", 210, 420)
	pen.box(20, 60, 380, 720, 18, "#1d3d35")
	pen.text("별 보상", 210, 100, 28, WHITE)
	star(170, 136, 9, 0, GOLD, "#7a4c14")
	pen.text("모은 별 %d개" % got, 184, 137, 16, CREAM, "left")
	for k in Treasure.GIFTS.size():
		var g: Array = Treasure.GIFTS[k]
		var y := 160.0 + k * 74
		var taken: bool = tre_gifts.has(g[0])
		var ready: bool = got >= g[0] and not taken
		panel_box(36, y, 348, 64, 14, "#0d1f23a6", GOLD if ready else "#ffffff22", 2.0 if ready else 1.0)
		star(62, y + 32, 10, 0, GOLD if got >= g[0] else "#35544b", "#7a4c14")
		pen.text(str(g[0]), 80, y + 33, 16, WHITE, "left")
		tre_icon(g[1], 132, y + 32, 44)
		fit(Treasure.LIST[g[1]][1], 162, y + 24, 16, 120, WHITE)
		pen.text(Treasure.GRADES[Treasure.LIST[g[1]][2]], 162, y + 44, 12, Capsule.GRADE_INK[Treasure.LIST[g[1]][2]], "left")
		if ready:
			pill(296, y + 10, 78, 44, "받기", claim_gift.bind(k))
		else:
			pen.text("받음" if taken else "별 %d개 더" % (g[0] - got), 335, y + 32, 15, ICE if taken else "#b9cfc6")
	var slots := []
	for s in range(1, Treasure.SLOT_STARS.size()):
		slots.append("별 %d개  %d번째 칸" % [Treasure.SLOT_STARS[s], s + 1])
	fit("   ".join(slots), 210, 620, 15, 340, ICE, "center")
	if tre_note:
		fit(tre_note, 210, 650, 15, 340, GOLD, "center")
	pill(110, 700, 200, 52, "닫기", _tre_panel.bind(""), false)
	pen.restore()


## The ready screen's row: the treasures going on this run. Tapping it opens the treasures.
func _tre_ready_row(y: float) -> void:
	pen.text("보물", 36, y + 26, 17, WHITE, "left")
	for s in Treasure.SLOT_STARS.size():
		_tre_slot(s, 86 + s * 106.0, y, 100, 52, open_treasure.bind("ready"))


## Over the fight: the bubble round the hero while it is up.
func draw_treasure() -> void:
	if not tre_bubble or hp <= 0:
		return
	var wob := sin(ui_time * 4) * 1.5
	pen.disc(p.x, p.y - 26, 44 + wob, "#9fe6ff1f")
	pen.ring(p.x, p.y - 26, 44 + wob, "#cff4ffb0", 2.5)
	pen.disc(p.x - 16, p.y - 46, 6, "#ffffff8c")


# Leaderboard

func open_board() -> void:
	sample("bookFlip1", .15)
	board_day = run_kit.get("daily", {}).get("day", 0) if mode == "lost" else 0
	board_from = mode
	board_note = ""
	buttons = []
	mode = "board"


func close_board() -> void:
	buttons = []
	board_card = {}
	mode = board_from


func edit_name() -> void:
	if name_box:
		return
	name_box = CanvasLayer.new()
	# The same veil and panel as the settings (online.gd open), so the screen behind stays out of the way.
	var shade := ColorRect.new()
	shade.color = Color.html("#040c0ee6")
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	name_box.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Sits in the upper half, clear of the phone's keyboard.
	centre.anchor_bottom = .62
	shade.add_child(centre)
	var card := PanelContainer.new()
	var face := _panel("#163a32", "#ffffff38")
	face.set_corner_radius_all(18)
	face.set_border_width_all(1)
	face.content_margin_left = 22
	face.content_margin_right = 22
	face.content_margin_top = 18
	face.content_margin_bottom = 20
	card.add_theme_stylebox_override("panel", face)
	centre.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	card.add_child(column)
	var tip := Label.new()
	tip.text = "랭킹에 올릴 이름"
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_override("font", pen.font)
	tip.add_theme_font_size_override("font_size", 22)
	tip.add_theme_color_override("font_color", Color.html(CREAM))
	column.add_child(tip)
	var input := LineEdit.new()
	input.text = board_open().name
	input.placeholder_text = "최대 %d글자" % NAME_MAX
	input.max_length = 24
	input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	input.custom_minimum_size = Vector2(260, 60)
	input.add_theme_font_override("font", pen.font)
	input.add_theme_font_size_override("font_size", 24)
	input.add_theme_color_override("font_color", Color.html(WHITE))
	for state in ["normal", "focus"]:
		input.add_theme_stylebox_override(state, _panel("#12312b", ICE))
	column.add_child(input)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var close := func() -> void:
		name_box.queue_free()
		name_box = null
	var done := func(_text := "") -> void:
		if clean_name(input.text).is_empty():
			input.grab_focus()
			return
		# A bad word or an official-looking name (board.gd name_bad): the box stays open and says so.
		if name_bad(clean_name(input.text)):
			tip.text = "쓸 수 없는 이름이에요"
			tip.add_theme_color_override("font_color", Color.html("#ff9a8a"))
			input.grab_focus()
			input.select_all()
			return
		board_rename(input.text)
		close.call()
	for o in [["취소", "#294940", WHITE, close], ["저장", "#ffcb70", "#26221c", done]]:
		var b := Button.new()
		b.text = o[0]
		b.custom_minimum_size = Vector2(125, 54)
		b.add_theme_font_override("font", pen.font)
		b.add_theme_font_size_override("font_size", 20)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(state, Color.html(o[2]))
		for state in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(state, _panel(o[1]))
		b.pressed.connect(o[3])
		online._boing(b)
		row.add_child(b)
	input.text_submitted.connect(done)
	online.fit_taps(name_box)
	add_child(name_box)
	input.grab_focus()
	input.select_all()


static func _panel(fill: String, edge := "") -> StyleBoxFlat:
	var out := StyleBoxFlat.new()
	out.bg_color = Color.html(fill)
	out.set_corner_radius_all(12)
	out.set_content_margin_all(10)
	if edge:
		out.set_border_width_all(2)
		out.border_color = Color.html(edge)
	return out


## One line of the board. Records with a hero level show it under the face, and their treasures after the wave.
## Tapping a line opens its card.
func _board_row(r: Dictionary, place: int, y: float) -> void:
	var me := board_mine(r)
	var held := down(19, y, 382, 49)
	panel_box(19, y, 382, 49, 13, "#ffffff3d" if held else "#a4ebd238" if me else "#0d1f2399", ICE if me else "#ffffff22", 2 if me else 1)
	if place <= 3:
		star(45, y + 25, 16, 0, ["#ffd15c", "#d5e2ea", "#e0a070"][place - 1], "#3a2a1c")
		pen.text(str(place), 45, y + 26, 15, "#3a2a1c")
	else:
		fit(str(place), 45, y + 26, 18, 42, "#b9cfc6", "center")
	# A portrait cut to a rounded window.
	var points := pen.round_shape(68, y + 3, 44, 43, 9)
	var uvs := PackedVector2Array()
	for q in points:
		uvs.append(Vector2((q.x - 66) / 48, (q.y - y) / 48))
	toon("toys/" + toy_art(CAST[r.hero][1]) + "_face")
	pen.textured(points, uvs, toy_face(CAST[r.hero][1]), toy_tint(CAST[r.hero][1]))
	pen.shader(RID())
	if r.get("lv", 0):
		var n := 10.0
		mastery_badge(90 - (pen.measure("Lv %d" % r.lv, n) + n) / 2, y + 40, r.lv, n)
	fit(r.name, 120, y + 17, 18, 128, ICE if me else WHITE)
	var wave := "웨이브 %d" % r.wave
	pen.text(wave, 120, y + 36, 13, "#b9cfc6", "left")
	var x := 120 + pen.measure(wave, 13) + 16
	for t: Array in board_worn(r):
		tre_icon(t[0], x, y + 35, 20)
		x += 23
	fit(commas(r.score), 389, y + 26, 21, 122, GOLD, "right")
	pen.restore()
	button(19, y, 382, 49, _board_open_card.bind(r))


## The record whose card is open, or empty.
var board_card := {}


func _board_open_card(r: Dictionary) -> void:
	board_card = r
	sample("click_001", .1)


func _board_close_card() -> void:
	board_card = {}
	buttons = []


## Back closes an open card first.
func board_back() -> void:
	if board_card.size():
		_board_close_card()
	else:
		close_board()


## A record's card over the board: the hero with its level, the score, and each treasure with its name and level.
## Tapping anywhere closes it.
func _board_card_ui() -> void:
	var r := board_card
	var worn := board_worn(r)
	var old: bool = r.get("lv", 0) == 0
	var h := 214.0 + (0.0 if old else 34.0 + maxf(1, worn.size()) * 58.0)
	var y := roundf(400 - h / 2)
	buttons = []
	pen.box(0, 0, W, H, 0, "#07131acc")
	pop_in("board_card", 210, 400)
	pen.box(40, y, 340, h, 18, "#163a32", "#ffffff38", 2)
	toon("toys/" + CAST[r.hero][1] + "_face")
	pen.picture(toy_face(CAST[r.hero][1]), 210 - 42, y + 18, 84, 84)
	pen.shader(RID())
	fit(r.name, 210, y + 122, 24, 290, WHITE, "center")
	var who: String = CAST[r.hero][0]
	if old:
		pen.text(who, 210, y + 152, 16, ICE)
	else:
		var n := 14.0
		var w := pen.measure(who, 16) + 10 + pen.measure("Lv %d" % r.lv, n) + n
		pen.text(who, 210 - w / 2, y + 152, 16, ICE, "left")
		mastery_badge(210 + w / 2 - pen.measure("Lv %d" % r.lv, n) - n, y + 152, r.lv, n)
	pen.text("%s점  웨이브 %d" % [commas(r.score), r.wave], 210, y + 184, 17, GOLD)
	if not old:
		pen.text("보물", 64, y + 226, 16, "#b9cfc6", "left")
		if worn.is_empty():
			pen.text("착용한 보물 없음", 210, y + 270, 16, "#b9cfc6")
		for k in worn.size():
			var i: int = worn[k][0]
			var at := y + 246 + k * 58.0
			pen.box(58, at, 304, 50, 12, "#0d1f2399")
			tre_icon(i, 86, at + 25, 38)
			pen.text(Treasure.LIST[i][1], 116, at + 16, 17, WHITE, "left")
			fit(Treasure.line(i, worn[k][1]), 116, at + 36, 12, 236, "#b9cfc6")
			pen.text("Lv %d" % worn[k][1], 348, at + 16, 15, GOLD, "right")
	button(0, 0, W, H, _board_close_card)
	pen.restore()


func _board_show(day: int) -> void:
	board_day = day
	sample("click_001", .1)


func _board_list(list: String) -> void:
	board_day = 0
	board_net = list
	online.board_fetch(list)
	sample("click_001", .1)


## Online rows say whether they are this account's; local rows go by the name.
func board_mine(r: Dictionary) -> bool:
	return r.me if r.has("me") else r.name == board_me()


## What the board shows now: "rows", "mine" (this account's row with its "rank" when it is below the rows, or {}),
## and a "note". Daily lists, desktop builds and a list that could not be read show this device's records.
func board_rows() -> Dictionary:
	if board_day or not online.ready:
		return {"rows": board_list(board_day), "mine": {}, "note": ""}
	var b: Dictionary = online.boards.get(board_net, {})
	if b.get("rows", []).is_empty() and b.get("state") == "failed":
		return {"rows": board_list(), "mine": {}, "note": "연결이 안 돼서 이 기기 기록을 보여줘요"}
	if b.get("rows", []).is_empty() and b.get("state", "wait") == "wait":
		return {"rows": [], "mine": {}, "note": "", "wait": true}
	return {"rows": b.rows, "mine": b.mine, "note": "" if online.signed_in else "Google 로그인하면 내 기록도 올라가요"}


func _board_tab(x: float, label: String, on: bool, go: Callable, y := 78.0, w := 130.0, up := 7.0) -> void:
	# Drawn 30 tall, tapped in 44 around it (up above it; more where a row sits close under it).
	var held := down(x, y - up, w, 44)
	panel_box(x, y, w, 30, 10, ICE if on else "#41675b" if held else "#0d1f2399")
	pen.text(label, x + w / 2, y + 15, 15, "#10302a" if on else WHITE)
	pen.restore()
	button(x, y - up, w, 44, go)


func board_ui() -> void:
	room_back("board")
	back_button(close_board)
	pen.text("랭킹", 210, 54, 36, WHITE)
	var today: int = day_now.call()
	if online.ready:
		_board_tab(22, "전체", board_day == 0 and board_net == "all", _board_list.bind("all"), 78, 116)
		_board_tab(152, "이번 주", board_day == 0 and board_net == "week", _board_list.bind("week"), 78, 116)
		_board_tab(282, "오늘의 도전", board_day == today, _board_show.bind(today), 78, 116)
		if not board_day:
			online.board_fetch(board_net)
	else:
		_board_tab(76, "전체 기록", board_day == 0, _board_show.bind(0))
		_board_tab(214, "오늘의 도전", board_day == today, _board_show.bind(today))
	var held := down(19, 116, 382, 50)
	panel_box(19, 116, 382, 50, 14, "#ffffff3d" if held else "#0d1f2399", "#ffffff38", 1.5)
	pen.text("내 이름", 37, 142, 15, "#b9cfc6", "left")
	fit(board_me(), 104, 142, 20, 190, WHITE)
	pen.text("바꾸기", 385, 142, 16, GOLD, "right")
	pen.restore()
	button(19, 116, 382, 50, edit_name)
	var view := board_rows()
	var list: Array = view.rows
	var mine: Dictionary = view.mine
	# The player's own line below the top takes the last line.
	var count := mini(list.size(), BOARD_ROWS - (1 if mine.size() else 0))
	for i in count:
		var at := i
		# Always keep the player's own line in view.
		if i == BOARD_ROWS - 1:
			for j in range(BOARD_ROWS, list.size()):
				if board_mine(list[j]):
					at = j
		_board_row(list[at], at + 1, 178 + i * 54)
	if mine.size():
		_board_row(mine, mine.rank, 178 + count * 54)
	if view.get("wait"):
		pen.text("불러오는 중이에요", 210, 400, 20, CREAM)
	elif list.is_empty() and mine.is_empty():
		unit(CAST[hero][1], 210, 330, 150)
		pen.text("아직 기록이 없어요", 210, 440, 24, WHITE)
	fit(board_note if board_note else view.note, 210, 626, 15, 370, ICE, "center")
	if board_day:
		icon_button(50, 690, "calendar", open_daily, "오늘의 도전", 320, true)
	else:
		icon_button(50, 690, "play", go_ready, "탐험 시작", 320, true)
	if board_card.size():
		_board_card_ui()


# Pause and results stand on the arena of the run. All movement uses menu time.

func _camp() -> void:
	# The result's own room once its picture is in (배경2_작업지시서.md), else the run's arena under a dark fade.
	if has_room("result"):
		room_back("result")
	else:
		draw_map(field)
		# Dark enough behind the title and its line to read on the bright arenas, then open over the hero.
		pen.fade_rect(0, 0, W, 124, "#0b2420f5", "#0b2420d6")
		pen.fade_rect(0, 124, W, 66, "#0b2420d6", "#0b242018")
		pen.fade_rect(0, 190, W, 70, "#0b242018", "#122a26")
		pen.rect(0, 260, W, H - 260, "#122a26")
	footing(210, 221, 34)
	unit(CAST[hero][1], 210, 192, 152)


func _resume() -> void:
	mode = resume_to
	resume_sound()
	# The pause screen read the big menu toy; the fight does not need it.
	drop_menu()


func camp_menu() -> void:
	if mode == "pause":
		# A popup over the stopped fight (main.gd draws the fight first).
		_paused()
		return
	_camp()
	pen.text("탐험 종료", 210, 57, 34, WHITE)
	pen.text("웨이브 %d     %s" % [room, CAST[hero][0]], 210, 99, 16, ICE)
	_result()
	not_stored(760)


## The pause popup over the darkened fight. A title bar with its X, the wave, hearts, relics (a tap names one) and the
## augments held, the coins of this run, then 이어하기, and 설정 and 나가기 side by side. A tap outside also goes on.
func _paused() -> void:
	pen.rect(0, 0, W, H, "#040c0ee6")
	pop_in("pause", 210, 410)
	@warning_ignore("integer_division")
	var body := (32.0 if twist_now() >= 0 else 0.0) + (34.0 * ((relics.size() - 1) / 10 + 1) + 6 if relics.size() else 0.0) + (50.0 * ((perks.size() - 1) / 6 + 1) if perks.size() else 34.0)
	var h := 330 + body
	var top := roundf((H - h) / 2)
	panel_box(24, top, 372, h, 18, "#163a32", "#ffffff38", 1)
	pen.box(25, top + 1, 370, 59, 17, "#0f2a24")
	pen.rect(25, top + 40, 370, 20, "#0f2a24")
	pen.text("잠시 멈춤", 44, top + 31, 24, CREAM, "left")
	icon_button(338, top + 6, "close", _resume)
	pen.text("웨이브 %d     %s" % [room, CAST[hero][0]], 210, top + 88, 18, ICE)
	var y := top + 124
	if twist_now() >= 0:
		twist_line(y - 14)
		y += 32
	for i in cap:
		pen.text("♥", 210 + (i - (cap - 1) / 2.0) * 30, y, 24, "#ff8079" if i < hp else "#53655a")
	y += 40
	# Relics in rows of ten under the hearts. A tap on one names it.
	if ui_time - relic_tip_at > RELIC_TIP_TIME or not relics.has(relic_tip):
		relic_tip = -1
	for i in relics.size():
		@warning_ignore("integer_division")
		var row := i / 10
		var in_row := mini(10, relics.size() - row * 10)
		var bx := 210 + (i % 10 - (in_row - 1) / 2.0) * 33
		var by := y + row * 34
		down(bx - 16, by - 17, 33, 34)
		if relics[i] == relic_tip:
			pen.disc(bx, by, 16, "#ffffff38")
		relic_badge(relics[i], bx, by, 13)
		pen.restore()
		button(bx - 16, by - 17, 33, 34, _relic_tip.bind(relics[i]))
	if relics.size():
		@warning_ignore("integer_division")
		y += 34 * ((relics.size() - 1) / 10 + 1) + 6
	# A relic's name line covers the augments while it shows.
	relic_tip_y = y - 12
	# The augments held: the icon with its level under it, six to a row; an evolved one on an orange disc.
	for i in perks.size():
		var k: int = perks[i]
		@warning_ignore("integer_division")
		var row := i / 6
		var in_row := mini(6, perks.size() - row * 6)
		var x := 210 + (i % 6 - (in_row - 1) / 2.0) * 58
		var py := y + row * 50
		if evolved_name(k):
			pen.disc(x, py, 16, "#ffb35c55")
		pen.save()
		pen.translate(x, py)
		pen.scale(.62, .62)
		icon(k, 0, 0, aug_ink(k))
		pen.restore()
		pen.text("Lv.%d" % levels[k], x, py + 27, 16, CREAM)
	if perks.is_empty():
		pen.text("초록 결정을 모으면 돌진이 강해져요", 210, y + 4, 16, GOLD)
	@warning_ignore("integer_division")
	y += 50.0 * ((perks.size() - 1) / 6 + 1) if perks.size() else 34.0
	pen.text("이번 판  +%d 코인" % earned, 210, y + 6, 18, GOLD)
	icon_button(48, y + 30, "play", _resume, "이어하기", 324, true)
	icon_button(48, y + 94, "gear", online.open.bind("settings"), "설정", 158)
	icon_button(214, y + 94, "home", give_up, "나가기", 158)
	if relic_tip >= 0:
		_relic_tip_line(relic_tip)
	# Taps outside the panel go back to the fight; inside it, between the buttons, they do nothing.
	button(0, 0, W, top, _resume)
	button(0, top + h, W, H - top - h, _resume)
	button(0, top, 24, h, _resume)
	button(396, top, 24, h, _resume)
	for b in buttons.slice(-4):
		b.reach = false
	pen.restore()


## The name of the evolution augment k grew into this run, or "".
func evolved_name(k: int) -> String:
	for i in evolved:
		if EVOLVE[i][0] == k:
			return EVOLVE[i][2]
	return ""


## The relic named on the pause screen, and when it was tapped. It goes away by itself.
var relic_tip := -1
var relic_tip_at := -9.0
const RELIC_TIP_TIME := 4.0
## Where the relic's name line sits on the pause popup: over the augments, under the relic row.
var relic_tip_y := 420.0


func _relic_tip(i: int) -> void:
	relic_tip = -1 if relic_tip == i else i
	relic_tip_at = ui_time


## Under the badges, over the hearts: the relic's name and what it gives, and what it costs on a second line.
func _relic_tip_line(i: int) -> void:
	var info: Array = RELIC_INFO[i]
	var cost: String = info[2]
	var h := 52.0 if cost else 36.0
	var u := clampf((ui_time - relic_tip_at) / .12, 0, 1)
	pen.save()
	pen.alpha = clampf(minf(u, (RELIC_TIP_TIME - (ui_time - relic_tip_at)) / .3), 0, 1)
	pen.translate(0, 6 * (1 - u))
	var top := relic_tip_y
	panel_box(30, top, 360, h, 14, "#0a1a15f5", "#ffffff30")
	relic_badge(i, 54, top + h / 2, 12)
	var name_w := pen.measure(info[0], 16)
	pen.text(info[0], 76, top + 18, 16, GOLD, "left")
	fit(info[1], 76 + name_w + 10, top + 18, 16, 300 - name_w, WHITE, "left")
	if cost:
		fit(cost, 76, top + 38, 16, 300, GEAR_RED, "left")
	pen.restore()
	button(30, top, 360, h, _relic_tip.bind(i))


## The finished augment pairs and what they add.
func pair_line() -> String:
	var bits := []
	for pair in PAIRS:
		if levels[pair[0]] > 0 and levels[pair[1]] > 0:
			bits.append("%s+%s" % [AUGMENTS[pair[0]], AUGMENTS[pair[1]]])
	# More than three pairs would shrink past reading, so they are counted instead.
	if bits.size() > 3:
		return "궁합 %d개   점수 +%d%%" % [bits.size(), roundi(PAIR_SCORE * 100 * pairs_done())]
	return "궁합 %s   점수 +%d%%" % ["  ".join(bits), roundi(PAIR_SCORE * 100 * pairs_done())]


## Today's missions in one line, for the pause screen.
func mission_line() -> String:
	var list := missions_today()
	if not mission_paid.has(false):
		return "오늘의 임무 모두 완료"
	var bits := []
	for i in 3:
		var m: Array = MISSIONS[list[i]]
		bits.append("%s 완료" % m[1] if mission_paid[i] else "%s %d/%d" % [m[1], mission_got[i], m[2]])
	return "오늘의 임무  " + "   ".join(bits)


## This run so far, for the pause screen.
func run_line() -> String:
	var bits := ["처치 %d" % kills, "최고 %d콤보" % record]
	if dodges:
		bits.append("회피 %d" % dodges)
	if clean_waves:
		bits.append("무사 통과 %d" % clean_waves)
	return "    ".join(bits)


## Beat the old best score (not the very first run).
func new_record() -> bool:
	return high_before > 0 and score > high_before and not run_kit.get("daily", {}).size()


## Paper bits drifting down behind a new record.
func _confetti() -> void:
	var cols := [GOLD, "#ff8f87", ICE, "#b8f28a", "#d3b6ff"]
	for i in 34:
		var h := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
		var x := 20 + h * 380 + 14 * sin(ui_time * (1.3 + h) + i)
		var y := fposmod(ui_time * (70 + 60 * h) + i * 97, 760) + 110
		pen.save()
		pen.translate(x, y)
		pen.rotate(ui_time * (2 + 3 * h) + i)
		pen.scale(1, .35 + .65 * absf(sin(ui_time * 4 + i)))
		pen.rect(-4, -6, 8, 12, cols[i % cols.size()])
		pen.restore()


## The run's rarer counts for the detail card. Empty when there are none.
func result_bits() -> Array:
	var bits := []
	if run_elites:
		bits.append("왕관 %d" % run_elites)
	if dodges:
		bits.append("회피 %d" % dodges)
	if clean_waves:
		bits.append("무사 통과 %d" % clean_waves)
	if sum_best:
		bits.append("한 콤보 +%s" % commas(sum_best))
	if run_buys:
		bits.append("상인 %d번" % run_buys)
	if run_dia:
		bits.append("다이아 +%d" % run_dia)
	return bits


func open_result_more() -> void:
	result_more = true
	sample("bookFlip1", .11, 1.3)


## Whether this run's board (all-time, or its day) holds a record under another name.
func board_rivals() -> bool:
	return board_run.size() > 0 and board_list(board_run.daily).any(func(r: Dictionary) -> bool: return r.name != board_run.name)


func close_result_more() -> void:
	result_more = false


## The run's end: the score, its rank, the coins and the shard bar, then the buttons. The counts, the cause, the
## chapter, relics and evolutions are one tap away (기록 보기).
func _result() -> void:
	var today: Dictionary = run_kit.get("daily", {})
	if new_record():
		_confetti()
		pen.box(148, 236, 124, 30, 15, "#ffcb70")
		pen.text("최고 기록!", 210, 251, 16, "#26221c")
		if not cheered:
			cheered = true
			if not cue("ui_record"): chime([523, 659, 784, 1046, 1318], .08, .05)
	pen.text("%d 점" % score, 210, 294, 41, GOLD)
	# A rank only once the board holds someone else's record: alone, "1위" says nothing.
	var at := board_place() if board_rivals() else {}
	var line := "오늘 최고 %s점" % commas(maxi(score, daily_best)) if today.size() else "최고 %d점     최고 웨이브 %d" % [maxi(score, high), best]
	if at.size():
		line = "%d위%s     " % [at.rank, " 신기록" if at.record else ""] + line
	fit(line, 210, 332, 16, 380, CREAM, "center")
	var gain := "+" + commas(earned)
	var gw := pen.measure(gain, 26) + 34
	pen.save()
	pen.translate(210 - gw / 2 + 13, 375)
	pen.scale(.5, .5)
	icon("gold", 0, 0, GOLD)
	pen.restore()
	pen.text(gain, 210 - gw / 2 + 34, 376, 26, GOLD, "left")
	var y := 406.0
	if today.size():
		pen.text("오늘의 도전  %s" % ("성공" if room >= today.goal else "웨이브 %d까지" % today.goal), 210, y + 4, 16, GOLD)
		y += 26
	if run_mastery.size():
		_mastery_result(y)
		y += MASTERY_ROW
	pill(130, y + 10, 160, 44, "기록 보기", open_result_more, false)
	if earned > 0 and not doubled and ads.can_show():
		icon_button(70, 558, "retry", again, "한 번 더", 136, true)
		icon_button(214, 558, "play", ads.show.bind("coins", double_coins), "코인 2배" if ads.no_ads() else "광고 보고 2배", 136)
	else:
		icon_button(70, 558, "retry", again, "한 번 더", 280, true)
	# One row of round buttons, 70 apart; with coins for a workshop talent, 공방 joins them with a dot.
	var shop := talent_ready()
	var x0 := 116.0 if shop else 151.0
	icon_button(x0, 622, "home", go_home)
	icon_button(x0 + 70, 622, "rank", open_board)
	if shop:
		icon_button(x0 + 140, 622, 5, open_workshop, "", 0, false, true, true)
	pen.text(feat_line(), 210, 688, 15, ICE if feats_ready() else CREAM)
	if result_more:
		_result_card()


## The run's details over the result: its counts, the cause, today's missions, the chapter, relics and evolutions,
## the next rank and the purse. A tap anywhere closes it.
func _result_card() -> void:
	var today: Dictionary = run_kit.get("daily", {})
	buttons = []
	button(0, 0, W, H, close_result_more)
	pen.rect(0, 0, W, H, "#0a1415dc")
	pop_in("result_more", 210, 410)
	pen.box(17, 150, 386, 520, 18, "#1d3d35")
	pen.text("이번 판 기록", 210, 186, 24, WHITE)
	var tiles := [["처치", commas(kills)], ["돌진", commas(swipes)], ["최고 콤보", str(record)], ["전투", "%.1f초" % run_time], ["획득 코인", "+" + commas(earned)]]
	panel_box(29, 210, 362, 50, 14, "#0d1f23a6", "#ffffff22", 1)
	for i in tiles.size():
		var tx := 29 + 362 * (i + .5) / tiles.size()
		fit(tiles[i][1], tx, 228, 20, 66, GOLD if i == tiles.size() - 1 else WHITE, "center")
		pen.text(tiles[i][0], tx, 248, 13, "#b9cfc6")
	var y := 288.0
	var bits := result_bits()
	if bits.size():
		fit("     ".join(bits), 210, y, 15, 350, ICE, "center")
		y += 28
	if demise.size():
		pen.text("%s에 쓰러졌어요" % demise.why, 210, y, 16, RED)
		y += 28
	if run_missions:
		pen.text("오늘의 임무 %d개 완료  +%d 코인" % [run_missions, run_missions * MISSION_GOLD], 210, y, 15, GOLD)
		y += 28
	if not today.size():
		_chapter_result(y - 8)
		y += 70
	var seen := run_twists()
	if evolved.size() or relics.size() or seen.size():
		_kept_line(y + 4)
		y += 34
	var at := board_place() if board_rivals() else {}
	if at.size():
		var tip := ""
		if at.next.size():
			tip = "%d위 %s까지 %d점" % [at.rank - 1, at.next.name, at.next.score - score + 1]
		elif board_list(board_run.daily).size() > 1:
			tip = "지금 1위"
		fit(tip, 210, y, 16, 340, ICE, "center")
		y += 28
	pill(110, 600, 200, 52, "닫기", close_result_more, false)
	pen.restore()


## Evolutions, this run's relics and its chapter twists share one line: the evolution names, or else 유물 (or the
## twist names when there is nothing else), then the relic icons, then the twist icons.
func _kept_line(ty: float) -> void:
	var seen := run_twists()
	var label := "진화  " + "   ".join(evolved.map(func(i: int) -> String: return EVOLVE[i][2])) if evolved.size() else "유물" if relics.size() else "  ".join(seen.map(func(i: int) -> String: return TWISTS[i][1]))
	# A long run packs its badges closer and smaller.
	var step := minf(22.0, 300.0 / maxf(1, relics.size() + seen.size()))
	var r := minf(10.0, step / 2 - .5)
	var trove := step * (relics.size() + seen.size()) + (8.0 if relics.size() else 0.0) + (8.0 if seen.size() else 0.0)
	# Names that would shrink past reading are counted instead.
	if evolved.size() and pen.measure(label, 15) * .8 > 350 - trove:
		label = "진화 %d" % evolved.size()
	var tw := minf(pen.measure(label, 15), 350 - trove)
	var x0 := 210 - (tw + trove) / 2
	fit(label, x0 + tw / 2, ty, 15, tw, "#ffb35c" if evolved.size() else TIERS[4] if relics.size() else ICE, "center")
	for i in relics.size():
		relic_badge(relics[i], x0 + tw + 19 + i * step, ty, r)
	var tx := x0 + tw + 19 + relics.size() * step + (8.0 if relics.size() else 0.0)
	for i in seen.size():
		twist_badge(seen[i], tx + i * step, ty, r)


# Drawn over a frozen fight

## Each stat is [label, now, next]. now is empty for a new augment.
func _aug_stats(k: int) -> Array:
	var l: int = levels[k]
	var pct := func(v: float) -> String: return "%d%%" % roundi(v * 100)
	match k:
		0: return [["범위", "%d" % WALL_R[l] if l else "", "%d" % WALL_R[l + 1]], ["피해", str((l + 1) / 2) if l else "", str((l + 2) / 2)]]
		1: return [["범위", str(62 + 18 * l) if l else "", str(80 + 18 * l)], ["피해", str((l + 1) / 2) if l else "", str((l + 2) / 2)]]
		2: return [["공격 폭", str(26 + 8 * l), str(34 + 8 * l)]]
		3: return [["유도탄", "%d발" % l if l else "", "%d발" % (l + 1)], ["돌진당 최대", "%d발" % (2 * l) if l else "", "%d발" % (2 * l + 2)]]
		5: return [["범위", "%d" % HAMMER_R[l] if l else "", "%d" % HAMMER_R[l + 1]], ["피해", str(l) if l else "", str(l + 1)]]
		7: return [["범위", "%d" % GUST_R[l] if l else "", "%d" % GUST_R[l + 1]], ["피해", ("2" if l >= LIMIT[7] else "1") if l else "", "2" if l + 1 >= LIMIT[7] else "1"]]
		8: return [["분신 피해", "", "1"]]
		9: return [["반사탄 피해", str(1 + l) if l else "", str(2 + l)]]
		10: return [["무적", "%.2f초" % (.2 + .15 * l) if l else "", "%.2f초" % (.35 + .15 * l)]]
		11: return [["충돌 피해", "", "1"]]
		12: return [["등 뒤 피해", "", "+1"]]
		13: return [["유도탄", "", "%d발" % PERFECT_STARS], ["피해", "", str(base_damage())]]
		14: return [["불길", "", "%.1f초" % FIRE_LIFE], ["불길 폭", "", "%d" % roundi(FIRE_EDGE * 2)], ["피해", "", "1"]]
		15: return [["번개", "%d번" % l if l else "", "%d번" % (l + 1)], ["거리", "", "%d" % roundi(BOLT_REACH)], ["피해", "", str(base_damage())]]
		16: return [["범위", "%d" % POP_R[l] if l else "", "%d" % POP_R[l + 1]], ["피해", str(l + rank / 12) if l else "", str(l + 1 + rank / 12)]]
		17: return [["조각", "%d개" % (2 * l) if l else "", "%d개" % (2 * l + 2)], ["피해", "", str(mirror_damage())]]
		18: return [["코인", pct.call(1 + GREED_GOLD * l) if l else "", pct.call(1 + GREED_GOLD * (l + 1))], ["점수", pct.call(1 + GREED_SCORE * l) if l else "", pct.call(1 + GREED_SCORE * (l + 1))], ["하트", "", "-1"]]
		19: return [["방패 피해", str(l) if l else "", str(l + 1)]]
		20: return [["유도탄", "%d발" % (l + 1) if l else "", "%d발" % (l + 2)], ["피해", "", str(base_damage())]]
		21: return [["처치 수", "%d명" % REAP_KILLS[l] if l else "", "%d명" % REAP_KILLS[l + 1]], ["회복", "", "♥ 1"]]
	return []


## A rare card's values: two levels on.
func _rare_stats(k: int) -> Array:
	levels[k] += 1
	var two := _aug_stats(k)
	levels[k] -= 1
	var one := _aug_stats(k)
	for i in mini(one.size(), two.size()):
		two[i][1] = one[i][1]
	return two


## Evolution values, from the same numbers the fight uses.
func _evo_stats(i: int) -> Array:
	match i:
		0: return [["범위", "", str(roundi((62 + 18 * levels[1]) * NOVA_AREA))], ["피해", "", str((levels[1] + 1) / 2 + NOVA_DAMAGE)]]
		1: return [["반사", "", "%d발" % (ceili(levels[3] / 2.0) * 2)], ["최대", "", "%d발" % (4 * levels[3])]]
		2: return [["불길", "", "%.1f초" % BLAZE_LIFE], ["불길 폭", "", "%d" % roundi(FIRE_EDGE * 2)], ["피해", "", "2"]]
		3: return [["번개", "", "%d번" % levels[15]], ["거리", "", "%d" % roundi(BOLT_REACH)], ["피해", "", str(base_damage())]]
		4: return [["연쇄", "", "%d번" % POP_CHAIN], ["피해", "", str(pop_damage())]]
		5: return [["콤보", "", "%d마다" % EVO_COMBO_STEP], ["유도탄", "", "%d발" % (levels[20] + 2)]]
	return []


## A tag on a card's top edge: 희귀 or 진화.
func _card_tag(t: String, x: float, y: float, ink: String) -> void:
	var w := pen.measure(t, 14) + 24
	pen.box(x + CARD_W / 2 - w / 2, y - 11, w, 24, 12, ink, "#3a2a1a", 1.5)
	pen.text(t, x + CARD_W / 2, y + 1, 14, "#2a1d10")


## An evolution card: the gold frame, the maxed augment's icon with its partner's small beside it.
func _evo_card(i: int, x: float, y: float, held: bool) -> void:
	var e: Array = EVOLVE[i]
	var ink: String = TIERS[4]
	if held:
		pen.box(x - 3, y - 3, CARD_W + 6, CARD_H + 6, 14, ink + "38", ink + "d0", 2)
	pen.part(card_frames, Rect2(344, 452, 344, 452), x, y, CARD_W, CARD_H)
	var k: int = e[0]
	var m: int = e[1]
	@warning_ignore("integer_division")
	pen.part(card_icons, Rect2(k % 8 * 192, k / 8 * 192, 192, 192), x + 30, y + 20, 96, 96)
	@warning_ignore("integer_division")
	pen.part(card_icons, Rect2(m % 8 * 192, m / 8 * 192, 192, 192), x + 104, y + 62, 48, 48)
	fit(e[2], x + 86, y + 136, 20, 148, WHITE, "center")
	_card_lines(EVO_LINES[i], x, y)
	_card_values(_evo_stats(i), x + 86, y + 201, 120, ink)
	_card_tag("진화", x, y, ink)


## Start boons on the chest panels. The augment boon shows the augment's own icon.
func _boon_ui(t: float) -> void:
	pen.text("출발 전 하나 고르기", 210, 222, 17, GOLD)
	pen.text("이번 판 보너스", 210, 256, 30, WHITE)
	for i in choices.size():
		var k: int = choices[i]
		var y := 294.0 + i * 116
		var u := clampf((t - i * .055) / .24, 0, 1)
		var held := down(34, y, 352, 106)
		var ink: String = "#ff8079" if k == BOON_HEART else GOLD if k == BOON_GOLD else "#c39bff" if k == BOON_RARE else ICE
		pen.save()
		pen.alpha = u
		pen.translate(0, pow(1 - u, 3) * 26)
		panel_box(34, y, 352, 106, 18, "#0d1f2399")
		pen.box(34, y, 352, 106, 18, ink + ("66" if held else "3d"), ink + "b0", 1.5)
		if k == BOON_AUG and boon_aug >= 0:
			if card_icons == null:
				card_icons = load("res://art/ui/cards/icons.webp")
			@warning_ignore("integer_division")
			pen.part(card_icons, Rect2(boon_aug % 8 * 192, boon_aug / 8 * 192, 192, 192), 43, y + 21, 64, 64)
		else:
			pen.save()
			pen.translate(75, y + 54)
			pen.scale(1.25, 1.25)
			icon("heart" if k == BOON_HEART else "gold" if k == BOON_GOLD else "retry" if k == BOON_REROLL else "score" if k == BOON_XP else "chest", 0, 0, ink)
			pen.restore()
		pen.text(boon_title(k), 116, y + 36, 22, ink, "left")
		fit(boon_line(k), 116, y + 70, 16, 252, "#eef5f0")
		pen.restore()
		if u > .7:
			button(34, y, 352, 106, _pick.bind(k, 75.0, y + 50), "card", i)
	if hint_up("boon"):
		hint_box("이번 판에만 힘이 돼요. 하나 골라요", 652)


## A card's colour, for old and new augments alike.
func aug_ink(k: int) -> String:
	return ELEMENT[k] if k < ELEMENT.size() else NEW_INK[k - ELEMENT.size()]


## (x, y) is where the reward flies from: the icon's centre.
func _pick(k: int, x: float, y: float) -> void:
	reward = {"x": x, "y": y, "t": ui_time}
	take(k)
	if mode == "pick":
		reward = {}


## An upgrade card is taken once the cards have left: the picked one glows, the others go back to the middle.
const CARD_OUT := .42
## Where the cards come out of and go back to: the middle of the card area.
const CARD_HOME := Vector2(210, 420)
var card_out: Dictionary = {}


func _pick_card(k: int, i: int, x: float, y: float) -> void:
	if card_out.size():
		return
	card_out = {"k": k, "i": i, "x": x, "y": y, "t": ui_time}
	if not cue("ui_card"): sample("item_gem_01", .09, 1.5, .1, "cardPick")


## Called every frame. Takes the card when its exit is done, or drops it if the pick screen went away.
func step_card_out() -> void:
	if card_out.is_empty():
		return
	if mode != "pick" or not choices.has(card_out.k):
		card_out = {}
	elif ui_time - card_out.t >= CARD_OUT:
		var o := card_out
		card_out = {}
		_pick(o.k, o.x, o.y)


static func _back_out(u: float) -> float:
	var c := 1.9
	return 1 + (c + 1) * pow(u - 1, 3) + c * pow(u - 1, 2)


## Augment cards in the tarot look of 시안/아르카나_카드. art/ui/cards/frames.webp holds the empty frames at 2x,
## three across: green, blue, purple, orange, gold (the TIERS order), then berry for a new augment that pairs
## with one already held. icons.webp holds the icons 8 across at 192, cell = augment number (4 and 6 empty).
const CARD_W := 172.0
const CARD_H := 226.0
const CARD_TEXT := "#eef5f0"
var card_frames: Texture2D
var card_icons: Texture2D


## Card i of n: one on top and two below, or one row when there are fewer.
func card_spot(i: int, n: int) -> Vector2:
	if n >= 3:
		return Vector2(124, 196) if i == 0 else Vector2(30 + (i - 1) * 188, 436)
	if n == 2:
		return Vector2(30 + i * 188, 316)
	return Vector2(124, 316)


## Splits a line at the space that leaves the two halves closest in width.
func _two_lines(t: String, n: float) -> Array:
	# Split the words on screen (src/words.gd). Japanese and Chinese have no spaces: any two letters may part.
	t = Words.say(t)
	var words := t.split(" ") if not Words.unspaced() or " " in t else t.split("")
	var glue := "" if Words.unspaced() and not " " in t else " "
	var best := [t, ""]
	var gap := INF
	for i in range(1, words.size()):
		var a := glue.join(words.slice(0, i))
		var b := glue.join(words.slice(i))
		var d := absf(pen.measure(a, n) - pen.measure(b, n))
		if d < gap:
			gap = d
			best = [a, b]
	return best


## The values a pick reaches, on one line that shrinks to fit: "피해 +2   거리 80%".
## Three values that would shrink too far take two smaller rows in the band under the divider (y 190 to 213 of
## the card), narrow enough to clear the corner stars.
func _card_values(stats: Array, x: float, y: float, room: float, ink: String, size := 13.0) -> void:
	var gap := 10.0
	var total := 0.0
	if stats.size() > 2 and size > 12:
		for s in stats:
			total += pen.measure(s[0] + " " + s[2], size) + gap
		if room / (total - gap) < .85:
			_card_values(stats.slice(0, 2), x, y - 5, room - 8, ink, 10)
			_card_values(stats.slice(2), x, y + 6.5, room - 8, ink, 10)
			return
		total = 0.0
	for i in stats.size():
		total += pen.measure(stats[i][0] + " ", size) + pen.measure(stats[i][2], size) + (gap if i else 0.0)
	var k := minf(1, room / total)
	pen.save()
	pen.translate(x - total * k / 2, y)
	pen.scale(k, k)
	var at := 0.0
	for i in stats.size():
		at += gap if i else 0.0
		pen.text(stats[i][0], at, 0, size, "#cfe0d8", "left")
		at += pen.measure(stats[i][0] + " ", size)
		pen.text(stats[i][2], at, 0, size, ink, "left")
		at += pen.measure(stats[i][2], size)
	pen.restore()


## A card's two lines of what it does, a size smaller than the name and set under it, above the frame's divider.
func _card_lines(text: String, x: float, y: float) -> void:
	var lines := _two_lines(text, 12.5)
	fit(lines[0], x + 86, y + 158, 12.5, 150, CARD_TEXT, "center")
	fit(lines[1], x + 86, y + 174, 12.5, 150, CARD_TEXT, "center")


## One augment card with its top-left at (x, y): frame, icon, name, level, two lines and the values it reaches.
func _aug_card(k: int, x: float, y: float, held: bool) -> void:
	if card_frames == null:
		card_frames = load("res://art/ui/cards/frames.webp")
		card_icons = load("res://art/ui/cards/icons.webp")
	var pair := pair_of(k) if not levels[k] else -1
	var rare := rares.has(k)
	var to: int = levels[k] + (2 if rare else 1)
	var step: int = 4 if levels[k] and to == LIMIT[k] else mini(3, levels[k] + (1 if rare else 0))
	var cell := 5 if pair >= 0 else step
	var ink: String = "#ffa3bd" if pair >= 0 else TIERS[step]
	if held:
		pen.box(x - 3, y - 3, CARD_W + 6, CARD_H + 6, 14, ink + "38", ink + "d0", 2)
	@warning_ignore("integer_division")
	pen.part(card_frames, Rect2(cell % 3 * 344, cell / 3 * 452, 344, 452), x, y, CARD_W, CARD_H)
	@warning_ignore("integer_division")
	pen.part(card_icons, Rect2(k % 8 * 192, k / 8 * 192, 192, 192), x + 38, y + 20, 96, 96)
	var grade: String = AUGMENTS[pair] + " 궁합" if pair >= 0 else "Lv.%d → %d" % [levels[k], to] if levels[k] else "신규 Lv.2" if rare else "신규"
	# The level step sits on a small tag across the foot of the arch, so the name below has the full width.
	var gw := minf(pen.measure(grade, 12), 118) + 18
	pen.box(x + 86 - gw / 2, y + 104, gw, 19, 9.5, "#0d1f23e6", (GOLD if pair >= 0 else ink) + "b0", 1.5)
	fit(grade, x + 86, y + 114, 12, 118, GOLD if pair >= 0 else ink, "center")
	fit(AUGMENTS[k], x + 86, y + 136, 20, 148, WHITE, "center")
	_card_lines(AUG_LINES[k], x, y)
	_card_values(_rare_stats(k) if rare else _aug_stats(k), x + 86, y + 201, 120, ink)
	if rare:
		_card_tag("희귀  +2", x, y, "#c39bff")


## The battlefield stays on screen, frozen and dimmed, under three augment cards.
func pick_ui() -> void:
	var t := ui_time - reveal
	# The shade lifts as picked cards leave, so the field comes back smoothly.
	var lift := 1 - clampf((ui_time - card_out.t) / CARD_OUT, 0, 1) if card_out.size() else 1.0
	pen.rect(0, 0, W, H, Color(6 / 255.0, 17 / 255.0, 20 / 255.0, .72 * clampf(t / .16, 0, 1) * lift))
	if choices.size() and BOONS.has(choices[0]):
		_boon_ui(t)
		return
	if choices.size() and choices[0] < 0:
		_chest_ui(t)
		return
	if choices.size() and choices[0] >= RELIC:
		_relic_ui(t)
		return
	# 0 while the cards are in, rising to 1 as they leave.
	var out := clampf((ui_time - card_out.t) / CARD_OUT, 0, 1) if card_out.size() else 0.0
	pen.save()
	pen.alpha = 1 - out
	pen.text("레벨 %d" % (rank - stock + 2), 210, 138, 17, GOLD)
	pen.text("강화 선택", 210, 170, 30, WHITE)
	pen.restore()
	# A soft burst in the middle as the cards come out.
	if t < .4:
		pen.save()
		pen.alpha = sin(PI * t / .4) * .8
		pen.glow(CARD_HOME.x, CARD_HOME.y, 70 + 160 * t / .4, "#ffd35b88")
		pen.restore()
	for i in choices.size():
		var k: int = choices[i]
		var at := card_spot(i, choices.size())
		var mid := at + Vector2(CARD_W, CARD_H) / 2
		# Out of the middle one after another, a little past the spot and back.
		var u := clampf((t - .04 - i * .07) / .34, 0, 1)
		if u <= 0:
			continue
		var e := _back_out(u)
		var spin := (1 - e) * (i - (choices.size() - 1) / 2.0) * .45
		var size := lerpf(.25, 1, e)
		var alpha := clampf(u * 4, 0, 1)
		var picked: bool = card_out.size() > 0 and card_out.i == i
		if card_out.size():
			if picked:
				# The picked card swells a little, glows and fades into the hero's upgrade.
				size *= 1 + .07 * sin(PI * minf(1, out * 1.6))
				alpha *= 1 - smoothstep(.65, 1, out)
				pen.save()
				pen.alpha = (1 - out) * .9
				pen.glow(mid.x, mid.y, 150 + 60 * out, "#ffe07acc")
				pen.restore()
			else:
				# The others fold back into the middle.
				var b := out * out
				mid = mid.lerp(CARD_HOME, b)
				size *= lerpf(1, .25, b)
				spin += b * (i - (choices.size() - 1) / 2.0) * .45
				alpha *= 1 - b
		mid = CARD_HOME.lerp(mid, e) if not card_out.size() or picked else mid
		var held := card_out.is_empty() and down(at.x, at.y, CARD_W, CARD_H)
		pen.save()
		pen.alpha = alpha
		pen.translate(mid.x, mid.y)
		pen.rotate(spin)
		pen.scale(size, size)
		pen.translate(-at.x - CARD_W / 2, -at.y - CARD_H / 2)
		if k >= EVO:
			if card_frames == null:
				card_frames = load("res://art/ui/cards/frames.webp")
				card_icons = load("res://art/ui/cards/icons.webp")
			_evo_card(k - EVO, at.x, at.y, held)
		else:
			_aug_card(k, at.x, at.y, held)
		if picked:
			# A light sweep over the face of the card.
			pen.alpha = alpha * .45 * sin(PI * minf(1, out * 1.4))
			pen.box(at.x, at.y, CARD_W, CARD_H, 14, "#fff6d8")
		pen.restore()
		if u > .7 and card_out.is_empty():
			button(at.x, at.y, CARD_W, CARD_H, _pick_card.bind(k, i, at.x + 86, at.y + 68), "card", i)
	if card_out.size():
		return
	if stock > 1:
		pen.text("선택 후 %d번 더 강화해요" % (stock - 1), 210, 688, 15, CREAM)
	if can_reroll() and t > .3:
		icon_button(120, 708, "retry", reroll, "다시 뽑기  %d번" % rerolls, 180)
	if choices.any(func(k: int) -> bool: return k >= EVO) and hint_up("evo"):
		hint_box("최대 강화와 짝이 만나면 진화해요", 772)
	elif rares.size() and hint_up("rare"):
		hint_box("희귀 카드는 한 번에 2단계 올라요", 772)


# Relics

## A relic's toy icon from art/ui/icons.webp, centred on (x, y), size across.
func relic_icon(i: int, x: float, y: float, size: float) -> void:
	if icon_sheet == null:
		icon_sheet = load("res://art/ui/icons.webp")
	var edge := icon_sheet.get_width() / 8.0
	var cell: int = RELIC_INFO[i][3]
	toon("ui/icons")
	@warning_ignore("integer_division")
	pen.part(icon_sheet, Rect2(cell % 8 * edge, cell / 8 * edge, edge, edge), x - size / 2, y - size / 2, size, size)
	pen.shader(RID())


## A held relic, small: its icon on a dark disc with a gold rim.
func relic_badge(i: int, x: float, y: float, r: float) -> void:
	pen.disc(x, y, r, "#0d1f23")
	pen.ring(x, y, r, TIERS[4], 1.5)
	relic_icon(i, x, y, r * 1.55)


## A relic card: the evolution's gold frame, the icon, what it gives, and below the line what it costs.
func _relic_card(i: int, x: float, y: float, held: bool) -> void:
	if card_frames == null:
		card_frames = load("res://art/ui/cards/frames.webp")
		card_icons = load("res://art/ui/cards/icons.webp")
	var info: Array = RELIC_INFO[i]
	var ink: String = TIERS[4]
	if held:
		pen.box(x - 3, y - 3, CARD_W + 6, CARD_H + 6, 14, ink + "38", ink + "d0", 2)
	pen.part(card_frames, Rect2(344, 452, 344, 452), x, y, CARD_W, CARD_H)
	relic_icon(i, x + 86, y + 68, 88)
	fit(info[0], x + 86, y + 131, 20, 140, WHITE, "center")
	var lines := _two_lines(info[1], 14) if pen.measure(info[1], 14) > 140 else [info[1]]
	if lines.size() == 1:
		fit(lines[0], x + 86, y + 163, 14, 148, CARD_TEXT, "center")
	else:
		fit(lines[0], x + 86, y + 154, 14, 148, CARD_TEXT, "center")
		fit(lines[1], x + 86, y + 172, 14, 148, CARD_TEXT, "center")
	if info[2]:
		fit(info[2], x + 86, y + 201, 13, 120, GEAR_RED, "center")
	_card_tag("유물", x, y, ink)


## After a chapter boss: three relic cards over the frozen field.
func _relic_ui(t: float) -> void:
	pen.text("챕터 %d 돌파" % chapter_of(room), 210, 138, 17, GOLD)
	pen.text("유물 하나 고르기", 210, 170, 30, WHITE)
	for i in choices.size():
		var k: int = choices[i]
		var at := card_spot(i, choices.size())
		var u := clampf((t - i * .055) / .24, 0, 1)
		var held := down(at.x, at.y, CARD_W, CARD_H)
		pen.save()
		pen.alpha = u
		pen.translate(0, pow(1 - u, 3) * 26)
		_relic_card(k - RELIC, at.x, at.y, held)
		pen.restore()
		if u > .7:
			button(at.x, at.y, CARD_W, CARD_H, _pick.bind(k, at.x + 86, at.y + 68), "card", i)
	pen.text("이번 판 끝까지 남아요", 210, 688, 15, CREAM)
	if hint_up("treasure"):
		hint_box("빨간 줄은 대가예요. 보고 골라요", 708)


## The same three panels, holding the boss's chests.
func _chest_ui(t: float) -> void:
	var shop := choices.has(MERCH_HEART)
	pen.text("보스 처치  %.1f초" % boss_took if boss_took > 0 else "보스 처치", 210, 222, 17, GOLD)
	pen.text("떠돌이 상인" if shop else "보물 상자 하나 열기", 210, 256, 30, WHITE)
	var rows := [
		["코인 주머니", "+%d 코인을 바로 받아요" % chest_gold(), GOLD],
		["하트 상자", "하트 2칸 회복" if hp < cap else "최대 하트 +1칸, 1칸 회복", "#ff8079"],
		["강화 상자", "강화를 하나 더 골라요" if pool_now().size() else "진화 카드를 골라요" if evolve_ready().size() else "+%d 코인을 바로 받아요" % chest_gold(), ICE]]
	if shop:
		rows[1] = ["큰 하트", "최대 하트 +1칸, 모두 회복", "#ff8079"]
		rows[2] = ["강화 두 번", "강화를 두 번 골라요" if pool_now().size() else "더 배울 강화가 없어요", ICE]
		pen.text("가진 코인 %d" % bank, 210, 656, 16, CREAM)
		pen.box(80, 682, 260, 40, 20, "#0d1f23cc")
		fit("\"%s\"" % merchant_line(), 210, 702, 16, 240, WHITE, "center")
	for i in choices.size():
		var row: Array = rows[i]
		var y := 294.0 + i * 116
		var u := clampf((t - i * .055) / .24, 0, 1)
		var held := down(34, y, 352, 106)
		pen.save()
		pen.alpha = u
		pen.translate(0, pow(1 - u, 3) * 26)
		panel_box(34, y, 352, 106, 18, "#0d1f2399")
		pen.box(34, y, 352, 106, 18, row[2] + ("66" if held else "3d"), row[2] + "b0", 1.5)
		pen.save()
		pen.translate(75, y + 54)
		pen.scale(1.25, 1.25)
		var k: int = choices[i]
		icon("gold" if k == CHEST_GOLD else "heart" if k == CHEST_HEART or k == MERCH_HEART else "chest", 0, 0, row[2])
		pen.restore()
		pen.text(row[0], 116, y + 36, 22, row[2], "left")
		fit(row[1], 116, y + 70, 16, 252, "#eef5f0")
		var cost := price(choices[i])
		if cost:
			pen.text("%d 코인" % cost, 366, y + 36, 18, GOLD if can_buy(choices[i]) else "#8a8a80", "right")
		if not can_buy(choices[i]):
			panel_box(34, y, 352, 106, 18, "#0d1f2399")
		pen.restore()
		if u > .7:
			button(34, y, 352, 106, _pick.bind(choices[i], 75.0, y + 50), "card", i)


## Over the defeat, which already darkens the field.
func revive_ui() -> void:
	if ui_time - revive_seen > .15:
		revive_at = ui_time
	revive_seen = ui_time
	var open := clampf((ui_time - revive_at) / .35, 0, 1)
	pen.rect(0, 0, W, H, fade("#0a1415", .235 * open))
	var ad := ads.can_show()
	pop_in("revive", 210, 238 + (378 if ad else 316) / 2.0)
	pen.save()
	pen.alpha *= open
	pen.box(29, 238, 362, 378 if ad else 316, 18, "#1d3d35")
	pen.text("다시 일어날까요?", 210, 286, 30, WHITE)
	# What knocked the hero down, and the coins to pay with. Wave and score wait for the result.
	fit("%s에 쓰러졌어요" % demise.why, 210, 340, 18, 320, CREAM, "center")
	pen.text("보유 %d 코인" % bank, 210, 412, 20, GOLD)
	var before := buttons.size()
	icon_button(48, 478, "close", give_up, "그만하기", 121)
	icon_button(179, 476, "heart", revive, "부활  %d 코인" % revive_cost(), 194, bank >= revive_cost())
	buttons[-1].kind = "buy"
	if ad:
		icon_button(48, 542, "play", ads.show.bind("revive", revive.bind(true)), "무료로 부활" if ads.no_ads() else "광고 보고 부활", 324)
	if open < 1:
		buttons.resize(before)
	pen.restore()
	pen.restore()


func wave_banner() -> void:
	var wave := room + 1
	var major := boss_wave(wave)
	var danger := major or wave % 5 == 3
	var t := 1 - rest / REST_TIME
	var f := clampf(minf(t * 6, (1 - t) * 6), 0, 1)
	# A chapter's first wave names the twist it is fought under, with its call (on the same frames as before).
	var turn := twist_for(wave) if wave % CHAPTER_WAVES == 1 and not danger else -1
	if turn >= 0 and not drag:
		twist_sound(wave)
	if f <= 0:
		return
	# Text only, near the top of the field: the fight stays in full view and nothing over it is darkened.
	# While the player aims it fades back like the rest of the fight's buttons.
	# Under the notes of the rest (they sit at 109 to 171), above the middle of the field.
	var top := 240.0
	pen.save()
	pen.alpha = f * (.45 if drag else 1.0)
	if danger:
		# The boss call: a red glow comes down from under the top bar and beats, the field itself stays bright.
		var beat := .5 + .5 * sin(ui_time * 9)
		pen.fade_rect(0, 92, W, 200, Color(1, .2, .16, .46 + .2 * beat), Color(1, .2, .16, 0))
	pen.translate(210, top - 14 * (1 - f) ** 2)
	if danger:
		var tag := "보스" if major else "중간 보스"
		var tw := pen.measure(tag, 17) + 30
		var kick := 1 + .12 * maxf(0, 1 - t * 5)
		pen.save()
		pen.scale(kick, kick)
		pen.box(-tw / 2, -66, tw, 28, 14, "#e2483c")
		pen.text(tag, 0, -52, 17, WHITE)
		pen.restore()
	else:
		banner_text(FIELDS[index_for(wave)], 0, -40, 18, "#e4fff4")
	banner_text("웨이브 %d" % wave, 0, 0, 40, WHITE, Color(.32, .04, .06) if danger else Color(.05, .1, .09))
	var y := 40.0
	if danger:
		var who := boss_intro(wave, major)
		banner_text(who[0], 0, 40, 23, GOLD, Color(.32, .04, .06))
		banner_text(who[1], 0, 68, 15, CREAM, Color(.32, .04, .06))
		y = 92.0
	if turn >= 0:
		twist_card(turn, y - 6)
		y += 66
	# The first wave past the old best: the result's gold tag, with a small hop as the banner comes in.
	if record_wave(wave):
		var ty := y + 8 - 6 * absf(sin(minf(t * 6, 1) * PI))
		pen.box(-62, ty - 15, 124, 30, 15, "#ffcb70")
		pen.text("최고 웨이브!", 0, ty, 16, "#26221c")
	pen.restore()


## Text over the bright field without a box: a soft dark rim under it keeps it readable on any arena.
func banner_text(t: String, x: float, y: float, n: float, color: Variant, under := Color(.05, .1, .09)) -> void:
	var rim := Color(under, .62 * pen.alpha)
	var keep := pen.alpha
	pen.alpha = 1.0
	var d := maxf(1.6, n * .065)
	for o: Vector2 in [Vector2(-d, 0), Vector2(d, 0), Vector2(0, -d), Vector2(0, d), Vector2(0, d * 2.2)]:
		pen.text(t, x + o.x, y + o.y, n, rim)
	pen.alpha = keep
	pen.text(t, x, y, n, color)


## The hint under a new boss kind's name on its banner.
const FORM_TIPS := {"top": "벽에 튕겨 달려요. 멈추면 빈틈", "drum": "북소리가 난 자리를 피해요", "music": "곁의 적을 지켜요. 음표가 돌아요",
	"croc": "물웅덩이를 뱉고 두 번 물어요", "crab": "앞은 막혀요. 옆걸음 뒤 등을 노려요", "can": "뚜껑이 갔다가 돌아와요",
	"puffer": "커지면 피해요. 가시가 날아요"}


## The name and one hint for the boss or mini boss that opens this wave.
func boss_intro(wave: int, major := wave % 5 == 0) -> Array:
	var kind := boss_kind(wave) if major else ""
	if FORMS.has(kind):
		return [FORMS[kind][0], "호위와 함께 와요. " + FORM_TIPS[kind].get_slice(".", 0) if wave >= 15 else FORM_TIPS[kind]]
	if kind == "card":
		return [CARD_KING, "호위와 함께 와요. 화나면 병정을 불러요" if wave >= 15 else "카드 부채를 피해요. 화나면 병정을 불러요"]
	if kind == "train":
		return ["큰 " + KINDS[5][0], "호위와 함께 와요. 선로를 깔아요" if wave >= 15 else "줄을 긋고 달려와요. 벽에 박으면 빈틈"]
	if kind == "king":
		return ["태엽 왕", "큰 기차와 함께 와요. 돌진이 땅을 울려요" if wave >= 25 else "호위와 함께 와요. 방패째 돌진해요" if wave >= 15 else "방패 뒤를 노려요. 내려찍은 뒤가 빈틈"]
	if major:
		return ["장난감 상자", "카드 킹과 함께 와요" if wave >= 20 else "폭탄을 던지고 딱딱이를 뱉어요"]
	var with := partner(wave)
	var own := mini_kind(wave)
	var mate := partner_kind(wave)
	if FORMS.has(own) or own == "frog" or FORMS.has(mate):
		var name: String = FORMS[own][0] if FORMS.has(own) else "큰 개구리" if own == "frog" else "큰 " + KINDS[5][0] if own == "train" else CARD_KING
		var tip: String = FORM_TIPS[own] if FORMS.has(own) else KIND_TIPS[7] if own == "frog" else KIND_TIPS[5] if own == "train" else "카드 부채와 카드 줄을 써요"
		if mate:
			tip = (FORMS[mate][0] if FORMS.has(mate) else "큰 개구리" if mate == "frog" else "큰 기차" if mate == "train" else CARD_KING) + "도 와요"
		return [name, tip]
	if own == "train":
		return ["큰 " + KINDS[5][0], KIND_TIPS[5] if wave < 13 else "선로를 깔아요. " + ("카드 킹도 와요" if with == 9 else "큰 개구리도 와요")]
	return [CARD_KING, "카드 부채와 카드 줄을 써요" if wave < 13 else "큰 기차와 함께 와요" if with == 5 else "큰 개구리와 함께 와요"]


func first_guide() -> void:
	var u := fmod(clock, 1.8) / 1.8
	# New players look for a spot to press (the hero, a button): the second line says any spot works.
	# Above the two foes, in the empty field: lower down, the box covered the left foe and the aim.
	if tut_run:
		# The guided first run: one line for its first step (tutor_ui), where the time stop and the any-spot
		# press are one thing.
		pen.box(55, 378, 310, 46, 12, "#10291ee6")
		fit("아무 곳이나 꾹 누르면 시간이 멈춰요", 210, 401.5, 17, 286, WHITE, "center")
	else:
		pen.box(55, 368, 310, 66, 12, "#10291ee6")
		pen.text("아래로 당겼다 놓아 두 적을 맞혀요", 210, 389, 17, WHITE)
		pen.text("화면 어디를 눌러도 돼요", 210, 415, 15, CREAM)
	pen.save()
	pen.alpha = 1 - maxf(0, (u - .78) / .22)
	var y := 571 + 100 * smooth(u * 1.6)
	pen.line(286, 571, 286, y, "#65412b", 5)
	pen.line(286, 571, 286, y, CREAM, 2)
	pen.ring(286, y, 11, "#443026")
	pen.ring(286, y, 8, CREAM)
	pen.poly([277, 677, 286, 683, 295, 677, 286, 690], GOLD)
	pen.restore()


## The tap ripple, and the star that flies from a picked card to the hero.
func touch_art() -> void:
	if reward.size():
		var u: float = (ui_time - reward.t) / .48
		if u < 1:
			var x: float = reward.x + (p.x - reward.x) * u
			var y: float = reward.y + (p.y - reward.y) * u - 72 * sin(PI * u)
			pen.save()
			pen.alpha = 1 - u * u
			pen.glow(x, y, 45, "#ffd35baa")
			star(x, y, 17, u * TAU, GOLD, "#fff7dc")
			pen.restore()
		else:
			reward = {}
	if ripple.size() and ripple.mode != mode:
		ripple = {}
	if ripple.is_empty():
		return
	var u: float = (ui_time - ripple.t) / .32
	if u >= 1:
		ripple = {}
		return
	pen.save()
	pen.alpha = 1 - u
	pen.ring(ripple.x, ripple.y, 7 + 24 * u, CREAM, 2)
	for j in 5:
		glint(ripple.x + cos(j * 1.257) * u * 44, ripple.y + sin(j * 1.257) * u * 44, 5, GOLD)
	pen.restore()


# Chapter stars

## The three stars of chapter c, centred on x. A star lit for the first time in this run twinkles.
func star_row(c: int, x: float, y: float, r: float) -> void:
	var bits := star_bits(c)
	for k in 3:
		var on := bits & 1 << k
		var sx := x + (k - 1) * r * 2.5
		star(sx, y, r, 0, GOLD if on else "#35544b", "#7a4c14" if on else "#1d3530")
		if on and run_stars.any(func(s: Array) -> bool: return s[0] == c and s[1] == k and s[2]):
			glint(sx + r * .8, y - r * .8, r * (.3 + .25 * sin(ui_time * 5 + k)), WHITE)


## The next goal in one short line.
func next_goal_line() -> String:
	var goal := next_goal()
	return "챕터 %d  %s" % [goal[0], goal_line(goal[0], goal[1])] if goal[0] else "모든 별을 모았어요"


## The lobby's chapter row: the chapter of the next goal, its stars and the goal.
func chapter_row(y: float) -> void:
	var goal := next_goal()
	var c: int = goal[0] if goal[0] else CHAPTERS
	panel_box(45, y, 330, 42, 14, "#0d1f23a6", "#ffffff22")
	var label := "챕터 %d" % c
	pen.text(label, 62, y + 21, 17, WHITE, "left")
	# The stars follow the label, so a two-digit chapter still fits.
	var mid := 62 + pen.measure(label, 17) + 38
	star_row(c, mid, y + 20, 8.5)
	fit("다음  " + goal_line(c, goal[1]) if goal[0] else "모든 별을 모았어요", mid + 42, y + 21, 15, 320 - mid, CREAM)


## The result's chapter panel: stars from this run, or else the stars of the next goal's chapter, and the next goal.
func _chapter_result(y: float) -> void:
	panel_box(19, y, 382, 60, 14, "#0d1f23a6", "#ffffff22")
	var fresh := run_new_stars()
	if run_stars.size():
		pen.text("이번 판 별", 36, y + 20, 16, WHITE, "left")
		var n := mini(run_stars.size(), 8)
		for i in n:
			var s: Array = run_stars[i]
			star(132 + i * 23, y + 19, 9, 0, GOLD if s[2] else "#c9b27a", "#7a4c14")
			if s[2]:
				glint(139 + i * 23, y + 12, 9 * (.3 + .25 * sin(ui_time * 5 + i)), WHITE)
		if fresh:
			fit("새 별 +%d 코인" % (fresh * STAR_GOLD), 386, y + 20, 15, 120, GOLD, "right")
	else:
		var goal := next_goal()
		var c: int = goal[0] if goal[0] else CHAPTERS
		var label := "챕터 %d" % c
		pen.text(label, 36, y + 20, 16, WHITE, "left")
		star_row(c, 36 + pen.measure(label, 16) + 40, y + 19, 9)
		fit("이번 판 별 없음", 386, y + 20, 15, 160, CREAM, "right")
	fit("다음 목표: " + next_goal_line(), 210, y + 43, 15, 360, ICE, "center")


## A short note over the fight when a star lights for the first time. Only the picture: time runs on.
func star_toast() -> void:
	_fight_hint()
	while star_notes.size() and ui_time - star_notes[0].at >= STAR_NOTE_TIME:
		star_notes.pop_front()
	if star_notes.is_empty() or drag:
		return
	var o: Dictionary = star_notes[0]
	var u: float = ui_time - o.at
	if u < 0:
		return
	# Below the fence, clear of the fight and of the notes at the top. Over a pick, lower, under the screen's own tip.
	var y := 764.0 if mode == "pick" else 730.0
	pen.save()
	pen.alpha = clampf(minf(u / .18, (STAR_NOTE_TIME - u) / .3), 0, 1)
	pen.translate(0, 10 * (1 - smooth(u / .18)))
	panel_box(60, y, 300, 48, 14, "#11291ef5", "#ffffff22")
	star(88, y + 24, 13 * (1 + .25 * sin(PI * clampf(u / .4, 0, 1))), 0, GOLD, "#7a4c14")
	pen.text("별 획득  챕터 %d" % o.c, 112, y + 15, 13, GOLD, "left")
	fit(goal_line(o.c, o.k), 112, y + 34, 15, 160, WHITE)
	pen.text("+%d" % STAR_GOLD, 344, y + 24, 16, GOLD, "right")
	pen.save()
	pen.translate(331 - pen.measure("+%d" % STAR_GOLD, 16), y + 24)
	pen.scale(.36, .36)
	icon("gold", 0, 0, GOLD)
	pen.restore()
	pen.restore()


## The time star's clock in the fight bar, after the wave pips: a small star and the time left. Red near the end.
func chapter_clock(x: float, y: float) -> void:
	var left := chapter_left()
	if left < 0:
		return
	var s := ceili(left)
	var warn := left <= STAR_WARN
	star(x, y, 6.5, 0, RED if warn else GOLD, "#7a4c14")
	@warning_ignore("integer_division")
	pen.text("%d:%02d" % [s / 60, s % 60], x + 10, y + .5, 14, RED if warn else CREAM, "left")


# Chapter twists

## Twist i's icon from the toy icon sheet, size wide, centred on x, y.
func twist_icon(i: int, x: float, y: float, size: float) -> void:
	if icon_sheet == null:
		icon_sheet = load("res://art/ui/icons.webp")
	var edge := icon_sheet.get_width() / 8.0
	var cell: int = TWISTS[i][3]
	toon("ui/icons")
	@warning_ignore("integer_division")
	pen.part(icon_sheet, Rect2(cell % 8 * edge, cell / 8 * edge, edge, edge), x - size / 2, y - size / 2, size, size)
	pen.shader(RID())


## On the wave banner, under WAVE: the twist's icon, its name and its one line. Drawn around the banner's middle.
func twist_card(i: int, y: float) -> void:
	panel_box(-160, y, 320, 62, 16, "#102620f0")
	twist_icon(i, -126, y + 31, 48)
	pen.text(TWISTS[i][1], -94, y + 19, 19, GOLD, "left")
	fit(TWISTS[i][2], -94, y + 44, 15, 240, CREAM, "left")


## The twist being fought, small, under the top bar on the left: its icon and name.
func twist_tag(y: float) -> void:
	var i := twist_now()
	if i < 0 or first:
		return
	var label: String = TWISTS[i][1]
	panel_box(6, y, pen.measure(label, 13) + 40, 26, 13, "#102620e6")
	twist_icon(i, 21, y + 13, 24)
	pen.text(label, 37, y + 13.5, 13, GOLD, "left")


## On the pause screen, under the wave line: the twist being fought and what it does.
func twist_line(y: float) -> void:
	var i := twist_now()
	if i < 0:
		return
	var label: String = TWISTS[i][1]
	var line: String = TWISTS[i][2]
	var nw := pen.measure(label, 15)
	var lw := minf(pen.measure(line, 14), 316 - nw)
	var w := nw + lw + 64
	var x := 210 - w / 2
	panel_box(x, y, w, 30, 15, "#102620e6")
	twist_icon(i, x + 20, y + 15, 26)
	pen.text(label, x + 38, y + 15.5, 15, GOLD, "left")
	fit(line, x + 48 + nw, y + 15.5, 14, lw, CREAM, "left")


## [chapter, twist] for every twist dealt this run, for the result screen. start() sets twist_ch to 0 before its deal.
var twist_log: Array = []


func deal_twist(n: int) -> void:
	if twist_ch == 0:
		twist_log.clear()
	super(n)
	if twist >= 0 and (twist_log.is_empty() or twist_log[-1][0] != twist_ch):
		twist_log.append([twist_ch, twist])


## The twists of the chapters this run reached, in order.
func run_twists() -> Array:
	var out := []
	for pair: Array in twist_log:
		if pair[0] <= chapter_of(room):
			out.append(pair[1])
	return out


## A twist the run went through, small: its icon on a dark disc with a mint rim, beside the relic badges.
func twist_badge(i: int, x: float, y: float, r: float) -> void:
	pen.disc(x, y, r, "#0d1f23")
	pen.ring(x, y, r, ICE, 1.5)
	twist_icon(i, x, y, r * 1.55)


# First-time hints (HINT_IDS in core.gd, saved as "hints")

## Seconds a hint stays, counted only while it is on screen.
const HINT_TIME := 4.5
## The hint showing now: its id, the seconds it has been drawn, the last time it was, and how long it stays.
var hint_on := {}
## The wave whose twist banner last played its call, and when.
var twist_heard := {"wave": 0, "at": -99.0}


## Whether hint id is drawn now. The first call ever starts it, marks it seen in the save and plays a soft note.
## Its time runs only while it is drawn, so a hint hidden by aiming waits. Drawing only: no rule, clock or rnd.
func hint_up(id: String, hold := HINT_TIME) -> bool:
	# The lobby drawn under a popup starts and counts no hint.
	if mode == "stamps" or mode == "nudge" or mode == "pass":
		return false
	if hint_on.get("id") == id:
		hint_on.shown += minf(maxf(0, ui_time - hint_on.last), .1)
		hint_on.last = ui_time
		return hint_on.shown < hint_on.hold
	if hints_seen.has(id):
		return false
	# One at a time: another hint still on screen goes first.
	if hint_on.size() and hint_on.shown < hint_on.hold and ui_time - hint_on.last < .3:
		return false
	hint_on = {"id": id, "shown": 0.0, "last": ui_time, "hold": hold}
	hints_seen.append(id)
	keep_hints()
	pluck(1319, .16, .02, "sine", .12)
	return true


## A hint in the first-run guide's look: a dark-green box, a gold "!" and one short white line. Centred on cx, or
## with a small arrow on its left pointing at tip.
func hint_box(t: String, y: float, cx := W / 2, tip := Vector2.ZERO) -> void:
	var u: float = hint_on.get("shown", 0.0)
	var hold: float = hint_on.get("hold", HINT_TIME)
	var w := minf(pen.measure(t, 15) + 56, 404)
	var x := tip.x + 9 if tip != Vector2.ZERO else cx - w / 2
	pen.save()
	pen.alpha *= clampf(minf(u / .2, (hold - u) / .4), 0, 1)
	pen.translate(0, 8 * (1 - smooth(clampf(u / .25, 0, 1))))
	if tip != Vector2.ZERO:
		pen.poly([tip.x, tip.y, x + 1, y + 9, x + 1, y + 27], "#10291ee6")
	pen.box(x, y, w, 36, 12, "#10291ee6", "#ffffff2e", 1)
	pen.disc(x + 20, y + 18, 10, GOLD)
	pen.text("!", x + 20, y + 18.5, 15, "#26221c")
	fit(t, x + 36, y + 18.5, 15, w - 48, WHITE, "left")
	pen.restore()


## Hints over the fight, under the fence: the chapter twist as its banner first comes up, and the first star.
func _fight_hint() -> void:
	# Not in a fever: its banner and bar own the screen, and a hint waits for its end.
	if first or drag or mode == "pick" or fever > 0:
		return
	# In the rest, only once the banner is up: the arena may still be moving to the next field before it.
	var turn := twist_now() >= 0 or mode == "rest" and rest > 0 and rest <= REST_TIME and (room + 1) % CHAPTER_WAVES == 1 and twist_for(room + 1) >= 0
	var lit: bool = star_notes.size() and ui_time >= float(star_notes[0].at) or hint_on.get("id") == "star"
	if turn and hint_up("twist", 5.0):
		hint_box("챕터마다 바뀌어요. 멈춤 화면에 다시 보여요", 692)
	elif lit and hint_up("star"):
		hint_box("챕터마다 별 3개! 별마다 +%d 코인" % STAR_GOLD, 692)


## A short low-high call as a chapter twist's banner comes up, after the rest's own chime.
func twist_sound(wave: int) -> void:
	if twist_heard.wave != wave or ui_time - twist_heard.at > 30:
		sample("spell_02", .07, 1.25, .1, "twist", 0, .3)
		pluck(392, .3, .032, "triangle", .32)
		pluck(587, .36, .03, "triangle", .44)
	twist_heard = {"wave": wave, "at": ui_time}


## Workshop levels that can be bought now, as "charge2".
func work_keys() -> Array:
	var out := []
	for i in TALENTS.size():
		var price := talent_price(i)
		if price and bank >= price:
			out.append("%s%d" % [TALENTS[i][0], talents[i] + 1])
	return out


## What is worth a look in the shop: heroes owned or affordable (tab 0), trails affordable (tab 1).
func shop_keys(tab: int) -> Array:
	var out := []
	if tab == 0:
		for i in range(1, CAST.size()):
			if owned.has(i) or not Capsule.HEROES.has(i) and bank >= CAST[i][2]:
				out.append("h%d" % i)
	else:
		for i in TRAILS.size():
			if not trails_owned.has(i) and bank >= TRAILS[i][1]:
				out.append("t%d" % i)
	return out


## Whether keys holds one not looked at yet.
static func unseen(keys: Array, seen: Array) -> bool:
	return keys.any(func(k: String) -> bool: return not seen.has(k))


## Marks keys as looked at. The save is written only when one is new.
func look(keys: Array, seen: Array) -> void:
	var grew := false
	for k: String in keys:
		if not seen.has(k):
			seen.append(k)
			grew = true
	if grew:
		keep_hints()


## The red dot of a home button with something new behind it.
func new_dot(x: float, y: float) -> void:
	pen.disc(x, y, 7, "#ff6b5e")
	pen.ring(x, y, 7, "#0b2420", 2)


## The lobby's coins over its diamonds, two short lines between 프로필 and 설정 (x to 248), so counts of 4 digits
## and more never run under the gear. Other screens keep coin_text's single line.
func _home_purse(x: float) -> void:
	pen.save()
	pen.translate(x + 11, 28)
	pen.scale(.5, .5)
	icon("gold", 0, 0, GOLD)
	pen.restore()
	fit(str(bank), x + 26, 29, 18, 238 - x - 26, GOLD)
	dia_icon(x + 11, 54, 9.5)
	fit(str(dia), x + 26, 55, 18, 238 - x - 26, DIA_INK)


# Attendance stamp board (board.gd STAMP_GIFTS, stamp, stamp_board). Opens by itself once a day from the title.

const STAMP_RED := "#e2574c"
## The popup: a rounded panel in the middle of the dimmed lobby. Day 1-6 in two rows of three, day 7 wide under them.
const STAMP_PANEL := Rect2(24, 145, 372, 532)
const STAMP_BOX := Vector2(109, 106)
## The board's painted card (release/출석_작업지시서.md), 744 x 1064 art kept at 558 x 798. A flat panel until it is in.
const STAMP_ART := "res://art/ui/stamp_board.webp"
var stamp_pic: Texture2D
## The coin picture of each coin day: a coin, a stack, a pot.
const STAMP_COINS := ["", "gold", "", "coin_pack_s", "", "coin_pack_m", ""]
var stamp_art_known := false


func open_stamps() -> void:
	sample("bookFlip1", .15)
	buttons = []
	mode = "stamps"


## The first time the lobby opens on a new day with today unstamped, the board opens by itself, once that day.
func stamps_on_entry() -> void:
	# Not before the first run has ended and the lobby has opened its menus.
	if tutor < 2:
		return
	var day: int = day_now.call()
	if stamp_due() and stamp_seen != day:
		stamp_seen = day
		save()
		open_stamps()


## The board's tile, first in the lobby's left column: its own red stamp, so it never reads as the
## 오늘의 도전 calendar, and a dot while today is unstamped. No dot before the first run: the hand is on 탐험 시작.
func _stamp_switch() -> void:
	home_tab(6, "출석", open_stamps, func() -> void: _stamp_seal(0, 0, 15, 9.0, 2, false), null, stamp_due() and tutor > 0)


## The ad diamonds' tile: a diamond, and today's ads left. Not before the first run, and not on
## the web build, which has no ads. Its rim lights while an ad can pay now.
func ad_dia_shown() -> bool:
	return tutor > 0 and not OS.has_feature("web")


var ad_dia_asked := -9.0
func _ad_dia_switch() -> void:
	if not ad_dia_shown():
		return
	var left := ad_dia_left()
	home_tab(8, "광고 %d/%d" % [left, AD_DIA_MAX], ad_dia_tap, func() -> void: dia_icon(0, 0, 10.5), GOLD if left > 0 and ads.can_show() else null)
	# The paid diamond pops up off the tile's top with its +5.
	var t := ui_time - ad_dia_at
	if t < 1.0:
		var x: float = TAB_COLS[0] + TAB_W / 2
		var y: float = TAB_TOP + TAB_SLOTS[8][1] * (TAB_W + TAB_GAP) - 4 - 26 * smooth(clampf(t / .5, 0, 1))
		pen.save()
		pen.alpha = clampf((1.0 - t) / .3, 0, 1)
		var s := lerpf(.6, 1, _back_out(clampf(t / .3, 0, 1)))
		dia_icon(x - 12, y, 11 * s)
		pen.text("+%d" % AD_DIA, x + 2, y + 1, 18, DIA_INK, "left")
		pen.restore()


## A tap on the ad diamonds: plays an ad (or, with the no-ads pack, pays at once). Says why when it cannot.
func ad_dia_tap() -> void:
	if ad_dia_left() <= 0:
		say("내일 다시 받을 수 있어요")
		return
	if not ads.can_show():
		say("광고 준비 중")
		return
	# A second tap while the ad opens does nothing.
	if ui_time - ad_dia_asked < 1.0:
		return
	ad_dia_asked = ui_time
	ads.show("dia", _ad_dia_paid)


func _ad_dia_paid() -> void:
	if ad_dia_pay():
		haptic(25)


func stamp_tap() -> void:
	if not stamp():
		return
	haptic(25)
	pluck(150, .12, .08, "sine", 0, 80)
	if not cue("ui_stamp"):
		sample("handleCoins", .16, 1.0, .044, "", 0.0, .08)
		chime([659, 880], .06, .035)


## Where box i sits: [x, y, w, h].
static func stamp_rect(i: int) -> Array:
	var top := STAMP_PANEL.position.y + 92
	if i == 6:
		return [38.0, top + 2 * (STAMP_BOX.y + 8), 344.0, 112.0]
	@warning_ignore("integer_division")
	return [38.0 + i % 3 * (STAMP_BOX.x + 8.5), top + i / 3 * (STAMP_BOX.y + 8), STAMP_BOX.x, STAMP_BOX.y]


func stamp_art() -> Texture2D:
	if not stamp_art_known:
		stamp_art_known = true
		stamp_pic = load(STAMP_ART) if ResourceLoader.exists(STAMP_ART) else null
	return stamp_pic


## The board pops up over the lobby, which stays drawn and dimmed behind it. Its taps go first; a tap anywhere
## else closes it once today is stamped, and does nothing before that (the X always closes).
func stamps_ui() -> void:
	home_ui()
	buttons = []
	pen.rect(0, 0, W, H, "#07131acc")
	var p := STAMP_PANEL
	pop_in("stamps", p.get_center().x, p.get_center().y)
	if stamp_art():
		pen.picture(stamp_pic, p.position.x, p.position.y, p.size.x, p.size.y)
	else:
		pen.box(p.position.x, p.position.y, p.size.x, p.size.y, 22, "#163a32", "#ffffff38", 2)
	var top := p.position.y
	var art := stamp_art() != null
	# The title sits on the card's red band (card 186, 49), the X at the band's right end.
	pen.text("출석 도장", 210, top + 49, 30, WHITE)
	if art:
		var held := down(341, top + 9, 52, 52)
		pen.save()
		pen.translate(367, top + 35)
		pen.scale(.5, .5)
		icon("close", 0, 0, WHITE)
		pen.restore()
		pen.restore()
		button(341, top + 9, 52, 52, go_home)
		if held:
			pen.disc(367, top + 35, 18, "#ffffff2e")
	else:
		icon_button(p.end.x - 54, top + 10, "close", go_home)
	var board := stamp_board()
	var done: int = board[1]
	var due := stamp_due()
	# Today's box: the one to stamp, or the one stamped today. -1 for a save that took today's
	# attendance under the old banner, before the board.
	var today := done if due else done - 1
	for i in STAMP_GIFTS.size():
		_stamp_box(i, i < done, i == today, due)
	var y := top + 446
	if due:
		pill(50, y, 320, 52, "도장 찍기", stamp_tap)
	else:
		# On the card's cream strip the words are dark; on the flat panel light.
		pen.text("오늘 도장 완료", 210, y + 14, 19, "#2c5b4c" if art else ICE)
		pen.text(daily_left().replace("새 도전까지", "다음 도장까지"), 210, y + 40, 14, "#5d7a6f" if art else CREAM)
	# Taps on the card itself never close it; outside it they do once today is stamped, and not in the
	# moment right after, so a quick double tap on today's box still shows its stamp.
	pen.restore()
	button(p.position.x, p.position.y, p.size.x, p.size.y, func() -> void: pass)
	button(0, 0, W, H, _stamp_outside)


func _stamp_outside() -> void:
	if not stamp_due() and ui_time - stamp_at > .6:
		go_home()


func _stamp_box(i: int, stamped: bool, today: bool, due: bool) -> void:
	var r := stamp_rect(i)
	var x: float = r[0]
	var y: float = r[1]
	var w: float = r[2]
	var h: float = r[3]
	var gift: Array = STAMP_GIFTS[i]
	var open := today and due
	var held := down(x, y, w, h) if open else false
	pen.save()
	# The box gives a small knock as the stamp lands.
	var t := ui_time - stamp_at
	if today and not due and t > .14 and t < .3:
		pen.translate(0, sin((t - .14) / .16 * PI) * 3)
	# The painted card has its own plates; on it only today's glow and the stamped shade are drawn.
	var fill := ("#ffcb7059" if held else "#ffcb702e") if open else "#0b1d1bb3" if stamped else "#0d1f23a6"
	if not stamp_art() or open or stamped:
		pen.box(x, y, w, h, 14, fill, GOLD if open else null if stamp_art() else "#ffffff22", 2.5 if open else 1.0)
	var cx := x + w / 2
	var bob := absf(sin(ui_time * 3)) * 4 if open else 0.0
	pen.alpha = .45 if stamped else 1.0
	if i == 6:
		# Day 7: one big diamond, its day and what it gives (card 110.5, 376 / 232, 356 / 232, 390).
		dia_icon(x + 96.5, y + 56 - bob, 31)
		pen.text("7일", x + 218, y + 36, 19, GOLD)
		var words := "다이아 %d개" % gift[0] if gift[0] else ""
		if gift[1]:
			words += ("  " if words else "") + "코인 %d" % gift[1]
		fit(words, x + 218, y + 70, 26, 240, WHITE, "center")
	else:
		pen.text("%d일" % (i + 1), cx, y + 19, 15, GOLD if open else WHITE)
		if gift[0]:
			dia_icon(cx, y + 53 - bob, 18.5)
		else:
			pen.save()
			pen.translate(cx, y + 53 - bob)
			pen.scale(.82, .82)
			icon(STAMP_COINS[i], 0, 0, GOLD)
			pen.restore()
		pen.text("+%d" % (gift[0] if gift[0] else gift[1]), cx, y + 88, 18, WHITE)
	pen.alpha = 1
	if open:
		pen.box(cx - 22, y - 14, 44, 20, 10, GOLD)
		pen.text("오늘", cx, y - 4, 12, "#26221c")
	if stamped:
		# Over the gift picture, so the amount under it still says what came.
		_stamp_seal(x + 96.5 if i == 6 else cx, y + 56 if i == 6 else y + 53, 34.0 if i == 6 else 24.0, (ui_time - stamp_at) if today else 9.0, i)
	pen.restore()
	if open:
		pen.restore()
		button(x, y, w, h, stamp_tap)


## The red stamp. age: seconds since it was stamped; it drops from above, squashes once and throws a few ink
## specks. Each box tilts its own way (from its number, not from a random draw).
func _stamp_seal(x: float, y: float, r: float, age: float, i: int, words := true) -> void:
	var tilt: float = [-.22, .14, -.08, .2, -.16, .1, -.12][i]
	var drop := clampf(age / .14, 0, 1)
	var s := 1.7 - .7 * drop * drop
	if age > .14 and age < .3:
		s = 1 + .08 * sin((age - .14) / .16 * PI)
	pen.save()
	pen.alpha = drop
	pen.translate(x, y)
	pen.rotate(tilt)
	pen.scale(s, s)
	# One flat red with a scalloped edge, like an ink stamp; no band or outline.
	var edge := PackedVector2Array()
	for k in 48:
		var a := k * TAU / 48
		edge.append(Vector2.from_angle(a) * r * (1 + .07 * cos(a * 12)))
	pen.save()
	pen.translate(2, 3)
	pen.shape(edge, "#00000033")
	pen.restore()
	pen.shape(edge, STAMP_RED)
	star(0, -r * .14 if words else 0.0, r * (.44 if words else .55), 0, WHITE)
	if words:
		pen.text("출석", 0, r * .5, r * .34, WHITE)
	pen.restore()
	if age > .14 and age < .6:
		var u := (age - .14) / .46
		for k in 6:
			var a := tilt + k * TAU / 6 + .4
			var d := r * (1.05 + .6 * u)
			pen.disc(x + cos(a) * d, y + sin(a) * d, 3.5 * (1 - u) + 1, STAMP_RED)


# Achievements: ladders of steps (board.gd LADDERS), two tabs, one row a ladder.

var feat_tab := 0
const LADDER_TOP := 176.0
const LADDER_STEP := 69.0


func ladders_ui() -> void:
	menu_back(true)
	back_button(feats_back)
	coin_text(74, 39)
	pen.text("업적", 210, 92, 34, WHITE)
	for k in LADDER_TABS.size():
		var x := 19.0 + k * 196
		var on := feat_tab == k
		var held := down(x, 116, 186, 46)
		pen.box(x, 116, 186, 46, 14, ("#edac54" if held else "#ffcb70") if on else "#41675b" if held else "#294940")
		pen.text(LADDER_TABS[k], x + 93, 139, 19, "#26221c" if on else WHITE)
		if feats_ready(k):
			new_dot(x + 178, 122)
		pen.restore()
		button(x, 116, 186, 46, _feat_tab.bind(k))
	if feats_ready(feat_tab) > 1:
		var held := down(296, 68, 105, 44)
		pen.box(296, 68, 105, 44, 13, "#edac54" if held else "#ffcb70")
		pen.text("모두 받기", 348.5, 90, 16, "#26221c")
		pen.restore()
		button(296, 68, 105, 44, func() -> void: feat_claim_all(feat_tab))
	# The diamonds of the last claim float up from where they were paid (모두 받기: from its button).
	var fy := 90.0
	var j := 0
	for l in LADDERS:
		if l[2] == feat_tab:
			_ladder_row(l, LADDER_TOP + j * LADDER_STEP)
			if l[0] == feat_flash.get("id"):
				fy = LADDER_TOP + j * LADDER_STEP + 30
			j += 1
	var t := ui_time - float(feat_flash.get("at", -9.0))
	var here: bool = feat_flash.get("id") == "" or ladder_of(str(feat_flash.get("id", ""))).size() and ladder_of(feat_flash.id)[2] == feat_tab
	if t < .8 and here:
		pen.alpha = clampf((.8 - t) / .3, 0, 1)
		dia_icon(236, fy - 14 - 30 * t, 10)
		pen.text("+%d" % feat_flash.dia, 250, fy - 14 - 30 * t, 18, DIA_INK, "left")
		pen.alpha = 1


func _feat_tab(k: int) -> void:
	if feat_tab != k:
		feat_tab = k
		sample("bookFlip1", .1)


func _ladder_row(l: Array, y: float) -> void:
	var step := feat_step(l)
	var steps: int = l[3].size()
	var goal := feat_goal(l)
	var have := feat_value(l[0])
	var ready := feat_ready(l)
	panel_box(19, y, 382, 64, 14, "#a4ebd22e" if ready else "#0d1f23a6", ICE if ready else "#ffffff22", 2.0 if ready else 1.0)
	var flash := ui_time - float(feat_flash.get("at", -9.0)) if feat_flash.get("id") == l[0] else 9.0
	if flash < .35:
		pen.box(19, y, 382, 64, 14, Color(1, .86, .5, .3 * (1 - flash / .35)))
	pen.save()
	pen.translate(45, y + 25)
	pen.scale(.46, .46)
	icon("cup", 0, 0, GOLD)
	pen.restore()
	pen.text("%d/%d" % [step, steps], 45, y + 51, 11.5, CREAM)
	var shown: int = goal if goal else l[3][-1]
	fit(feat_title(l, shown), 76, y + 19, 16, 212, WHITE)
	var part := clampf(float(have) / shown, 0, 1)
	pen.box(76, y + 34, 212, 8, 4, "#35544b")
	pen.box(76, y + 34, 212 * part, 8, 4, ICE if ready or not goal else GOLD)
	pen.text("%s / %s" % [commas(mini(have, shown)), commas(shown)], 76, y + 53, 12, "#b9cfc6", "left")
	var gift: int = LADDER_DIA[mini(step, LADDER_DIA.size() - 1)]
	if not goal:
		pen.text("완료", 345, y + 32, 17, ICE)
	elif ready:
		var held := down(297, y + 10, 96, 44)
		pen.box(297, y + 10, 96, 44, 12, "#edac54" if held else "#ffcb70")
		pen.text("받기", 326, y + 32, 17, "#26221c")
		dia_icon(355, y + 32, 9)
		pen.text(str(gift), 366, y + 33, 16, "#26221c", "left")
		pen.restore()
		button(293, y + 4, 104, 56, feat_claim.bind(l[0]))
	else:
		dia_icon(338, y + 32, 9)
		pen.text(str(gift), 350, y + 33, 16, "#b9cfc6", "left")


# First run (core.gd tutor) and the sign-in nudge

## The lobby tiles locked until the first run ends: 오늘의 도전, 업적, 상점, 뽑기, 공방, 보물, in the order they open.
const TUT_LOCKED := [4, 7, 1, 2, 0, 3]
## What the guided run teaches, in order. The card step comes whenever cards come up.
const TUT_STEPS := ["freeze", "pull", "two", "wall", "skill", "card"]
## The guide gives up quietly after this many seconds of the run.
const TUT_LONGEST := 150.0
const TUT_FIGHT := ["play", "rest", "pick", "dying", "revive", "pause", "lost"]
## This run is guided, the steps done, when the current step began, the last landing looked at, the skill uses
## and whether cards were up, and when the guide ended.
var tut_run := false
var tut_done := {}
var tut_at := 0.0
var tut_land := -1.0
var tut_skills := 0
var tut_cards := false
var tut_end := -99.0
## 튜토리얼 다시 보기 from the settings: the next run is guided again, with the menus left open.
var tut_replay := false
## A tap on a locked tile: which and when. The tiles' opening, the hand on 공방 after it, and when the
## attendance board may open by itself again.
var tut_tap := {}
var tut_reveal := -1.0
var tut_stamps := -1.0
## The lobby's queue (_home_queue): the mode last frame, no popup before home_calm, and the sign-in gift's note:
## the payment last told, and when its note began.
var home_was := ""
var lobby_after_run := false
var home_calm := 0.0
var signin_told := -99.0
## A short line over a menu screen for a moment (say): a sign-in that did not go through.
var say_note := {}
var signin_shown := -1.0


## Back on the lobby or the title leaves the game only when pressed twice within 2 seconds.
var quit_at := -99.0
func quit_twice() -> void:
	if ui_time - quit_at < 2.0:
		get_tree().quit()
		return
	quit_at = ui_time
	say("한 번 더 누르면 나가요")


func say(t: String) -> void:
	say_note = {"t": t, "at": ui_time, "mode": mode}


## The first dash's guide (first_guide, the dashed aim, the title in the score's place) shows in a guided run and in a
## new player's first FIRST_LOOK_RUNS runs. Old players see the score and no guide; the first wave plays the same.
const FIRST_LOOK_RUNS := 2
func first_look() -> bool:
	return first and (tut_run or plays <= FIRST_LOOK_RUNS)


func tut_shut(i: int) -> bool:
	return tutor == 0 and TUT_LOCKED.has(i)


func tut_locked_tap(i: int) -> void:
	tut_tap = {"i": i, "t": ui_time}
	beep(230, 170, .1, .03)
	haptic(12)


## 탐험 시작: the first run goes straight into the guided fight, past the departure screen.
func start_tap() -> void:
	if tutor == 0:
		begin_run()
	else:
		go_ready()


## Starts the guide for the run begin_run just started.
func tut_begin(on: bool) -> void:
	tut_run = on
	tut_done = {}
	tut_at = ui_time
	tut_land = land.get("t", -1.0) if land.size() else -1.0
	tut_skills = skill_uses
	tut_cards = false
	tut_end = -99.0


## From the settings. In the lobby the guided run starts now; in a fight, the next run is guided.
func tutor_again() -> void:
	tut_replay = true
	if not mode in TUT_FIGHT:
		go_home()
		begin_run()


func tut_skip() -> void:
	tut_run = false
	if tutor == 0:
		tutor = 1
	save()
	note("설정에서 다시 볼 수 있어요", CREAM)


func tut_step() -> String:
	for s in TUT_STEPS:
		if not tut_done.has(s):
			return s
	return ""


func _tut_mark(s: String) -> void:
	if not tut_done.has(s):
		tut_done[s] = true
		tut_at = ui_time
		pluck(988, .14, .03, "triangle", 0, 1319)


## Watches the run for what each step asks. Called once a frame from main.gd after the screen is drawn.
func _tut_watch() -> void:
	if drag:
		_tut_mark("freeze")
	if not first and (dash or land.size()):
		_tut_mark("freeze")
		_tut_mark("pull")
	if land.size() and land.t != tut_land:
		tut_land = land.t
		if land.count >= 2:
			_tut_mark("two")
	if dash and dash.history.any(func(s: Seg) -> bool: return s.wall):
		_tut_mark("wall")
	if skill_uses > tut_skills:
		_tut_mark("skill")
	if mode == "pick":
		tut_cards = true
	elif tut_cards:
		_tut_mark("card")
	# A full gauge as a gift once the moves are learned, so the skill comes up soon.
	if tut_done.has("wall") and not tut_done.has("skill") and mode == "play" and not dash and not drag and not armed and hp > 0 and gauge < skill_need():
		gauge = skill_need()
		skill_lit = ui_time
	if tut_step() == "" or run_time > TUT_LONGEST:
		tut_run = false
		if tut_step() == "":
			tut_end = ui_time
			if not cue("ui_mission"):
				chime([659, 784, 988, 1319], .05, .04)


## The guide over the fight, the first run's unlock, the lobby's hand and the nudge. Drawn last, over everything.
func tutor_ui() -> void:
	if tutor == 0 and mode == "lost":
		tutor = 1
		tut_run = false
		save()
	if tut_run and not mode in TUT_FIGHT:
		tut_run = false
	if tut_run and mode in ["play", "rest", "pick"]:
		_tut_watch()
	if tut_run and mode in ["play", "rest", "pick"]:
		_tut_draw()
	elif ui_time - tut_end < 2.6 and mode in ["play", "rest"] and not drag:
		_tut_top("다 배웠어요! 이제 마음껏 탐험해요", ui_time - tut_end, 2.6)
	# The lobby's popups wait a breath each time the lobby comes back (a popup closed, a run ended).
	if mode == "home" and home_was != "home":
		home_calm = ui_time + .8
		# The nudge only in the lobby a run just came back to (lost), never right after another popup.
		lobby_after_run = home_was == "lost"
	elif mode != "home":
		lobby_after_run = false
	home_was = mode
	if mode == "home":
		_tut_home()
	# It belongs to the screen it was said on: leaving the screen ends it.
	if say_note.size() and say_note.mode != mode:
		say_note = {}
	if say_note.size() and not mode in TUT_FIGHT:
		var u: float = ui_time - say_note.at
		if u < 2.8:
			_tut_line(say_note.t, 300.0 if mode == "home" else 778.0 if mode == "title" else 690.0, u, 2.8)
		else:
			say_note = {}


## The current step's hand, line and highlight.
func _tut_draw() -> void:
	var step := tut_step()
	var age := ui_time - tut_at
	if mode == "pick":
		# Any cards count. The plain augment cards get the hand on the middle one.
		if not tut_done.has("card") and choices.size() and card_out.is_empty() and ui_time - reveal > .5:
			# The line under the cards; the hand on the last card's lower corner, clear of its words.
			var n := choices.size()
			var at := card_spot(n - 1, n) + Vector2(CARD_W - 22, CARD_H - 26)
			_tut_line("카드 하나를 골라요", 676 if n >= 3 else 556, ui_time - reveal - .5)
			tut_hand(at.x, at.y, fmod(ui_time, 1.1) < .25, -.25)
		return
	# Off while a fight note is up, which runs under it for a second or so.
	if not drag and mode in ["play", "rest"] and not (msg.size() and msg.end > clock):
		pill(316, 100, 94, 40, "건너뛰기", tut_skip, false)
	match step:
		"freeze":
			if first and not drag:
				# The hand rides the pull drawn by first_guide (screens.gd), on the same clock.
				var u := fmod(clock, 1.8) / 1.8
				var y := 571 + 100 * smooth(u * 1.6)
				pen.save()
				pen.alpha = 1 - maxf(0, (u - .78) / .22)
				tut_hand(286, y, u > .06)
				pen.restore()
		"pull":
			if drag:
				_tut_top("놓으면 반대쪽으로 날아가요!", ui_time - drag.t)
		"two":
			if not drag and not dash and mode == "play":
				_tut_top("한 번에 두 적을 맞혀요", age)
				_tut_glow_two()
		"wall":
			if not dash and mode == "play":
				if not drag:
					_tut_top("벽에 튕겨서 맞혀요", age)
				_tut_walls()
		"skill":
			if skill_ready() and not dash and not drag and mode == "play":
				_tut_line("가득 찼어요! 눌러서 스킬", 676, ui_time - skill_lit)
				tut_hand(368, 754, fmod(ui_time, 1.1) < .25, -.5)


## A step's line at the top of the field: left of 건너뛰기 while that shows, and under a fight note while one is up,
## so the two never sit on each other.
func _tut_top(t: String, age: float, hold := INF) -> void:
	var skip: bool = tut_run and mode in ["play", "rest"] and not drag and not (msg.size() and msg.end > clock)
	var y := 104.0
	if msg.size() and msg.end > clock:
		var chief := foes.any(func(e: Foe) -> bool: return leads(e))
		y = (167.0 if chief else 109.0) + (24.0 if twist_now() >= 0 else 0.0) + (70.0 if msg.get("line", "") else 46.0)
	_tut_line(t, y, age, hold, 160.0 if skip and y < 140 else 210.0, 292.0 if skip and y < 140 else 404.0)


## A short line in the hint look: a dark-green box with one white line, rising in.
func _tut_line(t: String, y: float, age: float, hold := INF, cx := 210.0, most := 404.0) -> void:
	if age < 0:
		return
	var w := minf(pen.measure(t, 17) + 44, most)
	pen.save()
	pen.alpha *= clampf(minf(age / .2, (hold - age) / .4), 0, 1)
	pen.translate(0, 8 * (1 - smooth(clampf(age / .25, 0, 1))))
	pen.box(cx - w / 2, y, w, 40, 13, "#10291ee8", "#ffffff2e", 1)
	fit(t, cx, y + 20.5, 17, w - 30, WHITE, "center")
	pen.restore()


## A cartoon hand whose fingertip is at (x, y), the finger up and tilted by a. Pressing, it sinks a little and
## the fingertip glows.
func tut_hand(x: float, y: float, press := false, a := -.3) -> void:
	pen.save()
	pen.translate(x, y)
	if press:
		pen.glow(0, 0, 26, "#ffe48a99")
	pen.rotate(a)
	var s := .9 if press else 1.0
	pen.scale(s, s)
	pen.translate(0, 3 if press else 0)
	for k in 2:
		var g := 3.0 if k == 0 else 0.0
		var ink := "#3c2a22" if k == 0 else "#fff3dc"
		pen.box(-7 - g, -g, 14 + g * 2, 40 + g, 7 + g, ink)
		pen.box(5 - g, 20 - g, 12 + g * 2, 22 + g, 6 + g, ink)
		pen.box(15 - g, 23 - g, 11 + g * 2, 20 + g, 5.5 + g, ink)
		pen.box(-12 - g, 30 - g, 40 + g * 2, 30 + g * 2, 13 + g, ink)
		pen.box(-21 - g, 34 - g, 18 + g * 2, 11 + g * 2, 5.5 + g, ink)
	pen.box(-4, 3, 8, 7, 3, "#ffd9e0")
	pen.restore()


## A soft gold glow under the two closest foes.
func _tut_glow_two() -> void:
	var near := foes.filter(func(e: Foe) -> bool: return e.h > 0)
	near.sort_custom(func(a: Foe, b: Foe) -> bool: return span(p, a) < span(p, b))
	pen.save()
	pen.alpha = .55 + .35 * sin(ui_time * 5)
	for e: Foe in near.slice(0, 2):
		pen.glow(e.x, e.y, e.r * 2.2, "#ffd35b88")
	pen.restore()


## The side walls glow softly, so a bounce is worth trying.
func _tut_walls() -> void:
	var k := .45 + .3 * sin(ui_time * 4)
	pen.save()
	pen.alpha = k
	pen.box(10, 110, 10, 580, 5, GOLD)
	pen.box(400, 110, 10, 580, 5, GOLD)
	pen.restore()


## The lobby: the hand on 탐험 시작 before the first run, the note for a locked tile, the tiles opening after it,
## the hand on 공방 once, and the attendance board and the nudge after that.
func _tut_home() -> void:
	if tutor == 0:
		tut_hand(300, 776, fmod(ui_time, 1.2) < .25, -.35)
		if tut_tap.size() and ui_time - tut_tap.t < 1.8:
			var y: float = TAB_TOP + TAB_SLOTS[tut_tap.i][1] * (TAB_W + TAB_GAP) + 12
			_tut_line("첫 탐험을 마치면 열려요", y, ui_time - tut_tap.t, 1.8)
		return
	if tutor == 1:
		if tut_reveal < 0:
			tut_reveal = ui_time
			chime([523, 659, 784, 1046], .06, .035)
		if ui_time - tut_reveal > TUT_LOCKED.size() * .09 + .55:
			tutor = 2
			tut_stamps = ui_time + .6
			save()
		return
	_home_queue()


## What the lobby brings up by itself, one at a time and only over the plain lobby: the attendance board after the
## menus open, the 30-day pass's diamonds, the sign-in gift's note, then the sign-in nudge. Each waits a breath after
## the lobby comes back.
## The board's own visit-time opening (stamps_on_entry from enter_lobby) comes first, before any of these.
func _home_queue() -> void:
	if ui_time < home_calm:
		return
	# A lobby hint on screen (the 공방 one) finishes first.
	if hint_on.size() and hint_on.shown < hint_on.hold and ui_time - hint_on.last < .3:
		return
	if tut_stamps > 0 and ui_time > tut_stamps:
		tut_stamps = -1.0
		stamps_on_entry()
		return
	if tutor >= 2 and pass_due():
		open_pass()
		return
	if signin_at > signin_told:
		if signin_shown < 0:
			signin_shown = ui_time
		var u := ui_time - signin_shown
		_tut_line("로그인 선물 다이아 %d개!" % SIGNIN_DIA, 300, u, 3.2)
		if u >= 3.2:
			signin_told = signin_at
			signin_shown = -1.0
			home_calm = ui_time + .5
		return
	if nudge_due():
		open_nudge()


## How far the tile in slot i has opened after the first run: -1 when it is not opening, 0 to 1 while it is.
func tut_pop(i: int) -> float:
	if tutor != 1 or not TUT_LOCKED.has(i):
		return -1.0
	if tut_reveal < 0:
		return 0.0
	return clampf((ui_time - tut_reveal - TUT_LOCKED.find(i) * .09) / .45, 0, 1)


## The nudge: a guest who could sign in, after the third run started, at most three times, each a few runs or
## two days after the last.
func nudge_due() -> bool:
	if not online.can_sign_in() or tutor < 2 or plays < 3 or nudge.n >= 3:
		return false
	# Not right after the rating was asked on this run's result screen: one ask per run.
	if online.rate_plays == plays:
		return false
	# Only in the lobby right after a run, so it never follows the attendance board or another popup.
	if not lobby_after_run:
		return false
	return nudge.n == 0 or plays >= nudge.plays + 4 or day_now.call() >= nudge.day + 2


func open_nudge() -> void:
	nudge = {"n": nudge.n + 1, "plays": plays, "day": day_now.call()}
	save()
	sample("bookFlip1", .15)
	buttons = []
	reveal = ui_time
	mode = "nudge"


func nudge_ui() -> void:
	home_ui()
	buttons = []
	pen.rect(0, 0, W, H, "#07131acc")
	var t := clampf((ui_time - reveal) / .25, 0, 1)
	pen.save()
	pen.translate(210, 430)
	var s := _back_out(t) * .2 + .8
	pen.scale(s, s)
	pen.translate(-210, -430)
	pen.alpha = clampf(t * 2, 0, 1)
	panel_box(34, 236, 352, 424, 26, "#163a30", "#ffffff38", 2)
	pen.text("로그인하고 지켜요", 210, 284, 28, WHITE)
	var rows := [["profile", "저장이 안전해요", "폰을 바꿔도 이어서 해요"], ["rank", "기록이 랭킹에 올라가요", "이름으로 순위에 남아요"]]
	for i in rows.size():
		var y := 326.0 + i * 66
		pen.box(56, y, 308, 56, 14, "#0d1f23b3")
		pen.save()
		pen.translate(86, y + 28)
		pen.scale(.5, .5)
		icon(rows[i][0], 0, 0, CREAM)
		pen.restore()
		fit(rows[i][1], 114, y + 19, 17, 236, WHITE, "left")
		fit(rows[i][2], 114, y + 40, 14, 236, "#b9cfc6", "left")
	var gy := 458.0
	pen.box(56, gy, 308, 56, 14, "#3a2f12", GOLD, 2)
	dia_icon(88, gy + 28, 15)
	fit("첫 로그인 선물 다이아 %d개" % SIGNIN_DIA, 114, gy + 29, 18, 236, GOLD, "left")
	pen.restore()
	if t >= 1:
		icon_button(56, 532, "profile", nudge_login, "로그인", 308, true)
		pill(56, 594, 308, 44, "나중에", go_home, false)


func nudge_login() -> void:
	go_home()
	online.sign_in_google()


## The 30-day pass's diamonds for today, over the dimmed lobby on the first visit of the day. Opening it is taking
## them: 받기, back or a tap outside all pay and close, so the popup comes once a day.
func open_pass() -> void:
	sample("bookFlip1", .15)
	buttons = []
	reveal = ui_time
	mode = "pass"


func pass_close() -> void:
	if pass_take():
		haptic(25)
		sample("handleCoins", .16, 1.0, .044, "", 0.0, .08)
	go_home()


func pass_ui() -> void:
	home_ui()
	buttons = []
	pen.rect(0, 0, W, H, "#07131acc")
	var t := clampf((ui_time - reveal) / .25, 0, 1)
	pen.save()
	pen.translate(210, 430)
	var s := _back_out(t) * .2 + .8
	pen.scale(s, s)
	pen.translate(-210, -430)
	pen.alpha = clampf(t * 2, 0, 1)
	panel_box(54, 270, 312, 320, 26, "#163a30", "#ffffff38", 2)
	pen.text("30일 패스", 210, 318, 28, WHITE)
	cap_icon("calendar", 210, 390, 76)
	pen.box(76, 438, 268, 52, 14, "#3a2f12", GOLD, 2)
	var gift := "다이아 +%d" % PASS_DAILY
	var x0 := 210 - (pen.measure(gift, 22) + 40) / 2
	dia_icon(x0 + 15, 464, 15)
	fit(gift, x0 + 40, 465, 22, 200, GOLD, "left")
	pen.text("남은 날 %d일" % pass_left(), 210, 514, 16, "#b9cfc6")
	pen.restore()
	if t >= 1:
		pill(110, 532, 200, 44, "받기", pass_close, true)
		button(0, 0, W, H, pass_close)



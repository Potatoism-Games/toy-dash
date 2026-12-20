class_name Words
extends RefCounted
## The game's words in the player's language. The code keeps writing Korean; every word on screen passes through
## say() on its way to the pen (pen.gd text and measure) or to a Godot control (through Speech, below), and comes
## out in the chosen language. So no screen needs to know about languages, and Korean costs nothing.
##
## The tables are res://lang/<code>.json: {"Korean": "translation"}. A Korean key may hold {0}, {1}... where the
## code puts a number or a name: "웨이브 {0}" → "Wave {0}". Numbers are found by shape ("웨이브 12" → "웨이브 #"),
## names by pattern, and a name in a slot is itself looked up ("{0}의 공격" with 태엽 왕 → "Clockwork King's attack").
## Text the tables don't know is cut at double spaces and looked up piece by piece; if still unknown it stays Korean.

const LANGS: Array[String] = ["ko", "en", "ja", "zh_Hant", "zh_Hans", "es", "pt_BR", "id"]
## Each language in its own words, for the picker. These are never translated.
const NAMES := {"ko": "한국어", "en": "English", "ja": "日本語", "zh_Hant": "繁體中文", "zh_Hans": "简体中文",
	"es": "Español", "pt_BR": "Português", "id": "Indonesia"}
## Fonts beyond the Korean title font: a CJK face first for Japanese and Chinese, the accents for Spanish and
## Portuguese as a fallback. Each holds only the letters its table uses (work/i18n/tools/fonts.py).
const FACES := {"ja": "res://fonts/lang_ja.woff2", "zh_Hant": "res://fonts/lang_zh_hant.woff2",
	"zh_Hans": "res://fonts/lang_zh_hans.woff2", "es": "res://fonts/lang_latin.woff2", "pt_BR": "res://fonts/lang_latin.woff2"}
const NAMES_FACE := "res://fonts/lang_names.woff2"
## The title logo per language; the rest use the English one (Bouncy Squad). Japanese and Chinese come in the same web
## pack as their face, so until it is here the English logo shows, as the English text does.
const LOGOS := {"ko": "res://art/ui/logo.webp", "ja": "res://art/ui/logo_ja.webp", "zh_Hans": "res://art/ui/logo_sc.webp",
	"zh_Hant": "res://art/ui/logo_tc.webp"}
const LOGO_EN := "res://art/ui/logo_en.webp"
static var _logos := {}
## Where the face leads: a CJK face draws every letter, so kana, kanji and digits match.
const LEADS := ["ja", "zh_Hant", "zh_Hans"]
## Languages written without spaces: a long line may break between any two letters.
const UNSPACED := ["ja", "zh_Hant", "zh_Hans"]

## The language on screen. Korean by default.
static var lang := "ko"
## The language the player has: kept in the save. On the web a CJK language shows English until its face arrives.
static var wanted := "ko"
## Fetches a language's pack on the web (main.gd), then calls use(wanted) again.
static var fetcher := Callable()
static var _pen: Pen
static var _asked := {}
static var _base: FontFile
## Set by tests: the language a new save starts in, instead of the device's.
static var pinned := ""
## Every Korean text the tables did not know, while counting (tests).
static var misses := {}
static var counting := false
## Tests: every drawn line that leaves the 420-wide screen or is drawn under SMALL px, with where it was.
static var watch := false
static var spills := {}
const SMALL := 10.0

static var _table := {}
## Number shapes: "웨이브 #" → [[translation, slots], ...]. A slot is a placeholder index, or a literal number.
static var _shapes := {}
## Name patterns, most specific first: [needle, RegEx, translation, slot indices].
static var _forms: Array = []
static var _seen := {}
static var _digits: RegEx
static var _gaps: RegEx
static var _ends: RegEx
static var _hangul: RegEx
static var _speech: Translation


## The language for a device: its own when the game has it, Chinese by script, otherwise English.
static func for_locale(locale: String) -> String:
	var l := locale.replace("-", "_")
	var parts := l.split("_")
	var head := parts[0].to_lower()
	match head:
		"ko":
			return "ko"
		"ja":
			return "ja"
		"zh":
			var rest := l.to_lower()
			return "zh_Hant" if "hant" in rest or "_tw" in rest or "_hk" in rest or "_mo" in rest else "zh_Hans"
		"es":
			return "es"
		"pt":
			return "pt_BR"
		"id", "in":
			return "id"
	return "en"


static func device() -> String:
	return pinned if pinned else for_locale(OS.get_locale())


## Switches the words and the pen's font. Returns false when the language is unknown, or not on screen yet.
static func use(code: String) -> bool:
	if not LANGS.has(code):
		return false
	wanted = code
	if not has_face(code):
		if fetcher.is_valid() and not _asked.has(code):
			_asked[code] = true
			fetcher.call(pack_of(code))
		code = "en"
	_seen.clear()
	_table = {}
	_shapes = {}
	_forms = []
	if code != "ko":
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://lang/%s.json" % code)) if FileAccess.file_exists("res://lang/%s.json" % code) else null
		if not v is Dictionary:
			lang = "ko"
			_speak()
			return false
		_learn(v)
	lang = code
	_speak()
	if _pen:
		dress(_pen, _base)
	return code == wanted


## The pen's fonts for the language on screen. art.gd hands over the base font once.
static func dress(pen: Pen, base: FontFile) -> void:
	# The picker writes each language in its own letters: those few are in every language's fallbacks.
	if base != _base and ResourceLoader.exists(NAMES_FACE):
		var backs := base.fallbacks.duplicate()
		backs.append(load(NAMES_FACE))
		base.fallbacks = backs
	_pen = pen
	_base = base
	pen.font = face(base)
	pen.big = Pen.msdf_of(pen.font)


## Godot's own controls (the settings, the name box) ask the TranslationServer; it answers through say().
static func _speak() -> void:
	if _speech == null:
		_speech = Speech.new()
	TranslationServer.remove_translation(_speech)
	_speech.locale = lang
	if lang != "ko":
		TranslationServer.add_translation(_speech)
	TranslationServer.set_locale(lang)


class Speech:
	extends Translation

	func _get_message(src_message: StringName, _context: StringName) -> StringName:
		return StringName(Words.say(String(src_message)))


static func _learn(table: Dictionary) -> void:
	_make_tools()
	var slot := RegEx.create_from_string("\\{(\\d)\\}")
	for k: String in table:
		var to: String = table[k]
		if not to:
			continue
		if not "{" in k:
			_table[k] = to
			continue
		# The number shape: placeholders and literal numbers both become #.
		var slots := []
		var shape := ""
		var at := 0
		var marks := []
		var plain_k := k
		for m in slot.search_all(k):
			marks.append([m.get_start(), m.get_end(), int(m.get_string(1))])
			# Hide the placeholder from the number search: same length, no digits.
			plain_k = plain_k.substr(0, m.get_start()) + "{_}" + plain_k.substr(m.get_end())
		for m in _digits.search_all(plain_k):
			marks.append([m.get_start(), m.get_end(), m.get_string()])
		marks.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var pattern := "^"
		var order := []
		for m: Array in marks:
			var plain := k.substr(at, m[0] - at)
			shape += plain
			pattern += _quote(plain)
			shape += "#"
			slots.append(m[2])
			if m[2] is int:
				pattern += "(.+?)"
				order.append(m[2])
			else:
				pattern += _quote(m[2])
			at = m[1]
		shape += k.substr(at)
		pattern += _quote(k.substr(at)) + "$"
		if not _shapes.has(shape):
			_shapes[shape] = []
		_shapes[shape].append([to, slots])
		var needle := ""
		for piece in slot.sub(k, "\n", true).split("\n"):
			if piece.length() > needle.length():
				needle = piece
		_forms.append([needle, RegEx.create_from_string(pattern), to, order])
	# Longer fixed text first, so "{0}의 공격" loses to "{0}의 공격 예고" when both fit.
	_forms.sort_custom(func(a: Array, b: Array) -> bool: return a[0].length() > b[0].length())


static func _make_tools() -> void:
	if _digits:
		return
	_digits = RegEx.create_from_string("\\d+(?:[.,]\\d+)*")
	_gaps = RegEx.create_from_string("( {2,})")
	_ends = RegEx.create_from_string("^([^가-힣]*)(.*[가-힣])([^가-힣]*)$")
	_hangul = RegEx.create_from_string("[가-힣]")


static func _quote(t: String) -> String:
	var out := ""
	for c in t:
		out += "\\" + c if c in "\\^$.|?*+()[]{}" else c
	return out


## The words for t in the language on screen.
static func say(t: String) -> String:
	if lang == "ko" or t.is_empty():
		return t
	var hit: Variant = _seen.get(t)
	if hit != null:
		return hit
	var out := _find(t, 0)
	if _seen.size() > 4000:
		_seen.clear()
	_seen[t] = out
	if counting and _hangul.search(out):
		misses[t] = true
	return out


## Whether the tables know t whole (a test: no Korean left after say()).
static func knows(t: String) -> bool:
	var out := say(t)
	return not _hangul.search(out)


static func _find(t: String, depth: int) -> String:
	if not _hangul.search(t):
		return t
	var hit: Variant = _table.get(t)
	if hit != null:
		return hit
	if depth > 3:
		return t
	# A number shape.
	var numbers := []
	for m in _digits.search_all(t):
		numbers.append(m.get_string())
	if numbers.size():
		var shape := _digits.sub(t, "#", true)
		for c: Array in _shapes.get(shape, []):
			var values := {}
			var fits := true
			for i in c[1].size():
				var s: Variant = c[1][i]
				if s is int:
					values[s] = numbers[i]
				elif s != numbers[i]:
					fits = false
					break
			if fits:
				return _fill(c[0], values)
	# A name pattern.
	for f: Array in _forms:
		if f[0] and not t.contains(f[0]):
			continue
		var m: RegExMatch = f[1].search(t)
		if m:
			var values := {}
			for i in f[3].size():
				values[f[3][i]] = _find(m.get_string(i + 1), depth + 1)
			return _fill(f[2], values)
	# Pieces between double spaces.
	if t.contains("  "):
		var out := ""
		var at := 0
		for m in _gaps.search_all(t):
			out += _find(t.substr(at, m.get_start() - at), depth + 1) + m.get_string()
			at = m.get_end()
		return out + _find(t.substr(at), depth + 1)
	# Signs and numbers around the words: "피해 +2", "+3 코인".
	var e := _ends.search(t)
	if e and (e.get_string(1) or e.get_string(3)):
		var mid := _find(e.get_string(2), depth + 1)
		if mid != e.get_string(2):
			return e.get_string(1) + mid + e.get_string(3)
	return t


static func _fill(to: String, values: Dictionary) -> String:
	var out := to
	for k: int in values:
		out = out.replace("{%d}" % k, values[k])
	return out


## The font for the language: base (the title font, with its Korean fallbacks) plus the language's own face.
static func face(base: FontFile, code := "") -> FontFile:
	var c := code if code else lang
	var path: String = FACES.get(c, "")
	if not path or not ResourceLoader.exists(path):
		return base
	var own: FontFile = load(path)
	var out: FontFile = base.duplicate()
	if c in LEADS:
		out = own.duplicate()
		var backs: Array[Font] = [base]
		backs.append_array(base.fallbacks)
		out.fallbacks = backs
	else:
		var backs: Array[Font] = [own]
		backs.append_array(base.fallbacks)
		out.fallbacks = backs
	return out


## What the fight draws big, as whole lines (main.gd BIG_GLYPHS has the Korean letters): their letters in the language
## on screen are warmed the same way, so the first hit word or banner does not wait on a new glyph.
const BIG_KEYS := ["콤보", "웨이브", "보스", "중간 보스", "연타", "강화 선택", "유물 하나 고르기", "보물 상자 하나 열기", "떠돌이 상인",
	"다시 일어날까요?", "잠시 멈춤", "탐험 종료", "이번 판 보너스", "좋아!", "멋져!", "최고!", "싹쓸이!", "원 쿠션!", "투 쿠션!"]


## The letters of BIG_KEYS in the language on screen, or "" for Korean.
static func big_glyphs() -> String:
	if lang == "ko":
		return ""
	var out := ""
	for k: String in BIG_KEYS:
		for c in say(k):
			if c != " " and not out.contains(c):
				out += c
	return out


## The title logo for the language on screen: its own, else the English one, else the Korean one, else "".
## Kept per language: lang turns to Japanese or Chinese only once their pack (and so their logo) is here.
static func logo() -> String:
	if not _logos.has(lang):
		_logos[lang] = ""
		for path: String in [LOGOS.get(lang, LOGO_EN), LOGO_EN, LOGOS.ko]:
			if ResourceLoader.exists(path):
				_logos[lang] = path
				break
	return _logos[lang]


## Whether the language's own face is here. On the web the CJK faces come in a pack of their own.
static func has_face(code: String) -> bool:
	return not FACES.has(code) or ResourceLoader.exists(FACES[code])


## The pack on the web that carries a language's face, or "" when the first download has it.
static func pack_of(code: String) -> String:
	return "lang_%s.pck" % code.to_lower() if code in LEADS else ""


## Where a line may break, for the two-line card titles: spaces, or between letters where there are none.
static func unspaced() -> bool:
	return lang in UNSPACED


## A drawn line, for the tests' overflow check (pen.gd text, only while watch is on).
static func look(t: String, a: Vector2, b: Vector2, px: float) -> void:
	var why := ""
	if minf(a.x, b.x) < -1 or maxf(a.x, b.x) > 421:
		why = "off screen %d..%d" % [roundi(minf(a.x, b.x)), roundi(maxf(a.x, b.x))]
	elif px < SMALL and px > 1:
		why = "small %.1f px" % px
	if why and not spills.has(t):
		spills[t] = why

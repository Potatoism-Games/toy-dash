extends Node2D
## Shared state, data types and rules of thumb. Every other script builds on this one:
## core > sound > field > toys > art > effects > board > combat > screens > main.
## Coordinates are the original 420 x 820 screen. Positions are plain floats, so runs can be replayed exactly.

const W := 420.0
const H := 820.0
const ICE := "#a4ebd2"
const GOLD := "#ffda86"
const WHITE := "#fff9ea"
const RED := "#ff746c"
const DARK := "#071a22"
const CREAM := "#fff0c8"

const REST_TIME := 1.25
const WINDOW_TIME := 1.5
const FINALE_TIME := .72
const HURT_TIME := .55
const WARP_TIME := .6
const DEATH_TIME := 1.6
const BASE_REACH := 900.0
const SKIP_RANK := 4
## Dash trail looks: name, price. Only the picture changes.
const TRAILS := [["기본", 0], ["박하", 60], ["솜사탕", 80], ["불꽃", 100], ["별가루", 120], ["무지개", 150], ["비눗방울", 170], ["스프링클", 200], ["하트", 220], ["나뭇잎", 240]]
## By hero, in CAST order. The rocking horse has one dash on a short charge: a rhythm, not more dashes.
const BASE_COOLDOWN := [1.45, 1.25, 1.35, 1.55, 1.55, 1.25, 1.35, 1.35, 1.35, 1.55, 1.55, 1.35, 1.45, 1.25, 1.45]
const BASE_SLOTS := [2, 2, 2, 3, 3, 2, 2, 2, 2, 3, 2, 2, 2, 1, 2]

## Levels each augment can reach. 4 and 6 are retired and stay at 0 so saved numbers keep their meaning.
## New ones go on the end, so a saved augment number never changes meaning.
## 강타 (5), 질풍 (7), 도탄 (0), 완벽한 일격 (13) and 콤보 엔진 (20) were stat cards; each now adds an attack you can see.
## Dash count and charge speed moved to the workshop (TALENTS).
const LIMIT := [4, 5, 4, 5, 0, 3, 0, 3, 1, 4, 3, 1, 1, 1, 1, 3, 2, 2, 2, 2, 2, 2]
const AUGMENTS := ["도탄", "별의 폭발", "거대화", "별똥별", "", "강타", "", "질풍", "분신", "황금 반사", "유령 걸음", "당구왕", "약점 간파", "완벽한 일격", "불길",
	"연쇄 번개", "펑펑 폭죽", "갈래 돌진", "황금 욕심", "방패 깨기", "콤보 엔진", "생명 수확"]
## The burning path: one point a touch, and the same enemy burns again only after this long.
const FIRE_GAP := .8
## How long a burning path lasts (불꽃 질풍: BLAZE_LIFE).
const FIRE_LIFE := 2.2
## A burning path burns an enemy whose circle comes within FIRE_EDGE of the dash's path: a band a little wider than
## the hero's body (13 either side) that swept it, three times the old 5. effects.gd draws the burning floor exactly
## this wide and stands its flames on it.
const FIRE_EDGE := 15.0
## The wave's first-strike thunder (treasure) reaches this far from the struck enemy, times 1.5.
const ARC_REACH := 160.0
## 연쇄 번개 jumps to the nearest enemy whose edge is within BOLT_REACH. The bolt is drawn BOLT_W wide and also hits
## any other enemy it crosses (its circle within BOLT_W / 2 of the jump).
const BOLT_REACH := 170.0
const BOLT_W := 34.0
## 도탄: a wall bounce sends a shockwave. Radius by level; damage (level + 1) / 2.
const WALL_R := [0.0, 64.0, 74.0, 84.0, 94.0]
## 강타: the first enemy a dash strikes quakes. Radius by level, damage = level, and a shove.
const HAMMER_R := [0.0, 78.0, 92.0, 106.0]
const HAMMER_PUSH := 36.0
## 질풍: a gust where the dash sets off. Radius by level, a shove, damage 1 (2 at the top level).
const GUST_R := [0.0, 96.0, 116.0, 136.0]
const GUST_PUSH := 52.0
## 완벽한 일격: a perfect dash fires this many homing stars, each worth a dash hit.
const PERFECT_STARS := 4
## Fireworks: radius by level.
const POP_R := [0.0, 70.0, 88.0]
## Greed: gold and score on top, by level. Each level costs one heart of the bar.
const GREED_GOLD := .6
const GREED_SCORE := .3
## Combo engine: every this many combo fires level + 1 homing stars, each worth a dash hit.
const COMBO_STEP := 5
## Reaping: kills on one dash that give back a heart, by level.
const REAP_KILLS := [0, 5, 4]

## name, sprite, price in coins, line, power. Powers: 0 refill, 1 heart, 2 bank shot, 3 lightning,
## 4 landing stomp that shoves, 5 six hearts and a shockwave when hit, 6 a homing volley after a dash that missed,
## 7 more coins and a block pile on landing that stops shots, 8 a hit chills the foe, 9 a kick on landing,
## 10 the shell takes one blow a wave, 11 a punch that throws (into a wall it hurts), 12 an ink burst on the second hit,
## 13 one dash that comes back at once after a hit, 14 two hearts and each lost heart a dash more and a quicker charge.
## The line is what the shop shows, with the real numbers. Grades are in src/capsule.gd (POOL).
## Price 0 past the duck means capsule only (src/capsule.gd HEROES): a new way to play, not more power.
## New heroes go on the end, so a saved hero number never changes meaning.
const CAST := [
	["오리", "duck", 0, "벽에 튕길 때마다 다음 타격 +1 피해", 2],
	["곰돌이", "bear", 60, "적 30명마다 하트를 떨어뜨려요", 1],
	["비행기", "plane", 0, "한 발로 4번 맞히면 돌진이 다시 차올라요", 0],
	["블록 골렘", "robot", 0, "첫 타격 번개가 곁의 적 3명에게 1 피해", 3],
	["공룡", "dino", 0, "적을 맞히고 착지하면 쿵! 곁의 적 1 피해, 밀쳐요", 4],
	["코끼리", "elephant", 60, "하트 4칸, 맞으면 충격파로 곁의 적 1 피해", 5],
	["병정", "soldier", 0, "적을 못 맞힌 돌진이 끝나면 유도탄 1발", 6],
	["덤프트럭", "truck", 100, "착지하면 탄환 3발 막는 블록, 코인 +25%", 7],
	["펭귄", "penguin", 80, "맞힌 적을 0.8초 얼려요", 8],
	["토끼", "bunny", 120, "착지하면 곁의 적 1명을 걷어차 1 피해", 9],
	["거북이", "turtle", 150, "웨이브마다 공격 1번을 등껍질이 막아요", 10],
	["캥거루", "kangaroo", 0, "맞힌 적을 날려요, 벽에 꽝 1 피해", 11],
	["문어", "octopus", 0, "한 돌진에 2명째 맞히면 먹물! 곁의 적 1 피해", 12],
	["흔들목마", "horse", 0, "돌진 1회, 2명 맞히고 착지하면 바로 다시 차요", 13],
	["마트료시카", "matryoshka", 0, "하트 2칸, 잃은 하트마다 돌진 +1, 충전 15% 빨라요", 14]]
## The penguin's chill: how long a struck foe stands frozen (no steps, no attack). Bosses only wait.
const CHILL := .8
## The bunny's kick on landing: reach and damage.
const KICK_R := 110.0
const KICK_HIT := 1
## The kangaroo's punch: how far a struck foe flies, and the damage if it would fly into a wall.
const PUNCH_PUSH := 56.0
const PUNCH_WALL := 1
## The octopus's ink on the second hit of a dash: reach, damage, how much later the foes attack. It was the third,
## which the octopus seldom reached early: the weakest hero in every balance batch (night-balance.md).
const INK_AT := 2
const INK_R := 90.0
const INK_HIT := 1
const INK_WAIT := .6
## The rocking horse's dash comes back at once after a dash that struck this many. With 1 it was never caught
## (1.3 deaths to wave 20 against 7 to 23 for the others, tests/balance.tscn seeds 1-4).
const ROCK_HITS := 2
## A higher grade (capsule.gd POOL: 레어, 에픽, 전설) is also stronger, by a measured step: this share off the charge
## time and off the skill gauge. 레어 has none, so the duck and the rule logs keep their numbers.
## Hearts on top: the one lever the replay bot shows clearly (charge and gauge alone moved nothing, night-heroes2.md).
## 전설 had 2 and reached its first death about twice as late as 레어 (night-balance.md); the user cut it to 1.
const GRADE_HEARTS := [0, 1, 1]
const GRADE_QUICK := [0.0, .08, .15]
const GRADE_SKILL := [0.0, .1, .2]
## The nesting doll: hearts, and for each heart lost a dash more and this much off the charge, up to DOLL_LAYERS.
const DOLL_HEARTS := 2
const DOLL_LAYERS := 2
const DOLL_QUICK := .15
## The bear drops a heart every this many kills. It was 20, which kept the bear alive through almost any run.
const BEAR_EVERY := 30
## How many foes the golem's first-hit lightning jumps to. 2 left the golem behind the other heroes.
const ZAP_COUNT := 3
## The dinosaur's stomp: reach, how far it throws foes back and how much later they attack.
const STOMP_R := 60.0
const STOMP_PUSH := 44.0
const STOMP_WAIT := 0.0
## The elephant's shockwave when it loses a heart: reach and damage. It also wipes enemy shots in reach.
const TRUNK_R := 115.0
const TRUNK_HIT := 1
## The soldier's homing shots after a dash that hit no one.
const VOLLEY := 1
## The dump truck's block pile: blocks (one per stopped shot), seconds it stays, reach, how many at once.
const PILE_BLOCKS := 3
const PILE_STAY := 6.0
const PILE_R := 36.0
const PILE_MAX := 2
## Each hero's own skill, in CAST order: name, what the shop and home say, gauge points it needs.
## Every dash hit fills 1 point and a knock-out 1 more. Full, the button by the field fires it once.
## The duck and the plane arm it instead: their next dash carries it.
const SKILLS := [
	["물보라", "벽에 튕길 때마다 물보라 2 피해", 12],
	["모아 쿵", "곁의 적을 당겨 쿵! 2 피해", 14],
	["폭격 비행", "돌진 +1, 다음 돌진 길에 폭탄 2 피해", 14],
	["번개 사슬", "번개가 적 6명을 타고 2 피해", 14],
	["대지 쿵", "넓게 쿵! 곁의 적 2 피해, 밀쳐요", 14],
	["물줄기", "물줄기로 한 줄 2 피해, 탄환도 지워요", 14],
	["일제 사격", "유도탄 12발, 적 6명에게 2발", 12],
	["와르르", "곁의 적에게 블록 2 피해, 큰 블록 더미", 14],
	["눈보라", "곁의 적 2 피해, 2.5초 얼려요", 14],
	["깡충깡충", "다음 돌진에 맞힌 적마다 돌진 +1", 12],
	["등껍질", "5초 동안 탄환을 막고 끝나면 곁의 적 2 피해", 14],
	["원투 펀치", "앞쪽 부채꼴 3 피해, 멀리 날려요", 14],
	["먹물 대포", "먹물 8방향, 맞은 적 2 피해", 12],
	["회전목마", "6초 동안 목마 3마리가 돌며 1 피해", 16],
	["인형 셋", "가장 튼튼한 적 3명에게 3 피해", 16]]
## Each skill's colour on the field and on its button.
const SKILL_INK := ["#7fd0ff", "#ffb35c", "#ff8f7e", "#8fb8ff", "#9fe36b", "#5fc4ff", "#ff7a6b", "#ffd45c",
	"#bfeaff", "#ffb8d0", "#8ed98a", "#ffa25c", "#c99cff", "#ffd88a", "#ff9a8a"]
## Skill numbers. Splash: reach and damage per wall bounce.
const SPLASH_R := 90.0
const SPLASH_HIT := 2
## The bear's pull: reach, where the foes end up, the slam's reach, delay and damage.
const HUG_R := 190.0
const HUG_STOP := 46.0
const HUG_SLAM_R := 95.0
const HUG_WAIT := .32
const HUG_HIT := 2
## The plane's bombs: one every this far along the dash, fuse, reach, damage.
const BOMB_GAP := 46.0
const BOMB_FUSE := .35
const BOMB_R := 46.0
const BOMB_HIT := 2
## The golem's chain: first reach from the hero, reach between foes, foes, damage.
const CHAIN_FIRST := 230.0
const CHAIN_HOP := 170.0
const CHAIN_FOES := 6
const CHAIN_HIT := 2
## The dino's big stomp: reach, damage, throw, wait.
const QUAKE_R := 150.0
const QUAKE_HIT := 2
const QUAKE_PUSH := 80.0
const QUAKE_WAIT := .8
## The elephant's water jet: length, half width, damage, throw.
const JET_LONG := 340.0
const JET_HALF := 38.0
const JET_HIT := 2
const JET_PUSH := 70.0
## The soldier's volley.
const SALVO := 12
## The truck's rain of blocks: reach, how many foes, damage, the big pile's blocks and seconds.
const RAIN_R := 170.0
const RAIN_FOES := 8
const RAIN_HIT := 2
const RAIN_PILE := 4
const RAIN_STAY := 8.0
## The penguin's blizzard: reach, damage, how long the foes stay frozen.
const SNOW_R := 150.0
const SNOW_HIT := 2
const SNOW_CHILL := 2.5
## The turtle's shell: seconds it holds, reach that stops shots, the burst at its end.
const SHELL_TIME := 5.0
const SHELL_R := 64.0
const SHELL_BURST_R := 120.0
const SHELL_HIT := 2
## The kangaroo's punch: reach, half the fan's opening, damage, throw.
const FAN_LONG := 200.0
const FAN_HALF := .62
const FAN_HIT := 3
const FAN_PUSH := 95.0
## The octopus's ink shots: how many, each one's damage, speed.
const INK_SHOTS := 8
const INK_SHOT_HIT := 2
const INK_SPEED := 330.0
## The carousel: seconds, ponies, how far out, how fast they turn, damage, and how soon the same foe is hit again.
const RIDE_TIME := 6.0
const RIDE_PONIES := 3
const RIDE_R := 74.0
const RIDE_TURN := 4.2
const RIDE_HIT := 1
const RIDE_GAP := .5
## The nesting doll's three dolls: how many, damage, flight time.
const DOLLS := 3
const DOLL_HIT := 3
const DOLL_FLY := .4
## The golden teeth: how long it stays, how fast it runs, what it pays.
const GOLD_STAY := 7.0
const GOLD_SPEED := 92.0
const GOLD_PRIZE := 12

const FOE_ART := ["", "sword", "archer", "heavy", "boss_mage", "lancer", "guard", "bomber", "alchemist", "crossbow", "priest", "powder", "twin", "spike", "tincan"]
## Toy names. Types keep their old numbers so saves, logs and rules do not move. See 몬스터_기획.md.
## The big jack-in-the-box of waves 8, 18 and 28 is drawn as the card king. Its rule is the same.
const CARD_KING := "카드 킹"
const FOE_NAMES := ["", "딱딱이", "카드 병정", "북치는 원숭이", "장난감 상자"]
## name, colour, seconds between attacks
const KINDS := {
	5: ["꼬마 기차", "#ff9756", 2.8],
	6: ["집게 로봇", "#9eccff", 2.9],
	7: ["스프링 개구리", "#ff686d", 3.4],
	8: ["고무 악어", "#d796ff", 4.0],
	9: ["깜짝 상자", "#ffdf65", 3.7],
	10: ["오르골", "#deb6ff", 3.8],
	11: ["풍선 복어", "#ffc77c", 3.3],
	12: ["요요", "#ffdb82", 3.7],
	13: ["팽이", "#c5ef8a", 3.9],
	14: ["깡통", "#a9c4e8", 3.6]}
## One line shown under the name on the wave a kind first comes in.
const KIND_TIPS := {
	5: "줄을 긋고 나서 달려와요", 6: "앞은 막혀요. 등을 노려요", 7: "표시한 곳에 뛰어내려요. 적도 다쳐요",
	8: "물웅덩이에 서 있으면 다쳐요", 9: "다섯 발을 연달아 쏴요", 10: "곁의 적을 지켜요. 먼저 깨요",
	11: "터지면 곁의 적도 다쳐요", 12: "둘을 한 번에 맞혀야 해요", 13: "한 번 튕겨 멈춘 뒤에 맞아요",
	14: "뚜껑이 갔다가 돌아와요"}
const INTRO := {2: 6, 3: 11, 4: 5, 6: 10, 7: 13, 8: 12, 9: 8, 11: 7, 12: 9, 14: 14}
const APPROACH := [0, 52, 5, 43, 24, 18, 36, 8, 6, 4, 5, 42, 0, 34, 16]
const STRAFE := [0, 9, 26, 11, 9, 14, 14, 17, 12, 30, 14, 15, 18, 14, 22]
const MELEE := [0, 78, 0, 86, 0, 0, 92, 0, 0, 0, 0, 78, 0, 78, 0]

## Boss moves. Each boss turns through its list; a rage adds the last one.
const KING_PLANS := ["volley", "volley", "charge"]
const BOX_PLANS := ["spread", "bomb", "spit", "ring"]
const CARD_PLANS := ["spread", "fan", "row", "whirl"]
const TRAIN_PLANS := ["rush", "loop"]
## The king's charge, and the ring the wall sends back from wave 25.
const KING_RUSH := 560.0
const KING_RING_FROM := 25
## The big train's track: legs of a run, how long the track stays, and how near counts as standing on it.
const LOOP_LEGS := 3
const TRACK_LIFE := 3.2
## The hero's middle within TRACK_W of the laid line hurts. art.gd track_art draws the rails 2 x TRACK_W wide.
const TRACK_W := 24.0
## Traps on the floor: each counts down in the open, then goes off once.
const SPIT_R := 34.0
const RING_R := 30.0
const ROW_R := 21.0
const HOP_R := 66.0
## The tin can's lid flies this far, then comes home a little faster.
const LID_SPEED := 285.0
const LID_REACH := 250.0
## The second big one on mini boss waves from wave 13: frog, frog, card king, train, then round again.
const PARTNERS := [7, 7, 9, 5]
## Who leads a boss wave. Each run deals its own order from its deal (boss_kind): every kind once before any comes
## back, never the same twice in a row. The first boss comes from the gentle ones, some only from a later wave.
const BOSS_KINDS := ["king", "box", "card", "train", "top", "drum", "music", "croc"]
const BOSS_EASY := ["king", "box", "card", "drum"]
const BOSS_FROM := {"train": 10, "top": 10, "croc": 10, "music": 15}
## The mini boss of waves 3, 8, 13 and so on, dealt the same way (mini_kind), and its enemy type.
const MINI_KINDS := ["train", "card", "frog", "crab", "can", "puffer"]
const MINI_EASY := ["train", "crab", "puffer"]
const MINI_FROM := {"card": 8, "frog": 8, "can": 8}
const MINI_TYPES := {"train": 5, "card": 9, "frog": 7, "crab": 6, "can": 14, "puffer": 11}
## The new boss and mini boss kinds (combat.gd _form_step). They fight on an old enemy type, which keeps its rules
## of being hit (the crab's front shield, the music box guarding its friends), and stand in its sheet in their own
## colour and size until their own sheet is in art/foes (art.gd form_sheet).
## [name, enemy type, stand-in sheet, tint, own sheet, moves: the last one only once angry]
const FORMS := {
	"top": ["팽이 대왕", 1, "top", "#ffc27a", "top_king", ["spin", "bounce", "storm"]],
	"drum": ["북 대장", 3, "monkey", "#ff9c8a", "monkey_drum", ["beat", "quake", "march"]],
	"music": ["오르골 여왕", 10, "musicbox", "#f2b8ff", "musicbox_queen", ["spiral", "lullaby", "duet"]],
	"croc": ["악어 대장", 8, "croc", "#9cf0c0", "croc_captain", ["puddle", "chomp", "flood"]],
	"crab": ["큰 집게 로봇", 6, "crab", "#ffb0a0", "crab_giant", ["pinch", "scuttle", "snap"]],
	"can": ["큰 깡통", 14, "tincan", "#ffe28a", "tincan_giant", ["lids", "roll", "lids5"]],
	"puffer": ["큰 풍선 복어", 11, "balloon", "#b8d8ff", "balloon_giant", ["puff", "bump", "burst"]]}
## What the boss bar says each move is.
const FORM_MOVES := {"spin": "회전", "bounce": "튕기기", "storm": "튕기기", "beat": "북소리", "quake": "충격파", "march": "행진",
	"spiral": "소용돌이", "lullaby": "자장가", "duet": "소용돌이", "puddle": "물웅덩이", "chomp": "돌진", "flood": "물웅덩이",
	"pinch": "집게", "scuttle": "옆걸음", "snap": "집게", "lids": "뚜껑", "roll": "구르기", "lids5": "뚜껑", "puff": "가시", "bump": "들이받기", "burst": "가시"}
## From this wave crowns come in five kinds.
const ELITE_MORE := 18


class Pt:
	var x := 0.0
	var y := 0.0

	func _init(a := 0.0, b := 0.0) -> void:
		x = a
		y = b


class Aim extends Pt:
	var dx := 0.0
	var dy := 0.0
	var left := 0.0


## A dump truck block pile. n blocks left, t seconds left, age since it fell.
class Pile extends Pt:
	var n := 0
	var t := 0.0
	var age := 0.0


## A hero skill's blast waiting to go off: a plane bomb, a falling block or the bear's slam. n 0 only draws.
class Bomb extends Pt:
	var kind := ""
	var t := 0.0
	var fuse := 0.0
	var r := 0.0
	var n := 0
	## A lightning link runs from here to this point. A nesting doll flies from this point.
	var to: Pt
	## The foe a nesting doll flies at: it lands on that foe wherever it went.
	var foe: Foe


class Timed extends Pt:
	var t := 0.0
	## What a ring on the ground says when it costs the last heart. Empty is the drum monkey's.
	var why := ""


## A boss mark on the floor. pop and spit are circles of radius r; lane runs to bx, by and r is its half width.
## It goes off once when t reaches 0. spit leaves a teeth behind, and friends also hurts enemies.
class Trap extends Pt:
	var kind := "pop"
	var t := 1.0
	var span := 1.0
	var r := 30.0
	var bx := 0.0
	var by := 0.0
	var why := ""
	var col := "#ff8a3c"
	var friends := false


## Track laid by the big train, or the embers of a fire elite. It hurts to stand within w of it once armed.
class Track extends Pt:
	var bx := 0.0
	var by := 0.0
	var t := 3.2
	var w := 24.0
	var arm := 0.0
	var why := ""
	var ember := false


## The drum monkey's shockwave reaches this far, at this speed, and hurts within this band of its edge.
const QUAKE_REACH := 150.0
const QUAKE_SPEED := 300.0
const QUAKE_BAND := 13.0


class Foe extends Pt:
	var type := 1
	var mini := false
	var guard := false
	var t := 0.0
	var h := 1
	var full := 1
	var r := 19.0
	var cd := 2.0
	var angle := 0.0
	var stride := 0.0
	var side := 1
	var twin: Foe
	var leader := false
	var blink := 0.0
	var pop := 0.0
	## Only for the picture: when it last let go, and how far it has fallen over.
	var struck := -9.0
	var fallen := -1.0
	var enter := 0.0
	var kick: Pt
	var swing := false
	var aim: Aim
	var rush: Aim
	var rounds := 0
	var dazed := 0.0
	## Frozen by the penguin for this many more seconds: no steps and no attack.
	var chill := 0.0
	## A hero skill throws it back: speed now, and how long the slide lasts.
	var slide: Pt
	var slide_t := 0.0
	## A top that has been knocked still. It fights on as a plain enemy but keeps its own picture.
	var dizzy := false
	var second := false
	var bomb := false
	var volley: Timed
	var warp := false
	var leap: Timed
	var turning := false
	var turn := 0.0
	var turn_wait := 0.0
	var fan_set := false
	var fan := 0.0
	## The guard boss below half life: a faster shield, ground slams and a dizzy spell after each.
	var rage := false
	var slam: Timed
	var slam_wait := 0.0
	## The toy box boss below half life throws a second bomb here, behind the player.
	var echo: Pt
	## A golden wind-up teeth runs from the player and slips away when this runs out.
	var gold := false
	var flee := 0.0
	## A crowned elite: twice the life and 2 G more when it falls.
	var elite := false
	## Which elite: 0 gold crown, 1 fast (blue crown, walks half again as fast),
	## 2 tough (purple crown, a shell that shrugs off the first hit).
	var rank := 0
	var shell := false
	## When the burning path last hurt it, on the field clock.
	var burnt := -9.0
	## When an elite arrived, for the crown that pops up over it.
	var born := -9.0
	## Bosses: how many moves so far, the move it is winding up, legs left on a track run, the heading of the last leg,
	## and the stretch of track it is laying now.
	var turns := 0
	var plan := ""
	var legs := 0
	var heading := 0.0
	var lay: Track
	## A card king or big train that leads a boss wave: boss life, and the wave ends when it falls.
	var lord := false
	## One of the new boss and mini boss kinds (FORMS), or "". Its warned lanes: a list of [from, to] points.
	var form := ""
	var marks: Array = []

	func copy() -> Foe:
		var o := Foe.new(x, y)
		for key in ["type", "mini", "guard", "t", "h", "full", "r", "cd", "angle", "stride", "side", "blink", "kick", "bomb", "gold", "elite", "rank", "shell", "form"]:
			o.set(key, get(key))
		return o


class Shot extends Pt:
	var vx := 0.0
	var vy := 0.0
	var owner: Foe
	var own := false
	var target: Foe
	var magic := false
	## A homing star's damage.
	var power := 1
	## The octopus's ink: flies straight and costs power.
	var ink := false
	var dead := false
	## The tin can's lid: how far it still flies out, then it turns for home.
	var back := 0.0
	var home := false


class Fx extends Pt:
	var kind := "dot"
	var vx := 0.0
	var vy := 0.0
	var t := .4
	var col := "#ffffff"
	var r := 0.0
	var amount := 0.0
	var to: Pt
	var sheet := 0
	var size := 0.0


class Trail extends Pt:
	var t := .24
	var index := 0


class Item extends Pt:
	var value := 0
	var wave := 0
	var born := 0
	var at := 0.0
	var ox := 0.0
	var oy := 0.0


class Gem extends Pt:
	var v := .25
	var ox := 0.0
	var oy := 0.0
	var at := 0.0
	var span := .2
	var lift := 12.0
	var style := 0


class Pull:
	var g: Gem
	var start := 0.0
	var span := .1


class Pool extends Pt:
	var t := 0.0
	var tick := 0.0


class Portal extends Pt:
	var type := 1
	var mini := false
	var t := 0.0
	## Spat out or split off: never crowned by chance. A crown of this rank when 0 or more.
	var plain := false
	var crown := -1
	var lord := false
	var form := ""


## A round pillar, or a square one when hw and hh are set. Doors use it too.
class Rock extends Pt:
	var hw := 0.0
	var hh := 0.0
	var r := 0.0
	var barrier := false


class Edge extends Pt:
	var u := 0.0
	var v := 0.0
	var nx := 0.0
	var ny := 0.0
	var l := 0.0


class Near:
	var nx := 0.0
	var ny := 0.0
	var gap := 0.0
	var n := 0


## Where a dash goes on after a contact.
class Step:
	var x := 0.0
	var y := 0.0
	var left := 0.0
	var warped := false
	var ric := false
	var banks := 0
	var near: Near
	## Foes a fever dash is passing through on this straight run, so it does not strike them again at once.
	var through: Array = []


class Seg:
	var a: Pt
	var b: Pt
	var d := 0.0
	var ric := false
	var kind := ""
	var foe: Foe
	var rock: Rock
	var energy := 0.0
	var banks := 0
	var nx := 0.0
	var ny := 0.0
	var exit: Pt
	var pinned := false
	var bounced := false
	var wall := false
	var tail := false
	var next: Step


class Dash:
	var history: Array[Seg] = []
	var crossed: Array[Shot] = []
	var path: Array[Seg] = []
	var hit := {}
	var kos := 0
	## Crowned elites knocked out on this dash, of any kind.
	var crowned := 0
	var ric := false
	var bank_kill := false
	var steps := 0
	var contacts := 0
	var pos := 0.0
	var fired := false
	## Homing stars sent on this dash, and whether the split shards have flown.
	var stars := 0
	var split := false


class Clone extends Pt:
	var seg: Seg
	var pos := 0.0
	var steps := 0
	var hit := {}
	var warped := false


class Fire:
	var segs: Array[Seg] = []
	var t := 2.2
	## The whole time it burns, so the flames know how far along they are.
	var life := 2.2
	var hit := {}
	var flames: Array = []
	var planted := false


class Barrier:
	var owner: Foe
	var parts: Array[Rock] = []
	var t := 1.0
	var up := false


class Corpse:
	var e: Foe
	var vx := 0.0
	var vy := 0.0
	var age := 0.0
	var life := .27
	var spin := 0.0


class Act extends Pt:
	var kind := ""
	var age := 0.0
	var life := .2
	var seed := 0
	var a := 0.0
	var r := 0.0
	var col := ""
	var size := 1.0
	var n := 0
	var dead := false


class Pop extends Pt:
	var life := .44
	var n := 1
	var col := ""
	var angle := 0.0
	var badge: Pt


class Drag:
	var a: Pt
	var b: Pt
	var id := 0
	var t := 0.0
	var step := 0
	var trace: Array = []
	## The aim line's angle as it eases after the finger, NAN until the pull is long enough (combat.gd aim_follow).
	var turn := NAN
	## Easy aim: the enemy the leaning line hits first, marked on the field.
	var lock: Foe
	## The finger has been CANCEL_R or more from where it came down, so coming back inside means giving the aim up.
	var out := false


class Hit:
	var x := 0.0
	var y := 0.0
	var w := 0.0
	var h := 0.0
	var go: Callable
	var kind := "normal"
	var row := 0
	## False for a strip that only catches taps outside a popup: it never grows into the popup (combat.gd inside).
	var reach := true


var pen: Pen
var online := preload("res://src/online.gd").new()
## Diamond packs and rewarded ads. Both stay off outside the Android build.
var store := preload("res://src/store.gd").new()
var ads := preload("res://src/ads.gd").new()
## Tests point these at their own files.
var save_path := "user://save.json"
var board_path := "user://board.json"

# Settings and what the player owns
var sound := true
var music := true
## Phone buzzes, also off while sound is off. Saves made before it had the switch read as on.
var vibe := true
## 화면 흔들림 off in the settings: no screen shake or camera push. Saved as "shake" (old saves: on).
var calm_view := false
## Aim sensitivity from the settings, an index into SENSE. Saved as "sense"; a save without it gets SENSE_DEFAULT.
var sense := SENSE_DEFAULT
## Easy aim: while aiming, the line leans toward the enemies near it. Saved as "easy", off unless turned on.
var easy := false
## Per step: name, pull length for full power, and seconds the aim line takes to catch up with the finger.
## High is the feel before 12-19: full power at 100 and the line glued to the finger.
const SENSE := [["낮게", 145.0, .09], ["보통", 120.0, .05], ["높게", 100.0, 0.0]]
const SENSE_DEFAULT := 1
## Easy aim leans only toward lines this close to the finger's, and never faster than EASY_FOLLOW.
const EASY_CONE := 10 * PI / 180
const EASY_FOLLOW := .08


## A pull shorter than this, from where the finger came down, is no dash: letting go inside gives the aim up. About
## 3 mm of finger travel (19 CSS px on a 360 x 640 phone, 22 on a 390 x 844 one); it was 10, about 1.3 mm, which a
## finger lifting off rolls past by itself. While the finger is away the field marks the spot (main.gd _cancel_mark).
const CANCEL_R := 24.0


## Pull length for a full-power dash.
func full_pull() -> float:
	return SENSE[sense][1]

## Coins. The save keeps the old name "bank", so old saves read the same.
var bank := 0
## Diamonds, saved as "dia". Old saves have none.
var dia := 0
## Play purchases already granted (short token hashes) and the one-time packs owned, saved as "paid" and "bought".
var paid: Array = []
var bought: Array = []
## This run's coins were doubled by a rewarded ad.
var doubled := false
## Money as a ledger, saved as "ledger": for coins ("bank"), diamonds ("dia") and each hero's shards ("shard.<id>"),
## what each device has gained and spent in total, {"in": {device: total}, "out": {device: total}}. Totals only grow,
## so a cloud merge keeps each device's larger total and spending on one phone never comes back from another's save.
var ledger := {}
## The balances the ledger already counts. Each save adds the change since then to this device's totals.
var _counted := {}
## This device's ledger id, kept outside the save in DEVICE_FILE so two devices never share one. Tests set it.
var device := ""
const DEVICE_FILE := "user://device.txt"
## How this player came in: "" before the first title tap, "guest" for this device's own save.
## Saves from before the title screen count as guest. Runs started, for the profile.
var account := ""
var plays := 0
## The title screen shows once per app start. Tests start on the lobby.
var show_title := true
## The story before the first run (src/intro.gd) has been seen. A save from before the story has no "intro" and counts
## as seen, so an existing player never gets it by itself.
var intro_seen := false
## Capsule draws in a row with no hero, all draws ever, the last day attendance paid,
## the highest boss wave whose first clear paid diamonds, and diamonds this run.
var pity := 0
## Capsule draws in a row with no 전설 (capsule.legend in the save).
var legend_pity := 0
var draws := 0
var attend_day := 0
## Stamps ever put on the attendance board (board.gd STAMP_GIFTS), and the last day the board opened by itself.
## Saves from before the board have none; their attend_day still says whether today was paid.
var stamp_count := 0
var stamp_seen := 0
## The 30-day pass (board.gd pass_add): the local day it stops paying, and the last day its diamonds were taken (or the
## day before it began).
## Saved as "pass_end" and "pass_day" once bought; older saves have none and read 0, no pass.
var pass_end := 0
var pass_day := 0
## Diamonds for ads from the lobby (board.gd ad_dia_pay): the day of the last one and how many were paid that day.
## Saves from before have neither, which reads as none today.
var ad_dia_day := 0
var ad_dia_n := 0
## The first run (screens.gd tutor_*): 0 before the first run has ended, when the lobby menus are locked and the run
## is guided; 1 once it ended or the guide was skipped, until the lobby has shown the menus opening; 2 after that.
## A fresh install starts at 0. A save from before this, with any run in it, is 2.
var tutor := 2
## Sign-in gift (SIGNIN_DIA): a short hash of each account that has had it. Kept in the save, so it follows the
## account through the cloud; a merge keeps both sides' lists.
const SIGNIN_DIA := 30
var signin_paid: Array = []
## The guest sign-in nudge: times shown, and the runs started and the day at the last showing.
var nudge := {"n": 0, "plays": 0, "day": 0}
## When the sign-in gift was paid this session, for its note in the lobby.
var signin_at := -99.0
var boss_paid := 0
var run_dia := 0
const MISSION_DIA := 5
const BOSS_DIA := 10
## The workshop (공방): account-wide talents bought with coins, a small step each level.
## id, name, what one level gives (%d is the total), price of each level.
## Nothing bought keeps every rule exactly as it was. Hearts, dashes and charge speed grow only here: run cards add
## ways to attack. Prices climb so the top levels take many runs. New talents go on the end (saves keep ids).
const TALENTS := [["heart", "하트", "최대 하트 +%d", [320, 960, 2400, 5120]],
	["charge", "충전", "충전 시간 -%d%%", [100, 210, 350, 540, 800, 1150, 1600, 2240]],
	["xp", "경험치", "경험치 +%d%%", [60, 140, 260, 400, 580]],
	["coin", "코인", "코인 +%d%%", [50, 110, 210, 340, 500]],
	["reroll", "다시 뽑기", "다시 뽑기 +%d번", [190, 510]],
	["reach", "자석", "줍는 범위 +%d%%", [80, 190, 350]],
	["dash", "돌진", "돌진 +%d회", [1440, 4800]]]
## What each level shows: hearts, percent, percent, percent, rerolls, percent, dashes.
const TALENT_STEP := [1, 3, 4, 4, 1, 10, 1]
const TALENT_CHARGE := .03
const TALENT_XP := .04
const TALENT_COIN := .04
## Every coin picked up in a fight is worth this much (12-20: runs paid too fast for the workshop and hero levels).
const COIN_RATE := .75
## The rate this game pays at; tests set 1 to check each coin rule on its own.
var coin_rate := COIN_RATE
## About a tenth of the plain pickup range (width 13 + GEM_REACH 22) a level.
const TALENT_REACH := 3.5
var talents: Array = [0, 0, 0, 0, 0, 0, 0]
## Treasures (src/treasure.gd): copies held by index, the ones worn, the draw's pity and count, and star gifts taken.
const Treasure := preload("res://src/treasure.gd")
const Capsule := preload("res://src/capsule.gd")
var tre_have: Array = []
var tre_on: Array = []
var tre_pity := 0
var tre_draws := 0
var tre_gifts: Array = []
## This run's worn treasures: index -> level, read once at the start. Empty leaves every rule as it was.
var tre_lv := {}
var owned: Array = [0]
var hero := 0
var best := 0
var high := 0
var stored := true
var gear_aug := -1
## Today's challenge: which day it was, the best score that day and whether the prize was paid.
var daily_day := -1
var daily_best := 0
var daily_paid := false
## Days in a row the challenge was cleared, and the last day it was.
var daily_streak := 0
var daily_last_win := 0
## Lifetime counts for achievements, and the achievements already paid.
var life_kills := 0
var life_bosses := 0
var life_dodges := 0
var life_elites := 0
## Dashes that took two or more elites, and things bought from the merchant, over all runs.
var life_sweeps := 0
var life_buys := 0
## Today's three missions: which day, how far each has got, and which have paid.
var mission_day := 0
var mission_got: Array = [0, 0, 0]
var mission_paid: Array = [false, false, false]
## id, short name, goal. Combo and wave count the best reached, the rest add up over the day.
const MISSIONS := [["kills", "처치", 120, "적 120마리 쓰러뜨리기"], ["elites", "엘리트", 3, "왕관 쓴 엘리트 3마리"],
	["combo", "콤보", 8, "한 번에 8콤보"], ["wave", "웨이브", 10, "웨이브 10까지 가기"],
	["dodges", "회피", 3, "아슬아슬 피하기 3번"], ["chests", "상자", 2, "보물 상자 2번 열기"], ["bosses", "보스", 1, "보스 쓰러뜨리기"]]
const MISSION_GOLD := 20
## Finishing all three on one day pays this on top.
const MISSION_ALL := 30
var life_chests := 0
## The most augment pairs held at once in any run.
var best_pairs := 0
## The furthest wave each hero has reached.
var hero_best: Array = per_hero(0)
const HERO_GOAL := 10
const HERO_PRIZE := 30
## Hero mastery: each hero's own XP from its finished runs, levels 1 to 10. Saved as "mastery", keyed by the
## hero's sprite id. Each level pays a small gift once; 5 and 10 grow the hero's own skill a little instead.
## No XP keeps every rule exactly as it was. Nothing here draws from rnd.
## The total XP each level starts at: level 1 at 0, level 10 at the last.
const MASTERY_NEED := [0, 60, 150, 280, 450, 670, 950, 1300, 1730, 2250]
## XP for each wave reached, one for this many kills, and for each star goal reached in the run.
const MASTERY_WAVE := 10
const MASTERY_KILLS := 10
const MASTERY_STAR := 5
## Gifts by the level reached: coins, diamonds. 5 and 10 give the skill boost.
## Levels are paid with shards and coins now, so a level gives no coins back; diamonds come at 4, 8, 12, 16 and 20.
const MASTERY_COINS := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
const MASTERY_DIA := [0, 0, 0, 0, 5, 0, 0, 0, 10, 0, 0, 0, 10, 0, 0, 0, 15, 0, 0, 0, 20]
const MASTERY_UP := [5, 10]
## Hero levels with shards. The mastery XP above only reads old saves now: their level is kept, and the XP past it
## turns into shards (one per RUN_SHARD_XP). A run gives its hero shards from that same XP formula; the capsule gives
## shards of the hero it draws. A level costs LEVEL_SHARDS[lv] shards and LEVEL_COIN coins a shard, tapped in the shop.
## What a level gives: the skill boost at 5 and 10 (the only fight power, as before), diamonds at 4, 8, 12, 16, 20,
## and coins in that hero's runs +1% a level past 1 (+19% at 20). Score is not coins, so the ranking only sees 5 and 10.
const LEVEL_MAX := 20
const LEVEL_SHARDS := [0, 5, 8, 12, 16, 20, 25, 30, 36, 42, 50, 60, 70, 80, 90, 100, 115, 130, 145, 160]
const LEVEL_COIN := 3
const LEVEL_COIN_UP := .01
const RUN_SHARD_XP := 12
## Once a hero is at the top level each of its shards turns into this many coins.
const SHARD_COIN := 5
## A tap right after a level-up is ignored, so a double tap pays once.
const LEVEL_GUARD := .35
## What the boosts at level 5 and 10 do, by hero (CAST order). The numbers live in the skill functions below.
const MASTERY_SKILL := [["벽에 튕기면 타격 +1 피해 더", "벽에 튕기면 타격 +2 피해 더"],
	["적 27명마다 하트", "적 24명마다 하트"],
	["3번 맞히면 돌진 +1", "3번, 6번 맞히면 돌진 +1"],
	["번개 범위 +15%", "번개가 적 4명에게"],
	["쿵 범위 +15%", "쿵 범위 +30%"],
	["충격파 범위 +15%", "충격파 피해 +1"],
	["유도탄 2발", "유도탄 3발"],
	["블록 4개", "블록이 8초 남아요"],
	["얼림 +0.3초", "얼림 +0.6초"],
	["발차기 범위 +15%", "발차기 2명"],
	["막으면 곁의 적 1 피해", "웨이브마다 2번 막아요"],
	["날리기 +20%", "벽에 꽝 2 피해"],
	["먹물 범위 +15%", "먹물 피해 +1"],
	["충전 0.05초 빨라요", "충전 0.1초 빨라요"],
	["인형마다 충전 18% 빨라요", "인형마다 충전 21% 빨라요"]]
var mastery: Array = per_hero(0)
## Each hero's level (1 to LEVEL_MAX) and the shards it holds. Saved as "hero_lv" and "shards", keyed by sprite id.
var hero_lv: Array = per_hero(1)
var hero_shards: Array = per_hero(0)


## One value for each hero, in CAST order.
static func per_hero(v: Variant) -> Array:
	var out := []
	out.resize(CAST.size())
	out.fill(v)
	return out
## The last level-up in the shop: hero, the level reached, diamonds it gave, when.
var level_pop: Dictionary = {}
## This run's shards once it ended: hero, shards gained, shards before and after, coins from shards past the top
## level, diamonds (none now), when the result showed it.
var run_mastery: Dictionary = {}
## First-time hints (saved as "hints"): which ones were shown, and which workshop levels and shop items the player
## has already looked at, so the home buttons only get a dot for something new.
const HINT_IDS := ["boon", "rare", "evo", "treasure", "twist", "star", "work", "level"]
var hints_seen: Array = []
var work_seen: Array = []
var shop_seen: Array = []
## From this wave, every eighth ordinary enemy wears a crown.
const ELITE_FROM := 8
const FAST_ELITE := 1.5
const CROWN_POP := 1.1
const CROWN_INK := ["#ffd15c", "#4fc3ff", "#b07cff", "#6fdc6a", "#ff8a3c"]
## Elite tips stop once this many elites have fallen across all runs.
const ELITE_TIPS_UNTIL := 30
## What each elite does, told the first time it shows up in a run.
const ELITE_TIPS := [["금관 엘리트", "체력 두 배, 코인 더"], ["파란 왕관", "빨리 걸어요"], ["보라 왕관", "껍질이 첫 타격을 막아요"],
	["초록 왕관", "쓰러지면 둘로 나뉘어요"], ["주황 왕관", "쓰러진 자리에 불씨가 남아요"]]
## Two or more elites on one dash pay this much gold each.
const CROWN_SWEEP := 6
const ELITE_EVERY := 8
## Shield break is hitting a shield right now, so the shield lets the blow through.
var breaking := false
var spawned := 0
var best_combo := 0
var daily_wins := 0
var feats_paid: Array = []
## Achievement steps claimed, by ladder id (board.gd LADDERS). Old saves start from feats_paid.
var feat_tier := {}
## Skills used and coins picked up in fights, over all runs. Counted from the build that added the ladders.
var life_skills := 0
var life_coins := 0
var trail_style := 0
var trails_owned: Array = [0]
## Chapters: five waves each, the fifth a boss. Each chapter has three goals and each goal reached is a star,
## kept per chapter as bits (1 the boss, 2 the boss without losing a heart, 4 the third goal). Saved as "stars".
## The first time a star lights it pays coins once. Nothing here touches the fight and nothing draws from rnd.
const CHAPTER_WAVES := 5
const CHAPTERS := 20
const STAR_GOLD := 20
## The third goal: odd chapters ask for one dash that hits this many, even ones for the chapter in this many
## seconds of fight time, by chapter (2, 4, 6 ...), the last one for every later even chapter.
const STAR_HITS := [3, 4, 5, 5, 6, 6]
const STAR_SECS := [120, 130, 150, 170]
const STAR_NOTE_TIME := 2.2
var stars: Array = []
## Goals reached in this run as [chapter, goal, new], the run time its chapter began (-1 when this run came in
## part way through it), and the star notes waiting to show.
var run_stars: Array = []
var chapter_from := -1.0
var star_notes: Array = []

# Clocks: ui_time always runs, clock stops while aiming, time only runs in the field
var ui_time := 0.0
var clock := 0.0
var time := 0.0

# The run
var mode := "home"
var room := 0
var hp := 5
var cap := 5
var score := 0
var kills := 0
var swipes := 0
var earned := 0
var run_time := 0.0
var record := 0
var run_kit := {}
var gold_part := 0.0
var revived := false
var demise: Dictionary = {}
var levels: Array = []
var perks: Array = []
var choices: Array = []
var xp := 0.0
var rank := 0
var stock := 0
var back := "play"
var first := true
var boss := false
## The boss order of this run, drawn at its start (combat.gd start). Below zero, before any run, the king and
## the toy box take turns as they always did.
## The same deal also orders the mini bosses, their partners and the arenas, so a revive or a pause keeps them all.
var boss_deal := -1
## The orders dealt so far, for the deal and rule they were dealt from (boss_kind, mini_kind).
var _dealt := {}
## When this wave began on the field clock, and how long the last boss wave took.
var wave_from := 0.0
var boss_took := 0.0
var spawn_left := 0
var spawn_count := 0
var spawn_timer := 0.0
var rest := 0.0
var resume_to := "play"

# The hero
var p := Pt.new(210, 607)
var drag: Drag
var dash: Dash
var ghost: Clone
var charges := 2
var refill := 0.0
var charge_pulse := 0.0
var phase := 0.0
var locked := 0.0
var burst := 0
var stun := 0.0
var inv := 0.0
var hp_time := 0.0
var shove: Dictionary = {}

# The field
var foes: Array[Foe] = []
var shots: Array[Shot] = []
var portals: Array[Portal] = []
var pools: Array[Pool] = []
var traps: Array[Trap] = []
var tracks: Array[Track] = []
## Rings that spread from the drum monkey's slam. r is the radius now.
var quakes: Array[Timed] = []
var piles: Array[Pile] = []
## Where the elephant was hurt, for a shockwave after the enemies have stepped.
var trunk: Pt
## The hero skill: gauge points, whether the next dash carries it, its blasts on the way, times used this run.
var gauge := 0.0
var armed := false
var bombs: Array[Bomb] = []
var skill_uses := 0
var skill_lit := -9.0
## Blows the turtle's shell can still take this wave, and how long its skill shell still holds.
var shell_left := 0
var shell_t := 0.0
## The rocking horse's carousel: how long it still turns, and when each foe may be hit by it again.
var ride_t := 0.0
var ride_next := {}
## The kangaroo's last punch fan, for the picture: angle, start and when.
var fan_fx := {}
## How far the armed plane has flown since its last bomb.
var bomb_run := 0.0
## The elephant's last jet, for the picture: angle, start and when.
var jet := {}
var items: Array[Item] = []
var gems: Array[Gem] = []
var pulls: Array[Pull] = []
var fires: Array[Fire] = []
var barrier: Barrier
var wall_delay := .8
var wall_row := 0
var field := 0
var edges: Array[Edge] = []
var rocks: Array[Rock] = []
var gates: Array[Rock] = []
var morph: Dictionary = {}

# Feedback
var fx: Array[Fx] = []
var trail: Array[Trail] = []
var pops: Array[Pop] = []
var acts: Array[Act] = []
var corpses: Array[Corpse] = []
var combo: Dictionary = {}
var stamp_time := 0.0
var pierce: Dictionary = {}
var prize: Dictionary = {}
## The total a finished combo earned, shown briefly where the combo bar was.
var combo_sum: Dictionary = {}
## Crowns knocked off fallen elites, flying for a moment.
var crowns: Array = []
## The most one combo earned this run.
var sum_best := 0
## This run's crowned elites and merchant buys, for the result screen.
var run_elites := 0
var run_buys := 0
## Today's missions finished during this run.
var run_missions := 0
## Elite kinds already explained in this run.
var elites_told: Array = []
## The best score before this run, so the result screen can tell a new record.
var high_before := 0
var cheered := false
## The result's card of the run's details (기록 보기) is open.
var result_more := false
## Free redraws of the augment cards left this run.
var rerolls := 0
const REROLLS := 1
const COMBO_SUM := 3
## The last dodge at the last moment, and how many this run.
var dodge_at := -9.0
var dodges := 0
const DODGE_SCORE := 40
## From this many kills in a row the field glows.
const BIG_COMBO := 10
## Fever: a combo of FEVER_AT starts it. For FEVER_TIME seconds of fight the hero takes no harm, dashes through
## foes (a shield still turns it), every point counts FEVER_SCORE times and dashes charge FEVER_CHARGE times as
## fast. The combo stops at FEVER_AT and holds there until the fever ends, then closes. Its clock stands still
## while aiming, like the field. Its pictures and sounds take nothing from rnd.
const FEVER_AT := 20
const FEVER_TIME := 5.5
## The last part of the fever, when its bar and the hero flicker.
const FEVER_WARN := 1.0
const FEVER_SCORE := 2.0
const FEVER_CHARGE := 2.0
## Score a fever pays as it starts, times the wave.
const FEVER_BONUS := 500
## What a foe the dash passes through takes off the rest of the dash (bouncing off one takes .10).
const FEVER_DRAG := .05
## Fever seconds left (0 when off), the fight time it began, fevers this run and over all runs.
var fever := 0.0
var fever_from := -9.0
var fevers := 0
var life_fevers := 0
## Sparkles the hero sheds in a fever, oldest first: {x, y, t, k}.
var fever_sparks: Array = []
## Whether this wave has cost a heart, and how many waves this run did not.
var wave_hurt := false
var clean_waves := 0
var clean_run := 0
const CLEAN_STEPS := 5
const CLEAN_SCORE := 30
const CLEAN_GOLD := 3
## A beaten boss leaves a chest to open between waves. Choices below zero are chests.
var chest_due := false
const CHEST_GOLD := -1
const CHEST_HEART := -2
const CHEST_LEVEL := -3
## After every tenth wave's boss a wandering merchant comes instead of the chest.
## The gold pouch is still free; a big heart or two augments cost gold from the bank.
const MERCH_HEART := -4
const MERCH_LEVEL := -5
const MERCH_HEART_COST := 60
const MERCH_LEVEL_COST := 80
## What the merchant says, one per visit in turn.
const MERCH_LINES := ["좋은 물건 있어요!", "보스를 이겼다고요? 대단해요!", "코인은 챙겼죠?", "오늘은 특별히 반짝여요", "또 만났네요!"]
var land: Dictionary = {}
var msg: Dictionary = {}
## Notes made during a fever, shown after it: [text, colour, line, hold].
var held_notes: Array = []
var flash := 0.0
## When a boss last flew into a rage, for a short red pulse at the screen's edge.
var rage_at := -9.0
const RAGE_GLOW := 1.2
var shake := 0.0
var zoom := 0.0
var finale: Dictionary = {}
var hero_flash := 0.0
var punch_x := 0.0
var punch_y := 0.0
var last_chirp := -1.0
var streak := 0

# Menus
var buttons: Array[Hit] = []
var pressed: Dictionary = {}
var ripple: Dictionary = {}
var reveal := 0.0
var reward: Dictionary = {}

## Tests replace this with a fixed sequence.
var rnd: Callable = randf


static func span(a: Pt, b: Pt) -> float:
	var x := a.x - b.x
	var y := a.y - b.y
	return sqrt(x * x + y * y)


static func hypot(x: float, y: float) -> float:
	return sqrt(x * x + y * y)


func power() -> int:
	return CAST[hero][4]


## 박자 돌진 takes one dash, but never below RELIC_BEAT_FLOOR: a two-dash hero keeps both.
## lv is the workshop's dash level.
func slots_at(lv: int, who: int) -> int:
	var n: int = BASE_SLOTS[who] + lv + (1 if run_kit.get("dash", false) else 0)
	return maxi(mini(n, RELIC_BEAT_FLOOR), n - 1) if relic(RELIC_BEAT) else n


func slots() -> int:
	return slots_now(talent("dash")) + layers()


## The dashes this run would have at workshop dash level lv.
func slots_now(lv: int) -> int:
	return maxi(1, slots_at(lv, hero) - (1 if twisted("quick") else 0))


## lv is the workshop's charge level.
func delay_at(lv: int, who: int) -> float:
	return base_delay(who) * (1 - TALENT_CHARGE * lv) * (RELIC_SLOW if relic(RELIC_HEART) else 1.0)


## A hero's own charge time: its grade takes a share off, the rocking horse's mastery boosts a little more.
func base_delay(who: int) -> float:
	return (BASE_COOLDOWN[who] - (.05 * skill_boost(who) if CAST[who][4] == 13 else 0.0)) * (1 - GRADE_QUICK[Capsule.grade_of_hero(who)])


## The skill gauge a hero fills, its grade's share off, in whole hits.
func skill_need_of(who: int) -> int:
	return roundi(SKILLS[who][2] * (1 - GRADE_SKILL[Capsule.grade_of_hero(who)]))


func delay() -> float:
	return delay_now(talent("charge")) * (1 - doll_quick() * layers())


## The charge time this run would have at workshop charge level lv, with the day and the twist.
func delay_now(lv: int) -> float:
	return delay_at(lv, hero) * (.5 if daily_rule() == "quick" else 1.0) * (TWIST_QUICK if twisted("quick") else TWIST_BANK_SLOW if twisted("bank") else 1.0)


## A treasure's level in this run, 0 when it is not worn.
func tre(i: int) -> int:
	return tre_lv.get(i, 0)


## A worn treasure's first or second value at its level (src/treasure.gd LIST), or 0 when it is not worn.
func tre_value(i: int, second := false) -> float:
	var lv := tre(i)
	return float(Treasure.LIST[i][5 if second else 4][lv - 1]) if lv else 0.0


## The treasures worn, as index -> level, for a run to read at its start.
func tre_worn() -> Dictionary:
	var out := {}
	for i in tre_on.slice(0, tre_slots()):
		var lv := Treasure.level(tre_have[i])
		if lv:
			out[i] = lv
	return out


## Slots open now: one, then more with chapter stars.
func tre_slots() -> int:
	var n := 0
	var got := stars_lit()
	for need in Treasure.SLOT_STARS:
		if got >= need:
			n += 1
	return n


## Every chapter star lit so far.
func stars_lit() -> int:
	var n := 0
	for bits in stars:
		for k in 3:
			if int(bits) & 1 << k:
				n += 1
	return n


## A workshop talent's level, by id.
func talent(id: String) -> int:
	for i in TALENTS.size():
		if TALENTS[i][0] == id:
			return talents[i]
	return 0


## The mastery level a total of XP stands at, 1 to 10.
static func mastery_level_of(n: int) -> int:
	var lv := 0
	for need: int in MASTERY_NEED:
		if n >= need:
			lv += 1
	return lv


## A hero's level; the chosen hero when none is given.
func mastery_level(who := -1) -> int:
	return hero_lv[hero if who < 0 else who]


## Shards and coins the next level of a hero costs, [0, 0] at the top.
func level_cost(who: int) -> Array:
	var lv: int = hero_lv[who]
	if lv >= LEVEL_MAX:
		return [0, 0]
	return [LEVEL_SHARDS[lv], LEVEL_SHARDS[lv] * LEVEL_COIN]


## Whether an owned hero below the top has the shards and coins for its next level.
func can_level(who: int) -> bool:
	var cost := level_cost(who)
	return owned.has(who) and hero_lv[who] < LEVEL_MAX and hero_shards[who] >= cost[0] and bank >= cost[1]


## Pays for one level and gives its gift. False, with nothing paid, when the hero cannot level.
func level_up(who: int) -> bool:
	if not can_level(who):
		return false
	var cost := level_cost(who)
	hero_shards[who] -= cost[0]
	bank -= cost[1]
	hero_lv[who] += 1
	var lv: int = hero_lv[who]
	dia += MASTERY_DIA[lv]
	# At the top a hero needs no more shards: what is left turns into coins.
	if lv >= LEVEL_MAX:
		bank += hero_shards[who] * SHARD_COIN
		hero_shards[who] = 0
	level_pop = {"who": who, "to": lv, "dia": MASTERY_DIA[lv], "at": ui_time}
	return true


## Gives a hero n shards. A hero at the top level gets coins instead. Gives the coins paid.
func add_shards(who: int, n: int) -> int:
	if hero_lv[who] >= LEVEL_MAX:
		bank += n * SHARD_COIN
		return n * SHARD_COIN
	hero_shards[who] += n
	return 0


## The hero's own skill boost from mastery: 0, 1 from level 5, 2 at level 10.
func skill_boost(who := -1) -> int:
	var lv := mastery_level(who)
	return 2 if lv >= MASTERY_UP[1] else 1 if lv >= MASTERY_UP[0] else 0


## The skill numbers each hero's boost changes. With no boost each is the plain rule.
func stomp_r() -> float:
	return STOMP_R * (1 + .15 * skill_boost())


func trunk_r() -> float:
	return TRUNK_R * (1.15 if skill_boost() else 1.0)


func trunk_hit() -> int:
	return TRUNK_HIT + (1 if skill_boost() > 1 else 0)


func volley() -> int:
	return VOLLEY + skill_boost()


func pile_blocks() -> int:
	return PILE_BLOCKS + (1 if skill_boost() else 0)


func pile_stay() -> float:
	return PILE_STAY + (2.0 if skill_boost() > 1 else 0.0)


## The bear drops a heart every this many kills: BEAR_EVERY, 3 fewer at mastery 5 and 6 fewer at 10.
func bear_every() -> int:
	return BEAR_EVERY - 3 * skill_boost()


## The golem's first-hit lightning: reach and how many it jumps to.
func zap_reach() -> float:
	return 170.0 * (1.15 if skill_boost() else 1.0)


func zap_count() -> int:
	return ZAP_COUNT + (1 if skill_boost() > 1 else 0)


## Whether the plane's hit number n in one dash earns a dash back: the 4th, then the 3rd, then the 3rd and 6th.
## Mastery 5 gave the 8th too, which almost never comes, so it was a level with no gain.
func refill_hit(n: int) -> bool:
	var every := 3 if skill_boost() > 0 else 4
	return n == every or (skill_boost() > 1 and n == 2 * every)


## Extra damage on the duck's hit after a wall.
func bank_bonus() -> int:
	return skill_boost()


## The penguin's chill on a struck foe: 0.3 s longer at each boost.
func chill_time() -> float:
	return CHILL + .3 * skill_boost()


## The bunny's landing kick: reach, and how many foes at mastery 10.
func kick_r() -> float:
	return KICK_R * (1.15 if skill_boost() else 1.0)


func kick_count() -> int:
	return 2 if skill_boost() > 1 else 1


## Blows the turtle's shell takes each wave.
func shell_blocks() -> int:
	return 2 if skill_boost() > 1 else 1


## The kangaroo's punch: how far, and the damage into a wall.
func punch_push() -> float:
	return PUNCH_PUSH * (1.2 if skill_boost() else 1.0)


func punch_wall() -> int:
	return PUNCH_WALL + (1 if skill_boost() > 1 else 0)


## The octopus's ink burst.
func ink_r() -> float:
	return INK_R * (1.15 if skill_boost() else 1.0)


func ink_hit() -> int:
	return INK_HIT + (1 if skill_boost() > 1 else 0)


## The nesting doll's lost hearts that count: each one is a dash more and a quicker charge. 0 for other heroes.
func layers() -> int:
	return clampi(cap - hp, 0, DOLL_LAYERS) if power() == 14 else 0


func doll_quick() -> float:
	return DOLL_QUICK + .03 * skill_boost()


## Where the carousel's pony k is now.
func ride_spot(k: int) -> Pt:
	var a := time * RIDE_TURN + k * TAU / RIDE_PONIES
	return Pt.new(p.x + cos(a) * RIDE_R, p.y + sin(a) * RIDE_R)


## Mastery XP this run earns: waves reached in it, kills and star goals.
func mastery_gain() -> int:
	if first:
		return 0
	var today: Dictionary = run_kit.get("daily", {})
	var waves := room - (int(today.start) - 1 if today.size() else 0)
	return maxi(0, waves) * MASTERY_WAVE + floori(kills / float(MASTERY_KILLS)) + run_stars.size() * MASTERY_STAR


## Shards this run earns its hero: one per RUN_SHARD_XP of the mastery XP, at least one for any XP.
func run_shards() -> int:
	var xp := mastery_gain()
	return 0 if xp <= 0 else maxi(1, roundi(xp / float(RUN_SHARD_XP)))


## Once a run ends: the hero gets its shards (coins at the top level). A second call does nothing.
func mastery_award() -> void:
	if run_mastery.size():
		return
	var before: int = hero_shards[hero]
	var gain := run_shards()
	var coins := add_shards(hero, gain)
	run_mastery = {"who": hero, "xp": gain, "from": before, "to": hero_shards[hero], "coins": coins, "dia": 0, "at": ui_time}


## Today's challenge rule in this run, or "" outside the challenge.
func daily_rule() -> String:
	return run_kit.get("daily", {}).get("rule", "")


## Every fifth wave has a boss. The boss rush challenge puts one in every wave.
func boss_wave(n: int) -> bool:
	return n % 5 == 0 or daily_rule() == "boss"


## Whether the wind-up king leads boss wave n.
func guard_wave(n: int) -> bool:
	return boss_kind(n) == "king"


## Which boss leads boss wave n: king, box, card (the card king) or train (the big train).
## Each round of four boss waves brings all four, in an order drawn from the run's deal. The card king only takes
## the 1st and 3rd boss wave of a round (5, 15) and the train the 2nd and 4th (10, 20), so neither comes straight
## after its own mini boss wave (train 3, 13; card king 8, 18). A round never opens with the boss that closed the last.
## Without a deal the king leads waves 5, 15, 25 and the toy box 10, 20, 30; in a boss rush odd and even waves.
func boss_kind(n: int) -> String:
	if boss_deal < 0:
		return "king" if (n % 10 == 5 if n % 5 == 0 else n % 2 == 1) else "box"
	var rush := daily_rule() == "boss"
	@warning_ignore("integer_division")
	var slot := n - 1 if rush else maxi(0, n / 5 - 1)
	var order: Array = _order("boss" if not rush else "rush")
	while order.size() <= slot:
		var i := order.size()
		var wave := i + 1 if rush else 5 * (i + 1)
		# A card king or a big train never leads a boss wave just after its own mini boss wave.
		var avoid := "" if rush or wave < 5 else mini_kind(wave - 2)
		order.append(_deal_next(order, BOSS_EASY if i == 0 else BOSS_KINDS.filter(func(k: String) -> bool: return BOSS_FROM.get(k, 0) <= wave), avoid, 1))
	return order[slot]


## The mini boss of mini boss wave n (3, 8, 13 ...), dealt like the bosses. Any other wave gets the last one's.
## Without a deal the big train takes waves 3, 13, 23 and the card king 8, 18, 28 as before.
func mini_kind(n: int) -> String:
	if boss_deal < 0:
		return "train" if n % 10 == 3 else "card"
	@warning_ignore("integer_division")
	var slot := maxi(0, (n - 3) / 5)
	var order: Array = _order("mini")
	while order.size() <= slot:
		var i := order.size()
		var wave := 3 + 5 * i
		order.append(_deal_next(order, MINI_EASY if i == 0 else MINI_KINDS.filter(func(k: String) -> bool: return MINI_FROM.get(k, 0) <= wave), "", 2))
	return order[slot]


## The order dealt so far under this name. A new deal starts every order over.
func _order(name: String) -> Array:
	if _dealt.get("deal", -9) != boss_deal:
		_dealt = {"deal": boss_deal}
	if not _dealt.has(name):
		_dealt[name] = []
	return _dealt[name]


## The next kind of an order: from pool, none dealt since the last time every kind came, never the last one again,
## and not `avoid` while anything else is left. Of those, the one the deal scores lowest.
func _deal_next(order: Array, pool: Array, avoid: String, salt: int) -> String:
	var all: Array = BOSS_KINDS if salt == 1 else MINI_KINDS
	var seen := {}
	for k: String in order:
		seen[k] = true
		if seen.size() == all.size():
			seen = {}
	var last: String = order[-1] if order.size() else ""
	var fresh_ones := pool.filter(func(k: String) -> bool: return not seen.has(k) and k != last)
	if fresh_ones.is_empty():
		fresh_ones = pool.filter(func(k: String) -> bool: return k != last)
	var picks := fresh_ones.filter(func(k: String) -> bool: return k != avoid)
	if picks.is_empty():
		picks = fresh_ones
	var best: String = picks[0]
	var low := 1 << 40
	for k: String in picks:
		var h := deal_hash(boss_deal, salt, order.size() * 16 + all.find(k))
		if h < low:
			low = h
			best = k
	return best


## A number from a deal for slot i of the list named by salt. The same deal always gives the same numbers, and
## nothing here draws from rnd.
static func deal_hash(deal: int, salt: int, i: int) -> int:
	var h := (deal * 0x9E3779B1 + salt * 0x85EBCA6B + i * 0xC2B2AE35) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 0x45D9F3B) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 0x45D9F3B) & 0xFFFFFFFF
	return h ^ (h >> 16)


## The one a boss wave waits for: the king, the toy box, or a card king or big train that leads it.
static func leads(e: Foe) -> bool:
	return e.type == 4 or e.lord


func hero_size() -> float:
	return 77.0 + levels[2] * 11


## How far past the dash line XP shards are picked up. 11 was too tight to feel fair.
const GEM_REACH := 22.0


## The pickup range past the dash line, with the workshop magnet.
func gem_reach() -> float:
	return (GEM_REACH + TALENT_REACH * talent("reach")) * (.5 if relic(RELIC_MAGNET) else 1.0)


func width() -> float:
	return 13.0 + levels[2] * 4


func area() -> float:
	return (62.0 + levels[1] * 18) * (NOVA_AREA if evo(0) else 1.0)


func reach() -> float:
	return BASE_REACH

## XP for the next level. Past level NEED_SLOW each level costs one more, so a long run no longer ends holding every card.
const NEED_SLOW := 20


func need() -> int:
	return mini(24, 4 + rank * 2) + maxi(0, rank - NEED_SLOW)


func dash_radius() -> float:
	return 34.0 + levels[2] * 4


## Augments that can still grow.
func pool_now() -> Array:
	var out := []
	for i in LIMIT.size():
		if levels[i] < LIMIT[i]:
			out.append(i)
	return out


# How hard the waves get. Waves 1 to 6 stay as they always were; after that each band of five gets tougher.

## Past wave FOE_TOUGH_FROM each wave adds FOE_TOUGH of ordinary enemy life on top, so a hero built up with run
## cards and the workshop still has to work for late kills. Waves up to FOE_TOUGH_FROM are unchanged.
const FOE_TOUGH := .08
const FOE_TOUGH_FROM := 9


## Ordinary enemy life on this wave.
func foe_life(type: int) -> int:
	@warning_ignore("integer_division")
	var grow := maxi(0, room - 3) / 6 + maxi(0, (room - 10) / 4) + maxi(0, (room - 20) / 3)
	var more := 1 + FOE_TOUGH * maxi(0, room - FOE_TOUGH_FROM)
	if type >= 10 and type < 14:
		# Music boxes, puffers, yo-yos and tops stay soft, but not forever.
		@warning_ignore("integer_division")
		return roundi((1 + maxi(0, (room - 10) / 6)) * more)
	return roundi(([0, 1, 1, 2, 0, 2, 1, 2, 1, 1][mini(type, 9)] + grow) * more)


## The second big one on a mini boss wave, or 0.
func partner(n: int) -> int:
	if boss_deal >= 0:
		return MINI_TYPES[partner_kind(n)] if partner_kind(n) else 0
	@warning_ignore("integer_division")
	return PARTNERS[(n - 13) / 5 % PARTNERS.size()] if n >= 13 and n % 5 == 3 else 0


## The kind of the second big one on mini boss wave n from wave 13, dealt from the run's deal: any mini boss kind
## but the wave's own. "" on other waves.
func partner_kind(n: int) -> String:
	if n < 13 or n % 5 != 3:
		return ""
	if boss_deal < 0:
		return {5: "train", 7: "frog", 9: "card"}[partner(n)]
	var own := mini_kind(n)
	var pool := MINI_KINDS.filter(func(k: String) -> bool: return k != own)
	return pool[deal_hash(boss_deal, 3, n) % pool.size()]


## The first boss keeps its old life. Past it the life climbs steeply, and from wave 13 faster still, so a late boss
## wave is a fight and not a rest between swarms. 14, 24, 46, 76 and 136 on waves 5, 10, 15, 20 and 30.
func boss_life() -> int:
	return 14 + maxi(0, room - 5) * 2 + maxi(0, room - 12) * 4 + endless() * 10


## A mini boss grows with every wave after the first ones: 6 on wave 3, 9 on wave 8, 14 on 13 and 24 on 23.
func big_life() -> int:
	return 6 + maxi(0, room - 5)


## Walking speed from wave 9 on, up to half again.
func pace() -> float:
	return (1 + minf(.5, maxi(0, room - 8) * .02)) * (TWIST_PACE if twisted("gold") else 1.0)


## Time between attacks for the toy kinds, down to 55% by wave 30, so a built-up hero still has to move late on.
func fury() -> float:
	return maxf(.55, 1 - maxi(0, room - 8) * .02)


## Past this wave the run keeps getting harder, so a maxed account still meets its end (35-50 for the bot).
const ENDLESS_FROM := 30


## Waves past ENDLESS_FROM, or 0.
func endless() -> int:
	return maxi(0, room - ENDLESS_FROM)


## One crowned elite in this many enemies: 8 until wave 13, then more often, down to 4 (2 from wave 44).
func elite_every() -> int:
	@warning_ignore("integer_division")
	return clampi(8 - maxi(0, room - 8) / 6, 2 if endless() > 6 else 4, 8)


## How many enemies may stand on the field at once.
func crowd_cap() -> int:
	@warning_ignore("integer_division")
	return 8 + clampi((room - 8) / 4, 0, 6) + mini(8, endless() / 2)


## A danger line on the first wave of each new band.
const BANDS := {13: "적 체력이 올라요", 16: "적이 더 빠르고 자주 쏴요", 21: "왕관이 더 자주 나와요", 26: "큰 적이 섞여 나와요", 31: "모두 더 강해져요"}


func band_line() -> String:
	if BANDS.has(room):
		return BANDS[room]
	return BANDS[31] if room > 31 and room % 5 == 1 else ""


func base_damage() -> int:
	return 1 + rank / 6


func shield(e: Foe) -> bool:
	# A dizzy guard boss has dropped its shield.
	return e.type == 6 or e.type == 4 and e.guard and e.dazed <= 0


func foe_name(e: Foe) -> String:
	if e.form:
		return FORMS[e.form][0]
	if e.type == 4 and e.guard:
		return "태엽 왕"
	if e.type == 9 and e.mini:
		return CARD_KING
	return ("큰 " if e.mini else "") + str(FOE_NAMES[e.type] if e.type < 5 else KINDS[e.type][0])


func tint() -> String:
	return "#ffdc74" if levels[9] else "#c3a1ff" if levels[10] else "#81baff" if levels[3] else "#ff9964" if levels[1] else ICE


func note(t: String, col := GOLD, line := "", hold := 1.0) -> void:
	# In a fever its banner and bar own the screen: a note waits for the fever to end (show_held_note), the last two
	# kept. A warning (red) cannot wait.
	if fever > 0 and col != RED:
		held_notes.append([t, col, line, hold])
		if held_notes.size() > 2:
			held_notes.pop_front()
		return
	msg = {"t": t, "col": col, "end": clock + hold, "line": line}


## After a fever, the notes it held, one after another. Drawing only: no rule reads msg.
func show_held_note() -> void:
	if fever > 0 or held_notes.is_empty() or msg.size() and msg.end > clock:
		return
	var n: Array = held_notes.pop_front()
	note(n[0], n[1], n[2], n[3])


func add_score(n: float) -> void:
	score += floori(n * (FEVER_SCORE if fever > 0 else 1.0) * (1.3 if run_kit.get("score", false) else 1.0) * run_kit.get("mult", 1.0) * (1 + PAIR_SCORE * pairs_done()) * (1 + GREED_SCORE * greed()) + .5)


## The combo engine once added dash damage; it now fires stars (combat.gd chain), so a combo adds none.
func combo_bonus() -> int:
	return 0


## Homing stars the combo engine fires at each step, and how often.
func engine_stars() -> int:
	return levels[20] + 1 + (1 if evo(5) else 0) if levels.size() > 20 and levels[20] else 0


func engine_step() -> int:
	return EVO_COMBO_STEP if evo(5) else COMBO_STEP


## Greed level, read safely while levels is still empty.
func greed() -> int:
	return levels[18] if levels.size() > 18 else 0


## Augments that suit each other. Holding both adds score.
const PAIRS := [[0, 11], [1, 2], [3, 9], [7, 14], [5, 13], [8, 12], [15, 11], [16, 1], [17, 9], [18, 21], [19, 12], [20, 13]]
const PAIR_SCORE := .05


func pairs_done() -> int:
	var n := 0
	for pair in PAIRS:
		if levels.size() > pair[1] and levels[pair[0]] > 0 and levels[pair[1]] > 0:
			n += 1
	return n


## Evolutions: [augment at its last level, partner held, name]. Choices hold them as EVO + index.
const EVOLVE := [[1, 2, "초신성"], [3, 9, "유성우"], [7, 14, "불꽃 질풍"], [15, 11, "번개 폭풍"], [16, 1, "연발 폭죽"], [20, 13, "폭주 엔진"]]
const EVO := 100
const EVO_LINES := ["착지 폭발이 1.4배 넓고 피해 +2", "벽에 튕길 때 유도탄이 두 배", "불길이 두 배 오래 타고 피해 2",
	"모든 타격에서 번개가 튀어요", "폭죽에 쓰러진 적도 다시 터져요", "콤보 3마다 유도탄, 한 발 더"]
const NOVA_AREA := 1.4
const NOVA_DAMAGE := 2
const BLAZE_LIFE := 4.4
const EVO_COMBO_STEP := 3
## Pops set off by pops, at most this deep.
const POP_CHAIN := 2
## Evolutions taken this run, by index.
var evolved: Array = []
## A rare card gives two levels at once. Chance per card that has two levels left.
const RARE_CHANCE := .15
const RARE_BOON_CHANCE := .35
var rares: Array = []
## Start boons, picked once at the start of a normal run. Choices hold them like the chests.
const BOON_AUG := -10
const BOON_HEART := -11
const BOON_GOLD := -12
const BOON_XP := -13
const BOON_REROLL := -14
const BOON_RARE := -15
const BOONS := [BOON_AUG, BOON_HEART, BOON_GOLD, BOON_XP, BOON_REROLL, BOON_RARE]
const BOON_GOLD_MORE := .3
const BOON_XP_MORE := .25
const BOON_REROLLS := 2
## Augments the start boon can hand out.
const BOON_AUGS := [8, 11, 12, 13, 14, 15, 16, 17, 19, 20]
var boon_aug := -1
## Relics (유물; 보물 are the kept treasures of src/treasure.gd): one of three after each chapter boss, kept to the end of the run, one copy each. Choices hold them
## as RELIC + index. Each is [name, what it gives, what it costs or "" for none, cell of art/ui/icons.webp].
const RELIC := 200
const RELIC_INFO := [
	["반사 일격", "벽 반사 뒤 첫 타격 피해 2배", "바로 친 타격 피해 -1", 0],
	["큰 심장", "최대 하트 +1칸, 1칸 회복", "충전 시간 +25%", 20],
	["위기 수확", "하트가 빠져 있으면 경험치 2배", "", 43],
	["박자 돌진", "4번째 돌진마다 1칸 돌려받아요", "돌진 -1회, 최소 2회", 13],
	["별 자석", "완벽한 돌진 뒤 경험치 모두 흡수", "줍는 범위 절반", 21],
	["탄환 사냥", "돌진으로 지나친 탄환마다 +1 코인", "", 61],
	["출발 방패", "웨이브가 시작되면 3초 무적", "", 58],
	["유리 몸", "돌진 피해 +1", "최대 하트 -1칸", 4],
	["회피 충전", "아슬아슬 피하면 돌진 1칸 충전", "", 8],
	["가득한 힘", "하트가 가득하면 돌진 피해 +1", "", 60],
	["무사 회복", "무사 통과하면 하트 1칸 회복", "보스 하트 없음", 38],
	["왕관 사냥", "왕관 적이 자주 나오고 처치 +5 코인", "", 18]]
const RELIC_BANK := 0
const RELIC_HEART := 1
const RELIC_LOW := 2
const RELIC_BEAT := 3
const RELIC_MAGNET := 4
const RELIC_SHOTS := 5
const RELIC_GUARD := 6
const RELIC_GLASS := 7
const RELIC_DODGE := 8
const RELIC_FULL := 9
const RELIC_CLEAN := 10
const RELIC_CROWN := 11
const RELIC_BEAT_EVERY := 4
const RELIC_BEAT_FLOOR := 2
const RELIC_SLOW := 1.25
const RELIC_GUARD_TIME := 3.0
const RELIC_CROWN_GOLD := 5
## Hearts 유리 몸 takes. Two cost more than the damage gave back in every probe.
const RELIC_GLASS_HEARTS := 1
## Relics held in this run, in the order they were taken. Not saved: a new run starts with none.
var relics: Array = []
var relic_due := false


func relic(i: int) -> bool:
	return relics.has(i)


## Chapter twists: from chapter 2 on, each chapter is fought under one rule with an upside and a downside.
## Each is [id, name, one line for the wave banner, cell of art/ui/icons.webp]. Chapter 1 never has one.
const TWISTS := [
	["gold", "황금 비", "코인 2배, 적이 빨라요", 49],
	["giant", "거인의 날", "큰 적이 적게 나와요, 체력 2배", 2],
	["quick", "짧은 충전", "충전이 빨라요, 돌진 -1회", 47],
	["pop", "폭죽 잔치", "쓰러진 적이 터져요, 적이 많아요", 33],
	["fog", "안개", "공격 예고가 짧아요, 돌진 피해 +1", 11],
	["stars", "별 소나기", "경험치 1.5배, 적이 자주 쏴요", 3],
	["crowns", "왕관 행진", "왕관 적이 많아요, 처치 +3 코인", 18],
	["bank", "벽 튕기기", "튕길수록 피해 +1, 충전 시간 +15%", 9]]
const TWIST_PACE := 1.2
const TWIST_GIANT_COUNT := .6
const TWIST_GIANT_SIZE := 1.3
const TWIST_GIANT_LIFE := 2
const TWIST_QUICK := .65
const TWIST_POP_R := 70.0
const TWIST_POP_MORE := 1.3
## Fog: a toy aims this long before it strikes instead of .9 s, and a card soldier's lanes show for this long instead of .58 s.
const TWIST_FOG_AIM := .55
const TWIST_FOG_SHOT := .34
const TWIST_STARS_XP := 1.5
const TWIST_STARS_WAIT := .8
const TWIST_CROWN_EVERY := 4
const TWIST_CROWN_GOLD := 3
const TWIST_BANK_SLOW := 1.15
## The twist dealt last, as an index of TWISTS, and the chapter it is for. A run starts with none.
var twist := -1
var twist_ch := 0


## The twist of the chapter being fought (by room), or -1.
func twist_now() -> int:
	@warning_ignore("integer_division")
	return twist if twist >= 0 and twist_ch == maxi(0, room - 1) / CHAPTER_WAVES + 1 else -1


func twisted(id: String) -> bool:
	var i := twist_now()
	return i >= 0 and TWISTS[i][0] == id


## How long before it shoots a card soldier shows its lanes. Fog shortens it.
func shot_warn(e: Foe) -> float:
	return TWIST_FOG_SHOT if e.type == 2 and twisted("fog") else .58


## The twist for wave n's chapter if it is dealt already, else -1. The wave banner reads this.
func twist_for(n: int) -> int:
	@warning_ignore("integer_division")
	return twist if twist >= 0 and twist_ch == maxi(0, n - 1) / CHAPTER_WAVES + 1 else -1


## Deals the twist of the chapter wave n belongs to, once. A normal run draws it with one rnd call, never the same
## twist twice in a row. A daily run takes it from the day number, so everyone gets the same ones that day.
func deal_twist(n: int) -> void:
	@warning_ignore("integer_division")
	var ch := maxi(0, n - 1) / CHAPTER_WAVES + 1
	if ch < 2 or ch == twist_ch:
		return
	var count := TWISTS.size()
	var today: Dictionary = run_kit.get("daily", {})
	if today.size():
		# Steps of 3 out of 8 never give the same twist to two chapters in a row.
		twist = posmod(int(today.day) * 5 + ch * 3, count)
	else:
		var before := twist
		var k := int(rnd.call() * (count - (1 if before >= 0 else 0)))
		twist = k + 1 if before >= 0 and k >= before else k
	twist_ch = ch


func evo(i: int) -> bool:
	return evolved.has(i)


func boon() -> int:
	return run_kit.get("boon", 0)


## Evolutions that can be offered now.
func evolve_ready() -> Array:
	var out := []
	if levels.size() < LIMIT.size():
		return out
	for i in EVOLVE.size():
		var e: Array = EVOLVE[i]
		if not evolved.has(i) and levels[e[0]] >= LIMIT[e[0]] and levels[e[1]] > 0:
			out.append(i)
	return out


func rare_chance() -> float:
	return RARE_BOON_CHANCE if boon() == BOON_RARE else RARE_CHANCE


## The augment already held that k would pair with, or -1.
func pair_of(k: int) -> int:
	for pair in PAIRS:
		if pair.has(k):
			var other: int = pair[1] if pair[0] == k else pair[0]
			if levels[other] > 0:
				return other
	return -1


## 1 to 0 over a short wobble, shared by anything that eases in and out.
static func smooth(t: float) -> float:
	t = clampf(t, 0, 1)
	return t * t * (3 - 2 * t)


func load_save() -> void:
	levels = []
	levels.resize(LIMIT.size())
	levels.fill(0)
	stars = []
	stars.resize(CHAPTERS)
	stars.fill(0)
	hints_seen = []
	work_seen = []
	shop_seen = []
	paid = []
	bought = []
	ledger = {}
	_counted = {}
	sense = SENSE_DEFAULT
	easy = false
	read_treasure(null)
	tutor = 0
	signin_paid = []
	nudge = {"n": 0, "plays": 0, "day": 0}
	var v: Variant = read_json(save_path)
	# The language: the saved one, or on a first launch the device's (src/words.gd). Old saves have none.
	Words.use(v.lang if v is Dictionary and v.get("lang") is String and Words.LANGS.has(v.lang) else Words.device())
	if not v is Dictionary:
		return
	if v.get("stars") is Array:
		for i in mini(v.stars.size(), CHAPTERS):
			stars[i] = whole(v.stars[i]) if whole(v.stars[i]) < 8 else 0
	bank = whole(v.get("bank"))
	dia = whole(v.get("dia"))
	paid = (v.paid as Array).filter(func(m: Variant) -> bool: return m is String) if v.get("paid") is Array else []
	bought = (v.bought as Array).filter(func(m: Variant) -> bool: return m is String) if v.get("bought") is Array else []
	account = "google" if v.get("login") == "google" else "guest"
	plays = whole(v.get("plays"))
	attend_day = whole(v.get("attend"))
	stamp_count = whole(v.get("stamps"))
	stamp_seen = whole(v.get("stamp_seen"))
	pass_end = whole(v.get("pass_end"))
	pass_day = whole(v.get("pass_day"))
	ad_dia_day = whole(v.get("ad_dia_day"))
	ad_dia_n = whole(v.get("ad_dia_n"))
	boss_paid = whole(v.get("boss_dia"))
	talents = []
	for t in TALENTS:
		talents.append(mini(whole(v.talents.get(t[0])), t[3].size()) if v.get("talents") is Dictionary else 0)
	read_treasure(v.get("treasure"))
	if v.get("capsule") is Dictionary:
		pity = mini(whole(v.capsule.get("pity")), 9)
		legend_pity = mini(whole(v.capsule.get("legend")), 49)
		draws = whole(v.capsule.get("draws"))
	best = whole(v.get("best"))
	high = whole(v.get("high"))
	tutor = mini(whole(v.get("tutor")), 2) if v.has("tutor") else 2 if plays > 0 or best > 0 or high > 0 else 0
	signin_paid = save_names(v.get("signin")).slice(0, 16)
	if v.get("nudge") is Dictionary:
		for k in nudge:
			nudge[k] = whole(v.nudge.get(k))
	if v.get("owned") is Array:
		owned = range(CAST.size()).filter(func(i: int) -> bool: return i == 0 or v.owned.has(float(i)))
	hero = whole(v.get("hero"))
	if not owned.has(hero):
		hero = 0
	sound = not is_same(v.get("sound"), false)
	music = not is_same(v.get("music"), false)
	vibe = not is_same(v.get("vibe"), false)
	calm_view = is_same(v.get("shake"), false)
	intro_seen = not is_same(v.get("intro"), false)
	if (v.get("sense") is float or v.get("sense") is int) and whole(v.sense) < SENSE.size():
		sense = whole(v.sense)
	easy = is_same(v.get("easy"), true)
	if v.get("stats") is Dictionary:
		life_kills = whole(v.stats.get("kills"))
		life_bosses = whole(v.stats.get("bosses"))
		life_dodges = whole(v.stats.get("dodges"))
		life_elites = whole(v.stats.get("elites"))
		life_sweeps = whole(v.stats.get("sweeps"))
		life_buys = whole(v.stats.get("buys"))
		life_chests = whole(v.stats.get("chests"))
		best_pairs = whole(v.stats.get("pairs"))
		best_combo = whole(v.stats.get("combo"))
		daily_wins = whole(v.stats.get("dailies"))
		life_skills = whole(v.stats.get("skills"))
		life_coins = whole(v.stats.get("coins"))
		life_fevers = whole(v.stats.get("fevers"))
	if v.get("feats") is Array:
		for id in v.feats:
			if id is String and not feats_paid.has(id):
				feats_paid.append(id)
	if v.get("tiers") is Dictionary:
		for id in v.tiers:
			if id is String and id.length() <= 16 and whole(v.tiers[id]) > 0 and feat_tier.size() < 40:
				feat_tier[id] = mini(whole(v.tiers[id]), 99)
	if v.get("trails") is Array:
		trails_owned = range(TRAILS.size()).filter(func(i: int) -> bool: return i == 0 or v.trails.has(float(i)))
	trail_style = whole(v.get("trail"))
	if v.get("heroes") is Array:
		for i in mini(v.heroes.size(), hero_best.size()):
			hero_best[i] = whole(v.heroes[i])
	mastery = []
	for c in CAST:
		mastery.append(mini(whole(v.mastery.get(c[1])), MASTERY_NEED[-1]) if v.get("mastery") is Dictionary else 0)
	# Levels and shards. A save from before shards keeps each hero's mastery level, and its XP past that level
	# becomes shards. Never below the mastery level, so a cloud merge with an older build loses nothing.
	var lvs: Variant = v.get("hero_lv")
	var bag: Variant = v.get("shards")
	for i in CAST.size():
		var id: String = CAST[i][1]
		var from_xp := mastery_level_of(mastery[i])
		hero_lv[i] = clampi(maxi(whole(lvs.get(id)) if lvs is Dictionary else 0, from_xp), 1, LEVEL_MAX)
		if lvs is Dictionary:
			hero_shards[i] = mini(whole(bag.get(id)), 99999) if bag is Dictionary else 0
		else:
			hero_shards[i] = floori((mastery[i] - MASTERY_NEED[from_xp - 1]) / float(RUN_SHARD_XP))
		if hero_lv[i] >= LEVEL_MAX:
			hero_shards[i] = 0
	if not trails_owned.has(trail_style):
		trail_style = 0
	if v.get("hints") is Dictionary:
		hints_seen = save_names(v.hints.get("seen")).filter(func(id: String) -> bool: return HINT_IDS.has(id))
		work_seen = save_names(v.hints.get("work"))
		shop_seen = save_names(v.hints.get("shop"))
	else:
		# A save from before the dots: heroes already owned are not news.
		shop_seen = owned.filter(func(i: int) -> bool: return i > 0).map(func(i: int) -> String: return "h%d" % i)
	if v.get("missions") is Dictionary:
		mission_day = whole(v.missions.get("day"))
		for i in 3:
			if v.missions.get("got") is Array and v.missions.got.size() > i:
				mission_got[i] = whole(v.missions.got[i])
			if v.missions.get("paid") is Array and v.missions.paid.size() > i:
				mission_paid[i] = is_same(v.missions.paid[i], true)
	if v.get("daily") is Dictionary:
		daily_day = whole(v.daily.get("day"))
		daily_best = whole(v.daily.get("best"))
		daily_paid = is_same(v.daily.get("paid"), true)
		daily_streak = whole(v.daily.get("streak"))
		daily_last_win = whole(v.daily.get("won"))
	if v.has("aug"):
		var aug := whole(v.aug)
		if aug < LIMIT.size() and LIMIT[aug] > 0:
			gear_aug = aug
	read_ledger(v.get("ledger"))


## Every balance the ledger keeps, by ledger name.
func money_now() -> Dictionary:
	var now := {"bank": bank, "dia": dia}
	for i in CAST.size():
		now["shard." + CAST[i][1]] = hero_shards[i]
	return now


## The ledger from a save. A save from before the ledger counts each balance as gained on device "old", the same name
## on every device, so two copies of one old save never add up. A balance that does not match its ledger (edited, or
## written by an older build) is brought in line on this device.
func read_ledger(raw: Variant) -> void:
	ledger = {}
	_counted = {}
	var now := money_now()
	for name in now:
		var e: Variant = raw.get(name) if raw is Dictionary else null
		if e is Dictionary:
			ledger[name] = {"in": online.tally(e.get("in")), "out": online.tally(e.get("out"))}
		elif now[name] > 0:
			ledger[name] = {"in": {"old": now[name]}, "out": {}}
		if ledger.has(name):
			_counted[name] = online.ledger_balance(ledger[name])
	ledger_step()


## Adds each balance's change since the last count to this device's gained or spent total.
func ledger_step() -> void:
	var now := money_now()
	for name in now:
		var delta: int = now[name] - int(_counted.get(name, 0))
		if delta == 0:
			continue
		if not ledger.has(name):
			ledger[name] = {"in": {}, "out": {}}
		var side := "in" if delta > 0 else "out"
		ledger[name][side][device_id()] = int(ledger[name][side].get(device_id(), 0)) + absi(delta)
	_counted = now


func device_id() -> String:
	if device.is_empty():
		var text := FileAccess.get_file_as_string(DEVICE_FILE).strip_edges() if FileAccess.file_exists(DEVICE_FILE) else ""
		if text.length() != 8 or not text.is_valid_hex_number():
			# Its own generator: the fight's random source is never touched.
			var r := RandomNumberGenerator.new()
			r.randomize()
			text = "%08x" % r.randi()
			var file := FileAccess.open(DEVICE_FILE, FileAccess.WRITE)
			if file:
				file.store_string(text)
		device = text
	return device


## Treasures from a save: {"have": {id: copies}, "on": [ids], "pity", "draws", "gifts": [stars]}. A save from before
## treasures, or a broken one, holds none. Unknown ids are dropped, copies stop at the top level, a worn one must be held.
func read_treasure(t: Variant) -> void:
	tre_have = []
	tre_have.resize(Treasure.count())
	tre_have.fill(0)
	tre_on = []
	tre_pity = 0
	tre_draws = 0
	tre_gifts = []
	if not t is Dictionary:
		return
	if t.get("have") is Dictionary:
		for id in t.have:
			var i := Treasure.index_of(str(id))
			if i >= 0:
				tre_have[i] = mini(whole(t.have[id]), Treasure.LEVEL_AT[-1])
	if t.get("on") is Array:
		for id in t.on:
			var i := Treasure.index_of(str(id)) if id is String else -1
			if i >= 0 and tre_have[i] > 0 and not tre_on.has(i) and tre_on.size() < Treasure.SLOT_STARS.size():
				tre_on.append(i)
	tre_pity = mini(whole(t.get("pity")), Treasure.PITY - 1)
	tre_draws = whole(t.get("draws"))
	if t.get("gifts") is Array:
		for g in Treasure.GIFTS:
			if t.gifts.has(float(g[0])) or t.gifts.has(g[0]):
				tre_gifts.append(g[0])


func treasure_data() -> Dictionary:
	var have := {}
	for i in tre_have.size():
		if tre_have[i] > 0:
			have[Treasure.LIST[i][0]] = tre_have[i]
	return {"have": have, "on": tre_on.map(func(i: int) -> String: return Treasure.LIST[i][0]), "pity": tre_pity, "draws": tre_draws, "gifts": tre_gifts}


## A count from a save file. Anything broken reads as 0.
## The sign-in gift for account uid: SIGNIN_DIA once per account. online.gd calls this after the account's cloud
## save is merged in, so a gift paid on another device is already in signin_paid. The ledger counts it on the next save.
func signin_gift(uid: String) -> bool:
	if uid.is_empty():
		return false
	var key := uid.sha256_text().left(12)
	if signin_paid.has(key):
		return false
	signin_paid.append(key)
	dia += SIGNIN_DIA
	signin_at = ui_time
	save()
	return true


static func whole(n: Variant) -> int:
	return int(n) if (n is float or n is int) and n >= 0 and n < 9e15 and n == floorf(n) else 0


## Short names from a save list, each once. Anything else, and anything past 80, is dropped.
static func save_names(list: Variant) -> Array:
	var out := []
	if list is Array:
		for v in list:
			if v is String and v.length() <= 16 and not out.has(v) and out.size() < 80:
				out.append(v)
	return out


func hint_data() -> Dictionary:
	return {"seen": hints_seen, "work": work_seen, "shop": shop_seen}


## Writes only the hint lists into the save on disk, so marking a hint mid-run never saves the run itself.
func keep_hints() -> void:
	var v: Variant = read_json(save_path)
	var data: Dictionary = v if v is Dictionary else {}
	data.hints = hint_data()
	write_json(save_path, data)


## What a file holds, or null when it is missing or broken.
static func read_json(path: String) -> Variant:
	var json := JSON.new()
	return json.data if FileAccess.file_exists(path) and json.parse(FileAccess.get_file_as_string(path)) == OK else null


## Written to a second file first, so a crash while saving never loses the old one.
func write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path + ".new", FileAccess.WRITE)
	stored = file != null
	if not stored:
		return
	file.store_string(JSON.stringify(data))
	file.close()
	stored = DirAccess.rename_absolute(path + ".new", path) == OK


func save() -> void:
	high = maxi(high, score)
	best = maxi(best, 0 if first else room)
	# Daily runs start part way in, so they do not count here.
	if not run_kit.has("daily"):
		hero_best[hero] = maxi(hero_best[hero], 0 if first else room)
	var data := {"bank": bank, "owned": owned, "hero": hero, "best": best, "high": high, "sound": sound, "music": music, "vibe": vibe, "shake": not calm_view}
	data.lang = Words.wanted
	if gear_aug >= 0:
		data.aug = gear_aug
	data.dia = dia
	if paid.size():
		data.paid = paid
	if bought.size():
		data.bought = bought
	# A Google sign-in marks the save; signing out on the web turns it back to a guest.
	if online.signed_in:
		account = "google"
	elif account == "google" and online.ready:
		account = "guest"
	if account:
		data.login = account
	data.plays = plays
	data.intro = intro_seen
	data.capsule = {"pity": pity, "draws": draws, "legend": legend_pity}
	data.talents = {}
	for i in TALENTS.size():
		data.talents[TALENTS[i][0]] = talents[i]
	data.treasure = treasure_data()
	data.attend = attend_day
	if pass_end:
		data.pass_end = pass_end
		data.pass_day = pass_day
	data.stamps = stamp_count
	data.stamp_seen = stamp_seen
	data.ad_dia_day = ad_dia_day
	data.ad_dia_n = ad_dia_n
	data.tutor = tutor
	if signin_paid.size():
		data.signin = signin_paid
	if nudge.n:
		data.nudge = nudge
	data.boss_dia = boss_paid
	data.stats = {"kills": life_kills, "bosses": life_bosses, "dodges": life_dodges, "elites": life_elites, "sweeps": life_sweeps, "buys": life_buys, "chests": life_chests, "pairs": best_pairs, "combo": best_combo, "dailies": daily_wins, "skills": life_skills, "coins": life_coins, "fevers": life_fevers}
	data.feats = feats_paid
	data.tiers = feat_tier
	data.trails = trails_owned
	data.trail = trail_style
	data.sense = sense
	data.easy = easy
	data.heroes = hero_best
	data.mastery = {}
	data.hero_lv = {}
	data.shards = {}
	for i in CAST.size():
		# Mastery is written as the XP the level starts at, so an older build still shows the level.
		mastery[i] = maxi(mastery[i], MASTERY_NEED[mini(hero_lv[i], MASTERY_NEED.size()) - 1])
		data.mastery[CAST[i][1]] = mastery[i]
		data.hero_lv[CAST[i][1]] = hero_lv[i]
		data.shards[CAST[i][1]] = hero_shards[i]
	data.stars = stars
	data.hints = hint_data()
	if mission_day > 0:
		data.missions = {"day": mission_day, "got": mission_got, "paid": mission_paid}
	if daily_day > 0:
		data.daily = {"day": daily_day, "best": daily_best, "paid": daily_paid, "streak": daily_streak, "won": daily_last_win}
	ledger_step()
	data.ledger = ledger
	write_json(save_path, data)
	online.save_cloud(data)

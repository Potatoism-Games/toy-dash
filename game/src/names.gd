extends RefCounted
## Words a board name may not hold. Data only: board.gd name_bad reads these lists, release/firestore.rules
## repeats the worst ones as one short pattern (BAD_NAME there). All lower case, no spaces.
## board.gd checks each list against the name after it is cleaned up:
##   KO: Hangul only (spaces, digits, letters and marks dropped), so "시1발", "시 발" and "시.발" read "시발".
##   EN: Latin only, with look-alike digits and marks read as letters first (sh1t, $hit, f.u.c.k, ｓｈｉｔ).
##   EN_WHOLE: the whole Latin name, so short words do not catch longer clean ones (class, grape, title).
##   JAMO: consonant shorthand (ㅅㅂ, ㅅ발): checked on initial consonants, only when the name types a bare jamo,
##     so a clean name like 수박 or 사비 is never read as ㅅㅂ.
##   RESERVED: names that look official.

const KO := [
	"시발", "씨발", "씨빨", "시빨", "씨바", "씨팔", "시팔", "쓰발", "쒸발", "쉬발", "십알", "싀발", "씌발", "슈발", "씨벌",
	"시벌", "시부랄", "씨부랄", "썅", "쌍놈", "쌍년",
	"병신", "븅신", "빙신", "병싄", "벙신", "병쉰", "등신",
	"좆", "좃", "존나", "조까", "좇",
	"개새", "개색", "개세끼", "개쌔", "새끼", "색히", "쌔끼", "개같", "개년", "개놈", "개소리", "개좆",
	"미친년", "미친놈", "미친새", "미친개", "미친",
	"니미", "니애미", "니엄마", "느금", "느그애미", "애미", "애비", "엠창", "앰창", "니기미", "에미",
	"지랄", "염병", "엿먹", "꺼져", "닥쳐", "닥치", "뒤져", "뒈져", "죽어라", "자살",
	"섹스", "쎅스", "보지", "보짓", "자지", "잦이", "후장", "딸딸", "자위", "강간", "성폭", "창녀", "창놈", "걸레", "야동", "포르노",
	"호로새", "호래자", "후레", "또라이", "똘아이", "찐따", "애자", "장애새", "정신병",
	"한남충", "김치녀", "된장녀", "메갈", "일베", "틀딱", "급식충", "맘충", "짱깨", "짱께", "쪽바리", "깜둥", "흑형", "똥남아", "홍어",
	"운지", "노무노무"]

const EN := [
	"fuck", "fck", "phuck", "fuq", "fvck", "shit", "bitch", "biatch", "btch", "cunt", "dick", "pussy", "whore",
	"slut", "nigg", "niga", "nigr", "faggot", "fagot", "retard", "rapist", "nazi", "hitler", "asshole", "bastard", "porn",
	"sex", "penis", "vagina", "boob", "motherf", "jerkoff", "cocksuck", "dildo", "wank", "twat", "spastic",
	"chink", "gook", "kike", "tranny"]

const EN_WHOLE := ["ass", "fag", "cum", "cock", "tit", "tits", "rape", "anal", "hoe", "jap", "spic", "die", "kys", "wtf", "stfu"]

const JAMO := ["ㅅㅂ", "ㅆㅂ", "ㅂㅅ", "ㅄ", "ㅈㄹ", "ㅈㄴ", "ㄱㅅㄲ", "ㅅㄲ", "ㄲㅈ", "ㄷㅊ", "ㅁㅊ", "ㅗㅗ", "ㅈㄱ", "ㅇㄷ", "ㅍㅌㅊ"]

const RESERVED := [
	"운영자", "운영진", "운영팀", "관리자", "개발자", "개발팀", "공식", "고객센터", "시스템", "넷마블",
	"admin", "administrator", "official", "moderator", "staff", "support", "system", "developer", "netmarble", "potatoism"]

## Reserved only at the start of the name, before anything that is not a Latin letter: GM, GM감자, gm_1 (gmon is fine).
const RESERVED_START := ["gm", "dev", "mod"]

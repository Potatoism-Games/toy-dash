// The online board in web/online.js against an in-memory stand-in for Firestore and Auth, and the board review
// tool (tools/review_board.cjs) on what the game wrote. No network.
// The stand-in refuses writes the way release/firestore.rules does: a copy of those rules in JS whose name pattern is
// read from the rules file itself (../../firestore.rules, next to the Godot project). The rules only check types and
// sizes, never whether a run is believable; the review tool lists doubtful records for deleting by hand.
// Run: node tests/online_board.cjs
const fs = require('fs'), path = require('path'), vm = require('vm')
const Review = require(path.join(__dirname, '../../tools/review_board.cjs'))
let failed = 0
const expect = (what, ok) => { if (!ok) failed++; console.log((ok ? 'ok    ' : 'FAIL  ') + what) }

const RULES = fs.readFileSync(path.join(__dirname, '../../firestore.rules'), 'utf8')
const grab = (re) => { const m = RULES.match(re); if (!m) throw Error('firestore.rules has no ' + re); return m.slice(1) }
const [STRIP, WORDS] = grab(/n\.lower\(\)\.replace\('([^']+)', ''\)\.matches\('\.\*\(([^)]+)\)\.\*'\)/)
const [CAP] = grab(/d\.score >= 0 && d\.score < (\d+)/).map(Number)
const strip = new RegExp(STRIP, 'gu'), worst = new RegExp('(' + WORDS + ')', 'u')

const SERVER = { server: 'time' }
const WEEK = (ms) => String(Math.floor((ms - 313200000) / 604800000))
const int = (v, lo, hi) => Number.isInteger(v) && v >= lo && v < hi
const keysOk = (d, need, may) => { const k = Object.keys(d); return need.every((x) => k.includes(x)) && k.every((x) => may.includes(x)) }

// What the rules allow, written out again.
const TRE = /^[a-z]{1,12}:[1-5]$/
const nameOk = (n) => typeof n === 'string' && [...n].length >= 1 && [...n].length <= 8 && !worst.test(n.toLowerCase().replace(strip, ''))
const COUNTS = ['time', 'kills', 'dashes', 'hits', 'skills', 'coins']
const runOk = (r) => !!r && typeof r === 'object' && !Array.isArray(r) && keysOk(r, [], COUNTS.concat(['ver', 'sum']))
	&& COUNTS.every((k) => !(k in r) || int(r[k], 0, 1e9)) && (!('ver' in r) || (typeof r.ver === 'string' && r.ver.length <= 32))
	&& (!('sum' in r) || (typeof r.sum === 'string' && r.sum.length <= 64))
function recordOk(d) {
	return keysOk(d, ['name', 'score', 'wave', 'hero', 'at'], ['name', 'score', 'wave', 'hero', 'at', 'lv', 'tre', 'run'])
		&& nameOk(d.name) && int(d.score, 0, CAP) && int(d.wave, 0, 1e5) && int(d.hero, 0, 64) && d.at === SERVER
		&& (!('lv' in d) || int(d.lv, 1, 21))
		&& (!('tre' in d) || (Array.isArray(d.tre) && d.tre.length <= 3 && d.tre.every((t) => typeof t === 'string' && TRE.test(t))))
		&& (!('run' in d) || runOk(d.run))
}
const feedbackOk = (d) => keysOk(d, [], ['stars', 'text', 'version', 'hero', 'wave', 'uid', 'at']) && int(d.stars, 1, 6)
	&& typeof d.text === 'string' && d.text.length <= 100 && typeof d.version === 'string' && d.version.length <= 32
	&& int(d.hero, 0, 64) && int(d.wave, 0, 1e5) && typeof d.uid === 'string' && d.at === SERVER
// p: the document's path; uid: the signed-in account or null; old/oldAt: what is there and when it was written.
function allowed(p, uid, now, next, old, oldAt) {
	const parts = p.split('/'), id = parts[parts.length - 1]
	const after = (secs) => old == null || now > oldAt + secs * 1000
	if (parts[0] === 'users')
		return !!uid && uid === id && keysOk(next, [], ['save', 'at', 'by']) && typeof next.save === 'string' && next.save.length < 200000
			&& Number.isInteger(next.at) && next.by === SERVER && after(1)
	if (parts[0] === 'feedback') {
		if (old == null) return feedbackOk(next) && (next.uid === '' || (!!uid && next.uid === uid && id === uid))
		return !!uid && id === uid && feedbackOk(next) && next.uid === uid && after(60)
	}
	if (parts[0] !== 'scores' && parts[0] !== 'weeks') return false
	if (parts.length === 4 && parts[1] !== WEEK(now)) return false
	if (!uid || uid !== id || !recordOk(next) || !after(2)) return false
	if (!old || next.score > old.score) return true
	const changed = Object.keys(Object.assign({}, old, next)).filter((k) => JSON.stringify(old[k]) !== JSON.stringify(next[k]))
	return changed.every((k) => k === 'name' || k === 'at')
}

// firestore.rules delete: an account removes only its own save, rating and records (계정 삭제).
function deleteAllowed(p, uid) {
	const parts = p.split('/')
	return !!uid && parts[parts.length - 1] === uid && ['users', 'feedback', 'scores', 'weeks'].includes(parts[0])
}

function world() {
	const store = new Map(), stamps = new Map(), log = []
	const w = { store, stamps, log, uid: null, now: Date.UTC(2026, 11, 19, 12), offline: false, ids: 0 }
	const ref = (p) => ({ path: p, id: p.split('/').pop() })
	const write = async (r, next) => {
		calls++
		if (w.offline) throw { code: 'unavailable' }
		const old = store.get(r.path) || null
		if (!allowed(r.path, w.uid, w.now, next, old, stamps.get(r.path))) { log.push('refused ' + r.path); throw { code: 'permission-denied' } }
		store.set(r.path, next)
		stamps.set(r.path, w.now)
		log.push('wrote ' + r.path)
	}
	const read = () => { calls++; if (w.offline) throw { code: 'unavailable' } }
	// A batch is all or nothing, like Firestore's.
	const batch = () => {
		const gone = []
		return {
			delete: (r) => gone.push(r),
			commit: async () => {
				calls++
				if (w.offline) throw { code: 'unavailable' }
				const bad = gone.find((r) => !deleteAllowed(r.path, w.uid))
				if (bad) { log.push('refused delete ' + bad.path); throw { code: 'permission-denied' } }
				for (const r of gone) { store.delete(r.path); log.push('deleted ' + r.path) }
			},
		}
	}
	const inside = (p, col) => p.startsWith(col + '/') && p.split('/').length === col.split('/').length + 1
	w.firestore = {
		getFirestore: () => ({}),
		writeBatch: batch,
		doc: (base, ...seg) => ref((base.path ? [base.path] : []).concat(seg).join('/')),
		collection: (db, ...seg) => ({ path: seg.join('/') }),
		serverTimestamp: () => SERVER,
		getDoc: async (r) => { read(); const d = store.get(r.path); return { exists: () => !!d, data: () => Object.assign({}, d) } },
		setDoc: async (r, d) => write(r, Object.assign({}, d)),
		addDoc: async (col, d) => write(ref(col.path + '/auto' + ++w.ids), Object.assign({}, d)),
		updateDoc: async (r, d) => write(r, Object.assign({}, store.get(r.path), d)),
		orderBy: (k, dir) => ({ orderBy: k, dir }), limit: (n) => ({ limit: n }), where: (k, op, v) => ({ where: [k, op, v] }),
		query: (col, ...c) => Object.assign({ col }, ...c),
		getDocs: async (q) => {
			read()
			const rows = [...store].filter(([p]) => inside(p, q.col.path))
			rows.sort((a, b) => b[1].score - a[1].score)
			return { docs: rows.slice(0, q.limit).map(([p, d]) => ({ id: p.split('/').pop(), data: () => Object.assign({}, d) })) }
		},
		getCountFromServer: async (q) => {
			read()
			const [k, , v] = q.where
			const n = [...store].filter(([p, d]) => inside(p, q.col.path) && d[k] > v).length
			return { data: () => ({ count: n }) }
		},
	}
	let onUser = null
	w.auth = {
		getAuth: () => ({ get currentUser() { return w.uid ? { uid: w.uid, displayName: 'secret name' } : null } }),
		onAuthStateChanged: (a, f) => { onUser = f; f(a.currentUser) },
		getRedirectResult: async () => null,
		GoogleAuthProvider: function () { this.setCustomParameters = () => { } },
		signOut: async () => w.signIn(null),
		deleteUser: async () => {
			if (w.stale) throw { code: 'auth/requires-recent-login' }
			w.gone.push(w.uid)
			w.signIn(null)
		},
	}
	w.gone = []
	w.signIn = (uid) => { w.uid = uid; onUser && onUser(uid ? { uid } : null) }
	w.appCheck = []
	return w
}

async function boot(w, config) {
	const text = fs.readFileSync(path.join(__dirname, '../web/online.js'), 'utf8').replace(/\bimport\(/g, '__imp(')
	const modules = {
		'firebase-app.js': { initializeApp: (c) => { w.config = c; return {} } },
		'firebase-auth.js': w.auth,
		'firebase-firestore.js': w.firestore,
		'firebase-analytics.js': { isSupported: async () => false },
		'firebase-app-check.js': {
			ReCaptchaV3Provider: function (k) { this.kind = 'v3'; this.key = k },
			ReCaptchaEnterpriseProvider: function (k) { this.kind = 'enterprise'; this.key = k },
			initializeAppCheck: (app, o) => w.appCheck.push(o.provider.kind + ':' + o.provider.key),
		},
	}
	const window = {}
	const date = class extends Date { static now() { return w.now } }
	w.imports = []
	vm.runInNewContext(text, { window, Date: date, Math, JSON, String, Object, Array, Promise, console, crypto: globalThis.crypto, TextEncoder,
		__imp: async (u) => { w.imports.push(u.split('/').pop()); return modules[u.split('/').pop()] } })
	const on = window.toyOnline
	on.start(config || '{}', false)
	await settle()
	return on
}
// Waits until the stand-in has seen no call for a while (the check sum runs on a worker thread, slow on a busy machine).
let calls = 0
const settle = async () => {
	let last = -1, still = 0
	while (still < 6) {
		await new Promise((r) => setTimeout(r, 25))
		still = calls === last ? still + 1 : 0
		last = calls
	}
}
const events = (on, kind) => JSON.parse(on.poll()).events.filter((e) => e.kind === kind)
const wrote = (w) => w.log.filter((l) => l.startsWith('wrote')).length

// The board's records as tools/review_board.cjs decodes them from Firestore.
const records = (w) => [...w.store].filter(([p]) => p.startsWith('scores/') || p.startsWith('weeks/')).map(([p, d]) => {
	const parts = p.split('/')
	return Object.assign({}, d, { path: p, uid: parts[parts.length - 1], week: parts[0] === 'weeks' ? parts[1] : '' })
})

;(async () => {
	const w = world()
	const on = await boot(w)
	expect('starts ready with no user, App Check off by default', JSON.parse(on.poll()).ready && !w.imports.includes('firebase-app-check.js'))
	let wk = WEEK(w.now)
	const stats = (time, kills, more) => Object.assign({ time, kills, dashes: Math.ceil(kills / 1.5), hits: 3, skills: 2, coins: kills * 5, ver: 'web-2026.12' }, more)
	const runA = { name: '감자', score: 900, wave: 4, hero: 0, lv: 7, tre: ['bird:2', 'key:4'], run: stats(50, 20) }

	on.submitScore(JSON.stringify(runA), true)
	await settle()
	expect('a guest writes nothing', w.store.size === 0)

	w.signIn('A')
	on.submitScore(JSON.stringify(runA), true)
	await settle()
	const a = w.store.get('scores/A')
	expect('the run goes to the all-time and this week\'s list', a && w.store.has('weeks/' + wk + '/scores/A') && events(on, 'scored').length === 1)
	expect('the record holds the row, the run\'s stats with their check sum, and the server time, nothing else',
		JSON.stringify(Object.keys(a).sort()) === JSON.stringify(['at', 'hero', 'lv', 'name', 'run', 'score', 'tre', 'wave'])
		&& a.lv === 7 && a.tre.join() === 'bird:2,key:4' && a.at === SERVER && a.run.time === 50 && a.run.kills === 20 && a.run.ver === 'web-2026.12'
		&& a.run.sum === Review.sumOf(Object.assign({}, a, { uid: 'A' })) && /^[0-9a-f]{64}$/.test(a.run.sum))

	w.now += 3000
	on.submitScore(JSON.stringify({ name: '감자왕', score: 500, wave: 3, hero: 2, run: stats(30, 10) }), true)
	await settle()
	const b = w.store.get('scores/A')
	expect('a lower score only carries the new name', b.score === 900 && b.hero === 0 && b.lv === 7 && b.name === '감자왕' && !w.log.some((l) => l.startsWith('refused')))

	w.now += 3000
	on.submitScore(JSON.stringify({ name: '감자왕', score: 1200, wave: 6, hero: 1 }), true)
	await settle()
	const c = w.store.get('scores/A')
	expect('a better score replaces the record, an old-style one without level, treasures or stats too', c.score === 1200 && c.hero === 1 && !('lv' in c) && !('tre' in c) && !('run' in c))

	const before = wrote(w)
	w.now += 3000
	on.submitScore(JSON.stringify({ name: '감자왕', score: 1200, wave: 6, hero: 1 }), false)
	await settle()
	expect('the same record again writes nothing', wrote(w) === before)

	on.renameScore('새이름')
	await settle()
	expect('a rename reaches both lists', w.store.get('scores/A').name === '새이름' && w.store.get('weeks/' + wk + '/scores/A').name === '새이름')

	// Nothing is turned away for looking unlikely: it goes up, and the review tool lists it.
	w.signIn('Z')
	on.submitScore(JSON.stringify({ name: '수상해', score: 900000000, wave: 3, hero: 4, run: stats(9, 4) }), true)
	await settle()
	expect('an unbelievable run is still written (the rules check only types and sizes)', w.store.get('scores/Z').score === 900000000)

	// Another player, and reads.
	w.signIn('B')
	w.now += 3000
	on.submitScore(JSON.stringify({ name: '하늘', score: 50000, wave: 20, hero: 2, lv: 20, tre: ['thunder:4'], run: stats(1200, 600) }), false)
	await settle()
	expect('a run kept for the all-time list only', w.store.has('scores/B') && !w.store.has('weeks/' + wk + '/scores/B'))
	w.signIn('A')
	events(on, 'board')
	on.board('all', 50)
	await settle()
	let got = events(on, 'board')[0]
	expect('the all-time list comes in score order, mine marked', got.list === 'all' && got.rows.length === 3 && got.rows[1].name === '하늘' && got.rows[2].me && !got.rows[0].me && got.mine === null)
	expect('rows carry no time stamp or account', got.rows.every((r) => !('at' in r) && !('uid' in r)) && got.rows[1].lv === 20 && got.rows[1].tre[0] === 'thunder:4')
	on.board('all', 1)
	await settle()
	got = events(on, 'board')[0]
	expect('below the top, my record comes with its rank', got.rows.length === 1 && got.mine && got.mine.rank === 3 && got.mine.me && got.mine.name === '새이름')
	on.board('week', 50)
	await settle()
	got = events(on, 'board')[0]
	expect('this week\'s list has only this week\'s runs', got.list === 'week' && got.rows.length === 2 && got.rows.some((r) => r.me))
	w.signIn(null)
	on.board('all', 50)
	await settle()
	got = events(on, 'board')[0]
	expect('a guest reads the list with nothing marked as theirs', got.rows.length === 3 && got.rows.every((r) => !r.me) && got.mine === null)

	// The review tool on what the game wrote, plus two hand-made records.
	w.store.set('scores/H', { name: '손댐', score: 700, wave: 4, hero: 0, at: SERVER, run: Object.assign(stats(40, 20), { sum: 'f'.repeat(64) }) })
	w.store.set('weeks/' + wk + '/scores/B', { name: '하늘', score: 90000, wave: 20, hero: 2, at: SERVER })
	const rows = Review.review(records(w))
	const by = (path) => rows.find((q) => q.record.path === path)
	expect('the review tool puts the unbelievable run first, for its score', rows[0].record.path.endsWith('/Z') && rows[0].points >= 50 && rows[0].reasons[0][1].includes('점수'))
	expect('a hand-edited record is listed for its check sum', by('scores/H').points >= 40 && by('scores/H').reasons.some((s) => s[1].includes('검증값')))
	expect('a weekly score above the all-time one is listed', by('weeks/' + wk + '/scores/B').reasons.some((s) => s[1].includes('전체 기록')))
	expect('honest runs from the game get no points', by('scores/B').points === 0 && by('weeks/' + wk + '/scores/A').points <= 2)
	expect('a record from before the stats gets only a small note', by('scores/A').points === 2)
	expect('each listed record links to its document in the console', Review.consoleUrl('dashdash-bdb04', 'weeks/' + wk + '/scores/Z')
		=== 'https://console.firebase.google.com/project/dashdash-bdb04/firestore/databases/-default-/data/~2Fweeks~2F' + wk + '~2Fscores~2FZ')
	const page = Review.html([{ points: 9, reasons: [[9, '<b>x</b>']], record: { name: '<img src=x onerror=alert(1)>', score: 1, wave: 1, path: 'scores/Q', run: {} } }], 'p', 'now')
	expect('the HTML report shows names as text, never as markup', !page.includes('<img') && page.includes('&lt;img') && !page.includes('<b>x'))
	const rest = { name: 'projects/p/databases/(default)/documents/weeks/2919/scores/U1', fields: { name: { stringValue: '감자' }, score: { integerValue: '1200' },
		wave: { integerValue: '6' }, hero: { integerValue: '1' }, at: { timestampValue: '2026-12-19T00:00:00Z' }, tre: { arrayValue: { values: [{ stringValue: 'bird:2' }] } },
		run: { mapValue: { fields: { time: { integerValue: '90' }, ver: { stringValue: 'web-2026.12' } } } } } }
	const d = Review.decode(rest)
	expect('a Firestore REST document reads back as the game wrote it', d.uid === 'U1' && d.week === '2919' && d.path === 'weeks/2919/scores/U1' && d.score === 1200
		&& d.tre[0] === 'bird:2' && d.run.time === 90 && d.run.ver === 'web-2026.12')

	// A new week: last week's list is closed, this week's starts empty.
	w.signIn('A')
	const last = wk
	w.now = Date.UTC(2026, 11, 20, 15) // Monday 21 December 00:00 in Korea
	wk = WEEK(w.now)
	expect('the week turns on Monday 00:00 in Korea', wk === String(+last + 1) && WEEK(w.now - 1) === last)
	on.submitScore(JSON.stringify({ name: '새이름', score: 300, wave: 2, hero: 0, run: stats(30, 8) }), true)
	await settle()
	expect('a low score still opens the new week', w.store.get('weeks/' + wk + '/scores/A').score === 300 && w.store.get('scores/A').score === 1200)

	// The stand-in refuses what the rules refuse.
	const t0 = w.now
	const ok = { name: '감자', score: 10, wave: 1, hero: 0, run: stats(5, 2) }
	const refused = (p, uid, next, old, oldAt) => !allowed(p, uid, w.now, Object.assign({ at: SERVER }, next), old || null, oldAt)
	expect('rules: a plain record is taken, with or without stats', !refused('scores/E', 'E', ok) && !refused('scores/E', 'E', { name: '감자', score: 10, wave: 1, hero: 0 }))
	expect('rules: another account, no account, wrong week', refused('scores/E', 'B', ok) && refused('scores/E', null, ok) && refused('weeks/' + last + '/scores/E', 'E', ok))
	expect('rules: bad fields', refused('scores/E', 'E', { ...ok, name: '' }) && refused('scores/E', 'E', { ...ok, name: '가나다라마바사아자' })
		&& refused('scores/E', 'E', { ...ok, score: -1 }) && refused('scores/E', 'E', { ...ok, score: CAP }) && refused('scores/E', 'E', { ...ok, score: 1.5 })
		&& refused('scores/E', 'E', { ...ok, hero: 64 }) && refused('scores/E', 'E', { ...ok, lv: 21 }) && refused('scores/E', 'E', { ...ok, lv: 0 })
		&& refused('scores/E', 'E', { ...ok, tre: ['bird:6'] }) && refused('scores/E', 'E', { ...ok, tre: ['a:1', 'b:1', 'c:1', 'd:1'] }) && refused('scores/E', 'E', { ...ok, uid: 'E' }))
	expect('rules: run stats must be whole counts, known keys, short strings', refused('scores/E', 'E', { ...ok, run: { ...ok.run, kills: -1 } })
		&& refused('scores/E', 'E', { ...ok, run: { ...ok.run, time: '5' } }) && refused('scores/E', 'E', { ...ok, run: { ...ok.run, email: 'x' } })
		&& refused('scores/E', 'E', { ...ok, run: { ...ok.run, ver: 'v'.repeat(33) } }) && refused('scores/E', 'E', { ...ok, run: [1] }))
	expect('rules: the score cap is very wide', !refused('scores/E', 'E', { ...ok, score: CAP - 1, wave: 1 }) && CAP >= 1e9)
	expect('rules: a lower score that changes more than the name', refused('scores/E', 'E', { ...ok, score: 5, hero: 3 }, { ...ok, score: 9, at: SERVER }, t0 - 10000))
	expect('rules: two writes to a record inside 2 seconds', refused('scores/E', 'E', { ...ok, score: 12 }, { ...ok, at: SERVER }, t0 - 1000)
		&& !refused('scores/E', 'E', { ...ok, score: 12 }, { ...ok, at: SERVER }, t0 - 2500))
	const named = (name) => !refused('scores/E', 'E', { ...ok, name })
	expect('rules: the worst words and official names are refused, spaced or marked too',
		['시발', '시1발', '시 발', '씨.발', 'ㅅㅂ', '병신', 'FUCK', 'f u c k', 's.h.i.t', '운영자', 'Admin', 'official'].every((x) => !named(x)))
	expect('rules: clean names pass (GM is only refused by the game)', ['감자', '수박', '사비', '시바견', 'class', 'grape', '탐험가', 'GM감자'].every(named))
	expect('rules: a rename to a bad name is refused', refused('scores/E', 'E', { ...ok, name: '개새끼' }, { ...ok, at: SERVER }, t0 - 9000))

	// Ratings.
	w.signIn(null)
	on.feedback(JSON.stringify({ stars: 4, text: '재밌어요', version: 'web-2026.12', hero: 0, wave: 3 }))
	await settle()
	expect('a guest\'s rating is added under a new id', w.store.get('feedback/auto1') && w.store.get('feedback/auto1').uid === '')
	w.signIn('A')
	on.feedback(JSON.stringify({ stars: 5, text: '좋아요', version: 'web-2026.12', hero: 1, wave: 9 }))
	await settle()
	expect('a signed-in rating sits under the account', w.store.get('feedback/A').stars === 5 && w.store.get('feedback/A').uid === 'A')
	const refusedNow = () => w.log.filter((l) => l.startsWith('refused')).length
	let n = refusedNow()
	on.feedback(JSON.stringify({ stars: 1, text: '또', version: 'web-2026.12', hero: 1, wave: 9 }))
	await settle()
	w.now += 61000
	on.feedback(JSON.stringify({ stars: 3, text: '다시', version: 'web-2026.12', hero: 1, wave: 9 }))
	await settle()
	expect('a rating is replaced at most once a minute', refusedNow() === n + 1 && w.store.get('feedback/A').stars === 3)
	const fb = { stars: 3, text: '', version: 'x', hero: 0, wave: 0, at: SERVER }
	expect('rules: a guest cannot rate as an account, nor an account as another', !allowed('feedback/A', null, w.now, { ...fb, uid: 'A' }, null, 0)
		&& !allowed('feedback/A', 'B', w.now, { ...fb, uid: 'A' }, null, 0) && !allowed('feedback/x', null, w.now, { ...fb, uid: '', text: 'x'.repeat(101) }, null, 0))

	// Cloud saves.
	on.save('{"best":3}')
	await settle()
	n = refusedNow()
	on.save('{"best":4}')
	await settle()
	w.now += 1500
	on.save('{"best":5}')
	await settle()
	expect('a cloud save is written at most once a second, only to the own account', refusedNow() === n + 1 && w.store.get('users/A').save === '{"best":5}'
		&& !allowed('users/A', 'B', w.now, { save: '', at: 1, by: SERVER }, null, 0))

	w.offline = true
	on.board('all', 50)
	await settle()
	got = events(on, 'board')[0]
	expect('a read that fails says so', got.failed === 'unavailable' && !got.rows)

	// 계정 삭제: the save, the rating and the records on every board go in one batch, then the account.
	w.offline = false
	const mine = () => [...w.store.keys()].filter((p) => p.endsWith('/A'))
	expect('before deleting, the account has a save, a rating and records', mine().some((p) => p.startsWith('users/')) && mine().some((p) => p.startsWith('weeks/')))
	expect('rules: nobody deletes another account\'s record, and a guest deletes nothing', !deleteAllowed('scores/A', 'B') && !deleteAllowed('users/A', null) && !deleteAllowed('deletion_requests/x', 'A'))
	w.stale = true
	on.deleteAccount()
	await settle()
	got = events(on, 'deleted')[0]
	expect('when Google wants a fresh sign-in, the records are gone and the player is signed out to ask again', got && got.ok && got.auth === false && mine().length === 0 && w.uid === null && w.gone.length === 0)
	w.stale = false
	w.signIn('A')
	on.save('{"best":1}')
	await settle()
	on.deleteAccount()
	await settle()
	got = events(on, 'deleted')[0]
	expect('signed in again, 계정 삭제 removes the records and the account', got && got.ok && got.auth === true && mine().length === 0 && w.gone.join() === 'A' && w.uid === null)
	expect('other players\' records stay', [...w.store.keys()].some((p) => p.startsWith('scores/') && !p.endsWith('/A')))

	// App Check, only when online.json asks for it, before anything else, and kept out of the app's config.
	const w2 = world()
	await boot(w2, JSON.stringify({ apiKey: 'k', appCheck: { provider: 'v3', key: 'site' } }))
	expect('App Check starts with its site key when online.json names one', w2.appCheck.join() === 'v3:site' && w2.imports.indexOf('firebase-app-check.js') < w2.imports.indexOf('firebase-auth.js') && !('appCheck' in w2.config))

	console.log('online board checks: %d failed', failed)
	process.exit(failed ? 1 : 0)
})()

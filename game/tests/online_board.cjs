// The online board in web/online.js against an in-memory stand-in for Firestore and Auth. No network.
// The stand-in refuses writes the way release/firestore.rules scores and weeks are meant to (a copy of those
// rules in JS, so keep the two in step), so this checks what the game writes, not the rules file itself.
// Run: node tests/online_board.cjs
const fs = require('fs'), path = require('path'), vm = require('vm')
let failed = 0
const expect = (what, ok) => { if (!ok) failed++; console.log((ok ? 'ok    ' : 'FAIL  ') + what) }

const SERVER = { server: 'time' }
const WEEK = (ms) => String(Math.floor((ms - 313200000) / 604800000))
// What the rules allow, written out again.
const TRE = /^[a-z]{1,12}:[1-5]$/
function scoreOk(d) {
	const keys = Object.keys(d), need = ['name', 'score', 'wave', 'hero', 'at'], may = need.concat(['lv', 'tre'])
	const int = (v, lo, hi) => Number.isInteger(v) && v >= lo && v < hi
	return need.every((k) => keys.includes(k)) && keys.every((k) => may.includes(k))
		&& typeof d.name === 'string' && [...d.name].length >= 1 && [...d.name].length <= 8
		&& int(d.score, 1, 1e9) && int(d.wave, 0, 1e5) && int(d.hero, 0, 64) && d.at === SERVER
		&& (!('lv' in d) || int(d.lv, 1, 21))
		&& (!('tre' in d) || (Array.isArray(d.tre) && d.tre.length <= 3 && d.tre.every((t) => typeof t === 'string' && TRE.test(t))))
}
function allowed(p, uid, now, next, old) {
	const parts = p.split('/')
	const id = parts[parts.length - 1]
	if (parts.length === 4 && parts[1] !== WEEK(now)) return false
	if (!uid || uid !== id || !scoreOk(next)) return false
	if (!old) return true
	const changed = Object.keys(Object.assign({}, old, next)).filter((k) => JSON.stringify(old[k]) !== JSON.stringify(next[k]))
	return next.score > old.score || changed.every((k) => k === 'name' || k === 'at')
}

function world() {
	const store = new Map(), log = []
	const w = { store, log, uid: null, now: Date.UTC(2026, 11, 19, 12), offline: false }
	const ref = (p) => ({ path: p, id: p.split('/').pop() })
	const write = async (r, next) => {
		if (w.offline) throw { code: 'unavailable' }
		const old = store.get(r.path) || null
		if (!allowed(r.path, w.uid, w.now, next, old)) { log.push('refused ' + r.path); throw { code: 'permission-denied' } }
		store.set(r.path, next)
		log.push('wrote ' + r.path)
	}
	const read = () => { if (w.offline) throw { code: 'unavailable' } }
	w.firestore = {
		getFirestore: () => ({}),
		doc: (base, ...seg) => ref((base.path ? [base.path] : []).concat(seg).join('/')),
		collection: (db, ...seg) => ({ path: seg.join('/') }),
		serverTimestamp: () => SERVER,
		getDoc: async (r) => { read(); const d = store.get(r.path); return { exists: () => !!d, data: () => Object.assign({}, d) } },
		setDoc: async (r, d) => write(r, Object.assign({}, d)),
		updateDoc: async (r, d) => write(r, Object.assign({}, store.get(r.path), d)),
		orderBy: (k, dir) => ({ orderBy: k, dir }), limit: (n) => ({ limit: n }), where: (k, op, v) => ({ where: [k, op, v] }),
		query: (col, ...c) => Object.assign({ col }, ...c),
		getDocs: async (q) => {
			read()
			let rows = [...store].filter(([p]) => p.startsWith(q.col.path + '/') && p.split('/').length === q.col.path.split('/').length + 1)
			rows.sort((a, b) => b[1].score - a[1].score)
			return { docs: rows.slice(0, q.limit).map(([p, d]) => ({ id: p.split('/').pop(), data: () => Object.assign({}, d) })) }
		},
		getCountFromServer: async (q) => {
			read()
			const [k, , v] = q.where
			const n = [...store].filter(([p, d]) => p.startsWith(q.col.path + '/') && p.split('/').length === q.col.path.split('/').length + 1 && d[k] > v).length
			return { data: () => ({ count: n }) }
		},
	}
	let onUser = null
	w.auth = {
		getAuth: () => ({ get currentUser() { return w.uid ? { uid: w.uid, displayName: 'secret name' } : null } }),
		onAuthStateChanged: (a, f) => { onUser = f; f(a.currentUser) },
		getRedirectResult: async () => null,
		GoogleAuthProvider: function () { this.setCustomParameters = () => { } },
	}
	w.signIn = (uid) => { w.uid = uid; onUser && onUser(uid ? { uid } : null) }
	return w
}

async function boot(w) {
	const text = fs.readFileSync(path.join(__dirname, '../web/online.js'), 'utf8').replace(/\bimport\(/g, '__imp(')
	const modules = {
		'firebase-app.js': { initializeApp: () => ({}) },
		'firebase-auth.js': w.auth,
		'firebase-firestore.js': w.firestore,
		'firebase-analytics.js': { isSupported: async () => false },
	}
	const window = {}
	const date = class extends Date { static now() { return w.now } }
	vm.runInNewContext(text, { window, Date: date, Math, JSON, String, Object, Array, Promise, console, __imp: async (u) => modules[u.split('/').pop()] })
	const on = window.toyOnline
	on.start('{}', false)
	await settle()
	return on
}
const settle = () => new Promise((r) => setTimeout(r, 20))
const events = (on, kind) => JSON.parse(on.poll()).events.filter((e) => e.kind === kind)

;(async () => {
	const w = world()
	const on = await boot(w)
	expect('starts ready with no user', JSON.parse(on.poll()).ready)
	const wk = WEEK(w.now)

	on.submitScore(JSON.stringify({ name: '감자', score: 900, wave: 4, hero: 0, lv: 7, tre: ['bird:2', 'key:4'] }), true)
	await settle()
	expect('a guest writes nothing', w.store.size === 0)

	w.signIn('A')
	on.submitScore(JSON.stringify({ name: '감자', score: 900, wave: 4, hero: 0, lv: 7, tre: ['bird:2', 'key:4'] }), true)
	await settle()
	const a = w.store.get('scores/A')
	expect('the run goes to the all-time and this week\'s list', a && w.store.has('weeks/' + wk + '/scores/A') && events(on, 'scored').length === 1)
	expect('the record holds hero, level, treasures and the server time, nothing else', JSON.stringify(Object.keys(a).sort()) === JSON.stringify(['at', 'hero', 'lv', 'name', 'score', 'tre', 'wave']) && a.lv === 7 && a.tre.join() === 'bird:2,key:4' && a.at === SERVER)

	on.submitScore(JSON.stringify({ name: '감자왕', score: 500, wave: 3, hero: 2 }), true)
	await settle()
	const b = w.store.get('scores/A')
	expect('a lower score only carries the new name', b.score === 900 && b.hero === 0 && b.lv === 7 && b.name === '감자왕' && !w.log.some((l) => l.startsWith('refused')))

	on.submitScore(JSON.stringify({ name: '감자왕', score: 1200, wave: 6, hero: 1 }), true)
	await settle()
	const c = w.store.get('scores/A')
	expect('a better score replaces the record, an old-style one without level or treasures too', c.score === 1200 && c.hero === 1 && !('lv' in c) && !('tre' in c))

	on.submitScore(JSON.stringify({ name: '감자왕', score: 1200, wave: 6, hero: 1 }), false)
	await settle()
	expect('the same record again writes nothing', w.log.filter((l) => l.startsWith('wrote')).length === 6)

	on.renameScore('새이름')
	await settle()
	expect('a rename reaches both lists', w.store.get('scores/A').name === '새이름' && w.store.get('weeks/' + wk + '/scores/A').name === '새이름')

	// Another player, and reads.
	w.signIn('B')
	on.submitScore(JSON.stringify({ name: '하늘', score: 5000, wave: 20, hero: 2, lv: 20, tre: ['thunder:4'] }), false)
	await settle()
	expect('a run kept for the all-time list only', w.store.has('scores/B') && !w.store.has('weeks/' + wk + '/scores/B'))
	w.signIn('A')
	events(on, 'board')
	on.board('all', 50)
	await settle()
	let got = events(on, 'board')[0]
	expect('the all-time list comes in score order, mine marked', got.list === 'all' && got.rows.length === 2 && got.rows[0].name === '하늘' && got.rows[1].me && !got.rows[0].me && got.mine === null)
	expect('rows carry only what a row shows', got.rows.every((r) => !('at' in r) && !('uid' in r)) && got.rows[0].lv === 20 && got.rows[0].tre[0] === 'thunder:4')
	on.board('all', 1)
	await settle()
	got = events(on, 'board')[0]
	expect('below the top, my record comes with its rank', got.rows.length === 1 && got.mine && got.mine.rank === 2 && got.mine.me && got.mine.name === '새이름')
	on.board('week', 50)
	await settle()
	got = events(on, 'board')[0]
	expect('this week\'s list has only this week\'s runs', got.list === 'week' && got.rows.length === 1 && got.rows[0].me)
	w.signIn(null)
	on.board('all', 50)
	await settle()
	got = events(on, 'board')[0]
	expect('a guest reads the list with nothing marked as theirs', got.rows.length === 2 && got.rows.every((r) => !r.me) && got.mine === null)

	// A new week: last week's list is closed, this week's starts empty.
	w.signIn('A')
	const last = wk
	w.now = Date.UTC(2026, 11, 20, 15) // Monday 21 December 00:00 in Korea
	expect('the week turns on Monday 00:00 in Korea', WEEK(w.now) === String(+last + 1) && WEEK(w.now - 1) === last)
	on.submitScore(JSON.stringify({ name: '새이름', score: 300, wave: 2, hero: 0 }), true)
	await settle()
	expect('a low score still opens the new week', w.store.get('weeks/' + WEEK(w.now) + '/scores/A').score === 300 && w.store.get('scores/A').score === 1200)

	// The stand-in refuses what the rules refuse.
	const refused = (p, uid, next, old) => !allowed(p, uid, w.now, Object.assign({ at: SERVER }, next), old)
	const ok = { name: '감자', score: 10, wave: 1, hero: 0 }
	expect('rules: another account, no account, wrong week', refused('scores/A', 'B', ok) && refused('scores/A', null, ok) && refused('weeks/' + last + '/scores/A', 'A', ok))
	expect('rules: bad fields', refused('scores/A', 'A', { ...ok, name: '' }) && refused('scores/A', 'A', { ...ok, name: '가나다라마바사아자' }) && refused('scores/A', 'A', { ...ok, score: 0 })
		&& refused('scores/A', 'A', { ...ok, hero: 64 }) && refused('scores/A', 'A', { ...ok, lv: 21 }) && refused('scores/A', 'A', { ...ok, lv: 0 })
		&& refused('scores/A', 'A', { ...ok, tre: ['bird:6'] }) && refused('scores/A', 'A', { ...ok, tre: ['a:1', 'b:1', 'c:1', 'd:1'] }) && refused('scores/A', 'A', { ...ok, uid: 'A' }))
	expect('rules: a lower score that changes more than the name', refused('scores/A', 'A', { ...ok, score: 5, hero: 3 }, { ...ok, at: SERVER }))
	expect('rules: an old-style record without level or treasures is fine', !refused('scores/A', 'A', ok))

	w.offline = true
	on.board('all', 50)
	await settle()
	got = events(on, 'board')[0]
	expect('a read that fails says so', got.failed === 'unavailable' && !got.rows)

	console.log('online board checks: %d failed', failed)
	process.exit(failed ? 1 : 0)
})()

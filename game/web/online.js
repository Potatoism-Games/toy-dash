// Google sign-in, cloud save, play events, ratings and the online board for the web build.
// src/online.gd runs this text only on the web and only when online.json holds a config.
// Every call fails quietly: the game never waits on the network.
(function () {
	if (window.toyOnline) return
	const SDK = 'https://www.gstatic.com/firebasejs/13.5.0/'
	const state = { ready: false, failed: '', user: null, events: [] }
	let app = null, auth = null, authApi = null, db = null, dbApi = null, analytics = null, analyticsApi = null
	let consent = true
	const tell = (kind, more) => state.events.push(Object.assign({ kind }, more || {}))
	// Weekly boards start on Monday 00:00 in Korea (UTC+9). release/firestore.rules works out the same number
	// from the server's clock, so a write with a wrong week is refused.
	const WEEK_MS = 604800000, WEEK_FROM = 313200000
	const week = (ms) => String(Math.floor((ms - WEEK_FROM) / WEEK_MS))
	// The first week the boards could hold a record (2026-11-23). 계정 삭제 clears this account's record in every week since.
	const FIRST_WEEK = 2968
	// The fields a record holds: the row and the run's stats. The server time stays on the server.
	const row = (d) => {
		const out = { name: d.name, score: d.score, wave: d.wave, hero: d.hero }
		if (d.run && typeof d.run === 'object') out.run = d.run
		if (d.lv !== undefined) out.lv = d.lv
		if (Array.isArray(d.tre)) out.tre = d.tre
		return out
	}
	// A run's check sum: SHA-256 of "score|wave|hero|time|kills|dashes|hits|skills|coins|uid|SUM_SALT" in lower-case
	// hex, kept in run.sum. tools/review_board.cjs works it out again and lists a record whose numbers were edited by
	// hand. The salt is public (this file ships with the game): it shows casual edits, not a rewritten client.
	const SUM_SALT = 'toy-dash-board-1'
	const sum = async (r, uid) => {
		const x = r.run
		const text = [r.score, r.wave, r.hero, x.time, x.kills, x.dashes, x.hits, x.skills, x.coins, uid, SUM_SALT].map(String).join('|')
		const bytes = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)))
		return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('')
	}
	// Finished runs are written one after another, so two quick ones never race on the same record.
	let line = Promise.resolve()
	const queue = (work) => { line = line.then(work, work); return line }
	const quiet = (p) => p.catch((e) => { tell('error', { code: String((e && e.code) || e) }) })

	async function firestore() {
		if (db) return db
		dbApi = await import(SDK + 'firebase-firestore.js')
		db = dbApi.getFirestore(app)
		return db
	}

	async function startAnalytics() {
		if (analytics || !consent || !app) return
		analyticsApi = await import(SDK + 'firebase-analytics.js')
		if (!(await analyticsApi.isSupported())) return
		analytics = analyticsApi.getAnalytics(app)
	}

	window.toyOnline = {
		start(configText, wantConsent) {
			consent = !!wantConsent
			quiet((async () => {
				const config = JSON.parse(configText)
				// online.json "appCheck": {"provider": "v3" or "enterprise", "key": site key}. Missing or empty: off.
				const check = config.appCheck
				delete config.appCheck
				const core = await import(SDK + 'firebase-app.js')
				app = core.initializeApp(config)
				// App Check goes first, so every request after it carries a token (Firebase console > App Check).
				if (check && check.key) {
					const ac = await import(SDK + 'firebase-app-check.js')
					const Provider = check.provider === 'enterprise' ? ac.ReCaptchaEnterpriseProvider : ac.ReCaptchaV3Provider
					ac.initializeAppCheck(app, { provider: new Provider(check.key), isTokenAutoRefreshEnabled: true })
					tell('appcheck')
				}
				authApi = await import(SDK + 'firebase-auth.js')
				auth = authApi.getAuth(app)
				auth.languageCode = 'ko'
				authApi.onAuthStateChanged(auth, (u) => {
					state.user = u ? { uid: u.uid, name: u.displayName || '' } : null
					tell('user')
				})
				// Finishes a sign-in that had to leave the page.
				authApi.getRedirectResult(auth).catch((e) => tell('error', { code: String(e.code || e) }))
				state.ready = true
				tell('ready')
				await startAnalytics()
			})())
		},

		// Godot reads the state and the events since the last call.
		poll() {
			const out = JSON.stringify({ ready: state.ready, user: state.user, events: state.events })
			state.events = []
			return out
		},

		signIn() {
			if (!auth) return
			const provider = new authApi.GoogleAuthProvider()
			provider.setCustomParameters({ prompt: 'select_account' })
			authApi.signInWithPopup(auth, provider).catch((e) => {
				const code = String(e.code || e)
				// Phones and strict browsers block the popup: go to Google and come back instead.
				if (code === 'auth/popup-blocked' || code === 'auth/operation-not-supported-in-this-environment')
					quiet(authApi.signInWithRedirect(auth, provider))
				else tell('error', { code })
			})
		},

		signOut() {
			if (auth) quiet(authApi.signOut(auth))
		},

		setConsent(on) {
			consent = !!on
			if (analytics) analyticsApi.setAnalyticsCollectionEnabled(analytics, consent)
			else if (consent) quiet(startAnalytics())
		},

		log(name, paramsText) {
			if (!analytics || !consent) return
			try { analyticsApi.logEvent(analytics, name, JSON.parse(paramsText)) } catch (e) { }
		},

		save(saveText) {
			const u = auth && auth.currentUser
			if (!u) return
			quiet((async () => {
				await firestore()
				await dbApi.setDoc(dbApi.doc(db, 'users', u.uid), { save: saveText, at: Date.now(), by: dbApi.serverTimestamp() })
				tell('saved')
			})())
		},

		load() {
			const u = auth && auth.currentUser
			if (!u) return
			quiet((async () => {
				await firestore()
				const snap = await dbApi.getDoc(dbApi.doc(db, 'users', u.uid))
				const d = snap.exists() ? snap.data() : {}
				tell('cloud', { uid: u.uid, save: typeof d.save === 'string' ? d.save : '', at: typeof d.at === 'number' ? d.at : 0 })
			})())
		},

		// One finished run. Each list keeps one record per account, its best: a better score replaces it,
		// a lower one only carries a new name. weekly: the run counts for this week's list too.
		submitScore(text, weekly) {
			const u = auth && auth.currentUser
			if (!u) return
			quiet(queue(async () => {
				const r = JSON.parse(text)
				if (r.run) r.run.sum = await sum(r, u.uid)
				await firestore()
				const refs = [dbApi.doc(db, 'scores', u.uid)]
				if (weekly) refs.push(dbApi.doc(db, 'weeks', week(Date.now()), 'scores', u.uid))
				for (const ref of refs) {
					const snap = await dbApi.getDoc(ref)
					const old = snap.exists() ? snap.data() : null
					if (!old || r.score > old.score) await dbApi.setDoc(ref, Object.assign(row(r), { at: dbApi.serverTimestamp() }))
					else if (old.name !== r.name) await dbApi.updateDoc(ref, { name: r.name, at: dbApi.serverTimestamp() })
				}
				tell('scored')
			}))
		},

		// 계정 삭제: this account's save, rating and records on every board, then the account itself. Google may ask for
		// a fresh sign-in before the account can go; the records are gone by then, and the player signs in and asks again.
		deleteAccount() {
			const u = auth && auth.currentUser
			if (!u) return
			queue(async () => {
				await firestore()
				const batch = dbApi.writeBatch(db)
				batch.delete(dbApi.doc(db, 'users', u.uid))
				batch.delete(dbApi.doc(db, 'feedback', u.uid))
				batch.delete(dbApi.doc(db, 'scores', u.uid))
				for (let w = FIRST_WEEK; w <= Number(week(Date.now())) && w < FIRST_WEEK + 490; w++)
					batch.delete(dbApi.doc(db, 'weeks', String(w), 'scores', u.uid))
				await batch.commit()
				try {
					await authApi.deleteUser(u)
					tell('deleted', { ok: true, auth: true })
				} catch (e) {
					await authApi.signOut(auth).catch(() => { })
					tell('deleted', { ok: true, auth: false, code: String((e && e.code) || e) })
				}
			}).catch((e) => tell('deleted', { ok: false, code: String((e && e.code) || e) }))
		},

		// A new name for this account's records already on the boards.
		renameScore(name) {
			const u = auth && auth.currentUser
			if (!u) return
			quiet((async () => {
				await firestore()
				for (const ref of [dbApi.doc(db, 'scores', u.uid), dbApi.doc(db, 'weeks', week(Date.now()), 'scores', u.uid)]) {
					const snap = await dbApi.getDoc(ref)
					if (snap.exists() && snap.data().name !== name) await dbApi.updateDoc(ref, { name, at: dbApi.serverTimestamp() })
				}
				tell('scored')
			})())
		},

		// The top of a list, 'all' or 'week'. A signed-in player's own record comes too, with its rank,
		// when it is below the top. Arrives as a 'board' event; failed is set when it could not be read.
		board(list, top) {
			(async () => {
				await firestore()
				const u = auth && auth.currentUser
				const col = list === 'week' ? dbApi.collection(db, 'weeks', week(Date.now()), 'scores') : dbApi.collection(db, 'scores')
				const snap = await dbApi.getDocs(dbApi.query(col, dbApi.orderBy('score', 'desc'), dbApi.limit(top)))
				const rows = snap.docs.map((d) => Object.assign(row(d.data()), { me: !!u && d.id === u.uid }))
				let mine = null
				if (u && !rows.some((r) => r.me)) {
					const m = await dbApi.getDoc(dbApi.doc(col, u.uid))
					if (m.exists()) {
						const d = m.data()
						const ahead = await dbApi.getCountFromServer(dbApi.query(col, dbApi.where('score', '>', d.score)))
						mine = Object.assign(row(d), { me: true, rank: ahead.data().count + 1 })
					}
				}
				tell('board', { list, rows, mine })
			})().catch((e) => tell('board', { list, failed: String((e && e.code) || e) }))
		},

		feedback(text) {
			quiet((async () => {
				const f = JSON.parse(text)
				const u = auth && auth.currentUser
				await firestore()
				const data = {
					stars: f.stars, text: f.text, version: f.version, hero: f.hero, wave: f.wave,
					uid: u ? u.uid : '', at: dbApi.serverTimestamp(),
				}
				// A signed-in player's rating replaces their last one (one per account); a guest's is added.
				if (u) await dbApi.setDoc(dbApi.doc(db, 'feedback', u.uid), data)
				else await dbApi.addDoc(dbApi.collection(db, 'feedback'), data)
				tell('feedback')
			})())
		},
	}
})()

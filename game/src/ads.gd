extends RefCounted
## Rewarded ads through the AdMob plugin, on the Android build only: one revive and one coin doubling per run,
## always the player's choice. No forced ads. The plugin's scripts are loaded by path, so this file parses
## (and the web build runs) without them. The real unit id is in android.json and only release exports use it;
## debug builds and builds without that file use Google's public test unit, which never pays out.
## Owning the "noads" pack gives the reward straight away without an ad.

const CONFIG := "res://android.json"
const API := "res://addons/admob/gdscript/src/api/"
## Google's public test unit for rewarded ads.
const TEST_UNIT := "ca-app-pub-3940256099942544/5224354917"
## Seconds before loading again after a failed load.
const RETRY := 30.0

var game: Node
## A stand-in that rewards at once, for checks and screenshots.
var fake := false

var _unit := TEST_UNIT
var _on := false
var _loader: Object
var _ad: Object
var _loading := false
var _retry := 0.0
var _earned := false
var _then := Callable()


func setup(owner: Node) -> void:
	game = owner
	if not OS.has_feature("android") or not ResourceLoader.exists(API + "MobileAds.gd"):
		return
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG)) if FileAccess.file_exists(CONFIG) else null
	# Debug builds (MuMu, phones on the desk) keep the test unit: Google flags real ads shown to developers.
	if not OS.is_debug_build() and config is Dictionary and str(config.get("ad_rewarded", "")).begins_with("ca-app-pub-"):
		_unit = str(config.ad_rewarded)
	var done: Object = load(API + "listeners/OnInitializationCompleteListener.gd").new()
	done.on_initialization_complete = func(_status: Variant) -> void:
		_on = true
		_load()
	load(API + "MobileAds.gd").initialize(done)


## Called every frame by main.gd.
func tick(dt: float) -> void:
	if _on and not _ad and not _loading:
		_retry -= dt
		if _retry <= 0:
			_load()


## A reward can be given now: an ad is loaded, or the player owns the no-ads pack.
func can_show() -> bool:
	return fake or no_ads() or _ad != null


func no_ads() -> bool:
	return game != null and game.bought.has("noads")


## Plays an ad, then calls then_do once the player has earned the reward and closed it.
func show(kind: String, then_do: Callable) -> void:
	if fake or no_ads():
		game.online.log_event("ad_reward", {"kind": kind, "skip": true})
		then_do.call()
		return
	if not _ad:
		return
	_earned = false
	_then = then_do
	var reward: Object = load(API + "listeners/OnUserEarnedRewardListener.gd").new()
	reward.on_user_earned_reward = func(_item: Variant) -> void:
		_earned = true
	game.online.log_event("ad_reward", {"kind": kind})
	_ad.show(reward)


func _load() -> void:
	if _loading or _ad:
		return
	_loading = true
	if not _loader:
		_loader = load(API + "RewardedAdLoader.gd").new()
	var cb: Object = load(API + "listeners/RewardedAdLoadCallback.gd").new()
	cb.on_ad_loaded = func(ad: Object) -> void:
		_loading = false
		_ad = ad
		var full: Object = load(API + "listeners/FullScreenContentCallback.gd").new()
		full.on_ad_dismissed_full_screen_content = _closed
		full.on_ad_failed_to_show_full_screen_content = func(_error: Variant) -> void:
			_earned = false
			_closed()
		_ad.full_screen_content_callback = full
	cb.on_ad_failed_to_load = func(_error: Variant) -> void:
		_loading = false
		_retry = RETRY
	_loader.load(_unit, load(API + "core/AdRequest.gd").new(), cb)


## The ad is gone: reward if it was earned, then free it and load the next one.
func _closed() -> void:
	if _ad:
		_ad.destroy()
	_ad = null
	_retry = 1.0
	var go := _then
	_then = Callable()
	if _earned and go.is_valid():
		go.call_deferred()

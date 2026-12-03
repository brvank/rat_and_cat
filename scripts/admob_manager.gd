class_name AdMobManager
extends Node

signal ad_availability_changed(is_ready: bool, status_text: String)
signal rewarded_ad_started
signal reward_earned
signal rewarded_ad_finished(earned: bool, message: String)
signal privacy_options_changed(required: bool)

const ANDROID_APP_ID := "ca-app-pub-8757366923362108~5410686182"
const REWARDED_AD_UNIT_ID := "ca-app-pub-8757366923362108/5487366943"
const MAX_RETRY_DELAY := 60.0

var _is_initialized: bool = false
var _is_loading: bool = false
var _is_showing: bool = false
var _earned_current_ad: bool = false
var _retry_attempt: int = 0

var _rewarded_ad: RewardedAd = null
var _init_listener: OnInitializationCompleteListener
var _load_callback: RewardedAdLoadCallback
var _content_callback: FullScreenContentCallback
var _reward_listener: OnUserEarnedRewardListener
var _retry_timer: Timer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_callbacks()
	_retry_timer = Timer.new()
	_retry_timer.one_shot = true
	_retry_timer.timeout.connect(_on_retry_timeout)
	add_child(_retry_timer)

	if not is_sdk_supported():
		ad_availability_changed.emit(false, "Ads unavailable on this platform")
		return

	_start_consent_and_init()


func _exit_tree() -> void:
	if _rewarded_ad != null:
		_rewarded_ad.destroy()
		_rewarded_ad = null


func is_sdk_supported() -> bool:
	var os_name := OS.get_name()
	if os_name == "Android" or os_name == "iOS":
		return Engine.has_singleton("PoingGodotAdMob")
	return OS.has_feature("editor")


func is_ad_ready() -> bool:
	return _rewarded_ad != null and not _is_showing


func is_loading() -> bool:
	return _is_loading


func preload_rewarded_ad() -> void:
	if not is_sdk_supported() or not _is_initialized:
		return
	if _rewarded_ad != null or _is_loading or _is_showing:
		return

	_is_loading = true
	ad_availability_changed.emit(false, "Loading ad...")
	var loader := RewardedAdLoader.new()
	loader.load(REWARDED_AD_UNIT_ID, AdRequest.new(), _load_callback)


func show_rewarded_ad() -> bool:
	if not is_sdk_supported():
		rewarded_ad_finished.emit(false, "Rewarded ads are only available on Android.")
		return false

	if _is_showing:
		return false

	if _rewarded_ad == null:
		if _is_initialized and not _is_loading:
			preload_rewarded_ad()
		return false

	_is_showing = true
	_earned_current_ad = false
	rewarded_ad_started.emit()
	_rewarded_ad.show(_reward_listener)
	return true


func show_privacy_options() -> void:
	if not Engine.has_singleton("PoingGodotAdMobUserMessagingPlatform"):
		return
	UserMessagingPlatform.show_privacy_options_form(func(_error: FormError) -> void:
		_emit_privacy_options_status()
	)


func _setup_callbacks() -> void:
	_init_listener = OnInitializationCompleteListener.new()
	_init_listener.on_initialization_complete = _on_initialization_complete

	_load_callback = RewardedAdLoadCallback.new()
	_load_callback.on_ad_loaded = _on_ad_loaded
	_load_callback.on_ad_failed_to_load = _on_ad_failed_to_load

	_content_callback = FullScreenContentCallback.new()
	_content_callback.on_ad_dismissed_full_screen_content = _on_ad_dismissed
	_content_callback.on_ad_failed_to_show_full_screen_content = _on_ad_failed_to_show

	_reward_listener = OnUserEarnedRewardListener.new()
	_reward_listener.on_user_earned_reward = _on_user_earned_reward


func _start_consent_and_init() -> void:
	var has_ump := (
		Engine.has_singleton("PoingGodotAdMobConsentInformation")
		and Engine.has_singleton("PoingGodotAdMobUserMessagingPlatform")
	)
	if not has_ump:
		_initialize_mobile_ads()
		return

	var params := ConsentRequestParameters.new()
	UserMessagingPlatform.consent_information.update(
		params,
		_on_consent_update_success,
		_on_consent_update_failure
	)


func _on_consent_update_success() -> void:
	_emit_privacy_options_status()
	if UserMessagingPlatform.consent_information.get_is_consent_form_available():
		UserMessagingPlatform.load_consent_form(
			_on_consent_form_loaded,
			_on_consent_form_load_failed
		)
	else:
		_initialize_mobile_ads()


func _on_consent_update_failure(_error: FormError) -> void:
	_emit_privacy_options_status()
	_initialize_mobile_ads()


func _on_consent_form_loaded(form: ConsentForm) -> void:
	var status := UserMessagingPlatform.consent_information.get_consent_status()
	if status == ConsentInformation.ConsentStatus.REQUIRED:
		form.show(_on_consent_form_dismissed)
	else:
		_emit_privacy_options_status()
		_initialize_mobile_ads()


func _on_consent_form_load_failed(_error: FormError) -> void:
	_emit_privacy_options_status()
	_initialize_mobile_ads()


func _on_consent_form_dismissed(_error: FormError) -> void:
	_emit_privacy_options_status()
	_initialize_mobile_ads()


func _emit_privacy_options_status() -> void:
	if not Engine.has_singleton("PoingGodotAdMobConsentInformation"):
		privacy_options_changed.emit(false)
		return
	var req := UserMessagingPlatform.consent_information.get_privacy_options_requirement_status()
	privacy_options_changed.emit(
		req == ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED
	)


func _initialize_mobile_ads() -> void:
	if _is_initialized:
		return
	var request_config := RequestConfiguration.new()
	request_config.max_ad_content_rating = RequestConfiguration.MAX_AD_CONTENT_RATING_G
	MobileAds.set_request_configuration(request_config)
	MobileAds.initialize(_init_listener)


func _on_initialization_complete(_status: InitializationStatus) -> void:
	_is_initialized = true
	preload_rewarded_ad()


func _on_ad_loaded(ad: RewardedAd) -> void:
	_is_loading = false
	_retry_attempt = 0
	if _rewarded_ad != null:
		_rewarded_ad.destroy()
	_rewarded_ad = ad
	_rewarded_ad.full_screen_content_callback = _content_callback
	ad_availability_changed.emit(true, "Ad ready!")


func _on_ad_failed_to_load(_error: LoadAdError) -> void:
	_is_loading = false
	_rewarded_ad = null
	_retry_attempt = mini(_retry_attempt + 1, 5)
	var delay := minf(pow(2.0, float(_retry_attempt)), MAX_RETRY_DELAY)
	ad_availability_changed.emit(false, "Ad unavailable — retrying...")
	if _retry_timer:
		_retry_timer.start(delay)


func _on_retry_timeout() -> void:
	preload_rewarded_ad()


func _on_user_earned_reward(_item: RewardedItem) -> void:
	if _earned_current_ad:
		return
	_earned_current_ad = true
	reward_earned.emit()


func _on_ad_dismissed() -> void:
	var earned := _earned_current_ad
	_is_showing = false
	_earned_current_ad = false
	if _rewarded_ad != null:
		_rewarded_ad.destroy()
		_rewarded_ad = null
	var msg := (
		"All 3 lives restored!"
		if earned
		else "Finish watching the ad to restore all 3 lives."
	)
	rewarded_ad_finished.emit(earned, msg)
	preload_rewarded_ad()


func _on_ad_failed_to_show(_error: AdError) -> void:
	_is_showing = false
	_earned_current_ad = false
	if _rewarded_ad != null:
		_rewarded_ad.destroy()
		_rewarded_ad = null
	rewarded_ad_finished.emit(false, "Could not show ad right now. Try again shortly.")
	preload_rewarded_ad()

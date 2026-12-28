extends CanvasLayer

# The look is the app's, not this screen's own: the drawn ground from scripts/screen_backdrop.gd,
# the card from ScreenBackdrop.card_style(), the buttons from GameButton, the fields and tabs from
# ScreenBackdrop.style_field / style_tab. Nothing about the layout, the flow or the logic changed —
# only what it is made of.
#
# What it was: a tiled `res://art/grass.png` (one GAME's art, worn by an app-level
# screen), a black 25%-alpha panel with a hard black border, tab buttons drawn as a yellow 3px
# outline open at the bottom over a form panel with a yellow 3px outline open at the top, and
# near-black flat rectangles for the text fields. It matched no other screen in the app, including
# the menu it is opened from.

#
# IT IS FOR ACCOUNTS ONLY (MainCfg.use_BE, off): without them nobody is asked for anything, and who is playing is chosen on the
# chooser's "Who's playing?" (players_screen.gd), where this screen's name form, ship's window and boards went (2026-12-28).

const ACCENT: Color = ScreenBackdrop.ACCENT

var _bg: Control = null
var _bg_t: float = 0.0

var hide_after_hide: bool = false
var quiet: bool = true
enum TabMode { LOGIN, SIGNUP, GUEST }

var _tab_mode: TabMode = TabMode.LOGIN
var _forgot_mode: bool = false
var _is_processing: bool = false
var _pending_password: String = ""

func _ready() -> void:
	%LoginMessage.hide()
	BE.sig_created_player.connect(_on_BE_sig_created_player)
	BE.sig_logged_in.connect(_on_BE_sig_logged_in)
	BE.sig_password_reset_sent.connect(_on_password_reset_sent)
	$FullScreenMessage.message_timer_timeout.connect(_on_message_timer_timeout)
	$FullScreenMessage.message_pressed.connect(_on_full_screen_message_pressed)
	visibility_changed.connect(_on_visibility_changed)
	if not %LoginCloseBtn.button_pressed.is_connected(_on_close_btn_pressed):
		%LoginCloseBtn.button_pressed.connect(_on_close_btn_pressed)
	%ShowPasswordBtn.text = ""
	%ShowPasswordBtn.icon = load("res://art/eye_open.svg")
	%ShowPasswordBtn.expand_icon = true
	%ShowPasswordBtn.modulate = Color(0.6, 0.6, 0.6, 1)
	_apply_look()
	_apply_tab()

# Cosmetics only. Every node here already existed and keeps its place in the tree; this just says
# what each one is made of.
func _apply_look() -> void:
	var ground: TextureRect = $BackgroundPanel/TextureRect
	ground.texture = null
	_bg = ScreenBackdrop.attach(ground)
	if _bg.draw.get_connections().is_empty():
		_bg.draw.connect(func() -> void:
			ScreenBackdrop.draw(_bg, _bg_t, ScreenBackdrop.LOGIN_TOP, ScreenBackdrop.LOGIN_BOT, ACCENT))
	set_process(true)

	# The panel behind everything was a black rectangle with a hard black border drawn over the
	# grass. With a drawn ground under it, it only has to hold the ground still.
	var flat: StyleBoxFlat = StyleBoxFlat.new()
	flat.bg_color = ScreenBackdrop.LOGIN_BOT
	$BackgroundPanel.add_theme_stylebox_override("panel", flat)
	$BackgroundPanel/BorderPanel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	%FormBorderPanel.add_theme_stylebox_override("panel", ScreenBackdrop.card_style(20))

	%TabHBox.add_theme_constant_override("separation", 8)

	for le: LineEdit in [%Username, %Email, %Password, %GuestName]:
		ScreenBackdrop.style_field(le, ACCENT)
	for lb: Label in [%UsernameLabel, %EmailLabel, %PasswordLabel, %GuestPromptLabel]:
		ScreenBackdrop.style_caption(lb, true)
	ScreenBackdrop.style_title(%GuestTitleLabel, ACCENT)
	ScreenBackdrop.style_close(%LoginCloseBtn, ACCENT)
	ScreenBackdrop.style_caption(%GuestNameMessage, true)
	ScreenBackdrop.style_caption(%LoginMessage)

	# The one button that finishes the job is the filled one; everything that steps back or sideways
	# is a ghost, the same weight relationship the confirmation dialog uses.
	var ink: Color = ResultCard.HEADER_INK
	var fs: int = 34 if MainGlobals.is_mobile() else 22
	GameButton.style(%ActionButton, ACCENT, ink, fs)
	# GuestMargin's child, which is not a unique name in the scene.
	var guest_btn: Button = %GuestMargin.get_node_or_null("GuestButton") as Button
	if guest_btn != null:
		GameButton.style(guest_btn, ACCENT, ink, fs, true)
	# Back and Play are drawn the SAME. They are not a safe/destructive pair like the confirmation
	# dialog's — one goes on, one goes back, and neither loses anything — so weighting one of them
	# would be saying something about them that is not true.
	for b: Button in [%GuestBackBtn, %GuestPlayBtn]:
		GameButton.style(b, ACCENT, ink, fs)
	GameButton.style(%ForgotPasswordBtn, ACCENT, ink, fs - 6, true)

func _process(delta: float) -> void:
	if _bg != null and is_instance_valid(_bg) and _bg.is_visible_in_tree():
		_bg_t += delta
		_bg.queue_redraw()

func _on_visibility_changed() -> void:
	if visible:
		hide_after_hide = false
		if MainGlobals.user_file_key.begins_with("guest_"):
			_tab_mode = TabMode.GUEST
		else:
			_tab_mode = TabMode.LOGIN
		_apply_tab()

func _apply_tab_style(btn: Button, is_active: bool) -> void:
	ScreenBackdrop.style_tab(btn, ACCENT, is_active)

func _is_guest_tab() -> bool:
	return _tab_mode == TabMode.GUEST

func _is_signup_tab() -> bool:
	return _tab_mode == TabMode.SIGNUP

func _is_login_tab() -> bool:
	return _tab_mode == TabMode.LOGIN

func _apply_guest_panel_texts() -> void:
	%GuestTitleLabel.visible = false
	%GuestPromptLabel.text = "What's your name?"
	%GuestPlayBtn.text = "Play"
	%GuestBackBtn.text = "Cancel"

func _current_local_name() -> String:
	return MainGlobals.PLAYERS.given_name(MainGlobals.user_file_key)

func _set_auth_form_visible(show_auth_form: bool) -> void:
	%FormBorderPanel.get_node("FormVBox/TabSpacerMargin").visible = show_auth_form
	%FormBorderPanel.get_node("FormVBox/MarginContainer").visible = show_auth_form
	%FormBorderPanel.get_node("FormVBox/MarginContainer2").visible = show_auth_form
	%FormBorderPanel.get_node("FormVBox/PasswordRow").visible = show_auth_form and not _forgot_mode
	%FormBorderPanel.get_node("FormVBox/ButtonMargin").visible = show_auth_form
	%EmailLabel.visible = show_auth_form
	%Email.visible = show_auth_form
	%PasswordLabel.visible = show_auth_form and not _forgot_mode
	%ActionButton.visible = show_auth_form
	%UsernameLabel.visible = show_auth_form and _is_signup_tab()
	%Username.visible = show_auth_form and _is_signup_tab()
	%ForgotPasswordBtn.visible = show_auth_form and _is_login_tab() and not _forgot_mode

func _apply_tab() -> void:
	hide_after_hide = false
	_forgot_mode = false
	_is_processing = false
	_apply_guest_panel_texts()
	var show_guest: bool = _is_guest_tab()
	var form: Node = %FormBorderPanel.get_node("FormVBox")
	if %GuestNamePanel.get_parent() != form:
		%GuestNamePanel.reparent(form)
	%VBoxContainer.visible = true
	%FormBorderPanel.visible = true
	%GuestNamePanel.visible = show_guest
	_set_auth_form_visible(not show_guest)
	%GuestMargin.visible = false
	var accounts: bool = MainCfg.use_BE and not MainCfg.is_anonymous_user
	%LoginTabBtn.visible = accounts
	%SignupTabBtn.visible = accounts
	%GuestTabBtn.visible = accounts
	%LoginCloseBtn.visible = true
	%TabHBox.visible = accounts
	if accounts:
		_apply_tab_style(%LoginTabBtn, _is_login_tab())
		_apply_tab_style(%SignupTabBtn, _is_signup_tab())
		_apply_tab_style(%GuestTabBtn, _is_guest_tab())
	if _is_login_tab():
		%ActionButton.text = "Log In"
		%EmailLabel.text = "Email or Username"
	elif _is_signup_tab():
		%ActionButton.text = "Sign Up"
		%EmailLabel.text = "Email"
	if show_guest:
		%GuestBackBtn.visible = false
		if %GuestName.text.is_empty():
			%GuestName.text = _current_local_name()
		%GuestNameMessage.hide()
		if not MainGlobals.is_mobile():
			%GuestName.call_deferred("grab_focus")
	else:
		if not MainGlobals.is_mobile():
			%Email.call_deferred("grab_focus")

func _on_login_tab_pressed() -> void:
	_tab_mode = TabMode.LOGIN
	_apply_tab()

func _on_signup_tab_pressed() -> void:
	_tab_mode = TabMode.SIGNUP
	_apply_tab()

func _on_guest_tab_pressed() -> void:
	_tab_mode = TabMode.GUEST
	_apply_tab()

func _on_forgot_password_pressed() -> void:
	_forgot_mode = true
	%ActionButton.text = "Send Reset Email"
	%EmailLabel.text = "Email or Username"
	_set_auth_form_visible(true)

func _set_processing(value: bool) -> void:
	_is_processing = value
	%ActionButton.disabled = value
	if value:
		%ActionButton.text = "Please wait..."
	elif _forgot_mode:
		%ActionButton.text = "Send Reset Email"
	elif _is_login_tab():
		%ActionButton.text = "Log In"
	else:
		%ActionButton.text = "Sign Up"

func _on_action_button_pressed() -> void:
	if _is_processing:
		return
	var input: String = %Email.text.strip_edges()
	if _forgot_mode:
		if input.is_empty():
			message("Enter your email or username")
			return
		_set_processing(true)
		if "@" in input:
			_do_forgot_with_email(input)
		else:
			BE.lookup_email_by_username(input, Callable(self, "_on_forgot_email_lookup"))
		return
	var password: String = %Password.text.strip_edges()
	if input.is_empty() or password.is_empty():
		message("Email/username and password cannot be empty")
		return
	if _is_login_tab():
		_set_processing(true)
		if "@" in input:
			_do_login_with_email(input, password)
		else:
			_pending_password = password
			BE.lookup_email_by_username(input, Callable(self, "_on_login_email_lookup"))
	else:
		var username: String = %Username.text.strip_edges()
		if username.is_empty():
			message("Username cannot be empty")
			return
		_set_processing(true)
		BE.register_user(input, password, username)

func _do_login_with_email(email: String, password: String) -> void:
	BE.login_user(email, password, "")

func _do_forgot_with_email(email: String) -> void:
	BE.request_password_reset(email)
	message("Sending reset email...")

func _on_login_email_lookup(email: String) -> void:
	if email.is_empty():
		_set_processing(false)
		message("No account found for that username")
		return
	_do_login_with_email(email, _pending_password)

func _on_forgot_email_lookup(email: String) -> void:
	if email.is_empty():
		_set_processing(false)
		message("No account found for that username")
		return
	_do_forgot_with_email(email)

func _on_close_btn_pressed() -> void:
	hide()

func _on_show_password_pressed() -> void:
	%Password.secret = not %Password.secret
	if %Password.secret:
		%ShowPasswordBtn.icon = load("res://art/eye_open.svg")
		%ShowPasswordBtn.modulate = Color(0.6, 0.6, 0.6, 1)
	else:
		%ShowPasswordBtn.icon = load("res://art/eye_slash.svg")
		%ShowPasswordBtn.modulate = Color(1, 1, 1, 1)

func _on_guest_button_pressed() -> void:
	_tab_mode = TabMode.GUEST
	_apply_tab()

func show_account_screen(prefer_guest_tab: bool = false) -> void:
	quiet = false
	_tab_mode = TabMode.GUEST if prefer_guest_tab else TabMode.LOGIN
	show()
	_apply_tab()

func _on_guest_back_pressed() -> void:
	_tab_mode = TabMode.LOGIN
	_apply_tab()

func _on_guest_name_changed(_new_text: String) -> void:
	%GuestNameMessage.hide()

func _on_guest_name_submitted(_text: String) -> void:
	_do_guest_play()

func _on_guest_play_pressed() -> void:
	_do_guest_play()

# plays under that name: the player called so, or a new one (scripts/players.gd)
func _do_guest_play() -> void:
	hide_after_hide = false
	var key: String = MainGlobals.PLAYERS.find(%GuestName.text)
	if key.is_empty():
		key = MainGlobals.PLAYERS.add(%GuestName.text)
	if key.is_empty():
		%GuestNameMessage.add_theme_color_override("font_color", Color(1, 0.4, 0.4, 1))
		%GuestNameMessage.text = "Type a name first."
		%GuestNameMessage.show()
		return
	MainGlobals.switch_player(key)
	if MainCfg.use_BE and MainCfg.is_anonymous_user:
		BE.sign_in_anon()
	var chooser: Node = get_tree().root.get_node_or_null("Main/GameChooser")
	if chooser and chooser.has_method("_on_player_changed"):
		chooser.call("_on_player_changed")
	hide()

func message(text: String, timeout_ms: int = 3000) -> void:
	$FullScreenMessage.disp(text, true, timeout_ms)

func _on_full_screen_message_pressed() -> void:
	$FullScreenMessage.reset()
	if hide_after_hide:
		hide_after_hide = false
		hide()

func _on_login_message_timer_timeout() -> void:
	%LoginMessage.hide()

func _on_BE_sig_created_player(success: bool, fail_reason: BE.SignupFailReasons) -> void:
	_set_processing(false)
	if success:
		message("Signed up successfully")
	else:
		hide_after_hide = false
		match fail_reason:
			BE.SignupFailReasons.UserExists:
				message("That username is already taken")
			BE.SignupFailReasons.EmailExists:
				message("That email is already registered")
			BE.SignupFailReasons.InvalidEmail:
				message("Enter a valid email address")
			BE.SignupFailReasons.WeakPassword:
				message("Password is too weak")
			_:
				message("Couldn't create account. Try again.")

func _on_BE_sig_logged_in(success: bool, fail_reason: BE.LoginFailReasons) -> void:
	_set_processing(false)
	if quiet:
		return
	if success:
		if MainCfg.is_anonymous_user:
			hide_after_hide = false
			hide()
			return
		hide_after_hide = true
		message("Logged in successfully", 200)
	else:
		hide_after_hide = false
		match fail_reason:
			BE.LoginFailReasons.EmailNotVerified:
				message("Verify your email, then try again")
			_:
				message("Couldn't sign in. Check your details or try again when online.")

func _on_password_reset_sent(success: bool) -> void:
	_set_processing(false)
	if success:
		message("Check your email for a reset link")
	else:
		message("Failed to send reset email. Check your address.")

func _on_message_timer_timeout() -> void:
	if hide_after_hide:
		hide()

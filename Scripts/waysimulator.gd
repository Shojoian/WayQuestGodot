# Scripts/waysimulator.gd
# Extends tutorial.gd to provide a timed, repeatable WaySimulator quest mode.
# Quest type is determined by Global.simulator_quest_type ("rj45", "assembly", or "os").
extends "res://Scripts/tutorial.gd"

# --- Timer State ---
var quest_start_time: float = 0.0
var quest_elapsed: float = 0.0
var quest_complete: bool = false
var quest_type: String = ""

# --- HUD Nodes (built in code) ---
var sim_hud: CanvasLayer = null
var timer_label: Label = null
var quest_badge: Label = null
var results_overlay: CanvasLayer = null

# --- EXP logging ---
var _exp_http: HTTPRequest = null
var _exp_earned_this_run: int = 0

# --- Teleport Destinations (tuned to pc_assembly scene) ---
const SPAWN_CRIMP      := Vector3(-2.0, 4.4, 5.0)   # Near RJ45 table
const SPAWN_ASSEMBLY   := Vector3(-2.0, 4.4, -5.0)  # Near assembly desk
const SPAWN_MONITOR    := Vector3(4.0,  4.4, -5.0)  # Near monitor / USB shelf

func _ready() -> void:
	quest_type = Global.simulator_quest_type
	if quest_type == "":
		quest_type = "assembly" # Fallback

	# Call full tutorial _ready() chain which does:
	# _backup_player_state() → _reset_tutorial_state() → super() (pc_assembly._ready)
	# This sets up the whole scene correctly.
	super()

	# Override flags set by tutorial._ready()
	Global.is_simulator_mode = true
	Global.is_tutorial_mode = false

	# Hide tutorial-specific UI elements
	var status_panel = get_node_or_null("UI/StatusPanel")
	if status_panel:
		status_panel.visible = true # We DO want the status label for objective hints

	# Hide minimap if present
	var minimap = get_node_or_null("UI/MiniMap")
	if minimap:
		minimap.visible = false

	# Build our custom simulator HUD
	_build_sim_hud()

	# Configure quest starting state (deferred so scene + teacher spawn is settled)
	get_tree().create_timer(0.6).timeout.connect(func():
		_configure_quest()
		_begin_timer()
	)

	# EXP HTTP request node
	_exp_http = HTTPRequest.new()
	add_child(_exp_http)
	_exp_http.request_completed.connect(_on_exp_logged)

func _configure_quest() -> void:
	match quest_type:
		"rj45":      _configure_rj45_quest()
		"assembly":  _configure_assembly_quest()
		"os":        _configure_os_quest()

	# Teleport player to starting position
	var dest = _get_start_position()
	player_body.global_position = dest

	_update_hud_badge()

func _begin_timer() -> void:
	quest_start_time = Time.get_ticks_msec() / 1000.0
	quest_elapsed = 0.0
	quest_complete = false

func _get_start_position() -> Vector3:
	match quest_type:
		"rj45":     return SPAWN_CRIMP
		"assembly": return SPAWN_ASSEMBLY
		"os":       return SPAWN_MONITOR
	return player_body.global_position

# --- Quest Configurations ---

func _configure_rj45_quest() -> void:
	Global.is_rj45_crimped = false
	Global.rj45_cable_built = false
	Global.rj45_cable_sequence = [-1, -1, -1, -1, -1, -1, -1, -1]
	Global.rj45_cable_correct = false
	Global.rj45_cable_tested = false
	Global.pc_ethernet_connected = false
	current_step = Step.INTRO_WALK_CRIMP
	_set_status_label("🔌 Quest: Walk to the crimping table and press E to start!")

func _configure_assembly_quest() -> void:
	var sm = get_state_manager()
	if sm:
		sm.installed_parts.clear()
		sm.inventory.clear()
		_prepopulate_inventory_for_testing()
	# Pre-complete RJ45 so player can use assembly chair
	Global.is_rj45_crimped = true
	Global.rj45_cable_built = true
	current_step = Step.WALK_TO_ASSEMBLY
	_set_status_label("🖥️ Quest: Sit down at the assembly chair (press E).")
	var chair = get_node_or_null("hay cher")
	if chair:
		_draw_path_to(chair.global_position)

func _configure_os_quest() -> void:
	# Pre-complete everything before OS step
	Global.is_rj45_crimped = true
	Global.rj45_cable_built = true
	Global.pc_ethernet_connected = true
	Global.is_network_wired = true
	Global.is_pc_power_on = false
	Global.usb_quest_state = 0
	Global.is_os_installed = false
	Global.os_installed_disk = ""
	Global.player_name = ""
	Global.bios_boot_device = "SSD 128GB"
	# Install all PC parts
	var sm = get_state_manager()
	if sm:
		sm.inventory.clear()
		sm.installed_parts.clear()
		for part in ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]:
			sm.installed_parts.append(part)
	current_step = Step.PICKUP_USB
	_set_status_label("💿 Quest: Find and pick up the USB drive (press E).")
	var usb = get_node_or_null("AssemblyArea/USB")
	if usb:
		_draw_path_to(usb.global_position)

# --- Override: No teacher in simulator ---

func _spawn_3d_teacher() -> void:
	pass # Skip Ms. Sophie in simulator mode

# --- Override: Simple step machine without teacher dialogue ---

func _start_step(step: Step) -> void:
	current_step = step
	is_dialogue_active = false
	_clear_path()
	Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	match current_step:
		Step.INTRO_WALK_CRIMP:
			_set_status_label("🔌 Quest: Walk to the crimping table and press E to start!")
			var rj45_node = get_node_or_null("rj45")
			if rj45_node: _draw_path_to(rj45_node.global_position)
		Step.CRIMPING_CHOOSE_TYPE, Step.CRIMPING_EXPLAIN_TYPE, Step.CRIMPING_T568B_ORDER:
			_set_status_label("🔌 Quest: Arrange wires in T568B order, then click Crimp!")
		Step.CRIMPING_SUCCESS:
			_set_status_label("✅ Cable crimped! Press E or Stand Up button to get up.")
		Step.CRIMPING_PICKUP_CABLE:
			_set_status_label("🔌 Quest: Pick up the RJ45 cable (press E).")
			var cables_node = get_node_or_null("cables")
			if cables_node: _draw_path_to(cables_node.global_position)
		Step.WALK_TO_ASSEMBLY:
			_set_status_label("🖥️ Quest: Sit down at the assembly chair (press E).")
			var chair = get_node_or_null("hay cher")
			if chair: _draw_path_to(chair.global_position)
		Step.ASSEMBLY_WELCOME, Step.ASSEMBLY_MOTHERBOARD:
			_set_status_label("🖥️ Install: Motherboard → Press [1] then click its slot.")
		Step.ASSEMBLY_CPU:
			_set_status_label("🖥️ Install: CPU → Press [2] then click its slot.")
		Step.ASSEMBLY_COOLER:
			_set_status_label("🖥️ Install: CPU Cooler → Press [3] then click its slot.")
		Step.ASSEMBLY_RAM:
			_set_status_label("🖥️ Install: Both RAM sticks → Press [4] and [5].")
		Step.ASSEMBLY_PSU:
			_set_status_label("🖥️ Install: PSU → Press [6] then click its slot.")
		Step.ASSEMBLY_STORAGE:
			_set_status_label("🖥️ Install: SSD & HDD → Press [7] and [8].")
		Step.ASSEMBLY_PANEL:
			_set_status_label("🖥️ Install: Case Panel → Press [9] then click its slot.")
		Step.ASSEMBLY_COMPLETE:
			_set_status_label("✅ PC assembled! Press E or Stand Up to finish.")
		Step.ASSEMBLY_STANDUP:
			_set_status_label("✅ Assembly done! Press E or Stand Up to exit.")
		Step.CONNECT_ETHERNET_ROUTER:
			_set_status_label("🌐 Quest: Walk to the Router and press E to plug in cable.")
			var router_node = get_node_or_null("Router")
			if router_node: _draw_path_to(router_node.global_position)
		Step.CONNECT_ETHERNET_PC:
			_set_status_label("🌐 Quest: Walk to PC back port and press E to plug in cable.")
		Step.PICKUP_USB:
			_set_status_label("💿 Quest: Pick up the USB drive (press E).")
			var usb = get_node_or_null("AssemblyArea/USB")
			if usb: _draw_path_to(usb.global_position)
		Step.INSERT_USB:
			_set_status_label("💿 Quest: Insert USB into the PC front port (press E).")
		Step.PRESS_POWER:
			_set_status_label("⚡ Quest: Press the Power Button (press E).")
			var power_btn = get_node_or_null("AssemblyArea/POWER BUTTON")
			if power_btn: _draw_path_to(power_btn.global_position)
		Step.GO_TO_MONITOR:
			_set_status_label("🖥️ Quest: Walk to the Monitor and press E to install OS.")
			if monitor_area: _draw_path_to(monitor_area.global_position)
		Step.OS_INSTALLING:
			_set_status_label("💿 Installing OS — follow the on-screen steps!")
		Step.OS_COMPLETED, Step.OUTRO_CONGRATS:
			_complete_quest()

	# RJ45 quest ends when cable is picked up (connect_ethernet_router step)
	if quest_type == "rj45" and current_step == Step.CONNECT_ETHERNET_ROUTER:
		_complete_quest()
		return

	# Assembly quest ends when player stands up from chair after completing all parts
	if quest_type == "assembly" and current_step == Step.INTRO_WALK_CRIMP:
		_complete_quest()
		return

# --- Override: Passive step triggers (no teacher UI calls) ---

func _check_passive_step_triggers() -> void:
	if quest_complete: return
	match current_step:
		Step.INTRO_WALK_CRIMP:
			if is_crimping_mode:
				_start_step(Step.CRIMPING_T568B_ORDER)
		Step.CRIMPING_T568B_ORDER:
			if Global.is_rj45_crimped:
				_start_step(Step.CRIMPING_SUCCESS)
		Step.CRIMPING_SUCCESS:
			if not is_crimping_mode:
				_start_step(Step.CRIMPING_PICKUP_CABLE)
		Step.CRIMPING_PICKUP_CABLE:
			if Global.rj45_cable_built:
				_start_step(Step.CONNECT_ETHERNET_ROUTER)
		Step.WALK_TO_ASSEMBLY:
			if is_assembly_mode:
				_start_step(Step.ASSEMBLY_WELCOME)
		Step.ASSEMBLY_WELCOME:
			_start_step(Step.ASSEMBLY_MOTHERBOARD)
		Step.ASSEMBLY_STANDUP:
			if not is_assembly_mode:
				if quest_type == "assembly":
					_complete_quest()
				else:
					_start_step(Step.INTRO_WALK_CRIMP)
		Step.CONNECT_ETHERNET_ROUTER:
			var cm = get_node_or_null("CableManager")
			if cm and cm.get("current_state") >= 2:
				_start_step(Step.CONNECT_ETHERNET_PC)
		Step.CONNECT_ETHERNET_PC:
			if Global.pc_ethernet_connected:
				_start_step(Step.PICKUP_USB)
		Step.PICKUP_USB:
			if Global.usb_quest_state >= 1:
				_start_step(Step.INSERT_USB)
		Step.INSERT_USB:
			if Global.usb_quest_state >= 3:
				_start_step(Step.PRESS_POWER)
		Step.PRESS_POWER:
			if Global.is_pc_power_on:
				_start_step(Step.GO_TO_MONITOR)

# --- Override: dialogue advancement does nothing ---

func _on_dialogue_advanced() -> void:
	pass # No dialogue in simulator

# --- Override: Part snap — allow all parts in assembly quest ---

func is_part_allowed_in_tutorial(part_name: String) -> bool:
	if quest_type == "assembly":
		return true # All parts allowed in assembly quest
	return super(part_name)

# --- Override: Enter assembly/crimping modes based on quest type ---

func enter_assembly_mode() -> void:
	if quest_type == "assembly" or current_step == Step.WALK_TO_ASSEMBLY:
		# Bypass tutorial's strict guard — call pc_assembly's version
		# We can't call super.super directly, so we set current_step to WALK_TO_ASSEMBLY
		var saved_step = current_step
		current_step = Step.WALK_TO_ASSEMBLY
		super()
		# If super didn't allow it (tutorial blocks for other steps), restore
		if not is_assembly_mode:
			current_step = saved_step
	else:
		print("[Simulator] Assembly blocked — wrong quest type: ", quest_type)

func enter_crimping_mode() -> void:
	if quest_type == "rj45" or current_step == Step.INTRO_WALK_CRIMP:
		var saved_step = current_step
		current_step = Step.INTRO_WALK_CRIMP
		super()
		if not is_crimping_mode:
			current_step = saved_step
	else:
		print("[Simulator] Crimping blocked — wrong quest type: ", quest_type)

# --- Override: Physics process ---

func _physics_process(delta: float) -> void:
	if quest_complete:
		# Still apply gravity so player doesn't float
		if not player_body.is_on_floor():
			player_body.velocity.y -= 9.8 * delta
			player_body.move_and_slide()
		return

	# Update timer display
	quest_elapsed = (Time.get_ticks_msec() / 1000.0) - quest_start_time
	if timer_label:
		timer_label.text = "⏱ " + _format_time(quest_elapsed)

	# Ensure dialogue is never blocking in simulator
	is_dialogue_active = false

	# Call grandparent (pc_assembly) physics directly since tutorial blocks on is_dialogue_active
	# We bypass by setting is_dialogue_active=false before calling super
	super(delta)

	# Check for quest step progression
	_check_passive_step_triggers()

# --- Override: Input — no ESC-to-exit tutorial ---

func _input(event: InputEvent) -> void:
	if quest_complete:
		var vp = get_viewport()
		if vp: vp.set_input_as_handled()
		return

	# Never block on dialogue in simulator
	is_dialogue_active = false

	# Skip tutorial._input() which handles ESC→exit_tutorial
	# Call grandparent pc_assembly._input() through tutorial (which passes through since is_dialogue_active=false)
	super(event)

# --- Override: Handle interact — no teacher checks needed ---

func _handle_interact() -> void:
	if quest_complete: return
	is_near_teacher = false # Always false in simulator — no teacher
	super()

# --- Override: Process (for path animation) ---

func _process(delta: float) -> void:
	super(delta)
	# Only animate the path
	_animate_path(delta)
	# Keep status panel visible
	var status_panel = get_node_or_null("UI/StatusPanel")
	if status_panel:
		status_panel.visible = true

# --- Simulator HUD ---

func _build_sim_hud() -> void:
	sim_hud = CanvasLayer.new()
	sim_hud.name = "SimulatorHUD"
	sim_hud.layer = 10
	add_child(sim_hud)

	var hud_root = Control.new()
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sim_hud.add_child(hud_root)

	# --- Top Left: Quest badge ---
	var badge_bg = PanelContainer.new()
	badge_bg.anchor_left = 0.0
	badge_bg.anchor_right = 0.0
	badge_bg.anchor_top = 0.0
	badge_bg.anchor_bottom = 0.0
	badge_bg.offset_left = 12
	badge_bg.offset_right = 380
	badge_bg.offset_top = 12
	badge_bg.offset_bottom = 56
	var badge_style = StyleBoxFlat.new()
	badge_style.bg_color = Color(0.05, 0.05, 0.15, 0.85)
	badge_style.corner_radius_top_left = 10
	badge_style.corner_radius_top_right = 10
	badge_style.corner_radius_bottom_left = 10
	badge_style.corner_radius_bottom_right = 10
	badge_style.border_width_left = 2
	badge_style.border_width_right = 2
	badge_style.border_width_top = 2
	badge_style.border_width_bottom = 2
	badge_style.border_color = Color(1.0, 0.82, 0.0, 0.8)
	badge_bg.add_theme_stylebox_override("panel", badge_style)
	badge_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(badge_bg)

	quest_badge = Label.new()
	quest_badge.text = "🎮 PC QUEST"
	quest_badge.add_theme_font_size_override("font_size", 18)
	quest_badge.add_theme_color_override("font_color", Color(1.0, 0.85, 0.1))
	quest_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	quest_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quest_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_bg.add_child(quest_badge)

	# --- Top Right: Timer ---
	var timer_bg = PanelContainer.new()
	timer_bg.anchor_left = 1.0
	timer_bg.anchor_right = 1.0
	timer_bg.anchor_top = 0.0
	timer_bg.anchor_bottom = 0.0
	timer_bg.offset_left = -210
	timer_bg.offset_right = -12
	timer_bg.offset_top = 12
	timer_bg.offset_bottom = 56
	var timer_style = StyleBoxFlat.new()
	timer_style.bg_color = Color(0.0, 0.12, 0.05, 0.88)
	timer_style.corner_radius_top_left = 10
	timer_style.corner_radius_top_right = 10
	timer_style.corner_radius_bottom_left = 10
	timer_style.corner_radius_bottom_right = 10
	timer_style.border_width_left = 2
	timer_style.border_width_right = 2
	timer_style.border_width_top = 2
	timer_style.border_width_bottom = 2
	timer_style.border_color = Color(0.0, 0.9, 0.4, 0.8)
	timer_bg.add_theme_stylebox_override("panel", timer_style)
	timer_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(timer_bg)

	timer_label = Label.new()
	timer_label.text = "⏱ 00:00.00"
	timer_label.add_theme_font_size_override("font_size", 22)
	timer_label.add_theme_color_override("font_color", Color(0.1, 1.0, 0.5))
	timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_bg.add_child(timer_label)

	# --- Bottom Right: Exit button ---
	var exit_btn = Button.new()
	exit_btn.text = "✕ Exit Quest"
	exit_btn.anchor_left = 1.0
	exit_btn.anchor_right = 1.0
	exit_btn.anchor_top = 1.0
	exit_btn.anchor_bottom = 1.0
	exit_btn.offset_left = -160
	exit_btn.offset_right = -12
	exit_btn.offset_top = -52
	exit_btn.offset_bottom = -12
	exit_btn.add_theme_font_size_override("font_size", 14)
	var exit_style = StyleBoxFlat.new()
	exit_style.bg_color = Color(0.3, 0.05, 0.05, 0.85)
	exit_style.corner_radius_top_left = 8
	exit_style.corner_radius_top_right = 8
	exit_style.corner_radius_bottom_left = 8
	exit_style.corner_radius_bottom_right = 8
	exit_btn.add_theme_stylebox_override("normal", exit_style)
	exit_btn.pressed.connect(_on_sim_exit_pressed)
	hud_root.add_child(exit_btn)

func _update_hud_badge() -> void:
	if not quest_badge: return
	match quest_type:
		"rj45":      quest_badge.text = "🔌 RJ45 Crimping Quest"
		"assembly":  quest_badge.text = "🖥️ PC Assembly Quest"
		"os":        quest_badge.text = "💿 OS Installation Quest"
		_:           quest_badge.text = "🎮 PC Quest"

# --- Quest Completion ---

func _complete_quest() -> void:
	if quest_complete: return
	quest_complete = true
	quest_elapsed = (Time.get_ticks_msec() / 1000.0) - quest_start_time
	_clear_path()
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var is_new_record = Global.update_best_time(quest_type, quest_elapsed)

	# Log EXP to server
	_exp_earned_this_run = 0
	if Global.is_logged_in():
		_log_exp_to_server(quest_type, quest_elapsed)

	_show_results_screen(is_new_record)

func _log_exp_to_server(qt: String, time_s: float) -> void:
	# Queued and retried by QuizSyncManager; the reply comes back through activity_synced.
	if not QuizSyncManager.activity_synced.is_connected(_on_activity_synced):
		QuizSyncManager.activity_synced.connect(_on_activity_synced)
	QuizSyncManager.submit_activity(qt, time_s)


func _on_activity_synced(_qt: String, data: Dictionary) -> void:
	_apply_exp_reply(data)


func _on_exp_logged(_result: int, _code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	_apply_exp_reply(JSON.parse_string(body.get_string_from_utf8()))


func _apply_exp_reply(json: Variant) -> void:
	if json is Dictionary and json.get("success", false):
		_exp_earned_this_run = int(json.get("exp_earned", 0))
		Global.logged_in_xp  = int(json.get("new_total_xp", Global.logged_in_xp))
		Global._save_auth()
		# Show XP popup if results overlay is visible
		_add_xp_label_to_results()
	print("[EXP] Server response: ", json)

var _xp_label_added := false
func _add_xp_label_to_results() -> void:
	if _xp_label_added or results_overlay == null or _exp_earned_this_run <= 0: return
	_xp_label_added = true
	for child in results_overlay.get_children():
		var vbox = child.find_child("VBoxContainer", true, false)
		if vbox:
			var xp_lbl = Label.new()
			xp_lbl.text = "⭐ +%d XP  (Total: %d XP)" % [_exp_earned_this_run, Global.logged_in_xp]
			xp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			xp_lbl.add_theme_font_size_override("font_size", 20)
			xp_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.1))
			vbox.add_child(xp_lbl)
			vbox.move_child(xp_lbl, 4)  # Insert after best time
			break

func _show_results_screen(is_new_record: bool) -> void:
	results_overlay = CanvasLayer.new()
	results_overlay.name = "ResultsOverlay"
	results_overlay.layer = 20
	add_child(results_overlay)

	var bg = ColorRect.new()
	bg.color = Color(0, 0, 0, 0.75)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	results_overlay.add_child(bg)

	var panel = PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -230
	panel.offset_right = 230
	panel.offset_top = -220
	panel.offset_bottom = 220

	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.05, 0.07, 0.18, 0.98)
	panel_style.border_width_left = 3
	panel_style.border_width_right = 3
	panel_style.border_width_top = 3
	panel_style.border_width_bottom = 3
	panel_style.border_color = Color(0.2, 0.8, 0.4, 1.0)
	panel_style.corner_radius_top_left = 20
	panel_style.corner_radius_top_right = 20
	panel_style.corner_radius_bottom_left = 20
	panel_style.corner_radius_bottom_right = 20
	panel_style.shadow_color = Color(0, 0, 0, 0.6)
	panel_style.shadow_size = 16
	panel.add_theme_stylebox_override("panel", panel_style)
	results_overlay.add_child(panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(vbox)

	var title = Label.new()
	title.text = "✅  Quest Complete!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.2, 1.0, 0.5))
	vbox.add_child(title)

	var qname = Label.new()
	match quest_type:
		"rj45":      qname.text = "🔌 RJ45 Crimping"
		"assembly":  qname.text = "🖥️ PC Assembly"
		"os":        qname.text = "💿 OS Installation"
	qname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	qname.add_theme_font_size_override("font_size", 18)
	qname.add_theme_color_override("font_color", Color(0.7, 0.8, 1.0))
	vbox.add_child(qname)

	var sep = HSeparator.new()
	vbox.add_child(sep)

	var time_lbl = Label.new()
	time_lbl.text = "Your Time:  " + _format_time(quest_elapsed)
	time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time_lbl.add_theme_font_size_override("font_size", 28)
	time_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 0.3))
	vbox.add_child(time_lbl)

	if is_new_record:
		var record_lbl = Label.new()
		record_lbl.text = "🏆  New Record!"
		record_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		record_lbl.add_theme_font_size_override("font_size", 22)
		record_lbl.add_theme_color_override("font_color", Color(1.0, 0.75, 0.0))
		vbox.add_child(record_lbl)
	else:
		var best_lbl = Label.new()
		best_lbl.text = "Best:  " + Global.get_best_time_str(quest_type)
		best_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		best_lbl.add_theme_font_size_override("font_size", 16)
		best_lbl.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))
		vbox.add_child(best_lbl)

	var sep2 = HSeparator.new()
	vbox.add_child(sep2)

	# Play Again
	var play_again_btn = Button.new()
	play_again_btn.text = "🔄  Play Again"
	play_again_btn.add_theme_font_size_override("font_size", 18)
	play_again_btn.custom_minimum_size.y = 54
	var play_style = StyleBoxFlat.new()
	play_style.bg_color = Color(0.1, 0.3, 0.15, 0.95)
	play_style.corner_radius_top_left = 12
	play_style.corner_radius_top_right = 12
	play_style.corner_radius_bottom_left = 12
	play_style.corner_radius_bottom_right = 12
	play_style.set_content_margin_all(10)
	var play_hover = play_style.duplicate()
	play_hover.bg_color = Color(0.15, 0.5, 0.25, 0.98)
	play_again_btn.add_theme_stylebox_override("normal", play_style)
	play_again_btn.add_theme_stylebox_override("hover", play_hover)
	play_again_btn.pressed.connect(_on_play_again_pressed)
	play_again_btn.pressed.connect(Global.play_click)
	vbox.add_child(play_again_btn)

	# Exit to WayFinder
	var exit_btn = Button.new()
	exit_btn.text = "🚪  Back to WayFinder"
	exit_btn.add_theme_font_size_override("font_size", 16)
	exit_btn.custom_minimum_size.y = 48
	var exit_style = StyleBoxFlat.new()
	exit_style.bg_color = Color(0.2, 0.1, 0.1, 0.85)
	exit_style.corner_radius_top_left = 12
	exit_style.corner_radius_top_right = 12
	exit_style.corner_radius_bottom_left = 12
	exit_style.corner_radius_bottom_right = 12
	exit_style.set_content_margin_all(10)
	exit_btn.add_theme_stylebox_override("normal", exit_style)
	exit_btn.pressed.connect(_on_sim_exit_pressed)
	exit_btn.pressed.connect(Global.play_click)
	vbox.add_child(exit_btn)

# --- Buttons ---

func _on_play_again_pressed() -> void:
	Global.is_simulator_mode = true
	get_tree().reload_current_scene()

func _on_sim_exit_pressed() -> void:
	_restore_player_state()
	Global.is_simulator_mode = false
	Global.is_tutorial_mode = false
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	# wayfinder.tscn was removed from the project; fall back to the mode-selection panorama.
	var exit_scene := "res://scenes/wayfinder.tscn"
	if not ResourceLoader.exists(exit_scene):
		exit_scene = "res://scenes/panoselectmodes.tscn"
	get_tree().change_scene_to_file(exit_scene)

func _on_return_button_pressed() -> void:
	_on_sim_exit_pressed()

func exit_tutorial() -> void:
	_on_sim_exit_pressed()

# --- Helpers ---

func _format_time(secs: float) -> String:
	var minutes = int(secs / 60.0)
	var seconds = fmod(secs, 60.0)
	return "%02d:%05.2f" % [minutes, seconds]

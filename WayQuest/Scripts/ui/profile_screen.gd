# Scripts/ui/profile_screen.gd
# Full-screen player profile with four tabs:
#   Overview      who you are, level / XP, quiz summary, sync status, teacher quizzes, sign out
#   Quiz History  every pop quiz: when, points, score, which COCs, saved or waiting to sync
#   COC Progress  accuracy per COC (1.1 - 4.6) from the random quizzes
#   Leaderboard   top players by XP
#
#   ProfileScreen.open(self)            from any node; works while the game is paused
#   ProfileScreen.open(self, 1)         open on the Quiz History tab
extends CanvasLayer
class_name ProfileScreen

signal closed

const TIER_XP := 500
const COC_LABELS := [
	"COC 1.1", "COC 1.2", "COC 1.3", "COC 1.4", "COC 1.5",
	"COC 2.1", "COC 2.2", "COC 2.3", "COC 2.4",
	"COC 3.1", "COC 3.2", "COC 3.3", "COC 3.4", "COC 3.5",
	"COC 4.1", "COC 4.2", "COC 4.3", "COC 4.4", "COC 4.5", "COC 4.6",
]
const COC_NAMES := {
	"COC 1.1": "Disassemble & assemble hardware", "COC 1.2": "Bootable USB setup",
	"COC 1.3": "BIOS settings", "COC 1.4": "Install the operating system",
	"COC 1.5": "Utility software & drivers", "COC 2.1": "Network cable assembly",
	"COC 2.2": "Router / access point setup", "COC 2.3": "Wireless security",
	"COC 2.4": "Test connectivity", "COC 3.1": "Static IP address",
	"COC 3.2": "Domain controller", "COC 3.3": "Domain users (ADUC)",
	"COC 3.4": "DHCP scope", "COC 3.5": "Join a domain",
	"COC 4.1": "Restore point & registry backup", "COC 4.2": "System image backup",
	"COC 4.3": "Maintenance & malware", "COC 4.4": "Inspection & 5S cleaning",
	"COC 4.5": "Network troubleshooting", "COC 4.6": "System recovery",
}
const TAB_NAMES := ["👤  Overview", "📋  Quiz History", "🎯  COC Progress", "🏆  Leaderboard"]

var _tab_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _current_tab: int = 0
var _panel: PanelContainer
var _signout_armed: bool = false
var _leaderboard_loaded: bool = false
var _leaderboard_list: VBoxContainer
var _leaderboard_status: Label
var _leaderboard_http: HTTPRequest


static func open(host: Node, start_tab: int = 0) -> ProfileScreen:
	var screen := ProfileScreen.new()
	screen._current_tab = start_tab
	host.get_tree().root.add_child(screen)
	return screen


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_show_tab(_current_tab)
	QuizHistory.changed.connect(_refresh_data_pages)
	Global.xp_updated.connect(_on_xp_changed)
	_focus_first_tab.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	Global.play_click()
	closed.emit()
	queue_free()


# ── Layout ──────────────────────────────────────────────────────────────────

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.02, 0.06, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var vp := get_viewport().get_visible_rect().size
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(minf(760.0, vp.x - 24.0), minf(600.0, vp.y - 24.0))
	if _phone():
		_panel.custom_minimum_size = vp - Vector2(24.0, 24.0)     # phones: the whole screen
	_panel.add_theme_stylebox_override("panel", UITheme.panel(18, UITheme.BG, Color(0.0, 0.85, 1.0, 0.55), 18))
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)
	var title := UITheme.label("Profile", 22, UITheme.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "✕  Close"
	close_btn.focus_mode = Control.FOCUS_ALL
	UITheme.button(close_btn, &"secondary", 14)
	close_btn.pressed.connect(_close)
	header.add_child(close_btn)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	vbox.add_child(tabs)
	for i in TAB_NAMES.size():
		var b := Button.new()
		b.text = TAB_NAMES[i]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.pressed.connect(func():
			Global.play_click()
			_show_tab(i))
		tabs.add_child(b)
		_tab_buttons.append(b)

	if _phone():
		# Concept: the tabs and a square ✕ share the top row; no separate "Profile" title, no frame.
		_panel.add_theme_stylebox_override("panel", PhoneStyle.card(16))
		header.visible = false
		tabs.add_theme_constant_override("separation", 8)
		close_btn.reparent(tabs, false)
		close_btn.text = "✕"
		close_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		PhoneStyle.button(close_btn, &"default", 20)
		close_btn.custom_minimum_size = Vector2(52, 52)

	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(holder)
	for i in 4:
		var scroll := ScrollContainer.new()
		scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		holder.add_child(scroll)
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 12)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(page)
		_pages.append(scroll)
	_refresh_data_pages()


func _on_xp_changed(_x: int) -> void:
	_refresh_data_pages()


func _show_tab(i: int) -> void:
	_current_tab = i
	for n in _pages.size():
		_pages[n].visible = n == i
		if _phone():
			PhoneStyle.tab(_tab_buttons[n], n == i, 16)
		else:
			UITheme.button(_tab_buttons[n], &"tab_active" if n == i else &"tab", 14)
	if i == 3 and not _leaderboard_loaded:
		_load_leaderboard()


func _focus_first_tab() -> void:
	if _tab_buttons.size() > 0:
		_tab_buttons[_current_tab].grab_focus()


func _page(i: int) -> VBoxContainer:
	return (_pages[i] as ScrollContainer).get_child(0) as VBoxContainer


func _refresh_data_pages() -> void:
	_fill_overview(_page(0))
	_fill_history(_page(1))
	_fill_progress(_page(2))
	_fill_leaderboard_shell(_page(3))


func _clear(page: VBoxContainer) -> void:
	for c in page.get_children():
		page.remove_child(c)
		c.queue_free()


# ── Overview ────────────────────────────────────────────────────────────────

func _fill_overview(page: VBoxContainer) -> void:
	_clear(page)
	var stats := QuizHistory.stats()

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.panel(14, UITheme.BG_RAISED, Color(0.0, 0.85, 1.0, 0.35), 14))
	page.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)

	var avatar := PanelContainer.new()
	var av_style := StyleBoxFlat.new()
	av_style.bg_color = Color(0.0, 0.45, 0.62, 0.9)
	av_style.set_corner_radius_all(32)
	av_style.set_border_width_all(2)
	av_style.border_color = UITheme.ACCENT
	avatar.add_theme_stylebox_override("panel", av_style)
	avatar.custom_minimum_size = Vector2(64, 64)
	var initials := UITheme.label(_initials(Global.logged_in_full_name), 24, Color.WHITE)
	initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_child(initials)
	row.add_child(avatar)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	row.add_child(info)
	var name_lbl := UITheme.label(Global.logged_in_full_name if Global.is_logged_in() else "Guest", 20, Color.WHITE)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(name_lbl)
	info.add_child(UITheme.label(_role_line(), 13, UITheme.MUTED))

	var xp: int = Global.logged_in_xp
	var level: int = xp / TIER_XP + 1
	var lvl_row := HBoxContainer.new()
	lvl_row.add_theme_constant_override("separation", 8)
	info.add_child(lvl_row)
	lvl_row.add_child(UITheme.chip("Level %d" % level, UITheme.WARN))
	lvl_row.add_child(UITheme.chip("⭐ %d XP" % xp, UITheme.ACCENT))

	var bar := UITheme.progress_bar(float(xp % TIER_XP), float(TIER_XP), UITheme.ACCENT)
	page.add_child(bar)
	page.add_child(UITheme.label("%d XP to level %d" % [TIER_XP - (xp % TIER_XP), level + 1], 12, UITheme.MUTED))

	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 10)
	page.add_child(tiles)
	tiles.add_child(UITheme.stat_tile(str(stats["quizzes"]), "Quizzes taken", UITheme.ACCENT))
	tiles.add_child(UITheme.stat_tile(str(stats["points"]), "Quiz points", UITheme.GOOD))
	tiles.add_child(UITheme.stat_tile("%d%%" % int(round(float(stats["accuracy"]) * 100.0)), "Accuracy", UITheme.WARN))

	if _phone():
		# Concept: one row of four tiles (level, XP, quizzes, accuracy) in place of the name card,
		# then a bar per COC and the sync state, all on the first screen.
		for n in [card, bar, tiles]:
			(n as CanvasItem).visible = false
		page.get_child(bar.get_index() + 1).visible = false        # "N XP to level" line
		var row4 := HBoxContainer.new()
		row4.add_theme_constant_override("separation", 12)
		page.add_child(row4)
		page.move_child(row4, 0)
		row4.add_child(PhoneStyle.tile("LV %d" % level, "Level", PhoneStyle.WARN))
		row4.add_child(PhoneStyle.tile(_thousands(xp), "XP", PhoneStyle.ACCENT))
		row4.add_child(PhoneStyle.tile(str(stats["quizzes"]), "Quizzes", PhoneStyle.ACCENT))
		row4.add_child(PhoneStyle.tile("%d%%" % int(round(float(stats["accuracy"]) * 100.0)), "Accuracy", PhoneStyle.GOOD))
		_overview_coc_bars(page)
		var sync_row := HBoxContainer.new()
		sync_row.add_theme_constant_override("separation", 10)
		page.add_child(sync_row)
		var waiting := QuizSyncManager.pending_count()
		sync_row.add_child(PhoneStyle.chip("Synced" if waiting == 0 else "%d waiting" % waiting, PhoneStyle.GOOD if waiting == 0 else PhoneStyle.WARN))
		sync_row.add_child(PhoneStyle.label("All results saved to your WayQuest account." if waiting == 0 else "Some results are waiting to be sent.", 14, PhoneStyle.MUTED))

	var pending := QuizSyncManager.pending_count()
	if pending > 0:
		var warn := PanelContainer.new()
		warn.add_theme_stylebox_override("panel", UITheme.panel(10, Color(0.3, 0.22, 0.05, 0.6), Color(UITheme.WARN, 0.6), 10))
		page.add_child(warn)
		var wrow := HBoxContainer.new()
		warn.add_child(wrow)
		var wl := UITheme.label("⏳  %d quiz result%s waiting to sync with your account." % [pending, "" if pending == 1 else "s"], 13, UITheme.WARN)
		wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wrow.add_child(wl)
		var sync_btn := Button.new()
		sync_btn.text = "Sync now"
		UITheme.button(sync_btn, &"secondary", 13)
		sync_btn.pressed.connect(func():
			Global.play_click()
			QuizSyncManager.flush_pending()
			get_tree().create_timer(2.5).timeout.connect(_refresh_data_pages))
		wrow.add_child(sync_btn)
		# One line per waiting result: what it is and why it has not gone through yet.
		for r in QuizSyncManager.pending_for_current_user():
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 8)
			page.add_child(line)
			var what := ""
			if String(r.get("kind", "")) == "activity":
				what = "Activity: %s" % String(r.get("quest_type", ""))
			else:
				what = "Quiz %s  ·  %d question%s" % [str(int(r.get("quiz_id", 0))), (r.get("answers", []) as Array).size(), "" if (r.get("answers", []) as Array).size() == 1 else "s"]
			var why := QuizSyncManager.last_error(r)
			var l := UITheme.label(what + ("   —   " + why if why != "" else "   —   not sent yet"), 12, UITheme.MUTED)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(l)
			var drop := Button.new()
			drop.text = "Discard"
			UITheme.button(drop, &"ghost", 12)
			var sid := String(r.get("session_id", ""))
			drop.pressed.connect(func():
				Global.play_click()
				QuizSyncManager.discard(sid)
				_refresh_data_pages())
			line.add_child(drop)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	page.add_child(actions)
	var teacher_btn := Button.new()
	teacher_btn.text = "📝  Teacher quizzes"
	teacher_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.button(teacher_btn, &"primary", 15)
	teacher_btn.pressed.connect(_open_teacher_quizzes)
	actions.add_child(teacher_btn)
	var out_btn := Button.new()
	out_btn.name = "SignOut"
	out_btn.text = "Sign out"
	out_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.button(out_btn, &"danger", 15)
	out_btn.pressed.connect(_on_sign_out.bind(out_btn))
	actions.add_child(out_btn)

	page.add_child(UITheme.label("Pop quizzes appear at random while you play. Each correct answer earns points.", 12, UITheme.MUTED))


func _phone() -> bool:
	return Global.mobile_ui != null and not Global.is_portrait


## Phones: one bar per COC (1 to 4, all its parts together) on the Overview, so progress shows
## without switching tabs. The COC Progress tab keeps the detail per part.
static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _overview_coc_bars(page: VBoxContainer) -> void:
	var by_coc: Dictionary = QuizHistory.stats()["by_coc"]
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", PhoneStyle.glass(14))
	page.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	v.add_child(PhoneStyle.label("COC PROGRESS  ·  from your quizzes", 13, PhoneStyle.ACCENT))
	var groups := {1: "Computer hardware", 2: "Networking", 3: "Servers", 4: "Maintenance"}
	for g in groups:
		var correct := 0
		var total := 0
		for key in by_coc:
			if String(key).begins_with("COC %d." % g):
				correct += int(by_coc[key].get("correct", 0))
				total += int(by_coc[key].get("total", 0))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		v.add_child(row)
		var name_lbl := PhoneStyle.label("COC %d  %s" % [g, groups[g]], 15, PhoneStyle.TEXT)
		name_lbl.custom_minimum_size.x = 260
		row.add_child(name_lbl)
		var pct := float(correct) / float(total) if total > 0 else 0.0
		var color := PhoneStyle.GOOD if pct >= 0.75 else (PhoneStyle.WARN if pct >= 0.5 else PhoneStyle.BAD)
		var bar := PhoneStyle.bar(pct, 1.0, color if total > 0 else PhoneStyle.MUTED)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		var pct_lbl := PhoneStyle.label("%d%%" % int(round(pct * 100.0)) if total > 0 else "—", 14, color if total > 0 else PhoneStyle.MUTED)
		pct_lbl.custom_minimum_size.x = 52
		pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(pct_lbl)


# ── Quiz history ────────────────────────────────────────────────────────────

func _fill_history(page: VBoxContainer) -> void:
	_clear(page)
	var entries := QuizHistory.entries()
	if entries.is_empty():
		page.add_child(_empty_state("No quizzes yet", "Pop quizzes appear at random while you play a COC quest or Free Build. Your points and results will be listed here."))
		return
	for e in entries:
		page.add_child(_history_row(e))


func _history_row(e: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.panel(12, UITheme.BG_RAISED, Color(0.3, 0.45, 0.7, 0.35), 12))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	var when := UITheme.label(_format_time(int(e["finished_at"])), 13, UITheme.MUTED)
	when.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(when)
	top.add_child(UITheme.chip("+%d pts" % int(e["points"]), UITheme.GOOD, 13))

	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 8)
	v.add_child(mid)
	var total := int(e["total"])
	var correct := int(e["correct"])
	var score_color := UITheme.GOOD if (total > 0 and correct == total) else (UITheme.WARN if correct * 2 >= total else UITheme.BAD)
	mid.add_child(UITheme.label("%d / %d correct" % [correct, total], 16, score_color))
	var seen := {}
	for a in e["answers"]:
		var tag: String = a["coc"] if a["coc"] != "" else "General"
		if not seen.has(tag):
			seen[tag] = true
			mid.add_child(UITheme.chip(tag, UITheme.ACCENT, 11))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(spacer)
	mid.add_child(UITheme.chip("✔ saved" if e["synced"] else "⏳ waiting to sync", UITheme.GOOD if e["synced"] else UITheme.WARN, 11))
	return card


# ── COC progress ────────────────────────────────────────────────────────────

func _fill_progress(page: VBoxContainer) -> void:
	_clear(page)
	page.add_child(UITheme.label("How well you know each COC, from your random quizzes.", 13, UITheme.MUTED))
	var by_coc: Dictionary = QuizHistory.stats()["by_coc"]
	for label in COC_LABELS:
		page.add_child(_progress_row(label, by_coc.get(label, {})))
	if by_coc.has("General"):
		page.add_child(_progress_row("General", by_coc["General"]))


func _progress_row(label: String, data: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.panel(10, UITheme.BG_RAISED, Color(0.3, 0.45, 0.7, 0.3), 10))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	card.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	top.add_child(UITheme.chip(label, UITheme.ACCENT, 12))
	var name_lbl := UITheme.label(COC_NAMES.get(label, "Mixed topics"), 13, UITheme.TEXT)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(name_lbl)
	var total := int(data.get("total", 0))
	var correct := int(data.get("correct", 0))
	if total == 0:
		top.add_child(UITheme.label("Not tried yet", 12, UITheme.MUTED))
		v.add_child(UITheme.progress_bar(0.0, 1.0))
	else:
		var pct := float(correct) / float(total)
		var color := UITheme.GOOD if pct >= 0.75 else (UITheme.WARN if pct >= 0.5 else UITheme.BAD)
		top.add_child(UITheme.label("%d / %d  (%d%%)" % [correct, total, int(round(pct * 100.0))], 12, color))
		v.add_child(UITheme.progress_bar(pct, 1.0, color))
	return card


# ── Leaderboard ─────────────────────────────────────────────────────────────

func _fill_leaderboard_shell(page: VBoxContainer) -> void:
	if _leaderboard_list != null and is_instance_valid(_leaderboard_list) and _leaderboard_list.get_parent() == page:
		return                     # keep the loaded list when other tabs refresh
	_clear(page)
	_leaderboard_status = UITheme.label("", 13, UITheme.MUTED)
	page.add_child(_leaderboard_status)
	_leaderboard_list = VBoxContainer.new()
	_leaderboard_list.add_theme_constant_override("separation", 6)
	page.add_child(_leaderboard_list)


func _load_leaderboard() -> void:
	_leaderboard_loaded = true
	_leaderboard_status.text = "⏳  Loading leaderboard…"
	if _leaderboard_http == null:
		_leaderboard_http = HTTPRequest.new()
		_leaderboard_http.timeout = 30.0
		add_child(_leaderboard_http)
		_leaderboard_http.request_completed.connect(_on_leaderboard)
	_leaderboard_http.request(Global.api_base + "/leaderboard.php")


func _on_leaderboard(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not data is Dictionary or not data.get("success", false):
		_leaderboard_status.text = "Couldn't load the leaderboard. Check your connection and reopen this tab."
		_leaderboard_loaded = false
		return
	var list: Array = data.get("leaderboard", [])
	_leaderboard_status.text = "" if not list.is_empty() else "No players yet."
	for c in _leaderboard_list.get_children():
		c.queue_free()
	var medals := ["🥇", "🥈", "🥉"]
	var rank := 1
	for entry in list:
		var is_me: bool = String(entry.get("full_name", "")) == Global.logged_in_full_name
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.panel(10, Color(0.0, 0.35, 0.55, 0.45) if is_me else UITheme.BG_RAISED, Color(0.0, 0.8, 1.0, 0.5) if is_me else Color(0.3, 0.45, 0.7, 0.3), 10))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)
		var rank_lbl := UITheme.label(medals[rank - 1] if rank <= 3 else "%d." % rank, 15, UITheme.TEXT)
		rank_lbl.custom_minimum_size.x = 34
		row.add_child(rank_lbl)
		var name_lbl := UITheme.label(String(entry.get("full_name", "")) + ("  (you)" if is_me else ""), 14, UITheme.ACCENT if is_me else UITheme.TEXT)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(name_lbl)
		row.add_child(UITheme.label("%d XP" % int(entry.get("xp_points", 0)), 13, UITheme.GOOD))
		_leaderboard_list.add_child(card)
		rank += 1


# ── Actions / helpers ───────────────────────────────────────────────────────

func _open_teacher_quizzes() -> void:
	Global.play_click()
	var quiz_scene: PackedScene = load("res://scenes/quiz.tscn")
	if quiz_scene == null:
		return
	var cl := CanvasLayer.new()
	cl.layer = 120
	cl.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(cl)
	var quiz = quiz_scene.instantiate()
	cl.add_child(quiz)
	quiz.show_quiz_list()
	quiz.quiz_closed.connect(func(_xp: int): cl.queue_free())


## Two-step sign out so a mis-tap does not log the player out.
func _on_sign_out(btn: Button) -> void:
	Global.play_click()
	if not _signout_armed:
		_signout_armed = true
		btn.text = "Tap again to sign out"
		get_tree().create_timer(3.0).timeout.connect(func():
			_signout_armed = false
			if is_instance_valid(btn):
				btn.text = "Sign out")
		return
	AuthManager.logout()
	get_tree().paused = false
	queue_free()
	Global.change_scene_smooth("res://scenes/panologin.tscn", 0.4, 0.4)


func _empty_state(title: String, body: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.custom_minimum_size = Vector2(0, 220)
	var icon := UITheme.label("📋", 40)
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(icon)
	var t := UITheme.label(title, 18, UITheme.TEXT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var b := UITheme.label(body, 13, UITheme.MUTED)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(b)
	return box


func _initials(full_name: String) -> String:
	var parts := full_name.strip_edges().split(" ", false)
	if parts.is_empty():
		return "?"
	var s := parts[0].substr(0, 1)
	if parts.size() > 1:
		s += parts[parts.size() - 1].substr(0, 1)
	return s.to_upper()


func _role_line() -> String:
	var role: String = {"grade7_student": "Grade 7 Student", "seniorhigh_student": "Senior High Student", "teacher": "Teacher", "admin": "Administrator"}.get(Global.logged_in_role, "Guest")
	var cls := ""
	if Global.logged_in_grade_level != "" and Global.logged_in_section != "":
		cls = "%s  ·  %s" % [Global.logged_in_grade_level, Global.logged_in_section]
	elif Global.logged_in_grade_level != "":
		cls = Global.logged_in_grade_level
	elif Global.logged_in_section != "":
		cls = Global.logged_in_section
	return role if cls == "" else "%s  |  %s" % [role, cls]


func _format_time(unix: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(unix + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var hour: int = d["hour"]
	var suffix := "AM" if hour < 12 else "PM"
	return "%s %d, %d  ·  %d:%02d %s" % [months[int(d["month"]) - 1], d["day"], d["year"], (hour + 11) % 12 + 1, d["minute"], suffix]

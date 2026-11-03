# Scripts/coc1/Coc13Bios.gd
# COC 1.3 only: configure the BIOS to the hardware specification, not just the boot settings.
#   - Main tab: the CMOS clock was reset (01/01/2015 00:00), so set the System Date and Time, and
#     confirm that the detected CPU, memory and storage match the unit's spec sheet.
#   - Advanced tab: SATA Configuration starts in IDE; the SSD needs AHCI.
# Values are drafts until F10 (Save & Reset), like the boot settings. Saving with a wrong one shows
# why. COC_BaseScript creates this node in _setup_coc1_3_environment and calls the hooks below; no
# other mission or mode loads it.
extends Node

const SPEC_SHEET := "Spec sheet (Unit PC-01): CPU Intel Core i7-12700K  ·  RAM 2 × 8 GB DDR4 (16 GB)  ·  Storage SSD 120 GB"
const WRONG_DATE := "Thu 01/01/2015"
const WRONG_TIME := "00:00:12"
const SATA_DEFAULT := "IDE"
const SPEC_ANSWERS := [
	"All detected hardware matches the spec sheet",
	"Only 8 GB of memory is detected",
	"A different CPU is detected",
]

var spec_checked := false        # a check, not a setting: it stays done once answered correctly

var _today := ""
var _now := ""
var _saved := {"date": WRONG_DATE, "time": WRONG_TIME, "sata": SATA_DEFAULT}
var _draft := {}
var _host: Node = null


func setup(host: Node) -> void:
	_host = host
	var d := Time.get_datetime_dict_from_system()
	var days := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
	_today = "%s %02d/%02d/%04d" % [days[d["weekday"]], d["month"], d["day"], d["year"]]
	_now = "%02d:%02d:00" % [d["hour"], d["minute"]]
	_draft = _saved.duplicate()


## Entering the BIOS starts from the saved values.
func load_saved() -> void:
	_draft = _saved.duplicate()


## "Restore Defaults" on the Save & Exit tab.
func restore_defaults() -> void:
	_draft = {"date": WRONG_DATE, "time": WRONG_TIME, "sata": SATA_DEFAULT}


## F10 confirmed: the drafts become the saved values.
func commit() -> void:
	_saved = _draft.duplicate()


func clock_set() -> bool:
	return _draft["date"] == _today and _draft["time"] == _now


func main_done() -> bool:
	return clock_set() and spec_checked


func sata_done() -> bool:
	return _draft["sata"] == "AHCI"


## The first problem with the saved values as [title, message], or [] when they are right.
func save_error() -> Array:
	if not (_saved["date"] == _today and _saved["time"] == _now):
		return ["⏰ SYSTEM CLOCK NOT SET", "The CMOS clock still shows %s %s. Set the System Date and Time on the Main tab to today, %s %s." % [_saved["date"], _saved["time"], _today, _now]]
	if not spec_checked:
		return ["📋 HARDWARE NOT CHECKED", "Compare the detected CPU, memory and storage on the Main tab with the spec sheet before you change other settings (select 'Spec Sheet Check')."]
	if _saved["sata"] != "AHCI":
		return ["💾 SATA MODE: " + _saved["sata"], "The 120 GB SSD needs AHCI mode for full speed and TRIM. Set Advanced > SATA Configuration to AHCI."]
	return []


func main_items() -> Array:
	return [
		["System Date", "[ " + _draft["date"] + " ]"],
		["System Time", "[ " + _draft["time"] + " ]"],
		["BIOS Version", "Aptio 2.20.1270"],
		["Processor", "Intel Core i7-12700K @ 3.60GHz"],
		["Total Memory", "16384 MB (DDR4 3200MHz)"],
		["System Language", "[ English ]"],
		["Spec Sheet Check", "[ ✓ Matches ]" if spec_checked else "[ Not checked ]"],
	]


func main_note() -> String:
	return "\n" + SPEC_SHEET + "\n* Press [RIGHT ARROW] for the Advanced, Boot and Security tabs."


func advanced_items() -> Array:
	return [
		["CPU Configuration", "> Submenu"],
		["SATA Configuration", "[ " + _draft["sata"] + " ]"],
		["USB Configuration", "[ Enabled ]"],
		["Onboard Devices Configuration", "> Submenu"],
	]


## Enter / click on a Main or Advanced item. True when the item belongs to COC 1.3.
func activate(tab: int, index: int) -> bool:
	if tab == 0 and index == 0:
		_pick("System Date", [WRONG_DATE, _today, "Sat 12/31/2016"], _draft["date"], func(v): _draft["date"] = v)
		return true
	if tab == 0 and index == 1:
		_pick("System Time", [WRONG_TIME, _now, "12:00:00"], _draft["time"], func(v): _draft["time"] = v)
		return true
	if tab == 0 and index == 6:
		if spec_checked:
			return true
		_host._open_bios_option_picker("Spec Sheet Check", SPEC_ANSWERS, "", func(v):
			if v == SPEC_ANSWERS[0]:
				spec_checked = true
			else:
				_host._show_assessment_error_popup("📋 LOOK AGAIN", "Compare each line: the BIOS shows an Intel Core i7-12700K and 16384 MB (16 GB) of memory, exactly what the spec sheet lists.")
			_changed()
		)
		return true
	if tab == 1 and index == 1:
		_pick("SATA Configuration", ["IDE", "AHCI", "RAID"], _draft["sata"], func(v): _draft["sata"] = v)
		return true
	return false


func _pick(item: String, options: Array, current: String, apply: Callable) -> void:
	_host._open_bios_option_picker(item, options, current, func(v):
		apply.call(v)
		_changed()
	)


func _changed() -> void:
	_host._update_task_tracker_coc1_3()
	_host._refresh_checklist_items_unified_active()
	_host._refresh_bios_ui()

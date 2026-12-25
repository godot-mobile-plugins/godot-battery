#
# Copyright (c) 2026-present https://github.com/MAsif786
#

@tool
@icon("icon.png")
class_name Battery extends Node

## Emitted after start_monitoring() whenever the device reports a battery change. iOS reports level changes no more
## than once a minute.
signal battery_changed(info: Dictionary)

const PLUGIN_SINGLETON_NAME: String = "@pluginName@"

var _plugin_singleton: Object


func _ready() -> void:
	_update_plugin()


func _notification(a_what: int) -> void:
	if a_what == NOTIFICATION_APPLICATION_RESUMED:
		_update_plugin()


func _update_plugin() -> void:
	if _plugin_singleton == null:
		if Engine.has_singleton(PLUGIN_SINGLETON_NAME):
			_plugin_singleton = Engine.get_singleton(PLUGIN_SINGLETON_NAME)
			_connect_signals()
		elif not Engine.is_editor_hint():
			GmpLogger.log_error("%s singleton not found on this platform!" % PLUGIN_SINGLETON_NAME)


func _connect_signals() -> void:
	_plugin_singleton.connect("battery_changed", _on_battery_changed)


## Keys: percent (0..100, -1 unknown), plugged, plug_type (0 none, 1 wall, 2 USB, 4 wireless, 8 dock, -1 plugged in
## but the type is unknown, as on iOS), voltage_mv (0 when unknown, as on iOS), current_ma (-1 when the device does not
## report it, as on iOS). Empty when there is no native plugin.
func get_battery() -> Dictionary:
	if _plugin_singleton:
		return _plugin_singleton.get_battery()
	GmpLogger.log_error("%s plugin not initialized" % PLUGIN_SINGLETON_NAME)
	return {}


func start_monitoring() -> void:
	if _plugin_singleton:
		_plugin_singleton.start_monitoring()


func stop_monitoring() -> void:
	if _plugin_singleton:
		_plugin_singleton.stop_monitoring()


func _on_battery_changed(info: Dictionary) -> void:
	battery_changed.emit(info)

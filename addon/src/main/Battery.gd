#
# Copyright (c) 2026-present https://github.com/MAsif786
#

@tool
@icon("icon.png")
class_name Battery extends Node

## Emitted while this node is monitoring (see [method start_monitoring]): first with the current state, then whenever
## the device reports a battery change. iOS reports level changes no more than once a minute.
signal battery_changed(info: Dictionary)

const PLUGIN_SINGLETON_NAME: String = "@pluginName@"

# Nodes that are listening to the native plugin. They all share it, so it must stay on until the last one stops.
static var _listeners: Array[Battery] = []

var _plugin_singleton: Object
# True from start_monitoring() to stop_monitoring(). The node listens only while it's also in the scene tree.
var _monitoring: bool = false


func _ready() -> void:
	_update_plugin()


func _notification(a_what: int) -> void:
	match a_what:
		NOTIFICATION_APPLICATION_RESUMED:
			_update_plugin()
		NOTIFICATION_ENTER_TREE:
			_start_listening()
		NOTIFICATION_EXIT_TREE:
			_stop_listening()


func _update_plugin() -> void:
	if _plugin_singleton == null:
		if Engine.has_singleton(PLUGIN_SINGLETON_NAME):
			_plugin_singleton = Engine.get_singleton(PLUGIN_SINGLETON_NAME)
			_connect_signals()
			_start_listening()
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


## Makes this node emit [signal battery_changed], starting with the current state, until [method stop_monitoring] is
## called. Other Battery nodes aren't affected. While the node is outside the scene tree, monitoring is paused.
func start_monitoring() -> void:
	_monitoring = true
	_start_listening()


## Stops [signal battery_changed] for this node only.
func stop_monitoring() -> void:
	_monitoring = false
	_stop_listening()


func _start_listening() -> void:
	if not _monitoring or not _plugin_singleton or not is_inside_tree() or self in _listeners:
		return
	_listeners.append(self)
	if _listeners.size() == 1:
		_plugin_singleton.start_monitoring()
	else:
		# The native plugin sends a first reading only when it starts, so later nodes have to get their own.
		_send_first_reading.call_deferred()


func _stop_listening() -> void:
	if self not in _listeners:
		return
	_listeners.erase(self)
	# When an Android app quits, Godot frees the native plugin before the scene tree.
	if _listeners.is_empty() and is_instance_valid(_plugin_singleton):
		_plugin_singleton.stop_monitoring()


func _send_first_reading() -> void:
	if self in _listeners:
		var __info: Dictionary = _plugin_singleton.get_battery()
		if not __info.is_empty():
			battery_changed.emit(__info)


func _on_battery_changed(info: Dictionary) -> void:
	if self in _listeners:
		battery_changed.emit(info)

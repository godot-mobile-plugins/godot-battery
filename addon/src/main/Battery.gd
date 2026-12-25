#
# Copyright (c) 2026-present https://github.com/MAsif786
#

@tool
@icon("icon.png")
class_name Battery extends Node

## Emitted while this node is monitoring (see [method start_monitoring]): first with the current state, then whenever
## the device reports a battery change. iOS reports level changes no more than once a minute.
signal battery_changed(info: Dictionary)

## What the battery is doing, as in the [code]status[/code] key of [method get_battery]. The numbers are Android's.
enum Status {
	UNKNOWN = 1,  ## The device doesn't say.
	CHARGING = 2,  ## The battery is charging. iOS also says so while charging is paused.
	DISCHARGING = 3,  ## The battery is running down.
	NOT_CHARGING = 4,  ## Plugged in but not charging, for example because charging is paused. Never on iOS.
	FULL = 5,  ## The battery is full.
}

## What the device is plugged into, as in the [code]plug_type[/code] key of [method get_battery]. The numbers are
## Android's, and -1 is for iOS.
enum PlugType {
	UNKNOWN = -1,  ## Plugged in, but iOS doesn't say into what.
	NONE = 0,  ## Not plugged in.
	WALL = 1,  ## A wall charger.
	USB = 2,  ## A USB port, for example of a computer.
	WIRELESS = 4,  ## A wireless charger.
	DOCK = 8,  ## A dock.
}

const PLUGIN_SINGLETON_NAME: String = "@pluginName@"

# Nodes that are listening to the native plugin. They all share it, so it must stay on until the last one stops.
static var _listeners: Array[Battery] = []

var _plugin_singleton: Object
# Whether the native plugin was missing when this node looked for it. An empty _plugin_singleton doesn't tell: it's also
# empty before the node is ready, and after Android has freed the plugin while the game quits.
var _plugin_missing: bool = false
# Warnings that this node has already logged, see _report_missing_plugin().
var _logged_warnings: Array[String] = []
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
		_plugin_missing = not Engine.has_singleton(PLUGIN_SINGLETON_NAME)
		if _plugin_missing:
			_report_missing_plugin("%s singleton not found on this platform!" % PLUGIN_SINGLETON_NAME)
		else:
			_plugin_singleton = Engine.get_singleton(PLUGIN_SINGLETON_NAME)
			_connect_signals()
			_start_listening()


# In a project that runs from the editor, the native plugin can't be there, so its absence is only a warning. Each node
# logs each warning once, or a game that reads the battery regularly would fill the debugger. In an exported build, it's
# an error every time. Inside the editor, nothing is logged.
func _report_missing_plugin(a_message: String) -> void:
	if OS.has_feature("editor_runtime"):
		if a_message not in _logged_warnings:
			_logged_warnings.append(a_message)
			GmpLogger.log_warn(a_message)
	elif not OS.has_feature("editor"):
		GmpLogger.log_error(a_message)


func _connect_signals() -> void:
	_plugin_singleton.connect("battery_changed", _on_battery_changed)


## Keys: percent (0..100, -1 unknown), status (see [enum Status]), plugged, plug_type (see [enum PlugType]),
## voltage_mv (0 when unknown, as on iOS), current_ma (-1 when the device does not report it, as on iOS), present
## (false when the device has no battery, such as a TV box). Empty when there is no native plugin.
func get_battery() -> Dictionary:
	if _plugin_singleton:
		return _plugin_singleton.get_battery()
	_report_missing_plugin("%s plugin not initialized: get_battery() isn't available" % PLUGIN_SINGLETON_NAME)
	return {}


## Makes this node emit [signal battery_changed], starting with the current state, until [method stop_monitoring] is
## called. Other Battery nodes aren't affected. While the node is outside the scene tree, monitoring is paused.
func start_monitoring() -> void:
	_monitoring = true
	_start_listening()
	if _plugin_missing:
		_report_missing_plugin("%s plugin not initialized: start_monitoring() isn't available" % PLUGIN_SINGLETON_NAME)


## Stops [signal battery_changed] for this node only.
func stop_monitoring() -> void:
	_monitoring = false
	_stop_listening()
	if _plugin_missing:
		_report_missing_plugin("%s plugin not initialized: stop_monitoring() isn't available" % PLUGIN_SINGLETON_NAME)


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

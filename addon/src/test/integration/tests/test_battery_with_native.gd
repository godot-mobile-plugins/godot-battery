#
# Copyright (c) 2026-present https://github.com/MAsif786
#

# Checks how the Battery node uses the native singleton when the mobile part of the plugin is
# present. A fake singleton stands in for it and returns what the iOS plugin returns.
extends IntegrationTest

const SINGLETON_NAME: String = "BatteryPlugin"

## What the iOS plugin returns at 42% while charging: iOS doesn't say what the device is plugged
## into, and reports neither the voltage nor the current.
const IOS_CHARGING_INFO: Dictionary = {
	"current_ma": -1,
	"percent": 42,
	"plug_type": -1,
	"plugged": true,
	"present": true,
	"status": 2,
	"voltage_mv": 0,
}

const IOS_UNPLUGGED_INFO: Dictionary = {
	"current_ma": -1,
	"percent": 41,
	"plug_type": 0,
	"plugged": false,
	"present": true,
	"status": 3,
	"voltage_mv": 0,
}


## Has the methods and the signal that the native plugins register.
class FakeBatteryPlugin:
	extends Object

	signal battery_changed(info: Dictionary)

	var info: Dictionary = {}
	var calls: PackedStringArray = []

	func get_battery() -> Dictionary:
		calls.append("get_battery")
		return info

	func start_monitoring() -> void:
		calls.append("start_monitoring")

	func stop_monitoring() -> void:
		calls.append("stop_monitoring")


var _fake: FakeBatteryPlugin
var _node: Battery


func before_each() -> void:
	_fake = FakeBatteryPlugin.new()
	Engine.register_singleton(SINGLETON_NAME, _fake)
	_node = Battery.new()


func after_each() -> void:
	if is_instance_valid(_node):
		_node.free()
	_node = null
	if Engine.has_singleton(SINGLETON_NAME):
		Engine.unregister_singleton(SINGLETON_NAME)
	_fake.free()
	_fake = null
	# The native plugin was there, so a node may only warn where a test expects it.
	expect_warning(SINGLETON_NAME, 0)


func _add_node() -> void:
	tree.root.add_child(_node)
	await wait_frames()


func _battery_changed_connections() -> int:
	return _fake.get_signal_connection_list("battery_changed").size()


func test_ready_connects_to_native_battery_changed() -> void:
	await _add_node()
	assert_eq(_battery_changed_connections(), 1, "the node must listen to the native battery_changed signal")


func test_get_battery_returns_native_dictionary() -> void:
	_fake.info = IOS_CHARGING_INFO.duplicate()
	await _add_node()
	assert_eq(_node.get_battery(), IOS_CHARGING_INFO)
	assert_eq(_fake.calls, PackedStringArray(["get_battery"]))


func test_statuses_have_the_numbers_of_the_native_plugins() -> void:
	assert_eq(Battery.Status, {"UNKNOWN": 1, "CHARGING": 2, "DISCHARGING": 3, "NOT_CHARGING": 4, "FULL": 5})


func test_plug_types_have_the_numbers_of_the_native_plugins() -> void:
	assert_eq(Battery.PlugType, {"UNKNOWN": -1, "NONE": 0, "WALL": 1, "USB": 2, "WIRELESS": 4, "DOCK": 8})


func test_start_monitoring_calls_native_plugin() -> void:
	await _add_node()
	_node.start_monitoring()
	assert_eq(_fake.calls, PackedStringArray(["start_monitoring"]))


func test_stop_monitoring_calls_native_plugin() -> void:
	await _add_node()
	_node.start_monitoring()
	_node.stop_monitoring()
	assert_eq(_fake.calls, PackedStringArray(["start_monitoring", "stop_monitoring"]))


func test_battery_changed_relays_native_info() -> void:
	var __received: Array[Dictionary] = []
	_node.battery_changed.connect(func(a_info: Dictionary) -> void: __received.append(a_info))
	await _add_node()
	_node.start_monitoring()
	_fake.battery_changed.emit(IOS_CHARGING_INFO)
	assert_eq(__received.size(), 1, "battery_changed must be emitted once")
	if __received.size() == 1:
		assert_eq(__received[0], IOS_CHARGING_INFO)


func test_battery_changed_relays_each_change_in_order() -> void:
	var __received: Array[Dictionary] = []
	_node.battery_changed.connect(func(a_info: Dictionary) -> void: __received.append(a_info))
	await _add_node()
	_node.start_monitoring()
	_fake.battery_changed.emit(IOS_CHARGING_INFO)
	_fake.battery_changed.emit(IOS_UNPLUGGED_INFO)
	assert_eq(__received.size(), 2, "battery_changed must be emitted for each change")
	if __received.size() == 2:
		assert_eq(__received[0], IOS_CHARGING_INFO)
		assert_eq(__received[1], IOS_UNPLUGGED_INFO)


func test_application_resumed_keeps_one_connection() -> void:
	await _add_node()
	_node.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(_battery_changed_connections(), 1, "resuming must not connect battery_changed again")


func test_application_resumed_finds_singleton_registered_later() -> void:
	Engine.unregister_singleton(SINGLETON_NAME)
	await _add_node()
	expect_warning("%s singleton not found on this platform!" % SINGLETON_NAME)

	Engine.register_singleton(SINGLETON_NAME, _fake)
	_node.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_fake.info = IOS_UNPLUGGED_INFO.duplicate()

	assert_eq(_battery_changed_connections(), 1)
	assert_eq(_node.get_battery(), IOS_UNPLUGGED_INFO)
	_node.start_monitoring()
	_node.stop_monitoring()
	assert_eq(_fake.calls, PackedStringArray(["get_battery", "start_monitoring", "stop_monitoring"]))


func test_freed_node_stops_listening_to_native_plugin() -> void:
	await _add_node()
	_node.free()
	assert_eq(_battery_changed_connections(), 0, "a freed node must not stay connected")
	_fake.battery_changed.emit(IOS_CHARGING_INFO)

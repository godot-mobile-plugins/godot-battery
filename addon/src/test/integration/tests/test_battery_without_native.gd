#
# Copyright (c) 2026-present https://github.com/MAsif786
#

# Checks how the Battery node behaves when the mobile (Android/iOS) part of the plugin is
# missing, as on a desktop build: it must report the missing singleton and fail safely. The tests
# run on a Godot editor build, like a project run from the editor, so everything is reported as a
# warning; exported builds report it as an error.
extends IntegrationTest

const SINGLETON_NAME: String = "BatteryPlugin"

var _node: Battery


func before_each() -> void:
	_node = Battery.new()


func after_each() -> void:
	if is_instance_valid(_node):
		_node.free()
	_node = null


func _add_node() -> void:
	tree.root.add_child(_node)
	await wait_frames()


func test_native_singleton_is_not_available() -> void:
	assert_false(Engine.has_singleton(SINGLETON_NAME), "no native plugin is expected in headless desktop Godot")


func test_ready_warns_about_missing_singleton() -> void:
	await _add_node()
	expect_warning("%s singleton not found on this platform!" % SINGLETON_NAME)


func test_get_battery_warns_and_returns_empty_dictionary() -> void:
	await _add_node()
	assert_eq(_node.get_battery(), {})
	expect_warning("%s plugin not initialized: get_battery()" % SINGLETON_NAME)


func test_start_monitoring_warns() -> void:
	await _add_node()
	_node.start_monitoring()
	expect_warning("%s plugin not initialized: start_monitoring()" % SINGLETON_NAME)


func test_stop_monitoring_warns() -> void:
	await _add_node()
	_node.stop_monitoring()
	expect_warning("%s plugin not initialized: stop_monitoring()" % SINGLETON_NAME)


func test_node_logs_each_warning_only_once() -> void:
	await _add_node()
	for __i in 3:
		assert_eq(_node.get_battery(), {})
		_node.start_monitoring()
		_node.stop_monitoring()
		_node.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	expect_warning("singleton not found")
	expect_warning("get_battery()")
	expect_warning("start_monitoring()")
	expect_warning("stop_monitoring()")
	expect_warning(SINGLETON_NAME, 0)


func test_each_node_logs_its_own_warnings() -> void:
	await _add_node()
	_node.get_battery()
	var __second: Battery = Battery.new()
	tree.root.add_child(__second)
	await wait_frames()
	__second.get_battery()
	__second.free()
	expect_warning("singleton not found", 2)
	expect_warning("get_battery()", 2)


func test_start_before_ready_leaves_the_warning_to_ready() -> void:
	_node.start_monitoring()
	expect_warning(SINGLETON_NAME, 0)
	await _add_node()
	expect_warning("singleton not found")


func test_battery_changed_signal_is_declared() -> void:
	assert_true(_node.has_signal("battery_changed"), "battery_changed signal must exist")
	var __args: Array = []
	for __signal in _node.get_signal_list():
		if __signal.name == "battery_changed":
			__args = __signal.args
	assert_eq(__args.size(), 1, "battery_changed must have one argument")
	if __args.size() == 1:
		assert_eq(__args[0].type, TYPE_DICTIONARY, "battery_changed argument must be a Dictionary")

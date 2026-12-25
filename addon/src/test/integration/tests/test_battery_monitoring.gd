#
# Copyright (c) 2026-present https://github.com/MAsif786
#

# Checks that each Battery node monitors on its own, although all nodes share one native plugin.
# The fake plugin behaves like the Android one.
extends IntegrationTest

const SINGLETON_NAME: String = "BatteryPlugin"


## Sends the current state when monitoring starts, and changes only while it is on.
class FakeBatteryPlugin:
	extends Object

	signal battery_changed(info: Dictionary)

	var info: Dictionary = {"percent": 50}
	var monitoring: bool = false
	var calls: PackedStringArray = []

	func get_battery() -> Dictionary:
		return info

	func start_monitoring() -> void:
		calls.append("start")
		if not monitoring:
			monitoring = true
			_emit_info.call_deferred()

	func stop_monitoring() -> void:
		calls.append("stop")
		monitoring = false

	func change_percent(a_percent: int) -> void:
		info = {"percent": a_percent}
		_emit_info()

	func _emit_info() -> void:
		if monitoring:
			battery_changed.emit(info)


var _fake: FakeBatteryPlugin
var _nodes: Array[Node] = []
var _received: Dictionary[int, Array] = {}


func before_each() -> void:
	_fake = FakeBatteryPlugin.new()
	Engine.register_singleton(SINGLETON_NAME, _fake)


func after_each() -> void:
	for __node in _nodes:
		if is_instance_valid(__node):
			__node.free()
	_nodes.clear()
	_received.clear()
	if Engine.has_singleton(SINGLETON_NAME):
		Engine.unregister_singleton(SINGLETON_NAME)
	if is_instance_valid(_fake):
		_fake.free()
	_fake = null
	# The native plugin was there, so a node may only warn where a test expects it.
	expect_warning(SINGLETON_NAME, 0)


## Creates a node that isn't in the scene tree yet and records what it emits.
func _create_node() -> Battery:
	var __node: Battery = Battery.new()
	var __percents: Array = []
	__node.battery_changed.connect(func(a_info: Dictionary) -> void: __percents.append(a_info["percent"]))
	_nodes.append(__node)
	_received[__node.get_instance_id()] = __percents
	return __node


func _add_node() -> Battery:
	var __node: Battery = _create_node()
	tree.root.add_child(__node)
	return __node


## Adds a node, starts it and waits for its first reading.
func _add_monitoring_node() -> Battery:
	var __node: Battery = _add_node()
	__node.start_monitoring()
	await wait_frames()
	return __node


## Returns the percentages that the node has emitted since the last call.
func _take_received(a_node: Battery) -> Array:
	var __percents: Array = _received[a_node.get_instance_id()]
	var __taken: Array = __percents.duplicate()
	__percents.clear()
	return __taken


func test_stopping_one_node_keeps_the_other_monitoring() -> void:
	var __first: Battery = await _add_monitoring_node()
	var __second: Battery = await _add_monitoring_node()
	_take_received(__first)
	_take_received(__second)

	__first.stop_monitoring()
	_fake.change_percent(41)

	assert_eq(_take_received(__first), [], "a stopped node must not emit battery_changed")
	assert_eq(_take_received(__second), [41], "the other node must keep monitoring")


func test_native_plugin_starts_with_the_first_node_and_stops_with_the_last() -> void:
	var __first: Battery = await _add_monitoring_node()
	var __second: Battery = await _add_monitoring_node()
	assert_eq(_fake.calls, PackedStringArray(["start"]))

	__first.stop_monitoring()
	assert_eq(_fake.calls, PackedStringArray(["start"]))
	__second.stop_monitoring()
	assert_eq(_fake.calls, PackedStringArray(["start", "stop"]))


func test_node_emits_nothing_until_it_starts_monitoring() -> void:
	var __monitoring: Battery = await _add_monitoring_node()
	var __idle: Battery = _add_node()
	_take_received(__monitoring)

	_fake.change_percent(41)

	assert_eq(_take_received(__monitoring), [41])
	assert_eq(_take_received(__idle), [], "only nodes that monitor may emit battery_changed")


func test_signal_that_arrives_after_stop_is_ignored() -> void:
	var __node: Battery = await _add_monitoring_node()
	_take_received(__node)
	__node.stop_monitoring()
	# A change can still be on its way from Android's main thread when monitoring stops.
	_fake.battery_changed.emit({"percent": 41})
	assert_eq(_take_received(__node), [])


func test_starting_twice_takes_only_one_stop() -> void:
	var __node: Battery = await _add_monitoring_node()
	__node.start_monitoring()
	__node.stop_monitoring()
	assert_eq(_fake.calls, PackedStringArray(["start", "stop"]))


func test_stopping_twice_keeps_the_other_node_monitoring() -> void:
	var __first: Battery = await _add_monitoring_node()
	await _add_monitoring_node()
	__first.stop_monitoring()
	__first.stop_monitoring()
	assert_true(_fake.monitoring, "the second node is still monitoring")


func test_freeing_the_last_monitoring_node_stops_native_plugin() -> void:
	var __first: Battery = await _add_monitoring_node()
	var __second: Battery = await _add_monitoring_node()
	__first.free()
	assert_true(_fake.monitoring, "the second node is still monitoring")
	__second.queue_free()
	await wait_frames(2)
	assert_false(_fake.monitoring, "freeing the last monitoring node must stop the native plugin")


func test_node_in_the_next_scene_gets_a_first_reading() -> void:
	var __old_scene: Battery = await _add_monitoring_node()
	__old_scene.free()
	var __new_scene: Battery = await _add_monitoring_node()
	assert_eq(_take_received(__new_scene), [50])


func test_node_that_starts_later_gets_its_own_first_reading() -> void:
	var __first: Battery = await _add_monitoring_node()
	_take_received(__first)
	var __second: Battery = _add_node()

	__second.start_monitoring()
	assert_eq(_take_received(__second), [], "as on Android, the first reading must not arrive during the call")
	await wait_frames()

	assert_eq(_take_received(__second), [50])
	assert_eq(_take_received(__first), [], "the first node must not get it again")


func test_first_reading_is_dropped_when_the_node_stops_before_it_arrives() -> void:
	await _add_monitoring_node()
	var __second: Battery = _add_node()
	__second.start_monitoring()
	__second.stop_monitoring()
	await wait_frames()
	assert_eq(_take_received(__second), [])


func test_empty_first_reading_is_not_sent() -> void:
	await _add_monitoring_node()
	_fake.info = {}
	var __second: Battery = await _add_monitoring_node()
	assert_eq(_take_received(__second), [], "an empty dictionary isn't a reading")


func test_start_before_ready_takes_effect_in_ready() -> void:
	var __node: Battery = _create_node()
	__node.start_monitoring()
	assert_eq(_fake.calls, PackedStringArray())

	tree.root.add_child(__node)
	await wait_frames()

	assert_eq(_fake.calls, PackedStringArray(["start"]))
	assert_eq(_take_received(__node), [50])


func test_stop_before_ready_cancels_the_start() -> void:
	var __node: Battery = _create_node()
	__node.start_monitoring()
	__node.stop_monitoring()
	tree.root.add_child(__node)
	await wait_frames()
	assert_eq(_fake.calls, PackedStringArray())


func test_start_takes_effect_when_native_plugin_is_found_on_resume() -> void:
	Engine.unregister_singleton(SINGLETON_NAME)
	var __node: Battery = await _add_monitoring_node()
	expect_warning("%s singleton not found on this platform!" % SINGLETON_NAME)
	expect_warning("%s plugin not initialized: start_monitoring()" % SINGLETON_NAME)

	Engine.register_singleton(SINGLETON_NAME, _fake)
	__node.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await wait_frames()

	assert_eq(_take_received(__node), [50])


func test_node_pauses_monitoring_while_it_is_outside_the_tree() -> void:
	var __node: Battery = await _add_monitoring_node()
	_take_received(__node)

	tree.root.remove_child(__node)
	assert_false(_fake.monitoring, "a node outside the tree must not keep the native plugin on")
	_fake.battery_changed.emit({"percent": 41})
	assert_eq(_take_received(__node), [])

	tree.root.add_child(__node)
	assert_true(_fake.monitoring, "monitoring must go on when the node is back")
	await wait_frames()
	assert_eq(_take_received(__node), [50])


func test_start_outside_the_tree_takes_effect_when_the_node_is_back() -> void:
	var __node: Battery = _add_node()
	tree.root.remove_child(__node)
	__node.start_monitoring()
	assert_eq(_fake.calls, PackedStringArray(), "a node outside the tree must not turn the native plugin on")

	tree.root.add_child(__node)
	await wait_frames()
	assert_eq(_take_received(__node), [50])


func test_moved_node_keeps_monitoring() -> void:
	var __node: Battery = await _add_monitoring_node()
	var __new_parent: Node = Node.new()
	_nodes.append(__new_parent)
	tree.root.add_child(__new_parent)

	__node.reparent(__new_parent)
	await wait_frames()
	_take_received(__node)
	_fake.change_percent(41)

	assert_eq(_take_received(__node), [41])


func test_node_leaves_the_tree_after_native_plugin_was_freed() -> void:
	var __node: Battery = await _add_monitoring_node()
	# When an Android app quits, Godot frees the native plugin before the scene tree.
	Engine.unregister_singleton(SINGLETON_NAME)
	_fake.free()
	__node.free()
	assert_false(is_instance_valid(__node))


func test_stop_after_native_plugin_was_freed_logs_nothing() -> void:
	var __node: Battery = await _add_monitoring_node()
	# A game that calls stop_monitoring() in _exit_tree() does this when an Android app quits.
	Engine.unregister_singleton(SINGLETON_NAME)
	_fake.free()
	tree.root.remove_child(__node)
	__node.stop_monitoring()
	expect_warning(SINGLETON_NAME, 0)

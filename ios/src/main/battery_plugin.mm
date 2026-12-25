//
// © 2026-present https://github.com/MAsif786
//

#import "battery_plugin.h"

#import "battery_plugin-Swift.h"

#import "battery_logger.h"

const String BATTERY_CHANGED_SIGNAL = "battery_changed";

BatteryPlugin *BatteryPlugin::instance = NULL;

void BatteryPlugin::_bind_methods() {
	ClassDB::bind_method(D_METHOD("get_battery"), &BatteryPlugin::get_battery);
	ClassDB::bind_method(D_METHOD("start_monitoring"), &BatteryPlugin::start_monitoring);
	ClassDB::bind_method(D_METHOD("stop_monitoring"), &BatteryPlugin::stop_monitoring);

	ADD_SIGNAL(MethodInfo(BATTERY_CHANGED_SIGNAL, PropertyInfo(Variant::DICTIONARY, "info")));
}

Dictionary BatteryPlugin::get_battery() {
	os_log_debug(battery_log, "::get_battery()");

	return to_godot_dictionary([battery getBattery]);
}

void BatteryPlugin::start_monitoring() {
	os_log_debug(battery_log, "::start_monitoring()");

	[battery startMonitoring];
}

void BatteryPlugin::stop_monitoring() {
	os_log_debug(battery_log, "::stop_monitoring()");

	[battery stopMonitoring];
}

Dictionary BatteryPlugin::to_godot_dictionary(NSDictionary *p_info) {
	// Sorted, because a dictionary from Swift can list its keys in a different order each time.
	NSMutableArray<NSString *> *keys = [NSMutableArray arrayWithCapacity:p_info.count];
	for (id key in p_info) {
		if ([key isKindOfClass:[NSString class]]) {
			[keys addObject:key];
		} else {
			os_log_error(battery_log, "Skipping battery info key %{public}@: not a string", key);
		}
	}
	[keys sortUsingSelector:@selector(compare:)];

	Dictionary godot_dictionary;

	for (NSString *key in keys) {
		id value = p_info[key];

		if (![value isKindOfClass:[NSNumber class]]) {
			os_log_error(battery_log, "Skipping battery info %{public}@ = %{public}@: not a number", key, value);
			continue;
		}

		NSNumber *number = value;
		Variant godot_value;
		if (CFGetTypeID((__bridge CFTypeRef)number) == CFBooleanGetTypeID()) {
			godot_value = (bool)number.boolValue;
		} else if (CFNumberIsFloatType((__bridge CFNumberRef)number)) {
			godot_value = number.doubleValue;
		} else {
			godot_value = (int64_t)number.longLongValue;
		}

		godot_dictionary[String::utf8([key UTF8String])] = godot_value;
	}

	return godot_dictionary;
}

BatteryPlugin::BatteryPlugin() : BatteryPlugin([[Battery alloc] init]) {}

BatteryPlugin::BatteryPlugin(Battery *p_battery) {
	os_log_debug(battery_log, "Plugin singleton constructor");

	battery = p_battery;
	battery.onBatteryChanged = ^(NSDictionary *info) {
		call_deferred("emit_signal", BATTERY_CHANGED_SIGNAL, to_godot_dictionary(info));
	};

	ERR_FAIL_COND(instance != NULL);

	instance = this;
}

BatteryPlugin::~BatteryPlugin() {
	os_log_debug(battery_log, "Plugin singleton destructor");

	// Battery calls onBatteryChanged only on the main thread, where the engine also destroys
	// this object, so once the callback is cleared it can't reach a destroyed plugin.
	battery.onBatteryChanged = nil;
	[battery stopMonitoring];
	battery = nil;

	if (instance == this) {
		instance = nullptr;
	}
}

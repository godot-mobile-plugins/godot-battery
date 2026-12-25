//
// © 2026-present https://github.com/MAsif786
//

#ifndef battery_plugin_h
#define battery_plugin_h

#import <Foundation/Foundation.h>

#include "core/object/class_db.h"
#include "core/object/object.h"

@class Battery;

extern const String BATTERY_CHANGED_SIGNAL;

// Notes for plugin authors targeting Godot 4.8+:
// - GDCLASS types are no longer copy-assignable (the macro deletes operator=).
//   Keep engine objects behind pointers, as this singleton does; never assign one
//   Object-derived instance to another.
// - The memdelete_notnull() macro was removed. memdelete() now ignores nullptr,
//   so guard with a plain null check or call memdelete() directly.
class BatteryPlugin : public Object {
	GDCLASS(BatteryPlugin, Object);

private:
	static BatteryPlugin *instance; // Singleton instance

	Battery *battery;

	static void _bind_methods();

public:
	Dictionary get_battery();
	void start_monitoring();
	void stop_monitoring();

	// Converts a dictionary from Battery to a Godot Dictionary with its keys in sorted order.
	// NSNumber values become bool, int or float; entries with other values or with keys that are
	// not strings are left out.
	static Dictionary to_godot_dictionary(NSDictionary *p_info);

	// Reads the device battery.
	BatteryPlugin();

	// Uses the given Battery, so tests can give it a fake device.
	explicit BatteryPlugin(Battery *p_battery);

	~BatteryPlugin();
};

#endif /* battery_plugin_h */

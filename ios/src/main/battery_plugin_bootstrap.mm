//
// © 2026-present https://github.com/MAsif786
//

#import <Foundation/Foundation.h>

#import "battery_logger.h"
#import "battery_plugin.h"
#import "battery_plugin_bootstrap.h"

#import "core/config/engine.h"

// Hooking the iOS application delegate (Godot 4.8+):
// Plugins that need UIApplicationDelegate / UIWindowSceneDelegate callbacks register a
// service object with the engine's delegate. On Godot 4.8 the header and class were
// renamed; include "drivers/apple_embedded/godot_app_delegate_apple_embedded.h" and
// call [GDTAppDelegate addService:myService] (4.7 used "godot_app_delegate.h" and
// GDTApplicationDelegate). Register the service from the init function below.

BatteryPlugin *battery_plugin;

void battery_plugin_init() {
	os_log_debug(
			battery_log, "BatteryPlugin: Initializing plugin at timestamp: %f", [[NSDate date] timeIntervalSince1970]);

	battery_plugin = memnew(BatteryPlugin);
	Engine::get_singleton()->add_singleton(Engine::Singleton("BatteryPlugin", battery_plugin));
	os_log_debug(battery_log, "BatteryPlugin: Singleton registered");
}

void battery_plugin_deinit() {
	os_log_debug(battery_log, "BatteryPlugin: Deinitializing plugin");
	battery_log = NULL; // Prevent accidental reuse

	if (battery_plugin) {
		memdelete(battery_plugin);
		battery_plugin = nullptr;
	}
}

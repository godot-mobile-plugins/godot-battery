//
// © 2026-present https://github.com/MAsif786
//

#import <XCTest/XCTest.h>

#import "BatteryTestFixtures.h"
#import "battery_logger.h"
#import "battery_plugin.h"
#import "battery_plugin_bootstrap.h"

#include "core/config/engine.h"

// Defined in battery_plugin_bootstrap.mm.
extern BatteryPlugin *battery_plugin;

/// Tests that the plugin's init function registers the singleton that Battery.gd looks up.
@interface BatteryPluginBootstrapTests : XCTestCase
@end

@implementation BatteryPluginBootstrapTests {
	Engine *_engine;
	os_log_t _log;
}

- (void)setUp {
	[super setUp];
	[BatteryTestFixtures startGodotEngine];
	_engine = memnew(Engine);
	_log = battery_log;
}

- (void)tearDown {
	battery_plugin_deinit();
	battery_log = _log; // battery_plugin_deinit() clears it
	memdelete(_engine);
	_engine = nullptr;
	[super tearDown];
}

- (void)test_init_registersBatteryPluginSingleton {
	battery_plugin_init();

	XCTAssertTrue(
			Engine::get_singleton()->has_singleton("BatteryPlugin"), @"Battery.gd looks up the singleton by this name");
	Object *singleton = Engine::get_singleton()->get_singleton_object("BatteryPlugin");
	XCTAssertTrue(singleton == battery_plugin);
	XCTAssertTrue(Object::cast_to<BatteryPlugin>(singleton) != nullptr);
}

- (void)test_init_singletonHasBatteryAPI {
	battery_plugin_init();

	Object *singleton = Engine::get_singleton()->get_singleton_object("BatteryPlugin");
	XCTAssertTrue(singleton->has_method("get_battery"));
	XCTAssertTrue(singleton->has_method("start_monitoring"));
	XCTAssertTrue(singleton->has_method("stop_monitoring"));
	XCTAssertTrue(singleton->has_signal("battery_changed"));
}

- (void)test_deinit_freesPlugin {
	battery_plugin_init();

	battery_plugin_deinit();

	XCTAssertTrue(battery_plugin == nullptr);
}

@end

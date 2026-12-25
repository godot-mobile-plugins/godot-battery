//
// © 2026-present https://github.com/MAsif786
//

#import <XCTest/XCTest.h>

#import "BatteryTestFixtures.h"
#import "battery_plugin-Swift.h"
#import "battery_plugin.h"

#include "core/object/callable_mp.h"

// -- Helpers -------------------------------------------------------------------

/// Dictionaries emitted with battery_changed in the current test.
static Array *emitted_infos = nullptr;

static void record_battery_changed(const Dictionary &p_info) {
	emitted_infos->push_back(p_info);
}

static Variant value_of(const Dictionary &p_dictionary, const char *p_key) {
	return p_dictionary.get(String(p_key), Variant());
}

// -- BatteryPlugin -------------------------------------------------------------

/// Tests the Godot singleton through ClassDB, as GDScript calls it, with a Battery that reads a stub
/// device and observes a private notification center.
@interface BatteryPluginTests : XCTestCase
@end

@implementation BatteryPluginTests {
	BatteryDeviceStub *_device;
	NSNotificationCenter *_notificationCenter;
	Battery *_battery;
	BatteryPlugin *_plugin;
}

- (void)setUp {
	[super setUp];
	[BatteryTestFixtures startGodotEngine];
	emitted_infos = memnew(Array);

	_device = [BatteryDeviceStub stubWithLevel:0.42f state:UIDeviceBatteryStateCharging];
	_notificationCenter = [[NSNotificationCenter alloc] init];
	_battery = [[Battery alloc] initWithDevice:_device notificationCenter:_notificationCenter];
	_plugin = memnew(BatteryPlugin(_battery));
	_plugin->connect(BATTERY_CHANGED_SIGNAL, callable_mp_static(&record_battery_changed));
}

- (void)tearDown {
	[BatteryTestFixtures flushDeferredCalls];
	memdelete(_plugin);
	_plugin = nullptr;
	memdelete(emitted_infos);
	emitted_infos = nullptr;
	_battery = nil;
	[super tearDown];
}

/// Starts monitoring and forgets the first reading, for tests about what comes after it.
- (void)startMonitoringAndSkipFirstReading {
	_plugin->call("start_monitoring");
	[BatteryTestFixtures flushDeferredCalls];
	emitted_infos->clear();
}

- (void)postNotification:(NSNotificationName)name {
	[_notificationCenter postNotificationName:name object:nil];
}

// -- Registration --------------------------------------------------------------

- (void)test_bindsBatteryMethods {
	XCTAssertTrue(ClassDB::has_method("BatteryPlugin", "get_battery"));
	XCTAssertTrue(ClassDB::has_method("BatteryPlugin", "start_monitoring"));
	XCTAssertTrue(ClassDB::has_method("BatteryPlugin", "stop_monitoring"));
}

- (void)test_registersBatteryChangedSignalWithDictionaryArgument {
	MethodInfo signal;

	XCTAssertTrue(ClassDB::get_signal("BatteryPlugin", "battery_changed", &signal),
			@"Battery.gd connects to battery_changed");
	XCTAssertEqual(signal.arguments.size(), 1);
	if (signal.arguments.size() == 1) {
		XCTAssertEqual(signal.arguments[0].type, Variant::DICTIONARY);
	}
}

- (void)test_doesNotRegisterTemplateSignal {
	XCTAssertFalse(_plugin->has_signal("template_ready"));
}

- (void)test_batteryChangedSignal_matchesGDScriptSignal {
	XCTAssertTrue(BATTERY_CHANGED_SIGNAL == "battery_changed");
}

// -- get_battery() -------------------------------------------------------------

- (void)test_getBattery_returnsReadingAsGodotDictionary {
	Variant result = _plugin->call("get_battery");

	XCTAssertEqual(result.get_type(), Variant::DICTIONARY);
	Dictionary info = result;
	XCTAssertEqual(info.size(), 7);
	XCTAssertEqual(value_of(info, "percent").get_type(), Variant::INT);
	XCTAssertEqual((int64_t)value_of(info, "percent"), 42);
	XCTAssertEqual((int64_t)value_of(info, "status"), 2);
	XCTAssertEqual(value_of(info, "plugged").get_type(), Variant::BOOL);
	XCTAssertTrue((bool)value_of(info, "plugged"));
	XCTAssertEqual((int64_t)value_of(info, "plug_type"), -1);
	XCTAssertEqual((int64_t)value_of(info, "voltage_mv"), 0);
	XCTAssertEqual((int64_t)value_of(info, "current_ma"), -1);
	XCTAssertTrue((bool)value_of(info, "present"));
}

- (void)test_getBattery_unknownBattery_returnsUnknownValues {
	_device.level = -1;
	_device.state = UIDeviceBatteryStateUnknown;

	Dictionary info = _plugin->get_battery();

	XCTAssertEqual((int64_t)value_of(info, "percent"), -1);
	XCTAssertEqual((int64_t)value_of(info, "status"), 1);
	XCTAssertFalse((bool)value_of(info, "plugged"));
	XCTAssertEqual((int64_t)value_of(info, "plug_type"), 0);
}

- (void)test_getBattery_turnsOnMonitoring {
	_plugin->call("get_battery");

	XCTAssertTrue(_device.monitoringEnabled);
}

- (void)test_getBattery_doesNotEmitBatteryChanged {
	_plugin->call("get_battery");
	[BatteryTestFixtures flushDeferredCalls];

	XCTAssertEqual(emitted_infos->size(), 0);
}

// -- start_monitoring() and stop_monitoring() ----------------------------------

- (void)test_startMonitoring_startsBatteryMonitoring {
	_plugin->call("start_monitoring");

	XCTAssertTrue(_battery.isMonitoring);
}

- (void)test_startMonitoring_emitsCurrentReadingOnNextFlush {
	_plugin->call("start_monitoring");

	XCTAssertEqual(emitted_infos->size(), 0, @"battery_changed must be emitted deferred, from the main loop");
	[BatteryTestFixtures flushDeferredCalls];
	XCTAssertEqual(emitted_infos->size(), 1, @"Android also sends the current reading when monitoring starts");
	if (emitted_infos->size() == 1) {
		XCTAssertTrue(godot_dictionaries_equal((*emitted_infos)[0], _plugin->get_battery()));
	}
}

- (void)test_stateNotification_emitsBatteryChangedOnNextFlush {
	[self startMonitoringAndSkipFirstReading];

	[self postNotification:UIDeviceBatteryStateDidChangeNotification];

	XCTAssertEqual(emitted_infos->size(), 0, @"battery_changed must be emitted deferred, from the main loop");
	[BatteryTestFixtures flushDeferredCalls];
	XCTAssertEqual(emitted_infos->size(), 1);
	if (emitted_infos->size() == 1) {
		XCTAssertTrue(godot_dictionaries_equal((*emitted_infos)[0], _plugin->get_battery()));
	}
}

- (void)test_levelNotification_emitsCurrentReading {
	[self startMonitoringAndSkipFirstReading];
	_device.level = 0.41f;

	[self postNotification:UIDeviceBatteryLevelDidChangeNotification];
	[BatteryTestFixtures flushDeferredCalls];

	XCTAssertEqual(emitted_infos->size(), 1);
	if (emitted_infos->size() == 1) {
		XCTAssertEqual((int64_t)value_of((*emitted_infos)[0], "percent"), 41);
	}
}

- (void)test_eachNotification_emitsBatteryChanged {
	[self startMonitoringAndSkipFirstReading];

	[self postNotification:UIDeviceBatteryLevelDidChangeNotification];
	[self postNotification:UIDeviceBatteryStateDidChangeNotification];
	[BatteryTestFixtures flushDeferredCalls];

	XCTAssertEqual(emitted_infos->size(), 2);
}

- (void)test_notificationBeforeStartMonitoring_emitsNothing {
	[self postNotification:UIDeviceBatteryLevelDidChangeNotification];
	[BatteryTestFixtures flushDeferredCalls];

	XCTAssertEqual(emitted_infos->size(), 0);
}

- (void)test_stopMonitoring_stopsBatteryChanged {
	[self startMonitoringAndSkipFirstReading];

	_plugin->call("stop_monitoring");
	[self postNotification:UIDeviceBatteryLevelDidChangeNotification];
	[BatteryTestFixtures flushDeferredCalls];

	XCTAssertFalse(_battery.isMonitoring);
	XCTAssertEqual(emitted_infos->size(), 0);
}

// -- Lifecycle -----------------------------------------------------------------

- (void)test_destructor_stopsMonitoring {
	[self startMonitoringAndSkipFirstReading];

	memdelete(_plugin);
	_plugin = nullptr;
	[self postNotification:UIDeviceBatteryLevelDidChangeNotification];
	[BatteryTestFixtures flushDeferredCalls];

	XCTAssertFalse(_battery.isMonitoring);
	XCTAssertNil(_battery.onBatteryChanged);
	XCTAssertEqual(emitted_infos->size(), 0);
}

- (void)test_destructor_dropsQueuedBatteryChanged {
	_plugin->call("start_monitoring");
	[self postNotification:UIDeviceBatteryLevelDidChangeNotification];

	memdelete(_plugin);
	_plugin = nullptr;
	[BatteryTestFixtures flushDeferredCalls];

	XCTAssertEqual(emitted_infos->size(), 0);
}

- (void)test_defaultConstructor_readsSystemBattery {
	BOOL wasMonitoringEnabled = UIDevice.currentDevice.batteryMonitoringEnabled;
	memdelete(_plugin);
	_plugin = memnew(BatteryPlugin);

	Dictionary info = _plugin->get_battery();

	XCTAssertTrue(godot_dictionaries_equal(info,
			BatteryPlugin::to_godot_dictionary([Battery infoWithLevel:UIDevice.currentDevice.batteryLevel
																state:UIDevice.currentDevice.batteryState])));
	UIDevice.currentDevice.batteryMonitoringEnabled = wasMonitoringEnabled;
}

// -- to_godot_dictionary() -----------------------------------------------------

- (void)test_toGodotDictionary_convertsBatteryInfo {
	Dictionary info = BatteryPlugin::to_godot_dictionary([Battery infoWithLevel:0.5f
																		  state:UIDeviceBatteryStateUnplugged]);

	XCTAssertEqual(info.size(), 7);
	XCTAssertEqual(value_of(info, "percent").get_type(), Variant::INT);
	XCTAssertEqual((int64_t)value_of(info, "percent"), 50);
	XCTAssertEqual(value_of(info, "status").get_type(), Variant::INT);
	XCTAssertEqual(value_of(info, "plugged").get_type(), Variant::BOOL);
	XCTAssertFalse((bool)value_of(info, "plugged"));
	XCTAssertEqual(value_of(info, "plug_type").get_type(), Variant::INT);
	XCTAssertEqual(value_of(info, "voltage_mv").get_type(), Variant::INT);
	XCTAssertEqual(value_of(info, "current_ma").get_type(), Variant::INT);
	XCTAssertEqual(value_of(info, "present").get_type(), Variant::BOOL);
}

- (void)test_toGodotDictionary_booleans_becomeBool {
	Dictionary info = BatteryPlugin::to_godot_dictionary(@{ @"yes" : @YES, @"no" : @NO });

	XCTAssertEqual(value_of(info, "yes").get_type(), Variant::BOOL);
	XCTAssertTrue((bool)value_of(info, "yes"));
	XCTAssertEqual(value_of(info, "no").get_type(), Variant::BOOL);
	XCTAssertFalse((bool)value_of(info, "no"));
}

- (void)test_toGodotDictionary_integers_becomeInt {
	Dictionary info = BatteryPlugin::to_godot_dictionary(@{ @"one" : @1, @"minus" : @(-1), @"big" : @(5000000000LL) });

	XCTAssertEqual(value_of(info, "one").get_type(), Variant::INT, @"1 must not be mistaken for true");
	XCTAssertEqual((int64_t)value_of(info, "one"), 1);
	XCTAssertEqual((int64_t)value_of(info, "minus"), -1);
	XCTAssertEqual((int64_t)value_of(info, "big"), 5000000000LL);
}

- (void)test_toGodotDictionary_floats_becomeFloat {
	Dictionary info = BatteryPlugin::to_godot_dictionary(@{ @"half" : @0.5 });

	XCTAssertEqual(value_of(info, "half").get_type(), Variant::FLOAT);
	XCTAssertEqual((double)value_of(info, "half"), 0.5);
}

- (void)test_toGodotDictionary_skipsValuesThatAreNotNumbers {
	Dictionary info = BatteryPlugin::to_godot_dictionary(
			@{ @"text" : @"charging", @"null" : [NSNull null], @"list" : @[ @1 ], @"kept" : @1 });

	XCTAssertEqual(info.size(), 1);
	XCTAssertTrue(info.has(String("kept")));
}

- (void)test_toGodotDictionary_skipsKeysThatAreNotStrings {
	Dictionary info = BatteryPlugin::to_godot_dictionary(@{ @7 : @1, @"kept" : @1 });

	XCTAssertEqual(info.size(), 1);
	XCTAssertTrue(info.has(String("kept")));
}

- (void)test_toGodotDictionary_keepsUTF8Keys {
	Dictionary info = BatteryPlugin::to_godot_dictionary(@{ @"ladung_ü" : @1 });

	XCTAssertTrue(info.has(String::utf8("ladung_ü")));
}

- (void)test_toGodotDictionary_sortsKeys {
	Dictionary info = BatteryPlugin::to_godot_dictionary([Battery infoWithLevel:0.5f
																		  state:UIDeviceBatteryStateCharging]);

	Array keys = info.keys();
	XCTAssertEqual(keys.size(), 7);
	if (keys.size() == 7) {
		XCTAssertTrue(keys[0] == Variant("current_ma"));
		XCTAssertTrue(keys[1] == Variant("percent"));
		XCTAssertTrue(keys[2] == Variant("plug_type"));
		XCTAssertTrue(keys[3] == Variant("plugged"));
		XCTAssertTrue(keys[4] == Variant("present"));
		XCTAssertTrue(keys[5] == Variant("status"));
		XCTAssertTrue(keys[6] == Variant("voltage_mv"));
	}
}

- (void)test_toGodotDictionary_sameReading_givesEqualDictionaries {
	// Each call returns a new Swift dictionary, which can list the same keys in another order.
	for (int i = 0; i < 20; i++) {
		XCTAssertTrue(godot_dictionaries_equal(_plugin->get_battery(), _plugin->get_battery()));
	}
}

- (void)test_toGodotDictionary_emptyOrNil_isEmpty {
	XCTAssertTrue(BatteryPlugin::to_godot_dictionary(@{}).is_empty());
	XCTAssertTrue(BatteryPlugin::to_godot_dictionary(nil).is_empty());
}

@end

//
// © 2026-present https://github.com/MAsif786
//

#import "BatteryTestFixtures.h"

#import <XCTest/XCTest.h>

#include "core/core_string_names.h"
#include "core/object/class_db.h"
#include "core/object/message_queue.h"

// StringName::setup() is private to the engine's startup code (Main and register_core_types()).
extern void godot_string_name_setup() __asm__("__ZN10StringName5setupEv");

static CallQueue *deferred_calls = nullptr;

bool godot_dictionaries_equal(const Dictionary &p_a, const Dictionary &p_b) {
	if (p_a.size() != p_b.size()) {
		return false;
	}

	Array keys = p_a.keys();
	for (int i = 0; i < keys.size(); i++) {
		if (!p_b.has(keys[i])) {
			return false;
		}

		Variant a = p_a.get(keys[i], Variant());
		Variant b = p_b.get(keys[i], Variant());
		if (a.get_type() != b.get_type()) {
			return false;
		}

		// Variant's == compares ints, floats and strings directly, and everything else, bools
		// included, with the operator tables.
		bool equal = a.get_type() == Variant::BOOL ? (bool)a == (bool)b : a == b;
		if (!equal) {
			return false;
		}
	}

	return true;
}

@implementation BatteryDeviceStub

+ (instancetype)stubWithLevel:(float)level state:(UIDeviceBatteryState)state {
	BatteryDeviceStub *stub = [[BatteryDeviceStub alloc] init];
	stub.level = level;
	stub.state = state;
	return stub;
}

@end

/// Frees what the engine left holding StringNames when the test bundle finishes. Otherwise
/// ClassDB outlives the StringName table at exit and the test process aborts.
@interface GodotEngineCleanup : NSObject <XCTestObservation>
@end

@implementation GodotEngineCleanup

- (void)testBundleDidFinish:(NSBundle *)testBundle {
	MessageQueue::set_thread_singleton_override(nullptr);
	memdelete(deferred_calls);
	deferred_calls = nullptr;
	ClassDB::cleanup();
	CoreStringNames::free();
}

@end

@implementation BatteryTestFixtures

// -- Generic helpers ---------------------------------------------------------

+ (Array)makeGodotStringArray:(NSArray<NSString *> *)strings {
	Array array;
	for (NSString *s in strings) {
		array.push_back(Variant(String([s UTF8String])));
	}
	return array;
}

// -- Godot engine ------------------------------------------------------------

+ (void)startGodotEngine {
	static GodotEngineCleanup *cleanup;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		godot_string_name_setup();
		CoreStringNames::create();
		deferred_calls = memnew(CallQueue);
		cleanup = [[GodotEngineCleanup alloc] init];
		[[XCTestObservationCenter sharedTestObservationCenter] addTestObserver:cleanup];
	});
	MessageQueue::set_thread_singleton_override(deferred_calls);
}

+ (void)flushDeferredCalls {
	deferred_calls->flush();
}

@end

//
// © 2026-present https://github.com/MAsif786
//

#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "battery_plugin-Swift.h"

#include "core/variant/variant.h"

/// Whether two dictionaries have the same keys, with values of the same types and values.
/// Dictionary's == can't be used in tests: it compares bools with Variant's operator tables,
/// which only the engine's startup fills in.
bool godot_dictionaries_equal(const Dictionary &p_a, const Dictionary &p_b);

/// A BatteryDevice whose readings the test sets.
@interface BatteryDeviceStub : NSObject <BatteryDevice>

@property(nonatomic) BOOL monitoringEnabled;
@property(nonatomic) float level;
@property(nonatomic) UIDeviceBatteryState state;

+ (instancetype)stubWithLevel:(float)level state:(UIDeviceBatteryState)state;

@end

/// Factory methods that construct Godot Dictionary / Array values so every
/// unit-test file shares one canonical source of test data instead of
/// duplicating boilerplate.
@interface BatteryTestFixtures : NSObject

// -- Generic helpers ---------------------------------------------------------

/// Builds a Godot String array from an NSArray of NSString objects.
+ (Array)makeGodotStringArray:(NSArray<NSString *> *)strings;

// -- Godot engine ------------------------------------------------------------

/// BatteryPlugin is a Godot Object, so its tests need part of the engine: interned strings
/// (StringName), the core string names and a queue for call_deferred(). The first call starts
/// them for the rest of the test bundle; each call makes the queue the calling thread's.
+ (void)startGodotEngine;

/// Runs the calls that call_deferred() queued, as the engine's main loop does every frame.
+ (void)flushDeferredCalls;

@end

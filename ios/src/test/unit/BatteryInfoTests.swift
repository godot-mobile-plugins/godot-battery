//
// © 2026-present https://github.com/MAsif786
//

@testable import battery_plugin
import UIKit
import XCTest

// MARK: - Battery Dictionary Tests

/// Tests the mapping from a `UIDevice` battery level and state to the plugin's dictionary.
final class BatteryInfoTests: XCTestCase {

	private let allStates: [UIDevice.BatteryState] = [.unknown, .unplugged, .charging, .full]

	// MARK: - Keys and Constants

	func test_keys_matchAndroidPlugin() {
		XCTAssertEqual(Battery.percentKey, "percent")
		XCTAssertEqual(Battery.statusKey, "status")
		XCTAssertEqual(Battery.pluggedKey, "plugged")
		XCTAssertEqual(Battery.plugTypeKey, "plug_type")
		XCTAssertEqual(Battery.voltageKey, "voltage_mv")
		XCTAssertEqual(Battery.currentKey, "current_ma")
		XCTAssertEqual(Battery.presentKey, "present")
	}

	func test_unknownValues_matchAndroidPlugin() {
		XCTAssertEqual(Battery.unknownPercent, -1, "Android reports an unknown percent as -1")
		XCTAssertEqual(Battery.plugTypeNone, 0, "Android reports no charger as plug_type 0")
		XCTAssertEqual(Battery.unknownVoltage, 0, "Android's EXTRA_VOLTAGE defaults to 0")
		XCTAssertEqual(Battery.unknownCurrent, -1, "Android reports an unreported current as -1")
	}

	func test_statuses_matchAndroidPlugin() {
		XCTAssertEqual(Battery.statusUnknown, 1, "Android's BATTERY_STATUS_UNKNOWN is 1")
		XCTAssertEqual(Battery.statusCharging, 2, "Android's BATTERY_STATUS_CHARGING is 2")
		XCTAssertEqual(Battery.statusDischarging, 3, "Android's BATTERY_STATUS_DISCHARGING is 3")
		XCTAssertEqual(Battery.statusFull, 5, "Android's BATTERY_STATUS_FULL is 5")
	}

	func test_plugTypeUnknown_isNotAnAndroidPlugType() {
		// Android's plug types are 0 (none), 1 (wall), 2 (USB), 4 (wireless) and 8 (dock).
		XCTAssertFalse([0, 1, 2, 4, 8].contains(Battery.plugTypeUnknown))
	}

	// MARK: - percent(of:)

	func test_percent_emptyBattery_isZero() {
		XCTAssertEqual(Battery.percent(of: 0), 0)
	}

	func test_percent_fullBattery_isHundred() {
		XCTAssertEqual(Battery.percent(of: 1), 100)
	}

	func test_percent_roundsToNearestWholePercent() {
		XCTAssertEqual(Battery.percent(of: 0.424), 42)
		XCTAssertEqual(Battery.percent(of: 0.426), 43)
		XCTAssertEqual(Battery.percent(of: 0.004), 0)
		XCTAssertEqual(Battery.percent(of: 0.006), 1)
		XCTAssertEqual(Battery.percent(of: 0.996), 100)
	}

	func test_percent_halfway_roundsUp() {
		XCTAssertEqual(Battery.percent(of: 0.125), 13, "12.5% must round up, as Math.round() does on Android")
	}

	func test_percent_negativeLevel_isUnknown() {
		XCTAssertEqual(Battery.percent(of: -1), Battery.unknownPercent, "iOS reports an unknown level as -1.0")
		XCTAssertEqual(Battery.percent(of: -0.01), Battery.unknownPercent)
	}

	func test_percent_levelThatIsNotANumber_isUnknown() {
		XCTAssertEqual(Battery.percent(of: .nan), Battery.unknownPercent)
		XCTAssertEqual(Battery.percent(of: .infinity), Battery.unknownPercent)
		XCTAssertEqual(Battery.percent(of: -.infinity), Battery.unknownPercent)
	}

	func test_percent_levelAboveFull_isHundred() {
		XCTAssertEqual(Battery.percent(of: 1.2), 100)
	}

	// MARK: - info(level:state:)

	func test_info_hasExactlyTheAndroidKeys() {
		for state in allStates {
			let keys = Set(Battery.info(level: 0.5, state: state).keys)

			XCTAssertEqual(
				keys,
				[
					Battery.percentKey, Battery.statusKey, Battery.pluggedKey, Battery.plugTypeKey,
					Battery.voltageKey, Battery.currentKey, Battery.presentKey
				],
				"Unexpected keys for state \(state.rawValue)"
			)
		}
	}

	func test_info_percent_isLevelAsPercent() {
		XCTAssertEqual(Battery.info(level: 0.42, state: .unplugged)[Battery.percentKey] as? Int, 42)
	}

	func test_info_unknownLevel_percentIsUnknown() {
		XCTAssertEqual(Battery.info(level: -1, state: .unknown)[Battery.percentKey] as? Int, Battery.unknownPercent)
	}

	func test_info_unplugged_isDischargingAndNotPlugged() {
		let info = Battery.info(level: 0.5, state: .unplugged)

		XCTAssertEqual(info[Battery.statusKey] as? Int, Battery.statusDischarging)
		XCTAssertEqual(info[Battery.pluggedKey] as? Bool, false)
		XCTAssertEqual(info[Battery.plugTypeKey] as? Int, Battery.plugTypeNone)
	}

	func test_info_charging_isPluggedIntoUnknownCharger() {
		let info = Battery.info(level: 0.5, state: .charging)

		XCTAssertEqual(info[Battery.statusKey] as? Int, Battery.statusCharging)
		XCTAssertEqual(info[Battery.pluggedKey] as? Bool, true)
		XCTAssertEqual(info[Battery.plugTypeKey] as? Int, Battery.plugTypeUnknown)
	}

	func test_info_full_isPluggedIntoUnknownCharger() {
		let info = Battery.info(level: 1, state: .full)

		XCTAssertEqual(info[Battery.statusKey] as? Int, Battery.statusFull)
		XCTAssertEqual(info[Battery.pluggedKey] as? Bool, true, "iOS reports .full only while plugged in")
		XCTAssertEqual(info[Battery.plugTypeKey] as? Int, Battery.plugTypeUnknown)
	}

	func test_info_unknownState_isNotPlugged() {
		let info = Battery.info(level: -1, state: .unknown)

		XCTAssertEqual(info[Battery.statusKey] as? Int, Battery.statusUnknown)
		XCTAssertEqual(info[Battery.pluggedKey] as? Bool, false)
		XCTAssertEqual(info[Battery.plugTypeKey] as? Int, Battery.plugTypeNone)
	}

	func test_info_stateFromLaterIOSVersion_isNotPlugged() {
		guard let laterState = UIDevice.BatteryState(rawValue: 99) else {
			return XCTFail("UIDevice.BatteryState must accept raw values it doesn't name")
		}
		let info = Battery.info(level: 0.5, state: laterState)

		XCTAssertEqual(info[Battery.statusKey] as? Int, Battery.statusUnknown)
		XCTAssertEqual(info[Battery.pluggedKey] as? Bool, false)
		XCTAssertEqual(info[Battery.plugTypeKey] as? Int, Battery.plugTypeNone)
	}

	func test_info_voltageAndCurrent_areAlwaysUnknown() {
		for state in allStates {
			let info = Battery.info(level: 0.5, state: state)

			XCTAssertEqual(info[Battery.voltageKey] as? Int, Battery.unknownVoltage)
			XCTAssertEqual(info[Battery.currentKey] as? Int, Battery.unknownCurrent)
		}
	}

	func test_info_present_isAlwaysTrue() {
		for state in allStates {
			XCTAssertEqual(Battery.info(level: -1, state: state)[Battery.presentKey] as? Bool, true)
		}
	}

	func test_info_valueTypes_matchAndroidPlugin() {
		let info = Battery.info(level: 0.5, state: .charging)

		XCTAssertTrue(info[Battery.percentKey] is Int, "percent must be an int")
		XCTAssertTrue(info[Battery.statusKey] is Int, "status must be an int")
		XCTAssertTrue(info[Battery.pluggedKey] is Bool, "plugged must be a bool")
		XCTAssertTrue(info[Battery.plugTypeKey] is Int, "plug_type must be an int")
		XCTAssertTrue(info[Battery.voltageKey] is Int, "voltage_mv must be an int")
		XCTAssertTrue(info[Battery.currentKey] is Int, "current_ma must be an int")
		XCTAssertTrue(info[Battery.presentKey] is Bool, "present must be a bool")
	}

	func test_info_isReachableFromObjectiveC() {
		let selector = NSSelectorFromString("infoWithLevel:state:")

		XCTAssertTrue(Battery.responds(to: selector), "The bridge relies on this Objective-C selector")
		XCTAssertTrue(Battery.responds(to: NSSelectorFromString("percentOfLevel:")))
	}
}

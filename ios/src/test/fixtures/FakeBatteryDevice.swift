//
// © 2026-present https://github.com/MAsif786
//

@testable import battery_plugin
import UIKit

/// A `BatteryDevice` whose readings the test sets, and that counts the writes to
/// `monitoringEnabled`.
final class FakeBatteryDevice: NSObject, BatteryDevice {
	var monitoringEnabled = false {
		didSet { monitoringEnabledWrites += 1 }
	}

	var level: Float
	var state: UIDevice.BatteryState

	private(set) var monitoringEnabledWrites = 0

	init(level: Float = -1, state: UIDevice.BatteryState = .unknown) {
		self.level = level
		self.state = state
		super.init()
	}
}

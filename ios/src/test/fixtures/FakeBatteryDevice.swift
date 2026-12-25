//
// © 2026-present https://github.com/MAsif786
//

@testable import battery_plugin
import UIKit

/// A `BatteryDevice` whose readings the test sets, and that counts the writes to
/// `monitoringEnabled`. Like `UIDevice`, it reports them only while monitoring is on.
final class FakeBatteryDevice: NSObject, BatteryDevice {
	var monitoringEnabled = false {
		didSet {
			monitoringEnabledWrites += 1
			if monitoringEnabled, !oldValue {
				onMonitoringTurnedOn?()
			}
		}
	}

	/// Called while `monitoringEnabled` is being turned on, before the setter returns.
	var onMonitoringTurnedOn: (() -> Void)?

	var level: Float {
		get { monitoringEnabled ? reading.level : -1 }
		set { reading.level = newValue }
	}

	var state: UIDevice.BatteryState {
		get { monitoringEnabled ? reading.state : .unknown }
		set { reading.state = newValue }
	}

	private(set) var monitoringEnabledWrites = 0

	private var reading: (level: Float, state: UIDevice.BatteryState)

	init(level: Float = -1, state: UIDevice.BatteryState = .unknown) {
		reading = (level, state)
		super.init()
	}
}

//
// © 2026-present https://github.com/MAsif786
//

import Foundation
import UIKit

/// The battery readings that `Battery` takes from the device. `SystemBatteryDevice` reads them
/// from `UIDevice`; tests use a fake device.
@objc public protocol BatteryDevice: AnyObject {
	/// iOS reports the battery and sends battery notifications only while this is true.
	var monitoringEnabled: Bool { get set }

	/// From 0.0 (empty) to 1.0 (full), or -1.0 when unknown.
	var level: Float { get }

	var state: UIDevice.BatteryState { get }
}

/// A `BatteryDevice` that reads a `UIDevice`.
@objc public final class SystemBatteryDevice: NSObject, BatteryDevice {
	private let device: UIDevice

	@objc public init(device: UIDevice) {
		self.device = device
		super.init()
	}

	@objc override public convenience init() {
		self.init(device: UIDevice.current)
	}

	public var monitoringEnabled: Bool {
		get { device.isBatteryMonitoringEnabled }
		set { device.isBatteryMonitoringEnabled = newValue }
	}

	public var level: Float { device.batteryLevel }

	public var state: UIDevice.BatteryState { device.batteryState }
}

/// Reads the battery and reports its changes in a dictionary with the same keys and value types
/// as the Android plugin.
@objc public class Battery: NSObject {
	@objc public static let percentKey = "percent"
	@objc public static let statusKey = "status"
	@objc public static let pluggedKey = "plugged"
	@objc public static let plugTypeKey = "plug_type"
	@objc public static let voltageKey = "voltage_mv"
	@objc public static let currentKey = "current_ma"
	@objc public static let presentKey = "present"

	/// `percent` when the level is unknown, for example in the simulator.
	@objc public static let unknownPercent = -1

	/// `status` when the battery state is unknown, for example in the simulator. Every `status` is
	/// Android's number for it.
	@objc public static let statusUnknown = 1

	/// `status` when the device is plugged in and the battery is below 100%, even if charging is
	/// paused: iOS has no state for that, so it never reports Android's 4 (not charging).
	@objc public static let statusCharging = 2

	/// `status` when the device is unplugged.
	@objc public static let statusDischarging = 3

	/// `status` when the device is plugged in and the battery is at 100%.
	@objc public static let statusFull = 5

	/// `plug_type` when the device is unplugged.
	@objc public static let plugTypeNone = 0

	/// `plug_type` when the device is plugged in: iOS doesn't say what it is plugged into.
	@objc public static let plugTypeUnknown = -1

	/// `voltage_mv` is always unknown: iOS has no public API for the voltage.
	@objc public static let unknownVoltage = 0

	/// `current_ma` is never reported: iOS has no public API for the current.
	@objc public static let unknownCurrent = -1

	/// While monitoring, called on the main thread with `getBattery()`'s dictionary: once when
	/// monitoring starts, then after each battery level or state notification.
	@objc public var onBatteryChanged: ((_ info: [String: Any]) -> Void)?

	@objc public var isMonitoring: Bool { !observers.isEmpty }

	private let device: BatteryDevice
	private let notificationCenter: NotificationCenter
	private var observers: [NSObjectProtocol] = []

	@objc public init(device: BatteryDevice, notificationCenter: NotificationCenter) {
		self.device = device
		self.notificationCenter = notificationCenter
		super.init()
	}

	@objc override public convenience init() {
		self.init(device: SystemBatteryDevice(), notificationCenter: .default)
	}

	deinit {
		stopMonitoring()
	}

	/// Turns on battery monitoring if it is off, then returns the current reading.
	@objc public func getBattery() -> [String: Any] {
		enableMonitoring()
		return Battery.info(level: device.level, state: device.state)
	}

	/// Starts calling `onBatteryChanged`: first with the current reading, as on Android, then when
	/// the battery level or state changes. Does nothing while already monitoring.
	@objc public func startMonitoring() {
		guard observers.isEmpty else { return }

		// Before adding the observers: UIKit can post a state notification while monitoring is being
		// turned on, which would repeat the first reading.
		enableMonitoring()
		observers = [UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification]
			.map { name in
				notificationCenter.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
					self?.reportBattery()
				}
			}

		reportBattery()
	}

	/// Stops calling `onBatteryChanged`. Leaves battery monitoring on, because it is app-wide and
	/// other code may read the battery too.
	@objc public func stopMonitoring() {
		observers.forEach(notificationCenter.removeObserver)
		observers.removeAll()
	}

	/// Maps a `UIDevice` battery level and state to the plugin's dictionary.
	@objc(infoWithLevel:state:)
	public static func info(level: Float, state: UIDevice.BatteryState) -> [String: Any] {
		let plugged = state == .charging || state == .full

		return [
			percentKey: percent(of: level),
			statusKey: status(of: state),
			pluggedKey: plugged,
			plugTypeKey: plugged ? plugTypeUnknown : plugTypeNone,
			voltageKey: unknownVoltage,
			currentKey: unknownCurrent,
			// iOS doesn't report this, but every iPhone and iPad has a battery.
			presentKey: true
		]
	}

	/// Converts a `UIDevice` battery level to a whole percentage from 0 to 100, or
	/// `unknownPercent` when the level is negative or not a number.
	@objc(percentOfLevel:)
	public static func percent(of level: Float) -> Int {
		guard level.isFinite, level >= 0 else { return unknownPercent }

		return min(100, Int((level * 100).rounded()))
	}

	/// Converts a `UIDevice` battery state to the number that Android has for it.
	private static func status(of state: UIDevice.BatteryState) -> Int {
		switch state {
		case .charging: return statusCharging
		case .unplugged: return statusDischarging
		case .full: return statusFull
		case .unknown: return statusUnknown
		@unknown default: return statusUnknown
		}
	}

	private func enableMonitoring() {
		if !device.monitoringEnabled {
			device.monitoringEnabled = true
		}
	}

	private func reportBattery() {
		guard Thread.isMainThread else {
			DispatchQueue.main.async { [weak self] in
				self?.reportBattery()
			}
			return
		}

		// Monitoring may have stopped while the call waited for the main thread.
		guard isMonitoring else { return }

		onBatteryChanged?(getBattery())
	}
}

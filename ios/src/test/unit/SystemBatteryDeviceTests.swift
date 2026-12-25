//
// © 2026-present https://github.com/MAsif786
//

@testable import battery_plugin
import UIKit
import XCTest

// MARK: - SystemBatteryDevice Tests

/// A `UIDevice` whose battery properties the test sets. In the simulator, `UIDevice.current` keeps
/// `isBatteryMonitoringEnabled` off, so it can't show that the adapter writes it.
private final class StubUIDevice: UIDevice {
	var stubbedMonitoringEnabled = false
	var stubbedLevel: Float = -1
	var stubbedState: UIDevice.BatteryState = .unknown

	override var isBatteryMonitoringEnabled: Bool {
		get { stubbedMonitoringEnabled }
		set { stubbedMonitoringEnabled = newValue }
	}

	override var batteryLevel: Float { stubbedLevel }

	override var batteryState: UIDevice.BatteryState { stubbedState }
}

/// Tests that `SystemBatteryDevice` reads and writes the `UIDevice` it is given.
final class SystemBatteryDeviceTests: XCTestCase {

	private var device: StubUIDevice!
	private var sut: SystemBatteryDevice!

	override func setUp() {
		super.setUp()
		device = StubUIDevice()
		sut = SystemBatteryDevice(device: device)
	}

	override func tearDown() {
		sut = nil
		device = nil
		super.tearDown()
	}

	func test_monitoringEnabled_setsDevice() {
		sut.monitoringEnabled = true
		XCTAssertTrue(device.stubbedMonitoringEnabled)

		sut.monitoringEnabled = false
		XCTAssertFalse(device.stubbedMonitoringEnabled)
	}

	func test_monitoringEnabled_readsDevice() {
		device.stubbedMonitoringEnabled = true
		XCTAssertTrue(sut.monitoringEnabled)

		device.stubbedMonitoringEnabled = false
		XCTAssertFalse(sut.monitoringEnabled)
	}

	func test_level_readsDevice() {
		device.stubbedLevel = 0.42
		XCTAssertEqual(sut.level, 0.42)

		device.stubbedLevel = -1
		XCTAssertEqual(sut.level, -1)
	}

	func test_state_readsDevice() {
		for state: UIDevice.BatteryState in [.unknown, .unplugged, .charging, .full] {
			device.stubbedState = state
			XCTAssertEqual(sut.state, state)
		}
	}

	func test_defaultInit_readsCurrentDevice() {
		let sut = SystemBatteryDevice()

		XCTAssertEqual(sut.monitoringEnabled, UIDevice.current.isBatteryMonitoringEnabled)
		XCTAssertEqual(sut.level, UIDevice.current.batteryLevel)
		XCTAssertEqual(sut.state, UIDevice.current.batteryState)
	}
}

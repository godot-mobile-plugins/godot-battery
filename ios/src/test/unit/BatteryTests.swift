//
// © 2026-present https://github.com/MAsif786
//

@testable import battery_plugin
import UIKit
import XCTest

// MARK: - Battery Swift Class Tests

/// Tests reading and monitoring the battery, with a fake device and a private notification center.
final class BatteryTests: XCTestCase {

	// MARK: - Lifecycle

	var device: FakeBatteryDevice!
	var notificationCenter: NotificationCenter!
	var sut: Battery!
	var received: [[String: Any]] = []

	override func setUp() {
		super.setUp()
		device = FakeBatteryDevice(level: 0.5, state: .unplugged)
		notificationCenter = NotificationCenter()
		sut = Battery(device: device, notificationCenter: notificationCenter)
		received = []
		sut.onBatteryChanged = { [weak self] info in
			self?.received.append(info)
		}
	}

	override func tearDown() {
		sut = nil
		notificationCenter = nil
		device = nil
		super.tearDown()
	}

	// MARK: - Helpers

	/// Starts monitoring and forgets the first reading, for tests about what comes after it.
	private func startMonitoringAndSkipFirstReading() {
		sut.startMonitoring()
		received.removeAll()
	}

	private func post(_ name: Notification.Name) {
		notificationCenter.post(name: name, object: nil)
	}

	/// Runs `work` on a background thread and waits for it, without running the main queue.
	private func runOnBackgroundThread(_ work: @escaping () -> Void) {
		let done = DispatchSemaphore(value: 0)
		DispatchQueue.global().async {
			work()
			done.signal()
		}
		done.wait()
	}

	private func postFromBackgroundThread(_ name: Notification.Name) {
		let center: NotificationCenter = notificationCenter
		runOnBackgroundThread {
			center.post(name: name, object: nil)
		}
	}

	/// Runs what is already queued on the main queue.
	private func drainMainQueue() {
		let drained = expectation(description: "main queue drained")
		DispatchQueue.main.async {
			drained.fulfill()
		}
		wait(for: [drained], timeout: 1)
	}

	// MARK: - Initialization

	func test_init_isNotMonitoring() {
		XCTAssertFalse(sut.isMonitoring)
	}

	func test_init_leavesMonitoringOff() {
		XCTAssertFalse(device.monitoringEnabled, "Creating a Battery must not turn on battery monitoring")
	}

	func test_init_onBatteryChanged_isNil() {
		XCTAssertNil(Battery(device: device, notificationCenter: notificationCenter).onBatteryChanged)
	}

	// MARK: - getBattery()

	func test_getBattery_turnsOnMonitoring() {
		_ = sut.getBattery()

		XCTAssertTrue(device.monitoringEnabled, "iOS reports the battery only while monitoring is on")
	}

	func test_getBattery_whenMonitoringIsOn_leavesItAlone() {
		device.monitoringEnabled = true
		let writes = device.monitoringEnabledWrites

		_ = sut.getBattery()

		XCTAssertEqual(device.monitoringEnabledWrites, writes)
	}

	func test_getBattery_mapsDeviceReading() {
		device.level = 0.42
		device.state = .charging

		XCTAssertEqual(
			sut.getBattery() as NSDictionary,
			Battery.info(level: 0.42, state: .charging) as NSDictionary
		)
	}

	func test_getBattery_readsDeviceEachTime() {
		XCTAssertEqual(sut.getBattery()[Battery.percentKey] as? Int, 50)

		device.level = 0.49

		XCTAssertEqual(sut.getBattery()[Battery.percentKey] as? Int, 49)
	}

	func test_getBattery_doesNotCallOnBatteryChanged() {
		_ = sut.getBattery()

		XCTAssertTrue(received.isEmpty)
	}

	// MARK: - startMonitoring()

	func test_startMonitoring_turnsOnMonitoring() {
		sut.startMonitoring()

		XCTAssertTrue(device.monitoringEnabled, "iOS sends battery notifications only while monitoring is on")
	}

	func test_startMonitoring_isMonitoring() {
		sut.startMonitoring()

		XCTAssertTrue(sut.isMonitoring)
	}

	func test_startMonitoring_callsOnBatteryChangedWithCurrentReading() {
		device.level = 0.42
		device.state = .charging

		sut.startMonitoring()

		XCTAssertEqual(received.count, 1, "Android also sends the current reading when monitoring starts")
		XCTAssertEqual(
			received.first.map { $0 as NSDictionary },
			Battery.info(level: 0.42, state: .charging) as NSDictionary
		)
	}

	func test_startMonitoring_whenMonitoringIsOn_sendsFirstReading() {
		_ = sut.getBattery()

		sut.startMonitoring()

		XCTAssertEqual(received.count, 1)
	}

	func test_startMonitoring_whenTurningOnMonitoringPostsNotification_sendsFirstReadingOnce() {
		device.onMonitoringTurnedOn = { [weak self] in
			self?.post(UIDevice.batteryStateDidChangeNotification)
		}

		sut.startMonitoring()

		XCTAssertEqual(received.count, 1, "UIKit can post a notification while monitoring is being turned on")
	}

	func test_startMonitoring_fromBackgroundThread_sendsFirstReadingOnMainThread() {
		var calledOnMainThread: [Bool] = []
		sut.onBatteryChanged = { _ in
			calledOnMainThread.append(Thread.isMainThread)
		}
		let battery: Battery = sut

		runOnBackgroundThread {
			battery.startMonitoring()
		}

		XCTAssertTrue(calledOnMainThread.isEmpty, "The call must wait for the main thread")
		drainMainQueue()
		XCTAssertEqual(calledOnMainThread, [true])
	}

	func test_levelNotification_callsOnBatteryChangedWithReading() {
		startMonitoringAndSkipFirstReading()
		device.level = 0.42

		post(UIDevice.batteryLevelDidChangeNotification)

		XCTAssertEqual(received.count, 1)
		XCTAssertEqual(received.first.map { $0 as NSDictionary }, sut.getBattery() as NSDictionary)
	}

	func test_stateNotification_callsOnBatteryChangedWithReading() {
		startMonitoringAndSkipFirstReading()
		device.state = .charging

		post(UIDevice.batteryStateDidChangeNotification)

		XCTAssertEqual(received.count, 1)
		XCTAssertEqual(received.first?[Battery.pluggedKey] as? Bool, true)
		XCTAssertEqual(received.first?[Battery.plugTypeKey] as? Int, Battery.plugTypeUnknown)
	}

	func test_eachNotification_callsOnBatteryChanged() {
		startMonitoringAndSkipFirstReading()

		post(UIDevice.batteryLevelDidChangeNotification)
		post(UIDevice.batteryStateDidChangeNotification)
		post(UIDevice.batteryLevelDidChangeNotification)

		XCTAssertEqual(received.count, 3)
	}

	func test_notificationWithSender_callsOnBatteryChanged() {
		startMonitoringAndSkipFirstReading()

		notificationCenter.post(name: UIDevice.batteryLevelDidChangeNotification, object: UIDevice.current)

		XCTAssertEqual(received.count, 1, "UIKit posts battery notifications with UIDevice.current as the sender")
	}

	func test_startMonitoring_twice_sendsFirstReadingOnce() {
		sut.startMonitoring()
		sut.startMonitoring()

		XCTAssertEqual(received.count, 1)
	}

	func test_startMonitoring_twice_callsOncePerNotification() {
		startMonitoringAndSkipFirstReading()
		sut.startMonitoring()

		post(UIDevice.batteryLevelDidChangeNotification)

		XCTAssertEqual(received.count, 1)
	}

	func test_otherNotification_doesNotCallOnBatteryChanged() {
		startMonitoringAndSkipFirstReading()

		post(UIDevice.orientationDidChangeNotification)

		XCTAssertTrue(received.isEmpty)
	}

	func test_notificationOnOtherCenter_doesNotCallOnBatteryChanged() {
		startMonitoringAndSkipFirstReading()

		NotificationCenter().post(name: UIDevice.batteryLevelDidChangeNotification, object: nil)

		XCTAssertTrue(received.isEmpty)
	}

	func test_notificationBeforeStartMonitoring_doesNotCallOnBatteryChanged() {
		post(UIDevice.batteryLevelDidChangeNotification)

		XCTAssertTrue(received.isEmpty)
	}

	func test_notificationWithoutCallback_doesNotReadBattery() {
		sut.onBatteryChanged = nil
		sut.startMonitoring()
		device.monitoringEnabled = false

		post(UIDevice.batteryLevelDidChangeNotification)

		XCTAssertFalse(device.monitoringEnabled, "With no callback, a notification must not read the battery")
	}

	func test_notificationFromBackgroundThread_callsOnBatteryChangedOnMainThread() {
		sut.startMonitoring()
		var calledOnMainThread: [Bool] = []
		sut.onBatteryChanged = { _ in
			calledOnMainThread.append(Thread.isMainThread)
		}

		postFromBackgroundThread(UIDevice.batteryStateDidChangeNotification)

		XCTAssertTrue(calledOnMainThread.isEmpty, "The call must wait for the main thread")
		drainMainQueue()
		XCTAssertEqual(calledOnMainThread, [true])
	}

	// MARK: - stopMonitoring()

	func test_stopMonitoring_isNotMonitoring() {
		sut.startMonitoring()

		sut.stopMonitoring()

		XCTAssertFalse(sut.isMonitoring)
	}

	func test_stopMonitoring_stopsCallingOnBatteryChanged() {
		startMonitoringAndSkipFirstReading()

		sut.stopMonitoring()
		post(UIDevice.batteryLevelDidChangeNotification)
		post(UIDevice.batteryStateDidChangeNotification)

		XCTAssertTrue(received.isEmpty)
	}

	func test_stopMonitoring_leavesMonitoringOn() {
		sut.startMonitoring()

		sut.stopMonitoring()

		XCTAssertTrue(device.monitoringEnabled, "Monitoring is app-wide, so other code may still read the battery")
	}

	func test_stopMonitoring_withoutStartMonitoring_doesNothing() {
		sut.stopMonitoring()

		XCTAssertFalse(sut.isMonitoring)
		XCTAssertFalse(device.monitoringEnabled)
	}

	func test_stopMonitoring_whileNotificationWaitsForMainThread_dropsIt() {
		startMonitoringAndSkipFirstReading()
		postFromBackgroundThread(UIDevice.batteryLevelDidChangeNotification)

		sut.stopMonitoring()
		drainMainQueue()

		XCTAssertTrue(received.isEmpty)
	}

	func test_startMonitoring_afterStopMonitoring_sendsFirstReadingAgain() {
		sut.startMonitoring()
		sut.stopMonitoring()
		device.level = 0.42

		sut.startMonitoring()

		XCTAssertEqual(received.map { $0[Battery.percentKey] as? Int }, [50, 42])
	}

	func test_startMonitoring_afterStopMonitoring_callsOnBatteryChangedAgain() {
		sut.startMonitoring()
		sut.stopMonitoring()

		startMonitoringAndSkipFirstReading()
		post(UIDevice.batteryLevelDidChangeNotification)

		XCTAssertTrue(sut.isMonitoring)
		XCTAssertEqual(received.count, 1)
	}

	// MARK: - Deinitialization

	func test_deinit_stopsMonitoring() {
		var calls = 0
		var battery: Battery? = Battery(device: device, notificationCenter: notificationCenter)
		battery?.onBatteryChanged = { _ in calls += 1 }
		battery?.startMonitoring()
		calls = 0
		weak var released = battery

		battery = nil
		post(UIDevice.batteryLevelDidChangeNotification)

		XCTAssertNil(released, "Observing notifications must not keep a Battery alive")
		XCTAssertEqual(calls, 0)
	}

	func test_deinit_whileNotificationWaitsForMainThread_dropsIt() {
		var calls = 0
		var battery: Battery? = Battery(device: device, notificationCenter: notificationCenter)
		battery?.onBatteryChanged = { _ in calls += 1 }
		battery?.startMonitoring()
		calls = 0
		postFromBackgroundThread(UIDevice.batteryLevelDidChangeNotification)

		battery = nil
		drainMainQueue()

		XCTAssertEqual(calls, 0)
	}

	// MARK: - System Battery

	func test_defaultInit_readsSystemBattery() {
		let wasEnabled = UIDevice.current.isBatteryMonitoringEnabled
		defer { UIDevice.current.isBatteryMonitoringEnabled = wasEnabled }

		let info = Battery().getBattery()

		XCTAssertEqual(
			info as NSDictionary,
			Battery.info(level: UIDevice.current.batteryLevel, state: UIDevice.current.batteryState) as NSDictionary
		)
	}
}

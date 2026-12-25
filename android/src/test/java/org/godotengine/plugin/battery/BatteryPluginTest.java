//
// © 2026-present https://github.com/MAsif786
//

package org.godotengine.plugin.battery;

import static android.os.BatteryManager.BATTERY_PROPERTY_CURRENT_NOW;
import static android.os.BatteryManager.EXTRA_LEVEL;
import static android.os.BatteryManager.EXTRA_PLUGGED;
import static android.os.BatteryManager.EXTRA_PRESENT;
import static android.os.BatteryManager.EXTRA_SCALE;
import static android.os.BatteryManager.EXTRA_STATUS;
import static android.os.BatteryManager.EXTRA_VOLTAGE;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyBoolean;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.mockConstruction;
import static org.mockito.Mockito.when;

import android.app.Activity;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.ContextWrapper;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.BatteryManager;

import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import java.util.stream.Collectors;

import org.godotengine.godot.Dictionary;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.mockito.MockedConstruction;
import org.mockito.stubbing.Answer;

public class BatteryPluginTest {

	/** Gives the plugin an activity and keeps what it sends with battery_changed, both without a running Godot. */
	private static class TestPlugin extends BatteryPlugin {
		private final Activity activity;
		private final List<Dictionary> sent = new ArrayList<>();

		TestPlugin(Activity activity) {
			super(null);
			this.activity = activity;
		}

		@Override
		protected Activity getActivity() {
			return activity;
		}

		@Override
		protected void emitSignal(String signalName, Object... signalArgs) {
			assertEquals(BATTERY_CHANGED_SIGNAL, signalName);
			assertEquals(1, signalArgs.length);
			sent.add((Dictionary) signalArgs[0]);
		}

		List<Object> sentValues(String key) {
			return sent.stream().map(info -> info.get(key)).toList();
		}
	}

	/**
	 * Keeps track of its receivers and tells them about the battery. Like Android's, it throws when a receiver to
	 * unregister isn't registered.
	 */
	private static class FakeContext extends ContextWrapper {
		private final Set<BroadcastReceiver> receivers = ConcurrentHashMap.newKeySet();
		private Intent battery;
		private BatteryManager manager;
		/** Runs once, at the start of the next call. */
		private final AtomicReference<Runnable> insideNextCall = new AtomicReference<>();

		FakeContext() {
			super(null);
		}

		private void enter() {
			Runnable inside = insideNextCall.getAndSet(null);
			if (inside != null) {
				inside.run();
			}
		}

		void changeBattery(Intent changed) {
			battery = changed;
			receivers.forEach(receiver -> receiver.onReceive(this, battery));
		}

		/** Sends a new receiver the current state right away. Without a receiver, it only returns the state. */
		@Override
		public Intent registerReceiver(BroadcastReceiver receiver, IntentFilter filter) {
			enter();
			if (receiver != null) {
				receivers.add(receiver);
				if (battery != null) {
					receiver.onReceive(this, battery);
				}
			}
			return battery;
		}

		@Override
		public void unregisterReceiver(BroadcastReceiver receiver) {
			enter();
			if (!receivers.remove(receiver)) {
				throw new IllegalArgumentException("Receiver not registered");
			}
		}

		@Override
		public Object getSystemService(String name) {
			return Context.BATTERY_SERVICE.equals(name) ? manager : null;
		}
	}

	private static TestPlugin pluginIn(Context context) {
		Activity activity = mock(Activity.class);
		when(activity.getApplicationContext()).thenReturn(context);
		return new TestPlugin(activity);
	}

	/** A battery state with these values. Android's own Intent keeps nothing in a unit test. */
	private static Intent battery(Map<String, Object> extras) {
		Answer<Object> valueOrDefault = call -> extras.getOrDefault(call.<String>getArgument(0), call.getArgument(1));
		Intent intent = mock(Intent.class);
		when(intent.getIntExtra(any(), anyInt())).thenAnswer(valueOrDefault);
		when(intent.getBooleanExtra(any(), anyBoolean())).thenAnswer(valueOrDefault);
		return intent;
	}

	private static BatteryManager managerWithCurrents(Long first, Long... next) {
		BatteryManager manager = mock(BatteryManager.class);
		when(manager.getLongProperty(BATTERY_PROPERTY_CURRENT_NOW)).thenReturn(first, next);
		return manager;
	}

	/**
	 * Runs both calls in threads of their own, the second one while the first one is held inside its call to the
	 * context. Fails if one of them throws.
	 */
	private static void overlap(FakeContext context, Runnable first, Runnable second) throws Exception {
		CompletableFuture<Void> inside = new CompletableFuture<>();
		CompletableFuture<Void> goOn = new CompletableFuture<>();
		context.insideNextCall.set(() -> {
			inside.complete(null);
			goOn.join();
		});
		FutureTask<Void> firstCall = new FutureTask<>(first, null);
		new Thread(firstCall).start();
		inside.get(5, TimeUnit.SECONDS);

		FutureTask<Void> secondCall = new FutureTask<>(second, null);
		Thread secondThread = new Thread(secondCall);
		secondThread.start();
		// It has got as far as it can when it waits for the first call or has ended.
		while (Set.of(Thread.State.NEW, Thread.State.RUNNABLE).contains(secondThread.getState())) {
			Thread.sleep(1);
		}
		goOn.complete(null);
		firstCall.get(5, TimeUnit.SECONDS);
		secondCall.get(5, TimeUnit.SECONDS);
	}

	@Test
	public void nameThatBatteryGdLooksFor() {
		assertEquals("BatteryPlugin", new BatteryPlugin(null).getPluginName());
	}

	@Test
	public void signalThatBatteryGdConnectsTo() {
		// equals() compares only the names of signals. Their text has the parameter types too.
		SignalInfo batteryChanged = new SignalInfo("battery_changed", Dictionary.class);
		assertEquals(Set.of(batteryChanged).toString(), new BatteryPlugin(null).getPluginSignals().toString());
	}

	@Test
	public void methodsThatBatteryGdCalls() {
		// Scripts can call only the methods with this annotation.
		Set<String> methods = Arrays.stream(BatteryPlugin.class.getDeclaredMethods())
				.filter(method -> method.isAnnotationPresent(UsedByGodot.class)).map(Method::getName)
				.collect(Collectors.toSet());
		assertEquals(Set.of("get_battery", "start_monitoring", "stop_monitoring"), methods);
	}

	/**
	 * Battery.gd has names for these numbers. The statuses are 1 for unknown, 2 for charging, 3 for discharging, 4 for
	 * not charging and 5 for full. The plug types are 0 for none, 1 for a wall charger, 2 for USB, 4 for wireless and
	 * 8 for a dock.
	 */
	@ParameterizedTest
	@CsvSource({"3, 0, false", "2, 1, true", "4, 2, true", "5, 4, true", "1, 8, true"})
	public void batteryWithAllValues(int status, int plugType, boolean plugged) {
		FakeContext context = new FakeContext();
		context.battery = battery(Map.of(EXTRA_LEVEL, 84, EXTRA_SCALE, 200, EXTRA_STATUS, status,
				EXTRA_PLUGGED, plugType, EXTRA_VOLTAGE, 4123, EXTRA_PRESENT, true));
		context.manager = managerWithCurrents(-450_000L);
		assertEquals(Map.of("percent", 42, "status", status, "plugged", plugged, "plug_type", plugType,
				"voltage_mv", 4123, "current_ma", 450, "present", true), pluginIn(context).get_battery());
	}

	/** What Android sends on a TV box, for example. Without "present", it would look like an empty battery. */
	@Test
	public void deviceWithoutABattery() {
		FakeContext context = new FakeContext();
		context.battery = battery(Map.of(EXTRA_LEVEL, 0, EXTRA_SCALE, 100, EXTRA_STATUS, 1, EXTRA_PLUGGED, 0,
				EXTRA_VOLTAGE, 0, EXTRA_PRESENT, false));
		assertEquals(Map.of("percent", 0, "status", 1, "plugged", false, "plug_type", 0, "voltage_mv", 0,
				"current_ma", -1, "present", false), pluginIn(context).get_battery());
	}

	@Test
	public void batteryWithoutAnyValues() {
		FakeContext context = new FakeContext();
		context.battery = battery(Map.of());
		context.manager = null;
		assertEquals(Map.of("percent", -1, "status", 1, "plugged", false, "plug_type", 0, "voltage_mv", 0,
				"current_ma", -1, "present", true), pluginIn(context).get_battery());
	}

	@Test
	public void percentIsUnknownWhenLevelOrScaleIsMissing() {
		FakeContext context = new FakeContext();
		TestPlugin plugin = pluginIn(context);
		context.battery = battery(Map.of(EXTRA_LEVEL, 50));
		assertEquals(-1, plugin.get_battery().get("percent"));
		context.battery = battery(Map.of(EXTRA_SCALE, 200));
		assertEquals(-1, plugin.get_battery().get("percent"));
	}

	@Test
	public void noBatteryStateFromAndroid() {
		FakeContext context = new FakeContext();
		context.battery = null;
		assertEquals(Map.of(), pluginIn(context).get_battery());
	}

	@Test
	public void nothingHappensWithoutAnActivity() {
		TestPlugin plugin = new TestPlugin(null);
		assertEquals(Map.of(), plugin.get_battery());
		plugin.start_monitoring();
		plugin.stop_monitoring();
	}

	@Test
	public void asksAndroidForTheBatteryState() {
		TestPlugin plugin = pluginIn(new FakeContext());
		List<Object> actions = new ArrayList<>();
		// Android's own IntentFilter keeps nothing in a unit test, so look at what each one is created with.
		try (MockedConstruction<IntentFilter> filters = mockConstruction(IntentFilter.class,
				(filter, creation) -> actions.addAll(creation.arguments()))) {
			plugin.get_battery();
			plugin.start_monitoring();
		}
		assertEquals(List.of(Intent.ACTION_BATTERY_CHANGED, Intent.ACTION_BATTERY_CHANGED), actions);
	}

	@Test
	public void percent() {
		assertEquals(50, BatteryPlugin.percentOf(100, 200));
		assertEquals(67, BatteryPlugin.percentOf(2, 3));
		assertEquals(0, BatteryPlugin.percentOf(0, 200));
		assertEquals(-1, BatteryPlugin.percentOf(-1, 200));
		assertEquals(-1, BatteryPlugin.percentOf(10, 0));
	}

	@Test
	public void currentOnPhoneThatReportsMicroamps() {
		BatteryPlugin plugin = new BatteryPlugin(null);
		assertEquals(1500, plugin.currentMaOf(1_500_000L));
		assertEquals(1500, plugin.currentMaOf(-1_500_000L));
		// Small currents, as on a full phone that's still plugged in.
		assertEquals(20, plugin.currentMaOf(20_000L));
		assertEquals(15, plugin.currentMaOf(15_000L));
		assertEquals(15, plugin.currentMaOf(-15_000L));
		assertEquals(0, plugin.currentMaOf(900L));
	}

	@Test
	public void currentOnPhoneThatReportsMilliamps() {
		BatteryPlugin plugin = new BatteryPlugin(null);
		assertEquals(450, plugin.currentMaOf(450L));
		assertEquals(450, plugin.currentMaOf(-450L));
		// The largest reading that still counts as milliamps doesn't change the unit.
		assertEquals(20_000, plugin.currentMaOf(20_000L));
		assertEquals(450, plugin.currentMaOf(450L));
	}

	@Test
	public void currentUnitIsAGuessUntilTheFirstLargeReading() {
		BatteryPlugin plugin = new BatteryPlugin(null);
		// Known limit, described in the README: 15 mA from a phone that reports microamps.
		assertEquals(15_000, plugin.currentMaOf(15_000L));
		assertEquals(20, plugin.currentMaOf(20_001L));
		assertEquals(15, plugin.currentMaOf(15_000L));
	}

	@Test
	public void currentOfZeroCountsOnceThePhoneHasReportedAnotherValue() {
		BatteryPlugin plugin = new BatteryPlugin(null);
		assertEquals(-1, plugin.currentMaOf(0L));
		assertEquals(-1, plugin.currentMaOf(0L));
		assertEquals(3, plugin.currentMaOf(3L));
		assertEquals(0, plugin.currentMaOf(0L));
	}

	@Test
	public void currentNotReported() {
		BatteryPlugin plugin = new BatteryPlugin(null);
		assertEquals(-1, plugin.currentMaOf(Long.MIN_VALUE));
		// It isn't a reading, so it shows neither that the phone reports the current nor in which unit.
		assertEquals(-1, plugin.currentMaOf(0L));
		assertEquals(450, plugin.currentMaOf(450L));
		assertEquals(-1, plugin.currentMaOf(Long.MIN_VALUE));
	}

	@Test
	public void getBatteryAndMonitoringShareTheCurrentUnit() {
		FakeContext context = new FakeContext();
		context.battery = battery(Map.of());
		context.manager = managerWithCurrents(-1_500_000L, 15_000L, -12_000L);
		TestPlugin plugin = pluginIn(context);
		plugin.start_monitoring();
		assertEquals(15, plugin.get_battery().get("current_ma"));
		context.changeBattery(battery(Map.of()));
		assertEquals(List.of(1500, 12), plugin.sentValues("current_ma"));
	}

	@Test
	public void monitoringSendsTheCurrentStateAndEveryChange() {
		FakeContext context = new FakeContext();
		context.battery = battery(Map.of(EXTRA_LEVEL, 50, EXTRA_SCALE, 100, EXTRA_PLUGGED, 2, EXTRA_VOLTAGE, 3900));
		TestPlugin plugin = pluginIn(context);
		plugin.start_monitoring();
		assertEquals(List.of(plugin.get_battery()), plugin.sent);

		context.changeBattery(battery(Map.of(EXTRA_LEVEL, 49, EXTRA_SCALE, 100)));
		context.changeBattery(battery(Map.of(EXTRA_LEVEL, 48, EXTRA_SCALE, 100)));
		plugin.stop_monitoring();
		context.changeBattery(battery(Map.of(EXTRA_LEVEL, 47, EXTRA_SCALE, 100)));
		assertEquals(List.of(50, 49, 48), plugin.sentValues("percent"));
	}

	@Test
	public void monitoringStartsOnlyOnce() {
		FakeContext context = new FakeContext();
		context.battery = battery(Map.of());
		TestPlugin plugin = pluginIn(context);
		plugin.start_monitoring();
		plugin.start_monitoring();
		assertEquals(1, context.receivers.size());
		assertEquals(1, plugin.sent.size());
	}

	@Test
	public void stoppingDoesNothingWhenMonitoringIsOff() {
		TestPlugin plugin = pluginIn(new FakeContext());
		// FakeContext throws when there's nothing to unregister.
		plugin.stop_monitoring();
		plugin.start_monitoring();
		plugin.stop_monitoring();
		plugin.stop_monitoring();
		plugin.onMainDestroy();
	}

	@Test
	public void monitoringStartsAgainAfterAStop() {
		FakeContext context = new FakeContext();
		TestPlugin plugin = pluginIn(context);
		plugin.start_monitoring();
		plugin.stop_monitoring();
		plugin.start_monitoring();
		assertEquals(1, context.receivers.size());
	}

	@Test
	public void monitoringStaysOffAfterTheAppHasClosed() {
		FakeContext context = new FakeContext();
		TestPlugin plugin = pluginIn(context);
		plugin.start_monitoring();
		plugin.onMainDestroy();
		assertEquals(0, context.receivers.size());
		// Scripts still run for a moment.
		plugin.start_monitoring();
		assertEquals(0, context.receivers.size());

		plugin.onMainCreate(plugin.getActivity());
		plugin.start_monitoring();
		assertEquals(1, context.receivers.size());
	}

	@Test
	public void appClosesWhileMonitoringStarts() throws Exception {
		FakeContext context = new FakeContext();
		TestPlugin plugin = pluginIn(context);
		overlap(context, plugin::start_monitoring, plugin::onMainDestroy);
		assertEquals(0, context.receivers.size());
	}

	@Test
	public void appClosesWhileMonitoringStops() throws Exception {
		FakeContext context = new FakeContext();
		TestPlugin plugin = pluginIn(context);
		plugin.start_monitoring();
		overlap(context, plugin::stop_monitoring, plugin::onMainDestroy);
		assertEquals(0, context.receivers.size());
	}

	@Test
	public void monitoringStopsWhileTheAppCloses() throws Exception {
		FakeContext context = new FakeContext();
		TestPlugin plugin = pluginIn(context);
		plugin.start_monitoring();
		overlap(context, plugin::onMainDestroy, plugin::stop_monitoring);
		assertEquals(0, context.receivers.size());
	}

	@Test
	public void monitoringStartsWhileTheAppCloses() throws Exception {
		FakeContext context = new FakeContext();
		TestPlugin plugin = pluginIn(context);
		plugin.start_monitoring();
		overlap(context, plugin::onMainDestroy, plugin::start_monitoring);
		assertEquals(0, context.receivers.size());
	}
}

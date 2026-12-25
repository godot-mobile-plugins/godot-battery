//
// © 2026-present https://github.com/MAsif786
//

package org.godotengine.plugin.battery;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import android.app.Activity;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.ContextWrapper;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.BatteryManager;

import java.util.Set;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

import org.godotengine.godot.Dictionary;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

public class BatteryPluginTest {

	/** Gives the plugin an activity and keeps the last battery_changed info, both without a running Godot. */
	private static class TestPlugin extends BatteryPlugin {
		private final Activity activity;
		private Dictionary lastInfo;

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
			lastInfo = (Dictionary) signalArgs[0];
		}
	}

	/** Keeps track of its receivers. Like Android's, it throws when a receiver to unregister isn't registered. */
	private static class FakeContext extends ContextWrapper {
		private final Set<BroadcastReceiver> receivers = ConcurrentHashMap.newKeySet();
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

		@Override
		public Intent registerReceiver(BroadcastReceiver receiver, IntentFilter filter) {
			enter();
			receivers.add(receiver);
			return null;
		}

		@Override
		public void unregisterReceiver(BroadcastReceiver receiver) {
			enter();
			if (!receivers.remove(receiver)) {
				throw new IllegalArgumentException("Receiver not registered");
			}
		}
	}

	private static TestPlugin pluginIn(Context context) {
		Activity activity = mock(Activity.class);
		when(activity.getApplicationContext()).thenReturn(context);
		return new TestPlugin(activity);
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
	public void percent() {
		assertEquals(50, BatteryPlugin.percentOf(100, 200));
		assertEquals(-1, BatteryPlugin.percentOf(-1, 100));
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
		BatteryManager manager = mock(BatteryManager.class);
		Context context = mock(Context.class);
		when(context.getSystemService(Context.BATTERY_SERVICE)).thenReturn(manager);
		when(context.registerReceiver(isNull(), any())).thenReturn(new Intent());
		Activity activity = mock(Activity.class);
		when(activity.getApplicationContext()).thenReturn(context);
		TestPlugin plugin = new TestPlugin(activity);

		plugin.start_monitoring();
		ArgumentCaptor<BroadcastReceiver> receiver = ArgumentCaptor.forClass(BroadcastReceiver.class);
		verify(context).registerReceiver(receiver.capture(), any());
		when(manager.getLongProperty(BatteryManager.BATTERY_PROPERTY_CURRENT_NOW))
				.thenReturn(-1_500_000L, 15_000L, -12_000L);

		receiver.getValue().onReceive(context, new Intent());
		assertEquals(1500, plugin.lastInfo.get("current_ma"));
		assertEquals(15, plugin.get_battery().get("current_ma"));
		receiver.getValue().onReceive(context, new Intent());
		assertEquals(12, plugin.lastInfo.get("current_ma"));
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

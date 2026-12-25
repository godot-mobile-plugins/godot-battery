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
import android.content.Intent;
import android.os.BatteryManager;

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
}

//
// © 2026-present https://github.com/MAsif786
//

package org.godotengine.plugin.battery;

import android.app.Activity;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.BatteryManager;
import android.view.View;

import java.util.HashSet;
import java.util.Set;

import org.godotengine.godot.Dictionary;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;


/**
 * Reads the battery. Android needs no permission for this: the battery state is a "sticky" broadcast that any app may
 * read. Nothing is stored or sent anywhere.
 */
public class BatteryPlugin extends GodotPlugin {
	public static final String CLASS_NAME = BatteryPlugin.class.getSimpleName();
	static final String BATTERY_CHANGED_SIGNAL = "battery_changed";

	/** A larger current reading is in microamps, because hardly any phone battery takes or gives more than 20 A. */
	private static final long MAX_MILLIAMPS = 20_000;

	// Scripts start and stop monitoring on Godot's thread, but the app closes on the main thread, while scripts may
	// still run. So every method that uses these two fields is synchronized.
	private BroadcastReceiver receiver;
	private boolean closing;

	// What this phone's current readings have shown so far. Volatile, because get_battery() runs on Godot's thread and
	// the receiver on the main thread.
	private volatile boolean reportsCurrent;
	private volatile boolean reportsMicroamps;

	public BatteryPlugin(Godot godot) {
		super(godot);
	}

	@Override
	public String getPluginName() {
		return CLASS_NAME;
	}

	@Override
	public Set<SignalInfo> getPluginSignals() {
		Set<SignalInfo> signals = new HashSet<>();
		signals.add(new SignalInfo(BATTERY_CHANGED_SIGNAL, Dictionary.class));
		return signals;
	}

	/** The current battery state, or an empty dictionary when the device gives none. */
	@UsedByGodot
	public Dictionary get_battery() {
		Context context = context();
		if (context == null) {
			return new Dictionary();
		}
		return read(context, context.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED)));
	}

	/**
	 * Starts emitting battery_changed whenever Android reports a change. Does nothing once the app is closing, because
	 * nothing would unregister the receiver any more.
	 */
	@UsedByGodot
	public synchronized void start_monitoring() {
		Context context = context();
		if (closing || context == null || receiver != null) {
			return;
		}
		receiver = new BroadcastReceiver() {
			@Override
			public void onReceive(Context c, Intent intent) {
				emitSignal(BATTERY_CHANGED_SIGNAL, read(c, intent));
			}
		};
		context.registerReceiver(receiver, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
	}

	@UsedByGodot
	public synchronized void stop_monitoring() {
		Context context = context();
		if (context != null && receiver != null) {
			context.unregisterReceiver(receiver);
		}
		receiver = null;
	}

	@Override
	public synchronized View onMainCreate(Activity activity) {
		closing = false;
		return super.onMainCreate(activity);
	}

	@Override
	public synchronized void onMainDestroy() {
		closing = true;
		stop_monitoring();
	}

	private Context context() {
		Activity activity = getActivity();
		return activity == null ? null : activity.getApplicationContext();
	}

	private Dictionary read(Context context, Intent battery) {
		Dictionary info = new Dictionary();
		if (battery == null) {
			return info;
		}
		int plug = battery.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0);
		info.put("percent", percentOf(battery.getIntExtra(BatteryManager.EXTRA_LEVEL, -1),
				battery.getIntExtra(BatteryManager.EXTRA_SCALE, -1)));
		info.put("status", battery.getIntExtra(BatteryManager.EXTRA_STATUS, BatteryManager.BATTERY_STATUS_UNKNOWN));
		info.put("plugged", plug != 0);
		info.put("plug_type", plug);
		info.put("voltage_mv", battery.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0));
		BatteryManager manager = (BatteryManager) context.getSystemService(Context.BATTERY_SERVICE);
		info.put("current_ma", manager == null ? -1
				: currentMaOf(manager.getLongProperty(BatteryManager.BATTERY_PROPERTY_CURRENT_NOW)));
		info.put("present", battery.getBooleanExtra(BatteryManager.EXTRA_PRESENT, true));
		return info;
	}

	/** Whole percent 0..100, or -1 when unknown. */
	static int percentOf(int level, int scale) {
		return (level < 0 || scale <= 0) ? -1 : Math.round(100f * level / scale);
	}

	/**
	 * Current in milliamps without sign, or -1 when not reported.
	 *
	 * <p>Android documents microamps, but some phones report milliamps, and a small reading doesn't show which. So
	 * readings count as milliamps until one is too large for that, and as microamps from then on.
	 *
	 * <p>Android can also return 0 when it fails to read the current, so 0 counts as not reported until the phone has
	 * given another value.
	 */
	int currentMaOf(long raw) {
		if (raw == Long.MIN_VALUE || (raw == 0 && !reportsCurrent)) {
			return -1;
		}
		reportsCurrent = true;
		long abs = Math.abs(raw);
		if (abs > MAX_MILLIAMPS) {
			reportsMicroamps = true;
		}
		return (int) (reportsMicroamps ? abs / 1000 : abs);
	}
}

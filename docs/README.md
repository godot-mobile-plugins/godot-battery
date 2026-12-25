<div align="center">

![](../demo/assets/battery-android.png)

</div>

<div align="center">
	<a href="https://github.com/godot-mobile-plugins/godot-battery"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-battery?label=Stars&style=plastic" height="40"/></a>
	<img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-battery?label=Latest%20Release&style=plastic" height="40"/>
	<img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-battery/latest/total?label=Downloads&style=plastic" height="40"/>
	<img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-battery/total?label=Total%20Downloads&style=plastic" height="40"/>
</div>

<br>


# <img src="../addon/src/main/icon.png" width="24"> Godot Battery Plugin

A Godot plugin that reads the battery on **Android** and **iOS**: level, charging status and whether the device is plugged in, plus the charger type, voltage and current on Android.

**Key Features:**
- Battery level and charging status
- Charger type, voltage and current on Android (values vary by device)
- A signal when the battery state changes
- No permission needed; nothing is stored or sent

<br>

## <img src="../addon/src/main/icon.png" width="20"> Table of Contents
- [Installation](#installation)
- [Usage](#usage)
- [Signals](#signals)
- [Methods](#methods)
- [Constants](#constants)
- [Platform-Specific Notes](#platform-specific-notes)
- [All Plugins](#all-plugins)
- [Credits](#credits)
- [Contributing](#contributing)

<br>

<a name="installation"></a>

## <img src="../addon/src/main/icon.png" width="20"> Installation
_Before installing this plugin, make sure to uninstall any previous versions of the same plugin._

_If installing both Android and iOS versions of the plugin in the same project, then make sure that both versions use the same addon interface version._

Steps:
- download the Android, iOS or Multi (both platforms) archive of the release from [GitHub](https://github.com/godot-mobile-plugins/godot-battery/releases). Version 0.1 is for Android only
- unzip the release archive
- copy the contents of its `res` folder (`addons`, and `ios` in iOS and Multi archives) to your Godot project's root directory, merging them with any existing folders
- enable the plugin via the `Plugins` tab of `Project->Project Settings...` menu, in the Godot Editor
- for iOS, also enable the plugin in the export settings

<a name="usage"></a>

## <img src="../addon/src/main/icon.png" width="20"> Usage
Add a `Battery` node to your main scene or an autoload.

```
@onready var battery: Battery = $Battery

func _ready() -> void:
	battery.battery_changed.connect(func(info: Dictionary) -> void: print(info))
	print(battery.get_battery())
	battery.start_monitoring()
```

<a name="signals"></a>

## <img src="../addon/src/main/icon.png" width="20"> Signals
- `battery_changed(info: Dictionary)`: while this node is monitoring. The first one comes right after `start_monitoring()` with the current state, then one whenever the device reports a change. iOS reports level changes no more than once a minute, so the signal comes less often than on Android

<a name="methods"></a>

## <img src="../addon/src/main/icon.png" width="20"> Methods
- `get_battery() -> Dictionary`: empty on platforms without the plugin
- `start_monitoring()` / `stop_monitoring()`: turn `battery_changed` on and off for this node only. Other `Battery` nodes aren't affected

| Key | Meaning | iOS |
|---|---|---|
| `percent` | 0..100, or -1 when unknown | -1 in the simulator, which has no battery |
| `status` | what the battery is doing, see [`Battery.Status`](#constants) | never `NOT_CHARGING` |
| `plugged` | true while a charger or dock is connected (also when full) | true while charging or full |
| `plug_type` | what the device is plugged into, see [`Battery.PlugType`](#constants) | `NONE` or `UNKNOWN`: iOS doesn't say into what |
| `voltage_mv` | millivolts, 0 when unknown. Approximate: treat as a hint, not a measure of charge | always 0: iOS has no public API for it |
| `current_ma` | milliamps without sign, -1 when not reported: usually charging when `plugged`, drain when not. Small currents can be wrong at first, see the notes below | always -1: iOS has no public API for it |
| `present` | false when the device has no battery, such as a TV box. `percent` can be 0 then, as if the battery were empty | always true: iOS has no public API for it, but every iPhone and iPad has a battery |

Notes on behaviour:
- A node only gets `battery_changed` while it's in the scene tree. Taking it out pauses monitoring until it's back, and freeing it stops monitoring.
- On a computer there is no native plugin, so `get_battery()` is empty and `battery_changed` never comes. In a project that runs from the editor, each node logs a warning about that once per method. In an exported build, every call logs an error.
- `battery_changed` can arrive more than once with the same values, so compare with the last one if that matters.
- Right after plugging in or out, `voltage_mv` and `current_ma` can lag for a moment before they settle.
- Tested with Godot 4.8 on one Android device, a Samsung phone (Android 15): `percent`, `voltage_mv`, `plugged`, `plug_type` and change events matched Android's own battery data, on battery and while charging. `status` and `present` came later and are tested only on an emulator so far. The iOS version is tested only in the simulator so far.
- On Android, `current_ma` has no sign. `plugged` usually tells which way the current flows, but a device can still drain while plugged in, for example with a weak charger.
- On Android, currents up to 20 mA can come out 1,000 times too high until the plugin has seen a larger one. Android documents microamps, but some phones report milliamps, and a small reading doesn't show which. So a game that starts on a full phone that's still plugged in may first get 15000 for 15 mA.
- On Android, `current_ma` is -1 instead of 0 until the phone has reported another value, because Android can also return 0 when it fails to read the current.

<a name="constants"></a>

## <img src="../addon/src/main/icon.png" width="20"> Constants
Names for the numbers in the `status` and `plug_type` keys:

| `Battery.Status` | Number | Meaning | iOS |
|---|---|---|---|
| `UNKNOWN` | 1 | the device doesn't say | in the simulator, which has no battery |
| `CHARGING` | 2 | the battery is charging | plugged in and below 100%, even while charging is paused |
| `DISCHARGING` | 3 | the battery is running down | unplugged |
| `NOT_CHARGING` | 4 | plugged in but not charging, for example because charging is paused | never: iOS has [no state](https://developer.apple.com/documentation/uikit/uidevice/batterystate-swift.enum) for it |
| `FULL` | 5 | the battery is full | plugged in and at 100% |

| `Battery.PlugType` | Number | Meaning |
|---|---|---|
| `UNKNOWN` | -1 | plugged in on iOS, which doesn't say into what |
| `NONE` | 0 | not plugged in |
| `WALL` | 1 | wall charger |
| `USB` | 2 | USB port, for example of a computer |
| `WIRELESS` | 4 | wireless charger |
| `DOCK` | 8 | dock |

For example, to show a battery icon with a charging symbol:

```
func _on_battery_changed(info: Dictionary) -> void:
	$BatteryIcon.visible = info["present"]
	$BatteryIcon/ChargingSymbol.visible = info["status"] == Battery.Status.CHARGING
```

<a name="platform-specific-notes"></a>

## <img src="../addon/src/main/icon.png" width="20"> Platform-Specific Notes

### Android
- Download Android export template and enable gradle build from export settings
- **Troubleshooting:**
- Logs: `adb logcat | grep 'godot'` (Linux), `adb.exe logcat | select-string "godot"` (Windows)
- You may find the following resources helpful:
	- https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html
	- https://developer.android.com/tools/adb
	- https://developer.android.com/studio/debug
	- https://developer.android.com/courses

### iOS
- iOS reports the battery only while battery monitoring is on. `get_battery()` and `start_monitoring()` turn it on. `stop_monitoring()` leaves it on, because the setting is app-wide and other code in the game may read the battery too.
- `plug_type`, `voltage_mv` and `current_ma` are always unknown on iOS (see [Methods](#methods)).
- **Troubleshooting:**
- Logs: in Xcode's console or the Console app, filter by the subsystem `org.godotengine.plugin.battery`

<br>

<a name="all-plugins"></a>

# <img src="../addon/src/main/icon.png" width="24"> All Plugins

| ✦ | Plugin | Android | iOS | Latest Release | Downloads | Stars |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-admob/main/addon/src/main/icon.png" width="20"> | [Admob](https://github.com/godot-mobile-plugins/godot-admob) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-admob/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-admob?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-admob?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-admob/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-admob/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-admob/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-admob?style=plastic&label=%20" /></a> |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-connection-state/main/addon/src/main/icon.png" width="20"> | [Connection State](https://github.com/godot-mobile-plugins/godot-connection-state) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-connection-state/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-connection-state?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-connection-state?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-connection-state/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-connection-state/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-connection-state/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-connection-state?style=plastic&label=%20" /></a> |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-deeplink/main/addon/src/main/icon.png" width="20"> | [Deeplink](https://github.com/godot-mobile-plugins/godot-deeplink) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-deeplink/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-deeplink?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-deeplink?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-deeplink/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-deeplink/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-deeplink/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-deeplink?style=plastic&label=%20" /></a> |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-firebase/main/addon/src/main/icon.png" width="20"> | [Firebase](https://github.com/godot-mobile-plugins/godot-firebase) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-firebase/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-firebase?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-firebase?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-firebase/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-firebase/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-firebase/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-firebase?style=plastic&label=%20" /></a> |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-inapp-review/main/addon/src/main/icon.png" width="20"> | [In-App Review](https://github.com/godot-mobile-plugins/godot-inapp-review) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-inapp-review/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-inapp-review?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-inapp-review?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-inapp-review/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-inapp-review/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-inapp-review/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-inapp-review?style=plastic&label=%20" /></a> |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-native-camera/main/addon/src/main/icon.png" width="20"> | [Native Camera](https://github.com/godot-mobile-plugins/godot-native-camera) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-native-camera/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-native-camera?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-native-camera?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-native-camera/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-native-camera/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-native-camera/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-native-camera?style=plastic&label=%20" /></a> |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-notification-scheduler/main/addon/src/main/icon.png" width="20"> | [Notification Scheduler](https://github.com/godot-mobile-plugins/godot-notification-scheduler) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-notification-scheduler/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-notification-scheduler?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-notification-scheduler?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-notification-scheduler/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-notification-scheduler/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-notification-scheduler/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-notification-scheduler?style=plastic&label=%20" /></a> |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-oauth2/main/addon/src/main/icon.png" width="20"> | [OAuth 2.0](https://github.com/godot-mobile-plugins/godot-oauth2) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-oauth2/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-oauth2?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-oauth2?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-oauth2/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-oauth2/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-oauth2/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-oauth2?style=plastic&label=%20" /></a> |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-qr/main/addon/src/main/icon.png" width="20"> | [QR](https://github.com/godot-mobile-plugins/godot-qr) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-qr/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-qr?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-qr?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-qr/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-qr/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-qr/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-qr?style=plastic&label=%20" /></a> |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-share/main/addon/src/main/icon.png" width="20"> | [Share](https://github.com/godot-mobile-plugins/godot-share) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-share/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-share?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-share?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-share/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-share/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-share/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-share?style=plastic&label=%20" /></a> |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-vision/main/addon/src/main/icon.png" width="20"> | [Vision](https://github.com/godot-mobile-plugins/godot-vision) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-vision/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-vision?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-vision?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-vision/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-vision/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-vision/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-vision?style=plastic&label=%20" /></a> |
| <img src="https://raw.githubusercontent.com/godot-mobile-plugins/godot-battery/main/addon/src/main/icon.png" width="20"> | [Battery](https://github.com/godot-mobile-plugins/godot-battery) | ✅ | ✅ | <a href="https://github.com/godot-mobile-plugins/godot-battery/releases"><img src="https://img.shields.io/github/release-date/godot-mobile-plugins/godot-battery?label=%20" /><img src="https://img.shields.io/github/v/release/godot-mobile-plugins/godot-battery?label=%20" hspace="4" /></a> | <a href="#"><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-battery/latest/total?label=latest" /><img src="https://img.shields.io/github/downloads/godot-mobile-plugins/godot-battery/total?label=total" hspace="4" /></a> | <a href="https://github.com/godot-mobile-plugins/godot-battery/stargazers"><img src="https://img.shields.io/github/stars/godot-mobile-plugins/godot-battery?style=plastic&label=%20" /></a> |

<br>

<a name="credits"></a>

# <img src="../addon/src/main/icon.png" width="24"> Credits

Developed by [MAsif786](https://github.com/MAsif786)

Original repository: [Godot Battery Plugin](https://github.com/godot-mobile-plugins/godot-battery)

<br>

<a name="contributing"></a>

# <img src="../addon/src/main/icon.png" width="24"> Contributing

Contributions are welcome. Please see the [contributing guide](https://github.com/godot-mobile-plugins/godot-battery?tab=contributing-ov-file) in the repository for details.

<br>

# 💖 Support the Project

If this plugin has helped you, consider supporting its development! Every bit of support helps keep the plugin updated and bug-free.

| ✦ | Ways to Help | How to do it |
| :--- | :--- | :--- |
|✨⭐| **Spread the Word** | [Star this repo](https://github.com/godot-mobile-plugins/godot-battery/stargazers) to help others find it. |
|💡✨| **Give Feedback** | [Open an issue](https://github.com/godot-mobile-plugins/godot-battery/issues) or [suggest a feature](https://github.com/godot-mobile-plugins/godot-battery/issues/new). |
|🧩| **Contribute** | [Submit a PR](https://github.com/godot-mobile-plugins/godot-battery?tab=contributing-ov-file) to help improve the codebase. |
|❤️| **Buy a Coffee** | Support the maintainers on GitHub Sponsors or other platforms. |

<br>

## ⭐ Star History

[![Star History Chart](https://api.star-history.com/svg?repos=godot-mobile-plugins/godot-battery&type=date&theme=dark&legend=top-left)](https://www.star-history.com/?repos=godot-mobile-plugins%2Fgodot-battery&type=date&theme=dark&legend=top-left)

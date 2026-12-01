# HKMC Cold-start Heat

A [NEMESIS](https://github.com/xwtk/hmg_nemesis) package for Hyundai / Kia / Genesis **Gen5W** head units that **turns on the heated steering wheel and/or heated seats every time the car starts**, with an on-screen settings app to configure it.

Pick what you want on, and it comes on at every start. The outside temperature is not checked.

> This is a fork of [eclipseempire/hkmc-coldstart-heat](https://github.com/eclipseempire/hkmc-coldstart-heat), which only turns the heaters on when it's cold outside. Use the original if you want a temperature threshold.

> [!WARNING]
> This is an unofficial community mod, not affiliated with or endorsed by Hyundai, Kia, Genesis, or HKMC. You run it at your own risk. It requires [NEMESIS](https://github.com/xwtk/hmg_nemesis) (root) to already be installed on your head unit. **Test everything while parked.** See [compatibility](#compatibility) — its service calls are confirmed on one vehicle/firmware and may behave differently on others.

## Features

- **Works on every start**, including when the head unit wakes from sleep instead of fully booting.
- **Steering wheel + both front seats**, each set separately. Seats support **Low / Med / High**.
- **Re-sends the commands** after a start (two more times, 20 seconds apart), because the car may ignore the first one right after a cold boot. If you turn a heater off during that time, it can come back on.
- **On-screen settings app**, launched from the NEMESIS Manager:
  - Automation on/off
  - Steering wheel on/off
  - Seat mode: Heat or Cool (Cool does nothing until you add your car's ventilation codes, see [Configuration](#configuration-advanced))
  - Driver seat: No action / Low / Med / High
  - Passenger seat: No action / Low / Med / High
  - **Test now** (apply immediately) and **All heaters OFF now**
  - **Logging** (off by default) and **Copy logs to USB**, see [Logs](#logs)
- **No app required to run** — the boot service reads plain config files; the app is just a friendly editor for them.

## Compatibility

- **Head unit:** Android-based **Gen5W** (`S5W_M`) with [NEMESIS](https://github.com/xwtk/hmg_nemesis) installed.
- **Service calls confirmed on:** Hyundai Ioniq, US firmware `NEEV.USA.0000.V015.012.260507`. The release notes list the always-on version as not yet tested on a car.
- **Elsewhere:** other Gen5W HKMC vehicles may work, but the service transaction codes and the seat-level enum were verified on the firmware above. On a different model/firmware the codes *should* be the same (they come from the shared `automotive` framework), but **verify while parked** before relying on it. If your vehicle has no heated seats, just leave the seats on **No action**.

## Requirements

- A Gen5W head unit with **NEMESIS already installed** (this package does not install NEMESIS; see the [NEMESIS project](https://github.com/xwtk/hmg_nemesis)).
- A FAT32 / exFAT USB drive for install.

## Install

### Option A — USB (recommended)

1. Download `hkmc-coldstart-heat-USB.zip` from the [latest release](../../releases/latest).
2. Extract it to the **root** of a FAT32/exFAT USB drive. You should have `NEMESIS.data` at the root and `packages/coldstart.heat.zip`.
3. Insert into the **parked** car's USB port and approve the install prompt.

### Option B — CLI (ADB)

```sh
adb push coldstart.heat.zip /data/local/tmp/
adb shell nemesis install /data/local/tmp/coldstart.heat.zip
```

## Using it

Open the NEMESIS Manager → **Packages** → **Cold-start Heat** → **Launch**.

- Turn the **steering wheel** on or off, and pick a level for each **seat**.
- Tap **Save** to store your preferences.
- Tap **Test now** to apply them immediately, which is good for confirming it works.
- Tap **All heaters OFF now** to switch everything back off.

From then on, your settings are applied every time you start the car. Saved changes take effect at the next start, without a reboot.

## Configuration (advanced)

Settings are one-value files under `/data/nemesis/state/coldstart.heat/`. The app writes these for you, but you can also edit them directly:

```sh
S=/data/nemesis/state/coldstart.heat
nemesis root -c "echo 1  > $S/enabled"       # master on/off
nemesis root -c "echo 1  > $S/wheel"         # steering wheel: 1 on / 0 off
nemesis root -c "echo 3  > $S/seat_drv"      # driver seat:    0 no action / 1 low / 2 med / 3 high
nemesis root -c "echo 0  > $S/seat_pass"     # passenger seat: 0 no action / 1 low / 2 med / 3 high
nemesis root -c "echo 0  > $S/seat_mode"     # 0 heat / 1 cool
nemesis root -c "echo 2  > $S/wheel_retries" # extra sends after each start, wheel and seats (default 2)
nemesis root -c "echo 20 > $S/retry_gap"     # seconds between sends (default 20)
nemesis root -c "echo 1  > $S/logging"       # 1 = write a log (0 = off, default)
```

Cool mode uses the codes in `vent_enum_1`, `vent_enum_2` and `vent_enum_3` (low, med, high). They are not set by default because they haven't been verified on a car. Until you add them, Cool does nothing. See [EXTENDING.md](EXTENDING.md) for how to find them.

## Logs

If something doesn't come on when it should, turn **Logging** on in the app. The service then records each start it detects, the commands it sends and the car's replies in `/data/nemesis/state/coldstart.heat/run.log`.

To get the log:

- **No computer needed:** insert a FAT32/exFAT USB stick and tap **Copy logs to USB (then clear)** in the app.
- **ADB:** `adb shell nemesis root -c "cat /data/nemesis/state/coldstart.heat/run.log"`

The service's own output is also available with `nemesis log service coldstart.heat/apply`.

## How it works

The head unit has no CAN interface exposed to Android. Vehicle functions are **named binder services** in `system_server`, reachable as root with `service call`. This package calls the same services the factory climate UI and voice assistant use. The verified calls (firmware `260507`):

| Function | Command |
|----------|---------|
| Steering wheel heat on | `service call com.hkmc.vr 16 i32 1` |
| Driver seat heat | `service call com.hkmc.micom.usm 213 i32 <enum>` |
| Passenger seat heat | `service call com.hkmc.micom.usm 214 i32 <enum>` |
| Read driver seat state | `service call com.hkmc.micom.bcm 21` |
| Read passenger seat state | `service call com.hkmc.micom.bcm 23` |

Seat level **enum**: `2` = Off, `6` = Low, `7` = Med, `8` = High.

The service (`package/svc/coldstart.sh`) is a NEMESIS `mode=background` service that stays running, because the head unit often sleeps instead of fully shutting down. It treats these as a car start: a new boot, the screen coming on after at least 20 seconds off, its session marker being cleared, or a long gap from the unit being suspended. It then waits up to two minutes for the voice (VR) service and sends the commands.

The settings app (`app/`) is an ordinary-uid Android app that reads and writes the config files through the privileged `nemesis root` channel.

## Build from source

You need a JDK and Android build-tools that still ship `dx` (e.g. `30.0.3`) plus a platform `android.jar`.

```sh
export ANDROID_SDK=/path/to/android-sdk     # must contain build-tools/30.0.3 and platforms/android-30
tools/build_apk.sh                          # compiles + signs app/coldstart.apk
cp app/coldstart.apk package/app/coldstart.apk
tools/make_package.sh                        # builds dist/coldstart.heat.zip + the USB bundle
tools/test_coldstart.sh                      # off-car test of the service logic (needs mksh)
```

On Ubuntu/Debian the build tools also come from apt (`dalvik-exchange aapt zipalign apksigner android-sdk-platform-23`); then use `ANDROID_SDK=/usr/lib/android-sdk BUILD_TOOLS=debian PLATFORM=android-23`.

> The build uses the legacy `dx` dexer (not `d8`): it emits DEX `035`, which the KitKat-based Gen5W unit requires, and it avoids a `d8`/`r8` crash seen on very new JDKs. The APK is self-signed; NEMESIS handles installing a non-OEM-signed APK.

## Credits

- Built on [**NEMESIS**](https://github.com/xwtk/hmg_nemesis) by Gor Mirzoyan (xwtk) — the head-unit debugging/execution framework this package runs under.
- Detection pattern inspired by [dibble9012/hkmc-carplay-auto-display](https://github.com/dibble9012/hkmc-carplay-auto-display).

## Extending it

Want to add ventilated seats, rear seats, or another function? See
**[EXTENDING.md](EXTENDING.md)** — a full lessons-learned + discovery guide
(for humans and AI agents), including the reverse-engineering recipe, a verified
service-call reference, the `tools/dexodex.py` analysis tool, a capture-probe
template, and a concrete starting block for **ventilated seats** (it's almost
certainly the same `usm 213/214` calls with different enum values — the vent
levels just need capturing on a vent-equipped car).

Heads-up for anyone forking: the service interface is **trim/firmware-dependent**
(this build has no ventilated-seat methods at all), so re-derive on your own unit.

## License

[MIT](LICENSE) — do what you like, no warranty. Contributions welcome; if you confirm it on another Gen5W model/firmware, please open an issue or PR with the details.

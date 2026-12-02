# Brew Bubbles for ESPHome

[ESPHome] firmware for the Brew Bubbles airlock bubble counter: a Wemos D1 Mini on the Brew Bubbles shield that counts the bubbles passing through your fermenter's airlock and reads optional room and vessel temperature probes. It reports to Home Assistant through the built-in ESPHome integration.

![Brew Bubbles on an airlock](https://raw.githubusercontent.com/lbussy/brew-bubbles/main/bracket/12.jpg "Brew Bubbles")

This project builds on [Brew Bubbles] by Lee C. Bussy, which designed the shield, the bracket and the original Arduino firmware. It runs on the same hardware and counts bubbles the same way, but it is a separate firmware: it has no copy of the original web interface and no built-in Brewer's Friend, BrewPi Remix or Fermentrack integration. Home Assistant receives the readings and can forward them to other services.

## Contents

- [Hardware](#hardware)
- [Building and flashing](#building-and-flashing)
- [Using the package from GitHub](#using-the-package-from-github)
- [How bubbles are counted](#how-bubbles-are-counted)
- [Entities](#entities)
- [Compared with the original firmware](#compared-with-the-original-firmware)
- [Moving from the Brew Bubbles custom integration](#moving-from-the-brew-bubbles-custom-integration)
- [Going back to the original firmware](#going-back-to-the-original-firmware)
- [Credits and license](#credits-and-license)

## Hardware

Build the shield as described in the original project: the [assembly guide], the [PCB files] and the [3D-printed bracket]. The probes are optional.

| Shield part                      | D1 Mini pin | GPIO   | ESPHome component          |
| -------------------------------- | ----------- | ------ | -------------------------- |
| GP1A57HR photointerrupter        | D1          | GPIO5  | `pulse_counter`, pull-up   |
| Ambient DS18B20 ("ROOM" header)  | D2          | GPIO4  | `one_wire` + `dallas_temp` |
| Vessel DS18B20 ("VESSEL" header) | D3          | GPIO0  | `one_wire` + `dallas_temp` |
| Reset button (active low)        | D5          | GPIO14 | `binary_sensor`, pull-up   |
| On-board LED (active low)        | D4          | GPIO2  | `status_led` light         |

Each probe has its own one-wire bus, so no sensor addresses need to be configured.

## Building and flashing

The configuration lives in [`esphome/`](esphome/):

| File                      | Purpose                                                  |
| ------------------------- | -------------------------------------------------------- |
| `common/brewbubbles.yaml` | Shared package: pins, bubble counting, probes, entities  |
| `brewbubbles1.yaml` … `brewbubbles5.yaml` | One file per board: hostname, display name and API key |
| `secrets.example.yaml`    | Template for `secrets.yaml` (Wi-Fi, web login, API keys) |
| `requirements.txt`        | The ESPHome version the configs are tested with          |

1. Install ESPHome in a virtual environment, or use the ESPHome Device Builder add-on in Home Assistant:

   ```bash
   python -m venv .venv
   source .venv/bin/activate        # Windows: .venv\Scripts\activate
   pip install -r esphome/requirements.txt
   ```

   Run the `esphome` commands below in a shell where this environment is active.

2. Copy `esphome/secrets.example.yaml` to `esphome/secrets.yaml` and fill it in. Give each board its own API key (`openssl rand -base64 32`). `secrets.yaml` is git-ignored.

3. Change `friendly_name` in the board files if your fermenters have other names. For more boards, copy a board file and change `name`, `friendly_name` and the API key secret.

4. Flash each board once over USB. A board still running the original 2.2.3 firmware has no update path to ESPHome, so it needs this step too:

   ```bash
   cd esphome
   esphome run brewbubbles1.yaml --device COM3
   ```

   Use the D1 Mini's serial port (`/dev/ttyUSB0` on Linux). Later updates go over the network: `esphome run brewbubbles1.yaml`.

5. Home Assistant discovers the board. Accept it under **Settings → Devices & services** and enter the board's API key.

The board also serves ESPHome's status page on port 80, behind the login from `secrets.yaml`. Home Assistant does not need it.

## Using the package from GitHub

Instead of copying the repository, a board file in your own ESPHome folder can load the shared package straight from GitHub:

```yaml
substitutions:
  name: brewbubbles1
  friendly_name: Fermenter 1

packages:
  brewbubbles: github://vanderMerkProjects/brew-bubbles-esphome/esphome/common/brewbubbles.yaml@v1.0.0

api:
  encryption:
    key: !secret brewbubbles1_api_key
```

The package reads `wifi_ssid`, `wifi_password`, `web_username`, `web_password` and `fallback_ap_password` from the `secrets.yaml` next to your board file. Pin a release tag so an update to this repository doesn't change your boards until you choose to. Any substitution from the top of `common/brewbubbles.yaml`, such as `bubble_internal_filter`, can be overridden in the board file.

## How bubbles are counted

The logic follows the original firmware's `src/bubbles.cpp`:

- Rising edges on D1 are counted over a 60 second loop and scaled to bubbles per minute using the time that actually passed.
- **Bubbles per Minute** is the sliding average of the last 15 one-minute readings, the value the original reported as `bpm`. Until 15 readings exist, it averages the readings so far.
- **Bubbles per Minute (last minute)** is the raw reading of the most recent loop.
- **Total Bubbles** counts every bubble since the last boot. It is a `total_increasing` sensor, so Home Assistant statistics carry on across reboots.

The temperatures are read once a minute at 12-bit resolution, corrected by the calibration offset and averaged over the last 5 readings. When a probe stops answering, its sensor becomes unknown at the next reading instead of averaging old values.

The window sizes and intervals are substitutions at the top of `common/brewbubbles.yaml`.

## Entities

| Entity                                            | Type            | Notes                                  |
| ------------------------------------------------- | --------------- | -------------------------------------- |
| Bubbles per Minute                                | Sensor          | `bubbles/min`, 15-minute average       |
| Bubbles per Minute (last minute)                  | Sensor          | `bubbles/min`, raw 60 s reading        |
| Total Bubbles                                     | Sensor          | Since boot, `total_increasing`         |
| Ambient Temperature                               | Sensor          | °C, unknown when no probe is connected |
| Vessel Temperature                                | Sensor          | °C, unknown when no probe is connected |
| Ambient / Vessel Temperature Offset               | Number (config) | Calibration in °C, kept across reboots |
| Wi-Fi Signal, Uptime, IP Address, ESPHome Version | Diagnostics     |                                        |
| Restart, Safe Mode Boot, Factory Reset            | Button          |                                        |

## Compared with the original firmware

| Original 2.2.3                                       | ESPHome                                                                                       |
| ---------------------------------------------------- | --------------------------------------------------------------------------------------------- |
| `/bubble/` JSON: `bpm`, `temp`, `ambient`            | Bubbles per Minute, Vessel Temperature and Ambient Temperature entities                       |
| `name` ("Fermenter 1")                               | `friendly_name` in the board file; rename the device in Home Assistant if you like            |
| `temp_unit` and the °F / °C setting                  | The device reports °C; Home Assistant converts to your unit system or a per-entity unit       |
| `calibrate.room`, `calibrate.vessel`                 | Temperature Offset numbers (in °C)                                                            |
| `datetime` of the last reading                       | The entity's "last updated" time in Home Assistant                                            |
| Brew Bubbles web interface on port 80                | ESPHome's generic status page on port 80, behind the login from `secrets.yaml`                |
| Wi-Fi set up through the "brewbubbles" access point  | Wi-Fi from `secrets.yaml`; a fallback hotspot named after the board opens if it can't connect |
| Brewer's Friend, Brewfather, ThingSpeak, URL targets | Not in the firmware; send the data from Home Assistant (for example with a `rest_command`)    |
| Firmware update check in the custom integration      | ESPHome update entities, shown when the ESPHome Device Builder add-on manages the boards      |
| Last readings restored after a quick reboot          | Averages start again after a reboot                                                           |
| LED flashes on each bubble                           | LED flashes on bubbles (it polls the sensor, so a very short pulse may count without a flash); while there is a warning or error it blinks that pattern instead |

Two behaviours differ in ways you may notice:

- **Probes are found at boot.** A DS18B20 plugged in while the board is running is not picked up until the next restart. Use the Restart button after connecting one.
- **The reset button factory-resets the board.** Hold it for 5 to 60 seconds, then release it; the reset happens on release. This clears Wi-Fi details entered through the captive portal and the calibration offsets. Wi-Fi details compiled in from `secrets.yaml` stay, so the board reconnects to that network afterwards.

## Moving from the Brew Bubbles custom integration

Boards on the original firmware are added to Home Assistant with the [Brew Bubbles custom integration][ha-brewbubbles]. For a board moving to ESPHome:

1. Note the entity IDs that automations, scripts, templates and dashboards use, such as `sensor.brew_bubbles_brewbubbles4_bubbles_per_minute`. Check `rest_command` and template definitions in `configuration.yaml` too, since Home Assistant's "Related" view does not list them.
2. Flash the board with ESPHome and add it through the ESPHome integration.
3. Delete the old Brew Bubbles integration entry for that board.
4. Rename the new ESPHome entities to the old entity IDs. Their units match the old ones (`bubbles/min` and °C), so the recorded history continues.

## Going back to the original firmware

The original project keeps the released 2.2.3 `firmware.bin` and `littlefs.bin`, the source archive and the [flash procedure] in its [`preserved/2.2.3/`][preserved] folder. Flash those over USB to put a board back on 2.2.3.

## Credits and license

The Brew Bubbles hardware, the bubble counting logic and the original firmware are by Lee C. Bussy and released under the MIT License in the [Brew Bubbles] repository. Questions about the hardware and the original firmware belong there.

This ESPHome configuration is released under the [MIT License](LICENSE). Report problems with it in this repository's [issues](https://github.com/vanderMerkProjects/brew-bubbles-esphome/issues).

[esphome]: https://esphome.io
[brew bubbles]: https://github.com/lbussy/brew-bubbles
[assembly guide]: https://brew-bubbles.readthedocs.io/en/latest/assembly/
[pcb files]: https://github.com/lbussy/brew-bubbles/tree/main/pcb
[3d-printed bracket]: https://github.com/lbussy/brew-bubbles/tree/main/bracket
[ha-brewbubbles]: https://github.com/vanderMerkProjects/ha-brewbubbles
[flash procedure]: https://github.com/lbussy/brew-bubbles/blob/main/preserved/2.2.3/flash-procedure.md
[preserved]: https://github.com/lbussy/brew-bubbles/tree/main/preserved/2.2.3

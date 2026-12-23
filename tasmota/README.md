# Install and update the panel

The panel needs three files on the Tasmota device and a matching firmware on the display.
Pages, MQTT messages and commands are described in the [main README](../README.md).

## First installation

**1. Set the topic**

Open `nspanel_logic.be` and enter the topic of your panel in the first lines:

```
var mqtttopic = "tele/tasmota_C851C0"
var mqtttopiccmnd = "cmnd/tasmota_C851C0"
```

**2. Copy the files to the Tasmota device**

| File | From |
| ---- | ---- |
| `autoexec.be` | this folder |
| `nspanel_logic.be` | this folder |
| `widget.be` | **main folder**, not this folder |

> The `widget.be` in this folder is outdated (no swiping, no dimmer).

**3. Flash the display**

Build a tft file from `../HMI/nspanel.HMI` with the Nextion Editor, put it on a web server and enter this in the Tasmota
console:

```
FlashNextion http://<server>/nspanel.tft
```

> Do not flash `../HMI/nspanel.tft`, it was not built from this project.

**4. Restart the device**

`autoexec.be` first loads `widget.be` and then the driver. The panel starts with page `1`.

## Change pages

1. Change your pages in `GenerateWidgetJson.py`.
2. Run the script in this folder, it writes `widget.json`:
   ```
   python GenerateWidgetJson.py
   ```
3. Open `widget.be` in the main folder and replace its content with `var widget = ` followed by the content of `widget.json`.
4. Copy `widget.be` to the Tasmota device and restart it.

> Do not change `widget.be` by hand, otherwise the change is lost with the next generation.

## Update the driver

Copy the new `nspanel_logic.be` to the Tasmota device and restart it. If `widget.be` was changed as well, copy both.

## Something does not work?

| Problem | Check |
| ---- | ---- |
| The panel does not react to MQTT | the topic in `nspanel_logic.be`, and that all values are sent as strings |
| Swiping does nothing | the `widget.be` from the main folder is on the device |
| Pages like cardSolar are missing | the tft file was built from `nspanel.HMI` |
| A notification beeps but shows no text | `nspanel_logic.be` and `widget.be` are both up to date |

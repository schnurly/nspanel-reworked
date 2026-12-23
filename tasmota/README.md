# Nextion Berry Driver

The autoexec.be loads the widget.be (panel configuration) and then the nspanel_logic.be "tasmota driver".

## Installation
- set `mqtttopic` and `mqtttopiccmnd` at the top of nspanel_logic.be to the topic of your panel
- copy autoexec.be and nspanel_logic.be from this folder and **widget.be from the main folder** to the tasmota device
- restart the device

Do not use the widget.be in this folder. It is outdated (no swiping, no dimmer page).

The display needs a tft file built from ../HMI/nspanel.HMI with the Nextion Editor, flash it with `FlashNextion <url>`.
Do not use ../HMI/nspanel.tft, it was not built from this project.

## Change the configuration
- change your pages in GenerateWidgetJson.py
- run `python GenerateWidgetJson.py` in this folder, it writes widget.json
- write `var widget = ` followed by the content of widget.json to the widget.be in the main folder
- copy widget.be to the tasmota device and restart it

Do not change widget.be by hand, otherwise the change is lost with the next generation.

The attributes, mqtt messages and commands are described in the [README](../README.md) of the main folder.

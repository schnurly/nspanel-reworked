# NSPanel with Tasmota and MQTT

Custom user interface for the Sonoff NSPanel. The display pages are drawn by Nextion, the logic runs directly on the panel
in a Tasmota Berry driver, and your smart home (e.g. openHAB) only exchanges simple MQTT messages with it.

[Demo video](https://youtu.be/geTI_2iE--Y)

| Solar | Windows |
| ---- | ---- |
| ![cardSolar](doc-pics/card-solar.png) | ![cardWindow](doc-pics/card-window.png) |
| **Vacuum cleaner** | **Settings** |
| ![popupVacuum](doc-pics/popupVacuum.png) | ![sysPopup](doc-pics/sysPopup.png) |

> The screenshots show an older version with close buttons. The current version is navigated by swiping.

**Content:**
[Features](#features) |
[How it works](#how-it-works) |
[Pages](#pages-and-navigation) |
[Getting started](#getting-started) |
[Configure pages](#configure-pages) |
[MQTT](#mqtt) |
[Commands](#tasmota-commands) |
[Files](#files)

## Features
- Change pages by swiping left, right, up and down
- Values are cached in the driver, a page shows the last known values immediately
- Dimmer slider which sends and receives its value by MQTT
- Notifications sent by MQTT
- Clock and wifi symbol on every page
- State of the two physical buttons as bars at the bottom of the page

## How it works

```mermaid
flowchart LR
    SH["Smart home<br/>e.g. openHAB"] <-->|MQTT| D["Tasmota driver<br/>nspanel_logic.be"]
    C["Panel configuration<br/>widget.be"] --> D
    B["Physical buttons"] --> D
    D <-->|serial| N["Nextion display<br/>nspanel.HMI"]
```

1. The **display** contains the empty pages and reports touches and swipes.
2. The **configuration** defines which pages exist, what they show and what happens on a touch.
3. The **driver** connects both: it changes pages, fills in the values and talks to MQTT.

## Pages and navigation

```mermaid
flowchart LR
    P1["1 Solar"] <--> P2["2 Windows"]
    P2 <--> P3["3 Living room"]
    P3 <--> P4["4 Vacuum cleaners"]
    P4 <--> P1
    P3 <-->|up / down| PD["3.dim Dimmer dining table"]
    PD <-->|up / down| P31["3.1 Upper floor"]
    P31 <-->|up / down| P32["3.2 Basement"]
    P32 -->|up| P3
    P4 -->|touch| V["pDobby, pKreacher, pWinky"]
```

- **Swipe left or right:** next or previous main page. From `3.1` and `3.2` this leads to `4` and `2`.
- **Swipe down** on `1`, `2`, `3` and `4`: settings (page `0`). Swipe up closes them.
- **Swipe up** on a vacuum cleaner or a notification (page `p1`): back to the previous page.

| Nextion page | Used for | Page ids |
| ---- | ---- | ---- |
| cardSolar | power flow between house, grid, battery and solar system | `1` |
| cardWindow | status of the windows | `2` |
| cardGrid | up to six buttons | `3`, `3.1`, `3.2`, `4` |
| popupLight | dimmer | `3.dim` |
| popupVacuum | control of a vacuum cleaner | `pDobby`, `pKreacher`, `pWinky` |
| popupNotify | notification | `p1` |
| sysPopup | brightness, timeout and system information | `0` |

The Nextion project also contains cardAlarm, cardEntities, cardThermo, cardMedia, cardQR, popupShutter and popupFan from
[joBr99/nspanel-lovelace-ui](https://github.com/joBr99/nspanel-lovelace-ui). They can not be used yet, because they have no
`widgetDefinition`.

## Getting started
Installation and update of the panel are described step by step in [tasmota/README.md](tasmota/README.md).

The connection to openHAB is described in [openhab/README.md](openhab/README.md).

## Configure pages
All pages are defined in `tasmota/GenerateWidgetJson.py`. The script generates the content of `widget.be`.
It contains two parts:

| Variable | Meaning | When to change |
| ---- | ---- | ---- |
| `widgetDefinition` | elements of a Nextion page with their ids | only if the HMI project was changed |
| `widget` | your pages, based on a definition | for new pages, buttons, texts and MQTT names |

Both use the same numbers for the components: component `"5"` in `widget` belongs to component `"5"` in `widgetDefinition`.

### Example: a light button
A button on cardGrid consists of the button (`"5"`) and its label (`"6"`):

```python
"5": {"visible" : "true", "action" : actionRaiseEvent, "mqttMappingName" : "Power_Light_Tisch",
      "value" : "0", "mqttValueMapping" : {"ON":"1","OFF":"0"},
      "valueBasedColor" : {"1":"65504","0":"65535"},
      "valueBasedText" : {"1":symbolLightBulbOn,"0":symbolLightBulb}},
"6": {"visible" : "true", "value" : "Esstisch"},
```

- A touch sends a `BUTTONEVENT` with the name `Power_Light_Tisch`.
- Your smart home switches the light and sends the new state `ON` or `OFF` back with `UpdateContent`.
- `ON` is mapped to `1`, and the button gets the color `65504` (yellow, RGB565) and the symbol for "on".

### Attributes
| Attribute | Description | Example |
| ---- | ----------- | ------ |
| page | name of the Nextion page | `"page" : "sysPopup"` |
| backNav | only used internally for the return page | |
| visible | defines whether the component is visible | `"visible" : "true"` |
| value | start value, also used as cache. For page actions the id of the target page | `"value" : "0"` |
| mqttMappingName | name of the component in MQTT messages | `"mqttMappingName" : "powerSolar"` |
| mqttValueMapping | translates received MQTT values | `"mqttValueMapping" : {"ON":"1","OFF":"0"}` |
| text | fixed text, for a button the text or symbol on it | `"text" : symbolRobotVacuum` |
| valueBasedText | text depending on the value | `"valueBasedText" : {"1":symbolLightBulbOn,"0":symbolLightBulb}` |
| valueBasedColor | color (RGB565) depending on the value | `"valueBasedColor" : {"1":"65504","0":"65535"}` |
| action | what happens on a touch or swipe | `"action" : actionShowPage` |

### Actions
| Action | Description |
| ---- | ----------- |
| actionShowPage | shows the page with the id in `value` |
| actionShowPopup | like actionShowPage, but remembers the current page for the way back |
| actionUsebackNav | goes back to the remembered page |
| actionRaiseEvent | sends a `BUTTONEVENT` by MQTT |

### Component types
| Type | Description |
| ---- | ----------- |
| componentTypeSys | swipe direction |
| componentTypeText | text |
| componentTypeButton | button |
| componentTypeStateButton | button with state |
| componentTypeIntVar | integer variable of the page |
| componentTypeHotspot | touch area |
| componentTypeSlider | slider handled only by the display |
| componentTypePic | picture, the value is the picture id |
| componentTypeDimmer | slider of popupLight, the value is exchanged by MQTT |

<details>
<summary>Complete example: widgetDefinition of sysPopup and cardSolar</summary>

```python
widgetDefinition = {
    "sysPopup"  : {
            "components" : {    "1": ["Left","SwipeLeft",componentTypeSys],
                                "2": ["Up","SwipeUp",componentTypeSys],
                                "3": ["Right","SwipeRight",componentTypeSys],
                                "4": ["Down","SwipeDown",componentTypeSys],
                                "5": ["8","txtIp",componentTypeText],
                                "6": ["2","sliderDim",componentTypeSlider]
            },
            "syscomponents" : { "1" : ["11","tTime",componentTypeText],
                                "2" : ["5","vaWifi",componentTypeIntVar]
           }
    },
    "cardSolar" : {
            "components" : {
                                "1": ["Left","SwipeLeft",componentTypeSys],
                                "2": ["Up","SwipeUp",componentTypeSys],
                                "3": ["Right","SwipeRight",componentTypeSys],
                                "4": ["Down","SwipeDown",componentTypeSys],
                                "5": ["19","vaSolarPanel",componentTypeIntVar],
                                "6": ["18","vaBattery",componentTypeIntVar],
                                "7": ["51","vaHouse",componentTypeIntVar],
                                "8": ["17","vaGrid",componentTypeIntVar],
                                "9": ["24","vaBatteryChaS",componentTypeIntVar]
           },
           "syscomponents" : {  "1" : ["57","tTime",componentTypeText],
                                "2" : ["56","vaWifi",componentTypeIntVar],
                                "3": ["47","txtNoData",componentTypeText],
                                "4": ["55","vaNoData",componentTypeIntVar]
                            }
            }
}
```

Format: `"number": ["id of the Nextion element", "name of the Nextion element", type]`.
`syscomponents` are filled by the driver itself (clock, wifi, no data).

</details>

<details>
<summary>Complete example: the pages 0 (sysPopup) and 1 (cardSolar)</summary>

```python
widget = {
    "0" :{
        "page" : "sysPopup",
        "backNav" : "",
        "components" : {
            "1" :{"value" : ""},
            "2" :{"action":actionUsebackNav,"value" : "1"},
            "3" :{"value" : ""},
            "4" :{"value" : ""},
            "5" :{"visible" : "true","value" :"0"},
            "6" :{"visible" : "true","value" :"0"}
        }
    },
    "1": {
        "page" : "cardSolar",
        "components": {
           "1": {"action" : actionShowPage,"value" : "2"},
           "2": {"value" : ""},
           "3": {"action" : actionShowPage,"value" : "4"},
           "4": {"action" : actionShowPopup,"value" : "0"},
           "5": {"visible" : "true","mqttMappingName" : "powerSolar","value" :"0"},
           "6": {"visible" : "true","mqttMappingName" : "powerBattery","value" :"0"},
           "7": {"visible" : "true","mqttMappingName" : "powerHouse","value" :"0"},
           "8": {"visible" : "true","mqttMappingName" : "powerGrid","value" :"0"},
           "9": {"visible" : "true","mqttMappingName" : "batteryChargeState","value" :"0"}
        }
    }
}
```

The driver starts with page `1`. The other page ids are free to choose.

</details>

## MQTT
`<topic>` is the name of the panel. It is set in the first lines of `nspanel_logic.be` (`mqtttopic` and `mqtttopiccmnd`,
currently `tasmota_C851C0`).

### Messages to the panel

**Update values:** `cmnd/<topic>/UpdateContent`

```json
{"pageId":"1","components":[["powerSolar","2500"],["powerHouse","480"]]}
```

```json
{"pageId":"3.dim","components":[["Dimmer_Light_Tisch","40"]]}
```

- The names are the `mqttMappingName` of the components.
- All values have to be strings, so `"40"` instead of `40`.
- The page does not have to be visible, the value is shown the next time it is opened.

**Show a notification:** `cmnd/<topic>/NotifyMessage`

```json
{"header":"Washing machine","message":"The laundry is ready.\nPlease empty the machine."}
```

- Wakes up the display, beeps and shows the text on page `p1`. Swipe up to go back.
- `\n` starts a new line. The header can have up to 40 characters.

### Messages from the panel
| Topic | Sent when | Example |
| ---- | ---- | ---- |
| `tele/<topic>/BUTTONEVENT` | a component with actionRaiseEvent is touched, `event` is `pressed` or `released` | `{"pageId":"3", "component":"Power_Light_Tisch","event":"released"}` |
| `tele/<topic>/SLIDEREVENT` | the dimmer is moved, at most every 300 ms, the last value is always sent | `{"pageId":"3.dim", "component":"Dimmer_Light_Tisch","value":40}` |
| `tele/<topic>/PAGEEVENT` | the page changes | `{"pageId":"3"}` |
| `tele/<topic>/DISPLAYEVENT` | the display goes to sleep or wakes up, `event` is `sleep` or `wakeup` | `{"pageId":"1", "event":"sleep"}` |

## Tasmota commands
Use them in the Tasmota console, or by MQTT with `cmnd/<topic>/<command>`.

| Command | Description |
| ---- | ----------- |
| `GetDriverVersion` | returns the version of the driver |
| `UpdateDriverVersion <url>` | downloads `nspanel_logic.be` and loads it |
| `UpdateWidgetVersion <url>` | downloads a file as `widget.json`. It is not used by autoexec.be, so this does **not** change the pages |
| `Nextion <command>` | sends a command to the display |
| `FlashNextion <url>` | flashes a tft file to the display, only `http` |

## Files
| File | Description |
| ---- | ----------- |
| `widget.be` | current panel configuration, **this is the file for the panel** |
| `tasmota/GenerateWidgetJson.py` | source of the configuration |
| `tasmota/nspanel_logic.be` | the driver |
| `tasmota/autoexec.be` | loads `widget.be` and the driver at startup |
| `HMI/nspanel.HMI` | Nextion project with all pages |
| `openhab/nspanel.js` | openHAB rules for the panel |

> **Do not use these files on the panel:**
> - `tasmota/widget.be` is an outdated configuration without swiping.
> - `HMI/nspanel.tft` was not built from the current `nspanel.HMI`, the own pages like cardSolar are missing. Build a new
>   one with the Nextion Editor.

`HMI/README.md` and `icon_mapping/README.md` come from joBr99/nspanel-lovelace-ui. The protocol and the ioBroker script
described there do not work with this driver.

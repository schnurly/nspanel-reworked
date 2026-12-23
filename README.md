# Content
- Ui Logic and chaining is handled in tasmota driver
- Page cache in tasmota driver
- Configurable swiping (left,up,right,down) for page change etc.. (replaces the former close buttons and hotspots)
- Dimmer slider with mqtt feedback
- Clock & Wifi Symbol
- the state of physical buttons will be displayed at bottom as bars on every page 

## Cards
cards based on joBr99/nspanel-lovelace-ui, contained in the HMI project
- cardAlarm
- cardEntities
- cardGrid
- cardThermo
- cardMedia
- cardQR
- popupLight
- popupShutter
- popupFan
- popupNotify

New cards
- cardSolar
- cardWindow
- popupVacuum
- sysPopup

Only pages with a `widgetDefinition` in GenerateWidgetJson.py can be used by the driver. At the moment these are
sysPopup, cardSolar, cardWindow, cardGrid, popupVacuum, popupLight and popupNotify.
The other cards need a definition first.

The screenshots below show an older version with close buttons, the current version is navigated by swiping.

### SolarCard
Show the current power flow from house to grid, battery and solar system

![screens-cardSolar](doc-pics/card-solar.png)


### WindowCard
Shows the status of the house windows

![screens-cardWindow](doc-pics/card-window.png)

### PopupVacuum
Control Panel for Vacuum cleaner

![screens-popupVacuum](doc-pics/popupVacuum.png)

### SysPopup
Allows to change the brightness,timeout settings, and shows system informations

![screens-sysPopup](doc-pics/sysPopup.png)

### PopupLight (dimmer)
Used as dimmer page, e.g. page `3.dim`: swipe up on the living room page `3`. The slider in the middle of the page
(`hTempSlider`) sends its value by mqtt and is updated by mqtt, see [MQTT](#mqtt).

## Video
[Demo](https://youtu.be/geTI_2iE--Y)

## Pictures
![architecture-overview](docs/overview.png)

![architecture-overview](docs/NSPanel.png)

![architecture-overview](docs/config.png)

## Files
| File | Description |
| ---- | ----------- |
| widget.be | current panel configuration, this is the file used on the panel |
| tasmota/nspanel_logic.be | the tasmota driver |
| tasmota/autoexec.be | loads widget.be and nspanel_logic.be |
| tasmota/GenerateWidgetJson.py | source of the panel configuration, generates widget.json |
| tasmota/widget.be | outdated configuration without swiping, do not use |
| HMI/nspanel.HMI | Nextion project with all pages |
| HMI/nspanel.tft | not built from the current nspanel.HMI (cardSolar etc. are missing), do not flash. Build a new one with the Nextion Editor |

HMI/README.md and icon_mapping/README.md originate from joBr99/nspanel-lovelace-ui. The protocol and the ioBroker script
described there are not supported by this driver.

Installation: see [tasmota/README.md](tasmota/README.md)

## Tasmota Driver
used driver: ./tasmota/nspanel_logic.be

GenerateWidgetJson.py

Mapping of pages is defined here, and generates a json map for the variable `widget` in widget.be.
Variable widgetDefinition is the direct mapping to the hmi defined page elements, etc..
Variable widget is the instance abstraction of the widgetDefinition. Both use the same `$internalID`.


```
widgetDefinition = {"$pageName"  : {
           "components" : { "$internalID": ["$IDofNextionElement","$NameofNextionElement",$type] },
           "syscomponents" : { "$internalID" : ["$IDofNextionElement","$NameofNextionElement",$type] }
         }
    }
```

The four swipe directions are defined like components, with the direction as id:

```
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

```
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

The page ids are free to choose, e.g. `1`, `3.dim` or `pDobby`. The driver starts with page `1`.

| Component type | Description |
| ---- | ----------- |
| componentTypeSys | swipe direction |
| componentTypeText | text |
| componentTypeButton | button |
| componentTypeStateButton | button with state |
| componentTypeIntVar | integer variable of the page |
| componentTypeHotspot | touch area |
| componentTypeSlider | slider handled only by the HMI |
| componentTypePic | picture, value is the picture id |
| componentTypeDimmer | slider of popupLight, value is exchanged via mqtt |

| Item | Description | Syntax |
| ---- | ----------- | ------ |
| page | name of the used page definition for this instance | "page" : "sysPopup" |
| backNav | only used internally for the return page | |
| visible | true/false defines whether the component is visible | "visible" : "true" |
| value | value for a val or txt of component , is also used as a cache | "value" :"0" |
| mqttMappingName | name of the component represented in a mqtt message | "mqttMappingName" : "powerSolar" |
| mqttValueMapping | hashtable for value, mapping for mqtt submitted values | "mqttValueMapping":{"ON":"1","OFF":"0"} |
| text | set the txt attribute of a component [1] | "text": "1234txt" | 
| valueBasedText | hashtable for value , set the txt attribute based on the value mapping | "valueBasedText":{"1":symbolLightBulbOn,"0":symbolLightBulb} |
| valueBasedColor | hashtable for value , set the forecolor of component based on the value mapping | "valueBasedColor":{"1":"65504","0":"65535"} |
| action | action for component, if nextion raises a touch or swipe event [2] | "action" : actionShowPage |

[1]
for a button component value is used for button.value and text for button.txt
[2]
| action | Description |
| ---- | ----------- |
| actionRaiseEvent | raises a mqtt message (BUTTONEVENT) |
| actionShowPage | navigate to page, the page is defined in value |
| actionShowPopup | navigate to page and stores the current page in backNav, the page is defined in value |
| actionUsebackNav | navigate to the page stored in backNav |

## MQTT
The topic is set at the top of nspanel_logic.be (`mqtttopic` and `mqtttopiccmnd`, currently `tasmota_C851C0`) and has to be
changed there for another panel. `<topic>` below stands for this name.

### Messages to the panel
`cmnd/<topic>/UpdateContent` sets values of one page. The names are the `mqttMappingName` of the components.
All values have to be strings. Values of pages which are not shown are cached.

```
{"pageId":"1","components":[["powerSolar","2500"],["powerHouse","480"]]}
{"pageId":"3.dim","components":[["Dimmer_Light_Tisch","40"]]}
```

`cmnd/<topic>/NotifyMessage` wakes up the display and beeps.

```
{"header":"Title","message":"Text"}
```

Known limitation: header and message are not displayed yet. The components of page `p1` have no `mqttMappingName`
(`tHeading`, `tText`) and the driver does not change to page `p1`.

### Messages from the panel
| Topic | Payload | Description |
| ---- | ----------- | ------ |
| tele/&lt;topic&gt;/PAGEEVENT | {"pageId":"3"} | page was changed |
| tele/&lt;topic&gt;/BUTTONEVENT | {"pageId":"3", "component":"Power_Light_Tisch","event":"released"} | component with actionRaiseEvent, event is pressed or released |
| tele/&lt;topic&gt;/SLIDEREVENT | {"pageId":"3.dim", "component":"Dimmer_Light_Tisch","value":40} | slider was moved, at most every 300ms, the last value is always sent |
| tele/&lt;topic&gt;/DISPLAYEVENT | {"pageId":"1", "event":"sleep"} | display event, sleep or wakeup |

### Tasmota commands
Can be used in the tasmota console or with `cmnd/<topic>/<command>`.

| Command | Description |
| ---- | ----------- |
| GetDriverVersion | returns the version of the driver |
| UpdateDriverVersion &lt;url&gt; | downloads nspanel_logic.be from the url and loads it |
| UpdateWidgetVersion &lt;url&gt; | downloads a file as widget.json. autoexec.be does not use this file, so the configuration is not changed |
| Nextion &lt;command&gt; | sends a command to the display |
| FlashNextion &lt;url&gt; | flashes a tft file to the display, only http |

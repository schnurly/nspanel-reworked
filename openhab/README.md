# openHAB integration

`nspanel.js` connects the panel with openHAB: it switches lights and vacuum cleaners when a button is touched and keeps the
pages of the panel up to date. The MQTT messages themselves are described in the [main README](../README.md#mqtt).

```mermaid
flowchart LR
    P["NSPanel"] -->|"BUTTONEVENT, SLIDEREVENT<br/>PAGEEVENT, DISPLAYEVENT"| I["openHAB items<br/>T_NSPanel_*"]
    I --> S["nspanel.js"]
    S --> L["Lights, plugs,<br/>vacuum cleaners"]
    L -->|state changed| S
    S -->|T_NSPanel_To| U["UpdateContent"]
    U --> P
```

> The script is a real configuration of one house. The item names of the lights, plugs, windows and vacuum cleaners have to be
> replaced by your own.

## Installation

1. Install the add-ons **MQTT Binding**, **JavaScript Scripting** and **JSONPath Transformation**.
2. Create the items for the panel, see [Panel items](#panel-items).
3. Replace the item names of the devices in `nspanel.js`, see [Pages and items](#pages-and-items).
4. Copy `nspanel.js` to `conf/automation/js/`.

## Panel items

| Item | Type | Content | MQTT topic |
| ---- | ---- | ------- | ---------- |
| `T_NSPanel_To` | String | messages to the panel | `cmnd/<topic>/UpdateContent` |
| `T_NSPanel_ButtonEvent` | String | complete JSON message | `tele/<topic>/BUTTONEVENT` |
| `T_NSPanel_SliderEvent` | String | complete JSON message | `tele/<topic>/SLIDEREVENT` |
| `T_NSPanel_ActivePage` | String | only the page id, e.g. `3.1` | `tele/<topic>/PAGEEVENT` |
| `T_NSPanel_Display` | Switch | `ON` = awake, `OFF` = sleeping | `tele/<topic>/DISPLAYEVENT` |
| `T_NSPanel_Online` | Switch | `ON` = panel is reachable | `tele/<topic>/LWT` |
| `NSPanel_Solar_Data` | String | values for the solar page, see below | none, filled by another rule |

### Example configuration

> This example was derived from the script and the driver. It is not the original configuration and has not been tested.

<details>
<summary>nspanel.things</summary>

Replace `mqtt:broker:mybroker` with your broker and `tasmota_C851C0` with the topic of your panel.

```
Thing mqtt:topic:nspanel "NSPanel" (mqtt:broker:mybroker) {
    Channels:
        Type string : to         [ commandTopic="cmnd/tasmota_C851C0/UpdateContent" ]
        Type string : button     [ stateTopic="tele/tasmota_C851C0/BUTTONEVENT" ]
        Type string : slider     [ stateTopic="tele/tasmota_C851C0/SLIDEREVENT" ]
        Type string : activepage [ stateTopic="tele/tasmota_C851C0/PAGEEVENT", transformationPattern="JSONPATH:$.pageId" ]
        Type switch : display    [ stateTopic="tele/tasmota_C851C0/DISPLAYEVENT", transformationPattern="JSONPATH:$.event", on="wakeup", off="sleep" ]
        Type switch : online     [ stateTopic="tele/tasmota_C851C0/LWT", on="Online", off="Offline" ]
}
```

</details>

<details>
<summary>nspanel.items</summary>

```
String T_NSPanel_To          { channel="mqtt:topic:nspanel:to" }
String T_NSPanel_ButtonEvent { channel="mqtt:topic:nspanel:button" }
String T_NSPanel_SliderEvent { channel="mqtt:topic:nspanel:slider" }
String T_NSPanel_ActivePage  { channel="mqtt:topic:nspanel:activepage" }
Switch T_NSPanel_Display     { channel="mqtt:topic:nspanel:display" }
Switch T_NSPanel_Online      { channel="mqtt:topic:nspanel:online" }
String NSPanel_Solar_Data
```

</details>

## Pages and items

| Page | Shows | Items |
| ---- | ----- | ----- |
| `1` Solar | power flow | `NSPanel_Solar_Data` |
| `2` Windows | open or closed | all members of the group `WindowsSensor` which are also in the group `TypContact` |
| `3` Living room | lights, TV and "all off" | `LivingRoomLightEat_Power`, `T_WohnzimmerWand_Power`, `T_PowerPlug*_Power` |
| `3.dim` Dimmer | brightness of the dining table | `LivingRoomLightEat_Brightness` |
| `3.1` Upper floor | lights | `T_ChildRoomLight1_Power`, `T_ChildRoomLight2_Power`, `Flur_OG_Power` |
| `3.2` Basement | lights | `HobbyRoomLightPanel_Power`, `HobbyRoomLightLed_Power`, `Flur_KG_Power` |
| `pDobby` | vacuum cleaner | `Dobby_State`, `Dobby_Command`, `Dobby_CleaningMode` |
| `pKreacher` | vacuum cleaner | `Kreacher_Status_State`, `Kreacher_Actions_ControlVacuum`, `Kreacher_Actions_ExecuteCommand` |
| `pWinky` | vacuum cleaner | `DreameRobotVacuumMopF9_RobotCleanerStatus`, `DreameRobotVacuumMopF9_ExecuteCommand` |

**Windows:** the item name is sent to the panel, so it has to be identical to the `mqttMappingName` in
`GenerateWidgetJson.py`, e.g. `T_WindowKitchen_IsOpen`. The states are `OPEN` and `CLOSED`.

**Solar:** `NSPanel_Solar_Data` contains the finished list of values. The rule which fills it is not part of this script.
All values have to be strings:

```json
[["powerSolar","2500"],["powerBattery","-300"],["powerHouse","480"],["powerGrid","0"],["batteryChargeState","75"]]
```

## Rules

The prefix shows the direction: `NSPanel_Handler_*` reacts to the panel, `NSPanel_Update_*` sends to the panel.

| Rule | Task |
| ---- | ---- |
| NSPanel_Handler_Online_State | sets the display to `OFF` when the panel is offline |
| NSPanel_Handler_Button_Events | switches the device which belongs to the button |
| NSPanel_Handler_Slider_Events | sets the brightness of the dining table |
| NSPanel_Handler_PageChanged_Event | sends the current values of the page which was opened |
| NSPanel_Update_WindowState | sends the state of a window |
| NSPanel_Update_SolarPanel | sends the solar values, only while page `1` is visible and the display is awake |
| NSPanel_Update_Page_3, _3_1, _3_2 | send the states of the lights when one of them changes |
| NSPanel_Update_Page_3_dim | sends the brightness when it changes |
| NSPanel_Update_Vacuum_Pages | sends the status of all vacuum cleaners |

Good to know:

- Buttons react to `released`, the event `pressed` is ignored.
- The panel ignores new slider values for 2.5 seconds after the last touch. The script therefore sends the brightness again
  after 3 seconds.
- `T_NSPanel_SliderEvent` is cleared after each event, so that a restart can not restore an old brightness.

## Add a light

1. Add the button to a page in `GenerateWidgetJson.py` with a new `mqttMappingName`, e.g. `Power_Light_Kitchen`, and
   [generate the configuration](../tasmota/README.md#change-pages).
2. Add a `case "Power_Light_Kitchen":` to `DoButtonEventProcessing_Page_...` of the page.
3. Add the name and the item to `Refresh_Page_...` of the page.
4. Add the item to the triggers of `NSPanel_Update_Page_...`, so that changes are shown immediately.

For a new page, also add its id to `DoButtonEventProcessing` and `DoPageRefreshing`.

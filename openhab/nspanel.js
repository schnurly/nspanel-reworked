var IsOn = false;
var IsSleeping = false;
var IsSolarView = true;
var SliderResendTimer = null;
var StringFormat = Java.type("java.lang.String");

/*
   NSPanel_Handler_* = NSPanel -> Openhab
   NSPanel_Update_*  = Openhab -> NSPanel
*/
rules.JSRule({
	name: "NSPanel_Handler_Online_State",
	description: "handles nspanel online state",
	triggers: [triggers.ItemStateUpdateTrigger("T_NSPanel_Online", "OFF")],
	execute: (event) => {
		items.getItem("T_NSPanel_Display").sendCommand("OFF");
	},
});

rules.JSRule({
	name: "NSPanel_Handler_Button_Events",
	description: "handles nspanel button mqtt messages",
	triggers: [triggers.ItemStateUpdateTrigger("T_NSPanel_ButtonEvent")],
	execute: (data) => {
		var logger = log(this.ruleUID);
		//logger.info("button event fired");
		DoButtonEventProcessing(data.payload.value);
	},
});

rules.JSRule({
	name: "NSPanel_Update_WindowState",
	description: "updates nspanel window page states",
	triggers: [triggers.GroupStateUpdateTrigger("WindowsSensor")],
	execute: (data) => {
		var logger = log(this.ruleUID);
		var item = items.getItem(data.itemName);
		item.groupNames.forEach((itemType) => {
			if (itemType == "TypContact") {
				var container = [];
				var pair = [];
				pair.push(item.name);
				pair.push(item.state);
				container.push(pair);
				DoDataProcessingWindowContact(container);
			}
		});
	},
});

rules.JSRule({
	name: "NSPanel_Handler_PageChanged_Event",
	description: "handles nspanel page change",
	triggers: [triggers.ItemStateUpdateTrigger("T_NSPanel_ActivePage")],
	execute: (event) => {
		var logger = log(this.ruleUID);
		DoPageRefreshing(event.payload.value);
	},
});

rules.JSRule({
	name: "NSPanel_Update_SolarPanel",
	description: "updates nspanel solar page",
	triggers: [triggers.ItemStateUpdateTrigger("NSPanel_Solar_Data")],
	execute: (data) => {
		var senddata = data.payload.value;
		let online = items.getItem("T_NSPanel_Online").state.toString();
		let page = items.getItem("T_NSPanel_ActivePage").state.toString();
		let display = items.getItem("T_NSPanel_Display").state.toString();

		IsSolarView = online == "ON" && page == 1 && display == "ON";
		if (IsSolarView) {
			SendCurrentSolarDataToNSPanel(senddata);
		}
	},
});

rules.JSRule({
	name: "NSPanel_Update_Page_3",
	description: "updates nspanel page 3",
	triggers: [
		triggers.ItemStateChangeTrigger("LivingRoomLightEat_Power"),
		triggers.ItemStateChangeTrigger("T_PowerPlugTuya03_Power"),
		triggers.ItemStateChangeTrigger("T_PowerPlug6_Power"),
		triggers.ItemStateChangeTrigger("T_WohnzimmerWand_Power"),
		triggers.ItemStateChangeTrigger("T_PowerPlug5_Power"),
	],
	execute: (data) => {
		var logger = log(this.ruleUID);
		Refresh_Page_3();
	},
});

rules.JSRule({
	name: "NSPanel_Update_Page_3_1",
	description: "updates nspanel page 3_1",
	triggers: [
		triggers.ItemStateChangeTrigger("T_ChildRoomLight1_Power"),
		triggers.ItemStateChangeTrigger("T_ChildRoomLight2_Power"),
		triggers.ItemStateChangeTrigger("Flur_OG_Power"),
	],
	execute: (data) => {
		var logger = log(this.ruleUID);
		Refresh_Page_3_1();
	},
});
rules.JSRule({
	name: "NSPanel_Update_Page_3_2",
	description: "updates nspanel page 3_2",
	triggers: [
		triggers.ItemStateChangeTrigger("HobbyRoomLightPanel_Power"),
		triggers.ItemStateChangeTrigger("HobbyRoomLightLed_Power"),
		triggers.ItemStateChangeTrigger("Flur_KG_Power"),
	],
	execute: (data) => {
		var logger = log(this.ruleUID);
		Refresh_Page_3_2();
	},
});

rules.JSRule({
	name: "NSPanel_Update_Vacuum_Pages",
	description: "updates nspanel vacuum pages",
	triggers: [
		triggers.ItemStateChangeTrigger("Kreacher_Status_State"),
		triggers.ItemStateChangeTrigger("Dobby_State"),
		triggers.ItemStateChangeTrigger(
			"DreameRobotVacuumMopF9_RobotCleanerStatus",
		),
	],
	execute: (data) => {
		var logger = log(this.ruleUID);
		Refresh_Page_Dobby();
		Refresh_Page_Kreacher();
		Refresh_Page_Winky();
	},
});

rules.JSRule({
	name: "NSPanel_Handler_Slider_Events",
	description: "handles nspanel slider mqtt messages",
	triggers: [triggers.ItemStateUpdateTrigger("T_NSPanel_SliderEvent")],
	execute: (data) => {
		if (data.payload.value === "") {
			return;
		}
		DoSliderEventProcessing(data.payload.value);
		// clear, so persistence cannot restore an old slider value as light command
		items.getItem("T_NSPanel_SliderEvent").postUpdate("");
	},
});

rules.JSRule({
	name: "NSPanel_Update_Page_3_dim",
	description: "updates nspanel page 3.dim",
	triggers: [
		triggers.ItemStateChangeTrigger("LivingRoomLightEat_Brightness"),
	],
	execute: (data) => {
		Refresh_Page_3_dim();
	},
});

function DoDataProcessingWindowContact(data) {
	var jsondata = JSON.stringify(data);
	items
		.getItem("T_NSPanel_To")
		.sendCommand(
			StringFormat.format('{"pageId":"2","components":%s}', jsondata),
		);
}

function GetItemState(itemName) {
	return items.getItem(itemName).state.toString();
}

function DoButtonEventProcessing(data) {
	var logger = log(this.ruleUID);
	var object = JSON.parse(data);
	var toggleValue;
	switch (object.pageId) {
		case "3":
			DoButtonEventProcessing_Page_3(object);
			break;
		case "3.1":
			DoButtonEventProcessing_Page_3_1(object);
			break;
		case "3.2":
			DoButtonEventProcessing_Page_3_2(object);
			break;
		case "pDobby":
			DoButtonEventProcessing_Page_Dobby(object);
			break;
		case "pKreacher":
			DoButtonEventProcessing_Page_5(object);
			break;
		case "pWinky":
			DoButtonEventProcessing_Page_6(object);
			break;
	}
}

function DoSliderEventProcessing(data) {
	var logger = log("NSPanel_Handler_Slider_Events");
	var object;
	try {
		object = JSON.parse(data);
	} catch (e) {
		logger.warn("slider event ignored, invalid JSON: " + data);
		return;
	}
	if (object === null || object.component !== "Dimmer_Light_Tisch") {
		return;
	}
	var value = object.value;
	// "!(...)" also rejects NaN
	if (typeof value !== "number" || !(value >= 0 && value <= 100)) {
		logger.warn("slider event ignored, invalid value: " + data);
		return;
	}
	items
		.getItem("LivingRoomLightEat_Brightness")
		.sendCommand(Math.round(value).toString());

	// panel ignores slider updates until 2.5s after the last touch -> resend after 3s
	if (SliderResendTimer !== null) {
		clearTimeout(SliderResendTimer);
	}
	SliderResendTimer = setTimeout(function () {
		SliderResendTimer = null;
		Refresh_Page_3_dim();
	}, 3000);
}

function DoButtonEventProcessing_Page_3(object) {
	if (object.event == "pressed") {
		return;
	}
	switch (object.component) {
		case "Power_Light_Tisch":
			ToggleSwitchItem(items.getItem("LivingRoomLightEat_Power"));
			break;
		case "Power_Light_Ecke":
			ToggleSwitchItem(items.getItem("T_PowerPlugTuya03_Power"));
			break;
		case "Power_Light_Couch":
			ToggleSwitchItem(items.getItem("T_PowerPlug6_Power"));
			break;
		case "Power_Light_Wall":
			ToggleSwitchItem(items.getItem("T_WohnzimmerWand_Power"));
			break;
		case "Power_TV_Plug":
			ToggleSwitchItem(items.getItem("T_PowerPlug5_Power"));
			break;
		case "PowerOffAllWohnzimmer":
			items.getItem("T_WohnzimmerWand_Power").sendCommand("OFF");
			items.getItem("T_WohnzimmerWand_Update").sendCommand("100");
			items.getItem("LivingRoomLightEat_Power").sendCommand("OFF");
			items.getItem("T_PowerPlugTuya03_Power").sendCommand("OFF");
			setTimeout(function () {
				items.getItem("T_PowerPlug6_Power").sendCommand("OFF");
			}, 1000);
			setTimeout(function () {
				items.getItem("T_PowerPlug5_Power").sendCommand("OFF");
			}, 1500);
			setTimeout(function () {
				items.getItem("T_PowerPlugTuya01_Power").sendCommand("OFF");
			}, 2000);
			setTimeout(function () {
				items
					.getItem("T_PowerPlugSilvercrest04_Power")
					.sendCommand("OFF");
			}, 2500);
			break;
	}
}

function DoButtonEventProcessing_Page_3_1(object) {
	if (object.event == "pressed") {
		return;
	}
	switch (object.component) {
		case "Power_Light_Kind1":
			ToggleSwitchItem(items.getItem("T_ChildRoomLight1_Power"));
			break;
		case "Power_Light_Kind2":
			ToggleSwitchItem(items.getItem("T_ChildRoomLight2_Power"));
			break;
		case "Power_Light_FlurOG":
			ToggleSwitchItem(items.getItem("Flur_OG_Power"));
			break;
	}
}
function DoButtonEventProcessing_Page_3_2(object) {
	if (object.event == "pressed") {
		return;
	}
	switch (object.component) {
		case "Power_Light_Hobbyraum":
			ToggleSwitchItem(items.getItem("HobbyRoomLightPanel_Power"));
			break;
		case "Power_Light_HobbyraumLED":
			ToggleSwitchItem(items.getItem("HobbyRoomLightLed_Power"));
			break;
		case "Power_Light_FlurKG":
			ToggleSwitchItem(items.getItem("Flur_KG_Power"));
			break;
	}
}

function DoButtonEventProcessing_Page_5(object) {
	if (object.event == "pressed") {
		return;
	}
	var cmd = "";
	switch (object.component) {
		case "Kreacher_Clean_Alles":
			items
				.getItem("Kreacher_Actions_ControlVacuum")
				.sendCommand("vacuum");
			break;
		case "Kreacher_Clean_Flur":
			//items.getItem("RoborockS5_VacuumRoomroom").sendCommand("19"); //start ab 16
			items
				.getItem("Kreacher_Actions_ExecuteCommand")
				.sendCommand("app_segment_clean [16]");
			break;
		case "Kreacher_Clean_Pause":
			if (
				items
					.getItem("Kreacher_Actions_ControlVacuum")
					.state.toString() == "pause"
			) {
				items
					.getItem("Kreacher_Actions_ControlVacuum")
					.sendCommand("start_pause");
			} else {
				items
					.getItem("Kreacher_Actions_ControlVacuum")
					.sendCommand("pause");
			}
			break;
		case "Kreacher_Clean_Dock":
			items.getItem("Kreacher_Actions_ControlVacuum").sendCommand("dock");
			break;
	}
}

// Dobby = Dreame
function DoButtonEventProcessing_Page_Dobby(object) {
	if (object.event == "pressed") {
		return;
	}
	var cmdItem = items.getItem("Dobby_Command");
	var modeItem = items.getItem("Dobby_CleaningMode");
	switch (object.component) {
		case "Dobby_Clean_Alles":
			modeItem.sendCommand("Sweeping")
			cmdItem.sendCommand("Start Cleaning");			
			break;
		case "Dobby_Clean_Alles_Wischen":
			modeItem.sendCommand("Sweeping and Mopping")
			cmdItem.sendCommand("Start Cleaning");
			break;	
		case "Dobby_Clean_Pause":
			if (items.getItem("Dobby_State").state.toString().indexOf("PAUSE") >= 0) {
				cmdItem.sendCommand("START");
			} else {
				cmdItem.sendCommand("PAUSE");
			}
			break;
		case "Dobby_Clean_Dock":
			cmdItem.sendCommand("Return to Dock");
			break;
	}
}

function DoButtonEventProcessing_Page_6(object) {
	if (object.event == "pressed") {
		return;
	}

	var cmd = "";
	switch (object.component) {
		case "Winky_Clean_Alles":
			cmd =
				'action{"did":"vacuum-start-sweep","siid":2,"aiid":1,"in":[]}';
			break;
		case "Winky_Clean_Pause":
			cmd =
				'action{"did":"vacuum-stop-sweeping","siid":2,"aiid":2,"in":[]}';
			break;
		case "Winky_Clean_Dock":
			cmd =
				'action{"did":"battery-start-charge","siid":3,"aiid":1,"in":[]}';
			break;
	}
	items.getItem("DreameRobotVacuumMopF9_ExecuteCommand").sendCommand(cmd);
}

function ToggleSwitchItem(item) {
	if (item.state.toString() == "ON") {
		item.sendCommand("OFF");
	} else {
		item.sendCommand("ON");
	}
}

function SendCurrentSolarDataToNSPanel(data) {
	items
		.getItem("T_NSPanel_To")
		.sendCommand(
			StringFormat.format('{"pageId":"1","components":%s}', data),
		);
}

function DoPageRefreshing(page) {
	switch (page) {
		case "2":
			Refresh_Page_2();
			break;
		case "3":
			Refresh_Page_3();
			break;
		case "3.1":
			Refresh_Page_3_1();
			break;
		case "3.2":
			Refresh_Page_3_2();
			break;
		case "3.dim":
			Refresh_Page_3_dim();
			break;
		case "pDobby":
			Refresh_Page_Dobby();
			break;
		case "pKreacher":
			Refresh_Page_Kreacher();
			break;
		case "pWinky":
			Refresh_Page_Winky();
			break;
	}
}

function Refresh_Page_2() {
	var group = items.getItem("WindowsSensor");
	var data = [];
	group.members.forEach((member) => {
		member.groupNames.forEach((itemType) => {
			if (itemType == "TypContact") {
				var pair = [];
				pair.push(member.name);
				pair.push(member.state);
				data.push(pair);
			}
		});
	});
	DoDataProcessingWindowContact(data);
}

function Refresh_Page_3() {
	items
		.getItem("T_NSPanel_To")
		.sendCommand(
			StringFormat.format(
				'{"pageId":"3","components":[["Power_Light_Tisch","%s"],["Power_Light_Ecke","%s"],["Power_Light_Couch","%s"],["Power_Light_Wall","%s"],["Power_TV_Plug","%s"]]}',
				GetItemState("LivingRoomLightEat_Power"),
				GetItemState("T_PowerPlugTuya03_Power"),
				GetItemState("T_PowerPlug6_Power"),
				GetItemState("T_WohnzimmerWand_Power"),
				GetItemState("T_PowerPlug5_Power"),
			),
		);
}
function Refresh_Page_3_1() {
	items
		.getItem("T_NSPanel_To")
		.sendCommand(
			StringFormat.format(
				'{"pageId":"3.1","components":[["Power_Light_Kind1","%s"],["Power_Light_Kind2","%s"],["Power_Light_FlurOG","%s"]]}',
				GetItemState("T_ChildRoomLight1_Power"),
				GetItemState("T_ChildRoomLight2_Power"),
				GetItemState("Flur_OG_Power"),
			),
		);
}
function Refresh_Page_3_2() {
	items
		.getItem("T_NSPanel_To")
		.sendCommand(
			StringFormat.format(
				'{"pageId":"3.2","components":[["Power_Light_Hobbyraum","%s"],["Power_Light_HobbyraumLED","%s"],["Power_Light_FlurKG","%s"]]}',
				GetItemState("HobbyRoomLightPanel_Power"),
				GetItemState("HobbyRoomLightLed_Power"),
				GetItemState("Flur_KG_Power"),
			),
		);
}

// only sends to the panel, never to the light (no loop)
function Refresh_Page_3_dim() {
	var value = Math.round(
		parseFloat(GetItemState("LivingRoomLightEat_Brightness")),
	);
	if (isNaN(value)) {
		return; // NULL or UNDEF
	}
	items
		.getItem("T_NSPanel_To")
		.sendCommand(
			StringFormat.format(
				'{"pageId":"3.dim","components":[["Dimmer_Light_Tisch","%s"]]}',
				value.toString(),
			),
		);
}

// Dobby = Dreame, Status-Werte z.B. CHARGING, SWEEPING, PAUSED, RETURNING, DRYING
function Refresh_Page_Dobby() {
	var stateDobby = items.getItem("Dobby_State").state.toString();
	var s = stateDobby.toUpperCase();
	var stateSymbol = "Pause";
	if (s == "NULL" || s == "UNDEF" || s == "OFFLINE") {
		stateSymbol = "Offline";
	} else if (s.indexOf("RETURN") >= 0) {
		stateSymbol = "Returning";
	} else if (s.indexOf("PAUSE") >= 0 || s.indexOf("IDLE") >= 0) {
		stateSymbol = "Pause";
	} else if (
		s.indexOf("CHARG") >= 0 ||
		s.indexOf("DRY") >= 0 ||
		s.indexOf("WASH") >= 0 ||
		s.indexOf("EMPT") >= 0
	) {
		stateSymbol = "Charging";
	} else if (
		s.indexOf("SWEEP") >= 0 ||
		s.indexOf("MOP") >= 0 ||
		s.indexOf("CLEAN") >= 0
	) {
		stateSymbol = "Cleaning";
	}

	items
		.getItem("T_NSPanel_To")
		.sendCommand(
			StringFormat.format(
				'{"pageId":"pDobby","components":[["Dobby_Status_Text","%s"],["Dobby_Status_Symbol","%s"]]}',
				stateDobby,
				stateSymbol,
			),
		);
}

function Refresh_Page_Kreacher() {
	var stateKreacher = items.getItem("Kreacher_Status_State").state.toString();
	var stateSymbol = stateKreacher;
	if (stateSymbol == "Room Clean") {
		stateSymbol = "Cleaning";
	} else if (stateSymbol == "Idle") {
		stateSymbol = "Pause";
	} else if (stateSymbol == "Paused") {
		stateSymbol = "Pause";
	} else if (stateSymbol == "Returning Dock") {
		stateSymbol = "Returning";
	}

	items
		.getItem("T_NSPanel_To")
		.sendCommand(
			StringFormat.format(
				'{"pageId":"pKreacher","components":[["Kreacher_Status_Text","%s"],["Kreacher_Status_Symbol","%s"]]}',
				stateKreacher,
				stateSymbol,
			),
		);
}
function Refresh_Page_Winky() {
	var stateWinky = items
		.getItem("DreameRobotVacuumMopF9_RobotCleanerStatus")
		.state.toString();
	var stateWinkyString = "";
	switch (stateWinky) {
		case "1":
			stateWinkyString = "Cleaning";
			break;
		case "2":
			stateWinkyString = "Charging";
			break;
		case "3":
			stateWinkyString = "Pause";
			break;
		case "4":
			stateWinkyString = "Blocked";
			break;
		case "6":
			stateWinkyString = "Returning";
			break;
		default:
			stateWinkyString = stateWinky;
			break;
	}
	items
		.getItem("T_NSPanel_To")
		.sendCommand(
			StringFormat.format(
				'{"pageId":"pWinky","components":[["Winky_Status_Text","%s"],["Winky_Status_Symbol","%s"]]}',
				stateWinkyString,
				stateWinkyString,
			),
		);
}

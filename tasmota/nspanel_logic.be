# Sonoff NSPanel Tasmota (Nextion with Flashing) driver | code by peepshow-21
# based on;
# Sonoff NSPanel Tasmota driver v0.47 | code by blakadder and s-hadinger

# Example Flash
# FlashNextion http://ip-address-of-your-homeassistant:8123/local/nspanel.tft
var version_of_this_script = 1

var debug = false

var mqtttopic = "tele/tasmota_C851C0" 
var mqtttopiccmnd = "cmnd/tasmota_C851C0" 
# wenn bei publish_result der subtopic funktionieren sollte kann das hier entfernt werden, 
# ansonsten geht mir auch die info ab wie und ob der TOPIC in einer Globalenvariable versteckt ist, doku ist nichts zu findne.

var componentTypeSys = 0
var componentTypeText = 1
var componentTypeButton = 2
var componentTypeStateButton = 3
var componentTypeIntVar = 4
var componentTypeHotspot = 5
var componentTypeSlider = 6
var componentTypePic = 7
var componentTypeDimmer = 8 # slider whose value is exchanged via mqtt (popupLight.hBrightness / hTempSlider)


var actionUsebackNav = 1 # for popup pages
var actionShowPopup = 2
var actionShowPage = 3
var actionRaiseEvent = 4


var indexPageName = 0
var indexBackNam = 1
var indexComponents = 2
var indexSysComponents = 3

var sysComponentStore = {}

# autoexec.be config - will be loaded before in widget.be
#var widget = ""

var isSleeping = 0
var _currentPageId = "-1"
var idleCount = 0

def dlog(message)
    if debug 
        print(message)
    end
end

var hasPageLock = false

def reset_page_lock()
    hasPageLock=false
end

class Nextion : Driver

    static header = bytes('55BB')

    static flash_block_size = 4096

    var flash_mode
	var flash_start_millis
    var flash_size
    var flash_written
    var flash_buff
    var flash_offset
    var awaiting_offset
    var tcp
    var ser
    var last_per
	var url
    var rx_rest             # incomplete slider message, completed with the next serial read
    var slider_event        # slider event waiting to be published
    var slider_published    # millis of the last published slider event
    var slider_touched      # millis of the last slider movement on the panel
 

    def set_power()
        import string
        if (self.flash_mode==1)
            return
        end
        var ps = tasmota.get_power()  
        for i:0..1
          if ps[i] == true
            self.sendnx(string.format("pic %d,290,buttonOnPicId",i*240))
          else 
            self.sendnx(string.format("pic %d,290,buttonOffPicId",i*240))
          end
        end     
    end  

    def split_55(b)
      var ret = []
      var s = size(b)   
      var i = s-2   # start from last-1
      while i > 0
        if b[i] == 0x55 && b[i+1] == 0xBB           
          ret.push(b[i..s-1]) # push last msg to list
          b = b[(0..i-1)]   # write the rest back to b
        end
        i -= 1
      end
      ret.push(b)
      return ret
    end

    def crc16(data, poly)
      if !poly  poly = 0xA001 end
      # CRC-16 MODBUS HASHING ALGORITHM
      var crc = 0xFFFF
      for i:0..size(data)-1
        crc = crc ^ data[i]
        for j:0..7
          if crc & 1
            crc = (crc >> 1) ^ poly
          else
            crc = crc >> 1
          end
        end
      end
      return crc
    end

	# encode using custom protocol 55 BB [payload length] [payload length] [payload] [crc] [crc]
    def encode(payload)
      var b = bytes()
      b += self.header
      b.add(size(payload), 2)   # add size as 2 bytes, little endian
      b += bytes().fromstring(payload)
      var msg_crc = self.crc16(b)
      b.add(msg_crc, 2)       # crc 2 bytes, little endian
      return b
    end

    def encodenx(payload)
        var b = bytes().fromstring(payload)
        b += bytes('FFFFFF')
        return b
    end

    def sendnx(payload)
        import string        
        dlog("sendnx:"+ payload)
        var payload_bin = self.encodenx(payload)
        self.ser.write(payload_bin)
        log(string.format("NXP: Nextion command sent = %s",str(payload_bin)), 3)       
    end



    def sendnxMulti(payloadArray)
        import string
        var payload_bin = bytes()
        for payload:payloadArray.iter()
            payload_bin += self.encodenx(payload)
        end
        self.ser.write(payload_bin)
        log(string.format("NXP: Nextion command sent = %s",str(payload_bin)), 3)       
    end

    def send(payload)
        var payload_bin = self.encode(payload)
        if self.flash_mode==1
            log("NXP: skipped command becuase still flashing", 3)
        else 
            self.ser.write(payload_bin)
            log("NXP: payload sent = " + str(payload_bin), 3)
        end
    end

    def write_to_nextion(b)
        self.ser.write(b)
    end

    def screeninit()
        log("NXP: Screen Initialized")
		#self.sendnx("recmod=1")		
    end

    def write_block()        
        import string
        log("FLH: Read block",3)
        while size(self.flash_buff)<self.flash_block_size && self.tcp.connected()
            if self.tcp.available()>0
                self.flash_buff += self.tcp.readbytes()
            else
                tasmota.delay(50)
                log("FLH: Wait for available...",3)
            end
        end
        log("FLH: Buff size "+str(size(self.flash_buff)),3)
        var to_write
        if size(self.flash_buff)>self.flash_block_size
            to_write = self.flash_buff[0..self.flash_block_size-1]
            self.flash_buff = self.flash_buff[self.flash_block_size..]
        else
            to_write = self.flash_buff
            self.flash_buff = bytes()
        end
        log("FLH: Writing "+str(size(to_write)),3)
        var per = (self.flash_written*100)/self.flash_size
        if (self.last_per!=per) 
            self.last_per = per
            tasmota.publish_result(string.format("{\"Flashing\":{\"complete\": %d, \"time_elapsed\": %d}}",per , (tasmota.millis()-self.flash_start_millis)/1000), "RESULT") 
        end
        if size(to_write)>0
            self.flash_written += size(to_write)
            self.ser.write(to_write)
        end
        log("FLH: Total "+str(self.flash_written),3)
        if (self.flash_written==self.flash_size)
            log("FLH: Flashing complete - Time elapsed: %d", (tasmota.millis()-self.flash_start_millis)/1000)
            self.flash_mode = 0
			self.ser = nil
			tasmota.gc()
			self.ser = serial(17, 16, 115200, serial.SERIAL_8N1)
        end

    end
    
    def change_page(pageId)    
        if (self.flash_mode==1)
            return
        end
        if(pageId == _currentPageId)
            return
        end
        if(!(widget.contains(pageId)))
            return
        end
        import string         
        dlog("change_page to " + str(pageId))
        _currentPageId = pageId
        self.slider_touched = nil # a freshly loaded page always needs the slider value
        var pageToNav = widget[pageId][0] 
     
        self.sendnx(string.format("page %s",pageToNav))
        self.init_current_page()
        print("do_defined_work_4")
        tasmota.publish(mqtttopic + "/PAGEEVENT",string.format("{\"pageId\":\"%s\"}",pageId))  
    end

    def init_current_page()
        import string                 
        dlog("prepare_page:" + _currentPageId)
        for comp:widget[_currentPageId] [indexComponents]         
            var isVisible = "0"
            if comp[3] != "" 
                isVisible = comp[3]
            end           
          
            self.update_component_value(comp[1],comp[4])
            #Update update_component_value because if text component defined a symbol            
            self.write_visibilty_to_component(comp[2],comp[1],isVisible)  
            
        end
        for compsys:widget[_currentPageId][indexSysComponents]  
            if sysComponentStore.contains(compsys[1]) 
                self.write_value_to_component(compsys[2],compsys[1],sysComponentStore[compsys[1]] )
            end
        end    
        self.set_power()
    end    
    def write_visibilty_to_component(compType,compName,isVisible)    
        import string
        if (self.flash_mode==1)
            return
        end
        if compType == componentTypeText                      
            self.sendnx(string.format("vis %s,%s",compName,isVisible))
        elif compType== componentTypeButton                      
            self.sendnx(string.format("vis %s,%s",compName,isVisible))        
        elif compType== componentTypeStateButton                      
            self.sendnx(string.format("vis %s,%s",compName,isVisible))     
        elif compType == componentTypePic            
            self.sendnx(string.format("vis %s,%s",compName,isVisible))            
        elif compType == componentTypeDimmer
            if compName == "hTempSlider"
                # use the pictures of the brightness slider instead of the color temperature ones
                self.sendnx("hTempSlider.pic=5")
                self.sendnx("hTempSlider.pic1=4")
            end
            self.sendnx(string.format("vis %s,%s",compName,isVisible))
        end
    end
    def write_value_based_color_to_component(compName,value,mapping)       
        import string        
        if (self.flash_mode==1)
            return
        end
        if mapping.contains(value)
            self.sendnx(string.format("%s.pco=%s",compName,mapping[value],value)) 
        end
    end
    def write_text_to_component(compType,compName,compText)    
        import string
        if (self.flash_mode==1)
            return
        end
        if compType == componentTypeButton       
            self.sendnx(string.format("%s.txt=\"%s\"",compName,compText))          
        elif compType== componentTypeStateButton           
            self.sendnx(string.format("%s.txt=\"%s\"",compName,compText))           
        elif compType== componentTypeText           
            self.sendnx(string.format("%s.txt=\"%s\"",compName,compText))  
        end
    end

    def write_value_to_component(compType,compName,compValue)     
        import string
        if (self.flash_mode==1)
            return
        end
        if compType == componentTypeText       
            self.sendnx(string.format("%s.txt=\"%s\"",compName,compValue))          
        elif compType== componentTypeStateButton           
            self.sendnx(string.format("%s.val=\"%s\"",compName,compValue))            
        elif compType== componentTypeIntVar  
            self.sendnx(string.format("%s.val=%s",compName,compValue)   )                  
        elif compType == componentTypePic                        
            self.sendnx(string.format("%s.pic=%s",compName,compValue)   )
        elif compType == componentTypeDimmer
            # do not move the slider while it is being used on the panel
            if self.slider_touched == nil || tasmota.millis() - self.slider_touched > 2500
                self.sendnx(string.format("%s.val=%d",compName,int(real(compValue))))
            end
        end
    end


    def handle_nextion_events(componentId,eventType)     
        import string    
        dlog("handle_nextion_events")        
        for comps:widget[_currentPageId][indexComponents]    
            if comps[0] == componentId
                dlog(comps[4])
                if comps[2] == componentTypeButton || comps[2] == componentTypeHotspot || comps[2] == componentTypeSys                   
                    var action = comps[5]
                    print(string.format("do action:%s",action))
                    if action == actionShowPage
                        self.change_page(comps[4])
                    elif action == actionShowPopup
                        dlog("page:" +_currentPageId)                       
                        widget[comps[4]].setitem(indexBackNam,_currentPageId)
                        self.change_page(comps[4])
                    elif action == actionUsebackNav
                        self.change_page(widget[_currentPageId][indexBackNam])
                    elif action == actionRaiseEvent
                        tasmota.publish(mqtttopic +"/BUTTONEVENT",string.format("{\"pageId\":\"%s\", \"component\":\"%s\",\"event\":\"%s\"}",_currentPageId,comps[6],eventType))              
                    end    
                end
                break
            end
        end               
         
    end
        
    # popupLight sends 55 BB [length] [length] event,buttonPress2,[entn],[slider],[value] [crc] [crc]
    # [slider] is brightnessSlider (hBrightness, bottom) or colorTempSlider (hTempSlider, middle of the display)
    # msg_list is sorted from newest to oldest, only the newest value is of interest
    def handle_slider_messages(msg_list)
        import string
        for i:0..size(msg_list)-1
            var msg = msg_list[i]
            if size(msg) >= 4 && msg[0] == 0x55 && msg[1] == 0xBB && msg[2] > 3
                var length = msg.get(2,2)
                if size(msg) < length + 6
                    if i == 0 && length <= 100
                        self.rx_rest = msg
                    end
                else
                    var parts = string.split(msg[4..length+3].asstring(),",")
                    if size(parts) == 5 && parts[3] == "brightnessSlider"
                        self.set_slider_value("hBrightness",int(parts[4]))
                        return
                    elif size(parts) == 5 && parts[3] == "colorTempSlider"
                        self.set_slider_value("hTempSlider",int(parts[4]))
                        return
                    end
                end
            end
        end
    end

    def set_slider_value(name,value)
        import string
        if isSleeping != 0
            return
        end
        for comps:widget[_currentPageId][indexComponents]
            if comps[1] == name && comps[2] == componentTypeDimmer
                comps.setitem(4,str(value))
                self.slider_touched = tasmota.millis()
                self.slider_event = string.format("{\"pageId\":\"%s\", \"component\":\"%s\",\"value\":%d}",_currentPageId,comps[6],value)
                return
            end
        end
    end

    # the slider fires on every movement, publish at most every 300ms, the last value is always published
    def publish_slider_event()
        if self.slider_event == nil
            return
        end
        if self.slider_published == nil || tasmota.millis() - self.slider_published >= 300
            self.slider_published = tasmota.millis()
            tasmota.publish(mqtttopic + "/SLIDEREVENT",self.slider_event)
            self.slider_event = nil
        end
    end

    def update_component_mqtt(pageId,name,value)     
        dlog("update_component_mqtt" + pageId + ";" + name + ";" + value)                    
        for comps:widget[pageId][indexComponents]   
            if comps[6] != "" #mqttMappin
                if comps[6] == name     
                    if comps[7] != ""
                        if comps[7].contains(value)
                            dlog("replace value " + value +" with " + comps[7][value])
                            value = comps[7][value]
                        end
                    end                                  
                    if _currentPageId == pageId
                        self.update_component_value(comps[1],value)      
                    else
                        comps.setitem(4,value)
                    end
                end
            end
        end 
    end
    #used driver internally
    def update_component_value(name,value)  
        dlog("update_component_value")                     
        for comps:widget[_currentPageId][indexComponents]   
            if comps[1] == name
                comps.setitem(4,value)          
                if comps[9] != ""
                    self.write_value_based_color_to_component(name,value,comps[9])
                end   
                if !(comps[2] == componentTypeText && comps[10] != "" )
                    self.write_value_to_component(comps[2],name,value)  
                end
                if comps[10] != "" # valueBasedText
                    if comps[10].contains(comps[4])
                        self.write_text_to_component(comps[2],comps[1],comps[10][comps[4]])  
                    end
                elif comps[8] != ""
                    self.write_text_to_component(comps[2],comps[1],comps[8])  
                end             
            end
        end 
    end

    def change_syscomponent_visibility(name,value) 
        dlog("change_syscomponent_visibility")                       
        for comps:widget[_currentPageId][indexSysComponents]   
            if comps[1] == name
                self.write_visibilty_to_component(comps[2],comps[1],value)             
            end
        end 
    end

    def update_syscomponent(name,value)      
        dlog("update_syscomponent:" +name + ";" + value)                 
        for comps:widget[_currentPageId][indexSysComponents]         
            if comps[1] == name
                self.write_value_to_component(comps[2],comps[1],value)             
            end
        end 
        dlog("update_syscomponent_end")
        if sysComponentStore.contains(name)
            sysComponentStore[name] = value
        else
            sysComponentStore.insert(name,value)            
        end
    end

    
    def show_notify_page()
        self.set_display_wakeup()
        if _currentPageId == "p1"
            self.init_current_page()
        else
            widget["p1"].setitem(indexBackNam,_currentPageId)
            self.change_page("p1")
        end
    end

    def replace_text(text,search,replacement)
        import string
        var parts = string.split(text,search)
        var result = ""
        var i = 0
        while i < size(parts)
            if i > 0
                result += replacement
            end
            result += parts[i]
            i += 1
        end
        return result
    end

    # returns the text escaped for a nextion string, a line break is \r on the display
    def get_notify_text(payload_json,name)
        if !payload_json.contains(name)
            return ""
        end
        var text = str(payload_json[name])
        text = self.replace_text(text,"\\","\\\\")
        text = self.replace_text(text,"\"","\\\"")
        text = self.replace_text(text,"\r","")
        text = self.replace_text(text,"\n","\\r")
        return text
    end

    def handle_mqtt_command(cmd, payload_json)
        dlog("handle_mqtt_command")
        var retVal = false
        if cmd == "UpdateContent" 
            idleCount=0             
            for comp : payload_json["components"]                         
                self.update_component_mqtt(payload_json["pageId"],comp[0],comp[1])  
            end  
            retVal = true   
        elif cmd == "NotifyMessage"
            self.update_component_mqtt("p1","tHeading",self.get_notify_text(payload_json,"header"))
            self.update_component_mqtt("p1","tText",self.get_notify_text(payload_json,"message"))
            if isSleeping != 0
                # the display ignores everything except sleep=0 while sleeping and reloads its page afterwards
                self.sendnx("sleep=0")
                tasmota.set_timer(300, /-> self.show_notify_page())
            else
                self.show_notify_page()
            end
            tasmota.cmd("buzzer 5,5,3")
            retVal = true   
        end    
        return retVal  
    end

     
    def set_clock()
        
        import string
        var now = tasmota.rtc()
        var time_raw = now['local']
        var nsp_time = tasmota.time_dump(time_raw)
        var time_payload = string.format("%02d:%02d",nsp_time['hour'],nsp_time['min'])
        self.update_syscomponent("tTime",time_payload)
    end

    def set_wifiStatus()
        
        var wifi = tasmota.wifi()
        var value 
        if wifi.contains("ip")  && wifi["ip"] == ""
            value = 0
        else
            value = wifi["quality"]        
            self.update_component_value("txtIp",wifi["ip"])            
        end
        self.update_syscomponent("vaWifi",str(value))
    end

    def set_no_data()
        
        if _currentPageId == 1 
            if idleCount == 0
                self.change_syscomponent_visibility("txtNoData",0)
                self.update_syscomponent("vaNoData","0")
            elif idleCount == 4
                self.change_syscomponent_visibility("txtNoData",1)
                self.update_syscomponent("vaNoData","1")
            end
            if idleCount<5
                idleCount+=1
            end
        end
    end

    def every_15_s()   
        self.set_no_data()
        self.set_clock()
        self.set_wifiStatus()
    end

    def every_100ms()
        import string
        if self.ser.available() > 0
            var msg = self.ser.read()
            if self.rx_rest != nil
                if self.flash_mode != 1
                    msg = self.rx_rest + msg
                end
                self.rx_rest = nil
            end
            if size(msg) > 0
                log(string.format("NXP: Received Raw = %s",str(msg)), 3)
                if (self.flash_mode==1)
                    var strv = msg[0..-4].asstring()
                    if string.find(strv,"comok 2")>=0
                        log("FLH: Send (High Speed) flash start")
						self.flash_start_millis = tasmota.millis()
                        #self.sendnx(string.format("whmi-wris %d,115200,res0",self.flash_size))
                        self.sendnx(string.format("whmi-wris %d,921600,res0",self.flash_size))
						self.ser = serial(17, 16, 921600, serial.SERIAL_8N1)
                    elif size(msg)==1 && msg[0]==0x08
                        log("FLH: Waiting offset...",3)
                        self.awaiting_offset = 1
                    elif size(msg)==4 && self.awaiting_offset==1
                        self.awaiting_offset = 0
                        self.flash_offset = msg.get(0,4)
                        log("FLH: Flash offset marker "+str(self.flash_offset),3)
						if self.flash_offset != 0
							self.open_url_at(self.url, self.flash_offset)
							self.flash_written = self.flash_offset
						end
                        self.write_block()
                    elif size(msg)==1 && msg[0]==0x05
                        self.write_block()
                    else
                        log("FLH: Something has gone wrong flashing display firmware ["+str(msg)+"]",2)
                    end
                else
                    var msg_list = self.split_55(msg)
                    self.handle_slider_messages(msg_list)
                    for i:0..size(msg_list)-1
                        msg = msg_list[i]
                        if size(msg) > 0
                            if msg == bytes('000000FFFFFF88FFFFFF')
                                self.screeninit()
                            elif msg[0] == 0x65  # touchPressEventCmd
                                print("serial touch event" +str(msg[0])+" "+str(msg[1])+" "+str(msg[2])+" "+str(msg[3]))
                                var pageNextionId  
                                var compNextionId
                              
                                pageNextionId = str(msg[1])
                                compNextionId = str(msg[2])
                              
                                if isSleeping == 0
                                    if hasPageLock == false
                                        if msg[3] == 0x01                              
                                            self.handle_nextion_events(compNextionId,"pressed") 
                                        else 
                                            self.handle_nextion_events(compNextionId,"released") 
                                        end
                                    end
                                else
                                    if msg[3] == 0x00 # button released                                     
                                        self.set_display_wakeup()                                        
                                     end 
                                end 
                            elif(msg[0] == 0x68)    
                                self.set_display_wakeup()
                                self.init_current_page()
                            elif (msg[0] == 0x55 && msg[1] == 0xbb)  #CustomCommand                           
                                if msg[2] == 0x02  # wakup
                                    self.set_display_wakeup()
                                elif msg[2] == 0x01 # sleep
                                    self.set_display_sleep()
                                elif msg[2] == 0x03 # Swipe
                                    if isSleeping == 0
                                        hasPageLock = true                                     
                                        tasmota.set_timer(500, reset_page_lock)
                                        var swipe = msg[5..-3].asstring()
                                        dlog(string.format("got swipe command -%s-",swipe))
                                        self.handle_nextion_events(swipe,"released") 
                                    else
                                        self.set_display_wakeup()
                                    end 
                                end    
                            elif msg[0]==0x07 && size(msg)==1 # BELL/Buzzer
                                tasmota.cmd("buzzer 1,1")                           
                            end
                        end       
                    end
                end
            end
        end
        self.publish_slider_event()
    end      
    
    def set_display_sleep()
        import string
        isSleeping = 1
        self.sendnx("sleep=1")
        tasmota.publish(mqtttopic + "/DISPLAYEVENT",string.format("{\"pageId\":\"%s\", \"event\":\"sleep\"}",_currentPageId))
    end
    def set_display_wakeup()
        import string
        self.sendnx("sleepValue=0")
        self.sendnx("dim=dimValueNormal")
        isSleeping = 0 
        tasmota.publish(mqtttopic + "/DISPLAYEVENT",string.format("{\"pageId\":\"%s\", \"event\":\"wakeup\"}",_currentPageId))
    end

    def begin_nextion_flash()
        self.flash_written = 0
        self.awaiting_offset = 0
        self.flash_offset = 0
        self.sendnx('DRAKJHSUYDGBNCJHGJKSHBDN')
        self.sendnx('recmod=0')
        self.sendnx('recmod=0')
        self.flash_mode = 1
        self.sendnx("connect")        
    end
    
    def open_url_at(url, pos)
		self.url = url
        import string
        var host
        var port
        var s1 = string.split(url,7)[1]
        var i = string.find(s1,":")
        var sa
        if i<0
            port = 80
            i = string.find(s1,"/")
            sa = string.split(s1,i)
            host = sa[0]
        else
            sa = string.split(s1,i)
            host = sa[0]
            s1 = string.split(sa[1],1)[1]
            i = string.find(s1,"/")
            sa = string.split(s1,i)
            port = int(sa[0])
        end
        var get = sa[1]
        log(string.format("FLH: host: %s, port: %s, get: %s",host,port,get))
        self.tcp = tcpclient()
        self.tcp.connect(host,port)
        log("FLH: Connected:"+str(self.tcp.connected()),3)
        var get_req = "GET "+get+" HTTP/1.0\r\n"
		get_req += string.format("Range: bytes=%d-\r\n", pos)
		get_req += string.format("HOST: %s:%s\r\n\r\n",host,port)
        self.tcp.write(get_req)
        var a = self.tcp.available()
        i = 1
        while a==0 && i<5
          tasmota.delay(100*i)
          tasmota.yield() 
          i += 1
          log("FLH: Retry "+str(i),3)
          a = self.tcp.available()
        end
        if a==0
            log("FLH: Nothing available to read!",3)
            return
        end
        var b = self.tcp.readbytes()
        i = 0
        var end_headers = false;
        var headers
        while i<size(b) && headers==nil
            if b[i..(i+3)]==bytes().fromstring("\r\n\r\n") 
                headers = b[0..(i+3)].asstring()
                self.flash_buff = b[(i+4)..]
            else
                i += 1
            end
        end
        #print(headers)
		# check http respose for code 200/206
        if string.find(headers,"200 OK")>0 || string.find(headers,"206 Partial Content")>0
            log("FLH: HTTP Respose is 200 OK or 206 Partial Content",3)
		else
            log("FLH: HTTP Respose is not 200 OK or 206 Partial Content",3)
			print(headers)
			return -1
        end
		# only set flash size if pos is zero
		if pos == 0
			# check http respose for content-length
			var tag = "Content-Length: "
			i = string.find(headers,tag)
			if (i>0) 
				var i2 = string.find(headers,"\r\n",i)
				var s = headers[i+size(tag)..i2-1]
				self.flash_size=int(s)
			end
			log("FLH: Flash file size: "+str(self.flash_size),3)
		end

    end

    def flash_nextion(url)
        self.flash_size = 0
        var res = self.open_url_at(url, 0)
		if res != -1
			self.begin_nextion_flash()
		end
    end

    def init()
        import string
        log("NXP: Initializing Driver")
        self.ser = serial(17, 16, 115200, serial.SERIAL_8N1)
        self.flash_mode = 0
        self.sendnx("thup=1")
        tasmota.add_cron("*/15 * * * * *", /-> self.every_15_s(), "every_15_s")
        self.change_page("1")     
        tasmota.publish(mqtttopic + "/DISPLAYEVENT",string.format("{\"pageId\":\"%s\", \"event\":\"wakeup\"}",_currentPageId))
    end

end


def get_current_version(cmd, idx, payload, payload_json)
	import string

	var jm = string.format("{\"nlui_driver_version\":\"%s\"}", version_of_this_script)
	tasmota.publish_result(jm, "RESULT")
end




def update_driver(cmd, idx, payload, payload_json,filename)
	def task()
		import string
		var cl = webclient()
		cl.begin(payload)
		var r = cl.GET()
		if r == 200
			print("Sucessfully downloaded  berry driver from" )
		else
			print("Error while downloading berry driver from" )
		end
		r = cl.write_file(filename)
		if r < 0
			print("Error while writeing file " )
		else
			print("Sucessfully written file " )
			var s = load(filename)
			if s == true
				var jm = string.format("{\"%s_update\":\"%s\"}", filename,"succeeded")
				tasmota.publish_result(jm, "RESULT")
			else 
				var jm = string.format("{\"%s_update\":\"%s\"}",filename, "failed")
				tasmota.publish_result(jm, "RESULT")
			end
			
		end
	end
	tasmota.set_timer(0,task)
	tasmota.resp_cmnd_done()
end

def update_berry_driver(cmd, idx, payload, payload_json)
    update_driver(cmd, idx, payload, payload_json,"nspanel_logic.be")
end
def update_widget_json(cmd, idx, payload, payload_json)
    update_driver(cmd, idx, payload, payload_json,"widget.json")
end

var nextion = Nextion()

def flash_nextion(cmd, idx, payload, payload_json)
    def task()
        nextion.flash_nextion(payload)
    end
    tasmota.set_timer(0,task)
    tasmota.resp_cmnd_done()
end

def send_cmd(cmd, idx, payload, payload_json)
    if (nextion.flash_mode==1)
        return
    end
    nextion.sendnx(payload)
    tasmota.resp_cmnd_done()
end


def mqtt_content_update(cmd, idx, payload_json, payload_binary)
    import json
    var payload = json.load(payload_json)
    if payload == nil
        return false
    else
        nextion.handle_mqtt_command("UpdateContent", payload)
    end
    return true
end

def mqtt_notify_message(cmd, idx, payload_json, payload_binary)
    import json
    var payload = json.load(payload_json)
    if payload == nil
        return false
    else
       nextion.handle_mqtt_command("NotifyMessage", payload)
    end
    return true
end 



log("add mqtt handler to GetDriverVersion")
tasmota.add_cmd('GetDriverVersion', get_current_version)
log("add mqtt handler to UpdateDriverVersion")
tasmota.add_cmd('UpdateDriverVersion', update_berry_driver)
log("add mqtt handler to UpdateWidgetJson")
tasmota.add_cmd('UpdateWidgetVersion', update_widget_json)

log("add mqtt handler to Nextion")
tasmota.add_cmd('Nextion', send_cmd)
log("add mqtt handler to FlashNextion")
tasmota.add_cmd('FlashNextion', flash_nextion)


import mqtt
#to avoid mqtt response message , mqtt.subscribe is used instead of add_cmd
log("add mqtt handler to UpdateContent")
mqtt.subscribe(mqtttopiccmnd + "/UpdateContent",mqtt_content_update)
mqtt.subscribe(mqtttopiccmnd + "/NotifyMessage",mqtt_notify_message)

log("add rule handler to power1#state")
tasmota.add_rule("power1#state", /-> nextion.set_power())
log("add rule handler to power2#state")
tasmota.add_rule("power2#state", /-> nextion.set_power())

tasmota.add_driver(nextion) 
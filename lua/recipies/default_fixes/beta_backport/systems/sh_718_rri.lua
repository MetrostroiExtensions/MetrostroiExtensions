--------------------------------------------------------------------------------
-- RRI announcer and announcer-related code for 81-70*/81-71* trains
--------------------------------------------------------------------------------
-- Copyright (C) 2013-2018 Metrostroi Team & FoxWorks Aerospace s.r.o.
-- Contains proprietary code. See license.txt for additional information.
--------------------------------------------------------------------------------
MEL.DefineRecipe("718_rri", "gmod_subway_81-718")

local function applies(sys)
    local class = sys.Train:GetClass()
    return class == "gmod_subway_81-718" or class == "gmod_subway_81-717_mvm"
end

local patch = {}
function RECIPE:InjectSystem()
    if Metrostroi.Version > 1537278077 then return end
    for method, fn in pairs(patch) do
        MEL.OverrideSystemFunction("81_71_RRI", method, fn, applies)
    end
end

if Metrostroi.Version > 1537278077 then return end
if CLIENT then
    function patch:Draw(Train)
        local line = Train:GetNW2Int("RRI:Line",-1)
        local rriL = self.CurrentTable and self.CurrentTable[line]

        if not rriL then
            draw.DrawText("No cassete","Metrostroi_Arial13",10,0,Color(255,100,50))
            return
        end
        local firststation = rriL[Train:GetNW2Int("RRI:FirstStation",-1)]
        local laststation = rriL[Train:GetNW2Int("RRI:LastStation",-1)]
        local currstation = rriL[Train:GetNW2Int("RRI:Station",-1)]
        local arrived = Train:GetNW2Bool("RRI:Arrived")

        local selected = Train:GetNW2Int("RRI:Selected",0)
        draw.SimpleText("▪","Metrostroi_Arial20",5,5+selected*10,Color(100,200,50),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        draw.SimpleText(Format("Ln [%d] %s %s",line,rriL.NameEn or rriL.Name,rriL.Loop and "Loop" or ""),"Metrostroi_Arial13",10,5,Color(200,100,50),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        if rriL.Loop then
            draw.SimpleText(Format("Path: %s",Train:GetNW2Bool("RRI:Path",false) and "II" or "I"),"Metrostroi_Arial13",10,15,Color(200,100,50),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        elseif firststation then
            draw.SimpleText(Format("FSt[%d] %s",firststation[1],firststation[3] or firststation[2]),"Metrostroi_Arial13",10,15,Color(200,100,50),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        else
            draw.SimpleText("FSt ERR","Metrostroi_Arial13",10,15,Color(200,100,50),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        end
        if Train:GetNW2Int("RRI:LastStation",-1) == 0 then
            draw.SimpleText("LSt[()] Loop","Metrostroi_Arial13",10,25,Color(200,100,50),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        elseif laststation then
            draw.SimpleText(Format("LSt[%d] %s",laststation[1],laststation[3] or laststation[2]),"Metrostroi_Arial13",10,25,Color(200,100,50),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        else
            draw.SimpleText("LSt ERR","Metrostroi_Arial13",10,25,Color(200,100,50),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        end
        if currstation then
            draw.SimpleText(Format("CSt[%d] %s",currstation[1],currstation[3] or currstation[2]),"Metrostroi_Arial13",10,35,Color(200,100,50),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        else
            draw.SimpleText("CSt ERR","Metrostroi_Arial13",10,35,Color(200,100,50),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        end
        draw.SimpleText(arrived and "Depeating" or "Arriving","Metrostroi_Arial13",10,45,Color(200,100,50),TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
        draw.SimpleText("Controls:","Metrostroi_Arial13",60,55,Color(200,100,50),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        draw.SimpleText("▲","Metrostroi_Arial13",30,60,Color(200,100,50),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        draw.SimpleText("▼","Metrostroi_Arial13",30,80,Color(200,100,50),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        draw.SimpleText("◄","Metrostroi_Arial13",20,70,Color(200,100,50),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        draw.SimpleText("►","Metrostroi_Arial13",40,70,Color(200,100,50),TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
        if not Train:GetPackedBool("RRIOn") then
            draw.DrawText("Block is inactive","Metrostroi_Arial13",10,85,Color(255,50,50))
        end
    end
else
    function patch:Play()
        local message
        local tbl = self.CurrentTable[self.Line]
        if not tbl then error(Format("Line %d not found in announcer %d",self.Line,self.Announcer)) end
        local stbl = tbl[self.Station]
        local last = self.LastStation
        local lastst

        local path
        if tbl.Loop then
            path = self.Path
            lastst = not self.Arrived and self.LastStation > 0 and self.Station == last and tbl[last].arrlast
        else
            path = self.FirstStation > self.LastStation
            lastst = not self.Arrived and self.Station == last and tbl[last].arrlast
        end
        path = path and 2 or 1

        if self.Arrived then
            message = stbl.dep[path]
        else
            if lastst then
                message = stbl.arrlast[path]
            else
                message = stbl.arr[path]
            end
        end
        self:AnnQueue{0.5,"click_start","buzz_start",0.6}
        if lastst and not stbl.ignorelast then self:AnnQueue(-1) end
        self:AnnQueue(message)
        --local stbl = self.CurrentTable[self.Train:GetNW2Int("Announcer",1)][self.Line][self.Station]
        if self.LastStation > 0 and not self.Arrived and self.Station ~= last and tbl[last].not_last and (stbl.have_interchange or math.abs(last-self.Station) <= 3) then
            local ltbl = tbl[last]
            if stbl.not_last_c then
                local patt = stbl.not_last_c[path]
                self:AnnQueue(ltbl[patt] or ltbl.not_last)
            else
                self:AnnQueue(ltbl.not_last)
            end
        end
        self:AnnQueue{2,"click_end","buzz_end",0.3}
        --self:UpdateBoards()
    end

    function patch:TriggerInput(name,value)
        if name == "Disable" then
            self.Disable = value>0
            if self.Disable then self:Initialize() end
        end
        if self.Disable or value~=1 then return end
        local rri = self.CurrentTable
        if name == "Down" and self.Selected < 3 then
            self.Selected = self.Selected + 1
            self.Train:SetNW2Int("RRI:Selected",self.Selected)
        end
        if name == "Up" and self.Selected > 0 then
            self.Selected = self.Selected - 1
            self.Train:SetNW2Int("RRI:Selected",self.Selected)
        end
        if name == "Left" or name == "Right" then
            local rriL = rri[self.Line]
            if self.Selected == 0 then
                if name == "Right" then
                    self.Line = self.Line+1
                    if self.Line > #rri then self.Line = 1 end
                end
                if name == "Left" then
                    self.Line = self.Line-1
                    if self.Line < 1 then self.Line = #rri end
                end
                rriL = rri[self.Line]
                if not rriL.Loop then
                    if self.Path then
                        self.FirstStation = #rriL
                        self.LastStation = 1
                    else
                        self.FirstStation = 1
                        self.LastStation = #rriL
                    end
                    self.Station = self.FirstStation
                else
                    self.LastStation = 0
                end

                self.Arrived = true
            end

            if self.Selected == 1 then
                if name == "Right" then
                    if rriL.Loop then
                        self.Path  = not self.Path
                    else
                        repeat
                            self.FirstStation = self.FirstStation + 1
                            if self.FirstStation > #rriL then self.FirstStation = 1 end
                        until (not rriL[self.FirstStation] or rriL[self.FirstStation].arrlast)-- and self.FirstStation ~= self.LastStation
                        end
                end
                if name == "Left" then
                    if rriL.Loop then
                        self.Path  = not self.Path
                    else
                        repeat
                            self.FirstStation = self.FirstStation - 1
                            if self.FirstStation < 1 then self.FirstStation = #rriL end
                        until (not rriL[self.FirstStation] or rriL[self.FirstStation].arrlast)-- and self.FirstStation ~= self.LastStation
                    end
                end

                self.LastStation = (rriL.Loop and 0 or 1) and 0 or #rri[self.Line]+1
                if rriL.Loop then
                    self.LastStation = 0
                else
                    repeat
                        self.LastStation = self.LastStation - 1
                        if self.LastStation < 1 then self.LastStation = #rriL end
                    until (not rriL[self.LastStation] or (rriL[self.LastStation].arrlast and rriL[self.LastStation].arrlast[self.FirstStation > self.LastStation  and 2 or 1]) or rriL.Loop and self.LastStation == 0)
                    if self.FirstStation==self.LastStation then
                        self.LastStation = 0
                        repeat
                            self.LastStation = self.LastStation + 1
                            if self.LastStation > #rriL then self.LastStation = (rriL.Loop and 0 or 1) end
                        until (not rriL[self.LastStation] or (rriL[self.LastStation].arrlast and rriL[self.LastStation].arrlast[self.FirstStation > self.LastStation  and 2 or 1]) or rriL.Loop and self.LastStation == 0) and self.LastStation ~= self.FirstStation
                    end
                end
                if self.FirstStation > 0 then
                    self.Station = self.FirstStation
                else
                    self.Station = 1
                end
            end
            if self.Selected == 2 then
                if name == "Right" then
                    if rriL.Loop then
                        repeat
                            self.LastStation = self.LastStation + 1
                            if self.LastStation > #rriL then self.LastStation = (rriL.Loop and 0 or 1) end
                        until (not rriL[self.LastStation] or (rriL[self.LastStation].arrlast and rriL[self.LastStation].arrlast[self.Path and 2 or 1]) or rriL.Loop and self.LastStation == 0) and self.LastStation ~= self.FirstStation
                    else
                        repeat
                            self.LastStation = self.LastStation + 1
                            if self.LastStation > #rriL then self.LastStation = (rriL.Loop and 0 or 1) end
                        until (not rriL[self.LastStation] or (rriL[self.LastStation].arrlast and rriL[self.LastStation].arrlast[self.FirstStation > self.LastStation and 2 or 1]) or rriL.Loop and self.LastStation == 0) and self.LastStation ~= self.FirstStation
                    end
                end
                if name == "Left" then
                    if rriL.Loop then
                        repeat
                            self.LastStation = self.LastStation - 1
                            if self.LastStation < (rriL.Loop and 0 or 1) then self.LastStation = #rriL end
                        until (not rriL[self.LastStation] or (rriL[self.LastStation].arrlast and rriL[self.LastStation].arrlast[self.Path and 2 or 1]) or rriL.Loop and self.LastStation == 0) and self.LastStation ~= self.FirstStation
                    else
                        repeat
                            self.LastStation = self.LastStation - 1
                            if self.LastStation < (rriL.Loop and 0 or 1) then self.LastStation = #rriL end
                        until (not rriL[self.LastStation] or (rriL[self.LastStation].arrlast and rriL[self.LastStation].arrlast[self.FirstStation > self.LastStation and 2 or 1]) or rriL.Loop and self.LastStation == 0) and self.LastStation ~= self.FirstStation
                    end
                end
                if self.FirstStation > 0 then
                    self.Station = self.FirstStation
                else
                    self.Station = 1
                end
            end
            if self.Selected == 3 then
                if name == "Right" then
                    if rriL.Loop and (self.Arrived or self.Station == self.LastStation) and (self.Path and self.Station == 1 or not self.Path and self.Station == #rriL) then
                        self.Arrived = false
                        self.Station = self.Path and #rriL or 1
                    elseif not rriL.Loop and self.Station == self.LastStation then
                        self.Arrived = true
                        self.Station = self.FirstStation
                    elseif not self.Arrived then
                        self.Arrived = true
                    elseif rriL.Loop then
                        if self.Path then
                            self.Station = self.Station - 1
                        else
                            self.Station = self.Station + 1
                        end
                        self.Arrived = false
                    else
                        if self.FirstStation > self.LastStation then
                            self.Station = self.Station - 1
                        else
                            self.Station = self.Station + 1
                        end
                        self.Arrived = false
                    end
                end
                if name == "Left" then
                    if rriL.Loop and (not self.Arrived) and (not self.Path and self.Station == 1 or self.Path and self.Station == #rriL) then
                        self.Arrived = true
                        self.Station = self.Path and 1 or #rriL
                    elseif not rriL.Loop and self.Station == self.FirstStation then
                        self.Arrived = true
                        self.Station = self.LastStation
                    elseif self.Arrived then
                        self.Arrived = false
                    elseif rriL.Loop then
                        if self.Path then
                            self.Station = self.Station + 1
                        else
                            self.Station = self.Station - 1
                        end
                        self.Arrived = true
                    else
                        if self.FirstStation > self.LastStation then
                            self.Station = self.Station + 1
                        else
                            self.Station = self.Station - 1
                        end
                        self.Arrived = true
                    end
                end
            end
        end
    end

    function patch:Trigger(name,value)
        if self.Power and (name == "R_Program1" or name == "R_Program1H" or name == "SB10" or name == "SB20") and value > 0 then
            if self.LineOut>0 then self:AnnQueue{-2,"buzz_end","click_end",0.5} end
            self:Play()
            local rriL = self.CurrentTable[self.Line]
            if rriL.Loop and self.Arrived and (self.Path and self.Station == 1 or not self.Path and self.Station == #rriL) then
                self.Arrived = false
                self.Station = self.Path and #rriL or 1
            elseif not rriL.Loop and self.Station == self.LastStation then
                self.Arrived = true
                self.Station = self.FirstStation
            elseif not self.Arrived then
                self.Arrived = true
            else
                if self.FirstStation == -1 then
                    self.Station = self.Station + (self.Path and -1 or 1)
                elseif self.FirstStation > self.LastStation then
                    self.Station = self.Station - 1
                else
                    self.Station = self.Station + 1
                end
                self.Arrived = false
            end
        end
    end

    function patch:Think()
        if self.Disable then return end
        local Train = self.Train
        local VV = Train.RRI_VV
        self.Power = VV.Power > 0
        if not self.Power and self.LineOut>0 then self:AnnQueue{-2,"buzz_end","click_end"} end

        for k,v in pairs(self.TriggerNames) do
            if Train[v] and Train[v].Value ~= self.Triggers[v] then
                self:Trigger(v,Train[v].Value)
                self.Triggers[v] = Train[v].Value
            end
        end
        if self.Announcer ~= self.Train:GetNW2Int("Announcer",-1) then
            self.Announcer = self.Train:GetNW2Int("Announcer",-1)
            if self.AnnTable then
                self.CurrentTable = self.AnnTable[self.Announcer]
            else
                self.CurrentTable = Metrostroi.RRISetup
            end
            if self.CurrentTable and self.CurrentTable[1] then
                self.Line = 1
                if self.CurrentTable[self.Line].Loop then
                    self.FirstStation = -1
                    self.LastStation = 0
                    self.Path = false
                    self.Station = 1
                else
                    self.FirstStation = 1
                    self.LastStation = #self.CurrentTable[self.Line]
                    self.Station = self.FirstStation
                end
            else
                self.Line = -1

                self.FirstStation = -1
                self.LastStation = -1
                self.Station = -1
            end
        end
        Train:SetNW2Int("RRI:Line",self.Line)
        Train:SetNW2Int("RRI:FirstStation",self.FirstStation)
        Train:SetNW2Int("RRI:LastStation",self.LastStation)
        Train:SetNW2Int("RRI:Station",self.Station)
        Train:SetNW2Bool("RRI:Path",self.Path)
        Train:SetNW2Bool("RRI:Arrived",self.Arrived)

        self.LineOut = #Train.Announcer.Schedule>0 and 1 or 0
    end
end

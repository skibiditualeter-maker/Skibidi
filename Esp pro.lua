--[[
    ULTIMATE ESP ENGINE v5 - MODULAR OPTIONS SYSTEM
    Features: Dropdown Sub-Options, Health Bars, 3D Corners, Gradient Health, Animated UI
]]

-- // Executor Environment Wrappers
local CoreGui = game:GetService("CoreGui")
local GuiParent = (gethui and gethui()) or (syn and syn.protect_gui and syn.protect_gui(Instance.new("ScreenGui"))) or CoreGui

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- // Configuration with Sub-Options
local Config = {
    MasterEnabled = true,
    ShowPlayers = true,
    ShowNPCs = true,
    ShowItems = true,
    TeamCheck = true,
    OutlineOnly = false,
    ChamsESP = true,

    -- Modular Feature Options
    BoxMode = "2D Box",           -- Off | 2D Box | 3D Corner Box | Filled Box
    NameMode = "Username",        -- Off | Username | Display Name | Both
    HealthMode = "Bar + Text",    -- Off | Text Only | Bar Only | Bar + Text | Gradient Bar
    DistanceMode = "Studs",       -- Off | Studs | Meters | Feet
    TracerMode = "Bottom Center", -- Off | Bottom Center | Top Center | Mouse Cursor

    -- Colors
    EnemyColor = Color3.fromRGB(255, 50, 50),
    TeamColor = Color3.fromRGB(50, 255, 50),
    NPCColor = Color3.fromRGB(255, 170, 0),
    ItemColor = Color3.fromRGB(0, 170, 255),
    ESPWhite = Color3.fromRGB(255, 255, 255),
    OutlineBlack = Color3.fromRGB(0, 0, 0),
}

-- // Caches
local NPCCache, ItemCache, ActiveESPs, HiddenParts = {}, {}, {}, {}

-- // Helpers
local function Create(Class, Props)
    local Obj = Instance.new(Class)
    for k, v in pairs(Props) do
        if type(k) == "number" then v.Parent = Obj else Obj[k] = v end
    end
    return Obj
end

local function Lerp(a, b, t) return a + (b - a) * t end

-- // Smart Detection & Caching
local function IsItem(obj)
    if not (obj:IsA("Tool") or obj:IsA("Model") or obj:IsA("BasePart")) then return false end
    local parent = obj.Parent
    while parent do
        if Players:GetPlayerFromCharacter(parent) then return false end
        if parent:IsA("Backpack") and parent.Parent and Players:GetPlayerFromCharacter(parent.Parent) then return false end
        parent = parent.Parent
    end
    if obj:IsA("Tool") then return true end
    if obj:IsA("Model") or obj:IsA("BasePart") then
        local name = string.lower(obj.Name)
        for _, kw in ipairs({"ammo","gun","weapon","loot","crate","drop","item","medkit","armor","cash"}) do
            if string.find(name, kw) then return true end
        end
    end
    return false
end

local function IsNPC(model)
    return model:IsA("Model") and model:FindFirstChildOfClass("Humanoid") and not Players:GetPlayerFromCharacter(model)
end

local function SetupCaching()
    workspace.DescendantAdded:Connect(function(o) if IsNPC(o) then NPCCache[o]=true elseif IsItem(o) then ItemCache[o]=true end end)
    workspace.DescendantRemoving:Connect(function(o) NPCCache[o]=nil; ItemCache[o]=nil end)
    for _, o in ipairs(workspace:GetDescendants()) do
        if IsNPC(o) then NPCCache[o]=true elseif IsItem(o) then ItemCache[o]=true end
    end
end

-- // 3D Bounding Box Math
local function GetBoundingBox(char)
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    local cf, size = hrp.CFrame, Vector3.new(4, 6, 2)
    local corners = {}
    for x = -1, 1, 2 do for y = -1, 1, 2 do for z = -1, 1, 2 do
        table.insert(corners, cf * CFrame.new(size.X/2*x, size.Y/2*y, size.Z/2*z))
    end end end
    
    local min2D, max2D = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
    for _, c in ipairs(corners) do
        local p, os = Camera:WorldToViewportPoint(c.Position)
        if not os then return nil end
        min2D = Vector2.new(math.min(min2D.X, p.X), math.min(min2D.Y, p.Y))
        max2D = Vector2.new(math.max(max2D.X, p.X), math.max(max2D.Y, p.Y))
    end
    return min2D, max2D - min2D, (max2D + min2D) / 2
end

-- // OOP ESP Object
local ESPObject = {}
ESPObject.__index = ESPObject

function ESPObject.new(target, typ)
    local self = setmetatable({Target=target, Type=typ, Drawings={}, Chams=nil}, ESPObject)
    local d = self.Drawings
    -- Standard drawings
    d.BoxOut = Drawing.new("Square"); d.BoxOut.Thickness=4; d.BoxOut.Filled=false; d.BoxOut.Color=Config.OutlineBlack
    d.Box = Drawing.new("Square"); d.Box.Thickness=1.5; d.Box.Filled=false; d.Box.Color=Config.ESPWhite
    d.Name = Drawing.new("Text"); d.Name.Center=true; d.Name.Outline=true; d.Name.Size=16; d.Name.Font=Drawing.Fonts.UI; d.Name.Color=Config.ESPWhite
    d.HealthText = Drawing.new("Text"); d.HealthText.Center=true; d.HealthText.Outline=true; d.HealthText.Size=14; d.HealthText.Font=Drawing.Fonts.UI
    d.Distance = Drawing.new("Text"); d.Distance.Center=true; d.Distance.Outline=true; d.Distance.Size=14; d.Distance.Font=Drawing.Fonts.UI; d.Distance.Color=Config.ESPWhite
    d.TracerOut = Drawing.new("Line"); d.TracerOut.Thickness=4; d.TracerOut.Color=Config.OutlineBlack
    d.Tracer = Drawing.new("Line"); d.Tracer.Thickness=1.5; d.Tracer.Color=Config.ESPWhite
    -- Health Bar Drawings
    d.HBarBg = Drawing.new("Square"); d.HBarBg.Filled=true; d.HBarBg.Color=Color3.new(0,0,0); d.HBarBg.Thickness=1
    d.HBarFg = Drawing.new("Square"); d.HBarFg.Filled=true; d.HBarFg.Thickness=1
    -- 3D Corner Lines (8 lines for corner box)
    d.Corners = {}
    for i = 1, 8 do
        d.Corners[i] = Drawing.new("Line")
        d.Corners[i].Thickness = 2
        d.Corners[i].Color = Config.ESPWhite
    end
    return self
end

function ESPObject:GetColor()
    if self.Type=="Item" then return Config.ItemColor end
    if self.Type=="NPC" then return Config.NPCColor end
    if self.Type=="Player" then
        if Config.TeamCheck and self.Target.Team==LocalPlayer.Team then return Config.TeamColor end
        return Config.EnemyColor
    end
    return Config.ESPWhite
end

function ESPObject:UpdateChams(char)
    if not Config.ChamsESP or self.Type=="Item" then
        if self.Chams then self.Chams:Destroy(); self.Chams=nil end; return
    end
    if not self.Chams and char then
        self.Chams = Instance.new("Highlight")
        self.Chams.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        self.Chams.FillTransparency = 0.5; self.Chams.OutlineTransparency = 0
        self.Chams.OutlineColor = Config.ESPWhite; self.Chams.Parent = char
    end
    if self.Chams then self.Chams.FillColor = self:GetColor() end
end

function ESPObject:ApplyOutlineOnly(char)
    if not char then return end
    if Config.OutlineOnly and self.Type~="Item" then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") and HiddenParts[p]==nil then HiddenParts[p]=p.LocalTransparencyModifier; p.LocalTransparencyModifier=1
            elseif p:IsA("Decal") and HiddenParts[p]==nil then HiddenParts[p]=p.Transparency; p.Transparency=1 end
        end
    else
        for p, orig in pairs(HiddenParts) do
            if p and p.Parent then
                if p:IsA("BasePart") then p.LocalTransparencyModifier=orig elseif p:IsA("Decal") then p.Transparency=orig end
            end; HiddenParts[p]=nil
        end
    end
end

function ESPObject:Update()
    if not Config.MasterEnabled then self:Hide(); return end
    local char = self.Type=="Item" and self.Target or (self.Target.Character or self.Target)
    if not char or not char.Parent then self:Destroy(); return end
    local hum = self.Type~="Item" and char:FindFirstChildOfClass("Humanoid") or nil
    if hum and hum.Health<=0 then self:Destroy(); return end

    self:UpdateChams(char); self:ApplyOutlineOnly(char)

    local pivot = char:IsA("BasePart") and char.Position or char:GetPivot().Position
    local dist = (Camera.CFrame.Position - pivot).Magnitude
    local pos, onScreen = Camera:WorldToViewportPoint(pivot)
    if not onScreen then self:Hide(); return end

    local min2D, size2D, center2D
    if self.Type~="Item" then min2D, size2D, center2D = GetBoundingBox(char)
    else min2D=Vector2.new(pos.X-20,pos.Y-20); size2D=Vector2.new(40,40); center2D=Vector2.new(pos.X,pos.Y) end
    if not min2D then self:Hide(); return end

    local d = self.Drawings
    local col = self:GetColor()

    -- === BOX MODES ===
    d.BoxOut.Visible, d.Box.Visible = false, false
    for _, c in ipairs(d.Corners) do c.Visible = false end

    if Config.BoxMode == "2D Box" then
        d.BoxOut.Visible, d.Box.Visible = true, true
        d.BoxOut.Size, d.Box.Size = size2D, size2D
        d.BoxOut.Position, d.Box.Position = min2D, min2D
    elseif Config.BoxMode == "Filled Box" then
        d.Box.Visible = true; d.Box.Filled = true; d.Box.Transparency = 0.7
        d.Box.Size, d.Box.Position = size2D, min2D; d.Box.Color = col
    elseif Config.BoxMode == "3D Corner Box" then
        -- Draw corner brackets instead of full box
        local cs = math.min(size2D.X, size2D.Y) * 0.25 -- corner length
        local positions = {
            {min2D, min2D+Vector2.new(cs,0)}, {min2D, min2D+Vector2.new(0,cs)},
            {min2D+Vector2.new(size2D.X,0), min2D+Vector2.new(size2D.X-cs,0)},
            {min2D+Vector2.new(size2D.X,0), min2D+Vector2.new(size2D.X,cs)},
            {min2D+Vector2.new(0,size2D.Y), min2D+Vector2.new(cs,size2D.Y)},
            {min2D+Vector2.new(0,size2D.Y), min2D+Vector2.new(0,size2D.Y-cs)},
            {min2D+size2D, min2D+size2D-Vector2.new(cs,0)},
            {min2D+size2D, min2D+size2D-Vector2.new(0,cs)},
        }
        for i, pair in ipairs(positions) do
            if d.Corners[i] then
                d.Corners[i].Visible = true; d.Corners[i].From = pair[1]; d.Corners[i].To = pair[2]
                d.Corners[i].Color = col
            end
        end
    end

    -- === NAME MODES ===
    if Config.NameMode ~= "Off" then
        d.Name.Visible = true
        local txt = ""
        if self.Type == "Player" then
            if Config.NameMode == "Username" then txt = self.Target.Name
            elseif Config.NameMode == "Display Name" then txt = self.Target.DisplayName
            elseif Config.NameMode == "Both" then txt = string.format("%s (%s)", self.Target.DisplayName, self.Target.Name)
            end
        else txt = char.Name end
        d.Name.Text = txt; d.Name.Position = Vector2.new(center2D.X, min2D.Y - 20)
    else d.Name.Visible = false end

    -- === HEALTH MODES ===
    d.HealthText.Visible, d.HBarBg.Visible, d.HBarFg.Visible = false, false, false
    if Config.HealthMode ~= "Off" and hum then
        local hpRatio = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
        local barW, barH = size2D.X, 4
        local barPos = Vector2.new(min2D.X, min2D.Y + size2D.Y + 4)

        if Config.HealthMode == "Text Only" then
            d.HealthText.Visible = true
            d.HealthText.Color = Color3.new(1, hpRatio, 0)
            d.HealthText.Text = string.format("%d/%d HP", math.floor(hum.Health), math.floor(hum.MaxHealth))
            d.HealthText.Position = Vector2.new(center2D.X, min2D.Y + size2D.Y + 5)

        elseif Config.HealthMode == "Bar Only" then
            d.HBarBg.Visible, d.HBarFg.Visible = true, true
            d.HBarBg.Size, d.HBarBg.Position = Vector2.new(barW, barH), barPos
            d.HBarFg.Size, d.HBarFg.Position = Vector2.new(barW * hpRatio, barH), barPos
            d.HBarFg.Color = Color3.new(1, hpRatio, 0)

        elseif Config.HealthMode == "Bar + Text" then
            d.HBarBg.Visible, d.HBarFg.Visible, d.HealthText.Visible = true, true, true
            d.HBarBg.Size, d.HBarBg.Position = Vector2.new(barW, barH), barPos
            d.HBarFg.Size, d.HBarFg.Position = Vector2.new(barW * hpRatio, barH), barPos
            d.HBarFg.Color = Color3.new(1, hpRatio, 0)
            d.HealthText.Color = Color3.new(1, hpRatio, 0)
            d.HealthText.Text = string.format("%d/%d", math.floor(hum.Health), math.floor(hum.MaxHealth))
            d.HealthText.Position = Vector2.new(center2D.X, barPos.Y + barH + 2)

        elseif Config.HealthMode == "Gradient Bar" then
            d.HBarBg.Visible, d.HBarFg.Visible = true, true
            d.HBarBg.Size, d.HBarBg.Position = Vector2.new(barW, barH), barPos
            d.HBarFg.Size, d.HBarFg.Position = Vector2.new(barW * hpRatio, barH), barPos
            -- Smooth gradient: Red -> Yellow -> Green
            local r = hpRatio < 0.5 and 1 or 1 - (hpRatio - 0.5) * 2
            local g = hpRatio > 0.5 and 1 or hpRatio * 2
            d.HBarFg.Color = Color3.new(r, g, 0)
        end
    end

    -- === DISTANCE MODES ===
    if Config.DistanceMode ~= "Off" then
        d.Distance.Visible = true
        local val = dist
        local unit = "studs"
        if Config.DistanceMode == "Meters" then val = dist * 0.3048; unit = "m"
        elseif Config.DistanceMode == "Feet" then val = dist * 1.0; unit = "ft" end
        d.Distance.Text = string.format("[%d %s]", math.floor(val), unit)
        local yOffset = (Config.HealthMode ~= "Off" and hum) and 35 or 5
        d.Distance.Position = Vector2.new(center2D.X, min2D.Y + size2D.Y + yOffset)
    else d.Distance.Visible = false end

    -- === TRACER MODES ===
    d.TracerOut.Visible, d.Tracer.Visible = false, false
    if Config.TracerMode ~= "Off" and self.Type ~= "Item" then
        local from
        if Config.TracerMode == "Bottom Center" then from = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y)
        elseif Config.TracerMode == "Top Center" then from = Vector2.new(Camera.ViewportSize.X/2, 0)
        elseif Config.TracerMode == "Mouse Cursor" then from = UserInputService:GetMouseLocation() end
        local to = Vector2.new(center2D.X, min2D.Y + size2D.Y)
        d.TracerOut.Visible, d.Tracer.Visible = true, true
        d.TracerOut.From, d.TracerOut.To = from, to
        d.Tracer.From, d.Tracer.To = from, to
        d.Tracer.Color = col
    end
end

function ESPObject:Hide()
    for _, d in pairs(self.Drawings) do
        if typeof(d) == "table" then for _, l in ipairs(d) do l.Visible=false end
        else d.Visible = false end
    end
end

function ESPObject:Destroy()
    for _, d in pairs(self.Drawings) do
        if typeof(d) == "table" then for _, l in ipairs(d) do l:Remove() end
        else d:Remove() end
    end
    if self.Chams then self.Chams:Destroy() end
    ActiveESPs[self.Target] = nil
end

-- // Render Loop
RunService.RenderStepped:Connect(function()
    for _, esp in pairs(ActiveESPs) do pcall(function() esp:Update() end) end
    if Config.ShowPlayers then for _, p in ipairs(Players:GetPlayers()) do if p~=LocalPlayer and not ActiveESPs[p] then ActiveESPs[p]=ESPObject.new(p,"Player") end end end
    if Config.ShowNPCs then for n,_ in pairs(NPCCache) do if not ActiveESPs[n] then ActiveESPs[n]=ESPObject.new(n,"NPC") end end end
    if Config.ShowItems then for i,_ in pairs(ItemCache) do if not ActiveESPs[i] then ActiveESPs[i]=ESPObject.new(i,"Item") end end end
end)
Players.PlayerRemoving:Connect(function(p) if ActiveESPs[p] then ActiveESPs[p]:Destroy() end end)


-- ==============================================================================
-- // MODULAR UI ENGINE WITH DROPDOWN SUB-OPTIONS
-- ==============================================================================
local function BuildUI()
    local Gui = Create("ScreenGui", {Name="UltimateESP_v5", Parent=GuiParent, ResetOnSpawn=false})
    local Main = Create("Frame", {Size=UDim2.new(0,480,0,500), Position=UDim2.new(0.5,-240,0.5,-250), BackgroundColor3=Color3.fromRGB(15,15,20), BackgroundTransparency=0.08, BorderSizePixel=0, Active=true, Draggable=true, Parent=Gui})
    Create("UICorner",{CornerRadius=UDim.new(0,12),Parent=Main})
    Create("UIStroke",{Color=Color3.fromRGB(255,255,255),Transparency=0.8,Thickness=1.5,Parent=Main})

    -- Header
    local Hdr = Create("Frame",{Size=UDim2.new(1,0,0,45),BackgroundColor3=Color3.fromRGB(25,25,35),Parent=Main})
    Create("UICorner",{CornerRadius=UDim.new(0,12),Parent=Hdr})
    Create("TextLabel",{Size=UDim2.new(1,-50,1,0),Position=UDim2.new(0,15,0,0),BackgroundTransparency=1,Text="⚡ ULTIMATE ESP v5 — MODULAR OPTIONS",Font=Enum.Font.GothamBlack,TextColor3=Color3.fromRGB(255,255,255),TextSize=13,TextXAlignment=Enum.TextXAlignment.Left,Parent=Hdr})

    local Scroll = Create("ScrollingFrame",{Size=UDim2.new(1,-20,1,-65),Position=UDim2.new(0,10,0,55),BackgroundTransparency=1,ScrollBarThickness=2,CanvasSize=UDim2.new(0,0,0,900),Parent=Main})
    Create("UIListLayout",{Padding=UDim.new(0,6),Parent=Scroll})

    -- Dropdown Option Creator
    local function AddDropdownOption(Parent, Label, Options, Default, Callback)
        local Container = Create("Frame",{Size=UDim2.new(1,-5,0,32),BackgroundColor3=Color3.fromRGB(30,30,40),Parent=Parent})
        Create("UICorner",{CornerRadius=UDim.new(0,6),Parent=Container})
        Create("TextLabel",{Size=UDim2.new(0.55,0,1,0),Position=UDim2.new(0,10,0,0),BackgroundTransparency=1,Text=Label,Font=Enum.Font.GothamMedium,TextColor3=Color3.fromRGB(255,255,255),TextSize=12,TextXAlignment=Enum.TextXAlignment.Left,Parent=Container})

        local CurrentVal = Default
        local Selector = Create("TextButton",{Size=UDim2.new(0.38,0,0,24),Position=UDim2.new(1,-145,0.5,-12),BackgroundColor3=Color3.fromRGB(45,45,60),Text=CurrentVal,Font=Enum.Font.GothamBold,TextColor3=Color3.fromRGB(200,200,255),TextSize=11,Parent=Container})
        Create("UICorner",{CornerRadius=UDim.new(0,4),Parent=Selector})

        -- Dropdown Panel (hidden by default)
        local DropPanel = Create("Frame",{Size=UDim2.new(0.38,0,0,0),Position=UDim2.new(1,-145,1,2),BackgroundColor3=Color3.fromRGB(40,40,55),ClipsDescendants=true,Visible=false,Parent=Container})
        Create("UICorner",{CornerRadius=UDim.new(0,4),Parent=DropPanel})
        Create("UIListLayout",{Padding=UDim.new(0,1),Parent=DropPanel})

        local Expanded = false
        for _, opt in ipairs(Options) do
            local OptBtn = Create("TextButton",{Size=UDim2.new(1,0,0,24),BackgroundColor3=Color3.fromRGB(50,50,65),Text=opt,Font=Enum.Font.GothamMedium,TextColor3=Color3.fromRGB(200,200,200),TextSize=11,Parent=DropPanel})
            OptBtn.MouseButton1Click:Connect(function()
                CurrentVal = opt; Selector.Text = opt; Callback(opt)
                Expanded = false
                TweenService:Create(DropPanel, TweenInfo.new(0.2), {Size=UDim2.new(0.38,0,0,0)}):Play()
                task.delay(0.2, function() DropPanel.Visible=false end)
            end)
            OptBtn.MouseEnter:Connect(function() OptBtn.BackgroundColor3=Color3.fromRGB(70,70,90) end)
            OptBtn.MouseLeave:Connect(function() OptBtn.BackgroundColor3=Color3.fromRGB(50,50,65) end)
        end

        Selector.MouseButton1Click:Connect(function()
            Expanded = not Expanded
            if Expanded then
                DropPanel.Visible = true
                TweenService:Create(DropPanel, TweenInfo.new(0.2), {Size=UDim2.new(0.38,0,#Options*25+2,0)}):Play()
            else
                TweenService:Create(DropPanel, TweenInfo.new(0.2), {Size=UDim2.new(0.38,0,0,0)}):Play()
                task.delay(0.2, function() DropPanel.Visible=false end)
            end
        end)
    end

    local function AddToggle(Parent, Name, Default, Callback)
        local Frame = Create("Frame",{Size=UDim2.new(1,-5,0,30),BackgroundColor3=Color3.fromRGB(30,30,40),Parent=Parent})
        Create("UICorner",{CornerRadius=UDim.new(0,6),Parent=Frame})
        Create("TextLabel",{Size=UDim2.new(0.7,0,1,0),Position=UDim2.new(0,10,0,0),BackgroundTransparency=1,Text=Name,Font=Enum.Font.GothamMedium,TextColor3=Color3.fromRGB(255,255,255),TextSize=12,TextXAlignment=Enum.TextXAlignment.Left,Parent=Frame})
        local State = Default
        local SwBg = Create("Frame",{Size=UDim2.new(0,40,0,20),Position=UDim2.new(1,-50,0.5,-10),BackgroundColor3=State and Color3.fromRGB(50,200,50) or Color3.fromRGB(200,50,50),Parent=Frame})
        Create("UICorner",{CornerRadius=UDim.new(1,0),Parent=SwBg})
        local SwCr = Create("Frame",{Size=UDim2.new(0,16,0,16),Position=State and UDim2.new(1,-18,0.5,-8) or UDim2.new(0,2,0.5,-8),BackgroundColor3=Color3.fromRGB(255,255,255),Parent=SwBg})
        Create("UICorner",{CornerRadius=UDim.new(1,0),Parent=SwCr})
        Create("TextButton",{Size=UDim2.new(1,0,1,0),BackgroundTransparency=1,Text="",Parent=Frame}).MouseButton1Click:Connect(function()
            State=not State; SwBg.BackgroundColor3=State and Color3.fromRGB(50,200,50) or Color3.fromRGB(200,50,50)
            TweenService:Create(SwCr,TweenInfo.new(0.2),{Position=State and UDim2.new(1,-18,0.5,-8) or UDim2.new(0,2,0.5,-8)}):Play()
            Callback(State)
        end)
    end

    local function AddSection(Parent, Title)
        local S = Create("Frame",{Size=UDim2.new(1,-5,0,25),BackgroundTransparency=1,Parent=Parent})
        Create("TextLabel",{Size=UDim2.new(1,0,1,0),BackgroundTransparency=1,Text=Title,Font=Enum.Font.GothamBlack,TextColor3=Color3.fromRGB(120,120,255),TextSize=13,TextXAlignment=Enum.TextXAlignment.Left,Parent=S})
    end

    -- Populate UI
    AddSection(Scroll, "TARGETS")
    AddToggle(Scroll, "Master Switch", Config.MasterEnabled, function(v) Config.MasterEnabled=v end)
    AddToggle(Scroll, "Show Players", Config.ShowPlayers, function(v) Config.ShowPlayers=v end)
    AddToggle(Scroll, "Show NPCs", Config.ShowNPCs, function(v) Config.ShowNPCs=v end)
    AddToggle(Scroll, "Show Items", Config.ShowItems, function(v) Config.ShowItems=v end)
    AddToggle(Scroll, "Team Check", Config.TeamCheck, function(v) Config.TeamCheck=v end)

    AddSection(Scroll, "FEATURE MODES")
    AddDropdownOption(Scroll, "Box ESP", {"Off","2D Box","3D Corner Box","Filled Box"}, Config.BoxMode, function(v) Config.BoxMode=v end)
    AddDropdownOption(Scroll, "Name ESP", {"Off","Username","Display Name","Both"}, Config.NameMode, function(v) Config.NameMode=v end)
    AddDropdownOption(Scroll, "Health ESP", {"Off","Text Only","Bar Only","Bar + Text","Gradient Bar"}, Config.HealthMode, function(v) Config.HealthMode=v end)
    AddDropdownOption(Scroll, "Distance", {"Off","Studs","Meters","Feet"}, Config.DistanceMode, function(v) Config.DistanceMode=v end)
    AddDropdownOption(Scroll, "Tracer Origin", {"Off","Bottom Center","Top Center","Mouse Cursor"}, Config.TracerMode, function(v) Config.TracerMode=v end)

    AddSection(Scroll, "ADVANCED")
    AddToggle(Scroll, "Chams (Wallhack)", Config.ChamsESP, function(v) Config.ChamsESP=v end)
    AddToggle(Scroll, "Outline Only Mode", Config.OutlineOnly, function(v) Config.OutlineOnly=v end)

    -- Floating Toggle
    local FB = Create("TextButton",{Size=UDim2.new(0,45,0,45),Position=UDim2.new(0,20,0.5,-22),BackgroundColor3=Color3.fromRGB(20,20,30),Text="⚡",Font=Enum.Font.GothamBlack,TextColor3=Color3.fromRGB(255,255,255),TextSize=22,Parent=Gui})
    Create("UICorner",{CornerRadius=UDim.new(1,0),Parent=FB})
    Create("UIStroke",{Color=Color3.fromRGB(255,255,255),Thickness=2,Parent=FB})
    local Vis=true
    local function ToggleUI() Vis=not Vis; Main.Visible=Vis end
    FB.MouseButton1Click:Connect(ToggleUI)
    UserInputService.InputBegan:Connect(function(i,g) if g then return end; if i.KeyCode==Enum.KeyCode.RightControl then ToggleUI() end end)
end

-- // Boot
SetupCaching()
BuildUI()
print("Ultimate ESP v5 Loaded. Press Right Control to open.")

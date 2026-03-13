-- ================================================================
-- Universal Da Hood  |  v1.7
-- ================================================================
if not game:IsLoaded() then game.Loaded:Wait() end

local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService       = game:GetService("RunService")

local LP        = Players.LocalPlayer
local PlayerGui = LP:WaitForChild("PlayerGui")
local CAM       = workspace.CurrentCamera

pcall(function() PlayerGui.UDH_Main:Destroy() end)
pcall(function() game:GetService("CoreGui").UDH_Main:Destroy() end)

local CFG = {
    AimbotEnabled = false,
    HoldMode      = false,
    TeamCheck     = true,
    WallCheck     = true,
    DeadCheck     = true,
    ToggleKey     = Enum.KeyCode.CapsLock,
    HoldKey       = Enum.KeyCode.E,
    MenuKey       = Enum.KeyCode.RightControl,
    Smoothness    = 50,
    Prediction    = 0,
    FovVisible    = true,
    FovRadius     = 80,
    FovColor      = Color3.fromRGB(148, 0, 211),
    TargetPart    = "HumanoidRootPart",
}

local TARGET_PARTS = {
    { label = "HumanoidRootPart", key = "HumanoidRootPart" },
    { label = "Head",             key = "Head"             },
    { label = "Torso",            key = "Torso"            },
    { label = "UpperTorso",       key = "UpperTorso"       },
    { label = "Left Arm",         key = "Left Arm"         },
    { label = "Right Arm",        key = "Right Arm"        },
    { label = "Left Leg",         key = "Left Leg"         },
    { label = "Right Leg",        key = "Right Leg"        },
}
local targetPartIdx = 1

local aimbotActive  = false
local currentTarget = nil
local lpRoot        = nil
local prevPos   = {}
local prevTime  = {}
local predVel   = {}

LP.CharacterAdded:Connect(function(c)
    task.wait()
    lpRoot = c:FindFirstChild("HumanoidRootPart")
    currentTarget = nil
end)
LP.CharacterRemoving:Connect(function()
    lpRoot = nil; currentTarget = nil
end)
if LP.Character then lpRoot = LP.Character:FindFirstChild("HumanoidRootPart") end

local function isFreeCam()
    return CAM.CameraType == Enum.CameraType.Scriptable
end

local function getTargetPart(p)
    local char = p.Character
    if not char then return nil end
    local partKey = CFG.TargetPart
    if partKey == "HumanoidRootPart" then
        local wsp = workspace:FindFirstChild("Players")
        if wsp then
            local pf = wsp:FindFirstChild(p.Name)
            if pf then
                local hb = pf:FindFirstChild("Hitbox")
                if hb then
                    return hb:FindFirstChild("Middle") or hb:FindFirstChildOfClass("BasePart")
                end
            end
        end
    end
    local part = char:FindFirstChild(partKey)
    if part then return part end
    local fallback = {
        Torso      = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso"),
        UpperTorso = char:FindFirstChild("Torso")      or char:FindFirstChild("UpperTorso"),
        ["Left Arm"]  = char:FindFirstChild("LeftUpperArm")  or char:FindFirstChild("Left Arm"),
        ["Right Arm"] = char:FindFirstChild("RightUpperArm") or char:FindFirstChild("Right Arm"),
        ["Left Leg"]  = char:FindFirstChild("LeftUpperLeg")  or char:FindFirstChild("Left Leg"),
        ["Right Leg"] = char:FindFirstChild("RightUpperLeg") or char:FindFirstChild("Right Leg"),
    }
    if fallback[partKey] then return fallback[partKey] end
    return char:FindFirstChild("HumanoidRootPart")
end

local VEL_ALPHA = 0.6
RunService.Heartbeat:Connect(function()
    for _, p in ipairs(Players:GetPlayers()) do
        if p == LP then continue end
        local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
        if hrp then
            local now = tick()
            local pos = hrp.Position
            if prevPos[p] and prevTime[p] then
                local dt = now - prevTime[p]
                if dt > 0 and dt < 0.2 then
                    local raw = (pos - prevPos[p]) / dt
                    if predVel[p] then
                        predVel[p] = predVel[p] + (raw - predVel[p]) * VEL_ALPHA
                    else
                        predVel[p] = raw
                    end
                end
            end
            prevPos[p]  = pos
            prevTime[p] = now
        else
            predVel[p]  = nil
            prevPos[p]  = nil
            prevTime[p] = nil
        end
    end
end)

local function isDead(p)
    local char = p.Character
    if not char then return true end
    local hum = char:FindFirstChildWhichIsA("Humanoid")
    if not hum or hum.Health <= 0 then return true end
    local be = char:FindFirstChild("BodyEffects")
    if be then
        local ko = be:FindFirstChild("K.O")
        if ko and ko.Value then return true end
    end
    return false
end

local function sameTeam(p)
    return LP.Team ~= nil and p.Team ~= nil and LP.Team == p.Team
end
local function isTeammate(p)
    return CFG.TeamCheck and sameTeam(p)
end

local wspPlayers = workspace:FindFirstChild("Players")
local _wallIgnoreSelf = {}

local function hasWall(part, targetPlayer)
    if not part or not part.Parent then return false end
    local chars = {}
    local myChar = LP.Character
    for _, p in ipairs(Players:GetPlayers()) do
        local c = p.Character
        if c then chars[c] = true end
    end
    _wallIgnoreSelf[1] = myChar or game
    local obscuring = CAM:GetPartsObscuringTarget({part.Position}, _wallIgnoreSelf)
    for _, hit in ipairs(obscuring) do
        if wspPlayers and hit:IsDescendantOf(wspPlayers) then continue end
        local isPlayerPart = false
        for char in pairs(chars) do
            if hit:IsDescendantOf(char) then isPlayerPart = true; break end
        end
        if not isPlayerPart then return true end
    end
    return false
end

local function screenDist(part)
    local sp, vis = CAM:WorldToViewportPoint(part.Position)
    if not vis then return math.huge end
    local mp = UserInputService:GetMouseLocation()
    return math.sqrt((sp.X - mp.X)^2 + (sp.Y - mp.Y)^2)
end

local function getBest()
    local bPart, bDist, bPlayer = nil, math.huge, nil
    for _, p in ipairs(Players:GetPlayers()) do
        if p == LP then continue end
        if isTeammate(p) then continue end
        if CFG.DeadCheck and isDead(p) then continue end
        local part = getTargetPart(p)
        if not part then continue end
        if CFG.WallCheck and hasWall(part, p) then continue end
        local sd = screenDist(part)
        if sd < CFG.FovRadius and sd < bDist then
            bDist = sd; bPart = part; bPlayer = p
        end
    end
    return bPart and {part = bPart, player = bPlayer} or nil
end

local function getPredPos(entry)
    local p    = entry.player
    local part = entry.part
    local base = part.Position
    if CFG.Prediction == 0 then return base end
    local vel = predVel[p]
    if not vel then return base end
    local ping     = math.clamp(LP:GetNetworkPing(), 0.01, 0.3)
    local t        = CFG.Prediction / 100
    local MAX_LEAD = 0.35
    local leadTime = t * t * MAX_LEAD + ping * t * 0.5
    local lead     = Vector3.new(vel.X * leadTime, 0, vel.Z * leadTime)
    return base + lead
end

local function moveMouse(worldPos)
    local sp, vis = CAM:WorldToViewportPoint(worldPos)
    if not vis then return end
    local mp  = UserInputService:GetMouseLocation()
    local a   = math.clamp(1 - (CFG.Smoothness / 100) * 0.97, 0.03, 1)
    local nx  = mp.X + (sp.X - mp.X) * a
    local ny  = mp.Y + (sp.Y - mp.Y) * a
    if mousemoveto then
        mousemoveto(nx, ny)
    elseif mousemoverel then
        mousemoverel(nx - mp.X, ny - mp.Y)
    else
        pcall(function()
            game:GetService("VirtualInputManager"):SendMouseMoveEvent(nx, ny, game)
        end)
    end
end

RunService.Heartbeat:Connect(function()
    local active
    if CFG.HoldMode then
        active = UserInputService:IsKeyDown(CFG.HoldKey)
    else
        active = aimbotActive
    end
    if not active or not CFG.AimbotEnabled or isFreeCam() then
        currentTarget = nil; return
    end
    if currentTarget then
        local p, hb = currentTarget.player, currentTarget.part
        if not p or not p.Parent or not p.Character
            or (CFG.DeadCheck and isDead(p))
            or (CFG.WallCheck and hasWall(hb, p))
        then
            currentTarget = nil
        end
    end
    if not currentTarget then currentTarget = getBest() end
    if currentTarget      then moveMouse(getPredPos(currentTarget)) end
end)

local C = {
    win      = Color3.fromRGB(32,  32,  36),
    panel    = Color3.fromRGB(38,  38,  42),
    hdr      = Color3.fromRGB(28,  28,  32),
    row      = Color3.fromRGB(46,  46,  51),
    rowHov   = Color3.fromRGB(56,  56,  62),
    btn      = Color3.fromRGB(36,  36,  40),
    slBg     = Color3.fromRGB(24,  24,  28),
    bdr      = Color3.fromRGB(62,  62,  68),
    bdrSub   = Color3.fromRGB(48,  48,  54),
    purple   = Color3.fromRGB(148,  0, 211),
    purpleDim= Color3.fromRGB( 90,  0, 130),
    purpleSep= Color3.fromRGB(110,  0, 165),
    green    = Color3.fromRGB( 50, 210,  90),
    red      = Color3.fromRGB(220,  55,  55),
    txtPrim  = Color3.fromRGB(222, 222, 226),
    txtSec   = Color3.fromRGB(155, 155, 162),
    txtDim   = Color3.fromRGB( 90,  90,  96),
    cbOff    = Color3.fromRGB(28,  28,  32),
    cbBdr    = Color3.fromRGB(72,  72,  78),
    black    = Color3.fromRGB( 0,   0,   0),
}
local FONT   = Enum.Font.Arcade
local FS_HDR = 12; local FS_LABEL = 11; local FS_VALUE = 10; local FS_DIM = 9
local ROW_H  = 24; local SL_H = ROW_H + 16; local GAP = 5; local MARGIN = 9

local function cr(r, inst)
    Instance.new("UICorner", inst).CornerRadius = UDim.new(0, r)
end
local function mkFrame(parent, bg, bdrPx, bdrCol)
    local f = Instance.new("Frame", parent)
    f.BackgroundColor3 = bg    or C.row
    f.BorderSizePixel  = bdrPx or 1
    f.BorderColor3     = bdrCol or C.bdr
    return f
end
local function mkTxt(parent, text, color, size, xalign)
    local l = Instance.new("TextLabel", parent)
    l.BackgroundTransparency = 1; l.BorderSizePixel = 0
    l.Text = text; l.TextColor3 = color or C.txtPrim
    l.Font = FONT; l.TextSize = size or FS_LABEL
    l.TextXAlignment = xalign or Enum.TextXAlignment.Left
    l.TextYAlignment = Enum.TextYAlignment.Center
    l.TextStrokeColor3 = C.black; l.TextStrokeTransparency = 0
    return l
end

local function toHex(c)
    return string.format("%02X%02X%02X",
        math.floor(c.R*255+0.5), math.floor(c.G*255+0.5), math.floor(c.B*255+0.5))
end
local function fromHex(s)
    s = s:gsub("#",""):upper()
    if #s ~= 6 then return nil end
    local r,g,b = tonumber(s:sub(1,2),16), tonumber(s:sub(3,4),16), tonumber(s:sub(5,6),16)
    return (r and g and b) and Color3.fromRGB(r,g,b) or nil
end

local function buildPicker(winRef, initCol, onApply)
    local CP_W, CP_H = 220, 270
    local backdrop = Instance.new("TextButton", winRef)
    backdrop.Size=UDim2.new(1,0,1,0); backdrop.BackgroundColor3=C.black
    backdrop.BackgroundTransparency=0.5; backdrop.BorderSizePixel=0
    backdrop.Text=""; backdrop.ZIndex=30
    local card = mkFrame(backdrop, C.panel, 1, C.bdr)
    card.Size=UDim2.new(0,CP_W,0,CP_H); card.Position=UDim2.new(0.5,-CP_W/2,0.5,-CP_H/2)
    card.ClipsDescendants=true; card.ZIndex=31; cr(6,card)
    local titleLbl = mkTxt(card,"color picker",C.txtSec,FS_VALUE)
    titleLbl.Size=UDim2.new(1,-30,0,22); titleLbl.Position=UDim2.new(0,8,0,0); titleLbl.ZIndex=32
    local closeBtn = Instance.new("TextButton",card)
    closeBtn.Size=UDim2.new(0,22,0,22); closeBtn.Position=UDim2.new(1,-24,0,0)
    closeBtn.BackgroundColor3=C.btn; closeBtn.BorderSizePixel=1; closeBtn.BorderColor3=C.bdr
    closeBtn.Text="x"; closeBtn.TextColor3=C.txtSec; closeBtn.Font=FONT
    closeBtn.TextSize=FS_LABEL; closeBtn.AutoButtonColor=false; closeBtn.ZIndex=32; cr(3,closeBtn)
    local SV_W,SV_H,BAR_H,PAD = 180,130,14,8
    local svBox = mkFrame(card, Color3.fromRGB(255,0,0), 1, C.bdr)
    svBox.Size=UDim2.new(0,SV_W,0,SV_H); svBox.Position=UDim2.new(0.5,-SV_W/2,0,26)
    svBox.ZIndex=32; cr(3,svBox)
    local svHueGrad = Instance.new("UIGradient", svBox)
    svHueGrad.Color = ColorSequence.new(Color3.fromRGB(255,255,255), Color3.fromRGB(255,0,0))
    local svValOv = mkFrame(svBox, C.black, 0)
    svValOv.Size=UDim2.new(1,0,1,0); svValOv.ZIndex=33; cr(3,svValOv)
    local svValGrad = Instance.new("UIGradient", svValOv)
    svValGrad.Rotation=90; svValGrad.Color=ColorSequence.new(Color3.new(0,0,0),Color3.new(0,0,0))
    svValGrad.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(1,0)})
    local svDot = mkFrame(svBox, Color3.fromRGB(255,255,255), 1, C.black)
    svDot.Size=UDim2.new(0,8,0,8); svDot.ZIndex=35; cr(4,svDot)
    local HUE_Y = 26+SV_H+PAD
    local hueBar = mkFrame(card, C.black, 1, C.bdr)
    hueBar.Size=UDim2.new(0,SV_W,0,BAR_H); hueBar.Position=UDim2.new(0.5,-SV_W/2,0,HUE_Y)
    hueBar.ZIndex=32; cr(3,hueBar)
    local hueGrad = Instance.new("UIGradient", hueBar)
    hueGrad.Color=ColorSequence.new({
        ColorSequenceKeypoint.new(0/6,Color3.fromHSV(0/6,1,1)),
        ColorSequenceKeypoint.new(1/6,Color3.fromHSV(1/6,1,1)),
        ColorSequenceKeypoint.new(2/6,Color3.fromHSV(2/6,1,1)),
        ColorSequenceKeypoint.new(3/6,Color3.fromHSV(3/6,1,1)),
        ColorSequenceKeypoint.new(4/6,Color3.fromHSV(4/6,1,1)),
        ColorSequenceKeypoint.new(5/6,Color3.fromHSV(5/6,1,1)),
        ColorSequenceKeypoint.new(1,  Color3.fromHSV(1,  1,1)),
    })
    local hueCursor = mkFrame(hueBar, Color3.fromRGB(255,255,255), 1, C.black)
    hueCursor.Size=UDim2.new(0,3,1,4); hueCursor.ZIndex=33; cr(1,hueCursor)
    local PREV_Y = HUE_Y+BAR_H+PAD
    local preview = mkFrame(card,initCol,1,C.bdr)
    preview.Size=UDim2.new(0,28,0,20); preview.Position=UDim2.new(0,8,0,PREV_Y); preview.ZIndex=32; cr(3,preview)
    local hexLbl = mkTxt(card,"#",C.txtDim,FS_VALUE)
    hexLbl.Size=UDim2.new(0,10,0,20); hexLbl.Position=UDim2.new(0,40,0,PREV_Y); hexLbl.ZIndex=32
    local hexBox = Instance.new("TextBox",card)
    hexBox.Size=UDim2.new(0,78,0,20); hexBox.Position=UDim2.new(0,52,0,PREV_Y)
    hexBox.BackgroundColor3=C.btn; hexBox.BorderSizePixel=1; hexBox.BorderColor3=C.bdr
    hexBox.Text=toHex(initCol); hexBox.TextColor3=C.txtPrim; hexBox.Font=FONT
    hexBox.TextSize=FS_VALUE; hexBox.ClearTextOnFocus=false
    hexBox.TextStrokeColor3=C.black; hexBox.TextStrokeTransparency=0; hexBox.ZIndex=32; cr(3,hexBox)
    local okBtn = Instance.new("TextButton",card)
    okBtn.Size=UDim2.new(0,38,0,20); okBtn.Position=UDim2.new(1,-44,0,PREV_Y)
    okBtn.BackgroundColor3=C.purple; okBtn.BorderSizePixel=0; okBtn.Text="ok"
    okBtn.TextColor3=C.txtPrim; okBtn.Font=FONT; okBtn.TextSize=FS_LABEL
    okBtn.AutoButtonColor=false; okBtn.ZIndex=32; cr(3,okBtn)
    local cH,cS,cV = Color3.toHSV(initCol)
    local function refresh()
        local col=Color3.fromHSV(cH,cS,cV); local pure=Color3.fromHSV(cH,1,1)
        preview.BackgroundColor3=col; hexBox.Text=toHex(col)
        svHueGrad.Color=ColorSequence.new(Color3.fromRGB(255,255,255),pure)
        svDot.Position=UDim2.new(0,cS*(SV_W-8),0,(1-cV)*(SV_H-8))
        hueCursor.Position=UDim2.new(0,math.clamp(cH*SV_W-1,0,SV_W-3),0,-2)
    end
    refresh()
    local dSV,dHue=false,false
    local function setSV(mx,my)
        cS=math.clamp((mx-svBox.AbsolutePosition.X)/math.max(svBox.AbsoluteSize.X,1),0,1)
        cV=1-math.clamp((my-svBox.AbsolutePosition.Y)/math.max(svBox.AbsoluteSize.Y,1),0,1); refresh()
    end
    local function setHue(mx)
        cH=math.clamp((mx-hueBar.AbsolutePosition.X)/math.max(hueBar.AbsoluteSize.X,1),0,1); refresh()
    end
    svBox.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then dSV=true;setSV(i.Position.X,i.Position.Y) end end)
    hueBar.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then dHue=true;setHue(i.Position.X) end end)
    local connC=UserInputService.InputChanged:Connect(function(i)
        if i.UserInputType~=Enum.UserInputType.MouseMovement then return end
        if dSV then setSV(i.Position.X,i.Position.Y) end
        if dHue then setHue(i.Position.X) end
    end)
    local connE=UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then dSV=false;dHue=false end
    end)
    local function destroyPicker() connC:Disconnect();connE:Disconnect();backdrop:Destroy() end
    hexBox.FocusLost:Connect(function()
        local c2=fromHex(hexBox.Text)
        if c2 then cH,cS,cV=Color3.toHSV(c2);refresh() else hexBox.Text=toHex(Color3.fromHSV(cH,cS,cV)) end
    end)
    okBtn.MouseButton1Click:Connect(function() if onApply then onApply(Color3.fromHSV(cH,cS,cV)) end; destroyPicker() end)
    closeBtn.MouseButton1Click:Connect(destroyPicker)
    card.InputBegan:Connect(function(i) i:Destroy() end)
    backdrop.MouseButton1Click:Connect(destroyPicker)
end

local _unloadConns = {}
local function unloadScript()
    pcall(stopFly); pcall(stopStrafe); pcall(stopAntiLock)
    pcall(stopHitbox); pcall(stopSpectate)
    pcall(function() fovCircle:Remove() end)
    pcall(function() sg:Destroy() end)
    for _, c in ipairs(_unloadConns) do pcall(function() c:Disconnect() end) end
    pcall(function()
        local char = LP.Character; if not char then return end
        local hum = char:FindFirstChildWhichIsA("Humanoid")
        if hum then hum.WalkSpeed=16; hum.JumpPower=50; hum.PlatformStand=false end
    end)
    print("UDH v1.7 unloaded")
end

local sg = Instance.new("ScreenGui")
sg.Name="UDH_Main"; sg.ResetOnSpawn=false
sg.ZIndexBehavior=Enum.ZIndexBehavior.Sibling; sg.DisplayOrder=9999; sg.IgnoreGuiInset=true
if not pcall(function() sg.Parent=game:GetService("CoreGui") end) then sg.Parent=PlayerGui end

local W,H = 510,500
local win = mkFrame(sg, C.win, 1, C.bdr)
win.Name="Window"; win.Size=UDim2.new(0,W,0,H)
win.Position=UDim2.new(0.5,-W/2,0.5,-H/2); win.ClipsDescendants=true; cr(7,win)

local TITLE_H=22
local titleBar=mkFrame(win,C.hdr,0)
titleBar.Size=UDim2.new(1,0,0,TITLE_H)
local titleTxt=mkTxt(titleBar,"obelus  |  Universal Da Hood",C.txtSec,FS_VALUE)
titleTxt.Size=UDim2.new(1,-10,1,0); titleTxt.Position=UDim2.new(0,8,0,0)

local statusDot=mkFrame(titleBar,C.red,0)
statusDot.Size=UDim2.new(0,7,0,7); statusDot.Position=UDim2.new(1,-14,0.5,-4); cr(4,statusDot)

RunService.RenderStepped:Connect(function()
    local active
    if CFG.HoldMode then
        active = CFG.AimbotEnabled and UserInputService:IsKeyDown(CFG.HoldKey)
    else
        active = CFG.AimbotEnabled and aimbotActive
    end
    statusDot.BackgroundColor3 = active and C.green or C.red
end)

local purpLine=mkFrame(win,C.purpleSep,0)
purpLine.Size=UDim2.new(1,0,0,1); purpLine.Position=UDim2.new(0,0,0,TITLE_H)

do
    local dA,dS,wS=false,nil,nil
    titleBar.InputBegan:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then dA=true;dS=i.Position;wS=win.Position end
    end)
    titleBar.InputEnded:Connect(function(i)
        if i.UserInputType==Enum.UserInputType.MouseButton1 then dA=false end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if dA and i.UserInputType==Enum.UserInputType.MouseMovement then
            local d=i.Position-dS
            win.Position=UDim2.new(wS.X.Scale,wS.X.Offset+d.X,wS.Y.Scale,wS.Y.Offset+d.Y)
        end
    end)
end

local TAB_Y=TITLE_H+1; local TAB_H=24
local tabBar=mkFrame(win,C.hdr,0)
tabBar.Size=UDim2.new(1,0,0,TAB_H); tabBar.Position=UDim2.new(0,0,0,TAB_Y)
local tabLine=mkFrame(tabBar,C.bdr,0)
tabLine.Size=UDim2.new(1,0,0,1); tabLine.Position=UDim2.new(0,0,1,-1)
local TABS={"aimbot","rage","visuals","player","misc","config"}
local tabBtns,tabPages={},{}
local TW=math.floor(W/#TABS)
for i,name in ipairs(TABS) do
    local b=Instance.new("TextButton",tabBar)
    b.Size=UDim2.new(0,TW,1,-1); b.Position=UDim2.new(0,(i-1)*TW,0,0)
    b.BackgroundColor3=i==1 and C.win or C.hdr; b.BorderSizePixel=0; b.AutoButtonColor=false
    b.Font=FONT; b.TextSize=FS_LABEL; b.Text=name
    b.TextColor3=i==1 and C.purple or C.txtSec
    b.TextStrokeColor3=C.black; b.TextStrokeTransparency=0
    if i<#TABS then
        local dv=mkFrame(b,C.bdrSub,0)
        dv.Size=UDim2.new(0,1,0.55,0); dv.Position=UDim2.new(1,-1,0.225,0)
    end
    tabBtns[i]=b
end
local CONTENT_Y=TAB_Y+TAB_H+1
for i=1,#TABS do
    local f=Instance.new("Frame",win)
    f.Size=UDim2.new(1,0,1,-CONTENT_Y); f.Position=UDim2.new(0,0,0,CONTENT_Y)
    f.BackgroundTransparency=1; f.BorderSizePixel=0; f.Visible=(i==1); f.ClipsDescendants=true
    tabPages[i]=f
end
local function switchTab(idx)
    for i,b in ipairs(tabBtns) do
        b.TextColor3=i==idx and C.purple or C.txtSec
        b.BackgroundColor3=i==idx and C.win or C.hdr
        tabPages[i].Visible=i==idx
    end
end
for i,b in ipairs(tabBtns) do
    b.MouseButton1Click:Connect(function() switchTab(i) end)
    b.MouseEnter:Connect(function() if not tabPages[i].Visible then b.TextColor3=C.txtPrim end end)
    b.MouseLeave:Connect(function() if not tabPages[i].Visible then b.TextColor3=C.txtSec end end)
end

local function mkPanel(parent,title,x,y,pw,ph)
    local card=mkFrame(parent,C.panel,1,C.bdr)
    card.Size=UDim2.new(0,pw,0,ph); card.Position=UDim2.new(0,x,0,y)
    card.ClipsDescendants=true; cr(5,card)
    local HDR_H=ROW_H+2
    local hdr=mkFrame(card,C.hdr,0); hdr.Size=UDim2.new(1,0,0,HDR_H)
    local hl=mkTxt(hdr,title,C.txtPrim,FS_HDR)
    hl.Size=UDim2.new(1,-10,1,0); hl.Position=UDim2.new(0,8,0,0)
    local hs=mkFrame(card,C.bdrSub,0)
    hs.Size=UDim2.new(1,0,0,1); hs.Position=UDim2.new(0,0,0,HDR_H)
    local scroll=Instance.new("ScrollingFrame",card)
    scroll.Size=UDim2.new(1,0,1,-(HDR_H+1)); scroll.Position=UDim2.new(0,0,0,HDR_H+1)
    scroll.BackgroundTransparency=1; scroll.BorderSizePixel=0
    scroll.ScrollBarThickness=3; scroll.ScrollBarImageColor3=C.purple
    scroll.CanvasSize=UDim2.new(0,0,0,0); scroll.AutomaticCanvasSize=Enum.AutomaticSize.Y
    scroll.ElasticBehavior=Enum.ElasticBehavior.Never
    local pad=Instance.new("UIPadding",scroll)
    pad.PaddingLeft=UDim.new(0,6); pad.PaddingRight=UDim.new(0,6)
    pad.PaddingTop=UDim.new(0,6); pad.PaddingBottom=UDim.new(0,6)
    local lay=Instance.new("UIListLayout",scroll)
    lay.SortOrder=Enum.SortOrder.LayoutOrder; lay.Padding=UDim.new(0,GAP)
    lay.FillDirection=Enum.FillDirection.Vertical
    return scroll
end
local function mkLine(sc,ord)
    local f=Instance.new("Frame",sc)
    f.Size=UDim2.new(1,0,0,10); f.BackgroundTransparency=1; f.BorderSizePixel=0; f.LayoutOrder=ord
    local l=mkFrame(f,C.bdrSub,0)
    l.Size=UDim2.new(1,-4,0,1); l.Position=UDim2.new(0,2,0.5,0)
end
local function mkSub(sc,text,ord)
    local f=Instance.new("Frame",sc)
    f.Size=UDim2.new(1,0,0,14); f.BackgroundTransparency=1; f.BorderSizePixel=0; f.LayoutOrder=ord
    local l=mkTxt(f,text,C.txtDim,FS_DIM)
    l.Size=UDim2.new(1,0,1,0); l.Position=UDim2.new(0,4,0,0)
end
local function mkCheck(sc,text,default,onChange,ord)
    local f=mkFrame(sc,C.row,1,C.bdr)
    f.Size=UDim2.new(1,0,0,ROW_H); f.LayoutOrder=ord; cr(4,f)
    local cb=mkFrame(f,default and C.purple or C.cbOff,1,default and C.purple or C.cbBdr)
    cb.Size=UDim2.new(0,11,0,11); cb.Position=UDim2.new(0,6,0.5,-6); cr(2,cb)
    local lb=mkTxt(f,text,C.txtPrim,FS_LABEL)
    lb.Size=UDim2.new(1,-24,1,0); lb.Position=UDim2.new(0,23,0,0)
    local hit=Instance.new("TextButton",f)
    hit.Size=UDim2.new(1,0,1,0); hit.BackgroundTransparency=1; hit.Text=""; hit.BorderSizePixel=0; hit.ZIndex=5
    local val=default
    hit.MouseButton1Click:Connect(function()
        val=not val
        cb.BackgroundColor3=val and C.purple or C.cbOff
        cb.BorderColor3=val and C.purple or C.cbBdr
        if onChange then onChange(val) end
    end)
    hit.MouseEnter:Connect(function() f.BackgroundColor3=C.rowHov end)
    hit.MouseLeave:Connect(function() f.BackgroundColor3=C.row end)
    local function sync(v) val=v; cb.BackgroundColor3=v and C.purple or C.cbOff; cb.BorderColor3=v and C.purple or C.cbBdr end
    return f, sync, cb
end
local function mkSlider(sc,text,mn,mx,init,suf,onChange,ord)
    local f=mkFrame(sc,C.row,1,C.bdr)
    f.Size=UDim2.new(1,0,0,SL_H); f.LayoutOrder=ord; cr(4,f)
    local lt=mkTxt(f,text,C.txtPrim,FS_LABEL)
    lt.Size=UDim2.new(0.58,0,0,ROW_H); lt.Position=UDim2.new(0,8,0,0)
    local vt=mkTxt(f,tostring(init)..(suf or ""),C.txtSec,FS_VALUE,Enum.TextXAlignment.Right)
    vt.Size=UDim2.new(0.36,0,0,ROW_H); vt.Position=UDim2.new(0.62,0,0,0)
    local track=mkFrame(f,C.slBg,1,C.bdr)
    track.Size=UDim2.new(1,-14,0,7); track.Position=UDim2.new(0,7,0,ROW_H+5); cr(3,track)
    local pct=(init-mn)/math.max(mx-mn,1)
    local fill=mkFrame(track,C.purple,0); fill.Size=UDim2.new(pct,0,1,0); cr(3,fill)
    local drag=false
    local function upd(ax)
        local t=math.clamp((ax-track.AbsolutePosition.X)/math.max(track.AbsoluteSize.X,1),0,1)
        local v=math.floor(mn+t*(mx-mn)+0.5); t=(v-mn)/math.max(mx-mn,1)
        fill.Size=UDim2.new(t,0,1,0); vt.Text=tostring(v)..(suf or "")
        if onChange then onChange(v) end
    end
    local ib=Instance.new("TextButton",f)
    ib.Size=UDim2.new(1,0,1,0); ib.BackgroundTransparency=1; ib.Text=""; ib.BorderSizePixel=0; ib.ZIndex=4
    ib.InputBegan:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=true;upd(i.Position.X) end end)
    UserInputService.InputChanged:Connect(function(i) if drag and i.UserInputType==Enum.UserInputType.MouseMovement then upd(i.Position.X) end end)
    UserInputService.InputEnded:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 then drag=false end end)
    f.MouseEnter:Connect(function() f.BackgroundColor3=C.rowHov end)
    f.MouseLeave:Connect(function() f.BackgroundColor3=C.row end)
end
local function mkKeybind(sc,text,default,onChange,ord)
    local f=mkFrame(sc,C.row,1,C.bdr)
    f.Size=UDim2.new(1,0,0,ROW_H); f.LayoutOrder=ord; cr(4,f)
    local lt=mkTxt(f,text,C.txtPrim,FS_LABEL)
    lt.Size=UDim2.new(0.5,0,1,0); lt.Position=UDim2.new(0,8,0,0)
    local kb=mkFrame(f,C.btn,1,C.bdr)
    kb.Size=UDim2.new(0,90,0,16); kb.Position=UDim2.new(1,-96,0.5,-8); cr(3,kb)
    local displayKey=tostring(default):gsub("Enum%.KeyCode%.","")
    if displayKey=="Unknown" then displayKey="always" end
    local kt=mkTxt(kb,displayKey,C.purple,FS_VALUE,Enum.TextXAlignment.Center)
    kt.Size=UDim2.new(1,0,1,0)
    local hit=Instance.new("TextButton",f)
    hit.Size=UDim2.new(1,0,1,0); hit.BackgroundTransparency=1; hit.Text=""; hit.BorderSizePixel=0; hit.ZIndex=6
    local waiting=false
    local function cancelWaiting()
        waiting=false
        local ck=tostring(default):gsub("Enum%.KeyCode%.","")
        kt.Text=ck=="Unknown" and "always" or ck; kt.TextColor3=C.purple
    end
    hit.MouseButton1Click:Connect(function()
        if waiting then cancelWaiting(); return end
        waiting=true; kt.Text="..."; kt.TextColor3=C.txtSec
        local conn
        conn=UserInputService.InputBegan:Connect(function(i,gp)
            if gp or i.UserInputType~=Enum.UserInputType.Keyboard then return end
            if i.KeyCode==Enum.KeyCode.Escape then cancelWaiting();conn:Disconnect();return end
            default=i.KeyCode
            kt.Text=tostring(i.KeyCode):gsub("Enum%.KeyCode%.","")
            kt.TextColor3=C.purple; waiting=false
            if onChange then onChange(i.KeyCode) end; conn:Disconnect()
        end)
    end)
    f.MouseEnter:Connect(function() f.BackgroundColor3=C.rowHov end)
    f.MouseLeave:Connect(function() f.BackgroundColor3=C.row end)
end
local function mkMode(sc,ord)
    local f=mkFrame(sc,C.row,1,C.bdr)
    f.Size=UDim2.new(1,0,0,ROW_H); f.LayoutOrder=ord; cr(4,f)
    local lt=mkTxt(f,"activation mode",C.txtPrim,FS_LABEL)
    lt.Size=UDim2.new(0.5,0,1,0); lt.Position=UDim2.new(0,8,0,0)
    local kb=mkFrame(f,C.btn,1,C.bdr)
    kb.Size=UDim2.new(0,90,0,16); kb.Position=UDim2.new(1,-96,0.5,-8); cr(3,kb)
    local mt=mkTxt(kb,CFG.HoldMode and "hold" or "toggle",C.purple,FS_VALUE,Enum.TextXAlignment.Center)
    mt.Size=UDim2.new(1,0,1,0)
    local hit=Instance.new("TextButton",f)
    hit.Size=UDim2.new(1,0,1,0); hit.BackgroundTransparency=1; hit.Text=""; hit.BorderSizePixel=0; hit.ZIndex=6
    hit.MouseButton1Click:Connect(function() CFG.HoldMode=not CFG.HoldMode; mt.Text=CFG.HoldMode and "hold" or "toggle" end)
    f.MouseEnter:Connect(function() f.BackgroundColor3=C.rowHov end)
    f.MouseLeave:Connect(function() f.BackgroundColor3=C.row end)
end

local activeDropdownClose=nil
local function closeActiveDropdown()
    if activeDropdownClose then local fn=activeDropdownClose; activeDropdownClose=nil; pcall(fn) end
end

local function mkPartSelector(sc,ord)
    local ITEM_H=20
    local f=mkFrame(sc,C.row,1,C.bdr)
    f.Size=UDim2.new(1,0,0,ROW_H); f.LayoutOrder=ord; cr(4,f)
    local lt=mkTxt(f,"target part",C.txtPrim,FS_LABEL)
    lt.Size=UDim2.new(0.45,0,1,0); lt.Position=UDim2.new(0,8,0,0)
    local selBox=mkFrame(f,C.btn,1,C.bdr)
    selBox.Size=UDim2.new(0,112,0,17); selBox.Position=UDim2.new(1,-118,0.5,-9); cr(3,selBox)
    local selTxt=mkTxt(selBox,TARGET_PARTS[targetPartIdx].label,C.purple,FS_VALUE,Enum.TextXAlignment.Center)
    selTxt.Size=UDim2.new(0.82,0,1,0)
    local chevron=mkTxt(selBox,"v",C.txtSec,FS_VALUE,Enum.TextXAlignment.Center)
    chevron.Size=UDim2.new(0.18,0,1,0); chevron.Position=UDim2.new(0.82,0,0,0)
    local dropOpen=false; local dropFrame=nil
    local function closeDD()
        if dropFrame then dropFrame:Destroy(); dropFrame=nil end
        dropOpen=false; chevron.Text="v"
    end
    local function openDD()
        if dropOpen then closeDD(); return end
        closeActiveDropdown(); dropOpen=true; activeDropdownClose=closeDD; chevron.Text="^"
        local absPos=selBox.AbsolutePosition; local winPos=win.AbsolutePosition
        local relX=absPos.X-winPos.X; local relY=absPos.Y-winPos.Y+selBox.AbsoluteSize.Y+2
        local listH=#TARGET_PARTS*ITEM_H+2; local listW=selBox.AbsoluteSize.X
        local list=mkFrame(win,C.panel,1,C.bdr)
        list.Size=UDim2.new(0,listW,0,listH); list.Position=UDim2.new(0,relX,0,relY)
        list.ZIndex=50; list.ClipsDescendants=true; cr(4,list); dropFrame=list
        local pad=Instance.new("UIPadding",list); pad.PaddingTop=UDim.new(0,1); pad.PaddingBottom=UDim.new(0,1)
        local lay=Instance.new("UIListLayout",list); lay.SortOrder=Enum.SortOrder.LayoutOrder; lay.FillDirection=Enum.FillDirection.Vertical
        for i,entry in ipairs(TARGET_PARTS) do
            local isSel=(i==targetPartIdx)
            local item=Instance.new("TextButton",list)
            item.Size=UDim2.new(1,0,0,ITEM_H); item.BackgroundColor3=isSel and C.hdr or C.panel
            item.BorderSizePixel=0; item.AutoButtonColor=false; item.Text=""; item.LayoutOrder=i; item.ZIndex=51
            local itxt=mkTxt(item,entry.label,isSel and C.purple or C.txtSec,FS_VALUE,Enum.TextXAlignment.Center)
            itxt.Size=UDim2.new(1,0,1,0); itxt.ZIndex=52
            if i<#TARGET_PARTS then
                local sep=mkFrame(item,C.bdrSub,0); sep.Size=UDim2.new(1,-8,0,1); sep.Position=UDim2.new(0,4,1,-1); sep.ZIndex=52
            end
            item.MouseEnter:Connect(function() if i~=targetPartIdx then item.BackgroundColor3=C.rowHov end end)
            item.MouseLeave:Connect(function() item.BackgroundColor3=isSel and C.hdr or C.panel end)
            item.MouseButton1Click:Connect(function()
                targetPartIdx=i; CFG.TargetPart=entry.key; currentTarget=nil; selTxt.Text=entry.label; closeDD()
            end)
        end
        local ov=Instance.new("TextButton",win); ov.Size=UDim2.new(1,0,1,0)
        ov.BackgroundTransparency=1; ov.BorderSizePixel=0; ov.Text=""; ov.ZIndex=49
        ov.MouseButton1Click:Connect(function() closeDD(); ov:Destroy() end); list.ZIndex=50
    end
    local hit=Instance.new("TextButton",f)
    hit.Size=UDim2.new(1,0,1,0); hit.BackgroundTransparency=1; hit.Text=""; hit.BorderSizePixel=0; hit.ZIndex=6
    hit.MouseButton1Click:Connect(openDD)
    f.MouseEnter:Connect(function() f.BackgroundColor3=C.rowHov end)
    f.MouseLeave:Connect(function() f.BackgroundColor3=C.row end)
end

local function mkColorPicker(sc,text,initCol,onChange,ord)
    local f=mkFrame(sc,C.row,1,C.bdr)
    f.Size=UDim2.new(1,0,0,ROW_H); f.LayoutOrder=ord; cr(4,f)
    local lt=mkTxt(f,text,C.txtPrim,FS_LABEL)
    lt.Size=UDim2.new(0.5,0,1,0); lt.Position=UDim2.new(0,8,0,0)
    local swatch=mkFrame(f,initCol,1,C.bdr)
    swatch.Size=UDim2.new(0,60,0,16); swatch.Position=UDim2.new(1,-66,0.5,-8); cr(3,swatch)
    local hexDisp=mkTxt(swatch,"#"..toHex(initCol),C.txtPrim,FS_VALUE,Enum.TextXAlignment.Center)
    hexDisp.Size=UDim2.new(1,0,1,0)
    local hit=Instance.new("TextButton",f)
    hit.Size=UDim2.new(1,0,1,0); hit.BackgroundTransparency=1; hit.Text=""; hit.BorderSizePixel=0; hit.ZIndex=6
    hit.MouseButton1Click:Connect(function()
        buildPicker(win,initCol,function(col)
            initCol=col; swatch.BackgroundColor3=col; hexDisp.Text="#"..toHex(col)
            if onChange then onChange(col) end
        end)
    end)
    f.MouseEnter:Connect(function() f.BackgroundColor3=C.rowHov end)
    f.MouseLeave:Connect(function() f.BackgroundColor3=C.row end)
end

CFG.WalkEnabled=false; CFG.WalkSpeed=16; CFG.WalkToggleKey=Enum.KeyCode.Unknown; CFG.WalkToggleMode="toggle"
CFG.JumpEnabled=false; CFG.JumpPower=50; CFG.JumpToggleKey=Enum.KeyCode.Unknown; CFG.JumpToggleMode="toggle"
CFG.FlyEnabled=false; CFG.FlySpeed=50; CFG.FlyToggleKey=Enum.KeyCode.Unknown; CFG.FlyToggleMode="toggle"
CFG.FlyUpKey=Enum.KeyCode.Space; CFG.FlyDownKey=Enum.KeyCode.LeftControl

local walkToggleActive=false; local jumpToggleActive=false; local flyToggleActive=false
local flyConn=nil; local flyBV=nil; local flyBG=nil

RunService.RenderStepped:Connect(function()
    local char=LP.Character; if not char then return end
    local hum=char:FindFirstChildWhichIsA("Humanoid"); if not hum then return end
    if CFG.WalkEnabled then
        local wsOn
        if CFG.WalkToggleKey==Enum.KeyCode.Unknown then wsOn=true
        elseif CFG.WalkToggleMode=="hold" then wsOn=UserInputService:IsKeyDown(CFG.WalkToggleKey)
        else wsOn=walkToggleActive end
        hum.WalkSpeed=wsOn and CFG.WalkSpeed or 16
    else hum.WalkSpeed=16 end
    if CFG.JumpEnabled then
        local jpOn
        if CFG.JumpToggleKey==Enum.KeyCode.Unknown then jpOn=true
        elseif CFG.JumpToggleMode=="hold" then jpOn=UserInputService:IsKeyDown(CFG.JumpToggleKey)
        else jpOn=jumpToggleActive end
        hum.JumpPower=jpOn and CFG.JumpPower or 50
        pcall(function() hum.JumpHeight=jpOn and (CFG.JumpPower*0.56) or 7.2 end)
    else hum.JumpPower=50 end
end)

local function stopFly()
    if flyConn then flyConn:Disconnect(); flyConn=nil end
    pcall(function() if flyBV then flyBV:Destroy() end end); flyBV=nil
    pcall(function() if flyBG then flyBG:Destroy() end end); flyBG=nil
    local char=LP.Character
    if char then local hum=char:FindFirstChildWhichIsA("Humanoid"); if hum then hum.PlatformStand=false end end
end

local function startFly()
    stopFly()
    local char=LP.Character; if not char then return end
    local hrp=char:FindFirstChild("HumanoidRootPart"); local hum=char:FindFirstChildWhichIsA("Humanoid")
    if not hrp or not hum then return end
    hum.PlatformStand=true
    flyBV=Instance.new("BodyVelocity"); flyBV.Velocity=Vector3.new(0,0,0)
    flyBV.MaxForce=Vector3.new(1e6,1e6,1e6); flyBV.P=1e4; flyBV.Parent=hrp
    flyBG=Instance.new("BodyGyro"); flyBG.MaxTorque=Vector3.new(1e6,1e6,1e6)
    flyBG.P=1e4; flyBG.D=500; flyBG.CFrame=hrp.CFrame; flyBG.Parent=hrp
    flyConn=RunService.RenderStepped:Connect(function()
        if not CFG.FlyEnabled then stopFly(); return end
        local c2=LP.Character; if not c2 then stopFly(); return end
        local h2=c2:FindFirstChild("HumanoidRootPart"); if not h2 or not flyBV or not flyBV.Parent then stopFly(); return end
        if CFG.FlyToggleKey~=Enum.KeyCode.Unknown and CFG.FlyToggleMode=="hold"
            and not UserInputService:IsKeyDown(CFG.FlyToggleKey) then
            flyBV.Velocity=Vector3.new(0,0,0); return
        end
        local cf=CAM.CFrame; local fwd=cf.LookVector; local rgt=cf.RightVector
        local vel=Vector3.new(0,0,0)
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then vel=vel+fwd end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then vel=vel-fwd end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then vel=vel-rgt end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then vel=vel+rgt end
        if UserInputService:IsKeyDown(CFG.FlyUpKey)   then vel=vel+Vector3.new(0,1,0) end
        if UserInputService:IsKeyDown(CFG.FlyDownKey) then vel=vel-Vector3.new(0,1,0) end
        flyBV.Velocity=vel.Magnitude>0 and vel.Unit*CFG.FlySpeed or Vector3.new(0,0,0)
        if flyBG and flyBG.Parent then
            local hRaw=Vector3.new(fwd.X,0,fwd.Z)
            local hFwd=hRaw.Magnitude>0.001 and hRaw.Unit or Vector3.new(0,0,-1)
            flyBG.CFrame=CFrame.new(h2.Position,h2.Position+hFwd)
        end
    end)
end

LP.CharacterAdded:Connect(function() task.wait(0.15); if CFG.FlyEnabled then startFly() end end)

CFG.TriggerEnabled=false; CFG.TriggerDelay=50; CFG.TriggerRange=50
CFG.TriggerKey=Enum.KeyCode.RightShift; CFG.TriggerHold=false
CFG.TriggerTeam=true; CFG.TriggerWall=true; CFG.TriggerDead=true
CFG.TriggerKnife=true; CFG.TriggerPart="any"
local TRIGGER_PARTS={
    {label="any",key="any"},{label="Head",key="Head"},
    {label="HumanoidRootPart",key="HumanoidRootPart"},{label="Torso",key="Torso"},
    {label="UpperTorso",key="UpperTorso"},{label="Left Arm",key="Left Arm"},
    {label="Right Arm",key="Right Arm"},{label="Left Leg",key="Left Leg"},
    {label="Right Leg",key="Right Leg"},
}
local triggerPartIdx=1; local triggerFiring=false; local triggerLastFire=0
local Mouse=LP:GetMouse(); local tbPartToEnemy={}; local tbPlayerParts={}

local function tbGetHitboxPart(p)
    local wsp=workspace:FindFirstChild("Players")
    if wsp then local pf=wsp:FindFirstChild(p.Name); if pf then local hb=pf:FindFirstChild("Hitbox"); if hb then return hb:FindFirstChild("Middle") or hb:FindFirstChildOfClass("BasePart") end; return pf:FindFirstChildOfClass("BasePart") end end
    local char=p.Character; return char and char:FindFirstChild("HumanoidRootPart")
end
local function tbClearPlayer(p)
    local list=tbPlayerParts[p]; if list then for _,part in ipairs(list) do tbPartToEnemy[part]=nil end; tbPlayerParts[p]=nil end
end
local function tbBuildPlayer(p)
    tbClearPlayer(p); if not p.Character then return end
    local list={}
    for _,v in ipairs(p.Character:GetDescendants()) do if v:IsA("BasePart") then tbPartToEnemy[v]=p; list[#list+1]=v end end
    local hp=tbGetHitboxPart(p)
    if hp and not tbPartToEnemy[hp] then tbPartToEnemy[hp]=p; list[#list+1]=hp
        if hp.Parent then for _,v in ipairs(hp.Parent:GetDescendants()) do if v:IsA("BasePart") and not tbPartToEnemy[v] then tbPartToEnemy[v]=p; list[#list+1]=v end end end
    end
    tbPlayerParts[p]=list
end
local tbCharConns={}
local function tbHookPlayer(p)
    if tbCharConns[p] then for _,c in ipairs(tbCharConns[p]) do c:Disconnect() end end
    tbCharConns[p]={}
    local function onChar(char)
        task.wait(); tbBuildPlayer(p)
        table.insert(tbCharConns[p],char.DescendantAdded:Connect(function(v)
            if v:IsA("BasePart") then tbPartToEnemy[v]=p; local l=tbPlayerParts[p]; if l then l[#l+1]=v end end
        end))
        table.insert(tbCharConns[p],char.DescendantRemoving:Connect(function(v)
            if v:IsA("BasePart") then tbPartToEnemy[v]=nil end
        end))
    end
    table.insert(tbCharConns[p],p.CharacterAdded:Connect(onChar))
    if p.Character then onChar(p.Character) end
end
for _,p in ipairs(Players:GetPlayers()) do if p~=LP then tbHookPlayer(p) end end
Players.PlayerAdded:Connect(tbHookPlayer)
Players.PlayerRemoving:Connect(function(p)
    tbClearPlayer(p)
    if tbCharConns[p] then for _,c in ipairs(tbCharConns[p]) do c:Disconnect() end; tbCharConns[p]=nil end
end)

local function hasKnife()
    local char=LP.Character; if not char then return false end
    local tool=char:FindFirstChildOfClass("Tool"); if not tool then return false end
    local n=tool.Name:lower()
    return n:find("knife") or n:find("blade") or n:find("shiv") or n:find("switch")
        or n:find("dagger") or n:find("cutter") or n:find("machete") or n:find("cleaver")
end
local function getTriggerTarget()
    if isFreeCam() then return nil end
    if CFG.TriggerKnife and hasKnife() then return nil end
    local target=Mouse.Target; if not target then return nil end
    local p=tbPartToEnemy[target]; if not p or not p.Character then return nil end
    if CFG.TriggerDead and isDead(p) then return nil end
    if CFG.TriggerTeam and sameTeam(p) then return nil end
    local hrp=p.Character:FindFirstChild("HumanoidRootPart"); if not hrp then return nil end
    if lpRoot and (hrp.Position-lpRoot.Position).Magnitude>CFG.TriggerRange then return nil end
    if CFG.TriggerPart~="any" then
        local wantPart=CFG.TriggerPart; local cur=target
        while cur and cur.Parent~=p.Character do cur=cur.Parent end
        local hitName=cur and cur.Name or target.Name
        if not cur or not cur:IsDescendantOf(p.Character) then hitName="HumanoidRootPart" end
        if hitName=="UpperTorso" and wantPart=="Torso" then hitName="Torso" end
        if hitName=="Torso" and wantPart=="UpperTorso" then hitName="UpperTorso" end
        if hitName~=wantPart then return nil end
    end
    if CFG.TriggerWall and hasWall(hrp,p) then return nil end
    return p
end
RunService.Heartbeat:Connect(function()
    if not CFG.TriggerEnabled then triggerFiring=false; return end
    if CFG.TriggerHold and not UserInputService:IsKeyDown(CFG.TriggerKey) then return end
    local t=getTriggerTarget()
    if t and not triggerFiring and (tick()-triggerLastFire)>(CFG.TriggerDelay/1000) then
        triggerFiring=true; triggerLastFire=tick()
        pcall(function()
            local VIM=game:GetService("VirtualInputManager"); local mp=UserInputService:GetMouseLocation()
            VIM:SendMouseButtonEvent(mp.X,mp.Y,0,true,game,1); task.wait(0.03)
            VIM:SendMouseButtonEvent(mp.X,mp.Y,0,false,game,1)
        end)
        task.delay(math.max(CFG.TriggerDelay/1000,0.05),function() triggerFiring=false end)
    end
end)

CFG.HitboxEnabled=false; CFG.HitboxSize=10; CFG.HitboxVisual=true
local hitboxConn=nil
local function stopHitbox()
    if hitboxConn then hitboxConn:Disconnect(); hitboxConn=nil end
    for _,p in ipairs(Players:GetPlayers()) do
        if p==LP or not p.Character then continue end
        local hrp=p.Character:FindFirstChild("HumanoidRootPart"); if not hrp then continue end
        local hitPart=hrp:FindFirstChild("Hitbox") or hrp
        pcall(function()
            hitPart.Size=Vector3.new(2,2,1); hitPart.Transparency=1; hrp.Transparency=1
            local ob=hrp:FindFirstChild("SelectionBox"); if ob then ob:Destroy() end
        end)
    end
end
local function startHitbox()
    stopHitbox()
    hitboxConn=RunService.RenderStepped:Connect(function()
        if not CFG.HitboxEnabled then stopHitbox(); return end
        for _,p in ipairs(Players:GetPlayers()) do
            if p==LP or not p.Character then continue end
            local hrp=p.Character:FindFirstChild("HumanoidRootPart"); if not hrp then continue end
            local hum=p.Character:FindFirstChild("Humanoid")
            local hitPart=hrp:FindFirstChild("Hitbox") or hrp
            local isAlive=(not hum) or (hum.Health>0)
            if isAlive then
                pcall(function()
                    hitPart.Size=Vector3.new(CFG.HitboxSize,CFG.HitboxSize,CFG.HitboxSize)
                    hitPart.CanCollide=false
                    if CFG.HitboxVisual then
                        hrp.Transparency=0.5; hrp.Color=Color3.fromRGB(255,0,0)
                        hitPart.Transparency=0.5; hitPart.Color=Color3.fromRGB(255,0,0)
                        if not hrp:FindFirstChild("SelectionBox") then
                            local ob=Instance.new("SelectionBox"); ob.Name="SelectionBox"
                            ob.Parent=hrp; ob.Adornee=hrp; ob.LineThickness=0.05
                            ob.Color3=Color3.fromRGB(0,0,0)
                        end
                    else
                        hrp.Transparency=1; hrp.Color=Color3.fromRGB(163,162,165)
                        hitPart.Transparency=1
                        local ob=hrp:FindFirstChild("SelectionBox"); if ob then ob:Destroy() end
                    end
                end)
            else
                pcall(function()
                    hitPart.Size=Vector3.new(2,2,1); hitPart.Transparency=1; hrp.Transparency=1
                    local ob=hrp:FindFirstChild("SelectionBox"); if ob then ob:Destroy() end
                end)
            end
        end
    end)
end
startHitbox()

local STRAFE = {
    Enabled      = false,
    Intensity    = 50,
    TargetPlayer = nil,
    AutoStomp    = false,
    NoVoid       = false,
}

local strafeConn  = nil
local sPredVel    = Vector3.new(0,0,0)
local sPredPrev   = nil

local function stopStrafe()
    STRAFE.Enabled=false; STRAFE.TargetPlayer=nil
    if strafeConn then strafeConn:Disconnect(); strafeConn=nil end
    sPredVel=Vector3.new(0,0,0); sPredPrev=nil
    local char=LP.Character
    if char then
        local hum=char:FindFirstChildOfClass("Humanoid")
        if hum then hum.AutoRotate=true; hum.PlatformStand=false end
    end
end

local spectateTarget=nil
local function startSpectate(p)
    spectateTarget=p
    local char=p and p.Character; local hum=char and char:FindFirstChildOfClass("Humanoid")
    if hum then CAM.CameraType=Enum.CameraType.Custom; CAM.CameraSubject=hum end
end
local function stopSpectate()
    spectateTarget=nil
    local myChar=LP.Character; local myHum=myChar and myChar:FindFirstChildOfClass("Humanoid")
    if myHum then CAM.CameraType=Enum.CameraType.Custom; CAM.CameraSubject=myHum end
end
RunService.Heartbeat:Connect(function()
    if not spectateTarget or not spectateTarget.Character then return end
    local hum=spectateTarget.Character:FindFirstChildOfClass("Humanoid")
    if hum and CAM.CameraSubject~=hum then CAM.CameraType=Enum.CameraType.Custom; CAM.CameraSubject=hum end
end)

local function startStrafe(targetPlayer)
    stopStrafe()
    if not targetPlayer or not targetPlayer.Character then return end
    local tHrp=targetPlayer.Character:FindFirstChild("HumanoidRootPart"); if not tHrp then return end
    STRAFE.Enabled=true; STRAFE.TargetPlayer=targetPlayer
    local char=LP.Character; if not char then return end
    local hum=char:FindFirstChildOfClass("Humanoid"); if hum then hum.AutoRotate=false end
    sPredPrev=tHrp.Position
    strafeConn=RunService.RenderStepped:Connect(function(dt)
        if not STRAFE.Enabled then stopStrafe(); return end
        local tChar=STRAFE.TargetPlayer and STRAFE.TargetPlayer.Character
        if not tChar then stopStrafe(); return end
        local tHrpLive=tChar:FindFirstChild("HumanoidRootPart"); if not tHrpLive then stopStrafe(); return end
        local myChar=LP.Character; if not myChar then stopStrafe(); return end
        local myHrpLive=myChar:FindFirstChild("HumanoidRootPart"); if not myHrpLive then stopStrafe(); return end
        local tPos=tHrpLive.Position
        if sPredPrev then
            local raw=(tPos-sPredPrev)/math.max(dt,0.001)
            sPredVel=sPredVel:Lerp(raw,0.3)
        end
        sPredPrev=tPos
        local centre=tPos+sPredVel*(8*dt)
        local r=5+STRAFE.Intensity*0.706
        local rx,ry,rz=math.random()*2-1,math.random()*2-1,math.random()*2-1
        local len=math.sqrt(rx*rx+ry*ry+rz*rz)
        if len<0.0001 then rx,ry,rz=1,0,0; len=1 end
        rx,ry,rz=rx/len*r,ry/len*r,rz/len*r
        local destX=centre.X+rx
        local destY=centre.Y+ry
        local destZ=centre.Z+rz
        if STRAFE.NoVoid then destY=math.max(destY,tPos.Y-2) end
        myHrpLive.CFrame=CFrame.new(destX,destY,destZ)
            *CFrame.Angles(math.rad(math.random(0,360)),math.rad(math.random(0,360)),math.rad(math.random(0,360)))
    end)
end

LP.CharacterAdded:Connect(function()
    local prevTarget=STRAFE.TargetPlayer; if not prevTarget then return end
    task.wait(0.3)
    if prevTarget.Parent and prevTarget.Character then
        local tHum=prevTarget.Character:FindFirstChildOfClass("Humanoid")
        if tHum and tHum.Health>0 then startStrafe(prevTarget) end
    end
end)
LP.CharacterRemoving:Connect(function()
    if strafeConn then strafeConn:Disconnect(); strafeConn=nil end
    STRAFE.Enabled=false
end)

-- ================================================================
-- AUTO-STOMP ENGINE (FIXED v2.1)
-- UpperTorso primary anchor (center of mass, stable during ragdoll)
-- Y offset +3 places us above the prone body within stomp range
-- teleport -> wait -> E press sequence
-- hitbox extender suppressed during stomp
-- ================================================================
local _stompRunning={}
local _stompConns={}

local function _doStomp(p)
    if _stompRunning[p] then return end
    local char=p.Character; if not char then return end
    local hum=char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health>0 then return end
    _stompRunning[p]=true
    task.spawn(function()
        local VIM=game:GetService("VirtualInputManager")
        for _=1,60 do
            local lChar=p.Character; if not lChar then break end
            local lHum=lChar:FindFirstChildOfClass("Humanoid"); if not lHum then break end
            if lHum.Health>0 then break end
            local myChar=LP.Character
            local myHRP=myChar and myChar:FindFirstChild("HumanoidRootPart"); if not myHRP then break end
            -- UpperTorso is primary: stays near center of mass of the prone ragdoll.
            -- +3 offset places us above the visible torso within Da Hood stomp range.
            local anchor = lChar:FindFirstChild("UpperTorso")
                        or lChar:FindFirstChild("LowerTorso")
                        or lChar:FindFirstChild("Head")
                        or lChar:FindFirstChild("HumanoidRootPart")
            if not anchor then break end
            myHRP.CFrame=CFrame.new(anchor.Position.X, anchor.Position.Y+3, anchor.Position.Z)
            task.wait(0.05)
            pcall(function()
                VIM:SendKeyEvent(true, Enum.KeyCode.E, false, game)
                task.wait(0.06)
                VIM:SendKeyEvent(false, Enum.KeyCode.E, false, game)
            end)
            task.wait(0.05)
        end
        _stompRunning[p]=nil
        if not STRAFE.AutoStomp then return end
        task.spawn(function()
            local char2=p.Character
            if not char2 then
                local conn; local done=false
                conn=p.CharacterAdded:Connect(function(c) char2=c; done=true; conn:Disconnect() end)
                local t=0
                while not done and t<6 do task.wait(0.1); t=t+0.1 end
                if not done then conn:Disconnect(); return end
                task.wait(0.5)
            end
            local hum2=p.Character and p.Character:FindFirstChildOfClass("Humanoid")
            if hum2 and hum2.Health>0 then startStrafe(p) end
        end)
    end)
end

local function _onKO(p)
    if not STRAFE.AutoStomp then return end
    if STRAFE.TargetPlayer~=p then return end
    if _stompRunning[p] then return end
    STRAFE.Enabled=false
    if strafeConn then strafeConn:Disconnect(); strafeConn=nil end
    local _hbWas=CFG.HitboxEnabled
    CFG.HitboxEnabled=false
    task.spawn(function()
        task.wait(0.1)
        _doStomp(p)
        CFG.HitboxEnabled=_hbWas
    end)
end

local function _hookStomp(p)
    if _stompConns[p] then for _,c in ipairs(_stompConns[p]) do pcall(function() c:Disconnect() end) end end
    _stompConns[p]={}
    local function onChar(char)
        task.spawn(function()
            local triggered=false
            local function onDowned() if triggered then return end; triggered=true; _onKO(p) end
            local hum=char:WaitForChild("Humanoid",5); if not hum then return end
            table.insert(_stompConns[p], hum:GetPropertyChangedSignal("Health"):Connect(function()
                if hum.Health<=0 then onDowned() end
            end))
            local be=char:WaitForChild("BodyEffects",5); if not be then return end
            local ko=be:WaitForChild("K.O",5); if not ko then return end
            if ko.Value then onDowned(); return end
            table.insert(_stompConns[p], ko:GetPropertyChangedSignal("Value"):Connect(function()
                if ko.Value then onDowned() end
            end))
        end)
    end
    table.insert(_stompConns[p], p.CharacterAdded:Connect(onChar))
    if p.Character then onChar(p.Character) end
end

for _,p in ipairs(Players:GetPlayers()) do if p~=LP then _hookStomp(p) end end
Players.PlayerAdded:Connect(function(p) _hookStomp(p) end)
Players.PlayerRemoving:Connect(function(p)
    _stompRunning[p]=nil
    if _stompConns[p] then for _,c in ipairs(_stompConns[p]) do pcall(function() c:Disconnect() end) end; _stompConns[p]=nil end
end)

CFG.AntiLockEnabled=false; CFG.AntiLockRadius=15; CFG.AntiLockKey=Enum.KeyCode.Unknown
local antiLockConn=nil
local function stopAntiLock()
    if antiLockConn then antiLockConn:Disconnect(); antiLockConn=nil end
end
local function startAntiLock()
    stopAntiLock()
    antiLockConn=RunService.RenderStepped:Connect(function()
        if not CFG.AntiLockEnabled then stopAntiLock(); return end
        local keyOk=CFG.AntiLockKey==Enum.KeyCode.Unknown or UserInputService:IsKeyDown(CFG.AntiLockKey)
        if not keyOk then return end
        local char=LP.Character; if not char then return end
        local hrp=char:FindFirstChild("HumanoidRootPart"); if not hrp then return end
        local r=CFG.AntiLockRadius
        local rx,ry,rz=math.random()*2-1,math.random()*2-1,math.random()*2-1
        local len=math.sqrt(rx*rx+ry*ry+rz*rz)
        if len<0.0001 then rx,ry,rz=1,0,0; len=1 end
        rx,ry,rz=rx/len*r,ry/len*r,rz/len*r
        hrp.CFrame=CFrame.new(hrp.Position.X+rx,hrp.Position.Y+ry,hrp.Position.Z+rz)
    end)
end

local COL_W=math.floor((W-MARGIN*3)/2); local PH=H-CONTENT_Y-MARGIN*2

local p1=tabPages[1]
local ls=mkPanel(p1,"aimbot",MARGIN,MARGIN,COL_W,PH)
mkCheck(ls,"enable aimbot",CFG.AimbotEnabled,function(v) CFG.AimbotEnabled=v; if not v then aimbotActive=false; currentTarget=nil end end,1)
mkLine(ls,2); mkSub(ls,"targeting",3); mkPartSelector(ls,4)
mkLine(ls,5); mkSub(ls,"performance",6)
mkSlider(ls,"smoothness",0,100,CFG.Smoothness,"",function(v) CFG.Smoothness=v end,7)
mkSlider(ls,"prediction",0,100,CFG.Prediction,"",function(v) CFG.Prediction=v end,8)
mkLine(ls,9); mkSub(ls,"checks",10)
mkCheck(ls,"team check",CFG.TeamCheck,function(v) CFG.TeamCheck=v end,11)
mkCheck(ls,"wall check",CFG.WallCheck,function(v) CFG.WallCheck=v end,12)
mkCheck(ls,"dead check",CFG.DeadCheck,function(v) CFG.DeadCheck=v end,13)
mkLine(ls,14); mkSub(ls,"activation",15)
mkMode(ls,16)
mkKeybind(ls,"toggle key",CFG.ToggleKey,function(k) CFG.ToggleKey=k end,17)
mkKeybind(ls,"hold key",CFG.HoldKey,function(k) CFG.HoldKey=k end,18)
mkLine(ls,19); mkSub(ls,"field of view",20)
mkSlider(ls,"fov radius",5,200,CFG.FovRadius," px",function(v) CFG.FovRadius=v end,21)
mkCheck(ls,"show fov",CFG.FovVisible,function(v) CFG.FovVisible=v end,22)
mkColorPicker(ls,"fov color",CFG.FovColor,function(c) CFG.FovColor=c end,23)

local rs=mkPanel(p1,"triggerbot",COL_W+MARGIN*2,MARGIN,COL_W,PH)
mkCheck(rs,"enable triggerbot",CFG.TriggerEnabled,function(v) CFG.TriggerEnabled=v end,1)
mkLine(rs,2); mkSub(rs,"targeting",3)
do
    local trigDropOpen=false; local trigDropFrame=nil
    local f=mkFrame(rs,C.row,1,C.bdr); f.Size=UDim2.new(1,0,0,ROW_H); f.LayoutOrder=4; cr(4,f)
    local lt=mkTxt(f,"target part",C.txtPrim,FS_LABEL); lt.Size=UDim2.new(0.44,0,1,0); lt.Position=UDim2.new(0,8,0,0)
    local selBox=mkFrame(f,C.btn,1,C.bdr); selBox.Size=UDim2.new(0,112,0,17); selBox.Position=UDim2.new(1,-118,0.5,-9); cr(3,selBox)
    local selTxt=mkTxt(selBox,TRIGGER_PARTS[triggerPartIdx].label,C.purple,FS_VALUE,Enum.TextXAlignment.Center); selTxt.Size=UDim2.new(0.82,0,1,0)
    local chev=mkTxt(selBox,"v",C.txtSec,FS_VALUE,Enum.TextXAlignment.Center); chev.Size=UDim2.new(0.18,0,1,0); chev.Position=UDim2.new(0.82,0,0,0)
    local function closeTrigDrop() if trigDropFrame then trigDropFrame:Destroy(); trigDropFrame=nil end; trigDropOpen=false; chev.Text="v" end
    local function openTrigDrop()
        if trigDropOpen then closeTrigDrop(); return end
        closeActiveDropdown(); trigDropOpen=true; activeDropdownClose=closeTrigDrop; chev.Text="^"
        local absPos=selBox.AbsolutePosition; local winPos=win.AbsolutePosition
        local relX=absPos.X-winPos.X; local relY=absPos.Y-winPos.Y+selBox.AbsoluteSize.Y+2
        local listH=#TRIGGER_PARTS*20+2; local listW=selBox.AbsoluteSize.X
        local list=mkFrame(win,C.panel,1,C.bdr)
        list.Size=UDim2.new(0,listW,0,listH); list.Position=UDim2.new(0,relX,0,relY)
        list.ZIndex=50; list.ClipsDescendants=true; cr(4,list); trigDropFrame=list
        local pad=Instance.new("UIPadding",list); pad.PaddingTop=UDim.new(0,1); pad.PaddingBottom=UDim.new(0,1)
        local lay=Instance.new("UIListLayout",list); lay.SortOrder=Enum.SortOrder.LayoutOrder; lay.FillDirection=Enum.FillDirection.Vertical
        for i,entry in ipairs(TRIGGER_PARTS) do
            local isSel=(i==triggerPartIdx)
            local item=Instance.new("TextButton",list)
            item.Size=UDim2.new(1,0,0,20); item.BackgroundColor3=isSel and C.hdr or C.panel
            item.BorderSizePixel=0; item.AutoButtonColor=false; item.Text=""; item.LayoutOrder=i; item.ZIndex=51
            local itxt=mkTxt(item,entry.label,isSel and C.purple or C.txtSec,FS_VALUE,Enum.TextXAlignment.Center)
            itxt.Size=UDim2.new(1,0,1,0); itxt.ZIndex=52
            if i<#TRIGGER_PARTS then local sep=mkFrame(item,C.bdrSub,0); sep.Size=UDim2.new(1,-8,0,1); sep.Position=UDim2.new(0,4,1,-1); sep.ZIndex=52 end
            item.MouseEnter:Connect(function() if i~=triggerPartIdx then item.BackgroundColor3=C.rowHov end end)
            item.MouseLeave:Connect(function() item.BackgroundColor3=isSel and C.hdr or C.panel end)
            item.MouseButton1Click:Connect(function() triggerPartIdx=i; CFG.TriggerPart=entry.key; selTxt.Text=entry.label; closeTrigDrop() end)
        end
        local ov=Instance.new("TextButton",win); ov.Size=UDim2.new(1,0,1,0)
        ov.BackgroundTransparency=1; ov.BorderSizePixel=0; ov.Text=""; ov.ZIndex=49
        ov.MouseButton1Click:Connect(function() closeTrigDrop(); ov:Destroy() end); list.ZIndex=50
    end
    local hit=Instance.new("TextButton",f)
    hit.Size=UDim2.new(1,0,1,0); hit.BackgroundTransparency=1; hit.Text=""; hit.BorderSizePixel=0; hit.ZIndex=6
    hit.MouseButton1Click:Connect(openTrigDrop)
    f.MouseEnter:Connect(function() f.BackgroundColor3=C.rowHov end); f.MouseLeave:Connect(function() f.BackgroundColor3=C.row end)
end
mkLine(rs,5); mkSub(rs,"activation",6)
do
    local f=mkFrame(rs,C.row,1,C.bdr); f.Size=UDim2.new(1,0,0,ROW_H); f.LayoutOrder=7; cr(4,f)
    local lt=mkTxt(f,"mode",C.txtPrim,FS_LABEL); lt.Size=UDim2.new(0.5,0,1,0); lt.Position=UDim2.new(0,8,0,0)
    local kb=mkFrame(f,C.btn,1,C.bdr); kb.Size=UDim2.new(0,90,0,16); kb.Position=UDim2.new(1,-96,0.5,-8); cr(3,kb)
    local mt=mkTxt(kb,CFG.TriggerHold and "hold" or "always",C.purple,FS_VALUE,Enum.TextXAlignment.Center); mt.Size=UDim2.new(1,0,1,0)
    local hit=Instance.new("TextButton",f); hit.Size=UDim2.new(1,0,1,0); hit.BackgroundTransparency=1; hit.Text=""; hit.BorderSizePixel=0; hit.ZIndex=6
    hit.MouseButton1Click:Connect(function() CFG.TriggerHold=not CFG.TriggerHold; mt.Text=CFG.TriggerHold and "hold" or "always" end)
    f.MouseEnter:Connect(function() f.BackgroundColor3=C.rowHov end); f.MouseLeave:Connect(function() f.BackgroundColor3=C.row end)
end
mkKeybind(rs,"hold key",CFG.TriggerKey,function(k) CFG.TriggerKey=k end,8)
mkLine(rs,9); mkSub(rs,"range & timing",10)
mkSlider(rs,"range",1,500,CFG.TriggerRange," st",function(v) CFG.TriggerRange=v end,11)
mkSlider(rs,"delay",0,300,CFG.TriggerDelay," ms",function(v) CFG.TriggerDelay=v end,12)
mkLine(rs,13); mkSub(rs,"checks",14)
mkCheck(rs,"team check",CFG.TriggerTeam,function(v) CFG.TriggerTeam=v end,15)
mkCheck(rs,"wall check",CFG.TriggerWall,function(v) CFG.TriggerWall=v end,16)
mkCheck(rs,"dead check",CFG.TriggerDead,function(v) CFG.TriggerDead=v end,17)
mkCheck(rs,"knife check",CFG.TriggerKnife,function(v) CFG.TriggerKnife=v end,18)

do
    local rg=tabPages[2]; local RCW=math.floor((W-MARGIN*3)/2)
    local rgL=mkPanel(rg,"hitbox & stomp",MARGIN,MARGIN,RCW,PH)
    local rgR=mkPanel(rg,"strafe & anti-lock",RCW+MARGIN*2,MARGIN,RCW,PH)
    mkSub(rgL,"hitbox extender",1)
    mkCheck(rgL,"enable",CFG.HitboxEnabled,function(v) CFG.HitboxEnabled=v; if v then startHitbox() else stopHitbox() end end,2)
    mkSlider(rgL,"size",1,100,CFG.HitboxSize," st",function(v) CFG.HitboxSize=v end,3)
    mkCheck(rgL,"visualise",CFG.HitboxVisual,function(v) CFG.HitboxVisual=v end,4)
    mkSub(rgR,"target strafe",1)
    mkCheck(rgR,"enable",STRAFE.Enabled,function(v) if v then STRAFE.Enabled=v else stopStrafe() end end,2)
    mkSlider(rgR,"intensity",0,500,STRAFE.Intensity,"",function(v) STRAFE.Intensity=v end,3)
    mkLine(rgR,4); mkSub(rgR,"target player",5)
    local strafeListFrame=Instance.new("Frame",rgR)
    strafeListFrame.Size=UDim2.new(1,0,0,0); strafeListFrame.BackgroundTransparency=1
    strafeListFrame.BorderSizePixel=0; strafeListFrame.LayoutOrder=6; strafeListFrame.AutomaticSize=Enum.AutomaticSize.Y
    local slfLayout=Instance.new("UIListLayout",strafeListFrame)
    slfLayout.SortOrder=Enum.SortOrder.LayoutOrder; slfLayout.Padding=UDim.new(0,GAP)
    local function rebuildStrafeList()
        for _,c in ipairs(strafeListFrame:GetChildren()) do if not c:IsA("UIListLayout") then c:Destroy() end end
        local order=1
        for _,p in ipairs(Players:GetPlayers()) do
            if p==LP then continue end
            local row=mkFrame(strafeListFrame,C.row,1,C.bdr)
            row.Size=UDim2.new(1,0,0,ROW_H); row.LayoutOrder=order; cr(4,row)
            local nm=mkTxt(row,p.Name,C.txtPrim,FS_LABEL); nm.Size=UDim2.new(0.45,0,1,0); nm.Position=UDim2.new(0,8,0,0)
            local isTarget=STRAFE.TargetPlayer==p; local isSpec=spectateTarget==p
            local btn=Instance.new("TextButton",row)
            btn.Size=UDim2.new(0,52,0,16); btn.Position=UDim2.new(1,-118,0.5,-8)
            btn.BackgroundColor3=isTarget and C.purple or C.btn; btn.BorderSizePixel=0; btn.AutoButtonColor=false
            btn.Text=isTarget and "orbit" or "lock"; btn.TextColor3=C.txtPrim; btn.Font=FONT; btn.TextSize=FS_VALUE; cr(3,btn)
            btn.MouseButton1Click:Connect(function() if STRAFE.TargetPlayer==p then stopStrafe() else startStrafe(p) end; rebuildStrafeList() end)
            btn.MouseEnter:Connect(function() btn.BackgroundColor3=C.rowHov end)
            btn.MouseLeave:Connect(function() btn.BackgroundColor3=STRAFE.TargetPlayer==p and C.purple or C.btn end)
            local sBtn=Instance.new("TextButton",row)
            sBtn.Size=UDim2.new(0,58,0,16); sBtn.Position=UDim2.new(1,-60,0.5,-8)
            sBtn.BackgroundColor3=isSpec and Color3.fromRGB(0,160,80) or C.btn; sBtn.BorderSizePixel=0; sBtn.AutoButtonColor=false
            sBtn.Text=isSpec and "spec'd" or "spec"; sBtn.TextColor3=C.txtPrim; sBtn.Font=FONT; sBtn.TextSize=FS_VALUE; cr(3,sBtn)
            sBtn.MouseButton1Click:Connect(function() if spectateTarget==p then stopSpectate() else startSpectate(p) end; rebuildStrafeList() end)
            sBtn.MouseEnter:Connect(function() sBtn.BackgroundColor3=C.rowHov end)
            sBtn.MouseLeave:Connect(function() sBtn.BackgroundColor3=spectateTarget==p and Color3.fromRGB(0,160,80) or C.btn end)
            order=order+1
        end
        if order==1 then
            local empty=mkTxt(strafeListFrame,"no other players",C.txtDim,FS_VALUE)
            empty.Size=UDim2.new(1,0,0,ROW_H); empty.LayoutOrder=1
        end
    end
    Players.PlayerAdded:Connect(function() task.wait(0.5); rebuildStrafeList() end)
    Players.PlayerRemoving:Connect(function() task.wait(0.1); rebuildStrafeList() end)
    rebuildStrafeList()
    mkLine(rgR,7); mkSub(rgR,"auto stomp",8)
    mkCheck(rgR,"stomp on knock",STRAFE.AutoStomp,function(v) STRAFE.AutoStomp=v end,9)
    mkCheck(rgR,"no void (clamp y)",STRAFE.NoVoid,function(v) STRAFE.NoVoid=v end,10)
    mkLine(rgR,11); mkSub(rgR,"anti-lock",12)
    mkCheck(rgR,"enable",CFG.AntiLockEnabled,function(v) CFG.AntiLockEnabled=v; if v then startAntiLock() else stopAntiLock() end end,13)
    mkSlider(rgR,"radius",1,100,CFG.AntiLockRadius," st",function(v) CFG.AntiLockRadius=v end,14)
    mkKeybind(rgR,"hold key",CFG.AntiLockKey,function(k) CFG.AntiLockKey=k end,15)
end

do
    local sc=mkPanel(tabPages[3],"coming soon",MARGIN,MARGIN,W-MARGIN*2,PH)
    mkSub(sc,"visuals tab is not yet built.",1)
end

do
    local p_player=tabPages[4]; local COL_W_P=math.floor((W-MARGIN*3)/2)
    local plL=mkPanel(p_player,"movement",MARGIN,MARGIN,COL_W_P,PH)
    local plR=mkPanel(p_player,"fly",COL_W_P+MARGIN*2,MARGIN,COL_W_P,PH)
    mkSub(plL,"walkspeed",1)
    mkCheck(plL,"enable",CFG.WalkEnabled,function(v) CFG.WalkEnabled=v end,2)
    mkSlider(plL,"speed",1,500,CFG.WalkSpeed,"",function(v) CFG.WalkSpeed=v end,3)
    mkKeybind(plL,"toggle key",CFG.WalkToggleKey,function(k) CFG.WalkToggleKey=k end,4)
    do
        local df=mkFrame(plL,C.panel,0); df.Size=UDim2.new(1,0,0,28); df.LayoutOrder=5; df.BorderSizePixel=0
        Instance.new("UICorner",df).CornerRadius=UDim.new(0,4)
        local dl=mkTxt(df,"! fake macro after stomp breaks shift+run",C.txtDim,9)
        dl.Size=UDim2.new(1,-6,1,0); dl.Position=UDim2.new(0,4,0,2); dl.TextWrapped=true; dl.TextYAlignment=Enum.TextYAlignment.Top
    end
    do
        local mf=mkFrame(plL,C.row,1,C.bdr); mf.Size=UDim2.new(1,0,0,ROW_H); mf.LayoutOrder=6; cr(4,mf)
        local ml=mkTxt(mf,"key mode",C.txtPrim,FS_LABEL); ml.Size=UDim2.new(0.5,0,1,0); ml.Position=UDim2.new(0,8,0,0)
        local mb=Instance.new("TextButton",mf); mb.Size=UDim2.new(0,80,0,16); mb.Position=UDim2.new(1,-86,0.5,-8)
        mb.BackgroundColor3=C.btn; mb.BorderSizePixel=1; mb.BorderColor3=C.bdr
        mb.AutoButtonColor=false; mb.Font=FONT; mb.TextSize=FS_VALUE; mb.TextColor3=C.purple; mb.Text=CFG.WalkToggleMode; cr(3,mb)
        mb.MouseButton1Click:Connect(function() CFG.WalkToggleMode=CFG.WalkToggleMode=="hold" and "toggle" or "hold"; mb.Text=CFG.WalkToggleMode end)
    end
    mkLine(plL,7); mkSub(plL,"jumppower",8)
    mkCheck(plL,"enable",CFG.JumpEnabled,function(v) CFG.JumpEnabled=v end,9)
    mkSlider(plL,"power",50,500,CFG.JumpPower,"",function(v) CFG.JumpPower=v end,10)
    mkKeybind(plL,"toggle key",CFG.JumpToggleKey,function(k) CFG.JumpToggleKey=k end,11)
    local TweenService=game:GetService("TweenService")
    local _flyRow,_flySyncFn,_flyCb=mkCheck(plR,"enable fly",CFG.FlyEnabled,function(v)
        CFG.FlyEnabled=v; if v then startFly() else stopFly() end; pcall(animateFlyCheck,v)
    end,1)
    local function animateFlyCheck(on)
        _flySyncFn(on)
        if on and _flyCb then
            _flyCb.BackgroundColor3=Color3.fromRGB(255,255,255)
            TweenService:Create(_flyCb,TweenInfo.new(0.35,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),{BackgroundColor3=Color3.fromRGB(148,0,211)}):Play()
            _flyRow.BackgroundColor3=Color3.fromRGB(80,0,120)
            TweenService:Create(_flyRow,TweenInfo.new(0.4,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),{BackgroundColor3=Color3.fromRGB(46,46,51)}):Play()
        end
    end
    mkKeybind(plR,"toggle key",CFG.FlyToggleKey,function(k) CFG.FlyToggleKey=k end,2)
    mkLine(plR,3); mkSub(plR,"speed",4)
    mkSlider(plR,"fly speed",5,5000,CFG.FlySpeed," st/s",function(v) CFG.FlySpeed=v end,5)
    mkLine(plR,6); mkSub(plR,"keys",7)
    mkKeybind(plR,"up key",CFG.FlyUpKey,function(k) CFG.FlyUpKey=k end,8)
    mkKeybind(plR,"down key",CFG.FlyDownKey,function(k) CFG.FlyDownKey=k end,9)
    mkLine(plR,10); mkSub(plR,"controls",11)
    for i,txt in ipairs({"W/S/A/D move","up key ascend","down key descend"}) do
        local f=Instance.new("Frame",plR); f.Size=UDim2.new(1,0,0,ROW_H)
        f.BackgroundTransparency=1; f.BorderSizePixel=0; f.LayoutOrder=11+i
        local l=mkTxt(f,txt,C.txtDim,FS_VALUE); l.Size=UDim2.new(1,-8,1,0); l.Position=UDim2.new(0,8,0,0)
    end
end

do
    local p3=tabPages[5]; local ms=mkPanel(p3,"misc",MARGIN,MARGIN,W-MARGIN*2,PH)
    mkSub(ms,"menu",1); mkKeybind(ms,"menu key",CFG.MenuKey,function(k) CFG.MenuKey=k end,2)
    mkLine(ms,3); mkSub(ms,"script",4)
    do
        local uf=mkFrame(ms,C.row,1,C.bdr); uf.Size=UDim2.new(1,0,0,ROW_H); uf.LayoutOrder=5; cr(4,uf)
        local uLbl=mkTxt(uf,"unload script",C.txtPrim,FS_LABEL); uLbl.Size=UDim2.new(0.55,0,1,0); uLbl.Position=UDim2.new(0,8,0,0)
        local uBtn=Instance.new("TextButton",uf)
        uBtn.Size=UDim2.new(0,70,0,16); uBtn.Position=UDim2.new(1,-76,0.5,-8)
        uBtn.BackgroundColor3=Color3.fromRGB(180,30,30); uBtn.BorderSizePixel=0; uBtn.AutoButtonColor=false
        uBtn.Text="unload"; uBtn.TextColor3=Color3.fromRGB(255,255,255); uBtn.Font=FONT; uBtn.TextSize=FS_LABEL; cr(4,uBtn)
        uBtn.MouseEnter:Connect(function() uBtn.BackgroundColor3=Color3.fromRGB(220,50,50) end)
        uBtn.MouseLeave:Connect(function() uBtn.BackgroundColor3=Color3.fromRGB(180,30,30) end)
        uBtn.MouseButton1Click:Connect(function() uBtn.Text="unloading.."; task.wait(0.3); unloadScript() end)
        uf.MouseEnter:Connect(function() uf.BackgroundColor3=C.rowHov end)
        uf.MouseLeave:Connect(function() uf.BackgroundColor3=C.row end)
    end
end

do
    local sc=mkPanel(tabPages[6],"coming soon",MARGIN,MARGIN,W-MARGIN*2,PH)
    mkSub(sc,"config tab is not yet built.",1)
end

local fovCircle=Drawing.new("Circle")
fovCircle.Visible=false; fovCircle.Filled=false; fovCircle.Thickness=1; fovCircle.NumSides=64
RunService.RenderStepped:Connect(function()
    local active
    if CFG.HoldMode then
        active=CFG.AimbotEnabled and UserInputService:IsKeyDown(CFG.HoldKey)
    else
        active=CFG.AimbotEnabled and aimbotActive
    end
    fovCircle.Visible=CFG.FovVisible and active and not isFreeCam()
    fovCircle.Color=CFG.FovColor; fovCircle.Radius=CFG.FovRadius
    if fovCircle.Visible then
        local mp=UserInputService:GetMouseLocation()
        fovCircle.Position=Vector2.new(mp.X,mp.Y)
    end
end)

local guiVisible=true
UserInputService.InputBegan:Connect(function(inp,gp)
    if gp then return end
    if inp.UserInputType~=Enum.UserInputType.Keyboard then return end
    local kc=inp.KeyCode
    if CFG.WalkEnabled and CFG.WalkToggleMode=="toggle" and kc==CFG.WalkToggleKey and CFG.WalkToggleKey~=Enum.KeyCode.Unknown then
        walkToggleActive=not walkToggleActive
    end
    if CFG.JumpEnabled and CFG.JumpToggleMode=="toggle" and kc==CFG.JumpToggleKey and CFG.JumpToggleKey~=Enum.KeyCode.Unknown then
        jumpToggleActive=not jumpToggleActive
    end
    if CFG.FlyToggleKey~=Enum.KeyCode.Unknown and kc==CFG.FlyToggleKey then
        if CFG.FlyToggleMode=="toggle" then
            CFG.FlyEnabled=not CFG.FlyEnabled
            if CFG.FlyEnabled then startFly() else stopFly() end
            pcall(animateFlyCheck,CFG.FlyEnabled)
        elseif CFG.FlyToggleMode=="hold" then
            if not CFG.FlyEnabled then CFG.FlyEnabled=true; startFly(); pcall(animateFlyCheck,true) end
        end
    end
    if kc==CFG.MenuKey then guiVisible=not guiVisible; win.Visible=guiVisible; return end
    if not CFG.HoldMode and kc==CFG.ToggleKey then
        if not CFG.AimbotEnabled then return end
        aimbotActive=not aimbotActive
        if not aimbotActive then currentTarget=nil end
    end
end)
UserInputService.InputEnded:Connect(function(i,gp)
    if gp then return end
    if CFG.HoldMode and i.KeyCode==CFG.HoldKey then currentTarget=nil end
    if CFG.FlyToggleMode=="hold" and CFG.FlyToggleKey~=Enum.KeyCode.Unknown and i.KeyCode==CFG.FlyToggleKey then
        CFG.FlyEnabled=false; stopFly(); pcall(animateFlyCheck,false)
    end
end)

print("UDH v1.7  |  RCtrl=menu  CapsLock=toggle")
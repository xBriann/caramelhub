--[[
    CARAMELHUB
    Load:  loadstring(game:HttpGet("YOUR_RAW_URL_HERE"))()
    Toggle: RightShift
    Dependencies: WindUI (fetched at load)
]]

local CHUB_VERSION = "1.0"

-- ============================================================
-- EXECUTOR FLOOR
-- ============================================================
do
    if type(game.HttpGet) ~= "function" then
        pcall(function()
            game.HttpGet = function(_, url)
                if type(HttpGet) == "function" then return HttpGet(url) end
                local fn = http_request or request
                if type(fn) == "function" then
                    local r = fn({ Url = url, Method = "GET" })
                    if type(r) == "string" then return r end
                    return (r and r.Body) or ""
                end
                return game:GetService("HttpService"):GetAsync(url)
            end
        end)
    end

    local missing = {}
    if type(getgenv) ~= "function" then missing[#missing + 1] = "getgenv" end
    if type(loadstring) ~= "function" and type(load) ~= "function" then missing[#missing + 1] = "loadstring" end
    if type(game.HttpGet) ~= "function"
        and type(HttpGet) ~= "function"
        and type(request) ~= "function"
        and type(http_request) ~= "function" then
        missing[#missing + 1] = "no http provider"
    end
    if #missing > 0 then
        warn("[CHUB] unsupported executor — missing: " .. table.concat(missing, ", "))
        return
    end
end

print(string.format("[CHUB] CaramelHUB v%s loading", CHUB_VERSION))

local cloneref = cloneref or clonereference or function(i) return i end
local Players           = cloneref(game:GetService("Players"))
local RunService        = cloneref(game:GetService("RunService"))
local UserInputService  = cloneref(game:GetService("UserInputService"))
local Workspace         = cloneref(game:GetService("Workspace"))
local ReplicatedStorage = cloneref(game:GetService("ReplicatedStorage"))

local LocalPlayer = Players.LocalPlayer

-- ============================================================
-- CONFIG
-- ============================================================
local CFG = {
    CfgVersion      = 2,
    CfgFovFix       = false,
    SilentEnabled   = false,
    SilentKeyHold   = false,
    SilentKey       = Enum.KeyCode.LeftAlt,
    SilentPart      = "Head",
    SilentFOV       = 360,
    SilentVisible   = false,
    SilentTeamCheck = false,
    SilentPredict   = 0.12,
    SilentCircle    = true,

    AimBotEnabled   = false,
    AimBotKeyHold   = true,
    AimBotKey       = Enum.KeyCode.Q,
    AimBotPart      = "Head",
    AimBotFOV       = 420,
    AimBotSmooth    = 18,
    AimBotPredict   = 0.10,
    AimBotVisible   = false,
    AimBotTeam      = false,
    AimBotCircle    = true,
    AimBotMenuPause = true,

    NoRecoil        = false,
    NoCameraKick    = false,
    NoSpread        = false,

    TracerEnabled   = false,
    TracerColor     = Color3.fromRGB(255, 176, 32),
    TracerDuration  = 1.5,
    TracerThickness = 2,

    PotatoGraphics  = false,

    EspEnabled    = false,
    EspBox        = true,
    EspSkeleton   = true,
    EspName       = true,
    EspWeapon     = true,
    EspDistance   = true,
    EspHealth     = true,
    EspTracer     = false,
    EspChams      = false,
    EspChamsColor = Color3.fromRGB(255, 176, 32),
    EspChamsVisible  = Color3.fromRGB(255, 176, 32),
    EspChamsHidden   = Color3.fromRGB(255, 80, 40),
    EspChamsVisAlpha = 0.55,
    EspChamsHideAlpha= 0.65,
    EspChamsOutline  = true,
    EspSmooth     = 28,
    EspOccludeDim = 0.45,
    EspBoxColor   = Color3.fromRGB(255, 176, 32),
    EspSkellyColor= Color3.fromRGB(255, 200, 120),
    EspTextColor  = Color3.fromRGB(255, 255, 255),
    EspMaxDist    = 5000,

    SpinEnabled   = false,
    SpinSpeed     = 720,

    AutoRob       = false,
    RobRange      = 8,
    StashEsp      = false,
    StashColor    = Color3.fromRGB(255, 176, 32),
}

-- ============================================================
-- CONFIG PERSISTENCE
-- ============================================================
local CONFIG_FILE = "caramelhub_config.lua"
local CFG_DEFAULTS = {}
for k, v in pairs(CFG) do CFG_DEFAULTS[k] = v end
local LOADING = false

local function cfgEmit(v)
    local t = typeof(v)
    if t == "boolean" then return v and "true" or "false" end
    if t == "number"  then return string.format("%.6g", v) end
    if t == "string"  then return string.format("%q", v) end
    if t == "Color3" then
        return string.format("Color3.fromRGB(%d, %d, %d)",
            math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5))
    end
    if t == "EnumItem" then
        local enumName, itemName = tostring(v):match("^Enum%.([%w_]+)%.([%w_]+)$")
        if enumName and itemName then
            return "Enum." .. enumName .. "." .. itemName
        end
    end
    return nil
end

local function cfgEnumName(v)
    return tostring(v):match("%.([%w_]+)$") or tostring(v)
end

local function cfgSerialize()
    local keys = {}
    for k in pairs(CFG) do keys[#keys + 1] = k end
    table.sort(keys)
    local out = { "-- caramelhub config. safe to delete.", "return {" }
    for _, k in ipairs(keys) do
        local line = cfgEmit(CFG[k])
        if line then out[#out + 1] = string.format("    %s = %s,", k, line) end
    end
    out[#out + 1] = "}"
    return table.concat(out, "\n") .. "\n"
end

local function cfgReport(msg)
    local g = getgenv and getgenv()
    if g then g.__CHUB_CFG_ERR = msg end
end

local function cfgSave()
    local wf = writefile
    if type(wf) ~= "function" then cfgReport("no writefile"); return end
    local ok, src = pcall(cfgSerialize)
    if not ok then cfgReport("serialise: " .. tostring(src)); return end
    local okw, err = pcall(wf, CONFIG_FILE, src)
    if not okw then cfgReport("write: " .. tostring(err)) end
end

local function cfgLoad()
    if not (readfile and isfile) then return end
    local okExists, exists = pcall(isfile, CONFIG_FILE)
    if not okExists or not exists then return end
    local okRead, src = pcall(readfile, CONFIG_FILE)
    if not okRead or type(src) ~= "string" then return end

    local loader = loadstring or load
    local chunk = loader and loader(src)
    if type(chunk) ~= "function" then return end
    local okRun, saved = pcall(chunk)
    if not okRun or type(saved) ~= "table" then return end

    if tonumber(saved.CfgVersion) ~= CFG.CfgVersion then
        pcall(function() delfile(CONFIG_FILE) end)
        cfgSave()
        return
    end

    LOADING = true
    for k, v in pairs(saved) do
        local cur = CFG[k]
        if cur ~= nil and typeof(v) == typeof(cur) then
            rawset(CFG, k, v)
        end
    end
    LOADING = false

    if (tonumber(CFG.EspSmooth) or 0) < 20 then CFG.EspSmooth = CFG_DEFAULTS.EspSmooth end
    if typeof(CFG.EspChamsVisible) ~= "Color3" then CFG.EspChamsVisible = CFG_DEFAULTS.EspChamsVisible end
    if typeof(CFG.EspChamsHidden) ~= "Color3" then CFG.EspChamsHidden = CFG_DEFAULTS.EspChamsHidden end
    CFG.SilentKeyHold = false
    if not CFG.CfgFovFix then
        if (tonumber(CFG.AimBotFOV) or 0) < 200 then CFG.AimBotFOV = CFG_DEFAULTS.AimBotFOV end
        CFG.AimBotVisible = CFG_DEFAULTS.AimBotVisible
        CFG.CfgFovFix = true
    end
end

local function cfgReset()
    LOADING = true
    for k, v in pairs(CFG_DEFAULTS) do rawset(CFG, k, v) end
    LOADING = false
    cfgSave()
end

cfgLoad()

if isfile and not isfile(CONFIG_FILE) then cfgSave() end

-- ============================================================
-- AIM PARTS + GENV
-- ============================================================
local AIM_PARTS = {
    Head  = "RRHitHead",
    Chest = "Hitbox_Chest",
    Legs  = "Hitbox_Legs",
    fallback = { "RRHitHead", "Hitbox_Chest", "Hitbox_Legs", "Head", "HumanoidRootPart" },
}

local GENV = getgenv and getgenv() or _G
GENV.__CHUB_CFG = CFG
GENV.__CHUB_STATS = GENV.__CHUB_STATS or { castCalls = 0, rewrites = 0, lastAim = 0 }
local DIAG = GENV.__CHUB_DIAG or {}
GENV.__CHUB_DIAG = DIAG

pcall(function() if cleardrawcache then cleardrawcache() end end)

local RUNNING   = true
local CLEANED   = false
local DRAWINGS  = {}
local ESP_CACHE = {}
GENV.__CHUB_ESP = ESP_CACHE
local STASH_OBJS = {}
local STASH_IDLE = false
local RIG_CACHE = setmetatable({}, { __mode = "k" })
local CONNS = {}
local LAST_ROB = 0
local FOV_CIRCLE
local AIM_CIRCLE
local CAM_FRAME = nil
local guiVisible = function() return false end
local AIMBOT_MOUSE_DD

local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(CONNS, c)
    return c
end

-- ============================================================
-- RIG GRAPH
-- ============================================================
local R15_LINKS = {
    {"Head","UpperTorso"}, {"UpperTorso","LowerTorso"},
    {"UpperTorso","LeftUpperArm"}, {"LeftUpperArm","LeftLowerArm"}, {"LeftLowerArm","LeftHand"},
    {"UpperTorso","RightUpperArm"}, {"RightUpperArm","RightLowerArm"}, {"RightLowerArm","RightHand"},
    {"LowerTorso","LeftUpperLeg"}, {"LeftUpperLeg","LeftLowerLeg"}, {"LeftLowerLeg","LeftFoot"},
    {"LowerTorso","RightUpperLeg"}, {"RightUpperLeg","RightLowerLeg"}, {"RightLowerLeg","RightFoot"},
}
local R6_LINKS = {
    {"Head","Torso"},
    {"Torso","Left Arm"}, {"Torso","Right Arm"},
    {"Torso","Left Leg"}, {"Torso","Right Leg"},
}

local function rigInfo(char)
    local cached = RIG_CACHE[char]
    if cached then return cached end
    local isR15 = char:FindFirstChild("UpperTorso") ~= nil
    cached = isR15 and { links = R15_LINKS, r15 = true, parts = {} }
        or { links = R6_LINKS, r15 = false, parts = {} }
    RIG_CACHE[char] = cached
    return cached
end

local function getChar(player)
    local char = player.Character
    if not char or not char:IsDescendantOf(Workspace) then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return nil end
    return char, hum
end

local function rigPart(char, info, name)
    local p = info.parts[name]
    if p and p.Parent == char then return p end
    p = char:FindFirstChild(name)
    info.parts[name] = p
    return p
end

local function rigBox(char, info, root)
    local now = os.clock()
    if not info.boxSize or now - (info.boxAt or 0) > 2 then
        local cf, size = char:GetBoundingBox()
        info.boxSize = size
        info.boxYOff = cf.Position.Y - root.Position.Y
        info.boxAt = now
    end
    local p = root.Position
    return p.X, p.Y + (info.boxYOff or 0), p.Z, info.boxSize
end

local CORNERS = {
    Vector3.new(-1, -1, -1), Vector3.new(-1, -1, 1),
    Vector3.new(-1,  1, -1), Vector3.new(-1,  1, 1),
    Vector3.new( 1, -1, -1), Vector3.new( 1, -1, 1),
    Vector3.new( 1,  1, -1), Vector3.new( 1,  1, 1),
}

local function currentCamera()
    return CAM_FRAME or Workspace.CurrentCamera
end

local function w2s(pos)
    local cam = currentCamera()
    if not cam then return nil, false end
    local sp, onScreen = cam:WorldToViewportPoint(pos)
    if sp.Z <= 0 then return nil, false end
    return Vector2.new(sp.X, sp.Y), onScreen
end

local function viewport()
    local cam = currentCamera()
    return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

local function dim(color, fade)
    if not fade or fade <= 0 then return color end
    return color:Lerp(Color3.new(0, 0, 0), fade)
end

-- ============================================================
-- INPUT
-- ============================================================
local KEY_DOWN = {}

connect(UserInputService.InputBegan, function(input)
    KEY_DOWN[input.KeyCode ~= Enum.KeyCode.Unknown and input.KeyCode or input.UserInputType] = true
end)

connect(UserInputService.InputEnded, function(input)
    local key = input.KeyCode ~= Enum.KeyCode.Unknown and input.KeyCode or input.UserInputType
    KEY_DOWN[key] = nil
end)

connect(UserInputService.WindowFocusReleased, function() table.clear(KEY_DOWN) end)
connect(UserInputService.TextBoxFocusReleased, function() table.clear(KEY_DOWN) end)

local function keyHeld(key)
    if typeof(key) ~= "EnumItem" then return false end
    if KEY_DOWN[key] == true then return true end
    if key.EnumType == Enum.KeyCode then
        return UserInputService:IsKeyDown(key)
    elseif key.EnumType == Enum.UserInputType then
        return UserInputService:IsMouseButtonPressed(key)
    end
    return false
end

GENV.__CHUB_KEYS = KEY_DOWN

local function aimbotKeyDown()
    if not CFG.AimBotKeyHold then return true end
    return keyHeld(CFG.AimBotKey)
end

local function resolveAimKey(value)
    local ok, code = pcall(function() return Enum.KeyCode[value] end)
    if ok and code then return code end
    local ok2, btn = pcall(function() return Enum.UserInputType[value] end)
    if ok2 and btn and btn.Name:find("Mouse") then return btn end
    for _, item in ipairs(Enum.KeyCode:GetEnumItems()) do
        if item.Name == value then return item end
    end
    return Enum.KeyCode.LeftAlt
end

-- ============================================================
-- WEAPON INFO
-- ============================================================
local WEAPON_INFO = nil

local RARITY = {
    [1] = { label = "Common", color = Color3.fromRGB(210, 210, 210) },
    [2] = { label = "Rare",   color = Color3.fromRGB(90, 170, 255) },
    [3] = { label = "Epic",   color = Color3.fromRGB(190, 110, 255) },
    unknown = { label = "Unknown", color = Color3.fromRGB(255, 210, 90) },
}

local function weaponInfoTable()
    if WEAPON_INFO then return WEAPON_INFO end
    WEAPON_INFO = {}
    local rw = ReplicatedStorage:FindFirstChild("RobRunWeapons")
    local models = rw and rw:FindFirstChild("Models")
    if models then
        for _, m in ipairs(models:GetChildren()) do
            WEAPON_INFO[m.Name:lower()] = { name = (m.Name:gsub("_", " ")), tier = nil }
        end
    end
    local config = rw and rw:FindFirstChild("Config")
    if config then
        local ok, cfg = pcall(require, config)
        if ok and type(cfg) == "table" then
            for id, w in pairs(cfg) do
                if type(w) == "table" and type(w.name) == "string" then
                    local key = tostring(w.id or id):lower()
                    WEAPON_INFO[key] = { name = w.name, tier = tonumber(w.tier) }
                end
            end
        end
    end
    return WEAPON_INFO
end

local function weaponLabel(char)
    local id = char:GetAttribute("Weapon")
    if type(id) ~= "string" or id == "" then return nil end
    if id:lower() == "fists" then return "Fists", RARITY[1].color end
    local info = weaponInfoTable()[id:lower()]
    if info then
        local rarity = RARITY[info.tier] or RARITY.unknown
        return info.name, rarity.color
    end
    local pretty = id:gsub("_(%w)", function(c) return " " .. c:upper() end)
    return (pretty:gsub("^(%l)", string.upper)), RARITY.unknown.color
end

-- ============================================================
-- ESP GUI
-- ============================================================
local ESP_GUI = nil

local function espGui()
    if ESP_GUI and ESP_GUI.Parent then return ESP_GUI end
    local parent = (gethui and gethui()) or game:GetService("CoreGui")
    for _, sg in ipairs(parent:GetChildren()) do
        if sg:IsA("ScreenGui") and sg.Name == "CHUB_ESP" then
            pcall(function() sg:Destroy() end)
        end
    end
    ESP_GUI = Instance.new("ScreenGui")
    ESP_GUI.Name = "CHUB_ESP"
    ESP_GUI.ResetOnSpawn = false
    ESP_GUI.IgnoreGuiInset = true
    ESP_GUI.DisplayOrder = 1000
    ESP_GUI.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    ESP_GUI.Enabled = true
    ESP_GUI.Parent = parent
    return ESP_GUI
end

local function espBox(parent, name, z)
    local f = Instance.new("Frame")
    f.Name = name
    f.BackgroundColor3 = Color3.new(1, 1, 1)
    f.BorderSizePixel = 0
    f.Visible = false
    f.ZIndex = z
    f.Parent = parent
    return f
end

local function espText(parent, name, z)
    local t = Instance.new("TextLabel")
    t.Name = name
    t.BackgroundTransparency = 1
    t.AnchorPoint = Vector2.new(0.5, 0.5)
    t.Size = UDim2.fromOffset(260, 16)
    t.Font = Enum.Font.GothamMedium
    t.TextSize = 14
    t.TextStrokeTransparency = 0.45
    t.TextColor3 = Color3.new(1, 1, 1)
    t.Text = ""
    t.Visible = false
    t.ZIndex = z
    t.Parent = parent
    return t
end

local function setText(label, text)
    if label.Text ~= text then label.Text = text end
end

local function setColor(obj, prop, color)
    if obj[prop] ~= color then obj[prop] = color end
end

local function setVisible(obj, visible)
    if obj.Visible ~= visible then obj.Visible = visible end
end

local function setEnabled(obj, enabled)
    if obj.Enabled ~= enabled then obj.Enabled = enabled end
end

local function placeLine(frame, ax, ay, bx, by, thickness)
    local dx, dy = bx - ax, by - ay
    local len = math.sqrt(dx * dx + dy * dy)
    frame.Position = UDim2.fromOffset(ax, ay)
    frame.Size = UDim2.fromOffset(math.max(len, 1), thickness)
    frame.Rotation = math.deg(math.atan2(dy, dx))
end

-- ============================================================
-- VISIBILITY CACHE
-- ============================================================
local VIS = { cache = {}, budget = 0, interval = 0.15, perFrame = 12 }
local VIS_PARAMS = RaycastParams.new()
VIS_PARAMS.FilterType = Enum.RaycastFilterType.Exclude
VIS_PARAMS.IgnoreWater = true

local function visSample(char)
    local cam = currentCamera()
    local root = char:FindFirstChild("HumanoidRootPart")
        or char:FindFirstChild("Torso")
        or char:FindFirstChild("UpperTorso")
    if not cam or not root then return true end
    local origin = cam.CFrame.Position
    local target = root.Position + Vector3.new(0, 1.0, 0)
    local delta = target - origin
    local span = delta.Magnitude
    if span < 0.5 then return true end
    VIS_PARAMS.FilterDescendantsInstances = { char }
    local hit = Workspace:Raycast(origin, delta, VIS_PARAMS)
    if not hit then return true end
    return hit.Distance >= span - 0.75
end

local function visGet(player, char)
    local entry = VIS.cache[player]
    local now = os.clock()
    if entry and now - entry.at < VIS.interval then return entry.visible end
    if VIS.budget <= 0 then return entry and entry.visible or true end
    VIS.budget = VIS.budget - 1
    local ok, visible = pcall(visSample, char)
    if not ok then visible = true end
    VIS.cache[player] = { visible = visible == true, at = now }
    return visible == true
end

-- ============================================================
-- SPINBOT STATE
-- ============================================================
local SPIN = { char = nil, toggle = nil, hum = nil, root = nil, autoRotate = nil,
               angle = 0, anchor = 0, anchorAt = 0, anchorSpeed = 0 }

local function spinRelease()
    if SPIN.hum then
        pcall(function() SPIN.hum.AutoRotate = true end)
    end
    SPIN.hum, SPIN.autoRotate = nil, nil
    SPIN.char, SPIN.root = nil, nil
    SPIN.angle = 0
    SPIN.anchor, SPIN.anchorAt, SPIN.anchorSpeed = 0, 0, 0
end

-- ============================================================
-- ESP RENDERER
-- ============================================================
local ESP_Z = { tracer = 1, box = 2, health = 3, skeleton = 3, name = 4, info = 4 }

local HP_COLOR = {
    red   = Color3.fromRGB(232, 64, 64),
    amber = Color3.fromRGB(255, 176, 32),
    green = Color3.fromRGB(62, 214, 110),
}

local function healthColor(frac)
    if frac < 0.35 then
        return HP_COLOR.red:Lerp(HP_COLOR.amber, math.clamp(frac / 0.35, 0, 1))
    end
    return HP_COLOR.amber:Lerp(HP_COLOR.green, math.clamp((frac - 0.35) / 0.65, 0, 1))
end

local function makeEsp(player)
    local e = { lines = {}, sm = {} }
    local parent = espGui()

    e.box = espBox(parent, "box", ESP_Z.box)
    e.box.BackgroundTransparency = 1
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = e.box
    e.stroke = stroke

    e.name = espText(parent, "name", ESP_Z.name)
    e.name.TextSize = 13
    e.name.Font = Enum.Font.GothamBold

    e.weapon = espText(parent, "weapon", ESP_Z.info)
    e.weapon.TextSize = 12
    e.weapon.Font = Enum.Font.GothamMedium

    e.dist = espText(parent, "dist", ESP_Z.info)
    e.dist.TextSize = 12
    e.dist.Font = Enum.Font.Gotham

    e.hpBg = espBox(parent, "hpbg", ESP_Z.health)
    e.hp   = espBox(parent, "hp", ESP_Z.health + 1)
    e.hpBg.BackgroundColor3 = Color3.fromRGB(18, 18, 18)
    e.hpBg.BackgroundTransparency = 0.25

    local bgCorner = Instance.new("UICorner")
    bgCorner.CornerRadius = UDim.new(1, 0)
    bgCorner.Parent = e.hpBg
    local hpCorner = Instance.new("UICorner")
    hpCorner.CornerRadius = UDim.new(1, 0)
    hpCorner.Parent = e.hp

    e.tracer = espBox(parent, "tracer", ESP_Z.tracer)
    e.tracer.AnchorPoint = Vector2.new(0, 0.5)
    e.tracer.BackgroundTransparency = 0.2

    for i = 1, #R15_LINKS do
        local f = espBox(parent, "sk" .. i, ESP_Z.skeleton)
        f.AnchorPoint = Vector2.new(0, 0.5)
        e.lines[i] = f
    end

    ESP_CACHE[player] = e
    return e
end

-- ============================================================
-- CHAMS
-- ============================================================
local CHAMS = {}
GENV.__CHUB_CHAMS = CHAMS

local function makeChams(player)
    local c = {}
    c.hlVis = Instance.new("Highlight")
    c.hlVis.Name = "CHUB_ChamsVisible"
    c.hlVis.DepthMode = Enum.HighlightDepthMode.Occluded
    c.hlVis.Enabled = false
    c.hlVis.Parent = Workspace

    c.hlHide = Instance.new("Highlight")
    c.hlHide.Name = "CHUB_ChamsHidden"
    c.hlHide.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    c.hlHide.Enabled = false
    c.hlHide.Parent = Workspace

    CHAMS[player] = c
    return c
end

local function destroyChams(player)
    local c = CHAMS[player]
    if not c then return end
    CHAMS[player] = nil
    if c.hlVis then pcall(function() c.hlVis:Destroy() end) end
    if c.hlHide then pcall(function() c.hlHide:Destroy() end) end
end

local function updateChams(player)
    local c = CHAMS[player]
    local char = player.Character
    if not CFG.EspChams or not char or not char.Parent then
        if c then
            c.hlVis.Adornee = nil
            c.hlVis.Enabled = false
            c.hlHide.Adornee = nil
            c.hlHide.Enabled = false
        end
        return
    end
    c = c or makeChams(player)
    local root = char:FindFirstChild("HumanoidRootPart")
        or char:FindFirstChild("Torso")
        or char:FindFirstChild("UpperTorso")
    local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    local dist = (root and myRoot) and (root.Position - myRoot.Position).Magnitude or 0
    local hum = char:FindFirstChildOfClass("Humanoid")
    local on = root ~= nil and dist <= CFG.EspMaxDist and hum ~= nil and hum.Health > 0

    local outline = CFG.EspChamsOutline and 0.1 or 1
    local visAlpha = math.clamp(tonumber(CFG.EspChamsVisAlpha) or 0.55, 0, 0.95)
    local hideAlpha = math.clamp(tonumber(CFG.EspChamsHideAlpha) or 0.65, 0, 0.95)
    local adornee = on and char or nil

    if c.hlVis.Adornee ~= adornee then c.hlVis.Adornee = adornee end
    setColor(c.hlVis, "FillColor", CFG.EspChamsVisible)
    setColor(c.hlVis, "OutlineColor", CFG.EspChamsVisible)
    if c.hlVis.FillTransparency ~= visAlpha then c.hlVis.FillTransparency = visAlpha end
    if c.hlVis.OutlineTransparency ~= outline then c.hlVis.OutlineTransparency = outline end
    setEnabled(c.hlVis, on)

    if c.hlHide.Adornee ~= adornee then c.hlHide.Adornee = adornee end
    setColor(c.hlHide, "FillColor", CFG.EspChamsHidden)
    setColor(c.hlHide, "OutlineColor", CFG.EspChamsHidden)
    if c.hlHide.FillTransparency ~= hideAlpha then c.hlHide.FillTransparency = hideAlpha end
    if c.hlHide.OutlineTransparency ~= outline then c.hlHide.OutlineTransparency = outline end
    setEnabled(c.hlHide, on)
    DIAG.chamsOn = on and 1 or 0
end

local function hideEsp(e)
    if not e or e.hidden then return end
    e.hidden = true
    if e.box then e.box.Visible = false end
    if e.name then e.name.Visible = false end
    if e.dist then e.dist.Visible = false end
    if e.weapon then e.weapon.Visible = false end
    if e.hpBg then e.hpBg.Visible = false end
    if e.hp then e.hp.Visible = false end
    if e.tracer then e.tracer.Visible = false end
    if e.lines then
        for i = 1, #e.lines do e.lines[i].Visible = false end
    end
end

local function destroyEsp(player)
    local e = ESP_CACHE[player]
    if not e then return end
    ESP_CACHE[player] = nil
    VIS.cache[player] = nil
    if e.box then pcall(function() e.box:Destroy() end) end
    if e.name then pcall(function() e.name:Destroy() end) end
    if e.dist then pcall(function() e.dist:Destroy() end) end
    if e.weapon then pcall(function() e.weapon:Destroy() end) end
    if e.hpBg then pcall(function() e.hpBg:Destroy() end) end
    if e.hp then pcall(function() e.hp:Destroy() end) end
    if e.tracer then pcall(function() e.tracer:Destroy() end) end
    if e.lines then
        for i = 1, #e.lines do pcall(function() e.lines[i]:Destroy() end) end
    end
    if e.highlight then pcall(function() e.highlight:Destroy() end) end
    destroyChams(player)
end

local function smoothAlpha(dt)
    local rate = math.max(tonumber(CFG.EspSmooth) or 28, 20)
    return 1 - math.exp(-rate * math.max(dt or 0.016, 0.001))
end

local SNAP_PX = 26

local function updateEsp(player, dt)
    local char, hum = getChar(player)
    local e = ESP_CACHE[player]
    if not char then
        if e then hideEsp(e) end
        return
    end
    e = e or makeEsp(player)
    local root = char:FindFirstChild("HumanoidRootPart")
        or char:FindFirstChild("Torso")
        or char:FindFirstChild("UpperTorso")
    if not root then hideEsp(e) return end

    local myChar = LocalPlayer.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local dist = myRoot and (root.Position - myRoot.Position).Magnitude or 0
    DIAG.dist = math.floor(dist)

    if not CFG.EspEnabled or dist > CFG.EspMaxDist then
        hideEsp(e)
        return
    end

    local info = rigInfo(char)
    local cx, cy, cz, size = rigBox(char, info, root)
    local hx, hy, hz = size.X * 0.5, size.Y * 0.5, size.Z * 0.5
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    local anyOnScreen = false

    for i = 1, 8 do
        local c = CORNERS[i]
        local sp, onScreen = w2s(Vector3.new(cx + hx * c.X, cy + hy * c.Y, cz + hz * c.Z))
        if sp then
            if onScreen then anyOnScreen = true end
            if sp.X < minX then minX = sp.X end
            if sp.X > maxX then maxX = sp.X end
            if sp.Y < minY then minY = sp.Y end
            if sp.Y > maxY then maxY = sp.Y end
        end
    end

    if minX == math.huge then
        hideEsp(e)
        return
    end

    local w, h = maxX - minX, maxY - minY
    local vp = viewport()

    if w > vp.X * 3 or h > vp.Y * 3 then
        hideEsp(e)
        return
    end

    local visible = visGet(player, char)
    local fade = (not visible) and (tonumber(CFG.EspOccludeDim) or 0.45) or 0
    if dist > CFG.EspMaxDist * 0.7 then
        fade = math.min(1, fade + 0.35)
    end

    local now = os.clock()
    local jump = e.sm.x and (math.abs(minX - e.sm.x) > SNAP_PX
        or math.abs(minY - e.sm.y) > SNAP_PX
        or math.abs(w - e.sm.w) > SNAP_PX
        or math.abs(h - e.sm.h) > SNAP_PX)
    if not e.sm.at or now - e.sm.at > 0.4 or jump then
        e.sm.x, e.sm.y, e.sm.w, e.sm.h = minX, minY, w, h
    else
        local k = smoothAlpha(dt)
        e.sm.x = e.sm.x + (minX - e.sm.x) * k
        e.sm.y = e.sm.y + (minY - e.sm.y) * k
        e.sm.w = e.sm.w + (w - e.sm.w) * k
        e.sm.h = e.sm.h + (h - e.sm.h) * k
    end
    e.sm.at = now

    local x, y = e.sm.x, e.sm.y
    local bw, bh = math.max(e.sm.w, 1), math.max(e.sm.h, 1)
    local boxColor = dim(CFG.EspBoxColor, fade)

    if anyOnScreen then
        e.hidden = false
        local hpFrac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)

        setVisible(e.box, CFG.EspBox)
        e.box.Position = UDim2.fromOffset(x, y)
        e.box.Size = UDim2.fromOffset(bw, bh)
        setColor(e.stroke, "Color", boxColor)

        setVisible(e.name, CFG.EspName)
        e.name.Position = UDim2.fromOffset(x + bw * 0.5, y - 13)
        setText(e.name, player.Name)
        setColor(e.name, "TextColor3", dim(CFG.EspTextColor, fade))

        local belowY = y + bh + 12
        local hasWeapon = false
        if CFG.EspWeapon then
            local weapon, weaponColor = weaponLabel(char)
            hasWeapon = weapon ~= nil
            setVisible(e.weapon, hasWeapon)
            if hasWeapon then
                e.weapon.Position = UDim2.fromOffset(x + bw * 0.5, belowY)
                setText(e.weapon, weapon)
                setColor(e.weapon, "TextColor3", dim(weaponColor or RARITY.unknown.color, fade))
                belowY = belowY + 14
            end
        else
            setVisible(e.weapon, false)
        end

        setVisible(e.dist, CFG.EspDistance)
        if CFG.EspDistance then
            e.dist.Position = UDim2.fromOffset(x + bw * 0.5, belowY)
            setText(e.dist, string.format("%d m", math.floor(dist / 3.571)))
            setColor(e.dist, "TextColor3", dim(CFG.EspTextColor, fade))
        end

        local barX, barW = x - 6, 3
        setVisible(e.hpBg, CFG.EspHealth)
        e.hpBg.Position = UDim2.fromOffset(barX, y)
        e.hpBg.Size = UDim2.fromOffset(barW, math.max(bh, 1))

        setVisible(e.hp, CFG.EspHealth)
        if CFG.EspHealth then
            e.hp.Position = UDim2.fromOffset(barX, y + bh * (1 - hpFrac))
            e.hp.Size = UDim2.fromOffset(barW, math.max(bh * hpFrac, 1))
            setColor(e.hp, "BackgroundColor3", healthColor(hpFrac))
        end

        setVisible(e.tracer, CFG.EspTracer)
        if CFG.EspTracer then
            placeLine(e.tracer, vp.X * 0.5, vp.Y, x + bw * 0.5, y + bh, 1)
            setColor(e.tracer, "BackgroundColor3", boxColor)
        end

        local shown = 0
        if CFG.EspSkeleton then
            local skelColor = dim(CFG.EspSkellyColor, fade)
            local limitX, limitY = vp.X * 2, vp.Y * 2
            for i, link in ipairs(info.links) do
                local line = e.lines[i]
                if line then
                    local a = rigPart(char, info, link[1])
                    local b = rigPart(char, info, link[2])
                    local pa, pb
                    if a then pa = w2s(a.Position) end
                    if b then pb = w2s(b.Position) end
                    if pa and pb
                        and pa.X > -vp.X and pa.X < limitX and pa.Y > -vp.Y and pa.Y < limitY
                        and pb.X > -vp.X and pb.X < limitX and pb.Y > -vp.Y and pb.Y < limitY then
                        placeLine(line, pa.X, pa.Y, pb.X, pb.Y, 2)
                        setColor(line, "BackgroundColor3", skelColor)
                        setVisible(line, true)
                        shown = shown + 1
                    else
                        setVisible(line, false)
                    end
                end
            end
        else
            for i = 1, #e.lines do setVisible(e.lines[i], false) end
        end
        DIAG.skelShown = shown
        DIAG.skelPlayer = player.Name
    else
        setVisible(e.box, false)
        setVisible(e.name, false)
        setVisible(e.weapon, false)
        setVisible(e.dist, false)
        setVisible(e.hpBg, false)
        setVisible(e.hp, false)
        for i = 1, #e.lines do setVisible(e.lines[i], false) end

        local cx2 = math.clamp(x + bw * 0.5, -vp.X * 0.5, vp.X * 1.5)
        local cy2 = math.clamp(y + bh * 0.5, -vp.Y * 0.5, vp.Y * 1.5)
        setVisible(e.tracer, CFG.EspTracer)
        if CFG.EspTracer then
            placeLine(e.tracer, vp.X * 0.5, vp.Y, cx2, cy2, 1)
            setColor(e.tracer, "BackgroundColor3", dim(CFG.EspBoxColor, 0.55))
        end
    end
    DIAG.visible = visible and 1 or 0
end

-- ============================================================
-- STASHES
-- ============================================================
local STASH_CACHE = { list = {}, homes = nil, at = 0 }

local function stashScan()
    local out = {}
    local homes = Workspace:FindFirstChild("LS_Homes")
    if not homes then return out, nil end
    for _, home in ipairs(homes:GetChildren()) do
        local stash = home:FindFirstChild("LS_CashStash")
        if stash then
            local body = stash:FindFirstChild("Body")
            if body then
                out[#out + 1] = { model = stash, body = body }
            end
        end
    end
    return out, homes
end

local function findStashes()
    local homes = Workspace:FindFirstChild("LS_Homes")
    local now = os.clock()
    if STASH_CACHE.homes == homes and now - STASH_CACHE.at < 2 then
        return STASH_CACHE.list
    end
    local list
    list, STASH_CACHE.homes = stashScan()
    STASH_CACHE.list = list
    STASH_CACHE.at = now
    return list
end

local function ensureStashGui(idx)
    local d = STASH_OBJS[idx]
    if d then return d end
    local parent = espGui()
    d = {
        box  = espBox(parent, "stash" .. idx, 2),
        text = espText(parent, "stashtext" .. idx, 4),
    }
    d.box.BackgroundTransparency = 1
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = d.box
    d.stroke = stroke
    STASH_OBJS[idx] = d
    return d
end

local function updateStashes()
    if not CFG.StashEsp and not CFG.AutoRob then
        if not STASH_IDLE then
            STASH_IDLE = true
            for i = 1, #STASH_OBJS do
                setVisible(STASH_OBJS[i].box, false)
                setVisible(STASH_OBJS[i].text, false)
            end
        end
        return
    end
    STASH_IDLE = false

    local stashes = findStashes()
    local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")

    for i, s in ipairs(stashes) do
        local d = ensureStashGui(i)
        local sp, onScreen = w2s(s.body.Position)
        local show = CFG.StashEsp and sp ~= nil and onScreen
        setVisible(d.box, show or false)
        setVisible(d.text, show or false)
        if show then
            local boxSize = 26
            d.box.Position = UDim2.fromOffset(sp.X - boxSize * 0.5, sp.Y - boxSize * 0.5)
            d.box.Size = UDim2.fromOffset(boxSize, boxSize)
            setColor(d.stroke, "Color", CFG.StashColor)
            local dist = myRoot and math.floor((s.body.Position - myRoot.Position).Magnitude / 3.571) or 0
            d.text.Position = UDim2.fromOffset(sp.X, sp.Y - boxSize * 0.5 - 9)
            setText(d.text, string.format("STASH  %dm", dist))
            setColor(d.text, "TextColor3", CFG.StashColor)
        end
    end

    for i = #stashes + 1, #STASH_OBJS do
        setVisible(STASH_OBJS[i].box, false)
        setVisible(STASH_OBJS[i].text, false)
    end

    if CFG.AutoRob and myRoot then
        if os.clock() - LAST_ROB >= 0.25 then
            for _, s in ipairs(stashes) do
                if (s.body.Position - myRoot.Position).Magnitude <= CFG.RobRange then
                    for _, prompt in ipairs(s.body:GetChildren()) do
                        if prompt:IsA("ProximityPrompt")
                            and prompt.Name == "RRStashTake"
                            and prompt.Enabled then
                            pcall(fireproximityprompt, prompt)
                        end
                    end
                end
            end
            LAST_ROB = os.clock()
        end
    end
end

-- ============================================================
-- SILENT AIM
-- ============================================================
local AIM_ACTIVE_STATES = {
    [Enum.HumanoidStateType.Running] = true,
    [Enum.HumanoidStateType.RunningNoPhysics] = true,
    [Enum.HumanoidStateType.Jumping] = true,
    [Enum.HumanoidStateType.Landed] = true,
    [Enum.HumanoidStateType.Freefall] = true,
}

local function hitboxOf(char, choice)
    local wanted = AIM_PARTS[choice or CFG.SilentPart]
    if wanted then
        local part = char:FindFirstChild(wanted)
        if part then return part end
    end
    for _, name in ipairs(AIM_PARTS.fallback) do
        local part = char:FindFirstChild(name)
        if part then return part end
    end
    return nil
end

local function visibleFrom(origin, targetChar, part)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = { targetChar }
    if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
    params.FilterDescendantsInstances = ignore
    return Workspace:Raycast(origin, part.Position - origin, params) == nil
end

local function silentAimPoint(origin)
    if not CFG.SilentEnabled then return nil end
    if UserInputService:GetFocusedTextBox() then return nil end
    local cam = currentCamera()
    if not cam then return nil end

    local vp = cam.ViewportSize
    local centre = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local useFov = CFG.SilentFOV < 359

    local best, bestPart, bestChar, bestScore
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            local eligible = true
            if CFG.SilentTeamCheck and player.Team == LocalPlayer.Team then eligible = false end
            if eligible then
                local char, hum = getChar(player)
                if char then
                    local part = hitboxOf(char)
                    if part then
                        local point = part.Position
                        local root = char:FindFirstChild("HumanoidRootPart")
                        if root and CFG.SilentPredict > 0 and AIM_ACTIVE_STATES[hum:GetState()] then
                            point = point + root.AssemblyLinearVelocity * CFG.SilentPredict
                        end

                        local score
                        if useFov then
                            local sp = w2s(point)
                            if sp then
                                local d = (sp - centre).Magnitude
                                score = d <= CFG.SilentFOV and d or nil
                            end
                        else
                            score = (point - origin).Magnitude
                        end

                        if score and (not bestScore or score < bestScore) then
                            if not CFG.SilentVisible
                                or visibleFrom(cam.CFrame.Position, char, part) then
                                best, bestPart, bestChar, bestScore = point, part, char, score
                            end
                        end
                    end
                end
            end
        end
    end
    if not best then return nil end
    return best, bestPart, bestChar
end

-- ============================================================
-- HOOKS (GunFeel)
-- ============================================================
local GunFeel
pcall(function()
    local rw = ReplicatedStorage:FindFirstChild("RobRunWeapons")
    if rw then
        local gf = rw:FindFirstChild("GunFeel")
        if gf then GunFeel = require(gf) end
    end
    if not GunFeel then
        local found = ReplicatedStorage:FindFirstChild("GunFeel", true)
        if found then GunFeel = require(found) end
    end
end)

local ORIGINAL_CAST = GunFeel and GunFeel.castPellet or nil
local bulletEmit

local function baseCast(spec, pelletDir)
    local dir = pelletDir
    if CFG.NoSpread and type(spec) == "table" and typeof(spec.dir) == "Vector3" then
        dir = spec.dir
    end
    local hit = ORIGINAL_CAST(spec, dir)
    if bulletEmit then bulletEmit(spec, dir, hit) end
    return hit
end

local function rawCastPellet(spec, pelletDir)
    local stats = GENV.__CHUB_STATS
    if stats then stats.castCalls = stats.castCalls + 1 end
    if not CFG.SilentEnabled then return baseCast(spec, pelletDir) end
    if type(spec) ~= "table" or typeof(pelletDir) ~= "Vector3" then
        return baseCast(spec, pelletDir)
    end
    local range = spec.range
    if typeof(range) ~= "number" or range <= 0 then return baseCast(spec, pelletDir) end

    local origin = spec.origin + pelletDir * spec.start
    local aim, hitbox, targetChar = silentAimPoint(origin)
    if not aim then return baseCast(spec, pelletDir) end

    local delta = aim - origin
    local dist = delta.Magnitude
    if dist < 0.5 or dist > range then return baseCast(spec, pelletDir) end

    local dir = delta.Unit * range
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = {}
    if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
    params.FilterDescendantsInstances = ignore

    local hit = Workspace:Raycast(origin, dir, params)
    if hit and hit.Instance and hit.Instance:IsDescendantOf(targetChar) then
        if stats then stats.rewrites = stats.rewrites + 1 end
        if bulletEmit then pcall(bulletEmit, spec, dir, hit) end
        return hit, origin
    end
    if CFG.SilentVisible then
        if hit then
            if bulletEmit then pcall(bulletEmit, spec, dir, hit) end
            return hit, origin
        end
        return baseCast(spec, pelletDir)
    end
    if stats then
        stats.rewrites = stats.rewrites + 1
        stats.lastAim = math.floor(dist)
    end
    local aimed = {
        Position = aim,
        Instance = hitbox,
        Normal = -delta.Unit,
        Material = Enum.Material.Plastic,
        Distance = dist,
    }
    if bulletEmit then pcall(bulletEmit, spec, dir, aimed) end
    return aimed, origin
end

local function patchedCastPellet(spec, pelletDir)
    local ok, a, b = pcall(rawCastPellet, spec, pelletDir)
    if ok then return a, b end
    DIAG.castErr = tostring(a)
    local ok2, c, d = pcall(ORIGINAL_CAST, spec, pelletDir)
    if ok2 then
        if bulletEmit then pcall(bulletEmit, spec, pelletDir, c) end
        return c, d
    end
    DIAG.castErr2 = tostring(c)
    return nil
end

local HOOK_INSTALLED = false
if GunFeel and ORIGINAL_CAST then
    local ok, err = pcall(function()
        GunFeel.castPellet = patchedCastPellet
    end)
    HOOK_INSTALLED = ok
    if not ok then warn("[CHUB] silent aim hook failed: " .. tostring(err)) end
end

-- ============================================================
-- NO RECOIL / NO KICK
-- ============================================================
local RECOIL_HOOKED = 0
local RECOIL_ORIG = {}
if GunFeel then
    local originalStep = GunFeel.recoilStep
    local originalShot = GunFeel.recoilShot
    local originalKick = GunFeel.kickShot
    RECOIL_ORIG = {
        recoilStep = originalStep,
        recoilShot = originalShot,
        kickShot   = originalKick,
    }
    local function install(name, fn)
        local ok = pcall(function() GunFeel[name] = fn end)
        if ok then
            RECOIL_HOOKED = RECOIL_HOOKED + 1
        else
            warn("[CHUB] " .. name .. " hook failed")
        end
    end
    if type(originalStep) == "function" then
        install("recoilStep", function(a1, a2)
            if CFG.NoRecoil then return Vector2.zero end
            return originalStep(a1, a2)
        end)
    end
    if type(originalShot) == "function" then
        install("recoilShot", function(a1)
            if CFG.NoRecoil then return end
            return originalShot(a1)
        end)
    end
    if type(originalKick) == "function" then
        install("kickShot", function(a1)
            if CFG.NoRecoil or CFG.NoCameraKick then return end
            return originalKick(a1)
        end)
    end
end

GENV.__CHUB_HOOKS = { cast = HOOK_INSTALLED, recoil = RECOIL_HOOKED }
print(string.format("[CHUB] hooks — castPellet=%s recoil=%s",
    tostring(HOOK_INSTALLED), tostring(RECOIL_HOOKED)))

GENV.__CHUB_KEYSTATE = function()
    return {
        silentKey  = cfgEnumName(CFG.SilentKey),
        silentHold = CFG.SilentKeyHold,
        silentDown = true,
        aimKey     = cfgEnumName(CFG.AimBotKey),
        aimHold    = CFG.AimBotKeyHold,
        aimDown    = aimbotKeyDown(),
        mouse      = typeof(CFG.AimBotKey) == "EnumItem"
                     and CFG.AimBotKey.EnumType == Enum.UserInputType,
    }
end

-- ============================================================
-- AIMBOT (CAMERA)
-- ============================================================
local AIMBOT = { target = nil, part = nil, char = nil, parts = {}, ticks = 0 }
GENV.__CHUB_AIMBOT = AIMBOT

local function aimPart(player, char, choice)
    local rec = AIMBOT.parts[player]
    if rec and rec.char == char and rec.part and rec.part.Parent == char
        and rec.choice == choice then
        return rec.part
    end
    local part = hitboxOf(char, choice)
    AIMBOT.parts[player] = { char = char, part = part, choice = choice }
    return part
end

local function aimbotPick()
    local cam = currentCamera()
    if not cam then return nil end
    local vp = cam.ViewportSize
    local centre = Vector2.new(vp.X * 0.5, vp.Y * 0.5)
    local fov = (tonumber(CFG.AimBotFOV) or 420) * (vp.Y / 1080)
    local predict = tonumber(CFG.AimBotPredict) or 0
    local needVisible = CFG.AimBotVisible
    local myTeam = LocalPlayer.Team

    local best, bestPart, bestChar, bestScore
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            local char = player.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                local skip = CFG.AimBotTeam and player.Team ~= nil and player.Team == myTeam
                if not skip then
                    local part = aimPart(player, char, CFG.AimBotPart)
                    if part then
                        local point = part.Position
                        if predict > 0 then
                            point = point + part.AssemblyLinearVelocity * predict
                        end
                        local sp, onScreen = cam:WorldToViewportPoint(point)
                        if onScreen and sp.Z > 0 then
                            local score = (Vector2.new(sp.X, sp.Y) - centre).Magnitude
                            if score <= fov then
                                if not bestScore or score < bestScore then
                                    if not needVisible or visGet(player, char) then
                                        best, bestPart, bestChar, bestScore = point, part, char, score
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if not best then return nil end
    return best, bestPart, bestChar
end

local function aimbotStep(dt)
    if not CFG.AimBotEnabled then return end
    if CFG.AimBotMenuPause and guiVisible() then return end
    if not aimbotKeyDown() then return end
    AIMBOT.ticks = AIMBOT.ticks + 1
    local cam = currentCamera()
    if not cam then return end
    local point = aimbotPick()
    if not point then return end
    local cur = cam.CFrame
    local target = CFrame.new(cur.Position, point)
    local smooth = math.max(tonumber(CFG.AimBotSmooth) or 18, 1)
    local k = 1 - math.exp(-(60 / smooth) * math.max(dt, 0.001))
    cam.CFrame = cur:Lerp(target, k)
end

-- ============================================================
-- BULLET TRACERS
-- ============================================================
local TRACERS = {}
local TRACER_GUI = nil

local function tracerGui()
    if TRACER_GUI and TRACER_GUI.Parent then return TRACER_GUI end
    local parent = (gethui and gethui()) or game:GetService("CoreGui")
    TRACER_GUI = Instance.new("ScreenGui")
    TRACER_GUI.Name = "CHUB_Tracer"
    TRACER_GUI.ResetOnSpawn = false
    TRACER_GUI.IgnoreGuiInset = true
    TRACER_GUI.DisplayOrder = 999
    TRACER_GUI.Parent = parent
    return TRACER_GUI
end

local function tracerSpawn(from, to, color)
    local gui = tracerGui()
    local f = Instance.new("Frame")
    f.BackgroundColor3 = color
    f.BorderSizePixel = 0
    f.AnchorPoint = Vector2.new(0, 0.5)
    f.BackgroundTransparency = 0.2
    f.ZIndex = 1
    f.Parent = gui
    table.insert(TRACERS, { frame = f, born = os.clock() })
end

local function tracerUpdate()
    local now = os.clock()
    local dur = math.max(tonumber(CFG.TracerDuration) or 1.5, 0.05)
    local i = 1
    while i <= #TRACERS do
        local t = TRACERS[i]
        local age = now - t.born
        if age >= dur then
            pcall(function() t.frame:Destroy() end)
            table.remove(TRACERS, i)
        else
            t.frame.BackgroundTransparency = 0.2 + (age / dur) * 0.8
            i = i + 1
        end
    end
end

bulletEmit = function(spec, dir, hit)
    if not CFG.TracerEnabled then return end
    if not hit or not hit.Position then return end
    local origin
    if type(spec) == "table" and spec.origin then
        origin = spec.origin + dir * (spec.start or 0)
    end
    if not origin then return end
    local a, aOn = w2s(origin)
    local b, bOn = w2s(hit.Position)
    if not a or not b then return end
    if not aOn and not bOn then return end
    tracerSpawn(a, b, CFG.TracerColor)
end

-- ============================================================
-- SPIN IMPL
-- ============================================================
local spinBinder = RunService:BindToRenderStep("CHUB_Spin", Enum.RenderPriority.Camera.Value + 1, function(dt)
    if not CFG.SpinEnabled then
        if SPIN.char then spinRelease() end
        return
    end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root then
        spinRelease()
        return
    end
    if SPIN.char ~= char then
        spinRelease()
        SPIN.char = char
        SPIN.hum = hum
        SPIN.root = root
        SPIN.autoRotate = hum.AutoRotate
        hum.AutoRotate = false
        SPIN.anchorAt = os.clock()
        SPIN.angle = math.atan2(-root.CFrame.LookVector.X, -root.CFrame.LookVector.Z)
    end
    local now = os.clock()
    local speed = (tonumber(CFG.SpinSpeed) or 720) * math.pi / 180
    local target = SPIN.angle + (now - SPIN.anchorAt) * speed
    local pos = root.Position
    root.CFrame = CFrame.new(pos) * CFrame.Angles(0, target, 0)
end)

-- ============================================================
-- MAIN LOOP
-- ============================================================
local lastDt = 0.016
local fpsAccum, fpsFrames, fpsValue = 0, 0, 60

RunService.RenderStepped:Connect(function(dt)
    if not RUNNING then return end
    CAM_FRAME = Workspace.CurrentCamera
    VIS.budget = VIS.perFrame
    lastDt = dt

    fpsAccum = fpsAccum + dt
    fpsFrames = fpsFrames + 1
    if fpsAccum >= 1 then
        fpsValue = math.floor(fpsFrames / fpsAccum)
        fpsAccum, fpsFrames = 0, 0
    end

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            updateEsp(player, dt)
            updateChams(player)
        end
    end

    updateStashes()
    tracerUpdate()
    aimbotStep(dt)

    if CFG.SilentCircle and FOV_CIRCLE then
        local cam = currentCamera()
        if cam and CFG.SilentEnabled then
            local vp = cam.ViewportSize
            local cx, cy = vp.X * 0.5, vp.Y * 0.5
            local r = CFG.SilentFOV < 359 and CFG.SilentFOV or 0
            FOV_CIRCLE.Position = UDim2.fromOffset(cx - r, cy - r)
            FOV_CIRCLE.Size = UDim2.fromOffset(r * 2, r * 2)
            setVisible(FOV_CIRCLE, r > 0)
        else
            setVisible(FOV_CIRCLE, false)
        end
    end

    if CFG.AimBotCircle and AIM_CIRCLE then
        local cam = currentCamera()
        if cam and CFG.AimBotEnabled then
            local vp = cam.ViewportSize
            local cx, cy = vp.X * 0.5, vp.Y * 0.5
            local r = (tonumber(CFG.AimBotFOV) or 420) * (vp.Y / 1080)
            AIM_CIRCLE.Position = UDim2.fromOffset(cx - r, cy - r)
            AIM_CIRCLE.Size = UDim2.fromOffset(r * 2, r * 2)
            setVisible(AIM_CIRCLE, true)
        else
            setVisible(AIM_CIRCLE, false)
        end
    end
end)

-- ============================================================
-- PLAYER LIFECYCLE
-- ============================================================
local function onPlayerAdded(player)
    if player == LocalPlayer then return end
    makeEsp(player)
end

for _, p in ipairs(Players:GetPlayers()) do onPlayerAdded(p) end
connect(Players.PlayerAdded, onPlayerAdded)
connect(Players.PlayerRemoving, function(player)
    destroyEsp(player)
    RIG_CACHE[player.Character or {}] = nil
    AIMBOT.parts[player] = nil
end)

-- ============================================================
-- FOV CIRCLES
-- ============================================================
local function makeCircle(color)
    local gui = espGui()
    local c = Instance.new("Frame")
    c.Name = "FOV"
    c.BackgroundTransparency = 1
    c.BorderSizePixel = 0
    c.Visible = false
    c.ZIndex = 5
    c.Parent = gui
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1
    stroke.Color = color
    stroke.Parent = c
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = c
    return c
end

FOV_CIRCLE = makeCircle(Color3.fromRGB(255, 176, 32))
AIM_CIRCLE = makeCircle(Color3.fromRGB(255, 120, 40))

-- ============================================================
-- WINDUI MENU
-- ============================================================
local WindUI = loadstring(game:HttpGet("https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"))()
local Window = WindUI:CreateWindow({
    Title    = "CaramelHUB",
    Subtitle = "Brian",
    Icon     = "crosshair",
    Author   = "CaramelHUB",
    Folder   = "CaramelHUB",
    Size     = UDim2.fromOffset(580, 460),
    Transparent = true,
    Theme = "Amber",
    User = { Enabled = false, Anonymous = true },
})

local Tabs = {
    Combat = Window:Tab({ Title = "Combat", Icon = "swords" }),
    Visuals = Window:Tab({ Title = "Visuals", Icon = "eye" }),
    Misc = Window:Tab({ Title = "Misc", Icon = "wrench" }),
    Config = Window:Tab({ Title = "Config", Icon = "settings" }),
}

-- Combat
local CombatSection = Tabs.Combat:Section({ Title = "Silent Aim" })
CombatSection:Toggle({
    Title = "Enable Silent Aim",
    Value = CFG.SilentEnabled,
    Callback = function(v) CFG.SilentEnabled = v; cfgSave() end,
})
CombatSection:Dropdown({
    Title = "Hitbox",
    Values = { "Head", "Chest", "Legs" },
    Value = CFG.SilentPart,
    Callback = function(v) CFG.SilentPart = v; cfgSave() end,
})
CombatSection:Slider({
    Title = "FOV (radius)",
    Value = { Min = 0, Max = 360, Default = CFG.SilentFOV },
    Callback = function(v) CFG.SilentFOV = v; cfgSave() end,
})
CombatSection:Toggle({
    Title = "Visible Only",
    Value = CFG.SilentVisible,
    Callback = function(v) CFG.SilentVisible = v; cfgSave() end,
})
CombatSection:Toggle({
    Title = "Team Check",
    Value = CFG.SilentTeamCheck,
    Callback = function(v) CFG.SilentTeamCheck = v; cfgSave() end,
})
CombatSection:Slider({
    Title = "Prediction",
    Value = { Min = 0, Max = 0.5, Default = CFG.SilentPredict, Rounding = 2 },
    Callback = function(v) CFG.SilentPredict = v; cfgSave() end,
})
CombatSection:Toggle({
    Title = "Draw FOV Circle",
    Value = CFG.SilentCircle,
    Callback = function(v) CFG.SilentCircle = v; cfgSave() end,
})

local AimSection = Tabs.Combat:Section({ Title = "Camera Aimbot" })
AimSection:Toggle({
    Title = "Enable Aimbot",
    Value = CFG.AimBotEnabled,
    Callback = function(v) CFG.AimBotEnabled = v; cfgSave() end,
})
AIMBOT_MOUSE_DD = AimSection:Keybind({
    Title = "Aim Key",
    Value = cfgEnumName(CFG.AimBotKey),
    Callback = function(v) CFG.AimBotKey = resolveAimKey(v); cfgSave() end,
})
AimSection:Toggle({
    Title = "Key Hold",
    Value = CFG.AimBotKeyHold,
    Callback = function(v) CFG.AimBotKeyHold = v; cfgSave() end,
})
AimSection:Dropdown({
    Title = "Hitbox",
    Values = { "Head", "Chest", "Legs" },
    Value = CFG.AimBotPart,
    Callback = function(v) CFG.AimBotPart = v; cfgSave() end,
})
AimSection:Slider({
    Title = "FOV (px @1080p)",
    Value = { Min = 40, Max = 900, Default = CFG.AimBotFOV },
    Callback = function(v) CFG.AimBotFOV = v; cfgSave() end,
})
AimSection:Slider({
    Title = "Smoothing",
    Value = { Min = 1, Max = 60, Default = CFG.AimBotSmooth },
    Callback = function(v) CFG.AimBotSmooth = v; cfgSave() end,
})
AimSection:Slider({
    Title = "Prediction",
    Value = { Min = 0, Max = 0.4, Default = CFG.AimBotPredict, Rounding = 2 },
    Callback = function(v) CFG.AimBotPredict = v; cfgSave() end,
})
AimSection:Toggle({
    Title = "Visible Only",
    Value = CFG.AimBotVisible,
    Callback = function(v) CFG.AimBotVisible = v; cfgSave() end,
})
AimSection:Toggle({
    Title = "Team Check",
    Value = CFG.AimBotTeam,
    Callback = function(v) CFG.AimBotTeam = v; cfgSave() end,
})
AimSection:Toggle({
    Title = "Draw FOV Circle",
    Value = CFG.AimBotCircle,
    Callback = function(v) CFG.AimBotCircle = v; cfgSave() end,
})
AimSection:Toggle({
    Title = "Pause While Menu Open",
    Value = CFG.AimBotMenuPause,
    Callback = function(v) CFG.AimBotMenuPause = v; cfgSave() end,
})

local FeelSection = Tabs.Combat:Section({ Title = "Weapon Feel" })
FeelSection:Toggle({
    Title = "No Recoil",
    Value = CFG.NoRecoil,
    Callback = function(v) CFG.NoRecoil = v; cfgSave() end,
})
FeelSection:Toggle({
    Title = "No Camera Kick",
    Value = CFG.NoCameraKick,
    Callback = function(v) CFG.NoCameraKick = v; cfgSave() end,
})
FeelSection:Toggle({
    Title = "No Spread",
    Value = CFG.NoSpread,
    Callback = function(v) CFG.NoSpread = v; cfgSave() end,
})

-- Visuals
local EspSection = Tabs.Visuals:Section({ Title = "Player ESP" })
EspSection:Toggle({
    Title = "Enable ESP",
    Value = CFG.EspEnabled,
    Callback = function(v) CFG.EspEnabled = v; cfgSave() end,
})
EspSection:Toggle({
    Title = "Box",
    Value = CFG.EspBox,
    Callback = function(v) CFG.EspBox = v; cfgSave() end,
})
EspSection:Toggle({
    Title = "Skeleton",
    Value = CFG.EspSkeleton,
    Callback = function(v) CFG.EspSkeleton = v; cfgSave() end,
})
EspSection:Toggle({
    Title = "Name",
    Value = CFG.EspName,
    Callback = function(v) CFG.EspName = v; cfgSave() end,
})
EspSection:Toggle({
    Title = "Weapon",
    Value = CFG.EspWeapon,
    Callback = function(v) CFG.EspWeapon = v; cfgSave() end,
})
EspSection:Toggle({
    Title = "Distance",
    Value = CFG.EspDistance,
    Callback = function(v) CFG.EspDistance = v; cfgSave() end,
})
EspSection:Toggle({
    Title = "Health Bar",
    Value = CFG.EspHealth,
    Callback = function(v) CFG.EspHealth = v; cfgSave() end,
})
EspSection:Toggle({
    Title = "Tracer",
    Value = CFG.EspTracer,
    Callback = function(v) CFG.EspTracer = v; cfgSave() end,
})
EspSection:Slider({
    Title = "Max Distance",
    Value = { Min = 200, Max = 10000, Default = CFG.EspMaxDist },
    Callback = function(v) CFG.EspMaxDist = v; cfgSave() end,
})
EspSection:Slider({
    Title = "Smoothing",
    Value = { Min = 20, Max = 60, Default = CFG.EspSmooth },
    Callback = function(v) CFG.EspSmooth = v; cfgSave() end,
})
EspSection:Slider({
    Title = "Occlusion Dim",
    Value = { Min = 0, Max = 1, Default = CFG.EspOccludeDim, Rounding = 2 },
    Callback = function(v) CFG.EspOccludeDim = v; cfgSave() end,
})

local ChamsSection = Tabs.Visuals:Section({ Title = "Chams" })
ChamsSection:Toggle({
    Title = "Enable Chams",
    Value = CFG.EspChams,
    Callback = function(v) CFG.EspChams = v; cfgSave() end,
})
ChamsSection:Colorpicker({
    Title = "Visible Color",
    Value = CFG.EspChamsVisible,
    Callback = function(v) CFG.EspChamsVisible = v; cfgSave() end,
})
ChamsSection:Colorpicker({
    Title = "Hidden Color",
    Value = CFG.EspChamsHidden,
    Callback = function(v) CFG.EspChamsHidden = v; cfgSave() end,
})
ChamsSection:Slider({
    Title = "Visible Alpha",
    Value = { Min = 0, Max = 0.95, Default = CFG.EspChamsVisAlpha, Rounding = 2 },
    Callback = function(v) CFG.EspChamsVisAlpha = v; cfgSave() end,
})
ChamsSection:Slider({
    Title = "Hidden Alpha",
    Value = { Min = 0, Max = 0.95, Default = CFG.EspChamsHideAlpha, Rounding = 2 },
    Callback = function(v) CFG.EspChamsHideAlpha = v; cfgSave() end,
})
ChamsSection:Toggle({
    Title = "Outline",
    Value = CFG.EspChamsOutline,
    Callback = function(v) CFG.EspChamsOutline = v; cfgSave() end,
})

local TracerSection = Tabs.Visuals:Section({ Title = "Bullet Tracers" })
TracerSection:Toggle({
    Title = "Enable Tracers",
    Value = CFG.TracerEnabled,
    Callback = function(v) CFG.TracerEnabled = v; cfgSave() end,
})
TracerSection:Colorpicker({
    Title = "Color",
    Value = CFG.TracerColor,
    Callback = function(v) CFG.TracerColor = v; cfgSave() end,
})
TracerSection:Slider({
    Title = "Duration",
    Value = { Min = 0.2, Max = 3, Default = CFG.TracerDuration, Rounding = 2 },
    Callback = function(v) CFG.TracerDuration = v; cfgSave() end,
})
TracerSection:Slider({
    Title = "Thickness",
    Value = { Min = 1, Max = 4, Default = CFG.TracerThickness },
    Callback = function(v) CFG.TracerThickness = v; cfgSave() end,
})

-- Misc
local RobSection = Tabs.Misc:Section({ Title = "Auto Rob" })
RobSection:Toggle({
    Title = "Enable Auto Rob",
    Value = CFG.AutoRob,
    Callback = function(v) CFG.AutoRob = v; cfgSave() end,
})
RobSection:Slider({
    Title = "Range",
    Value = { Min = 2, Max = 20, Default = CFG.RobRange },
    Callback = function(v) CFG.RobRange = v; cfgSave() end,
})
RobSection:Toggle({
    Title = "Stash ESP",
    Value = CFG.StashEsp,
    Callback = function(v) CFG.StashEsp = v; cfgSave() end,
})
RobSection:Colorpicker({
    Title = "Stash Color",
    Value = CFG.StashColor,
    Callback = function(v) CFG.StashColor = v; cfgSave() end,
})

local SpinSection = Tabs.Misc:Section({ Title = "Spinbot" })
SpinSection:Toggle({
    Title = "Enable Spin",
    Value = CFG.SpinEnabled,
    Callback = function(v) CFG.SpinEnabled = v; cfgSave() end,
})
SpinSection:Slider({
    Title = "Speed (deg/s)",
    Value = { Min = 180, Max = 1440, Default = CFG.SpinSpeed },
    Callback = function(v) CFG.SpinSpeed = v; cfgSave() end,
})

local GraphicsSection = Tabs.Misc:Section({ Title = "Graphics" })
GraphicsSection:Toggle({
    Title = "Potato Graphics",
    Value = CFG.PotatoGraphics,
    Callback = function(v)
        CFG.PotatoGraphics = v
        if v then
            settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
            for _, obj in ipairs(Workspace:GetDescendants()) do
                if obj:IsA("ParticleEmitter") or obj:IsA("Smoke") then
                    obj.Enabled = false
                end
            end
        else
            settings().Rendering.QualityLevel = Enum.QualityLevel.Level10
        end
        cfgSave()
    end,
})

-- Config
local ConfigSection = Tabs.Config:Section({ Title = "Config" })
ConfigSection:Button({
    Title = "Save Config",
    Callback = function() cfgSave() end,
})
ConfigSection:Button({
    Title = "Reset Config",
    Callback = function()
        cfgReset()
        WindUI:Notify({ Title = "CaramelHUB", Content = "Config reset to defaults", Icon = "check" })
    end,
})
ConfigSection:Button({
    Title = "Clear Drawings",
    Callback = function()
        for _, e in pairs(ESP_CACHE) do
            if e.box then e.box:Destroy() end
        end
        pcall(function() cleardrawcache() end)
    end,
})

-- Toggle window
guiVisible = function()
    return Window and Window.Visible or false
end

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        if Window then
            Window.Visible = not Window.Visible
        end
    end
end)

-- Cleanup Function (Replacing OnClose)
local function cleanup()
    RUNNING = false
    CLEANED = true
    for _, c in ipairs(CONNS) do pcall(function() c:Disconnect() end) end
    pcall(function() RunService:UnbindFromRenderStep("CHUB_Spin") end)
    for _, e in pairs(ESP_CACHE) do
        for _, k in pairs(e) do
            if typeof(k) == "Instance" then pcall(function() k:Destroy() end) end
        end
    end
    for _, c in pairs(CHAMS) do
        if c.hlVis then c.hlVis:Destroy() end
        if c.hlHide then c.hlHide:Destroy() end
    end
    for _, t in ipairs(TRACERS) do pcall(function() t.frame:Destroy() end) end
    if ESP_GUI then ESP_GUI:Destroy() end
    if TRACER_GUI then TRACER_GUI:Destroy() end
end

if type(Window.OnDestroy) == "function" then
    Window:OnDestroy(cleanup)
else
    local oldDestroy = Window.Destroy
    Window.Destroy = function(...)
        cleanup()
        if type(oldDestroy) == "function" then return oldDestroy(...) end
    end
end

print(string.format("[CHUB] CaramelHUB v%s loaded", CHUB_VERSION))

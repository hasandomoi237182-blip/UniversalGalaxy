--[[
  UNIVERSAL GALAXY v2 | Roblox client-side utility UI
  Target: Roblox client, executor environment that permits LocalPlayer scripts
  Dependencies: Roblox built-in services only (no external libraries)
  Notes: client-side WalkSpeed changes may be corrected by server-side game logic.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Stats = game:GetService("Stats")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

-- Wait for the client player: some executors inject before LocalPlayer is ready.
local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait(0.1)
    LocalPlayer = Players.LocalPlayer
end
local Camera = Workspace.CurrentCamera
local originalCameraMode = LocalPlayer.CameraMode
local originalCameraMinZoom = LocalPlayer.CameraMinZoomDistance
local originalCameraMaxZoom = LocalPlayer.CameraMaxZoomDistance
local originalCameraFOV = Camera and Camera.FieldOfView or 70
local originalWalkSpeed = nil
local globalConnections = {}
local crosshairDirty = false

local CONFIG = {
    Aim = { Enabled = false, Hold = true, FOV = 120, Smoothness = 0.18, MaxDistance = 1000, Prediction = 0.12, TeamCheck = true, VisibleOnly = false, Aim360 = false, AutoFire = false },
    ESP = { Enabled = false, Names = true, Distance = true, Health = true, TeamCheck = false, Tracers = false, LookDirection = false, NPCEnabled = false, NPCTracers = false, NPCArrows = false, NPCMaxDistance = 1500, ArrowSize = 18, DirectionLength = 8, DirectionThickness = 2, TracerThickness = 2, Chams = true, Boxes = false, Skeletons = false, SkeletonColor = "Cyan", SkeletonThickness = 2, MaxDistance = 1500, TextSize = 14, TextColor = "White", TextTransparency = 0, ChamsTransparency = 78 },
    World = { Preset = "Day", ClockHour = 13.5, SkyColor = "Blue", SkyboxPreset = "Default", CustomSkybox = false, Particles = "Off", ParticleColor = "Cyan", ParticleRate = 35, WorldTint = false },
    Optimizer = { Enabled = false, Potato = true, DisableParticles = true, DisablePostFX = true, DisableShadows = true },
    Hitboxes = { Enabled = false, HeadEnabled = true, TorsoEnabled = true, HeadScale = 1.5, TorsoScale = 1.5 },
    Visuals = { CameraFOV = 70, ZoomEnabled = true, ZoomFOV = 28, ZoomKey = Enum.KeyCode.Z, ZoomActive = false, FirstPerson = false, ThirdPerson = false, ThirdPersonDistance = 12, StretchEnabled = false, StretchFOV = 85, Crosshair = true, CrosshairStyle = "Plus", CrosshairSize = 24, CrosshairGap = 5, CrosshairThickness = 2, CrosshairColor = "Cyan", CrosshairDot = false, CrosshairRotation = 0, CrosshairSpin = false, CrosshairSpinSpeed = 120, CrosshairRainbow = false, CrosshairRainbowSpeed = 0.65, CrosshairDotColor = "Pink", CrosshairDotSize = 4, CrosshairDotTransparency = 0, MenuStyle = "Galaxy", MenuLayout = "Classic", Accent = "Nebula", UIScale = 1, Watermark = true, CosmeticColor = "Cyan", AngelWings = false, ChinaHat = false, Halo = false, AngelWingsColor = "Purple", AngelWingsTransparency = 0, ChinaHatColor = "Gold", ChinaHatTransparency = 0, HaloColor = "Cyan", HaloTransparency = 0, BulletTracer = false, BulletTracerColor = "Cyan", BulletTracerLifetime = 0.7, BulletTracerWidth = 0.16, ViewModelChams = false, WeaponChams = false, PlayerChams = false, ViewModelColor = "Cyan", ViewModelTransparency = 35 },
    Movement = { Enabled = false, WalkSpeed = 24, NoClip = false, Fly = false, FlySpeed = 55 },
    SilentAim = { Enabled = false, FOV = 120, MaxDistance = 1000, Prediction = 0.12, TeamCheck = true },
    HitSound = { Enabled = false, Preset = "Pop", SoundId = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.7, PlaybackSpeed = 1.0 },
    MenuKey = Enum.KeyCode.RightShift,
}


-- Local CFG persistence. Uses a plain file rather than a hardware fingerprint.
local HttpService = game:GetService("HttpService")
local CFG_PATH = "UniversalGalaxy/default.json"
local loadedBindNames = nil
local BINDS = nil
local function cfgSnapshot()
    local binds = loadedBindNames or {}
    if BINDS then
        binds = {}
        for key, value in pairs(BINDS) do binds[key] = value.Name end
    end
    return {
        Aim = CONFIG.Aim, SilentAim = CONFIG.SilentAim, HitSound = CONFIG.HitSound,
        ESP = CONFIG.ESP, Hitboxes = CONFIG.Hitboxes, Movement = CONFIG.Movement, Visuals = CONFIG.Visuals, World = CONFIG.World, Optimizer = CONFIG.Optimizer,
        Binds = binds,
    }
end
local function applyConfigTable(data)
    if type(data) ~= "table" then return false end
    for _, group in ipairs({"Aim", "SilentAim", "HitSound", "ESP", "Hitboxes", "Movement", "Visuals", "World", "Optimizer"}) do
        if type(data[group]) == "table" then
            for k, v in pairs(data[group]) do
                if CONFIG[group][k] ~= nil and type(CONFIG[group][k]) == type(v) then
                    CONFIG[group][k] = v
                end
            end
        end
    end
    if type(data.Binds) == "table" then loadedBindNames = data.Binds end
    return true
end
local function ensureCfgFolder()
    if type(isfolder) == "function" and type(makefolder) == "function" then
        local ok, exists = pcall(isfolder, "UniversalGalaxy")
        if ok and not exists then pcall(makefolder, "UniversalGalaxy") end
    end
end
local function saveConfig()
    if type(writefile) ~= "function" then return false end
    ensureCfgFolder()
    local ok, encoded = pcall(function() return HttpService:JSONEncode(cfgSnapshot()) end)
    if not ok then return false end
    local saved = pcall(writefile, CFG_PATH, encoded)
    return saved
end
local function loadConfig()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then return false end
    local ok, exists = pcall(isfile, CFG_PATH)
    if not ok or not exists then return false end
    local readOk, raw = pcall(readfile, CFG_PATH)
    if not readOk then return false end
    local decodeOk, data = pcall(function() return HttpService:JSONDecode(raw) end)
    return decodeOk and applyConfigTable(data) or false
end

-- Restore values before controls are built so their initial states match the CFG.
loadConfig()

local COLORS = {
    Background = Color3.fromRGB(13, 13, 14),
    Panel = Color3.fromRGB(25, 25, 27),
    Panel2 = Color3.fromRGB(34, 35, 38),
    Purple = Color3.fromRGB(83, 145, 232),
    Pink = Color3.fromRGB(112, 177, 255),
    Cyan = Color3.fromRGB(100, 165, 255),
    Text = Color3.fromRGB(238, 240, 244),
    Muted = Color3.fromRGB(164, 167, 174),
    Green = Color3.fromRGB(93, 220, 132),
}

local function make(className, props, parent)
    local obj = Instance.new(className)
    for key, value in pairs(props or {}) do obj[key] = value end
    obj.Parent = parent
    return obj
end

local function corner(parent, radius)
    make("UICorner", { CornerRadius = UDim.new(0, radius or 10) }, parent)
end

local function stroke(parent, color, transparency, thickness)
    return make("UIStroke", {
        Color = color or COLORS.Purple,
        Transparency = transparency or 0.25,
        Thickness = thickness or 1,
    }, parent)
end

local function tween(object, duration, props)
    local t = TweenService:Create(object, TweenInfo.new(duration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
    t:Play()
    return t
end

-- Choose an executor-friendly GUI container. Some executors hide ScreenGuis
-- parented to PlayerGui; gethui is preferred, with safe fallbacks.
local playerGui = LocalPlayer:WaitForChild("PlayerGui")
local guiParent = nil
if type(gethui) == "function" then
    local ok, result = pcall(gethui)
    if ok and result then guiParent = result end
end
if not guiParent then guiParent = playerGui end
if not guiParent then
    local ok, result = pcall(function() return game:GetService("CoreGui") end)
    if ok and result then guiParent = result end
end

-- Remove earlier copies from both common containers.
for _, container in ipairs({guiParent, playerGui}) do
    local old = container:FindFirstChild("UniversalGalaxy")
    if old then pcall(function() old:Destroy() end) end
end

local gui = make("ScreenGui", {
    Name = "UniversalGalaxy",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Global,
    DisplayOrder = 2147483647,
}, guiParent)

-- Lightweight client watermark: FPS is measured locally; ping is read from Roblox Stats.
local watermark = make("Frame", {
    Name = "GGcheatsWatermark", AnchorPoint = Vector2.new(1, 0),
    Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(250, 34),
    BackgroundColor3 = COLORS.Background, BackgroundTransparency = 0.12,
    BorderSizePixel = 0, ZIndex = 20,
}, gui)
corner(watermark, 9)
stroke(watermark, COLORS.Purple, 0.2, 1)
watermark.Visible = CONFIG.Visuals.Watermark ~= false
local watermarkLabel = make("TextLabel", {
    BackgroundTransparency = 1, Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(8, 0),
    Font = Enum.Font.GothamBold, Text = "GGcheatsClient  |  FPS: --  |  Ping: -- ms",
    TextColor3 = COLORS.Text, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center,
    ZIndex = 21,
}, watermark)

local main = make("Frame", {
    Name = "Main",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(920, 620),
    BackgroundColor3 = COLORS.Background,
    BorderSizePixel = 0,
    -- Safe boot: show the window as soon as its Instance exists.
    -- If a later optional module errors, the menu will not remain hidden.
    Visible = true,
}, gui)
local mainScale = make("UIScale", { Scale = CONFIG.Visuals.UIScale or 1 }, main)
corner(main, 16)
stroke(main, COLORS.Purple, 0.12, 1.4)
make("UIGradient", {
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(30, 31, 34)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(13, 13, 14)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(25, 27, 31)),
    }),
    Rotation = 25,
}, main)

-- Ambient moving glow.
local glow = make("Frame", {
    Name = "Glow", BackgroundColor3 = COLORS.Purple, BackgroundTransparency = 0.91,
    BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3), Position = UDim2.new(0, 0, 0, 0),
}, main)
corner(glow, 4)
local glowGradient = make("UIGradient", {
    Color = ColorSequence.new(COLORS.Cyan, COLORS.Pink), Rotation = 0,
}, glow)

local top = make("Frame", {
    Name = "Topbar", BackgroundTransparency = 1, Size = UDim2.new(1, -28, 0, 64),
    Position = UDim2.fromOffset(14, 10),
}, main)
local title = make("TextLabel", {
    BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 1), Size = UDim2.new(1, -100, 0, 30),
    Font = Enum.Font.GothamBlack, Text = "UNIVERSAL GALAXY", TextColor3 = COLORS.Text,
    TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left,
}, top)
local subtitle = make("TextLabel", {
    BackgroundTransparency = 1, Position = UDim2.fromOffset(5, 32), Size = UDim2.new(1, -100, 0, 18),
    Font = Enum.Font.GothamMedium, Text = "ROB RUSH CLIENT  •  VISUAL & HUD TOOLS", TextColor3 = COLORS.Muted,
    TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left,
}, top)
local close = make("TextButton", {
    Name = "Close", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 2),
    Size = UDim2.fromOffset(34, 30), BackgroundColor3 = COLORS.Panel2, BorderSizePixel = 0,
    Text = "×", TextColor3 = COLORS.Text, Font = Enum.Font.GothamBold, TextSize = 22,
    AutoButtonColor = false,
}, top)
corner(close, 9)

local sidebar = make("Frame", {
    Name = "Sidebar", Position = UDim2.fromOffset(14, 82), Size = UDim2.fromOffset(104, 510),
    BackgroundColor3 = COLORS.Panel, BorderSizePixel = 0,
}, main)
corner(sidebar, 12)

local content = make("Frame", {
    Name = "Content", Position = UDim2.fromOffset(130, 82), Size = UDim2.new(1, -144, 1, -98),
    BackgroundColor3 = COLORS.Panel, BorderSizePixel = 0,
}, main)
corner(content, 12)

local pages, tabButtons = {}, {}
local currentPage
local function setPage(name)
    for pageName, page in pairs(pages) do page.Visible = pageName == name end
    for tabName, button in pairs(tabButtons) do
        tween(button, 0.16, {
            BackgroundColor3 = tabName == name and COLORS.Panel2 or COLORS.Panel,
            TextColor3 = tabName == name and COLORS.Text or COLORS.Muted,
        })
    end
    currentPage = name
end

local function createPage(name)
    local page = make("ScrollingFrame", {
        Name = name, Visible = false, BackgroundTransparency = 1, BorderSizePixel = 0,
        Size = UDim2.new(1, -18, 1, -18), Position = UDim2.fromOffset(9, 9),
        CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 3, ScrollBarImageColor3 = COLORS.Purple,
    }, content)
    make("UIListLayout", { Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder }, page)
    pages[name] = page
    local tab = make("TextButton", {
        Name = name .. "Tab", Size = UDim2.new(1, -12, 0, 46), Position = UDim2.fromOffset(6, 0),
        BackgroundColor3 = COLORS.Panel, BorderSizePixel = 0, AutoButtonColor = false,
        Text = ({Main="⌂  Combat", Visuals="◉  Visuals", ["Custom Crosshair"]="✣  Crosshair", Hitboxes="▣  Hitboxes", World="✧  World", Movement="▤  Movement", Settings="⚙  Settings"})[name] or name, TextColor3 = COLORS.Muted, TextSize = 11,
        Font = Enum.Font.GothamSemibold, TextXAlignment = Enum.TextXAlignment.Center,
    }, sidebar)
    corner(tab, 9)
    tab.Activated:Connect(function() setPage(name) end)
    tabButtons[name] = tab
    return page
end

local function section(parent, text)
    local label = make("TextLabel", {
        BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 22),
        Font = Enum.Font.GothamBold, Text = string.upper(text), TextColor3 = COLORS.Cyan,
        TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left,
    }, parent)
    return label
end

local function toggle(parent, labelText, initial, callback)
    local row = make("Frame", {
        Size = UDim2.new(1, -4, 0, 42), BackgroundColor3 = COLORS.Panel2, BorderSizePixel = 0,
    }, parent)
    corner(row, 9)
    local label = make("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -70, 1, 0),
        Font = Enum.Font.GothamMedium, Text = labelText, TextColor3 = COLORS.Text,
        TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local button = make("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(38, 20), BackgroundColor3 = initial and COLORS.Purple or COLORS.Background,
        BorderSizePixel = 0, Text = "", AutoButtonColor = false,
    }, row)
    corner(button, 12)
    local knob = make("Frame", {
        Size = UDim2.fromOffset(14, 14), Position = initial and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
    }, button)
    corner(knob, 10)
    local state = initial
    local function paint()
        tween(button, 0.14, { BackgroundColor3 = state and COLORS.Purple or COLORS.Background })
        tween(knob, 0.14, { Position = state and UDim2.fromOffset(21, 3) or UDim2.fromOffset(3, 3) })
        if callback then callback(state) end
    end
    button.Activated:Connect(function() state = not state; paint() end)
    return { Get = function() return state end, Set = function(v) state = v; paint() end }
end

local function inputRow(parent, labelText, defaultValue, callback, minValue, maxValue)
    local row = make("Frame", {
        Size = UDim2.new(1, -4, 0, 42), BackgroundColor3 = COLORS.Panel2, BorderSizePixel = 0,
    }, parent)
    corner(row, 9)
    make("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -105, 1, 0),
        Font = Enum.Font.GothamMedium, Text = labelText, TextColor3 = COLORS.Text,
        TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
    }, row)
    local box = make("TextBox", {
        AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(76, 26), BackgroundColor3 = COLORS.Background, BorderSizePixel = 0,
        Font = Enum.Font.GothamBold, Text = tostring(defaultValue), TextColor3 = COLORS.Cyan,
        TextSize = 12, ClearTextOnFocus = false,
    }, row)
    corner(box, 7)
    box.FocusLost:Connect(function()
        local value = tonumber(box.Text)
        if not value then box.Text = tostring(defaultValue); return end
        value = math.clamp(value, minValue, maxValue)
        box.Text = tostring(value)
        defaultValue = value
        if callback then callback(value) end
    end)
end

local function cycleRow(parent, labelText, options, currentValue, callback)
    local index = table.find(options, currentValue) or 1
    local row = make("Frame", { Size = UDim2.new(1, -4, 0, 42), BackgroundColor3 = COLORS.Panel2, BorderSizePixel = 0 }, parent)
    corner(row, 9)
    make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -122, 1, 0), Font = Enum.Font.GothamMedium, Text = labelText, TextColor3 = COLORS.Text, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, row)
    local button = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(108, 26), BackgroundColor3 = COLORS.Background, BorderSizePixel = 0, Text = tostring(options[index]), TextColor3 = COLORS.Cyan, Font = Enum.Font.GothamBold, TextSize = 10, AutoButtonColor = false }, row)
    corner(button, 7)
    button.Activated:Connect(function() index = index % #options + 1; button.Text = tostring(options[index]); callback(options[index]) end)
    return button
end

local function actionButton(parent, labelText, callback)
    local button = make("TextButton", { Size = UDim2.new(1, -4, 0, 36), BackgroundColor3 = COLORS.Panel2, BorderSizePixel = 0, AutoButtonColor = false, Text = labelText, TextColor3 = COLORS.Cyan, Font = Enum.Font.GothamBold, TextSize = 11 }, parent)
    corner(button, 9); button.Activated:Connect(callback); return button
end

local bindCapture = nil
local function bindRow(parent, labelText, defaultKey, callback)
    local row = make("Frame", { Size = UDim2.new(1, -4, 0, 42), BackgroundColor3 = COLORS.Panel2, BorderSizePixel = 0 }, parent)
    corner(row, 9)
    make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -112, 1, 0), Font = Enum.Font.GothamMedium, Text = labelText, TextColor3 = COLORS.Text, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, row)
    local button = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(92, 26), BackgroundColor3 = COLORS.Background, BorderSizePixel = 0, Text = defaultKey and defaultKey.Name or "Unbound", TextColor3 = COLORS.Cyan, Font = Enum.Font.GothamBold, TextSize = 10, AutoButtonColor = false }, row)
    corner(button, 7)
    button.Activated:Connect(function()
        if bindCapture then bindCapture:Disconnect(); bindCapture = nil end
        button.Text = "Press key..."
        bindCapture = UserInputService.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode ~= Enum.KeyCode.Unknown then
                bindCapture:Disconnect(); bindCapture = nil; button.Text = input.KeyCode.Name; callback(input.KeyCode)
            end
        end)
    end)
    return button
end

local aimPage = createPage("Main")
section(aimPage, "Aimbot")
toggle(aimPage, "Enable Aimbot (hold RMB)", CONFIG.Aim.Enabled, function(v) CONFIG.Aim.Enabled = v end)
toggle(aimPage, "Team check", CONFIG.Aim.TeamCheck, function(v) CONFIG.Aim.TeamCheck = v end)
toggle(aimPage, "Visible targets only", CONFIG.Aim.VisibleOnly, function(v) CONFIG.Aim.VisibleOnly = v end)
toggle(aimPage, "360° target scan", CONFIG.Aim.Aim360, function(v) CONFIG.Aim.Aim360 = v end)
toggle(aimPage, "AutoFire (weapon adapter required)", CONFIG.Aim.AutoFire, function(v) CONFIG.Aim.AutoFire = v end)
local autoFireNote = make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 34), Font = Enum.Font.Gotham, Text = "AutoFire is a saved option only: firing input is game-specific and is not connected in this universal client.", TextColor3 = COLORS.Muted, TextSize = 10, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left }, aimPage)
inputRow(aimPage, "FOV radius (px; ignored in 360°)", CONFIG.Aim.FOV, function(v) CONFIG.Aim.FOV = v end, 20, 600)
inputRow(aimPage, "Smoothness (0.01-1)", CONFIG.Aim.Smoothness, function(v) CONFIG.Aim.Smoothness = math.clamp(v, 0.01, 1) end, 0.01, 1)
inputRow(aimPage, "Max distance (studs)", CONFIG.Aim.MaxDistance, function(v) CONFIG.Aim.MaxDistance = v end, 25, 5000)
inputRow(aimPage, "Prediction (seconds)", CONFIG.Aim.Prediction, function(v) CONFIG.Aim.Prediction = v end, 0, 1)

section(aimPage, "HitSound")
toggle(aimPage, "Enable HitSound", CONFIG.HitSound.Enabled, function(v) CONFIG.HitSound.Enabled = v end)
local hitSoundIdBox
cycleRow(aimPage, "Sound preset", {"Pop", "Custom"}, CONFIG.HitSound.Preset or "Pop", function(v)
    CONFIG.HitSound.Preset = v
    if v == "Pop" then
        CONFIG.HitSound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
        hitSoundIdBox.Text = CONFIG.HitSound.SoundId
    end
end)
local hitSoundIdRow = make("Frame", { Size = UDim2.new(1, -4, 0, 42), BackgroundColor3 = COLORS.Panel2, BorderSizePixel = 0 }, aimPage)
corner(hitSoundIdRow, 9)
make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -125, 1, 0), Font = Enum.Font.GothamMedium, Text = "Custom Sound ID / URI", TextColor3 = COLORS.Text, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, hitSoundIdRow)
hitSoundIdBox = make("TextBox", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(105, 26), BackgroundColor3 = COLORS.Background, BorderSizePixel = 0, Font = Enum.Font.GothamBold, Text = CONFIG.HitSound.SoundId, PlaceholderText = "Sound ID / URI", TextColor3 = COLORS.Cyan, PlaceholderColor3 = COLORS.Muted, TextSize = 10, ClearTextOnFocus = false }, hitSoundIdRow)
corner(hitSoundIdBox, 7)
hitSoundIdBox.FocusLost:Connect(function()
    local raw = tostring(hitSoundIdBox.Text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local digits = string.match(raw, "%d+")
    if raw:match("^rbxasset://") then
        CONFIG.HitSound.SoundId = raw
    elseif digits then
        CONFIG.HitSound.SoundId = digits
    else
        hitSoundIdBox.Text = CONFIG.HitSound.SoundId
        return
    end
    CONFIG.HitSound.Preset = "Custom"
    hitSoundIdBox.Text = CONFIG.HitSound.SoundId
end)
inputRow(aimPage, "HitSound volume (0-1)", CONFIG.HitSound.Volume, function(v) CONFIG.HitSound.Volume = v end, 0, 1)
inputRow(aimPage, "HitSound pitch (0.5-2)", CONFIG.HitSound.PlaybackSpeed, function(v) CONFIG.HitSound.PlaybackSpeed = v end, 0.5, 2)
local hitSound = make("Sound", { Name = "GGcheatsHitSound", Volume = CONFIG.HitSound.Volume, PlaybackSpeed = CONFIG.HitSound.PlaybackSpeed }, SoundService)
local hitConfirmed = make("BindableEvent", { Name = "HitConfirmed" }, gui)
local function playHitSound()
    if not CONFIG.HitSound.Enabled then return end
    local id = tostring(CONFIG.HitSound.SoundId or "")
    if id == "" then return end
    hitSound.SoundId = id:match("^rbxasset://") and id or ("rbxassetid://" .. id)
    hitSound.Volume = math.clamp(CONFIG.HitSound.Volume, 0, 1)
    hitSound.PlaybackSpeed = math.clamp(CONFIG.HitSound.PlaybackSpeed, 0.5, 2)
    hitSound:Stop()
    hitSound:Play()
end
hitConfirmed.Event:Connect(playHitSound)
actionButton(aimPage, "PREVIEW HITSOUND", function()
    local wasEnabled = CONFIG.HitSound.Enabled
    CONFIG.HitSound.Enabled = true
    playHitSound()
    CONFIG.HitSound.Enabled = wasEnabled
end)
local hitSoundInfo = make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 44), Font = Enum.Font.Gotham, Text = "Pop preview is available. Automatic hit confirmation needs a game-provided confirmed-hit event; this universal script does not guess hits from shots.", TextColor3 = COLORS.Muted, TextSize = 10, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left }, aimPage)
section(aimPage, "Silent Aim adapter")
local silentStatus = make("TextLabel", {
    BackgroundColor3 = COLORS.Panel2, BorderSizePixel = 0, Size = UDim2.new(1, -4, 0, 48),
    Font = Enum.Font.Gotham, Text = "Adapter required: weapon raycast / fire path is game-specific.",
    TextColor3 = COLORS.Muted, TextSize = 11, TextWrapped = true,
}, aimPage)
corner(silentStatus, 9)
local silentNote = make("TextLabel", {
    BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 30),
    Font = Enum.Font.GothamBold, Text = "STATUS: INACTIVE — waiting for game weapon adapter",
    TextColor3 = COLORS.Pink, TextSize = 10, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
}, aimPage)
inputRow(aimPage, "Silent Aim FOV", CONFIG.SilentAim.FOV, function(v) CONFIG.SilentAim.FOV = v end, 20, 600)
inputRow(aimPage, "Silent Aim distance", CONFIG.SilentAim.MaxDistance, function(v) CONFIG.SilentAim.MaxDistance = v end, 25, 5000)
inputRow(aimPage, "Silent Aim prediction", CONFIG.SilentAim.Prediction, function(v) CONFIG.SilentAim.Prediction = v end, 0, 1)
toggle(aimPage, "Silent Aim team check", CONFIG.SilentAim.TeamCheck, function(v) CONFIG.SilentAim.TeamCheck = v end)

local espPage = createPage("Visuals")
local crosshairPage = createPage("Custom Crosshair")
local hitboxPage = createPage("Hitboxes")
section(espPage, "Bullet Tracer — local projectiles")
toggle(espPage, "Show my bullet trails", CONFIG.Visuals.BulletTracer, function(v) CONFIG.Visuals.BulletTracer = v end)
cycleRow(espPage, "Bullet tracer color", {"Cyan", "Purple", "Pink", "Gold", "White", "Lime", "Rainbow"}, CONFIG.Visuals.BulletTracerColor, function(v) CONFIG.Visuals.BulletTracerColor = v end)
inputRow(espPage, "Trail lifetime (seconds)", CONFIG.Visuals.BulletTracerLifetime, function(v) CONFIG.Visuals.BulletTracerLifetime = v end, 0.15, 3)
inputRow(espPage, "Trail width", CONFIG.Visuals.BulletTracerWidth, function(v) CONFIG.Visuals.BulletTracerWidth = v end, 0.03, 0.5)
section(espPage, "Player overlay")
toggle(espPage, "Enable ESP", CONFIG.ESP.Enabled, function(v) CONFIG.ESP.Enabled = v end)
toggle(espPage, "Names", CONFIG.ESP.Names, function(v) CONFIG.ESP.Names = v end)
toggle(espPage, "Distance", CONFIG.ESP.Distance, function(v) CONFIG.ESP.Distance = v end)
toggle(espPage, "Health", CONFIG.ESP.Health, function(v) CONFIG.ESP.Health = v end)
toggle(espPage, "ESP team check", CONFIG.ESP.TeamCheck, function(v) CONFIG.ESP.TeamCheck = v end)
toggle(espPage, "Tracers (screen center)", CONFIG.ESP.Tracers, function(v) CONFIG.ESP.Tracers = v end)
toggle(espPage, "Player look direction", CONFIG.ESP.LookDirection, function(v) CONFIG.ESP.LookDirection = v end)
inputRow(espPage, "Direction line length", CONFIG.ESP.DirectionLength, function(v) CONFIG.ESP.DirectionLength = v end, 2, 30)
inputRow(espPage, "Tracer thickness", CONFIG.ESP.TracerThickness, function(v) CONFIG.ESP.TracerThickness = v end, 1, 6)
toggle(espPage, "Chams / Highlight", CONFIG.ESP.Chams, function(v) CONFIG.ESP.Chams = v end)
toggle(espPage, "3D character boxes", CONFIG.ESP.Boxes, function(v) CONFIG.ESP.Boxes = v end)
toggle(espPage, "Skeletons (on-screen bones)", CONFIG.ESP.Skeletons, function(v) CONFIG.ESP.Skeletons = v end)
cycleRow(espPage, "Skeleton color", {"Cyan", "Purple", "Pink", "Gold", "White", "Lime"}, CONFIG.ESP.SkeletonColor, function(v) CONFIG.ESP.SkeletonColor = v end)
inputRow(espPage, "Skeleton thickness", CONFIG.ESP.SkeletonThickness, function(v) CONFIG.ESP.SkeletonThickness = v end, 1, 5)
inputRow(espPage, "ESP max distance (studs)", CONFIG.ESP.MaxDistance, function(v) CONFIG.ESP.MaxDistance = v end, 50, 10000)
section(espPage, "NPC / Training Dummies")
toggle(espPage, "Enable NPC overlays", CONFIG.ESP.NPCEnabled, function(v) CONFIG.ESP.NPCEnabled = v end)
toggle(espPage, "NPC Tracers (from local character)", CONFIG.ESP.NPCTracers, function(v) CONFIG.ESP.NPCTracers = v end)
toggle(espPage, "NPC edge Arrows (360°)", CONFIG.ESP.NPCArrows, function(v) CONFIG.ESP.NPCArrows = v end)
inputRow(espPage, "NPC max distance (studs)", CONFIG.ESP.NPCMaxDistance, function(v) CONFIG.ESP.NPCMaxDistance = v end, 50, 10000)
inputRow(espPage, "NPC arrow size (px)", CONFIG.ESP.ArrowSize, function(v) CONFIG.ESP.ArrowSize = v end, 10, 32)

section(hitboxPage, "NPC / Training Dummy Hitbox Expander")
toggle(hitboxPage, "Enable Hitbox Expander", CONFIG.Hitboxes.Enabled, function(v) CONFIG.Hitboxes.Enabled = v end)
toggle(hitboxPage, "Head hitbox", CONFIG.Hitboxes.HeadEnabled, function(v) CONFIG.Hitboxes.HeadEnabled = v end)
inputRow(hitboxPage, "Head size multiplier", CONFIG.Hitboxes.HeadScale, function(v) CONFIG.Hitboxes.HeadScale = v end, 1, 4)
toggle(hitboxPage, "Torso hitbox (R6 + R15)", CONFIG.Hitboxes.TorsoEnabled, function(v) CONFIG.Hitboxes.TorsoEnabled = v end)
inputRow(hitboxPage, "Torso size multiplier", CONFIG.Hitboxes.TorsoScale, function(v) CONFIG.Hitboxes.TorsoScale = v end, 1, 4)
local hitboxInfo = make("TextLabel", {BackgroundTransparency=1, Size=UDim2.new(1,-8,0,48), Font=Enum.Font.Gotham, Text="Applies locally only to models named NPC, Dummy, Training or Test. Player characters are always excluded. Original part sizes are restored when disabled.", TextColor3=COLORS.Muted, TextSize=10, TextWrapped=true, TextXAlignment=Enum.TextXAlignment.Left}, hitboxPage)
section(espPage, "ESP appearance")
cycleRow(espPage, "ESP text color", {"White", "Cyan", "Purple", "Pink", "Gold", "Lime"}, CONFIG.ESP.TextColor, function(v) CONFIG.ESP.TextColor = v end)
inputRow(espPage, "ESP text size (px)", CONFIG.ESP.TextSize, function(v) CONFIG.ESP.TextSize = v end, 8, 28)
inputRow(espPage, "ESP text transparency (%)", CONFIG.ESP.TextTransparency, function(v) CONFIG.ESP.TextTransparency = v end, 0, 100)
inputRow(espPage, "Chams fill transparency (%)", CONFIG.ESP.ChamsTransparency, function(v) CONFIG.ESP.ChamsTransparency = v end, 0, 100)

local visualPalette = {
    Cyan=Color3.fromRGB(86,220,255), Purple=Color3.fromRGB(151,83,255), Pink=Color3.fromRGB(255,105,205),
    Gold=Color3.fromRGB(255,195,65), White=Color3.fromRGB(245,245,255), Lime=Color3.fromRGB(135,255,100),
}
local function visualColor(name) return visualPalette[name] or visualPalette.Cyan end

section(espPage, "Local cosmetics")
local cosmeticFolder = nil
local cosmeticColor = Color3.fromRGB(86, 220, 255)
local function clearCosmetics()
    if cosmeticFolder then cosmeticFolder:Destroy(); cosmeticFolder = nil end
end

-- Smooth, low-profile cosmetic primitives. Everything is welded to the local avatar.
local function cosmeticPart(parent, name, size, color, material, transparency)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.Color = color or cosmeticColor
    part.Material = material or Enum.Material.SmoothPlastic
    part.Transparency = transparency or 0
    part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
    part.Massless, part.Anchored = true, false
    part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
    part.Parent = parent
    return part
end
local function attachCosmetic(part, bodyPart, offset)
    part.CFrame = bodyPart.CFrame * offset
    local weld = Instance.new("WeldConstraint")
    weld.Part0, weld.Part1, weld.Parent = bodyPart, part, part
end
local function smoothMesh(part, meshType, scale)
    local mesh = Instance.new("SpecialMesh")
    mesh.MeshType = meshType
    mesh.Scale = scale
    mesh.Parent = part
    return mesh
end
local function addFeather(parent, root, side, row, index, color, alpha)
    -- Layered feather fan inspired by stylized CS player-model cosmetics.
    local t = (index - 1) / 11
    local rowOffset = (row - 1) * 0.34
    local x = side * (0.26 + t * 2.05)
    local y = 0.82 - t * 1.72 - rowOffset
    local z = 0.49 + rowOffset * 0.16
    local length = (2.05 - t * 0.62) * (row == 1 and 1 or 0.84)
    local width = row == 1 and 0.43 or 0.35
    local feather = cosmeticPart(parent, "AngelWing_Feather", Vector3.new(width, length, 0.16), color, Enum.Material.Fabric, alpha or 0)
    smoothMesh(feather, Enum.MeshType.Sphere, Vector3.new(0.62, 1.0, 0.24))
    local tilt = math.rad(side * (17 + index * 3.8) + (row == 2 and -side * 6 or 0))
    attachCosmetic(feather, root, CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(side * -5), tilt))
end
local function rebuildCosmetics()
    clearCosmetics()
    local character = LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso"))
    local head = character and character:FindFirstChild("Head")
    if not character or not root then return end
    local wingAnchor = torso or root
    cosmeticFolder = Instance.new("Folder")
    cosmeticFolder.Name = "UG_LocalCosmetics"
    cosmeticFolder.Parent = character

    local wingColor, wingAlpha = visualColor(CONFIG.Visuals.AngelWingsColor), math.clamp((CONFIG.Visuals.AngelWingsTransparency or 0) / 100, 0, 1)
    local hatColor, hatAlpha = visualColor(CONFIG.Visuals.ChinaHatColor), math.clamp((CONFIG.Visuals.ChinaHatTransparency or 0) / 100, 0, 1)
    local haloColor, haloAlpha = visualColor(CONFIG.Visuals.HaloColor), math.clamp((CONFIG.Visuals.HaloTransparency or 0) / 100, 0, 1)
    if CONFIG.Visuals.AngelWings then
        for side = -1, 1, 2 do
            -- Large, swept-back wings: broad upper coverts plus two feather rows.
            local upper = cosmeticPart(cosmeticFolder, "AngelWing_Upper", Vector3.new(1.35, 2.35, 0.22), wingColor, Enum.Material.Fabric, wingAlpha)
            smoothMesh(upper, Enum.MeshType.Sphere, Vector3.new(0.82, 1.0, 0.30))
            attachCosmetic(upper, wingAnchor, CFrame.new(side * 0.66, 0.18, 0.40) * CFrame.Angles(math.rad(-8), math.rad(side * -9), math.rad(side * 19)))
            for row = 1, 2 do
                for i = 1, 12 do addFeather(cosmeticFolder, wingAnchor, side, row, i, wingColor, wingAlpha) end
            end
            for i = 1, 5 do
                local covert = cosmeticPart(cosmeticFolder, "AngelWing_Covert", Vector3.new(0.46, 0.78, 0.17), wingColor, Enum.Material.Fabric, wingAlpha)
                smoothMesh(covert, Enum.MeshType.Sphere, Vector3.new(0.72, 1.0, 0.30))
                attachCosmetic(covert, wingAnchor, CFrame.new(side * (0.30 + i * 0.16), 0.48 - i * 0.10, 0.53) * CFrame.Angles(math.rad(-6), math.rad(side * -5), math.rad(side * (10 + i * 4))))
            end
        end
    end

    if head and CONFIG.Visuals.ChinaHat then
        -- Broad, rounded traditional Chinese/straw hat silhouette (no sharp peak).
        local brim = cosmeticPart(cosmeticFolder, "ChinaHat_Brim", Vector3.new(0.12, 3.55, 3.55), hatColor, Enum.Material.Fabric, hatAlpha)
        brim.Shape = Enum.PartType.Cylinder
        attachCosmetic(brim, head, CFrame.new(0, 0.66, 0) * CFrame.Angles(0, 0, math.rad(90)))
        local dome = cosmeticPart(cosmeticFolder, "ChinaHat_Dome", Vector3.new(2.38, 0.78, 2.38), hatColor, Enum.Material.Fabric, hatAlpha)
        smoothMesh(dome, Enum.MeshType.Sphere, Vector3.new(1, 0.60, 1))
        attachCosmetic(dome, head, CFrame.new(0, 0.94, 0))
        local crown = cosmeticPart(cosmeticFolder, "ChinaHat_Crown", Vector3.new(0.82, 0.16, 0.82), hatColor, Enum.Material.Fabric, hatAlpha)
        smoothMesh(crown, Enum.MeshType.Sphere, Vector3.new(1, 0.5, 1))
        attachCosmetic(crown, head, CFrame.new(0, 1.29, 0))
        local band = cosmeticPart(cosmeticFolder, "ChinaHat_Band", Vector3.new(0.08, 2.18, 2.18), hatColor, Enum.Material.Fabric, hatAlpha)
        band.Shape = Enum.PartType.Cylinder
        attachCosmetic(band, head, CFrame.new(0, 0.77, 0) * CFrame.Angles(0, 0, math.rad(90)))
    end

    if head and CONFIG.Visuals.Halo then
        -- A proper open ring made from small smooth segments, not a flat cylinder disc.
        local radius = 0.66
        for i = 1, 16 do
            local angle = (i - 1) * (math.pi * 2 / 16)
            local bead = cosmeticPart(cosmeticFolder, "HaloSegment", Vector3.new(0.19, 0.12, 0.12), haloColor, Enum.Material.Neon, haloAlpha)
            smoothMesh(bead, Enum.MeshType.Sphere, Vector3.new(1, 1, 1))
            attachCosmetic(bead, head, CFrame.new(math.cos(angle) * radius, 1.02, math.sin(angle) * radius))
        end
    end
end
cycleRow(espPage, "AngelWings color", {"Cyan", "Purple", "Pink", "Gold", "White", "Lime"}, CONFIG.Visuals.AngelWingsColor, function(v) CONFIG.Visuals.AngelWingsColor = v; rebuildCosmetics() end)
inputRow(espPage, "AngelWings transparency (%)", CONFIG.Visuals.AngelWingsTransparency, function(v) CONFIG.Visuals.AngelWingsTransparency = v; rebuildCosmetics() end, 0, 100)
toggle(espPage, "AngelWings — feathered", CONFIG.Visuals.AngelWings, function(v) CONFIG.Visuals.AngelWings = v; rebuildCosmetics() end)
cycleRow(espPage, "ChinaHat color", {"Cyan", "Purple", "Pink", "Gold", "White", "Lime"}, CONFIG.Visuals.ChinaHatColor, function(v) CONFIG.Visuals.ChinaHatColor = v; rebuildCosmetics() end)
inputRow(espPage, "ChinaHat transparency (%)", CONFIG.Visuals.ChinaHatTransparency, function(v) CONFIG.Visuals.ChinaHatTransparency = v; rebuildCosmetics() end, 0, 100)
toggle(espPage, "ChinaHat — rounded dome", CONFIG.Visuals.ChinaHat, function(v) CONFIG.Visuals.ChinaHat = v; rebuildCosmetics() end)
cycleRow(espPage, "Halo color", {"Cyan", "Purple", "Pink", "Gold", "White", "Lime"}, CONFIG.Visuals.HaloColor, function(v) CONFIG.Visuals.HaloColor = v; rebuildCosmetics() end)
inputRow(espPage, "Halo transparency (%)", CONFIG.Visuals.HaloTransparency, function(v) CONFIG.Visuals.HaloTransparency = v; rebuildCosmetics() end, 0, 100)
toggle(espPage, "Halo — ring", CONFIG.Visuals.Halo, function(v) CONFIG.Visuals.Halo = v; rebuildCosmetics() end)
local cosmeticInfo = make("TextLabel", {BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 34), Font = Enum.Font.Gotham, Text = "Redesigned smooth cosmetics, attached to your avatar locally. Other players may not see them.", TextColor3 = COLORS.Muted, TextSize = 10, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left}, espPage)

section(espPage, "Camera & reticle")
toggle(espPage, "Hold Zoom (Z) — camera direction", CONFIG.Visuals.ZoomEnabled, function(v) CONFIG.Visuals.ZoomEnabled = v; if not v then CONFIG.Visuals.ZoomActive = false end end)
inputRow(espPage, "Zoom FOV (lower = closer)", CONFIG.Visuals.ZoomFOV, function(v) CONFIG.Visuals.ZoomFOV = v end, 10, 60)
local zoomInfo = make("TextLabel", {BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 30), Font = Enum.Font.Gotham, Text = "Hold Z to zoom toward the center of your camera view. Release to restore FOV.", TextColor3 = COLORS.Muted, TextSize = 10, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left}, espPage)
inputRow(espPage, "Camera FOV", CONFIG.Visuals.CameraFOV, function(v) CONFIG.Visuals.CameraFOV = v end, 40, 120)
toggle(espPage, "Roblox-only stretch-style camera", CONFIG.Visuals.StretchEnabled, function(v) CONFIG.Visuals.StretchEnabled = v end)
inputRow(espPage, "Stretch camera FOV", CONFIG.Visuals.StretchFOV, function(v) CONFIG.Visuals.StretchFOV = v end, 40, 120)
local stretchInfo = make("TextLabel", {
    BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 38),
    Font = Enum.Font.Gotham, Text = "Camera framing only. Roblox LocalScripts cannot resize the game window or force true 4:3 pixel stretching.",
    TextColor3 = COLORS.Muted, TextSize = 10, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
}, espPage)
toggle(espPage, "Custom crosshair", CONFIG.Visuals.Crosshair, function(v) CONFIG.Visuals.Crosshair = v end)
toggle(espPage, "First person lock", CONFIG.Visuals.FirstPerson, function(v)
    CONFIG.Visuals.FirstPerson = v
    if v then CONFIG.Visuals.ThirdPerson = false end
    LocalPlayer.CameraMode = v and Enum.CameraMode.LockFirstPerson or Enum.CameraMode.Classic
    if not v and CONFIG.Visuals.ThirdPerson then
        LocalPlayer.CameraMinZoomDistance = CONFIG.Visuals.ThirdPersonDistance
        LocalPlayer.CameraMaxZoomDistance = CONFIG.Visuals.ThirdPersonDistance
    else
        LocalPlayer.CameraMinZoomDistance = 0.5
        LocalPlayer.CameraMaxZoomDistance = 128
    end
end)
toggle(espPage, "Third person camera", CONFIG.Visuals.ThirdPerson, function(v)
    CONFIG.Visuals.ThirdPerson = v
    if v then
        CONFIG.Visuals.FirstPerson = false
        LocalPlayer.CameraMode = Enum.CameraMode.Classic
        LocalPlayer.CameraMinZoomDistance = CONFIG.Visuals.ThirdPersonDistance
        LocalPlayer.CameraMaxZoomDistance = CONFIG.Visuals.ThirdPersonDistance
    else
        LocalPlayer.CameraMinZoomDistance = 0.5
        LocalPlayer.CameraMaxZoomDistance = 128
    end
end)
inputRow(espPage, "Third person distance", CONFIG.Visuals.ThirdPersonDistance, function(v)
    CONFIG.Visuals.ThirdPersonDistance = v
    if CONFIG.Visuals.ThirdPerson then
        LocalPlayer.CameraMinZoomDistance = v
        LocalPlayer.CameraMaxZoomDistance = v
    end
end, 4, 30)
section(espPage, "View Model")
local viewModelInfo = make("TextLabel", {
    BackgroundColor3 = COLORS.Panel2, BorderSizePixel = 0, Size = UDim2.new(1, -4, 0, 48),
    Font = Enum.Font.Gotham, Text = "Local-only Chams for arms, equipped Tool and your own character. Other players are not affected.",
    TextColor3 = COLORS.Muted, TextSize = 11, TextWrapped = true,
}, espPage)
corner(viewModelInfo, 9)
toggle(espPage, "ViewModel Chams (arms / hands)", CONFIG.Visuals.ViewModelChams, function(v)
    CONFIG.Visuals.ViewModelChams = v
end)
toggle(espPage, "Weapon Chams (equipped weapon)", CONFIG.Visuals.WeaponChams, function(v)
    CONFIG.Visuals.WeaponChams = v
end)
toggle(espPage, "Local Player Chams (own character)", CONFIG.Visuals.PlayerChams, function(v)
    CONFIG.Visuals.PlayerChams = v
end)
cycleRow(espPage, "ViewModel color", {"Cyan", "Purple", "Pink", "Gold", "White", "Lime"}, CONFIG.Visuals.ViewModelColor, function(v)
    CONFIG.Visuals.ViewModelColor = v
end)
inputRow(espPage, "ViewModel transparency (%)", CONFIG.Visuals.ViewModelTransparency, function(v)
    CONFIG.Visuals.ViewModelTransparency = v
end, 0, 90)

-- Local-only chams for the local viewmodel, equipped tool, and own character.
local viewModelOriginals = setmetatable({}, {__mode = "k"})
local function isUnder(instance, ancestor)
    return ancestor and instance and instance:IsDescendantOf(ancestor)
end
local function classifyLocalChamsPart(obj)
    if not obj or not obj:IsA("BasePart") then return nil end
    local character = LocalPlayer.Character
    if CONFIG.Visuals.PlayerChams and isUnder(obj, character) then
        -- Do not recolor tool parts as part of the character pass.
        local tool = obj:FindFirstAncestorOfClass("Tool")
        if not tool then return "player" end
    end
    if CONFIG.Visuals.WeaponChams then
        local equippedTool = character and obj:FindFirstAncestorOfClass("Tool")
        if equippedTool and isUnder(equippedTool, character) then return "weapon" end
    end
    if Camera and isUnder(obj, Camera) then
        local n = string.lower(obj.Name)
        if CONFIG.Visuals.WeaponChams and (string.find(n, "weapon", 1, true)
            or string.find(n, "gun", 1, true) or string.find(n, "rifle", 1, true)
            or string.find(n, "pistol", 1, true)) then
            return "weapon"
        end
        if CONFIG.Visuals.ViewModelChams and (string.find(n, "arm", 1, true)
            or string.find(n, "hand", 1, true) or string.find(n, "viewmodel", 1, true)
            or string.find(n, "sleeve", 1, true)) then
            return "viewmodel"
        end
    end
    return nil
end
local function applyViewModelPart(obj)
    local kind = classifyLocalChamsPart(obj)
    local original = viewModelOriginals[obj]
    if kind then
        if not original then
            original = {Color = obj.Color, Material = obj.Material, Transparency = obj.Transparency}
            viewModelOriginals[obj] = original
        end
        obj.Color = visualColor(CONFIG.Visuals.ViewModelColor)
        obj.Material = Enum.Material.ForceField
        obj.Transparency = math.clamp((CONFIG.Visuals.ViewModelTransparency or 35) / 100, 0, 0.9)
    elseif original then
        pcall(function()
            obj.Color, obj.Material, obj.Transparency = original.Color, original.Material, original.Transparency
        end)
        viewModelOriginals[obj] = nil
    end
end
local function refreshViewModel()
    if not Camera then Camera = Workspace.CurrentCamera end
    if Camera then
        for _, obj in ipairs(Camera:GetDescendants()) do applyViewModelPart(obj) end
    end
    local character = LocalPlayer.Character
    if character then
        for _, obj in ipairs(character:GetDescendants()) do applyViewModelPart(obj) end
    end
    -- Restore parts that left the camera/character (e.g. unequipped weapon).
    for obj, original in pairs(viewModelOriginals) do
        if not obj or not obj.Parent then
            viewModelOriginals[obj] = nil
        elseif not classifyLocalChamsPart(obj) then
            pcall(function() obj.Color, obj.Material, obj.Transparency = original.Color, original.Material, original.Transparency end)
            viewModelOriginals[obj] = nil
        end
    end
end
if Camera then
    table.insert(globalConnections, Camera.DescendantAdded:Connect(function(obj)
        task.defer(function() applyViewModelPart(obj) end)
    end))
end

-- World visuals are local scene effects: lighting presets and particles around the local camera.
local worldPage = createPage("World")
section(worldPage, "Environment / time of day")
local Lighting = game:GetService("Lighting")
local originalLighting = {
    ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness,
    Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
    FogColor = Lighting.FogColor, FogStart = Lighting.FogStart, FogEnd = Lighting.FogEnd,
}
local worldAtmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
local originalAtmosphere = nil
if worldAtmosphere then
    originalAtmosphere = {Color=worldAtmosphere.Color, Decay=worldAtmosphere.Decay, Density=worldAtmosphere.Density, Haze=worldAtmosphere.Haze, Glare=worldAtmosphere.Glare}
end

local skyboxPresets = {
    ["Purple Nebula"] = {
        SkyboxBk="rbxassetid://1595494833", SkyboxDn="rbxassetid://1595494593", SkyboxFt="rbxassetid://1595494723",
        SkyboxLf="rbxassetid://1595494665", SkyboxRt="rbxassetid://1595494488", SkyboxUp="rbxassetid://1595494791"
    },
    ["Midnight City"] = {
        SkyboxBk="rbxassetid://386343105", SkyboxDn="rbxassetid://386342893", SkyboxFt="rbxassetid://386343046",
        SkyboxLf="rbxassetid://386344243", SkyboxRt="rbxassetid://386343947", SkyboxUp="rbxassetid://386343710"
    },
    ["Red Void"] = {
        SkyboxBk="rbxassetid://3034934645", SkyboxDn="rbxassetid://3034935402", SkyboxFt="rbxassetid://3034934045",
        SkyboxLf="rbxassetid://3034934351", SkyboxRt="rbxassetid://3034934914", SkyboxUp="rbxassetid://3034935174"
    },
    ["Anime Sunset"] = {
        SkyboxBk="rbxassetid://264923311", SkyboxDn="rbxassetid://264924294", SkyboxFt="rbxassetid://264923616",
        SkyboxLf="rbxassetid://264923838", SkyboxRt="rbxassetid://264922123", SkyboxUp="rbxassetid://264924559"
    },
    ["Matrix Grid"] = {
        SkyboxBk="rbxassetid://10034441", SkyboxDn="rbxassetid://10034441", SkyboxFt="rbxassetid://10034441",
        SkyboxLf="rbxassetid://10034441", SkyboxRt="rbxassetid://10034441", SkyboxUp="rbxassetid://10034441"
    }
}
local originalSkyObjects = {}
for _, sky in ipairs(Lighting:GetChildren()) do
    if sky:IsA("Sky") then table.insert(originalSkyObjects, sky:Clone()) end
end
local activeCustomSky = nil
local function applyCustomSkybox()
    if activeCustomSky then activeCustomSky:Destroy(); activeCustomSky = nil end
    if not CONFIG.World.CustomSkybox then
        for _, child in ipairs(Lighting:GetChildren()) do
            if child:IsA("Sky") and child:GetAttribute("UG_CustomSkybox") then child:Destroy() end
        end
        local hasSky = false
        for _, child in ipairs(Lighting:GetChildren()) do if child:IsA("Sky") then hasSky = true break end end
        if not hasSky then
            for _, saved in ipairs(originalSkyObjects) do
                local restored = saved:Clone()
                restored.Parent = Lighting
            end
        end
        return
    end
    for _, child in ipairs(Lighting:GetChildren()) do
        if child:IsA("Sky") then child:Destroy() end
    end
    local preset = skyboxPresets[CONFIG.World.SkyboxPreset]
    if not preset then return end
    local sky = Instance.new("Sky")
    sky.Name = "UG_Custom_Skybox"
    sky:SetAttribute("UG_CustomSkybox", true)
    for property, asset in pairs(preset) do sky[property] = asset end
    sky.Parent = Lighting
    activeCustomSky = sky
end

local skyColorPalette = {
    Blue = Color3.fromRGB(115, 175, 255),
    Purple = Color3.fromRGB(170, 125, 255),
    Pink = Color3.fromRGB(255, 145, 190),
    Orange = Color3.fromRGB(255, 165, 95),
    Teal = Color3.fromRGB(95, 220, 205),
    Red = Color3.fromRGB(255, 105, 115),
    White = Color3.fromRGB(225, 235, 255),
}
local function applySkyColor(name)
    CONFIG.World.SkyColor = name
    local tint = skyColorPalette[name] or skyColorPalette.Blue
    -- Roblox Sky has image-based skyboxes; tint the atmosphere and ambient lighting locally.
    if worldAtmosphere then
        worldAtmosphere.Color = tint
        worldAtmosphere.Decay = tint:Lerp(Color3.new(0.12, 0.14, 0.22), 0.35)
    end
    Lighting.Ambient = tint:Lerp(Color3.new(0.08, 0.09, 0.14), 0.58)
    Lighting.OutdoorAmbient = tint:Lerp(Color3.new(0.18, 0.2, 0.28), 0.42)
    Lighting.FogColor = tint:Lerp(Color3.new(0.22, 0.24, 0.3), 0.3)
end

local function applyWorldPreset(preset)
    CONFIG.World.Preset = preset
    local presets = {
        Day = {time=13.5, brightness=2.2, ambient=Color3.fromRGB(135,135,145), outdoor=Color3.fromRGB(155,155,165), fog=Color3.fromRGB(190,205,225)},
        Night = {time=0.2, brightness=0.75, ambient=Color3.fromRGB(35,42,75), outdoor=Color3.fromRGB(22,28,52), fog=Color3.fromRGB(30,40,75)},
        Evening = {time=17.2, brightness=1.5, ambient=Color3.fromRGB(125,95,95), outdoor=Color3.fromRGB(145,110,95), fog=Color3.fromRGB(210,145,115)},
        Sunset = {time=18.35, brightness=1.25, ambient=Color3.fromRGB(145,75,65), outdoor=Color3.fromRGB(180,100,75), fog=Color3.fromRGB(235,125,90)},
    }
    local p = presets[preset] or presets.Day
    CONFIG.World.ClockHour = p.time
    Lighting.ClockTime, Lighting.Brightness = p.time, p.brightness
    Lighting.Ambient, Lighting.OutdoorAmbient, Lighting.FogColor = p.ambient, p.outdoor, p.fog
    Lighting.FogStart, Lighting.FogEnd = 0, 100000
    if worldAtmosphere then
        worldAtmosphere.Color = p.fog
        worldAtmosphere.Decay = p.ambient
        worldAtmosphere.Density = preset == "Night" and 0.28 or 0.18
        worldAtmosphere.Haze = preset == "Sunset" and 2 or 1
    end
end
-- Local performance optimizer: stores original values and restores them when disabled.
local optimizerTracked = setmetatable({}, {__mode = "k"})
local optimizerConnections = {}
local optimizerOriginalLighting = {
    GlobalShadows = Lighting.GlobalShadows,
    EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
    EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
}
local optimizerTerrain = Workspace:FindFirstChildOfClass("Terrain")
local optimizerTerrainDecoration = optimizerTerrain and optimizerTerrain.Decoration
local optimizerWasApplied = false
local function rememberProperty(instance, property)
    if not instance then return end
    local ok, value = pcall(function() return instance[property] end)
    if not ok then return end
    optimizerTracked[instance] = optimizerTracked[instance] or {}
    if optimizerTracked[instance][property] == nil then
        optimizerTracked[instance][property] = value
    end
end
local function optimizeInstance(instance)
    if not CONFIG.Optimizer.Enabled then return end
    if instance:IsA("BasePart") then
        if CONFIG.Optimizer.DisableShadows then
            rememberProperty(instance, "CastShadow")
            pcall(function() instance.CastShadow = false end)
        end
        if CONFIG.Optimizer.Potato then
            rememberProperty(instance, "Material")
            rememberProperty(instance, "Reflectance")
            pcall(function() instance.Material = Enum.Material.Plastic; instance.Reflectance = 0 end)
        end
    elseif CONFIG.Optimizer.DisableParticles and (instance:IsA("ParticleEmitter") or instance:IsA("Trail") or instance:IsA("Beam") or instance:IsA("Fire") or instance:IsA("Smoke") or instance:IsA("Sparkles")) then
        rememberProperty(instance, "Enabled")
        pcall(function() instance.Enabled = false end)
    elseif CONFIG.Optimizer.DisablePostFX and instance:IsA("PostEffect") then
        rememberProperty(instance, "Enabled")
        pcall(function() instance.Enabled = false end)
    end
end
local function restoreOptimizer()
    if not optimizerWasApplied then return end
    for instance, properties in pairs(optimizerTracked) do
        if instance and instance.Parent then
            for property, value in pairs(properties) do
                pcall(function() instance[property] = value end)
            end
        end
    end
    optimizerTracked = setmetatable({}, {__mode = "k"})
    for property, value in pairs(optimizerOriginalLighting) do
        pcall(function() Lighting[property] = value end)
    end
    if optimizerTerrain and optimizerTerrain.Parent and optimizerTerrainDecoration ~= nil then
        pcall(function() optimizerTerrain.Decoration = optimizerTerrainDecoration end)
    end
    optimizerWasApplied = false
    for _, connection in ipairs(optimizerConnections) do pcall(function() connection:Disconnect() end) end
    table.clear(optimizerConnections)
end
local function applyOptimizer()
    for _, connection in ipairs(optimizerConnections) do pcall(function() connection:Disconnect() end) end
    table.clear(optimizerConnections)
    if not CONFIG.Optimizer.Enabled then restoreOptimizer(); return end
    if not optimizerWasApplied then
        optimizerOriginalLighting.GlobalShadows = Lighting.GlobalShadows
        optimizerOriginalLighting.EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale
        optimizerOriginalLighting.EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale
        optimizerTerrainDecoration = optimizerTerrain and optimizerTerrain.Decoration
        optimizerWasApplied = true
    end
    if CONFIG.Optimizer.DisableShadows then pcall(function() Lighting.GlobalShadows = false end) end
    if CONFIG.Optimizer.Potato then
        pcall(function() Lighting.EnvironmentDiffuseScale = 0; Lighting.EnvironmentSpecularScale = 0 end)
        if optimizerTerrain then pcall(function() optimizerTerrain.Decoration = false end) end
    end
    for _, instance in ipairs(game:GetDescendants()) do optimizeInstance(instance) end
    table.insert(optimizerConnections, game.DescendantAdded:Connect(function(instance)
        task.defer(function() if CONFIG.Optimizer.Enabled then optimizeInstance(instance) end end)
    end))
end
section(worldPage, "FPS optimizer / potato graphics")
toggle(worldPage, "Enable FPS Optimizer", CONFIG.Optimizer.Enabled, function(v)
    CONFIG.Optimizer.Enabled = v
    applyOptimizer()
end)
toggle(worldPage, "Potato graphics (Plastic materials / no reflections)", CONFIG.Optimizer.Potato, function(v)
    CONFIG.Optimizer.Potato = v
    if CONFIG.Optimizer.Enabled then applyOptimizer() end
end)
toggle(worldPage, "Disable shadows", CONFIG.Optimizer.DisableShadows, function(v)
    CONFIG.Optimizer.DisableShadows = v
    if CONFIG.Optimizer.Enabled then applyOptimizer() end
end)
toggle(worldPage, "Disable particles / trails / beams", CONFIG.Optimizer.DisableParticles, function(v)
    CONFIG.Optimizer.DisableParticles = v
    if CONFIG.Optimizer.Enabled then applyOptimizer() end
end)
toggle(worldPage, "Disable post-processing effects", CONFIG.Optimizer.DisablePostFX, function(v)
    CONFIG.Optimizer.DisablePostFX = v
    if CONFIG.Optimizer.Enabled then applyOptimizer() end
end)
local optimizerInfo = make("TextLabel", {
    BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 38),
    Font = Enum.Font.Gotham, Text = "Local-only graphics changes. Does not remove gameplay objects, hitboxes, collision, or map geometry. Toggle off to restore saved visual properties.",
    TextColor3 = COLORS.Muted, TextSize = 10, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
}, worldPage)

cycleRow(worldPage, "Time preset", {"Day", "Night", "Evening", "Sunset"}, CONFIG.World.Preset, applyWorldPreset)
section(worldPage, "Skybox presets")
toggle(worldPage, "Enable custom skybox", CONFIG.World.CustomSkybox, function(v)
    CONFIG.World.CustomSkybox = v
    applyCustomSkybox()
end)
cycleRow(worldPage, "Skybox style", {"Purple Nebula", "Midnight City", "Red Void", "Anime Sunset", "Matrix Grid"}, CONFIG.World.SkyboxPreset, function(v)
    CONFIG.World.SkyboxPreset = v
    if CONFIG.World.CustomSkybox then applyCustomSkybox() end
end)
if CONFIG.World.CustomSkybox then applyCustomSkybox() end
inputRow(worldPage, "Custom time (0–24 hours)", CONFIG.World.ClockHour, function(value)
    CONFIG.World.ClockHour = value
    CONFIG.World.Preset = "Custom"
    Lighting.ClockTime = value % 24
end, 0, 24)
cycleRow(worldPage, "Sky / atmosphere color", {"Blue", "Purple", "Pink", "Orange", "Teal", "Red", "White"}, CONFIG.World.SkyColor, applySkyColor)
section(worldPage, "World particles")
local particleFolder, particleAnchor, particleEmitter = nil, nil, nil
local particlePalette = {Cyan=Color3.fromRGB(95,220,255), Purple=Color3.fromRGB(165,95,255), Pink=Color3.fromRGB(255,115,205), Gold=Color3.fromRGB(255,190,85), White=Color3.fromRGB(240,245,255), Lime=Color3.fromRGB(145,255,120)}
local function stopWorldParticles()
    if particleFolder then particleFolder:Destroy(); particleFolder=nil; particleAnchor=nil; particleEmitter=nil end
end
local function setWorldParticles(kind)
    CONFIG.World.Particles = kind
    stopWorldParticles()
    if kind == "Off" then return end
    particleFolder = Instance.new("Folder")
    particleFolder.Name = "UG_LocalWorldParticles"
    particleFolder.Parent = Workspace
    particleAnchor = Instance.new("Part")
    particleAnchor.Name = "ParticleAnchor"
    particleAnchor.Size = Vector3.new(1,1,1)
    particleAnchor.Transparency = 1
    particleAnchor.Anchored = true
    particleAnchor.CanCollide = false
    particleAnchor.CanTouch = false
    particleAnchor.CanQuery = false
    particleAnchor.Parent = particleFolder
    local attachment = Instance.new("Attachment", particleAnchor)
    particleEmitter = Instance.new("ParticleEmitter")
    particleEmitter.Parent = attachment
    particleEmitter.Enabled = true
    particleEmitter.Rate = math.clamp(CONFIG.World.ParticleRate or 35, 1, 150)
    particleEmitter.Color = ColorSequence.new(particlePalette[CONFIG.World.ParticleColor] or particlePalette.Cyan)
    particleEmitter.LightEmission = 0.55
    particleEmitter.SpreadAngle = Vector2.new(12, 12)
    particleEmitter.Shape = Enum.ParticleEmitterShape.Box
    particleEmitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
    particleEmitter.ShapeSize = Vector3.new(42, 1, 42)
    particleEmitter.EmissionDirection = Enum.NormalId.Bottom
    particleEmitter.Speed = NumberRange.new(kind == "Rain" and 65 or kind == "Embers" and 3 or 7, kind == "Rain" and 90 or kind == "Embers" and 8 or 13)
    particleEmitter.Lifetime = NumberRange.new(kind == "Rain" and 1.2 or 3, kind == "Rain" and 1.8 or 5)
    particleEmitter.Rotation = NumberRange.new(0,360)
    particleEmitter.RotSpeed = NumberRange.new(-45,45)
    if kind == "Rain" then
        particleEmitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        particleEmitter.Size = NumberSequence.new(0.08)
        particleEmitter.Transparency = NumberSequence.new(0.35)
        particleEmitter.Acceleration = Vector3.new(0,-18,0)
    elseif kind == "Snow" then
        particleEmitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        particleEmitter.Size = NumberSequence.new(0.18,0.28)
        particleEmitter.Transparency = NumberSequence.new(0.15,0.35)
        particleEmitter.Acceleration = Vector3.new(0,-2,0)
    elseif kind == "Embers" then
        particleEmitter.Texture = "rbxasset://textures/particles/fire_main.dds"
        particleEmitter.Size = NumberSequence.new(0.12,0.02)
        particleEmitter.Transparency = NumberSequence.new(0.15,1)
        particleEmitter.Acceleration = Vector3.new(0,4,0)
    else -- magical drifting motes
        particleEmitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        particleEmitter.Size = NumberSequence.new(0.10,0.03)
        particleEmitter.Transparency = NumberSequence.new(0.1,1)
        particleEmitter.Acceleration = Vector3.new(0,1,0)
    end
end
cycleRow(worldPage, "Particle effect", {"Off", "Snow", "Rain", "Embers", "Motes"}, CONFIG.World.Particles, setWorldParticles)
cycleRow(worldPage, "Particle color", {"Cyan", "Purple", "Pink", "Gold", "White", "Lime"}, CONFIG.World.ParticleColor, function(v)
    CONFIG.World.ParticleColor = v
    if particleEmitter then particleEmitter.Color = ColorSequence.new(particlePalette[v] or particlePalette.Cyan) end
end)
inputRow(worldPage, "Particle rate", CONFIG.World.ParticleRate, function(v)
    CONFIG.World.ParticleRate = v
    if particleEmitter then particleEmitter.Rate = math.clamp(v,1,150) end
end, 1, 150)
actionButton(worldPage, "RESTORE ORIGINAL WORLD", function()
    Lighting.ClockTime, Lighting.Brightness = originalLighting.ClockTime, originalLighting.Brightness
    Lighting.Ambient, Lighting.OutdoorAmbient = originalLighting.Ambient, originalLighting.OutdoorAmbient
    Lighting.FogColor, Lighting.FogStart, Lighting.FogEnd = originalLighting.FogColor, originalLighting.FogStart, originalLighting.FogEnd
    if worldAtmosphere and originalAtmosphere then
        worldAtmosphere.Color, worldAtmosphere.Decay = originalAtmosphere.Color, originalAtmosphere.Decay
        worldAtmosphere.Density, worldAtmosphere.Haze, worldAtmosphere.Glare = originalAtmosphere.Density, originalAtmosphere.Haze, originalAtmosphere.Glare
    end
    CONFIG.World.Preset = "Day"
    CONFIG.World.ClockHour = originalLighting.ClockTime
    CONFIG.World.SkyColor = "Blue"
end)
local worldNote = make("TextLabel", {BackgroundTransparency=1, Size=UDim2.new(1,-8,0,40), Font=Enum.Font.Gotham, Text="World changes and particles are local visual effects only. Other players will not see them; game scripts may override lighting.", TextColor3=COLORS.Muted, TextSize=10, TextWrapped=true, TextXAlignment=Enum.TextXAlignment.Left}, worldPage)

local worldParticleConnection = RunService.RenderStepped:Connect(function()
    if particleAnchor and particleAnchor.Parent and Workspace.CurrentCamera then
        particleAnchor.CFrame = Workspace.CurrentCamera.CFrame * CFrame.new(0, 18, -8)
    end
end)
globalConnections[#globalConnections + 1] = worldParticleConnection

local movePage = createPage("Movement")
section(movePage, "Character movement")
toggle(movePage, "Enable speed override", CONFIG.Movement.Enabled, function(v) CONFIG.Movement.Enabled = v end)
inputRow(movePage, "WalkSpeed", CONFIG.Movement.WalkSpeed, function(v) CONFIG.Movement.WalkSpeed = v end, 8, 100)
toggle(movePage, "NoClip", CONFIG.Movement.NoClip, function(v) CONFIG.Movement.NoClip = v end)
toggle(movePage, "Fly", CONFIG.Movement.Fly, function(v) CONFIG.Movement.Fly = v end)
inputRow(movePage, "Fly speed", CONFIG.Movement.FlySpeed, function(v) CONFIG.Movement.FlySpeed = v end, 10, 250)

local settingsPage = createPage("Settings")
section(settingsPage, "Interface")
local function applyMenuAppearance()
    local style, layout = CONFIG.Visuals.MenuStyle, CONFIG.Visuals.MenuLayout
    if style == "Impact" then
        main.BackgroundColor3 = Color3.fromRGB(17, 17, 19); title.Text = "UNIVERSAL GALAXY"
        glowGradient.Color = ColorSequence.new(COLORS.Pink, COLORS.Cyan)
    elseif style == "Minimal" then
        main.BackgroundColor3 = Color3.fromRGB(13, 13, 14); title.Text = "UNIVERSAL GALAXY"
        glowGradient.Color = ColorSequence.new(COLORS.Text, COLORS.Muted)
    else
        main.BackgroundColor3 = COLORS.Background; title.Text = "UNIVERSAL  GALAXY"
        glowGradient.Color = ColorSequence.new(COLORS.Cyan, COLORS.Pink)
    end
    local sizes = { Classic = UDim2.fromOffset(920, 620), Wide = UDim2.fromOffset(1040, 680), Compact = UDim2.fromOffset(760, 520) }
    if layout == "Wide" then
        sidebar.Position = UDim2.fromOffset(14, 82)
        sidebar.Size = UDim2.new(0, 66, 1, -98)
        content.Position = UDim2.fromOffset(92, 82)
        content.Size = UDim2.new(1, -106, 1, -98)
    elseif layout == "Compact" then
        sidebar.Position = UDim2.fromOffset(10, 76)
        sidebar.Size = UDim2.new(0, 66, 1, -88)
        content.Position = UDim2.fromOffset(86, 76)
        content.Size = UDim2.new(1, -96, 1, -88)
    else
        sidebar.Position = UDim2.fromOffset(14, 82)
        sidebar.Size = UDim2.new(0, 66, 1, -98)
        content.Position = UDim2.fromOffset(92, 82)
        content.Size = UDim2.new(1, -106, 1, -98)
    end
    tween(main, 0.25, { Size = sizes[layout] or sizes.Classic })
end

-- Accent packs recolor the interface without rebuilding its controls.
local ACCENT_PACKS = {
    Nebula = { Purple = Color3.fromRGB(151, 83, 255), Cyan = Color3.fromRGB(86, 220, 255), Pink = Color3.fromRGB(255, 76, 190) },
    Arctic = { Purple = Color3.fromRGB(75, 145, 255), Cyan = Color3.fromRGB(120, 235, 255), Pink = Color3.fromRGB(160, 190, 255) },
    Sakura = { Purple = Color3.fromRGB(205, 105, 255), Cyan = Color3.fromRGB(255, 170, 220), Pink = Color3.fromRGB(255, 95, 165) },
    Emerald = { Purple = Color3.fromRGB(50, 190, 135), Cyan = Color3.fromRGB(115, 255, 190), Pink = Color3.fromRGB(80, 220, 160) },
    Crimson = { Purple = Color3.fromRGB(210, 55, 85), Cyan = Color3.fromRGB(255, 130, 145), Pink = Color3.fromRGB(255, 65, 95) },
}
local function applyAccent()
    local old = { Purple = COLORS.Purple, Cyan = COLORS.Cyan, Pink = COLORS.Pink }
    local pack = ACCENT_PACKS[CONFIG.Visuals.Accent] or ACCENT_PACKS.Nebula
    COLORS.Purple, COLORS.Cyan, COLORS.Pink = pack.Purple, pack.Cyan, pack.Pink
    for _, obj in ipairs(gui:GetDescendants()) do
        if obj:IsA("UIStroke") then
            if obj.Color == old.Purple then obj.Color = COLORS.Purple
            elseif obj.Color == old.Cyan then obj.Color = COLORS.Cyan
            elseif obj.Color == old.Pink then obj.Color = COLORS.Pink end
        elseif obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
            if obj.TextColor3 == old.Purple then obj.TextColor3 = COLORS.Purple
            elseif obj.TextColor3 == old.Cyan then obj.TextColor3 = COLORS.Cyan
            elseif obj.TextColor3 == old.Pink then obj.TextColor3 = COLORS.Pink end
        elseif obj:IsA("Frame") then
            if obj.BackgroundColor3 == old.Purple then obj.BackgroundColor3 = COLORS.Purple
            elseif obj.BackgroundColor3 == old.Cyan then obj.BackgroundColor3 = COLORS.Cyan
            elseif obj.BackgroundColor3 == old.Pink then obj.BackgroundColor3 = COLORS.Pink end
        end
    end
    glowGradient.Color = ColorSequence.new(COLORS.Cyan, COLORS.Pink)
    if fovStroke then fovStroke.Color = COLORS.Cyan end
    crosshairDirty = true
end
cycleRow(settingsPage, "Accent palette", {"Nebula", "Arctic", "Sakura", "Emerald", "Crimson"}, CONFIG.Visuals.Accent, function(v)
    CONFIG.Visuals.Accent = v
    applyAccent()
end)
cycleRow(settingsPage, "Menu style", {"Galaxy", "Impact", "Minimal"}, CONFIG.Visuals.MenuStyle, function(v) CONFIG.Visuals.MenuStyle = v; applyMenuAppearance() end)
cycleRow(settingsPage, "Menu layout", {"Classic", "Wide", "Compact"}, CONFIG.Visuals.MenuLayout, function(v) CONFIG.Visuals.MenuLayout = v; applyMenuAppearance() end)
inputRow(settingsPage, "Interface scale", CONFIG.Visuals.UIScale, function(v)
    CONFIG.Visuals.UIScale = v
    mainScale.Scale = v
end, 0.75, 1.25)
toggle(settingsPage, "Show FPS / Ping watermark", CONFIG.Visuals.Watermark, function(v)
    CONFIG.Visuals.Watermark = v
    watermark.Visible = v
end)
section(settingsPage, "Keybinds")
BINDS = { Menu = CONFIG.MenuKey, AimToggle = Enum.KeyCode.Unknown, Fly = Enum.KeyCode.G, NoClip = Enum.KeyCode.N }
if loadedBindNames then
    for key, name in pairs(loadedBindNames) do
        if type(name) == "string" and Enum.KeyCode[name] then BINDS[key] = Enum.KeyCode[name] end
    end
    CONFIG.MenuKey = BINDS.Menu or CONFIG.MenuKey
end
local bindButtons = {}
bindButtons.Menu = bindRow(settingsPage, "Toggle menu", BINDS.Menu, function(k) BINDS.Menu = k; CONFIG.MenuKey = k end)
bindButtons.AimToggle = bindRow(settingsPage, "Toggle aimbot", nil, function(k) BINDS.AimToggle = k end)
bindButtons.Fly = bindRow(settingsPage, "Toggle fly", BINDS.Fly, function(k) BINDS.Fly = k end)
bindButtons.NoClip = bindRow(settingsPage, "Toggle noclip", BINDS.NoClip, function(k) BINDS.NoClip = k end)
section(crosshairPage, "Custom Crosshair")
toggle(crosshairPage, "Enable custom crosshair", CONFIG.Visuals.Crosshair, function(v) CONFIG.Visuals.Crosshair = v end)
cycleRow(crosshairPage, "Shape", {"Plus", "Cross", "Dot", "Circle", "T", "Four Dots", "Brackets"}, CONFIG.Visuals.CrosshairStyle, function(v) CONFIG.Visuals.CrosshairStyle = v; crosshairDirty = true end)
cycleRow(crosshairPage, "Base color", {"Cyan", "Pink", "Purple", "White", "Green", "Red"}, CONFIG.Visuals.CrosshairColor, function(v) CONFIG.Visuals.CrosshairColor = v; crosshairDirty = true end)
inputRow(crosshairPage, "Size", CONFIG.Visuals.CrosshairSize, function(v) CONFIG.Visuals.CrosshairSize = v; crosshairDirty = true end, 8, 80)
inputRow(crosshairPage, "Gap", CONFIG.Visuals.CrosshairGap, function(v) CONFIG.Visuals.CrosshairGap = v; crosshairDirty = true end, 0, 30)
inputRow(crosshairPage, "Thickness", CONFIG.Visuals.CrosshairThickness, function(v) CONFIG.Visuals.CrosshairThickness = v; crosshairDirty = true end, 1, 8)
toggle(crosshairPage, "Center dot", CONFIG.Visuals.CrosshairDot, function(v) CONFIG.Visuals.CrosshairDot = v; crosshairDirty = true end)
inputRow(crosshairPage, "Rotation (degrees)", CONFIG.Visuals.CrosshairRotation, function(v) CONFIG.Visuals.CrosshairRotation = v; crosshairDirty = true end, -180, 180)
cycleRow(crosshairPage, "Center dot color", {"Cyan", "Pink", "Purple", "White", "Green", "Red"}, CONFIG.Visuals.CrosshairDotColor, function(v) CONFIG.Visuals.CrosshairDotColor = v; crosshairDirty = true end)
inputRow(crosshairPage, "Center dot size", CONFIG.Visuals.CrosshairDotSize, function(v) CONFIG.Visuals.CrosshairDotSize = v; crosshairDirty = true end, 1, 12)
inputRow(crosshairPage, "Center dot transparency (%)", CONFIG.Visuals.CrosshairDotTransparency, function(v) CONFIG.Visuals.CrosshairDotTransparency = v; crosshairDirty = true end, 0, 100)
section(crosshairPage, "Animation")
toggle(crosshairPage, "Spin Crosshair", CONFIG.Visuals.CrosshairSpin, function(v) CONFIG.Visuals.CrosshairSpin = v end)
inputRow(crosshairPage, "Spin speed (degrees/sec)", CONFIG.Visuals.CrosshairSpinSpeed, function(v) CONFIG.Visuals.CrosshairSpinSpeed = v end, 0, 720)
toggle(crosshairPage, "Rainbow", CONFIG.Visuals.CrosshairRainbow, function(v) CONFIG.Visuals.CrosshairRainbow = v; crosshairDirty = true end)
inputRow(crosshairPage, "Rainbow speed", CONFIG.Visuals.CrosshairRainbowSpeed, function(v) CONFIG.Visuals.CrosshairRainbowSpeed = v end, 0.1, 3)
local crosshairInfo = make("TextLabel", {BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 34), Font = Enum.Font.Gotham, Text = "Spin rotates the reticle around screen center. Rainbow cycles its colors locally; both effects are saved in CFG.", TextColor3 = COLORS.Muted, TextSize = 10, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left}, crosshairPage)
toggle(settingsPage, "Show Roblox cursor", UserInputService.MouseIconEnabled, function(v) UserInputService.MouseIconEnabled = v end)
section(settingsPage, "Configuration")
actionButton(settingsPage, "SAVE CFG", function()
    local ok = saveConfig()
    if not ok then warn("[Universal Galaxy] CFG save failed or executor file API unavailable") end
end)
actionButton(settingsPage, "LOAD CFG", function()
    if not loadConfig() then warn("[Universal Galaxy] CFG file unavailable or invalid"); return end
    if loadedBindNames then
        for k, v in pairs(loadedBindNames) do if type(v) == "string" and Enum.KeyCode[v] then BINDS[k] = Enum.KeyCode[v] end end
        CONFIG.MenuKey = BINDS.Menu or CONFIG.MenuKey
        for key, button in pairs(bindButtons) do if BINDS[key] then button.Text = BINDS[key].Name end end
    end
    hitSoundIdBox.Text = CONFIG.HitSound.SoundId or "rbxasset://sounds/electronicpingshort.wav"
    mainScale.Scale = math.clamp(tonumber(CONFIG.Visuals.UIScale) or 1, 0.75, 1.25)
    watermark.Visible = CONFIG.Visuals.Watermark ~= false
    hitSound.Volume = CONFIG.HitSound.Volume
    hitSound.PlaybackSpeed = CONFIG.HitSound.PlaybackSpeed
    if Workspace.CurrentCamera then Workspace.CurrentCamera.FieldOfView = CONFIG.Visuals.CameraFOV end
    LocalPlayer.CameraMode = CONFIG.Visuals.FirstPerson and Enum.CameraMode.LockFirstPerson or Enum.CameraMode.Classic
    if CONFIG.Visuals.ThirdPerson and not CONFIG.Visuals.FirstPerson then
        LocalPlayer.CameraMinZoomDistance = CONFIG.Visuals.ThirdPersonDistance
        LocalPlayer.CameraMaxZoomDistance = CONFIG.Visuals.ThirdPersonDistance
    else
        LocalPlayer.CameraMinZoomDistance = 0.5
        LocalPlayer.CameraMaxZoomDistance = 128
    end
    crosshairDirty = true
    applyAccent()
    applyMenuAppearance()
end)
actionButton(settingsPage, "UNLOAD SCRIPT", function() if gui and gui.Parent then gui:Destroy() end end)


-- Autosave every 2 seconds when the serialized settings change.
task.spawn(function()
    local last = nil
    while gui.Parent do
        local ok, encoded = pcall(function() return HttpService:JSONEncode(cfgSnapshot()) end)
        if ok and encoded ~= last then
            if saveConfig() then last = encoded end
        end
        task.wait(2)
    end
end)

-- Keep every sidebar tab on its own row; unordered pairs previously caused
-- newly-added tabs to overlap Combat, making the Aimbot page appear missing.
local sidebarOrder = {"Main", "Visuals", "Custom Crosshair", "Hitboxes", "World", "Movement", "Settings"}
for index, name in ipairs(sidebarOrder) do
    local button = tabButtons[name]
    if button then
        button.Position = UDim2.fromOffset(6, 8 + (index - 1) * 48)
        button.Size = UDim2.new(1, -12, 0, 44)
    end
end
setPage("Main")

-- Drag window by topbar.
do
    local dragging, dragStart, startPos = false, nil, nil
    top.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging, dragStart, startPos = true, input.Position, main.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    globalConnections[#globalConnections + 1] = UserInputService.InputChanged:Connect(function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            local delta = input.Position - dragStart
            main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
end

local menuOpen = false
local function setMenuVisible(value)
    menuOpen = value
    if value then
        main.Visible = true
        local sizes = { Classic = UDim2.fromOffset(920, 620), Wide = UDim2.fromOffset(1040, 680), Compact = UDim2.fromOffset(760, 520) }
        local targetSize = sizes[CONFIG.Visuals.MenuLayout] or sizes.Classic
        pcall(function() tween(main, 0.28, { Size = targetSize }) end)
        main.Size = targetSize
    else
        pcall(function() tween(main, 0.16, { Size = UDim2.fromOffset(570, 380) }) end)
        task.delay(0.17, function() if not menuOpen and main.Parent then main.Visible = false end end)
    end
end
close.Activated:Connect(function() setMenuVisible(false) end)

-- Do not start hidden or depend on a tween to reveal the interface.
-- Keep the default geometry if an animation/API call fails in an executor.
main.Visible = true
main.Size = UDim2.fromOffset(610, 410)
gui.Enabled = true
pcall(applyMenuAppearance)
pcall(function() mainScale.Scale = math.clamp(tonumber(CONFIG.Visuals.UIScale) or 1, 0.75, 1.25) end)
main.Visible = true
main.Size = UDim2.fromOffset(610, 410)
menuOpen = true
local aimToggleActive = false
globalConnections[#globalConnections + 1] = UserInputService.InputBegan:Connect(function(input, processed)
    if bindCapture or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if input.KeyCode == BINDS.Menu or input.KeyCode == Enum.KeyCode.RightShift then setMenuVisible(not menuOpen); return end
    if processed then return end
    if input.KeyCode == BINDS.AimToggle then aimToggleActive = not aimToggleActive end
    if input.KeyCode == BINDS.Fly then CONFIG.Movement.Fly = not CONFIG.Movement.Fly end
    if input.KeyCode == BINDS.NoClip then CONFIG.Movement.NoClip = not CONFIG.Movement.NoClip end
end)

-- FOV indicator.
local fovCircle = make("Frame", {
    Name = "AimFOV", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(CONFIG.Aim.FOV * 2, CONFIG.Aim.FOV * 2), BackgroundTransparency = 1,
    Visible = false,
}, gui)
fovStroke = make("UIStroke", { Color = COLORS.Cyan, Transparency = 0.25, Thickness = 1.2 }, fovCircle)
corner(fovCircle, 1000)

local crosshair = make("Frame", {
    Name = "GalaxyCrosshair", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(90, 90), BackgroundTransparency = 1, Visible = CONFIG.Visuals.Crosshair,
}, gui)
local function getCrosshairColor()
    local palette = { Cyan = COLORS.Cyan, Pink = COLORS.Pink, Purple = COLORS.Purple, White = COLORS.Text,
        Green = COLORS.Green, Red = Color3.fromRGB(255, 75, 90) }
    return palette[CONFIG.Visuals.CrosshairColor] or COLORS.Cyan
end
local function crosshairPart(size, pos, color)
    return make("Frame", { Size = size, Position = pos, BackgroundColor3 = color or getCrosshairColor(), BorderSizePixel = 0 }, crosshair)
end
local function rebuildCrosshair()
    for _, child in ipairs(crosshair:GetChildren()) do child:Destroy() end
    local size, gap, thick = CONFIG.Visuals.CrosshairSize, CONFIG.Visuals.CrosshairGap, CONFIG.Visuals.CrosshairThickness
    crosshair.Rotation = math.clamp(tonumber(CONFIG.Visuals.CrosshairRotation) or 0, -180, 180)
    local half, mid, arm, color = math.floor(size / 2), math.floor(thick / 2), math.max(2, math.floor(size / 2) - gap), getCrosshairColor()
    local style = CONFIG.Visuals.CrosshairStyle
    if style == "Dot" then
        local dot = crosshairPart(UDim2.fromOffset(thick * 2 + 1, thick * 2 + 1), UDim2.new(0.5, -thick, 0.5, -thick), color); corner(dot, 20)
    elseif style == "Circle" then
        local ring = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1 }, crosshair)
        corner(ring, 100); make("UIStroke", { Color = color, Thickness = thick }, ring)
    elseif style == "Four Dots" then
        for _, o in ipairs({{-gap-thick,-gap-thick},{gap,-gap-thick},{-gap-thick,gap},{gap,gap}}) do
            local dot = crosshairPart(UDim2.fromOffset(thick*2,thick*2), UDim2.new(0.5,o[1],0.5,o[2]), color); corner(dot,20)
        end
    elseif style == "Brackets" then
        local len = math.max(5, math.floor(size * 0.28))
        for _, o in ipairs({{-half,-half, len,thick,0},{-half,-half,thick,len,0},{half-len,-half,len,thick,0},{half-thick,-half,thick,len,0},{-half,half-thick,len,thick,0},{-half,half-len,thick,len,0},{half-len,half-thick,len,thick,0},{half-thick,half-len,thick,len,0}}) do
            crosshairPart(UDim2.fromOffset(o[3],o[4]), UDim2.new(0.5,o[1],0.5,o[2]), color)
        end
    elseif style == "Cross" then
        local diag = math.max(4, math.floor(arm * 0.72))
        local a = crosshairPart(UDim2.fromOffset(diag,thick), UDim2.new(0.5,-diag/2,0.5,-thick/2), color); a.Rotation = 45
        local b = crosshairPart(UDim2.fromOffset(diag,thick), UDim2.new(0.5,-diag/2,0.5,-thick/2), color); b.Rotation = -45
    else
        crosshairPart(UDim2.fromOffset(thick,arm), UDim2.new(0.5,-mid,0.5,-gap-arm), color)
        crosshairPart(UDim2.fromOffset(thick,arm), UDim2.new(0.5,-mid,0.5,gap), color)
        crosshairPart(UDim2.fromOffset(arm,thick), UDim2.new(0.5,-gap-arm,0.5,-mid), color)
        if style ~= "T" then crosshairPart(UDim2.fromOffset(arm,thick), UDim2.new(0.5,gap,0.5,-mid), color) end
    end
    if CONFIG.Visuals.CrosshairDot and style ~= "Dot" then
        local dotPalette = { Cyan = COLORS.Cyan, Pink = COLORS.Pink, Purple = COLORS.Purple, White = COLORS.Text, Green = COLORS.Green, Red = Color3.fromRGB(255,75,90) }
        local dotSize = math.clamp(tonumber(CONFIG.Visuals.CrosshairDotSize) or 4, 1, 12)
        local dot = crosshairPart(UDim2.fromOffset(dotSize,dotSize), UDim2.new(0.5,-dotSize/2,0.5,-dotSize/2), dotPalette[CONFIG.Visuals.CrosshairDotColor] or COLORS.Pink)
        dot.BackgroundTransparency = math.clamp((tonumber(CONFIG.Visuals.CrosshairDotTransparency) or 0) / 100, 0, 1)
        corner(dot,20)
    end
end
rebuildCrosshair()
local crosshairAnimationTime = 0
local function applyRainbowCrosshair()
    local speed = math.clamp(tonumber(CONFIG.Visuals.CrosshairRainbowSpeed) or 0.65, 0.1, 3)
    local hue = (crosshairAnimationTime * speed) % 1
    local rainbowColor = Color3.fromHSV(hue, 0.92, 1)
    for _, obj in ipairs(crosshair:GetDescendants()) do
        if obj:IsA("Frame") then
            obj.BackgroundColor3 = rainbowColor
        elseif obj:IsA("UIStroke") then
            obj.Color = rainbowColor
        end
    end
end

-- Local bullet trails: only projectiles explicitly attributed to the local player are visualized.
local bulletTrailSeen = setmetatable({}, {__mode = "k"})
local bulletTrailConnection
local bulletTrailPalette = {Cyan=COLORS.Cyan, Purple=Color3.fromRGB(175,120,255), Pink=Color3.fromRGB(255,110,190), Gold=Color3.fromRGB(255,195,65), White=Color3.fromRGB(245,245,255), Lime=Color3.fromRGB(135,255,100)}
local function isLocalProjectile(part)
    local current = part
    for _ = 1, 4 do
        if not current then break end
        local ownerId = current:GetAttribute("OwnerUserId") or current:GetAttribute("CreatorUserId") or current:GetAttribute("ShooterUserId")
        if ownerId and tonumber(ownerId) == LocalPlayer.UserId then return true end
        for _, child in ipairs(current:GetChildren()) do
            if (child:IsA("ObjectValue") and (child.Name == "creator" or child.Name == "Creator" or child.Name == "Owner") and child.Value == LocalPlayer)
                or (child:IsA("IntValue") or child:IsA("NumberValue")) and (child.Name == "OwnerUserId" or child.Name == "CreatorUserId") and tonumber(child.Value) == LocalPlayer.UserId then
                return true
            end
        end
        current = current.Parent
    end
    return false
end
local function addBulletTrail(instance)
    if not CONFIG.Visuals.BulletTracer or not instance:IsA("BasePart") or bulletTrailSeen[instance] then return end
    task.delay(0.05, function()
        if not instance.Parent or not CONFIG.Visuals.BulletTracer or not isLocalProjectile(instance) then return end
        bulletTrailSeen[instance] = true
        local a0 = Instance.new("Attachment")
        a0.Name = "UG_BulletTrail_A0"
        a0.Position = Vector3.new(0, 0, -math.max(instance.Size.Z, 0.25) * 0.5)
        a0.Parent = instance
        local a1 = Instance.new("Attachment")
        a1.Name = "UG_BulletTrail_A1"
        a1.Position = Vector3.new(0, 0, math.max(instance.Size.Z, 0.25) * 0.5)
        a1.Parent = instance
        local trail = Instance.new("Trail")
        trail.Name = "UG_LocalBulletTrail"
        trail.Attachment0, trail.Attachment1 = a0, a1
        trail.Lifetime = math.clamp(CONFIG.Visuals.BulletTracerLifetime or 0.7, 0.15, 3)
        trail.MinLength = 0.05
        trail.FaceCamera = true
        trail.WidthScale = NumberSequence.new(math.clamp(CONFIG.Visuals.BulletTracerWidth or 0.16, 0.03, 0.5))
        local colorName = CONFIG.Visuals.BulletTracerColor or "Cyan"
        if colorName == "Rainbow" then
            trail.Color = ColorSequence.new(Color3.fromHSV((os.clock() * 0.2) % 1, 0.9, 1), Color3.fromHSV((os.clock() * 0.2 + 0.25) % 1, 0.9, 1))
        else
            local color = bulletTrailPalette[colorName] or COLORS.Cyan
            trail.Color = ColorSequence.new(color)
        end
        trail.Parent = instance
        Debris:AddItem(trail, 5)
        Debris:AddItem(a0, 5)
        Debris:AddItem(a1, 5)
    end)
end
bulletTrailConnection = Workspace.DescendantAdded:Connect(addBulletTrail)

-- ESP objects are created per player and destroyed on removal.
local espObjects = {}
local SKELETON_BONES = {
    {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"LeftLowerArm", "LeftHand"},
    {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LeftLowerLeg", "LeftFoot"},
    {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"},
    -- R6 fallback connections; missing R15 parts are simply skipped.
    {"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"},
    {"Torso", "Left Leg"}, {"Torso", "Right Leg"},
}
local skeletonPalette = {Cyan=COLORS.Cyan, Purple=COLORS.Purple, Pink=COLORS.Pink, Gold=Color3.fromRGB(255,195,65), White=Color3.fromRGB(245,245,255), Lime=Color3.fromRGB(135,255,100)}
local function removeESP(player)
    local data = espObjects[player]
    if data then
        if data.Highlight then data.Highlight:Destroy() end
        if data.Billboard then data.Billboard:Destroy() end
        if data.Tracer then data.Tracer:Destroy() end
        if data.Direction then data.Direction:Destroy() end
        if data.Box then data.Box:Destroy() end
        if data.Skeleton then for _, line in ipairs(data.Skeleton) do line:Destroy() end end
        espObjects[player] = nil
    end
end

local function createESP(player)
    if player == LocalPlayer or espObjects[player] then return end
    local character = player.Character
    if not character then return end
    local root = character:FindFirstChild("HumanoidRootPart")
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not root or not humanoid then return end

    local highlight = make("Highlight", {
        Name = "GalaxyHighlight", Adornee = character, FillColor = COLORS.Purple,
        OutlineColor = COLORS.Cyan, FillTransparency = (CONFIG.ESP.ChamsTransparency or 78) / 100, OutlineTransparency = 0.08,
        DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
    }, character)
    local billboard = make("BillboardGui", {
        Name = "GalaxyInfo", Adornee = root, AlwaysOnTop = true, Size = UDim2.fromOffset(180, 48),
        StudsOffset = Vector3.new(0, 3, 0), Enabled = true,
    }, gui)
    local label = make("TextLabel", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold,
        TextColor3 = visualPalette[CONFIG.ESP.TextColor] or COLORS.Text, TextTransparency = (CONFIG.ESP.TextTransparency or 0) / 100, TextStrokeTransparency = 0.35, TextSize = CONFIG.ESP.TextSize or 14,
        Text = player.DisplayName, TextWrapped = true,
    }, billboard)
    local tracer = make("Frame", { Name = "GalaxyTracer", AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = COLORS.Cyan, BorderSizePixel = 0, Size = UDim2.fromOffset(0, 2), Visible = false }, gui)
    local direction = make("Frame", { Name = "GalaxyLookDirection", AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = COLORS.Gold, BorderSizePixel = 0, Size = UDim2.fromOffset(0, 2), Visible = false }, gui)
    local box = make("SelectionBox", { Name = "GalaxyBox", Adornee = character, Color3 = COLORS.Pink, LineThickness = 0.035, SurfaceTransparency = 1, Transparency = 0.05, Visible = false }, character)
    local skeleton = {}
    for i = 1, #SKELETON_BONES do
        skeleton[i] = make("Frame", {Name="GalaxySkeleton", AnchorPoint=Vector2.new(0,0.5), BackgroundColor3=COLORS.Cyan, BorderSizePixel=0, Size=UDim2.fromOffset(0,2), Visible=false}, gui)
    end
    espObjects[player] = { Highlight = highlight, Billboard = billboard, Label = label, Tracer = tracer, Direction = direction, Box = box, Skeleton = skeleton }
end

for _, player in ipairs(Players:GetPlayers()) do createESP(player) end
globalConnections[#globalConnections + 1] = Players.PlayerAdded:Connect(function(player)
    globalConnections[#globalConnections + 1] = player.CharacterAdded:Connect(function() task.wait(0.7); if gui.Parent then createESP(player) end end)
end)
globalConnections[#globalConnections + 1] = Players.PlayerRemoving:Connect(removeESP)
for _, player in ipairs(Players:GetPlayers()) do
    globalConnections[#globalConnections + 1] = player.CharacterAdded:Connect(function()
        task.wait(0.7)
        if gui.Parent then removeESP(player); createESP(player) end
    end)
end

local aiming = false
globalConnections[#globalConnections + 1] = UserInputService.InputBegan:Connect(function(input, processed)
    if not processed and input.UserInputType == Enum.UserInputType.MouseButton2 then aiming = true end
    if not processed and CONFIG.Visuals.ZoomEnabled and input.KeyCode == CONFIG.Visuals.ZoomKey then CONFIG.Visuals.ZoomActive = true end
end)
globalConnections[#globalConnections + 1] = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then aiming = false end
    if input.KeyCode == CONFIG.Visuals.ZoomKey then CONFIG.Visuals.ZoomActive = false end
end)

local function sameTeam(player)
    return LocalPlayer.Team ~= nil and player.Team == LocalPlayer.Team
end

local function getAimTarget()
    Camera = Workspace.CurrentCamera
    if not Camera then return nil end
    local mousePos = UserInputService:GetMouseLocation()
    -- 360 mode scores targets by camera angle instead of screen position/FOV.
    local bestPart, bestDistance = nil, CONFIG.Aim.Aim360 and math.huge or CONFIG.Aim.FOV
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and not (CONFIG.Aim.TeamCheck and sameTeam(player)) then
            local character = player.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local part = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
            local localCharacter = LocalPlayer.Character
            local localRoot = localCharacter and localCharacter:FindFirstChild("HumanoidRootPart")
            local targetRoot = character and character:FindFirstChild("HumanoidRootPart")
            local worldDistance = (localRoot and targetRoot) and (targetRoot.Position - localRoot.Position).Magnitude or math.huge
            if humanoid and humanoid.Health > 0 and part and worldDistance <= CONFIG.Aim.MaxDistance then
                local predictedPosition = part.Position + part.AssemblyLinearVelocity * CONFIG.Aim.Prediction
                local point, onScreen = Camera:WorldToViewportPoint(predictedPosition)
                local distance
                if CONFIG.Aim.Aim360 then
                    local direction = (predictedPosition - Camera.CFrame.Position).Unit
                    distance = math.deg(math.acos(math.clamp(Camera.CFrame.LookVector:Dot(direction), -1, 1)))
                elseif onScreen then
                    distance = (Vector2.new(point.X, point.Y) - mousePos).Magnitude
                end
                if distance and distance < bestDistance then
                    local visible = true
                    if CONFIG.Aim.VisibleOnly then
                        local params = RaycastParams.new()
                        params.FilterType = Enum.RaycastFilterType.Exclude
                        params.FilterDescendantsInstances = { LocalPlayer.Character, Camera }
                        local origin = Camera.CFrame.Position
                        local hit = Workspace:Raycast(origin, part.Position - origin, params)
                        visible = hit ~= nil and hit.Instance:IsDescendantOf(character)
                    end
                    if visible then bestPart, bestDistance = part, distance end
                end
            end
        end
    end
    return bestPart
end

-- NoClip stores each part's original collision state so it can be restored.
local noclipStates = setmetatable({}, { __mode = "k" })
local function applyNoClip(character)
    if not character then return end
    for _, part in ipairs(character:GetDescendants()) do
        if part:IsA("BasePart") then
            if noclipStates[part] == nil then noclipStates[part] = part.CanCollide end
            part.CanCollide = false
        end
    end
end
local function restoreNoClip()
    for part, original in pairs(noclipStates) do
        if part and part.Parent then part.CanCollide = original end
        noclipStates[part] = nil
    end
end

-- Client-side flight controller. Movement is camera-relative; Space/Ctrl move vertically.
local flyVelocity, flyGyro, flyRoot
local function stopFly()
    if flyVelocity then flyVelocity:Destroy(); flyVelocity = nil end
    if flyGyro then flyGyro:Destroy(); flyGyro = nil end
    flyRoot = nil
end
local function startFly(root)
    if not root then return end
    stopFly()
    flyRoot = root
    flyVelocity = Instance.new("BodyVelocity")
    flyVelocity.Name = "GalaxyFlyVelocity"
    flyVelocity.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    flyVelocity.Velocity = Vector3.zero
    flyVelocity.Parent = root
    flyGyro = Instance.new("BodyGyro")
    flyGyro.Name = "GalaxyFlyGyro"
    flyGyro.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    flyGyro.P = 9000
    flyGyro.CFrame = root.CFrame
    flyGyro.Parent = root
end

local fpsFrames, fpsElapsed, displayedFPS = 0, 0, 0
local watermarkElapsed = 0
local function readPing()
    local ok, value = pcall(function()
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)
    if ok and type(value) == "number" then return math.floor(value + 0.5) end
    local okText, textValue = pcall(function()
        return Stats.Network.ServerStatsItem["Data Ping"]:GetValueString()
    end)
    if okText and type(textValue) == "string" then
        local number = tonumber(string.match(textValue, "[%d%.]+"))
        if number then return math.floor(number + 0.5) end
    end
    return nil
end

local heartbeatConnection
-- NPC-only overlay module: excludes every character owned by a Player.
local npcVisuals = {}
local npcScanClock = 0
local function isPlayerCharacter(model)
    return Players:GetPlayerFromCharacter(model) ~= nil
end
local function removeNPCVisual(model)
    local v = npcVisuals[model]
    if v then
        if v.Tracer then v.Tracer:Destroy() end
        if v.Arrow then v.Arrow:Destroy() end
        npcVisuals[model] = nil
    end
end
local function addNPCVisual(model)
    if npcVisuals[model] or isPlayerCharacter(model) then return end
    local hum = model:FindFirstChildOfClass("Humanoid")
    local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
    if not hum or not root or not root:IsA("BasePart") then return end
    local tracer = make("Frame", {Name="GalaxyNPCTracer", AnchorPoint=Vector2.new(0,0.5), BackgroundColor3=COLORS.Cyan, BorderSizePixel=0, Size=UDim2.fromOffset(0,2), Visible=false}, gui)
    local arrow = make("TextLabel", {Name="GalaxyNPCArrow", BackgroundTransparency=1, Size=UDim2.fromOffset(20,20), AnchorPoint=Vector2.new(0.5,0.5), Font=Enum.Font.GothamBlack, Text="▲", TextColor3=COLORS.Gold, TextStrokeTransparency=0.15, TextSize=18, Visible=false}, gui)
    npcVisuals[model] = {Tracer=tracer, Arrow=arrow}
end
local function scanNPCs()
    local found = {}
    for _, obj in ipairs(Workspace:GetDescendants()) do
        if obj:IsA("Model") and not isPlayerCharacter(obj) then
            local hum = obj:FindFirstChildOfClass("Humanoid")
            local root = obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart
            if hum and hum.Health > 0 and root and root:IsA("BasePart") then
                found[obj] = true
                addNPCVisual(obj)
            end
        end
    end
    for model in pairs(npcVisuals) do
        if not model.Parent or not found[model] then removeNPCVisual(model) end
    end
end
local function updateNPCVisuals(localCharacter, camera)
    local localRoot = localCharacter and localCharacter:FindFirstChild("HumanoidRootPart")
    local viewport = camera and camera.ViewportSize
    for model, data in pairs(npcVisuals) do
        data.Tracer.Visible = false
        data.Arrow.Visible = false
        local hum = model:FindFirstChildOfClass("Humanoid")
        local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
        local dist = (localRoot and root) and (root.Position-localRoot.Position).Magnitude or math.huge
        local enabled = CONFIG.ESP.NPCEnabled and hum and hum.Health > 0 and root and dist <= (CONFIG.ESP.NPCMaxDistance or 1500)
        if enabled and camera and viewport then
            local point = camera:WorldToViewportPoint(root.Position)
            local onScreen = point.Z > 0 and point.X >= 0 and point.X <= viewport.X and point.Y >= 0 and point.Y <= viewport.Y
            if CONFIG.ESP.NPCTracers and onScreen and localRoot then
                local origin, originOnScreen = camera:WorldToViewportPoint(localRoot.Position)
                if originOnScreen and origin.Z > 0 then
                    local dx, dy = point.X-origin.X, point.Y-origin.Y
                    local len = math.sqrt(dx*dx+dy*dy)
                    data.Tracer.Position = UDim2.fromOffset(origin.X, origin.Y)
                    data.Tracer.Size = UDim2.fromOffset(len, math.clamp(CONFIG.ESP.TracerThickness or 2,1,6))
                    data.Tracer.Rotation = math.deg(math.atan2(dy,dx))
                    data.Tracer.Visible = len > 1
                end
            end
            if CONFIG.ESP.NPCArrows then
                local center = Vector2.new(viewport.X*0.5, viewport.Y*0.5)
                local dir
                if point.Z <= 0 then
                    dir = Vector2.new(-point.X+center.X, -point.Y+center.Y)
                else
                    dir = Vector2.new(point.X-center.X, point.Y-center.Y)
                end
                if dir.Magnitude < 0.01 then dir = Vector2.new(0,-1) end
                dir = dir.Unit
                local margin = math.max(24, (CONFIG.ESP.ArrowSize or 18)+8)
                local halfW, halfH = viewport.X*0.5-margin, viewport.Y*0.5-margin
                local scale = math.min(halfW/math.max(math.abs(dir.X),0.001), halfH/math.max(math.abs(dir.Y),0.001))
                local pos = center + dir*scale
                data.Arrow.Position = UDim2.fromOffset(pos.X,pos.Y)
                data.Arrow.Rotation = math.deg(math.atan2(dir.Y,dir.X))+90
                data.Arrow.TextSize = math.clamp(CONFIG.ESP.ArrowSize or 18,10,32)
                data.Arrow.Visible = not onScreen
            end
        end
    end
end

-- Local-only hitbox sizing for explicitly named NPC/training/test dummies. Player characters are excluded.
local hitboxOriginalSizes = {}
local hitboxScanClock = 0
local function isTrainingDummy(model)
    local n = string.lower(model.Name)
    return string.find(n, "dummy", 1, true) ~= nil
        or string.find(n, "training", 1, true) ~= nil
        or string.find(n, "target", 1, true) ~= nil
        or string.find(n, "test", 1, true) ~= nil
        or n == "npc"
end
local function restoreHitboxes()
    for part, originalSize in pairs(hitboxOriginalSizes) do
        if part and part.Parent then pcall(function() part.Size = originalSize end) end
        hitboxOriginalSizes[part] = nil
    end
end
local function updateTrainingHitboxes()
    if not CONFIG.Hitboxes.Enabled then restoreHitboxes(); return end
    local found = {}
    for _, model in ipairs(Workspace:GetDescendants()) do
        if model:IsA("Model") and not isPlayerCharacter(model) and isTrainingDummy(model) then
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            if humanoid and humanoid.Health > 0 then
                local head = model:FindFirstChild("Head")
                local function applyPart(part, enabled, scale)
                    if not part or not part:IsA("BasePart") then return end
                    if enabled then
                        if not hitboxOriginalSizes[part] then hitboxOriginalSizes[part] = part.Size end
                        local base = hitboxOriginalSizes[part]
                        local factor = math.clamp(tonumber(scale) or 1, 1, 4)
                        part.Size = base * factor
                        found[part] = true
                    end
                end
                applyPart(head, CONFIG.Hitboxes.HeadEnabled, CONFIG.Hitboxes.HeadScale)
                -- R15 has separate upper/lower torso parts; R6 uses a single Torso.
                local upperTorso = model:FindFirstChild("UpperTorso")
                local lowerTorso = model:FindFirstChild("LowerTorso")
                if upperTorso or lowerTorso then
                    applyPart(upperTorso, CONFIG.Hitboxes.TorsoEnabled, CONFIG.Hitboxes.TorsoScale)
                    applyPart(lowerTorso, CONFIG.Hitboxes.TorsoEnabled, CONFIG.Hitboxes.TorsoScale)
                else
                    applyPart(model:FindFirstChild("Torso"), CONFIG.Hitboxes.TorsoEnabled, CONFIG.Hitboxes.TorsoScale)
                end
            end
        end
    end
    for part, originalSize in pairs(hitboxOriginalSizes) do
        if not found[part] then
            if part and part.Parent then pcall(function() part.Size = originalSize end) end
            hitboxOriginalSizes[part] = nil
        end
    end
end

heartbeatConnection = RunService.RenderStepped:Connect(function(dt)
    refreshViewModel()
    fpsFrames += 1
    fpsElapsed += dt
    watermarkElapsed += dt
    if fpsElapsed >= 1 then
        displayedFPS = math.floor(fpsFrames / fpsElapsed + 0.5)
        fpsFrames, fpsElapsed = 0, 0
    end
    if watermarkElapsed >= 1 then
        watermarkElapsed = 0
        if CONFIG.Visuals.Watermark ~= false then
            local ping = readPing()
            watermarkLabel.Text = string.format("GGcheatsClient  |  FPS: %d  |  Ping: %s", displayedFPS, ping and (tostring(ping) .. " ms") or "N/A")
        end
    end
    Camera = Workspace.CurrentCamera
    npcScanClock += dt
    if npcScanClock >= 1.25 then npcScanClock = 0; if CONFIG.ESP.NPCEnabled then scanNPCs() end end
    hitboxScanClock += dt
    if hitboxScanClock >= 0.75 then hitboxScanClock = 0; updateTrainingHitboxes() end
    updateNPCVisuals(LocalPlayer.Character, Camera)
    fovCircle.Size = UDim2.fromOffset(CONFIG.Aim.FOV * 2, CONFIG.Aim.FOV * 2)
    fovCircle.Visible = CONFIG.Aim.Enabled
    fovCircle.Position = UDim2.fromOffset(UserInputService:GetMouseLocation().X, UserInputService:GetMouseLocation().Y)
    crosshair.Visible = CONFIG.Visuals.Crosshair
    if crosshairDirty then rebuildCrosshair(); crosshairDirty = false end
    crosshairAnimationTime += dt
    if CONFIG.Visuals.CrosshairSpin then
        local spinSpeed = math.clamp(tonumber(CONFIG.Visuals.CrosshairSpinSpeed) or 120, 0, 720)
        crosshair.Rotation = ((tonumber(CONFIG.Visuals.CrosshairRotation) or 0) + crosshairAnimationTime * spinSpeed) % 360
    else
        crosshair.Rotation = math.clamp(tonumber(CONFIG.Visuals.CrosshairRotation) or 0, -180, 180)
    end
    if CONFIG.Visuals.CrosshairRainbow then applyRainbowCrosshair() end
    local baseFOV = CONFIG.Visuals.StretchEnabled and CONFIG.Visuals.StretchFOV or CONFIG.Visuals.CameraFOV
    local desiredFOV = (CONFIG.Visuals.ZoomEnabled and CONFIG.Visuals.ZoomActive) and CONFIG.Visuals.ZoomFOV or baseFOV
    if Camera then Camera.FieldOfView += (desiredFOV - Camera.FieldOfView) * 0.22 end

    -- Movement override; server-authoritative games may reset this value.
    local character = LocalPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if humanoid and CONFIG.Movement.Enabled then
        if originalWalkSpeed == nil then originalWalkSpeed = humanoid.WalkSpeed end
        if humanoid.WalkSpeed ~= CONFIG.Movement.WalkSpeed then humanoid.WalkSpeed = CONFIG.Movement.WalkSpeed end
    elseif humanoid and originalWalkSpeed ~= nil then
        humanoid.WalkSpeed = originalWalkSpeed
        originalWalkSpeed = nil
    end

    if CONFIG.Movement.NoClip then
        applyNoClip(character)
    elseif next(noclipStates) ~= nil then
        restoreNoClip()
    end

    local root = character and character:FindFirstChild("HumanoidRootPart")
    if CONFIG.Movement.Fly and root then
        if not flyRoot or flyRoot ~= root or not flyVelocity or not flyVelocity.Parent then startFly(root) end
        if flyVelocity and Camera then
            local move = Vector3.zero
            local look = Camera.CFrame.LookVector
            local right = Camera.CFrame.RightVector
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += look end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= look end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += right end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= right end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.yAxis end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl) then move -= Vector3.yAxis end
            if move.Magnitude > 0 then move = move.Unit end
            flyVelocity.Velocity = move * CONFIG.Movement.FlySpeed
            flyGyro.CFrame = CFrame.lookAt(root.Position, root.Position + look)
        end
    elseif flyVelocity or flyGyro then
        stopFly()
    end

    -- ESP visibility and live label updates.
    for player, data in pairs(espObjects) do
        local targetCharacter = player.Character
        local targetHumanoid = targetCharacter and targetCharacter:FindFirstChildOfClass("Humanoid")
        local targetRoot = targetCharacter and targetCharacter:FindFirstChild("HumanoidRootPart")
        local localRoot = character and character:FindFirstChild("HumanoidRootPart")
        local worldDistance = (localRoot and targetRoot) and (targetRoot.Position - localRoot.Position).Magnitude or math.huge
        local allowed = CONFIG.ESP.Enabled and targetCharacter ~= nil and targetHumanoid ~= nil and worldDistance <= CONFIG.ESP.MaxDistance
        if allowed and CONFIG.ESP.TeamCheck and sameTeam(player) then allowed = false end
        data.Highlight.Enabled = allowed and CONFIG.ESP.Chams
        data.Highlight.FillTransparency = math.clamp((CONFIG.ESP.ChamsTransparency or 78) / 100, 0, 1)
        data.Label.TextSize = math.clamp(CONFIG.ESP.TextSize or 14, 8, 28)
        data.Label.TextColor3 = visualPalette[CONFIG.ESP.TextColor] or COLORS.Text
        data.Label.TextTransparency = math.clamp((CONFIG.ESP.TextTransparency or 0) / 100, 0, 1)
        data.Box.Visible = allowed and CONFIG.ESP.Boxes
        data.Billboard.Enabled = allowed and (CONFIG.ESP.Names or CONFIG.ESP.Distance or CONFIG.ESP.Health)
        -- Reset both overlay lines every frame; this prevents stale lines when a target
        -- leaves the viewport, respawns, or becomes filtered by team/distance.
        data.Tracer.Visible = false
        data.Direction.Visible = false
        local function setScreenLine(line, fromPoint, toPoint, thickness)
            if not (fromPoint and toPoint) then return end
            local dx, dy = toPoint.X - fromPoint.X, toPoint.Y - fromPoint.Y
            local length = math.sqrt(dx * dx + dy * dy)
            if length < 1 or length ~= length then return end
            line.Position = UDim2.fromOffset(fromPoint.X, fromPoint.Y)
            line.Size = UDim2.fromOffset(length, math.clamp(tonumber(thickness) or 2, 1, 6))
            line.Rotation = math.deg(math.atan2(dy, dx))
            line.Visible = true
        end
        if allowed and targetRoot and Camera then
            local viewport = Camera.ViewportSize
            if CONFIG.ESP.Tracers then
                local screen, depth = Camera:WorldToViewportPoint(targetRoot.Position)
                if depth and screen.Z > 0 and screen.X >= 0 and screen.X <= viewport.X and screen.Y >= 0 and screen.Y <= viewport.Y then
                    -- WorldToViewportPoint coordinates match this ScreenGui (IgnoreGuiInset=true).
                    local center = Vector2.new(viewport.X * 0.5, viewport.Y * 0.5)
                    setScreenLine(data.Tracer, center, Vector2.new(screen.X, screen.Y), CONFIG.ESP.TracerThickness)
                end
            end
            if CONFIG.ESP.LookDirection then
                local start3D = targetRoot.Position + Vector3.new(0, 0.35, 0)
                local finish3D = start3D + targetRoot.CFrame.LookVector * math.clamp(tonumber(CONFIG.ESP.DirectionLength) or 8, 2, 30)
                local a, aOnScreen = Camera:WorldToViewportPoint(start3D)
                local b, bOnScreen = Camera:WorldToViewportPoint(finish3D)
                if aOnScreen and bOnScreen and a.Z > 0 and b.Z > 0 then
                    setScreenLine(data.Direction, Vector2.new(a.X, a.Y), Vector2.new(b.X, b.Y), CONFIG.ESP.DirectionThickness)
                end
            end
        end
        local skeletonOn = allowed and CONFIG.ESP.Skeletons and Camera ~= nil
        local skeletonColor = skeletonPalette[CONFIG.ESP.SkeletonColor] or COLORS.Cyan
        for i, line in ipairs(data.Skeleton or {}) do
            line.Visible = false
            if skeletonOn then
                local bone = SKELETON_BONES[i]
                local a = targetCharacter:FindFirstChild(bone[1])
                local b = targetCharacter:FindFirstChild(bone[2])
                if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
                    local pa, va = Camera:WorldToViewportPoint(a.Position)
                    local pb, vb = Camera:WorldToViewportPoint(b.Position)
                    if va and vb and pa.Z > 0 and pb.Z > 0 then
                        -- Visible-only: do not draw a bone if world geometry blocks the camera ray.
                        local rayParams = RaycastParams.new()
                        rayParams.FilterType = Enum.RaycastFilterType.Exclude
                        rayParams.FilterDescendantsInstances = {character, targetCharacter}
                        local blocked = Workspace:Raycast(Camera.CFrame.Position, a.Position - Camera.CFrame.Position, rayParams)
                        if not blocked then
                            local dx, dy = pb.X-pa.X, pb.Y-pa.Y
                            line.Position = UDim2.fromOffset(pa.X, pa.Y)
                            line.Size = UDim2.fromOffset(math.sqrt(dx*dx+dy*dy), CONFIG.ESP.SkeletonThickness)
                            line.Rotation = math.deg(math.atan2(dy, dx))
                            line.BackgroundColor3 = skeletonColor
                            line.Visible = true
                        end
                    end
                end
            end
        end
        if allowed then
            local pieces = {}
            if CONFIG.ESP.Names then table.insert(pieces, player.DisplayName) end
            if CONFIG.ESP.Distance and targetRoot and character and character:FindFirstChild("HumanoidRootPart") then
                local dist = (targetRoot.Position - character.HumanoidRootPart.Position).Magnitude
                table.insert(pieces, string.format("%d studs", math.floor(dist)))
            end
            if CONFIG.ESP.Health then table.insert(pieces, string.format("HP %d", math.floor(targetHumanoid.Health))) end
            data.Label.Text = table.concat(pieces, "  •  ")
        end
    end

    local aimInputActive = (aiming and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)) or aimToggleActive
    if CONFIG.Aim.Enabled and aimInputActive then
        local target = getAimTarget()
        if target and Camera then
            local predictedPosition = target.Position + target.AssemblyLinearVelocity * CONFIG.Aim.Prediction
            local desired = CFrame.lookAt(Camera.CFrame.Position, predictedPosition)
            Camera.CFrame = Camera.CFrame:Lerp(desired, CONFIG.Aim.Smoothness)
        end
    end
end)

-- Animate the accent line for the requested motion aesthetic.
task.spawn(function()
    local rotation = 0
    while gui.Parent do
        rotation = (rotation + 1) % 360
        glowGradient.Rotation = rotation
        task.wait(0.035)
    end
end)

-- Re-attach local-only cosmetics after respawn.
LocalPlayer.CharacterAdded:Connect(function()
    task.wait(1)
    if gui.Parent then rebuildCosmetics() end
end)

-- Best-effort cleanup if the GUI is removed.
gui.Destroying:Connect(function()
    pcall(saveConfig)
    if heartbeatConnection then heartbeatConnection:Disconnect() end
    if bulletTrailConnection then bulletTrailConnection:Disconnect() end
    for _, connection in ipairs(globalConnections) do pcall(function() connection:Disconnect() end) end
    if bindCapture then pcall(function() bindCapture:Disconnect() end); bindCapture = nil end
    stopFly()
    restoreHitboxes()
    if hitSound then hitSound:Destroy() end
    clearCosmetics()
    CONFIG.Visuals.ViewModelChams = false
    CONFIG.Visuals.WeaponChams = false
    CONFIG.Visuals.PlayerChams = false
    refreshViewModel()
    if activeCustomSky then activeCustomSky:Destroy(); activeCustomSky = nil end
    for _, child in ipairs(Lighting:GetChildren()) do
        if child:IsA("Sky") and child:GetAttribute("UG_CustomSkybox") then child:Destroy() end
    end
    stopWorldParticles()
    CONFIG.Optimizer.Enabled = false
    restoreOptimizer()
    Lighting.ClockTime, Lighting.Brightness = originalLighting.ClockTime, originalLighting.Brightness
    Lighting.Ambient, Lighting.OutdoorAmbient = originalLighting.Ambient, originalLighting.OutdoorAmbient
    Lighting.FogColor, Lighting.FogStart, Lighting.FogEnd = originalLighting.FogColor, originalLighting.FogStart, originalLighting.FogEnd
    if worldAtmosphere and originalAtmosphere then
        worldAtmosphere.Color, worldAtmosphere.Decay = originalAtmosphere.Color, originalAtmosphere.Decay
        worldAtmosphere.Density, worldAtmosphere.Haze, worldAtmosphere.Glare = originalAtmosphere.Density, originalAtmosphere.Haze, originalAtmosphere.Glare
    end
    restoreNoClip()
    local currentCharacter = LocalPlayer.Character
    local currentHumanoid = currentCharacter and currentCharacter:FindFirstChildOfClass("Humanoid")
    if currentHumanoid and originalWalkSpeed ~= nil then currentHumanoid.WalkSpeed = originalWalkSpeed end
    LocalPlayer.CameraMode = originalCameraMode
    LocalPlayer.CameraMinZoomDistance = originalCameraMinZoom
    LocalPlayer.CameraMaxZoomDistance = originalCameraMaxZoom
    if Workspace.CurrentCamera then Workspace.CurrentCamera.FieldOfView = originalCameraFOV end
    for player in pairs(espObjects) do removeESP(player) end
    for model in pairs(npcVisuals) do removeNPCVisual(model) end
end)

print("[GGcheats] Universal Galaxy loaded. Menu key: " .. BINDS.Menu.Name)

--[[
  UNIVERSAL GALAXY | Roblox client-side utility UI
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
    ESP = { Enabled = false, Names = true, Distance = true, Health = true, TeamCheck = false, Tracers = false, Chams = true, Boxes = false, MaxDistance = 1500 },
    Visuals = { CameraFOV = 70, FirstPerson = false, ThirdPerson = false, ThirdPersonDistance = 12, StretchEnabled = false, StretchFOV = 85, Crosshair = true, CrosshairStyle = "Plus", CrosshairSize = 24, CrosshairGap = 5, CrosshairThickness = 2, CrosshairColor = "Cyan", CrosshairDot = false, MenuStyle = "Galaxy", MenuLayout = "Classic" },
    Movement = { Enabled = false, WalkSpeed = 24, NoClip = false, Fly = false, FlySpeed = 55 },
    SilentAim = { Enabled = false, FOV = 120, MaxDistance = 1000, Prediction = 0.12, TeamCheck = true },
    HitSound = { Enabled = false, SoundId = "", Volume = 0.7, PlaybackSpeed = 1.0 },
    MenuKey = Enum.KeyCode.RightShift,
}

local COLORS = {
    Background = Color3.fromRGB(10, 8, 22),
    Panel = Color3.fromRGB(19, 14, 39),
    Panel2 = Color3.fromRGB(29, 19, 57),
    Purple = Color3.fromRGB(151, 83, 255),
    Pink = Color3.fromRGB(255, 76, 190),
    Cyan = Color3.fromRGB(86, 220, 255),
    Text = Color3.fromRGB(242, 237, 255),
    Muted = Color3.fromRGB(157, 146, 184),
    Green = Color3.fromRGB(100, 255, 180),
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
    Size = UDim2.fromOffset(610, 410),
    BackgroundColor3 = COLORS.Background,
    BorderSizePixel = 0,
    -- Safe boot: show the window as soon as its Instance exists.
    -- If a later optional module errors, the menu will not remain hidden.
    Visible = true,
}, gui)
corner(main, 16)
stroke(main, COLORS.Purple, 0.12, 1.4)
make("UIGradient", {
    Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(22, 12, 47)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(10, 9, 25)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(31, 10, 42)),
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
    Font = Enum.Font.GothamBlack, Text = "UNIVERSAL  GALAXY", TextColor3 = COLORS.Text,
    TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left,
}, top)
local subtitle = make("TextLabel", {
    BackgroundTransparency = 1, Position = UDim2.fromOffset(5, 32), Size = UDim2.new(1, -100, 0, 18),
    Font = Enum.Font.GothamMedium, Text = "IMPACT  /  GALAXY  /  MOTION", TextColor3 = COLORS.Muted,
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
    Name = "Sidebar", Position = UDim2.fromOffset(14, 82), Size = UDim2.fromOffset(142, 312),
    BackgroundColor3 = COLORS.Panel, BorderSizePixel = 0,
}, main)
corner(sidebar, 12)

local content = make("Frame", {
    Name = "Content", Position = UDim2.fromOffset(168, 82), Size = UDim2.new(1, -182, 1, -98),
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
        Name = name .. "Tab", Size = UDim2.new(1, -16, 0, 38), Position = UDim2.fromOffset(8, 0),
        BackgroundColor3 = COLORS.Panel, BorderSizePixel = 0, AutoButtonColor = false,
        Text = "   " .. name, TextColor3 = COLORS.Muted, TextSize = 12,
        Font = Enum.Font.GothamSemibold, TextXAlignment = Enum.TextXAlignment.Left,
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

local aimPage = createPage("Combat")
section(aimPage, "Target assistance")
toggle(aimPage, "Aimbot (hold RMB)", CONFIG.Aim.Enabled, function(v) CONFIG.Aim.Enabled = v end)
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
local hitSoundIdRow = make("Frame", { Size = UDim2.new(1, -4, 0, 42), BackgroundColor3 = COLORS.Panel2, BorderSizePixel = 0 }, aimPage)
corner(hitSoundIdRow, 9)
make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -125, 1, 0), Font = Enum.Font.GothamMedium, Text = "Roblox Sound ID", TextColor3 = COLORS.Text, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left }, hitSoundIdRow)
local hitSoundIdBox = make("TextBox", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(105, 26), BackgroundColor3 = COLORS.Background, BorderSizePixel = 0, Font = Enum.Font.GothamBold, Text = CONFIG.HitSound.SoundId, PlaceholderText = "Sound ID", TextColor3 = COLORS.Cyan, PlaceholderColor3 = COLORS.Muted, TextSize = 11, ClearTextOnFocus = false }, hitSoundIdRow)
corner(hitSoundIdBox, 7)
hitSoundIdBox.FocusLost:Connect(function()
    local digits = string.match(hitSoundIdBox.Text, "%d+")
    if not digits then hitSoundIdBox.Text = CONFIG.HitSound.SoundId; return end
    CONFIG.HitSound.SoundId = digits
    hitSoundIdBox.Text = digits
end)
inputRow(aimPage, "HitSound volume (0-1)", CONFIG.HitSound.Volume, function(v) CONFIG.HitSound.Volume = v end, 0, 1)
inputRow(aimPage, "HitSound pitch (0.5-2)", CONFIG.HitSound.PlaybackSpeed, function(v) CONFIG.HitSound.PlaybackSpeed = v end, 0.5, 2)
local hitSound = make("Sound", { Name = "GGcheatsHitSound", Volume = CONFIG.HitSound.Volume, PlaybackSpeed = CONFIG.HitSound.PlaybackSpeed }, SoundService)
local hitConfirmed = make("BindableEvent", { Name = "HitConfirmed" }, gui)
local function playHitSound()
    if not CONFIG.HitSound.Enabled then return end
    local id = tostring(CONFIG.HitSound.SoundId or "")
    if id == "" then return end
    hitSound.SoundId = "rbxassetid://" .. id
    hitSound.Volume = math.clamp(CONFIG.HitSound.Volume, 0, 1)
    hitSound.PlaybackSpeed = math.clamp(CONFIG.HitSound.PlaybackSpeed, 0.5, 2)
    hitSound:Stop()
    hitSound:Play()
end
hitConfirmed.Event:Connect(playHitSound)
actionButton(aimPage, "PREVIEW HITSOUND", function()
    if CONFIG.HitSound.SoundId == "" then
        warn("[GGcheats] Enter a Roblox Sound ID first")
        return
    end
    local wasEnabled = CONFIG.HitSound.Enabled
    CONFIG.HitSound.Enabled = true
    playHitSound()
    CONFIG.HitSound.Enabled = wasEnabled
end)
local hitSoundInfo = make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 44), Font = Enum.Font.Gotham, Text = "Hit trigger: game-specific. Preview works now; a compatible game adapter must fire HitConfirmed when a confirmed hit occurs.", TextColor3 = COLORS.Muted, TextSize = 10, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left }, aimPage)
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
section(espPage, "Player overlay")
toggle(espPage, "Enable ESP", CONFIG.ESP.Enabled, function(v) CONFIG.ESP.Enabled = v end)
toggle(espPage, "Names", CONFIG.ESP.Names, function(v) CONFIG.ESP.Names = v end)
toggle(espPage, "Distance", CONFIG.ESP.Distance, function(v) CONFIG.ESP.Distance = v end)
toggle(espPage, "Health", CONFIG.ESP.Health, function(v) CONFIG.ESP.Health = v end)
toggle(espPage, "ESP team check", CONFIG.ESP.TeamCheck, function(v) CONFIG.ESP.TeamCheck = v end)
toggle(espPage, "Tracers", CONFIG.ESP.Tracers, function(v) CONFIG.ESP.Tracers = v end)
toggle(espPage, "Chams / Highlight", CONFIG.ESP.Chams, function(v) CONFIG.ESP.Chams = v end)
toggle(espPage, "3D character boxes", CONFIG.ESP.Boxes, function(v) CONFIG.ESP.Boxes = v end)
inputRow(espPage, "ESP max distance (studs)", CONFIG.ESP.MaxDistance, function(v) CONFIG.ESP.MaxDistance = v end, 50, 10000)
section(espPage, "Camera & reticle")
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
    Font = Enum.Font.Gotham, Text = "Game-specific adapter required: weapon / arms model is controlled by each shooter.",
    TextColor3 = COLORS.Muted, TextSize = 11, TextWrapped = true,
}, espPage)
corner(viewModelInfo, 9)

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
        main.BackgroundColor3 = Color3.fromRGB(17, 17, 21); title.Text = "GG  /  IMPACT"
        glowGradient.Color = ColorSequence.new(COLORS.Pink, COLORS.Cyan)
    elseif style == "Minimal" then
        main.BackgroundColor3 = Color3.fromRGB(13, 13, 16); title.Text = "GGcheats"
        glowGradient.Color = ColorSequence.new(COLORS.Text, COLORS.Muted)
    else
        main.BackgroundColor3 = COLORS.Background; title.Text = "UNIVERSAL  GALAXY"
        glowGradient.Color = ColorSequence.new(COLORS.Cyan, COLORS.Pink)
    end
    local sizes = { Classic = UDim2.fromOffset(610, 410), Wide = UDim2.fromOffset(760, 440), Compact = UDim2.fromOffset(520, 360) }
    if layout == "Wide" then
        sidebar.Position = UDim2.fromOffset(14, 82)
        sidebar.Size = UDim2.new(0, 160, 1, -98)
        content.Position = UDim2.fromOffset(186, 82)
        content.Size = UDim2.new(1, -200, 1, -98)
    elseif layout == "Compact" then
        sidebar.Position = UDim2.fromOffset(10, 76)
        sidebar.Size = UDim2.new(0, 120, 1, -88)
        content.Position = UDim2.fromOffset(140, 76)
        content.Size = UDim2.new(1, -150, 1, -88)
    else
        sidebar.Position = UDim2.fromOffset(14, 82)
        sidebar.Size = UDim2.new(0, 142, 1, -98)
        content.Position = UDim2.fromOffset(168, 82)
        content.Size = UDim2.new(1, -182, 1, -98)
    end
    tween(main, 0.25, { Size = sizes[layout] or sizes.Classic })
end
cycleRow(settingsPage, "Menu style", {"Galaxy", "Impact", "Minimal"}, CONFIG.Visuals.MenuStyle, function(v) CONFIG.Visuals.MenuStyle = v; applyMenuAppearance() end)
cycleRow(settingsPage, "Menu layout", {"Classic", "Wide", "Compact"}, CONFIG.Visuals.MenuLayout, function(v) CONFIG.Visuals.MenuLayout = v; applyMenuAppearance() end)
section(settingsPage, "Keybinds")
local BINDS = { Menu = CONFIG.MenuKey, AimToggle = Enum.KeyCode.Unknown, Fly = Enum.KeyCode.G, NoClip = Enum.KeyCode.N }
local bindButtons = {}
bindButtons.Menu = bindRow(settingsPage, "Toggle menu", BINDS.Menu, function(k) BINDS.Menu = k; CONFIG.MenuKey = k end)
bindButtons.AimToggle = bindRow(settingsPage, "Toggle aimbot", nil, function(k) BINDS.AimToggle = k end)
bindButtons.Fly = bindRow(settingsPage, "Toggle fly", BINDS.Fly, function(k) BINDS.Fly = k end)
bindButtons.NoClip = bindRow(settingsPage, "Toggle noclip", BINDS.NoClip, function(k) BINDS.NoClip = k end)
section(settingsPage, "Crosshair customization")
cycleRow(settingsPage, "Shape", {"Plus", "Cross", "Dot", "Circle", "T", "Four Dots", "Brackets"}, CONFIG.Visuals.CrosshairStyle, function(v) CONFIG.Visuals.CrosshairStyle = v; crosshairDirty = true end)
cycleRow(settingsPage, "Color", {"Cyan", "Pink", "Purple", "White", "Green", "Red"}, CONFIG.Visuals.CrosshairColor, function(v) CONFIG.Visuals.CrosshairColor = v; crosshairDirty = true end)
inputRow(settingsPage, "Size", CONFIG.Visuals.CrosshairSize, function(v) CONFIG.Visuals.CrosshairSize = v; crosshairDirty = true end, 8, 80)
inputRow(settingsPage, "Gap", CONFIG.Visuals.CrosshairGap, function(v) CONFIG.Visuals.CrosshairGap = v; crosshairDirty = true end, 0, 30)
inputRow(settingsPage, "Thickness", CONFIG.Visuals.CrosshairThickness, function(v) CONFIG.Visuals.CrosshairThickness = v; crosshairDirty = true end, 1, 8)
toggle(settingsPage, "Center dot", CONFIG.Visuals.CrosshairDot, function(v) CONFIG.Visuals.CrosshairDot = v; crosshairDirty = true end)
section(settingsPage, "Configuration")
actionButton(settingsPage, "SAVE CFG", function()
    if type(writefile) ~= "function" then warn("[Universal Galaxy] Executor file API unavailable"); return end
    local data = { Aim = CONFIG.Aim, SilentAim = CONFIG.SilentAim, HitSound = CONFIG.HitSound, ESP = CONFIG.ESP, Movement = CONFIG.Movement, Visuals = CONFIG.Visuals,
        Binds = { Menu = BINDS.Menu.Name, AimToggle = BINDS.AimToggle.Name, Fly = BINDS.Fly.Name, NoClip = BINDS.NoClip.Name } }
    local ok, encoded = pcall(function() return game:GetService("HttpService"):JSONEncode(data) end)
    if ok then
        if type(makefolder) == "function" and type(isfolder) == "function" and not isfolder("UniversalGalaxy") then pcall(makefolder, "UniversalGalaxy") end
        local saved, err = pcall(writefile, "UniversalGalaxy/default.json", encoded)
        if not saved then warn("[Universal Galaxy] CFG save failed: " .. tostring(err)) end
    end
end)
actionButton(settingsPage, "LOAD CFG", function()
    if type(readfile) ~= "function" or type(isfile) ~= "function" or not isfile("UniversalGalaxy/default.json") then warn("[Universal Galaxy] CFG API/file unavailable"); return end
    local ok, data = pcall(function() return game:GetService("HttpService"):JSONDecode(readfile("UniversalGalaxy/default.json")) end)
    if not ok or type(data) ~= "table" then warn("[Universal Galaxy] Invalid CFG"); return end
    for _, group in ipairs({"Aim", "SilentAim", "HitSound", "ESP", "Movement", "Visuals"}) do
        if type(data[group]) == "table" then for k, v in pairs(data[group]) do if CONFIG[group][k] ~= nil and type(CONFIG[group][k]) == type(v) then CONFIG[group][k] = v end end end
    end
    if type(data.Binds) == "table" then
        for k, v in pairs(data.Binds) do if type(v) == "string" and Enum.KeyCode[v] then BINDS[k] = Enum.KeyCode[v] end end
        CONFIG.MenuKey = BINDS.Menu
        for key, button in pairs(bindButtons) do if BINDS[key] then button.Text = BINDS[key].Name end end
    end
    hitSoundIdBox.Text = CONFIG.HitSound.SoundId or ""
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
    applyMenuAppearance()
end)
actionButton(settingsPage, "UNLOAD SCRIPT", function() if gui and gui.Parent then gui:Destroy() end end)

setPage("Combat")
for i, button in pairs(tabButtons) do
    button.Position = UDim2.fromOffset(8, 8 + (({Combat=0, Visuals=1, Movement=2, Settings=3})[i] or 0) * 46)
end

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
        local sizes = { Classic = UDim2.fromOffset(610, 410), Wide = UDim2.fromOffset(760, 440), Compact = UDim2.fromOffset(520, 360) }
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
local fovStroke = make("UIStroke", { Color = COLORS.Cyan, Transparency = 0.25, Thickness = 1.2 }, fovCircle)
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
        local dot = crosshairPart(UDim2.fromOffset(thick+1,thick+1), UDim2.new(0.5,-mid,0.5,-mid), COLORS.Pink); corner(dot,20)
    end
end
rebuildCrosshair()

-- ESP objects are created per player and destroyed on removal.
local espObjects = {}
local function removeESP(player)
    local data = espObjects[player]
    if data then
        if data.Highlight then data.Highlight:Destroy() end
        if data.Billboard then data.Billboard:Destroy() end
        if data.Tracer then data.Tracer:Destroy() end
        if data.Box then data.Box:Destroy() end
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
        OutlineColor = COLORS.Cyan, FillTransparency = 0.78, OutlineTransparency = 0.08,
        DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
    }, character)
    local billboard = make("BillboardGui", {
        Name = "GalaxyInfo", Adornee = root, AlwaysOnTop = true, Size = UDim2.fromOffset(180, 48),
        StudsOffset = Vector3.new(0, 3, 0), Enabled = true,
    }, gui)
    local label = make("TextLabel", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold,
        TextColor3 = COLORS.Text, TextStrokeTransparency = 0.35, TextSize = 11,
        Text = player.DisplayName, TextWrapped = true,
    }, billboard)
    local tracer = make("Frame", { Name = "GalaxyTracer", AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = COLORS.Cyan, BorderSizePixel = 0, Size = UDim2.fromOffset(0, 1), Visible = false }, gui)
    local box = make("SelectionBox", { Name = "GalaxyBox", Adornee = character, Color3 = COLORS.Pink, LineThickness = 0.035, SurfaceTransparency = 1, Transparency = 0.05, Visible = false }, character)
    espObjects[player] = { Highlight = highlight, Billboard = billboard, Label = label, Tracer = tracer, Box = box }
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
end)
globalConnections[#globalConnections + 1] = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then aiming = false end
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
heartbeatConnection = RunService.RenderStepped:Connect(function(dt)
    fpsFrames += 1
    fpsElapsed += dt
    watermarkElapsed += dt
    if fpsElapsed >= 1 then
        displayedFPS = math.floor(fpsFrames / fpsElapsed + 0.5)
        fpsFrames, fpsElapsed = 0, 0
    end
    if watermarkElapsed >= 1 then
        watermarkElapsed = 0
        local ping = readPing()
        watermarkLabel.Text = string.format("GGcheatsClient  |  FPS: %d  |  Ping: %s", displayedFPS, ping and (tostring(ping) .. " ms") or "N/A")
    end
    Camera = Workspace.CurrentCamera
    fovCircle.Size = UDim2.fromOffset(CONFIG.Aim.FOV * 2, CONFIG.Aim.FOV * 2)
    fovCircle.Visible = CONFIG.Aim.Enabled
    fovCircle.Position = UDim2.fromOffset(UserInputService:GetMouseLocation().X, UserInputService:GetMouseLocation().Y)
    crosshair.Visible = CONFIG.Visuals.Crosshair
    if crosshairDirty then rebuildCrosshair(); crosshairDirty = false end
    local desiredFOV = CONFIG.Visuals.StretchEnabled and CONFIG.Visuals.StretchFOV or CONFIG.Visuals.CameraFOV
    if Camera and Camera.FieldOfView ~= desiredFOV then Camera.FieldOfView = desiredFOV end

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
        data.Box.Visible = allowed and CONFIG.ESP.Boxes
        data.Billboard.Enabled = allowed and (CONFIG.ESP.Names or CONFIG.ESP.Distance or CONFIG.ESP.Health)
        data.Tracer.Visible = false
        if allowed and CONFIG.ESP.Tracers and targetRoot and Camera then
            local screen, onScreen = Camera:WorldToViewportPoint(targetRoot.Position)
            if onScreen then
                local from = UserInputService:GetMouseLocation()
                local dx, dy = screen.X - from.X, screen.Y - from.Y
                data.Tracer.Position = UDim2.fromOffset(from.X, from.Y)
                data.Tracer.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), 1)
                data.Tracer.Rotation = math.deg(math.atan2(dy, dx))
                data.Tracer.Visible = true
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

-- Best-effort cleanup if the GUI is removed.
gui.Destroying:Connect(function()
    if heartbeatConnection then heartbeatConnection:Disconnect() end
    for _, connection in ipairs(globalConnections) do pcall(function() connection:Disconnect() end) end
    if bindCapture then pcall(function() bindCapture:Disconnect() end); bindCapture = nil end
    stopFly()
    if hitSound then hitSound:Destroy() end
    restoreNoClip()
    local currentCharacter = LocalPlayer.Character
    local currentHumanoid = currentCharacter and currentCharacter:FindFirstChildOfClass("Humanoid")
    if currentHumanoid and originalWalkSpeed ~= nil then currentHumanoid.WalkSpeed = originalWalkSpeed end
    LocalPlayer.CameraMode = originalCameraMode
    LocalPlayer.CameraMinZoomDistance = originalCameraMinZoom
    LocalPlayer.CameraMaxZoomDistance = originalCameraMaxZoom
    if Workspace.CurrentCamera then Workspace.CurrentCamera.FieldOfView = originalCameraFOV end
    for player in pairs(espObjects) do removeESP(player) end
end)

print("[GGcheats] Universal Galaxy loaded. Menu key: " .. BINDS.Menu.Name)

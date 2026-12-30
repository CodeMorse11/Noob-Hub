-- TEST HUB (somente teste, não é vendido) - por hakari_dev
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local PromptService = game:GetService("ProximityPromptService")

local LP = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G
if env.RX7Unload then pcall(env.RX7Unload) end
local setters, moveId, travelling = {}, 0, 0
local placing, learningPlace, learnedPlace = false, false, nil

-- Nada aqui foi medido no jogo: são palpites ajustáveis. "Aprender ovo" substitui as palavras-chave.
local CFG = {
    eggWords = { "steal", "roubar", "egg", "%f[%a]ovos?%f[%A]" },
    baseRadius = 45,
    moveSpeed = 120,
    walkSpeed = 50,
    jumpPower = 90,
    aimFov = 150,
    aimSmooth = 0.25,
    espRange = 2000,
    minRarity = 0,
    flySpeed = 80,
    fovValue = 90,
    fpsCap = 240,
    sinkDepth = 25,
}

local state = {}
local conns, prompts, humanoids, espObjs = {}, {}, {}, {}
local alive = true
local basePos, learned, learning = nil, nil, false
local aimHeld = false -- InputObject do botão/toque que está segurando
local saved = {}      -- valores originais do Humanoid
local noclipped = {}  -- partes que tinham colisão
local cooldown = setmetatable({}, { __mode = "k" })

local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(conns, c)
    return c
end

local function character()
    local c = LP.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    local r = c and c:FindFirstChild("HumanoidRootPart")
    if h and r and h.Health > 0 then return c, h, r end
end

-- ---------- interface ----------
local gui = Instance.new("ScreenGui")
gui.Name = "TestHUB"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
if not pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end) then
    gui.Parent = LP:WaitForChild("PlayerGui")
end

local ACCENT = Color3.fromRGB(220, 20, 60)
local BG = Color3.fromRGB(20, 6, 9)
local BG2 = Color3.fromRGB(48, 14, 20)

local function make(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end
local function round(o, r) make("UICorner", { CornerRadius = UDim.new(0, r or 8) }, o) end
local function button(props, parent)
    props.Font = props.Font or Enum.Font.GothamBold
    props.TextColor3 = Color3.new(1, 1, 1)
    props.TextSize = props.TextSize or 13
    props.BackgroundColor3 = props.BackgroundColor3 or BG2
    props.BorderSizePixel = 0
    local b = make("TextButton", props, parent)
    round(b)
    return b
end

local function draggable(handle, target)
    local start, origin, active
    connect(handle.InputBegan, function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            active, start, origin = i, i.Position, target.Position
        end
    end)
    connect(UIS.InputChanged, function(i)
        if active and (i == active or i.UserInputType == Enum.UserInputType.MouseMovement) then
            local d = i.Position - start
            target.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
        end
    end)
    connect(UIS.InputEnded, function(i)
        if i == active then active = nil end
    end)
end

local main = make("Frame", { Size = UDim2.fromOffset(460, 300), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    BackgroundColor3 = BG, BorderSizePixel = 0, Active = true }, gui)
round(main, 12)
make("UIStroke", { Color = ACCENT, Thickness = 1.5 }, main)
local mainScale = make("UIScale", {}, main)
local lastViewport
-- reajusta ao girar o celular ou redimensionar a janela, e recentraliza o menu
connect(RunService.RenderStepped, function()
    local vp = workspace.CurrentCamera.ViewportSize
    if vp == lastViewport then return end
    lastViewport = vp
    local preferred = math.clamp(vp.Y / 600, 1, 1.5)
    mainScale.Scale = math.min(preferred, (vp.X - 24) / 460, (vp.Y - 80) / 300)
    main.Position = UDim2.fromScale(0.5, 0.5)
end)

local title = make("TextLabel", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Active = true,
    Font = Enum.Font.GothamBlack, TextSize = 16, TextColor3 = ACCENT, Text = "TEST HUB  |  hakari_dev" }, main)
draggable(title, main)
local close = button({ Size = UDim2.fromOffset(28, 26), Position = UDim2.new(1, -34, 0, 5), Text = "X",
    BackgroundColor3 = ACCENT, ZIndex = 2 }, main)
connect(close.Activated, function() main.Visible = false end)

local side = make("ScrollingFrame", { Position = UDim2.fromOffset(8, 40), Size = UDim2.new(0, 110, 1, -48),
    BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 2, CanvasSize = UDim2.new(),
    AutomaticCanvasSize = Enum.AutomaticSize.Y }, main)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, side)

local status = make("TextLabel", { Position = UDim2.new(0, 126, 1, -26), Size = UDim2.new(1, -134, 0, 20),
    BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Color3.fromRGB(170, 170, 180),
    TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Pronto" }, main)
local function say(text) status.Text = text end

local pages, order = {}, 0
local function page(name)
    local p = make("ScrollingFrame", { Position = UDim2.fromOffset(126, 40), Size = UDim2.new(1, -134, 1, -70),
        BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, Visible = false,
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, main)
    make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, p)
    order = order + 1
    local tab = button({ Size = UDim2.new(1, 0, 0, 28), Text = name, LayoutOrder = order }, side)
    connect(tab.Activated, function()
        for _, other in pairs(pages) do other.page.Visible = false; other.tab.BackgroundColor3 = BG2 end
        p.Visible = true
        tab.BackgroundColor3 = ACCENT
    end)
    table.insert(pages, { page = p, tab = tab })
    return p
end

local rows = 0
local function action(p, text, fn)
    rows = rows + 1
    local b = button({ Size = UDim2.new(1, -8, 0, 30), Text = text, LayoutOrder = rows }, p)
    connect(b.Activated, function() fn(b) end)
    return b
end
local function toggle(p, text, key, onChange)
    local b
    local function apply(v)
        if (state[key] == true) == v then return end
        state[key] = v
        b.Text = text .. (v and ": ON" or ": OFF")
        b.BackgroundColor3 = v and ACCENT or BG2
        if onChange then onChange(v) end
    end
    b = action(p, text .. ": OFF", function() apply(not state[key]) end)
    setters[key] = apply
end
local function stepper(p, text, key, step, min, max)
    local function label() return text .. ": " .. tostring(CFG[key]) end
    rows = rows + 1
    local row = make("Frame", { Size = UDim2.new(1, -8, 0, 28), BackgroundTransparency = 1, LayoutOrder = rows }, p)
    local value = make("TextLabel", { Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -68, 1, 0),
        BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Color3.new(1, 1, 1),
        Text = label() }, row)
    for _, side_ in ipairs({ -1, 1 }) do
        local b = button({ Size = UDim2.fromOffset(30, 28), Text = side_ < 0 and "-" or "+",
            Position = side_ < 0 and UDim2.new() or UDim2.new(1, -30, 0, 0) }, row)
        connect(b.Activated, function()
            CFG[key] = math.floor(math.clamp(CFG[key] + side_ * step, min, max) * 100 + 0.5) / 100
            value.Text = label()
        end)
    end
end

-- ---------- cache do mundo ----------
local function track(o)
    if o:IsA("ProximityPrompt") then prompts[o] = true
    elseif o:IsA("Humanoid") then humanoids[o] = true end
end
for _, o in ipairs(workspace:GetDescendants()) do track(o) end
connect(workspace.DescendantAdded, track)
connect(workspace.DescendantRemoving, function(o) prompts[o] = nil; humanoids[o] = nil end)

local function promptPos(p)
    local a = p.Parent
    if not a then return nil end
    if a:IsA("Attachment") then return a.WorldPosition end
    if a:IsA("BasePart") then return a.Position end
    if a:IsA("Model") then return a:GetPivot().Position end
end

local function isEgg(p)
    if not p.Enabled then return false end
    if learnedPlace and p.Name == learnedPlace.name and p.ActionText == learnedPlace.action then return false end
    if learned then
        return p.ActionText == learned.action and p.Name == learned.name
    end
    local text = p.ActionText .. " " .. p.ObjectText .. " " .. p.Name
    if p.Parent then text = text .. " " .. p.Parent.Name end
    text = text:lower()
    for _, w in ipairs(CFG.eggWords) do
        if text:find(w) then return true end
    end
    return false
end

-- ---------- movimento ----------
local function walkTo(goal, keepGoing)
    moveId = moveId + 1
    local id = moveId
    while alive and id == moveId and keepGoing() do
        local _, _, root = character()
        if not root then return false end
        local delta = goal - root.Position
        local step = CFG.moveSpeed * RunService.Heartbeat:Wait()
        root.AssemblyLinearVelocity = Vector3.zero
        if delta.Magnitude <= step then
            root.CFrame = root.CFrame.Rotation + goal
            return true
        end
        root.CFrame = root.CFrame + delta.Unit * step
    end
    return false
end

local function travel(goal, keepGoing)
    travelling = travelling + 1
    local ok, arrived = pcall(walkTo, goal, keepGoing)
    travelling = travelling - 1
    if not ok then warn("[TestHUB] " .. tostring(arrived)) end
    return ok and arrived
end

local function usePrompt(p)
    if not p or not p.Parent or not p.Enabled then return false end
    if fireproximityprompt then
        local ok = pcall(fireproximityprompt, p)
        return ok
    end

    local began = false
    local ok = pcall(function()
        p:InputHoldBegin()
        began = true
        task.wait(math.max(0, p.HoldDuration) + 0.1)
    end)
    if began then pcall(function() p:InputHoldEnd() end) end
    return ok
end

local wanted, rankOf -- definidos nos extras
local collecting = false
local function collectLoop()
    if collecting then return end
    collecting = true
    local ok, err = pcall(function()
        local function on() return state.collect end
        while alive and on() do
            local _, _, root = character()
            local best, bestDist = nil, math.huge
            if root then
                for p in pairs(prompts) do
                    local pos = p.Parent and isEgg(p) and promptPos(p)
                    if basePos and pos and (pos - basePos).Magnitude > CFG.baseRadius
                        and (cooldown[p] or 0) < os.clock() and wanted(p, pos) then
                        local d = (pos - root.Position).Magnitude
                        if state.rareFirst then d = d - rankOf(p) * 1e6 end
                        if d < bestDist then best, bestDist = p, d end
                    end
                end
            end
            if best then
                say("Indo até o ovo")
                cooldown[best] = os.clock() + 10
                if travel(promptPos(best) + Vector3.new(0, 3, 0), on) and best.Parent then
                    task.wait(0.2)
                    usePrompt(best)
                    task.wait(best.HoldDuration + 0.3)
                    say("Voltando pra base")
                    travel(basePos, on)
                    task.wait(0.8)
                end
            else
                say(learned and "Nenhum ovo disponível" or "Nenhum ovo achado: use 'Aprender ovo'")
                task.wait(1)
            end
        end
    end)
    collecting = false
    if not ok then
        warn("[TestHUB] " .. tostring(err))
        setters.collect(false)
        say("Erro: veja o /console")
    end
end

connect(PromptService.PromptTriggered, function(p, who)
    if learning and who == LP then
        learned = { action = p.ActionText, name = p.Name }
        learning = false
        say("Ovo aprendido: " .. p.Name .. " / " .. p.ActionText)
    end
end)

-- ---------- alvos ----------
local function enemies()
    local list, mine = {}, LP.Character
    for h in pairs(humanoids) do
        local m = h.Parent
        if m and m ~= mine and h.Health > 0 and m:FindFirstChild("HumanoidRootPart") then
            local plr = Players:GetPlayerFromCharacter(m)
            table.insert(list, { model = m, hum = h, root = m.HumanoidRootPart, player = plr })
        end
    end
    return list
end

local function sameTeam(plr)
    return state.team and plr and plr.Team ~= nil and plr.Team == LP.Team
end

local function visible(part, model)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { LP.Character, model }
    local origin = workspace.CurrentCamera.CFrame.Position
    return workspace:Raycast(origin, part.Position - origin, params) == nil
end

-- ---------- ESP (frames próprios, sem depender da Drawing API) ----------
local espLayer = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0 }, gui)
main.ZIndex = 5
local BONES = {
    { "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
    { "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
    { "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
    { "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" }, { "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}

local function line()
    return make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, BackgroundColor3 = ACCENT,
        Visible = false }, espLayer)
end
local function setLine(f, a, b)
    local d = b - a
    f.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
    f.Size = UDim2.fromOffset(d.Magnitude, 1.5)
    f.Rotation = math.deg(math.atan2(d.Y, d.X))
    f.Visible = true
end
local function screen(pos)
    local cam = workspace.CurrentCamera
    if not cam then return Vector2.zero, false end
    local v = cam:WorldToViewportPoint(pos)
    return Vector2.new(v.X, v.Y), v.Z > 0
end

local function newEsp()
    local e = { bones = {}, tracer = line() }
    e.box = make("Frame", { BackgroundTransparency = 1, Visible = false }, espLayer)
    make("UIStroke", { Color = ACCENT, Thickness = 1.5 }, e.box)
    e.text = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(200, 14), Visible = false,
        BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 12, TextStrokeTransparency = 0,
        TextColor3 = Color3.new(1, 1, 1) }, espLayer)
    e.chams = make("Highlight", { FillColor = ACCENT, FillTransparency = 0.6, Enabled = false }, gui)
    for i = 1, #BONES do e.bones[i] = line() end
    return e
end
local function hideEsp(e)
    e.box.Visible, e.text.Visible, e.tracer.Visible, e.chams.Enabled = false, false, false, false
    for _, b in ipairs(e.bones) do b.Visible = false end
end
local function destroyEsp(e)
    e.box:Destroy(); e.text:Destroy(); e.tracer:Destroy(); e.chams:Destroy()
    for _, b in ipairs(e.bones) do b:Destroy() end
end

local function drawEsp()
    local _, _, myRoot = character()
    local seen = {}
    if state.esp and myRoot then
        for _, t in ipairs(enemies()) do
            local dist = (t.root.Position - myRoot.Position).Magnitude
            if dist <= CFG.espRange and not sameTeam(t.player) and (t.player or state.espNpc) then
                local e = espObjs[t.model] or newEsp()
                espObjs[t.model], seen[t.model] = e, true
                hideEsp(e)
                e.chams.Adornee, e.chams.Enabled = t.model, state.chams == true
                local mid, front = screen(t.root.Position)
                if front then
                    local top = screen(t.root.Position + Vector3.new(0, 3, 0))
                    local bottom = screen(t.root.Position - Vector3.new(0, 3.2, 0))
                    local h = math.abs(bottom.Y - top.Y)
                    e.box.Position = UDim2.fromOffset(mid.X - h * 0.3, top.Y)
                    e.box.Size = UDim2.fromOffset(h * 0.6, h)
                    e.box.Visible = true
                    e.text.Position = UDim2.fromOffset(mid.X, top.Y - 2)
                    e.text.Text = string.format("%s [%d HP] %dm", t.model.Name, t.hum.Health, dist)
                    e.text.Visible = true
                    if state.tracers then
                        local vp = workspace.CurrentCamera.ViewportSize
                        setLine(e.tracer, Vector2.new(vp.X / 2, vp.Y), bottom)
                    end
                    if state.skeleton then
                        for i, pair in ipairs(BONES) do
                            local a, b = t.model:FindFirstChild(pair[1]), t.model:FindFirstChild(pair[2])
                            if a and b then
                                local pa, va = screen(a.Position)
                                local pb, vb = screen(b.Position)
                                if va and vb then setLine(e.bones[i], pa, pb) end
                            end
                        end
                    end
                end
            end
        end
    end
    for model, e in pairs(espObjs) do
        if not seen[model] then destroyEsp(e); espObjs[model] = nil end
    end
end

-- marcadores de ovos e frutas
local markers = {}
local function mark(adornee, text, seen)
    local m = markers[adornee]
    if not m then
        m = make("BillboardGui", { Adornee = adornee, AlwaysOnTop = true, Size = UDim2.fromOffset(160, 16) }, gui)
        make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
            TextSize = 12, TextStrokeTransparency = 0, TextColor3 = Color3.fromRGB(255, 220, 60) }, m)
        markers[adornee] = m
    end
    m.TextLabel.Text = text
    seen[adornee] = true
end

local function fruits()
    local list = {}
    for _, o in ipairs(workspace:GetChildren()) do
        if (o:IsA("Tool") or o:IsA("Model")) and o.Name:lower():find("fruit", 1, true) then
            local part = o:FindFirstChildWhichIsA("BasePart", true)
            if part then table.insert(list, { name = o.Name, part = part }) end
        end
    end
    return list
end

local function drawMarkers()
    local seen = {}
    if state.eggEsp then
        for p in pairs(prompts) do
            if isEgg(p) and p.Parent and (p.Parent:IsA("BasePart") or p.Parent:IsA("Model") or p.Parent:IsA("Attachment")) then
                mark(p.Parent, p.ObjectText ~= "" and p.ObjectText or p.Parent.Name, seen)
            end
        end
    end
    if state.fruitEsp then
        for _, f in ipairs(fruits()) do mark(f.part, f.name, seen) end
    end
    for k, m in pairs(markers) do
        if not seen[k] then m:Destroy(); markers[k] = nil end
    end
end

-- ---------- aimbot ----------
local fovCircle = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    BackgroundTransparency = 1, Visible = false }, gui)
round(fovCircle, 1000)
make("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1 }, fovCircle)

local aimButton = button({ Size = UDim2.fromOffset(70, 70), Position = UDim2.new(1, -100, 0.45, 0), Text = "MIRAR",
    Visible = false, BackgroundColor3 = ACCENT, BackgroundTransparency = 0.3 }, gui)
connect(aimButton.InputBegan, function(i)
    if i.UserInputType == Enum.UserInputType.Touch then aimHeld = i end
end)
connect(UIS.InputBegan, function(i, processed)
    if not processed and i.UserInputType == Enum.UserInputType.MouseButton2 then aimHeld = i end
    if i.KeyCode == Enum.KeyCode.RightShift then main.Visible = not main.Visible end
end)
connect(UIS.InputEnded, function(i)
    if i == aimHeld or i.UserInputType == Enum.UserInputType.MouseButton2 then
        aimHeld = false
    end
end)
connect(UIS.WindowFocusReleased, function() aimHeld = false end)

local function aim(dt)
    fovCircle.Visible = state.aim == true
    fovCircle.Size = UDim2.fromOffset(CFG.aimFov * 2, CFG.aimFov * 2)
    aimButton.Visible = state.aim == true and UIS.TouchEnabled
    if not (state.aim and aimHeld and character()) then return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    local center = cam.ViewportSize / 2
    local best, bestDist = nil, CFG.aimFov
    for _, t in ipairs(enemies()) do
        local head = t.model:FindFirstChild("Head")
        if head and (t.player or state.aimNpc) and not sameTeam(t.player) then
            local pos, front = screen(head.Position)
            local d = (pos - center).Magnitude
            if front and d < bestDist and (not state.wall or visible(head, t.model)) then
                best, bestDist = head, d
            end
        end
    end
    if best then
        local alpha = 1 - (1 - CFG.aimSmooth) ^ (dt * 60)
        cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(cam.CFrame.Position, best.Position), alpha)
    end
end

-- ---------- Blox Fruits: farm ----------
local farming = false
local function farmLoop()
    if farming then return end
    farming = true
    local ok, err = pcall(function()
        while alive and state.farm do
            local char, hum, root = character()
            local target, dist = nil, math.huge
            if root then
                for _, t in ipairs(enemies()) do
                    local d = (t.root.Position - root.Position).Magnitude
                    if not t.player and d < dist then target, dist = t, d end
                end
            end
            if target then
                local tool = char:FindFirstChildOfClass("Tool") or LP.Backpack:FindFirstChildOfClass("Tool")
                if tool and tool.Parent ~= char then hum:EquipTool(tool) end
                say("Farm: " .. target.model.Name)
                travel(target.root.Position + Vector3.new(0, 7, 0), function()
                    return state.farm and target.hum.Health > 0
                end)
                if tool and tool.Parent == char then tool:Activate() end
            end
            task.wait(0.15)
        end
    end)
    farming = false
    if not ok then
        warn("[TestHUB] " .. tostring(err))
        setters.farm(false)
        say("Erro: veja o /console")
    end
end

-- ---------- Hooks ----------
local spyLog, hooked = {}, false
local function installSpy()
    if hooked then return true end
    if not (hookmetamethod and getnamecallmethod) then return false end
    local old
    old = hookmetamethod(game, "__namecall", function(self, ...)
        local method = getnamecallmethod()
        if state.spy and (method == "FireServer" or method == "InvokeServer") and #spyLog < 300 then
            pcall(function(...)
            local args = { ... }
            local n = select("#", ...)
            local parts = {}
            for i = 1, n do parts[i] = typeof(args[i]) .. " " .. tostring(args[i]) end
            table.insert(spyLog, self.Name .. ":" .. method .. "(" .. table.concat(parts, ", ") .. ")")
            end, ...)
            if setnamecallmethod then setnamecallmethod(method) end
        end
        return old(self, ...)
    end)
    hooked = true
    return true
end

-- ---------- abas ----------
local addBase
local egg = page("Roube um Ovo")
action(egg, "1. Definir base (fique nela)", function()
    local _, _, root = character()
    if root then addBase() end
end)
action(egg, "2. Aprender ovo (roube um na mão)", function()
    learning = true
    say("Aguardando você pegar um ovo...")
end)
toggle(egg, "Collect all", "collect", function(v)
    if v and not basePos then
        setters.collect(false)
        say("Defina a base primeiro")
    elseif v then
        if state.farm then setters.farm(false) end
        task.spawn(collectLoop)
    end
end)
toggle(egg, "ESP de ovos", "eggEsp")
stepper(egg, "Velocidade do Collect", "moveSpeed", 20, 20, 400)
stepper(egg, "Raio da base", "baseRadius", 5, 10, 200)

local blox = page("Blox Fruits")
toggle(blox, "Auto farm NPC", "farm", function(v)
    if v then
        if state.collect then setters.collect(false) end
        task.spawn(farmLoop)
    end
end)
toggle(blox, "ESP de frutas", "fruitEsp")
action(blox, "Ir até a fruta mais próxima", function()
    local _, _, root = character()
    local list = fruits()
    if not root or #list == 0 then return say("Nenhuma fruta no mapa") end
    table.sort(list, function(a, b)
        return (a.part.Position - root.Position).Magnitude < (b.part.Position - root.Position).Magnitude
    end)
    travel(list[1].part.Position, function() return true end)
end)

local combat = page("Aimbot")
toggle(combat, "Aimbot (botão direito / MIRAR)", "aim")
toggle(combat, "Mirar em NPC", "aimNpc")
toggle(combat, "Checar parede", "wall")
toggle(combat, "Ignorar meu time", "team")
stepper(combat, "FOV (px)", "aimFov", 25, 25, 600)
stepper(combat, "Suavização (1 = trava)", "aimSmooth", 0.05, 0.05, 1)

local visual = page("ESP")
toggle(visual, "ESP (box, nome, vida, distância)", "esp")
toggle(visual, "Skeleton", "skeleton")
toggle(visual, "Tracers", "tracers")
toggle(visual, "Chams", "chams")
toggle(visual, "Incluir NPCs", "espNpc")
stepper(visual, "Alcance", "espRange", 250, 250, 10000)

local trainer = page("Trainer")
toggle(trainer, "Speed", "speed")
stepper(trainer, "WalkSpeed", "walkSpeed", 10, 16, 300)
toggle(trainer, "Super pulo", "jump")
stepper(trainer, "JumpPower", "jumpPower", 10, 50, 300)
toggle(trainer, "Pulo infinito", "infJump")
toggle(trainer, "Noclip", "noclip")

local hooks = page("Hooks")
toggle(hooks, "Remote spy", "spy", function(v)
    if v and not installSpy() then
        setters.spy(false)
        say("Executor sem hookmetamethod")
    end
end)
action(hooks, "Copiar log de remotes", function()
    if setclipboard then setclipboard(table.concat(spyLog, "\n")); say(#spyLog .. " chamadas copiadas")
    else say("Sem setclipboard") end
end)
action(hooks, "Copiar lista de prompts", function()
    local out = {}
    for p in pairs(prompts) do
        table.insert(out, p:GetFullName() .. " | " .. p.ActionText .. " | " .. p.ObjectText)
    end
    if setclipboard then setclipboard(table.concat(out, "\n")); say(#out .. " prompts copiados")
    else say("Sem setclipboard") end
end)

local about = page("Olhe aqui")
make("TextLabel", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
    Font = Enum.Font.Gotham, TextSize = 13, TextWrapped = true, TextColor3 = Color3.new(1, 1, 1),
    TextXAlignment = Enum.TextXAlignment.Left,
    Text = "Este Hub foi feito apenas para TESTE. Não está à venda. Algumas funções podem precisar de ajuste em cada jogo.\n\n"
        .. "Feito por: hakari_dev\n\nQuer um Hub ou script? Entre em contato com hakari_dev." }, about)

pages[#pages].page.Visible = true
pages[#pages].tab.BackgroundColor3 = ACCENT

-- ---------- Test HUB: extras ----------
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")

-- Nomes de raridade vistos em guias públicos; como o jogo os expõe (atributo ou texto) não foi medido.
local RARITIES = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret", "Eternal", "Divine" }
local RARITY_COLOR = { [0] = Color3.fromRGB(200, 200, 200), Color3.fromRGB(180, 180, 180), Color3.fromRGB(90, 220, 90),
    Color3.fromRGB(60, 140, 255), Color3.fromRGB(170, 80, 255), Color3.fromRGB(255, 170, 30), Color3.fromRGB(255, 70, 160),
    Color3.fromRGB(255, 255, 255), Color3.fromRGB(0, 240, 255), Color3.fromRGB(255, 230, 60) }

local function rarityFrom(text)
    local padded = " " .. tostring(text):lower() .. " "
    for i = #RARITIES, 1, -1 do
        if padded:find("%f[%a]" .. RARITIES[i]:lower() .. "%f[%A]") then return i end
    end
    return 0
end

local function eggRarity(p)
    local node = p
    for _ = 1, 4 do
        if not node or node == workspace then break end
        local attr = node:GetAttribute("Rarity") or node:GetAttribute("Raridade")
        if attr and rarityFrom(attr) > 0 then return rarityFrom(attr) end
        node = node.Parent
    end
    local r = rarityFrom(p.ObjectText)
    local model = p:FindFirstAncestorOfClass("Model")
    if r == 0 and model then
        local all = model:GetDescendants()
        if #all <= 150 then
            for _, o in ipairs(all) do
                if o:IsA("TextLabel") then r = math.max(r, rarityFrom(o.Text)) end
            end
        end
    end
    return r
end

local eggList, eggClock = {}, 0
local function refreshEggs()
    eggList = {}
    for p in pairs(prompts) do
        local pos = isEgg(p) and promptPos(p)
        if pos then
            local r = eggRarity(p)
            local name = p.ObjectText ~= "" and p.ObjectText or (p.Parent and p.Parent.Name) or "Ovo"
            table.insert(eggList, { prompt = p, pos = pos, rarity = r, name = name .. (r > 0 and " [" .. RARITIES[r] .. "]" or " [?]") })
        end
    end
end

-- waypoints por jogo, salvos em arquivo quando o executor permite
local SAVE = "TestHUB_" .. game.PlaceId .. ".json"
local points = {}
pcall(function()
    if isfile and isfile(SAVE) then
        for _, w in ipairs(HttpService:JSONDecode(readfile(SAVE))) do
            if type(w) == "table" and type(w.x) == "number" and type(w.y) == "number"
                and type(w.z) == "number" and type(w.name) == "string"
                and (w.kind == "spot" or w.kind == "base" or w.kind == "enemy" or w.kind == "slot") then
                local point = { kind = w.kind, name = w.name, pos = Vector3.new(w.x, w.y, w.z) }
                table.insert(points, point)
                if w.kind == "base" then basePos = point.pos end
            end
        end
    end
end)
local function savePoints()
    local out = {}
    for _, w in ipairs(points) do
        table.insert(out, { kind = w.kind, name = w.name, x = w.pos.X, y = w.pos.Y, z = w.pos.Z })
    end
    if writefile then pcall(writefile, SAVE, HttpService:JSONEncode(out)) end
end

local function goTo(pos)
    local _, _, root = character()
    if not root then return end
    for _, key in ipairs({ "collect", "farm" }) do
        if state[key] then setters[key](false) end
    end
    moveId = moveId + 1
    root.AssemblyLinearVelocity = Vector3.zero
    root.CFrame = root.CFrame.Rotation + (pos + Vector3.new(0, 4, 0))
    say("Teleportado")
end

-- ---------- Threads ----------
local threads = {}
local function drawThreads()
    local _, _, root = character()
    local used = 0
    if state.threads and root then
        local cam = workspace.CurrentCamera
        local vp = cam.ViewportSize
        local from = screen(root.Position)
        for _, egg_ in ipairs(eggList) do
            if used >= 40 then break end
            if egg_.rarity >= CFG.minRarity then
                used = used + 1
                local t = threads[used]
                if not t then
                    t = { line = line(), text = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5),
                        Size = UDim2.fromOffset(180, 14), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
                        TextSize = 11, TextStrokeTransparency = 0 }, espLayer) }
                    threads[used] = t
                end
                local to, front = screen(egg_.pos)
                if not front then -- atrás da câmera: aponta para a borda
                    local rel = cam.CFrame:PointToObjectSpace(egg_.pos)
                    local dir = Vector2.new(rel.X, -rel.Y)
                    dir = dir.Magnitude > 0.001 and dir.Unit or Vector2.new(0, 1)
                    to = vp / 2 + dir * vp.Magnitude
                end
                to = Vector2.new(math.clamp(to.X, 70, vp.X - 70), math.clamp(to.Y, 20, vp.Y - 20))
                local color = RARITY_COLOR[egg_.rarity]
                setLine(t.line, from, to)
                t.line.BackgroundColor3 = color
                t.text.Position = UDim2.fromOffset(to.X, to.Y)
                t.text.TextColor3 = color
                t.text.Text = string.format("%s %dm", egg_.name, (egg_.pos - root.Position).Magnitude)
                t.text.Visible = true
            end
        end
    end
    for i = used + 1, #threads do threads[i].line.Visible, threads[i].text.Visible = false, false end
end

-- ---------- Mapa ----------
local function places()
    local list = {}
    for i, w in ipairs(points) do
        table.insert(list, { name = w.name, pos = w.pos, color = w.kind == "enemy" and ACCENT or Color3.fromRGB(80, 255, 120), saved = i })
    end
    for _, e in ipairs(eggList) do table.insert(list, { name = e.name, pos = e.pos, color = RARITY_COLOR[e.rarity] }) end
    for _, f in ipairs(fruits()) do table.insert(list, { name = f.name, pos = f.part.Position, color = Color3.fromRGB(255, 140, 0) }) end
    for _, p in ipairs(Players:GetPlayers()) do
        local r = p ~= LP and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
        if r then table.insert(list, { name = p.DisplayName, pos = r.Position, color = Color3.fromRGB(120, 160, 255) }) end
    end
    -- Palpite para as ilhas do Blox Fruits; se a pasta não existir, nada entra.
    local origin = workspace:FindFirstChild("_WorldOrigin")
    local islands = origin and origin:FindFirstChild("Locations")
    if islands then
        for _, o in ipairs(islands:GetChildren()) do
            if o:IsA("BasePart") then table.insert(list, { name = o.Name, pos = o.Position, color = Color3.new(1, 1, 1) }) end
        end
    end
    return list
end

local mapPage = page("Mapa")
local canvas = make("Frame", { Size = UDim2.fromOffset(300, 190), BackgroundColor3 = Color3.fromRGB(40, 6, 12),
    BorderSizePixel = 0, Active = true, ClipsDescendants = true, LayoutOrder = 1000 }, mapPage)
round(canvas)
local listFrame = make("Frame", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1, LayoutOrder = 3000 }, mapPage)
make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, listFrame)

local bounds, dots = nil, {}
local function fraction(pos)
    return Vector2.new((pos.X - bounds.x) / bounds.size, (pos.Z - bounds.z) / bounds.size)
end
local function refreshMap()
    refreshEggs()
    canvas:ClearAllChildren()
    round(canvas)
    listFrame:ClearAllChildren()
    make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, listFrame)
    local list = places()
    local _, _, root = character()
    if root then table.insert(list, { name = "VOCÊ", pos = root.Position, color = Color3.fromRGB(255, 255, 0), me = true }) end
    if #list == 0 then return end
    local minX, maxX, minZ, maxZ, top = math.huge, -math.huge, math.huge, -math.huge, -math.huge
    for _, d in ipairs(list) do
        minX, maxX = math.min(minX, d.pos.X), math.max(maxX, d.pos.X)
        minZ, maxZ = math.min(minZ, d.pos.Z), math.max(maxZ, d.pos.Z)
        top = math.max(top, d.pos.Y)
    end
    local size = math.max(maxX - minX, maxZ - minZ, 100) * 1.15
    bounds = { x = (minX + maxX - size) / 2, z = (minZ + maxZ - size) / 2, size = size, top = top }
    dots = list
    for i, d in ipairs(list) do
        local f = fraction(d.pos)
        local dot = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(f.X, f.Y),
            Size = UDim2.fromOffset(d.me and 10 or 7, d.me and 10 or 7), BackgroundColor3 = d.color, BorderSizePixel = 0 }, canvas)
        round(dot, 10)
        if not d.me and i <= 60 then
            local b = button({ Size = UDim2.new(1, 0, 0, 24), Text = d.name, LayoutOrder = i, TextSize = 11 }, listFrame)
            b.TextColor3 = d.color
            b.Activated:Connect(function() goTo(d.pos) end)
        end
    end
end

local pressPos
connect(canvas.InputBegan, function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then pressPos = i.Position end
end)
connect(canvas.InputEnded, function(i)
    if not (pressPos and bounds) or (i.Position - pressPos).Magnitude > 8 then return end
    pressPos = nil
    local size = canvas.AbsoluteSize
    local rel = (Vector2.new(i.Position.X, i.Position.Y) - canvas.AbsolutePosition) / size
    for _, d in ipairs(dots) do
        if not d.me and ((fraction(d.pos) - rel) * size).Magnitude < 9 then return goTo(d.pos) end
    end
    local hit = workspace:Raycast(Vector3.new(bounds.x + rel.X * bounds.size, bounds.top + 500, bounds.z + rel.Y * bounds.size),
        Vector3.new(0, -5000, 0))
    if hit then goTo(hit.Position) else say("Sem chão carregado nesse ponto") end
end)

local function addPoint(kind, name)
    local _, _, root = character()
    if not root then return say("Personagem ainda não carregou") end
    if kind == "base" then
        for i = #points, 1, -1 do
            if points[i].kind == "base" then table.remove(points, i) end
        end
        basePos = root.Position
    end
    table.insert(points, { kind = kind, name = name, pos = root.Position })
    savePoints()
    refreshMap()
    say(name .. " salvo")
end
action(mapPage, "Atualizar mapa", refreshMap)
action(mapPage, "Salvar este lugar", function() addPoint("spot", "Lugar " .. (#points + 1)) end)
action(mapPage, "Apagar lugares salvos", function()
    setters.collect(false)
    points = {}
    basePos = nil
    savePoints()
    refreshMap()
    say("Lugares e base apagados")
end)

-- ---------- Roube um Ovo: extras ----------
toggle(egg, "Threads (linhas até os ovos)", "threads")
action(egg, "Raridade mínima: qualquer", function(b)
    CFG.minRarity = (CFG.minRarity + 1) % (#RARITIES + 1)
    b.Text = "Raridade mínima: " .. (RARITIES[CFG.minRarity] or "qualquer")
end)
toggle(egg, "Priorizar os mais raros", "rareFirst")
action(egg, "Marcar base inimiga (fique nela)", function() addPoint("enemy", "Base inimiga " .. (#points + 1)) end)
toggle(egg, "Roubar só das bases marcadas", "onlyBases")
action(egg, "Voltar pra minha base", function()
    if basePos then goTo(basePos) else say("Defina a base") end
end)

-- ---------- Otimizar ----------
local original, gpuConn = {}, nil
local function set(obj, prop, value)
    pcall(function()
        local old = obj[prop]
        obj[prop] = value
        original[obj] = original[obj] or {}
        if original[obj][prop] == nil then original[obj][prop] = old end
    end)
end
local function lighten(o)
    if o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Smoke") or o:IsA("Fire")
        or o:IsA("Sparkles") or o:IsA("PostEffect") then
        set(o, "Enabled", false)
    elseif o:IsA("Decal") then
        set(o, "Transparency", 1)
    elseif o:IsA("BasePart") and not o:IsA("Terrain") then
        set(o, "Material", Enum.Material.SmoothPlastic)
        set(o, "Reflectance", 0)
        set(o, "CastShadow", false)
    end
end
local function forceGpu(on)
    if gpuConn then gpuConn:Disconnect(); gpuConn = nil end
    if not on then
        for obj, props in pairs(original) do
            for prop, value in pairs(props) do pcall(function() obj[prop] = value end) end
        end
        original = {}
        return
    end
    set(Lighting, "GlobalShadows", false)
    for _, o in ipairs(Lighting:GetDescendants()) do lighten(o) end
    local terrain = workspace.Terrain
    set(terrain, "Decoration", false)
    set(terrain, "WaterWaveSize", 0)
    set(terrain, "WaterReflectance", 0)
    pcall(function() set(settings().Rendering, "QualityLevel", Enum.QualityLevel.Level01) end)
    gpuConn = workspace.DescendantAdded:Connect(lighten)
    task.spawn(function()
        for i, o in ipairs(workspace:GetDescendants()) do
            if not (alive and state.gpu) then return end
            lighten(o)
            if i % 1500 == 0 then task.wait() end
        end
    end)
end

local opt = page("Otimizar")
toggle(opt, "Forçar GPU (modo leve)", "gpu", forceGpu)
toggle(opt, "Desligar render 3D (AFK)", "noRender", function(v) RunService:Set3dRenderingEnabled(not v) end)
toggle(opt, "Fullbright", "bright", function(v)
    if v then return end
    for _, prop in ipairs({ "Ambient", "Brightness", "ClockTime" }) do
        local old = original[Lighting] and original[Lighting][prop]
        if old ~= nil then Lighting[prop] = old; original[Lighting][prop] = nil end
    end
end)
action(opt, "Limitar FPS: 30 / 60 / 240", function(b)
    if not setfpscap then return say("Executor sem setfpscap") end
    CFG.fpsCap = CFG.fpsCap == 30 and 60 or CFG.fpsCap == 60 and 240 or 30
    setfpscap(CFG.fpsCap)
    b.Text = "Limite de FPS: " .. CFG.fpsCap
end)
local fpsLabel = action(opt, "FPS: ...", function() end)

-- ---------- AFK e movimento ----------
connect(LP.Idled, function()
    if not state.antiAfk then return end
    local vu = game:GetService("VirtualUser")
    vu:CaptureController()
    vu:ClickButton2(Vector2.new())
end)
local afk = page("AutoFarm")
local function startAfk(key)
    setters.antiAfk(true)
    setters[key](true)
end
toggle(afk, "Anti-AFK", "antiAfk")
action(afk, "AutoFarm AFK: Roube um Ovo", function()
    if not basePos then return say("Defina a base primeiro") end
    startAfk("collect")
end)
action(afk, "AutoFarm AFK: Blox Fruits", function() startAfk("farm") end)
action(afk, "Parar tudo", function()
    for _, key in ipairs({ "collect", "farm", "antiAfk", "noRender" }) do setters[key](false) end
    moveId = moveId + 1
end)
action(afk, "Reentrar no jogo", function() game:GetService("TeleportService"):Teleport(game.PlaceId, LP) end)

toggle(trainer, "Fly (olhe e ande)", "fly")
stepper(trainer, "Velocidade do fly", "flySpeed", 10, 20, 300)
toggle(trainer, "FOV da câmera", "camFov", function(v)
    local cam = workspace.CurrentCamera
    if v then saved.camFov = cam.FieldOfView elseif saved.camFov then cam.FieldOfView = saved.camFov end
end)
stepper(trainer, "FOV", "fovValue", 5, 40, 120)

connect(RunService.Heartbeat, function()
    local _, hum, root = character()
    if state.fly and root then
        local look = workspace.CurrentCamera.CFrame
        local move = hum.MoveDirection
        -- converte a direção do analógico/WASD para seguir a inclinação da câmera
        local flat = Vector3.new(look.LookVector.X, 0, look.LookVector.Z)
        local forward = flat.Magnitude > 0.001 and move:Dot(flat.Unit) or 0
        local vel = (move + Vector3.new(0, look.LookVector.Y * forward, 0)) * CFG.flySpeed
        root.AssemblyLinearVelocity = vel
        root.Anchored = vel.Magnitude < 0.1
        saved.flew = root
    elseif saved.flew then
        saved.flew.Anchored = false
        saved.flew = nil
    end
    if state.camFov and workspace.CurrentCamera then workspace.CurrentCamera.FieldOfView = CFG.fovValue end
    if state.bright then
        set(Lighting, "Ambient", Color3.new(1, 1, 1))
        set(Lighting, "Brightness", 2)
        set(Lighting, "ClockTime", 14)
    end
end)

local frames, since = 0, os.clock()
connect(RunService.RenderStepped, function(dt)
    frames = frames + 1
    eggClock = eggClock + dt
    if eggClock > 0.5 then
        eggClock = 0
        if state.threads or state.collect then refreshEggs() end
    end
    drawThreads()
    if os.clock() - since >= 1 then
        fpsLabel.Text = "FPS: " .. frames
        frames, since = 0, os.clock()
    end
end)

-- ---------- Invisível, Null e Por na base ----------
-- escolhe a primeira vaga sem ovo por perto
local function freeSlot(slots, eggs, radius)
    for _, slot in ipairs(slots) do
        local used = false
        for _, egg_ in ipairs(eggs) do
            if (egg_ - slot).Magnitude <= radius then used = true; break end
        end
        if not used then return slot end
    end
end

local ghostCleanup
do
    local realCF, sunkRoot, pauseUntil = nil, nil, 0

    local function surface()
        if sunkRoot and realCF then sunkRoot.CFrame = realCF end
        sunkRoot, realCF = nil, nil
    end

    -- Invisível: o que é enviado ao servidor fica no subsolo; na sua tela você continua no lugar.
    connect(RunService.Heartbeat, function()
        local _, _, root = character()
        if not (state.invisible and root) or state.collect or state.farm or placing or travelling > 0 or os.clock() < pauseUntil then return end
        local depth = math.min(CFG.sinkDepth, root.Position.Y - workspace.FallenPartsDestroyHeight - 20)
        if depth <= 0 then return end
        realCF, sunkRoot = root.CFrame, root
        root.CFrame = realCF - Vector3.new(0, depth, 0)
    end)
    RunService:BindToRenderStep("TestHubSurface", Enum.RenderPriority.First.Value, surface)

    -- o servidor mede a distância do prompt pela posição enviada: volta à superfície para interagir
    connect(PromptService.PromptButtonHoldBegan, function(p)
        pauseUntil = os.clock() + p.HoldDuration + 0.8
        surface()
    end)
    connect(PromptService.PromptShown, function()
        pauseUntil = os.clock() + 1.5
        surface()
    end)

    -- Null: sem Touched no seu personagem e sem queda/ragdoll
    local touched, nullHum = {}, nil
    local STATES = { Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll }
    local function restoreTouch()
        for part in pairs(touched) do part.CanTouch = true end
        touched = {}
    end
    local function restoreStates()
        if nullHum then
            for _, s in ipairs(STATES) do nullHum:SetStateEnabled(s, true) end
            nullHum = nil
        end
    end
    connect(RunService.Stepped, function()
        local char, hum, root = character()
        if not (state.null and char) then
            restoreTouch(); restoreStates()
            return
        end
        if nullHum ~= hum then
            nullHum = hum
            for _, s in ipairs(STATES) do hum:SetStateEnabled(s, false) end
        end
        -- dentro da sua base o toque volta, porque a entrega pode depender dele
        if placing or (basePos and (root.Position - basePos).Magnitude <= CFG.baseRadius) then
            restoreTouch()
            return
        end
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") and part.CanTouch then touched[part] = true; part.CanTouch = false end
        end
    end)

    local placeButton

    local function placeEgg()
        if placing then return end
        if not basePos then return say("Defina a base primeiro") end
        local char, hum, root = character()
        if not root then return end
        placing = true
        local ok, err = pcall(function()
        setters.collect(false)
        setters.farm(false)
        surface()

        local target, prompt, best = nil, nil, math.huge
        if learnedPlace then
            for p in pairs(prompts) do
                local pos = p.Enabled and p.Name == learnedPlace.name and p.ActionText == learnedPlace.action and promptPos(p)
                if pos and (pos - basePos).Magnitude <= CFG.baseRadius and (pos - basePos).Magnitude < best then
                    target, prompt, best = pos, p, (pos - basePos).Magnitude
                end
            end
        end
        if not target then
            local slots, eggs = {}, {}
            for _, w in ipairs(points) do
                if w.kind == "slot" then table.insert(slots, w.pos) end
            end
            refreshEggs()
            for _, e in ipairs(eggList) do table.insert(eggs, e.pos) end
            target = freeSlot(slots, eggs, 4)
            if not target and #slots > 0 then
                return say("Todas as vagas marcadas estão ocupadas")
            end
        end

        say("Levando pra base")
        if travel((target or basePos) + Vector3.new(0, 3, 0), function() return placing end) then
            for _, tool in ipairs(LP.Backpack:GetChildren()) do
                local n = tool.Name:lower()
                if tool:IsA("Tool") and (n:find("egg", 1, true) or n:find("ovo", 1, true)) then
                    hum:EquipTool(tool)
                    break
                end
            end
            task.wait(0.4)
            if prompt and prompt.Parent then
                usePrompt(prompt)
                task.wait(prompt.HoldDuration + 0.3)
                say("Interagi com a vaga: confira se o ovo ficou")
            else
                say("Cheguei na base: confira se o ovo ficou")
            end
            placeButton.Visible = false
        end
        end)
        placing = false
        if not ok then warn("[TestHUB] " .. tostring(err)); say("Erro: veja o /console") end
    end

    placeButton = button({ Size = UDim2.fromOffset(150, 44), Position = UDim2.new(0.5, -75, 1, -150),
        Text = "Por na base", BackgroundColor3 = ACCENT, Visible = false }, gui)
    connect(placeButton.Activated, function() task.spawn(placeEgg) end)

    connect(PromptService.PromptTriggered, function(p, who)
        if who ~= LP then return end
        if learningPlace and learned and learned.name == p.Name and learned.action == p.ActionText then
            say("Esse é o mesmo botão do ovo: use 'Marcar vaga vazia'")
            learningPlace = false
        elseif learningPlace then
            learnedPlace = { name = p.Name, action = p.ActionText }
            learningPlace = false
            say("Vaga aprendida: " .. p.Name .. " / " .. p.ActionText)
        elseif not placing and isEgg(p) then
            local pos = promptPos(p)
            if pos and not (basePos and (pos - basePos).Magnitude <= CFG.baseRadius) then placeButton.Visible = true end
        end
    end)

    toggle(egg, "Invisível", "invisible", function(v) if not v then surface() end end)
    stepper(egg, "Profundidade", "sinkDepth", 5, 5, 100)
    toggle(egg, "Null (anti-guardião)", "null")
    action(egg, "Por na base", function() task.spawn(placeEgg) end)
    action(egg, "Aprender vaga (coloque um ovo na mão)", function()
        learningPlace = true
        say("Aguardando você colocar um ovo...")
    end)
    action(egg, "Marcar vaga vazia (fique nela)", function() addPoint("slot", "Vaga " .. (#points + 1)) end)

    ghostCleanup = function()
        placing = false
        RunService:UnbindFromRenderStep("TestHubSurface")
        surface()
        restoreTouch()
        restoreStates()
        placeButton:Destroy()
    end
end

local function cleanupExtras()
    ghostCleanup()
    forceGpu(false) -- também desfaz o fullbright
    RunService:Set3dRenderingEnabled(true)
    if saved.flew then saved.flew.Anchored = false end
    if saved.camFov then workspace.CurrentCamera.FieldOfView = saved.camFov end
end

-- ---------- logo ----------
local LOGO_B64 = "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"
local function b64decode(data)
    local abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local map = {}
    for i = 1, 64 do map[abc:byte(i)] = i - 1 end
    local out, acc, bits = {}, 0, 0
    for i = 1, #data do
        local v = map[data:byte(i)]
        if v then
            acc, bits = acc * 64 + v, bits + 6
            if bits >= 8 then
                bits = bits - 8
                local p = 2 ^ bits
                out[#out + 1] = string.char(math.floor(acc / p))
                acc = acc % p
            end
        end
    end
    return table.concat(out)
end
local logo
pcall(function()
    local asset = getcustomasset or getsynasset
    writefile("TestHUB_logo.jpg", b64decode(LOGO_B64))
    logo = asset("TestHUB_logo.jpg")
end)


wanted = function(p, pos)
    if CFG.minRarity > 0 and eggRarity(p) < CFG.minRarity then return false end
    if not state.onlyBases then return true end
    for _, w in ipairs(points) do
        if w.kind == "enemy" and (w.pos - pos).Magnitude <= CFG.baseRadius then return true end
    end
    return false
end
rankOf = eggRarity
addBase = function() addPoint("base", "Minha base") end
if logo then
    make("ImageLabel", { Size = UDim2.fromOffset(150, 150), BackgroundTransparency = 1, Image = logo, LayoutOrder = -1 }, about)
end

-- ---------- loops ----------
local function restore(key, prop)
    local s = saved[key]
    if s and s.hum then pcall(function() s.hum[prop] = s.value end) end
    saved[key] = nil
end
local function override(key, prop, value, hum)
    if not saved[key] or saved[key].hum ~= hum then saved[key] = { hum = hum, value = hum[prop] } end
    hum[prop] = value
end

connect(RunService.Stepped, function()
    local char, hum = character()
    if not char then return end
    if state.speed then override("speed", "WalkSpeed", CFG.walkSpeed, hum) elseif saved.speed then restore("speed", "WalkSpeed") end
    if state.jump then
        override("useJP", "UseJumpPower", true, hum)
        override("jump", "JumpPower", CFG.jumpPower, hum)
    elseif saved.jump then
        restore("jump", "JumpPower"); restore("useJP", "UseJumpPower")
    end
    if state.noclip or state.collect or state.farm then
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") and part.CanCollide then noclipped[part] = true; part.CanCollide = false end
        end
    elseif next(noclipped) then
        for part in pairs(noclipped) do part.CanCollide = true end
        noclipped = {}
    end
end)
connect(UIS.JumpRequest, function()
    local _, hum = character()
    if state.infJump and hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end)

local markerClock = 0
RunService:BindToRenderStep("RX7Frame", Enum.RenderPriority.Camera.Value + 1, function(dt)
    aim(dt)
    drawEsp()
    markerClock = markerClock + dt
    if markerClock > 0.5 then markerClock = 0; drawMarkers() end
end)

local open = button({ Size = UDim2.fromOffset(46, 46), Position = UDim2.new(0.68, 0, 0, 8), Text = "TEST",
    BackgroundColor3 = ACCENT, ZIndex = 10 }, gui)
if logo then
    open.Text = ""
    round(make("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = logo }, open))
end
draggable(open, open)
local pressedAt
connect(open.InputBegan, function() pressedAt = open.Position end)
connect(open.Activated, function()
    if open.Position == pressedAt then main.Visible = not main.Visible end
end)

local function unload()
    if not alive then return end
    alive = false
    for k in pairs(state) do state[k] = false end -- o hook fica instalado, mas só repassa
    RunService:UnbindFromRenderStep("RX7Frame")
    for _, c in ipairs(conns) do c:Disconnect() end
    restore("speed", "WalkSpeed"); restore("jump", "JumpPower"); restore("useJP", "UseJumpPower")
    for part in pairs(noclipped) do part.CanCollide = true end
    cleanupExtras()
    gui:Destroy()
    env.RX7Unload = nil
end
env.RX7Unload = unload
action(about, "Fechar o Hub", unload)

refreshMap()
say("RightShift ou botão TEST abre/fecha")

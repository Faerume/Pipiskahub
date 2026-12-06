-- language: Luau, file: pipiska_hub_v3.lua, target: Roblox Mobile (Arceus X, Delta), Adopt Me
-- *Filters out oversized map props/decor in cookie farm and narrows Mistletoe targets/queue to minigame objects*

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local OLD = PlayerGui:FindFirstChild("PipiskaHubGui")
if OLD then OLD:Destroy() end

local function DetectExecutor()
	local name = "Arceus X / Mobile"
	if type(identifyexecutor) == "function" then
		local ok, res = pcall(identifyexecutor)
		if ok and type(res) == "string" and #res > 0 then name = res end
	elseif type(getexecutorname) == "function" then
		local ok, res = pcall(getexecutorname)
		if ok and type(res) == "string" and #res > 0 then name = res end
	end
	local isMobile = UserInputService.TouchEnabled
		or string.find(string.lower(name), "arceus", 1, true) ~= nil
		or string.find(string.lower(name), "delta", 1, true) ~= nil
	return name, isMobile
end

local ExecName, IsMobile = DetectExecutor()
local firePrompt = type(fireproximityprompt) == "function" and fireproximityprompt or nil
local fireClick = type(fireclickdetector) == "function" and fireclickdetector or nil

local State = {
	CookieFarm = false,
	AutoWinMistletoe = false,
	AutoQueue = false,
	StepDelay = IsMobile and 0.16 or 0.12,
	ScanInterval = 2.5,
	Status = "Ready · " .. ExecName,
	Cookies = 0,
	Found = 0,
}

local Cache = {
	LastScan = 0,
	Remotes = {},
	Cookies = {},
	MistletoePortals = {},
}

local function ContainsAny(text, list)
	local s = string.lower(text)
	for i = 1, #list do
		if string.find(s, list[i], 1, true) then
			return true
		end
	end
	return false
end

local COOKIE_KW = { "gingerbread", "ginger", "cookie", "sweet", "token" }
local IGNORE_KW = { "house", "shop", "tree", "castle", "tunnel", "bridge", "wall", "floor", "ground", "sky", "barrier", "hitbox", "zone", "lobby", "sign", "board", "ticket", "bonus" }
local MISTLETOE_KW = { "mistletoe", "mimic" }

local function GetPartSize(inst)
	if inst:IsA("BasePart") then
		return inst.Size
	elseif inst:IsA("Model") then
		local ok, size = pcall(function() return inst:GetExtentsSize() end)
		if ok and size then return size end
	end
	return Vector3.new(2, 2, 2)
end

local function IsSafeCollectible(inst)
	local name = inst.Name
	if ContainsAny(name, IGNORE_KW) then return false end
	if not ContainsAny(name, COOKIE_KW) then return false end

	-- Отсекаем огромные постройки/декорации, из-за которых персонажа уносит в космос
	local size = GetPartSize(inst)
	if size.Magnitude > 24 or size.Y > 14 then
		return false
	end
	return true
end

local function RefreshCache(force)
	local now = os.clock()
	if not force and (now - Cache.LastScan) < State.ScanInterval then
		return
	end
	Cache.LastScan = now
	table.clear(Cache.Remotes)
	table.clear(Cache.Cookies)
	table.clear(Cache.MistletoePortals)

	for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do
		if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
			if ContainsAny(obj.Name .. " " .. obj:GetFullName(), { "ginger", "cookie", "mistletoe", "mimic", "minigame", "winter", "holiday" }) then
				table.insert(Cache.Remotes, obj)
			end
		end
	end

	for _, inst in ipairs(Workspace:GetDescendants()) do
		if inst:IsA("BasePart") or inst:IsA("Model") then
			if IsSafeCollectible(inst) then
				local cf = inst:IsA("BasePart") and inst.CFrame or inst:GetPivot()
				if cf and cf.Position.Magnitude < 6000 and math.abs(cf.Position.Y) < 600 then
					table.insert(Cache.Cookies, { obj = inst, cf = cf })
				end
			end

			-- Ищем входы/порталы/точки мини-игры Mistletoe
			if ContainsAny(inst.Name, MISTLETOE_KW) then
				local ok, cf = pcall(function()
					return inst:IsA("BasePart") and inst.CFrame or inst:GetPivot()
				end)
				if ok and cf and cf.Position.Magnitude < 6000 and math.abs(cf.Position.Y) < 600 then
					table.insert(Cache.MistletoePortals, { obj = inst, cf = cf })
				end
			end
		end
	end
end

local function SafeFire(remote, ...)
	if not remote then return end
	pcall(function(...)
		if remote:IsA("RemoteEvent") then
			remote:FireServer(...)
		elseif remote:IsA("RemoteFunction") then
			remote:InvokeServer(...)
		end
	end, ...)
end

-- Аккуратный перенос без подброса и залипания в посадке
local function SafeTeleport(cf)
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum or hum.Health <= 0 then return false end

	if hum.Sit then
		hum.Sit = false
		task.wait(0.05)
	end
	hum:ChangeState(Enum.HumanoidStateType.Running)

	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			part.AssemblyLinearVelocity = Vector3.zero
			part.AssemblyAngularVelocity = Vector3.zero
		end
	end

	hrp.CFrame = CFrame.new(cf.Position + Vector3.new(0, 2.5, 0))
	return true
end

local function InteractNear(obj)
	if not obj then return end
	if obj:IsA("ProximityPrompt") and firePrompt then
		pcall(firePrompt, obj)
	elseif obj:IsA("ClickDetector") and fireClick then
		pcall(fireClick, obj)
	elseif obj:IsA("Instance") then
		for _, d in ipairs(obj:GetDescendants()) do
			if d:IsA("ProximityPrompt") and firePrompt then
				pcall(firePrompt, d)
			elseif d:IsA("ClickDetector") and fireClick then
				pcall(fireClick, d)
			end
		end
	end
end

-- Берём только цели, связанные с Mistletoe / Mimics, без случайных петов и далёких игроков
local function GetMistletoeTargets()
	local list = {}
	local myChar = LocalPlayer.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")

	for _, inst in ipairs(Workspace:GetDescendants()) do
		if inst:IsA("Model") and inst ~= myChar then
			if ContainsAny(inst.Name, MISTLETOE_KW) then
				local ok, p = pcall(function() return inst:GetPivot() end)
				if ok and p and p.Position.Magnitude < 6000 and math.abs(p.Position.Y) < 600 then
					-- Пропускаем цели слишком далеко, если мы уже в зоне
					if not myRoot or (p.Position - myRoot.Position).Magnitude < 1200 then
						table.insert(list, { obj = inst, cf = p })
					end
				end
			end
		end
	end

	return list
end

-- ===================== GUI ("pipiska hub") =====================

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "PipiskaHubGui"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = PlayerGui

local winW = IsMobile and 460 or 560
local winH = IsMobile and 290 or 340

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.fromOffset(winW, winH)
MainFrame.Position = UDim2.new(0.5, -winW / 2, 0.5, -winH / 2)
MainFrame.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 12)

local MainStroke = Instance.new("UIStroke")
MainStroke.Color = Color3.fromRGB(48, 48, 60)
MainStroke.Thickness = 1
MainStroke.Parent = MainFrame

local TopBar = Instance.new("Frame")
TopBar.Size = UDim2.new(1, 0, 0, 38)
TopBar.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
TopBar.BorderSizePixel = 0
TopBar.Parent = MainFrame
Instance.new("UICorner", TopBar).CornerRadius = UDim.new(0, 12)

local function Dot(x, col)
	local f = Instance.new("Frame")
	f.Size = UDim2.fromOffset(10, 10)
	f.Position = UDim2.new(0, x, 0.5, -5)
	f.BackgroundColor3 = col
	f.BorderSizePixel = 0
	f.Parent = TopBar
	Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
end
Dot(14, Color3.fromRGB(255, 95, 86))
Dot(30, Color3.fromRGB(255, 189, 46))
Dot(46, Color3.fromRGB(39, 201, 63))

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -140, 1, 0)
TitleLabel.Position = UDim2.new(0, 64, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextSize = 13
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.TextColor3 = Color3.fromRGB(240, 240, 248)
TitleLabel.Text = "pipiska hub  ·  " .. ExecName
TitleLabel.Parent = TopBar

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.fromOffset(30, 24)
MinBtn.Position = UDim2.new(1, -68, 0.5, -12)
MinBtn.BackgroundColor3 = Color3.fromRGB(34, 34, 44)
MinBtn.Font = Enum.Font.GothamBold
MinBtn.TextSize = 14
MinBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
MinBtn.Text = "-"
MinBtn.Parent = TopBar
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.fromOffset(30, 24)
CloseBtn.Position = UDim2.new(1, -34, 0.5, -12)
CloseBtn.BackgroundColor3 = Color3.fromRGB(165, 45, 55)
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextSize = 12
CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseBtn.Text = "X"
CloseBtn.Parent = TopBar
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 6)

do
	local dragging, dragStart, startPos
	TopBar.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = inp.Position
			startPos = MainFrame.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			local d = inp.Position - dragStart
			MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

local StatsBar = Instance.new("Frame")
StatsBar.Size = UDim2.new(1, -20, 0, 28)
StatsBar.Position = UDim2.new(0, 10, 0, 44)
StatsBar.BackgroundColor3 = Color3.fromRGB(24, 24, 31)
StatsBar.BorderSizePixel = 0
StatsBar.Parent = MainFrame
Instance.new("UICorner", StatsBar).CornerRadius = UDim.new(0, 8)

local StatusLabel = Instance.new("TextLabel")
StatusLabel.Size = UDim2.new(0.6, -8, 1, 0)
StatusLabel.Position = UDim2.new(0, 8, 0, 0)
StatusLabel.BackgroundTransparency = 1
StatusLabel.Font = Enum.Font.GothamMedium
StatusLabel.TextSize = 11
StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
StatusLabel.TextColor3 = Color3.fromRGB(165, 235, 190)
StatusLabel.Text = State.Status
StatusLabel.Parent = StatsBar

local CounterLabel = Instance.new("TextLabel")
CounterLabel.Size = UDim2.new(0.4, -8, 1, 0)
CounterLabel.Position = UDim2.new(0.6, 0, 0, 0)
CounterLabel.BackgroundTransparency = 1
CounterLabel.Font = Enum.Font.GothamBold
CounterLabel.TextSize = 11
CounterLabel.TextXAlignment = Enum.TextXAlignment.Right
CounterLabel.TextColor3 = Color3.fromRGB(255, 200, 110)
CounterLabel.Text = "Cookies: 0 | Found: 0"
CounterLabel.Parent = StatsBar

local Cards = Instance.new("Frame")
Cards.Size = UDim2.new(1, -20, 1, -82)
Cards.Position = UDim2.new(0, 10, 0, 78)
Cards.BackgroundTransparency = 1
Cards.Parent = MainFrame

local Grid = Instance.new("UIGridLayout")
Grid.CellSize = UDim2.new(0.5, -5, 0.5, -5)
Grid.CellPadding = UDim2.fromOffset(10, 10)
Grid.SortOrder = Enum.SortOrder.LayoutOrder
Grid.Parent = Cards

local function MakeCard(order, title, desc, cb)
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.BackgroundColor3 = Color3.fromRGB(24, 24, 31)
	card.BorderSizePixel = 0
	card.Parent = Cards
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(40, 40, 52)
	stroke.Thickness = 1
	stroke.Parent = card

	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, -70, 0, 20)
	t.Position = UDim2.new(0, 12, 0, 10)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.TextSize = 12
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextColor3 = Color3.fromRGB(240, 240, 248)
	t.Text = title
	t.Parent = card

	local d = Instance.new("TextLabel")
	d.Size = UDim2.new(1, -24, 0, 36)
	d.Position = UDim2.new(0, 12, 0, 32)
	d.BackgroundTransparency = 1
	d.Font = Enum.Font.Gotham
	d.TextSize = 10
	d.TextWrapped = true
	d.TextXAlignment = Enum.TextXAlignment.Left
	d.TextYAlignment = Enum.TextYAlignment.Top
	d.TextColor3 = Color3.fromRGB(155, 155, 170)
	d.Text = desc
	d.Parent = card

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(48, 24)
	btn.Position = UDim2.new(1, -58, 0, 10)
	btn.BackgroundColor3 = Color3.fromRGB(55, 55, 70)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 10
	btn.TextColor3 = Color3.fromRGB(220, 220, 230)
	btn.Text = "OFF"
	btn.Parent = card
	Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)

	local on = false
	btn.MouseButton1Click:Connect(function()
		on = not on
		btn.Text = on and "ON" or "OFF"
		TweenService:Create(btn, TweenInfo.new(0.12), {
			BackgroundColor3 = on and Color3.fromRGB(46, 185, 115) or Color3.fromRGB(55, 55, 70),
		}):Play()
		stroke.Color = on and Color3.fromRGB(46, 185, 115) or Color3.fromRGB(40, 40, 52)
		cb(on)
	end)
end

MakeCard(1, "Cookie Autofarm", "Собирает мелкие пряники/токены без прыжков по огромным декорациям.", function(v)
	State.CookieFarm = v
	State.Status = v and "Cookie farm ON" or "Idle"
end)

MakeCard(2, "Mistletoe Auto-Win", "Ищет цели Mistletoe/Mimics и подходит только к ним.", function(v)
	State.AutoWinMistletoe = v
	State.Status = v and "Mistletoe ON" or "Idle"
end)

MakeCard(3, "TP / Queue Mistletoe", "Телепортирует ко входу/зоне Mistletoe и пробует войти в мини-игру.", function(v)
	State.AutoQueue = v
	State.Status = v and "TP Mistletoe ON" or "Idle"
end)

MakeCard(4, "Step Speed", "Задержка между точками для плавной работы без вылета на мобиле.", function(v)
	State.StepDelay = v and 0.09 or (IsMobile and 0.16 or 0.12)
	State.Status = "Step: " .. tostring(State.StepDelay) .. "s"
end)

local mini = false
MinBtn.MouseButton1Click:Connect(function()
	mini = not mini
	StatsBar.Visible = not mini
	Cards.Visible = not mini
	MainFrame.Size = mini and UDim2.fromOffset(winW, 38) or UDim2.fromOffset(winW, winH)
end)

CloseBtn.MouseButton1Click:Connect(function()
	State.CookieFarm = false
	State.AutoWinMistletoe = false
	State.AutoQueue = false
	ScreenGui:Destroy()
end)

task.spawn(function()
	while ScreenGui.Parent do
		StatusLabel.Text = State.Status
		CounterLabel.Text = string.format("Cookies: %d | Found: %d", State.Cookies, State.Found)
		task.wait(0.25)
	end
end)

-- Цикл фарма пряников без улёта в небо
task.spawn(function()
	while ScreenGui.Parent do
		if State.CookieFarm then
			RefreshCache(false)
			for _, item in ipairs(Cache.Cookies) do
				if not State.CookieFarm then break end
				if item.obj and item.obj.Parent and SafeTeleport(item.cf) then
					InteractNear(item.obj)
					State.Cookies += 1
				end
				task.wait(State.StepDelay)
			end
			task.wait(0.35)
		else
			task.wait(0.3)
		end
	end
end)

-- Цикл авто-прохода только по объектам Mistletoe
task.spawn(function()
	while ScreenGui.Parent do
		if State.AutoWinMistletoe then
			local targets = GetMistletoeTargets()
			if #targets > 0 then
				for _, t in ipairs(targets) do
					if not State.AutoWinMistletoe then break end
					if t.obj and t.obj.Parent and SafeTeleport(t.cf) then
						InteractNear(t.obj)
						State.Found += 1
					end
					task.wait(State.StepDelay)
				end
			else
				State.Status = "No Mistletoe targets nearby"
			end
			task.wait(0.35)
		else
			task.wait(0.3)
		end
	end
end)

-- Телепорт к порталу/зоне Mistletoe + триггер входа
task.spawn(function()
	while ScreenGui.Parent do
		if State.AutoQueue then
			RefreshCache(true)
			for _, portal in ipairs(Cache.MistletoePortals) do
				if not State.AutoQueue then break end
				if portal.obj and portal.obj.Parent and SafeTeleport(portal.cf) then
					InteractNear(portal.obj)
					task.wait(0.4)
				end
			end
			for _, r in ipairs(Cache.Remotes) do
				if ContainsAny(r.Name, { "mistletoe", "minigame", "queue", "join" }) then
					SafeFire(r, "Mistletoe")
					SafeFire(r)
				end
			end
			task.wait(2.0)
		else
			task.wait(0.5)
		end
	end
end)

-- language: Luau, file: pipiska_hub_v6.lua, target: Roblox Mobile (Arceus X, Delta), Adopt Me
-- *Auto-clicks Mistletoe Mimics prompt ("Yes"), avoids world-part spam/teleports, and moves to queue zone after farm pass*

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local OLD = PlayerGui:FindFirstChild("PipiskaHubGui")
if OLD then OLD:Destroy() end

local function DetectExecutor()
	local name = "Arceus X"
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
	AutoAcceptMistletoe = true,
	TpAfterCookies = true,
	FarmDone = false,
	StepDelay = IsMobile and 0.25 or 0.18,
	Status = "Ready · " .. ExecName,
	Cookies = 0,
	Accepted = 0,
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

local function FireButton(btn)
	if not btn or not btn.Parent then return false end
	if type(firesignal) == "function" then
		for _, sigName in ipairs({ "MouseButton1Click", "MouseButton1Down", "Activated" }) do
			local sig = btn[sigName]
			if sig then
				local ok = pcall(firesignal, sig)
				if ok then return true end
			end
		end
	end
	if fireClick then
		local ok = pcall(fireClick, btn)
		if ok then return true end
	end
	return false
end

-- Поиск модального окна Mistletoe Mimics и нажатие "Yes"
local function TryAcceptMistletoePrompt()
	if not State.AutoAcceptMistletoe then return false end
	for _, gui in ipairs(PlayerGui:GetDescendants()) do
		if gui:IsA("TextLabel") and string.find(string.lower(gui.Text), "mistletoe mimics", 1, true) then
			local root = gui.Parent
			for _ = 1, 5 do
				if not root then break end
				for _, desc in ipairs(root:GetDescendants()) do
					if desc:IsA("TextButton") or desc:IsA("ImageButton") then
						local label = desc:IsA("TextButton") and string.lower(desc.Text) or string.lower(desc.Name)
						if label == "yes" or string.find(label, "yes", 1, true) or string.find(label, "accept", 1, true) or string.find(label, "teleport", 1, true) then
							if FireButton(desc) then
								State.Accepted += 1
								State.Status = "Joined Mistletoe Mimics"
								return true
							end
						end
					end
				end
				root = root.Parent
			end
		end
	end
	return false
end

local function GetPivotCF(inst)
	if not inst or not inst.Parent then return nil end
	if inst:IsA("BasePart") then
		return inst.CFrame
	elseif inst:IsA("Model") then
		local ok, cf = pcall(function() return inst:GetPivot() end)
		if ok then return cf end
	elseif inst.Parent and inst.Parent:IsA("BasePart") then
		return inst.Parent.CFrame
	end
	return nil
end

-- Поиск зоны / круга мини-игры Mistletoe на текущей площадке
local function FindMistletoeZone()
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	for _, inst in ipairs(Workspace:GetDescendants()) do
		if (inst:IsA("BasePart") or inst:IsA("Model")) and inst ~= char then
			local full = inst.Name .. " " .. inst:GetFullName()
			if ContainsAny(full, { "mistletoe", "mimic" }) then
				local cf = GetPivotCF(inst)
				if cf and cf.Position.Magnitude < 3000 then
					if not root or (cf.Position - root.Position).Magnitude < 900 then
						return inst, cf
					end
				end
			end
		end
	end
	return nil, nil
end

local function SafeTP(cf)
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum or hum.Health <= 0 or not cf then return false end
	if hum.Sit then hum.Sit = false end
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.CFrame = CFrame.new(cf.Position + Vector3.new(0, 3, 0))
	return true
end

local function TriggerInteraction(obj)
	if not obj or not obj.Parent then return end
	if obj:IsA("ProximityPrompt") and firePrompt then
		pcall(firePrompt, obj)
	elseif obj:IsA("ClickDetector") and fireClick then
		pcall(fireClick, obj)
	end
	for _, d in ipairs(obj:GetDescendants()) do
		if d:IsA("ProximityPrompt") and firePrompt then
			pcall(firePrompt, d)
		elseif d:IsA("ClickDetector") and fireClick then
			pcall(fireClick, d)
		end
	end
end

-- Строгий поиск только мелких собираемых объектов с прямым триггером (без декора и мостов)
local COOKIE_NAMES = { "gingerbread", "ginger", "cookie" }
local FORBIDDEN_NAMES = {
	"bakery", "coming", "soon", "river", "bridge", "shop", "house", "tree", "snow",
	"wall", "floor", "ground", "sky", "barrier", "hitbox", "zone", "lobby", "sign",
	"board", "race", "start", "toy", "pet", "egg", "decor", "prop", "foliage", "bush"
}

local function GetCollectableCookies()
	local result = {}
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return result end

	for _, inst in ipairs(Workspace:GetDescendants()) do
		if inst:IsA("BasePart") or inst:IsA("Model") then
			local full = inst.Name .. " " .. inst:GetFullName()
			if not ContainsAny(full, FORBIDDEN_NAMES) and ContainsAny(inst.Name, COOKIE_NAMES) then
				local hasTrigger = false
				for _, d in ipairs(inst:GetDescendants()) do
					if d:IsA("ProximityPrompt") or d:IsA("ClickDetector") or d:IsA("TouchTransmitter") then
						hasTrigger = true
						break
					end
				end
				if hasTrigger then
					local sz = inst:IsA("BasePart") and inst.Size or inst:GetExtentsSize()
					local cf = GetPivotCF(inst)
					if cf and sz.X <= 4.5 and sz.Y <= 4.5 and sz.Z <= 4.5 and (cf.Position - root.Position).Magnitude < 450 then
						table.insert(result, { obj = inst, cf = cf })
					end
				end
			end
		end
	end
	return result
end

local function TeleportToMistletoe()
	local zoneObj, zoneCF = FindMistletoeZone()
	if zoneCF and SafeTP(zoneCF) then
		TriggerInteraction(zoneObj)
		State.Status = "TP -> Mistletoe zone"
		return true
	end
	State.Status = "Waiting Mistletoe invite / zone"
	return false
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
CounterLabel.Text = "Cookies: 0 | Joins: 0"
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

local function MakeCard(order, title, desc, initialOn, cb)
	local card = Instance.new("Frame")
	card.LayoutOrder = order
	card.BackgroundColor3 = Color3.fromRGB(24, 24, 31)
	card.BorderSizePixel = 0
	card.Parent = Cards
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)

	local stroke = Instance.new("UIStroke")
	stroke.Color = initialOn and Color3.fromRGB(46, 185, 115) or Color3.fromRGB(40, 40, 52)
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
	btn.BackgroundColor3 = initialOn and Color3.fromRGB(46, 185, 115) or Color3.fromRGB(55, 55, 70)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 10
	btn.TextColor3 = Color3.fromRGB(220, 220, 230)
	btn.Text = initialOn and "ON" or "OFF"
	btn.Parent = card
	Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)

	local on = initialOn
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

MakeCard(1, "Cookie Autofarm", "Берёт только мелкие объекты с триггером без рек, мостов и декора.", false, function(v)
	State.CookieFarm = v
	State.FarmDone = false
	State.Status = v and "Cookie farm ON" or "Idle"
end)

MakeCard(2, "Instant Invite Yes", "Автоматически жмёт Yes при окне приглашения Mistletoe Mimics.", true, function(v)
	State.AutoAcceptMistletoe = v
	State.Status = v and "Auto-accept ON" or "Auto-accept OFF"
end)

MakeCard(3, "TP After Cookies", "После сбора доступных пряников переносит к зоне/очереди Mistletoe.", true, function(v)
	State.TpAfterCookies = v
	if v and State.FarmDone then
		TeleportToMistletoe()
	end
end)

MakeCard(4, "Step Speed", "Темп перехода между доступными точками сбора.", false, function(v)
	State.StepDelay = v and 0.16 or (IsMobile and 0.25 or 0.18)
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
	State.AutoAcceptMistletoe = false
	State.TpAfterCookies = false
	ScreenGui:Destroy()
end)

-- Отслеживание окна приглашения Mistletoe Mimics
task.spawn(function()
	while ScreenGui.Parent do
		if State.AutoAcceptMistletoe then
			TryAcceptMistletoePrompt()
		end
		task.wait(0.2)
	end
end)

-- Обновление счётчиков
task.spawn(function()
	while ScreenGui.Parent do
		StatusLabel.Text = State.Status
		CounterLabel.Text = string.format("Cookies: %d | Joins: %d", State.Cookies, State.Accepted)
		task.wait(0.3)
	end
end)

-- Сбор только реальных триггерных объектов пряников и переход в Mistletoe по завершении
task.spawn(function()
	while ScreenGui.Parent do
		if State.CookieFarm then
			local list = GetCollectableCookies()
			if #list > 0 then
				State.FarmDone = false
				for _, item in ipairs(list) do
					if not State.CookieFarm then break end
					if item.obj and item.obj.Parent then
						local cf = GetPivotCF(item.obj)
						if cf and SafeTP(cf) then
							TriggerInteraction(item.obj)
							State.Cookies += 1
						end
					end
					task.wait(State.StepDelay)
				end
			else
				State.FarmDone = true
				State.Status = "Cookies pass done"
				if State.TpAfterCookies then
					TeleportToMistletoe()
				end
				task.wait(1.0)
			end
		else
			task.wait(0.35)
		end
	end
end)

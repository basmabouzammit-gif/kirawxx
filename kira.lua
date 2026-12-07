local VERSION = "1.0.0"

local G = getgenv()
local TOKEN = {}
G.EzeSkinsToken = TOKEN
local prev = G.EzeSkins and G.EzeSkins.cfg
if G.EzeSkins and G.EzeSkins.Unload then pcall(G.EzeSkins.Unload) end
if not game:IsLoaded() then game.Loaded:Wait() end

do
	local pg = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	local lighting = game:GetService("Lighting")
	local t0 = os.clock()
	while pg:FindFirstChild("LoadingScreen") or lighting:FindFirstChild("LoadingScreen") do task.wait(0.5) end
	if os.clock() - t0 > 1 then task.wait(2) end
end
if G.EzeSkinsToken ~= TOKEN then return end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local PS = LP:WaitForChild("PlayerScripts")

local cfg = {
	unlockSkins = false, skins = {}, emotes = {},
}

local HttpService = game:GetService("HttpService")
local CFG_FILE = "rivals_skins_cfg.json"
if type(prev) ~= "table" and isfile and isfile(CFG_FILE) then
	local ok, saved = pcall(function() return HttpService:JSONDecode(readfile(CFG_FILE)) end)
	if ok and type(saved) == "table" then prev = saved end
end
if type(prev) == "table" then
	for k, v in pairs(prev) do
		if cfg[k] ~= nil and type(cfg[k]) == type(v) then cfg[k] = v end
	end
end
for k, v in pairs(cfg.skins) do
	if type(k) ~= "string" or type(v) ~= "table" then cfg.skins[k] = nil end
end

local S = { conns = {}, cfg = cfg, orig = {}, real = {}, realEmote = {} }
G.EzeSkins = S
local function alive() return G.EzeSkins == S end
local function conn(c) table.insert(S.conns, c) return c end

local function req(inst)
	local ok, m = pcall(require, inst)
	pcall(setthreadidentity, 8)
	return ok and m or nil
end

local VM = req(PS.Modules.ClientReplicatedClasses.ClientFighter.ClientItem.ClientViewModel)
local CosLib = req(RS.Modules.CosmeticLibrary)
local PDC = req(PS.Controllers.PlayerDataController)
local Eq = req(PS.Modules.UserInterface.Equipment)
local EC = req(PS.Controllers.EmoteController)
local ItemLib = req(RS.Modules.ItemLibrary)
local CC = req(PS.Controllers.CameraController)

local function cosmeticType(name)
	local c = CosLib and type(name) == "string" and CosLib.Cosmetics[name]
	local t = c and CosLib.Types[c.Type]
	return t and (t.IsWeaponCosmetic or c.Type == "Emote") and c.Type or nil
end

local origOwns = CosLib and CosLib.OwnsCosmetic
local origOwnsAny = CosLib and CosLib.OwnsCosmeticForSomething

local function picks(w)
	cfg.skins[w] = cfg.skins[w] or {}
	return cfg.skins[w]
end

local function weaponData(w)
	if not PDC or not PDC.CurrentData then return end
	for _, wd in pairs(PDC:Get("WeaponInventory") or {}) do
		if wd.Name == w then return wd end
	end
end

local function refreshInventory()
	if PDC and PDC.CurrentData then
		S.applying = true
		pcall(PDC.CurrentData.Replicate, PDC.CurrentData, "WeaponInventory")
		pcall(PDC.CurrentData.Replicate, PDC.CurrentData, "CosmeticInventory") -- Force cosmetic update
		S.applying = false
	end
end

local function restoreReal(w, ty)
	local key = w .. "|" .. ty
	local wd = weaponData(w)
	if wd and S.real[key] ~= nil then wd[ty] = S.real[key] or nil end
	S.real[key] = nil
end

local function applyLocalCosmetics()
	if S.applying or not cfg.unlockSkins or not PDC or not PDC.CurrentData then return end
	local changed = false
	for _, wd in pairs(PDC:Get("WeaponInventory") or {}) do
		for ty, want in pairs(cfg.skins[wd.Name] or {}) do
			if not wd[ty] or wd[ty].Name ~= want then
				local key = wd.Name .. "|" .. ty
				if S.real[key] == nil then S.real[key] = wd[ty] or false end
				local new = wd[ty] and table.clone(wd[ty]) or {}
				new.Name = want
				wd[ty] = new
				changed = true
			end
		end
	end
	if changed then refreshInventory() end
end

local function restoreAllReal()
	for key in pairs(S.real) do
		local w, ty = key:match("^(.-)|(.+)$")
		if w then restoreReal(w, ty) end
	end
	refreshInventory()
end

local function onSelectCosmetic(name)
	if not cfg.unlockSkins or not Eq then return end
	local ty, w = Eq:GetCustomizingType(), Eq:GetSelectedWeapon()
	if not w or not ty or not CosLib.Types[ty] or not CosLib.Types[ty].IsWeaponCosmetic then return end
	local owned = name == "NONE_COSMETIC" or cosmeticType(name) ~= ty or origOwns(CosLib, PDC:Get("CosmeticInventory"), name, w)
	if owned then
		picks(w)[ty] = nil
		restoreReal(w, ty)
		refreshInventory()
	else
		picks(w)[ty] = name
		applyLocalCosmetics()
	end
end

local function realOwns(name)
	return origOwns(CosLib, PDC:Get("CosmeticInventory"), name)
end

local function replicateEmotes()
	if PDC and PDC.CurrentData then
		S.applying = true
		pcall(PDC.CurrentData.Replicate, PDC.CurrentData, "EquippedEmotes")
		S.applying = false
	end
end

local function applyLocalEmotes()
	if S.applying or not cfg.unlockSkins or not PDC or not PDC.CurrentData then return end
	local eq = PDC:Get("EquippedEmotes")
	if type(eq) ~= "table" then return end
	local changed = false
	for slot, name in pairs(cfg.emotes) do
		if not eq[slot] or eq[slot].Name ~= name then
			if S.realEmote[slot] == nil then S.realEmote[slot] = eq[slot] or false end
			eq[slot] = { Name = name }
			changed = true
		end
	end
	if changed then replicateEmotes() end
end

local function restoreEmoteSlot(slot)
	local eq = PDC and PDC.CurrentData and PDC:Get("EquippedEmotes")
	if eq and S.realEmote[slot] ~= nil then eq[slot] = S.realEmote[slot] or nil end
	S.realEmote[slot] = nil
end

local function restoreAllEmotes()
	for slot in pairs(S.realEmote) do restoreEmoteSlot(slot) end
	replicateEmotes()
end

local function stopLocalEmote()
	local e = S.emote
	S.emote = nil
	if e then pcall(e.Destroy, e) end
	if S.tpSet and CC then
		S.tpSet = false
		pcall(CC.SetThirdPersonOverride, CC, S.prevTP)
	end
end

local function playLocalEmote(name)
	stopLocalEmote()
	local folder = RS.Modules:FindFirstChild("Emotes")
	local mod = folder and folder:FindFirstChild(name)
	local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
	local E = mod and req(mod)
	if not E or not hum then return end
	local e = E.new(hum)
	S.emote = e
	if CC then
		S.prevTP = CC._third_person_override
		S.tpSet = true
		pcall(CC.SetThirdPersonOverride, CC, true)
	end
	task.spawn(pcall, e.PlayClient, e)
	local t0 = os.clock()
	task.spawn(function()
		task.wait(0.4)
		while S.emote == e and alive() do
			if e.Lifetime and os.clock() - t0 > e.Lifetime then break end
			if hum.Health <= 0 or hum.MoveDirection.Magnitude > 0.1 then break end
			task.wait(0.1)
		end
		if S.emote == e then stopLocalEmote() end
	end)
end

local function installUnlock()
	if not CosLib or not origOwns or S.unlockHook then return end
	S.unlockHook = true
	CosLib.OwnsCosmetic = function(self, inv, name, w, ...)
		if cfg.unlockSkins and alive() and cosmeticType(name) then return true end
		return origOwns(self, inv, name, w, ...)
	end
	CosLib.OwnsCosmeticForSomething = function(self, inv, name, ...)
		if cfg.unlockSkins and alive() and cosmeticType(name) then return true end
		return origOwnsAny(self, inv, name, ...)
	end
	if Eq then
		local mt = getmetatable(Eq)
		local origSelect = mt and mt.__index and mt.__index.SelectCosmetic
		if type(origSelect) == "function" then
			Eq.SelectCosmetic = function(self, ...)
				local r = table.pack(origSelect(self, ...))
				if alive() then pcall(onSelectCosmetic, (...)) end
				return table.unpack(r, 1, r.n)
			end
		end
	end
	if EC then
		local mt = getmetatable(EC)
		local idx = mt and mt.__index
		local origEquip = idx and idx.EquipEmote
		local origUse = idx and idx.UseEmoteByName
		if type(origEquip) == "function" and type(origUse) == "function" then
			EC.EquipEmote = function(self, slot, name, ...)
				if cfg.unlockSkins and alive() then
					if name and not realOwns(name) then
						cfg.emotes[slot] = name
						applyLocalEmotes()
						return
					end
					if cfg.emotes[slot] then
						cfg.emotes[slot] = nil
						restoreEmoteSlot(slot)
						replicateEmotes()
						if not name then return end
					end
				end
				return origEquip(self, slot, name, ...)
			end
			EC.UseEmoteByName = function(self, name, ...)
				if cfg.unlockSkins and alive() and cosmeticType(name) == "Emote" and not realOwns(name) then
					pcall(playLocalEmote, name)
					return
				end
				return origUse(self, name, ...)
			end
		end
	end
	if PDC and PDC.CurrentData then
		conn(PDC:GetDataChangedSignal("WeaponInventory"):Connect(function()
			if alive() then task.defer(applyLocalCosmetics) end
		end))
		conn(PDC:GetDataChangedSignal("EquippedEmotes"):Connect(function()
			if alive() then task.defer(applyLocalEmotes) end
		end))
	end
end

local function installSkins()
	if not VM or S.skinHook then return end
	S.skinHook = true
	VM.Get = function(self, key)
		local v = self.Data[key]
		if (key == "Name" or key == "Wrap" or key == "Charm") and cfg.unlockSkins and alive() then
			local item = rawget(self, "ClientItem")
			local f = item and item.ClientFighter
			local p = f and f.IsLocalPlayer and type(item.Name) == "string" and cfg.skins[item.Name]
			if p then
				if key == "Name" then
					local c = p.Skin and CosLib and CosLib.Cosmetics[p.Skin]
					return c and c.ItemName == item.Name and ItemLib and ItemLib.ViewModels[p.Skin] and p.Skin or v
				end
				local want = p[key]
				if want then
					local new = type(v) == "table" and table.clone(v) or {}
					new.Name = want
					return new
				end
			end
		end
		return v
	end
end

-- ===== Simple GUI =====
local uiParent = (gethui and gethui()) or game:GetService("CoreGui")

local gui = Instance.new("ScreenGui")
gui.Name = "KiraSkinChangerGUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = uiParent

-- MAIN FRAME
local frame = Instance.new("Frame")
frame.Name = "Main"
frame.Size = UDim2.fromOffset(260, 150)
frame.Position = UDim2.new(0.5, -130, 0.5, -75)
frame.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

-- TITLE BAR
local titleBar = Instance.new("Frame")
titleBar.Name = "TitleBar"
titleBar.Size = UDim2.new(1, 0, 0, 30)
titleBar.BackgroundColor3 = Color3.fromRGB(35, 35, 42)
titleBar.BorderSizePixel = 0
titleBar.Parent = frame
Instance.new("UICorner", titleBar).CornerRadius = UDim.new(0, 8)

-- Title text
local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -80, 1, 0)
title.BackgroundTransparency = 1
title.Text = "  Kira Skin Changer v" .. VERSION
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.Parent = titleBar

-- MINIMIZE BUTTON
local minBtn = Instance.new("TextButton")
minBtn.Size = UDim2.fromOffset(24, 20)
minBtn.Position = UDim2.new(1, -56, 0, 5)
minBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
minBtn.BorderSizePixel = 0
minBtn.Text = "—"
minBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 14
minBtn.ZIndex = 2
minBtn.Parent = titleBar
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 4)

-- CLOSE BUTTON
local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(24, 20)
closeBtn.Position = UDim2.new(1, -28, 0, 5)
closeBtn.BackgroundColor3 = Color3.fromRGB(120, 40, 40)
closeBtn.BorderSizePixel = 0
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 13
closeBtn.ZIndex = 2
closeBtn.Parent = titleBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 4)

-- OPEN BUTTON (minimized state) - NOW DRAGGABLE
local openBtn = Instance.new("TextButton")
openBtn.Name = "OpenBtn"
openBtn.Size = UDim2.fromOffset(90, 30)
openBtn.Position = UDim2.new(0, 10, 0, 10)
openBtn.BackgroundColor3 = Color3.fromRGB(35, 35, 42)
openBtn.BorderSizePixel = 0
openBtn.Text = "Kira Skins"
openBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
openBtn.Font = Enum.Font.GothamBold
openBtn.TextSize = 12
openBtn.Visible = false
openBtn.Active = true
openBtn.Parent = gui
Instance.new("UICorner", openBtn).CornerRadius = UDim.new(0, 6)

-- Make openBtn draggable
local dragging = false
local dragStart = nil
local startPos = nil

openBtn.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = openBtn.Position
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				dragging = false
			end
		end)
	end
end)

openBtn.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
		if dragging then
			local delta = input.Position - dragStart
			openBtn.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end
end)

local function setOpen(open)
	frame.Visible = open
	openBtn.Visible = not open
end

minBtn.MouseButton1Click:Connect(function() setOpen(false) end)
openBtn.MouseButton1Click:Connect(function() 
	if not dragging then
		setOpen(true) 
	end
end)
closeBtn.MouseButton1Click:Connect(function()
	if S.Unload then pcall(S.Unload) else gui:Destroy() end
end)

-- TOGGLE BUTTON
local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.new(1, -20, 0, 32)
toggleBtn.Position = UDim2.fromOffset(10, 42)
toggleBtn.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
toggleBtn.BorderSizePixel = 0
toggleBtn.Text = "Unlock All Cosmetics: OFF"
toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
toggleBtn.Font = Enum.Font.GothamSemibold
toggleBtn.TextSize = 13
toggleBtn.Parent = frame
Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 6)

-- RESET BUTTON
local resetBtn = Instance.new("TextButton")
resetBtn.Size = UDim2.new(1, -20, 0, 28)
resetBtn.Position = UDim2.fromOffset(10, 80)
resetBtn.BackgroundColor3 = Color3.fromRGB(60, 40, 40)
resetBtn.BorderSizePixel = 0
resetBtn.Text = "Reset Cosmetics"
resetBtn.TextColor3 = Color3.fromRGB(255, 200, 200)
resetBtn.Font = Enum.Font.GothamSemibold
resetBtn.TextSize = 12
resetBtn.Parent = frame
Instance.new("UICorner", resetBtn).CornerRadius = UDim.new(0, 6)

-- INFO TEXT
local info = Instance.new("TextLabel")
info.Size = UDim2.new(1, -20, 0, 36)
info.Position = UDim2.fromOffset(10, 112)
info.BackgroundTransparency = 1
info.Text = "Equip unlocked cosmetics in the game's Equipment menu. Weapon skins apply on next spawn."
info.TextColor3 = Color3.fromRGB(180, 180, 190)
info.Font = Enum.Font.Gotham
info.TextSize = 11
info.TextWrapped = true
info.TextYAlignment = Enum.TextYAlignment.Top
info.Parent = frame

local function refreshToggle()
	toggleBtn.Text = "Unlock All Cosmetics: " .. (cfg.unlockSkins and "ON" or "OFF")
	toggleBtn.BackgroundColor3 = cfg.unlockSkins and Color3.fromRGB(40, 110, 60) or Color3.fromRGB(45, 45, 55)
end
refreshToggle()

toggleBtn.MouseButton1Click:Connect(function()
	cfg.unlockSkins = not cfg.unlockSkins
	if cfg.unlockSkins then
		applyLocalCosmetics()
		applyLocalEmotes()
		-- Force a visual update on the character
		if LP.Character then
			local hum = LP.Character:FindFirstChildOfClass("Humanoid")
			if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
		end
	else
		restoreAllReal()
		restoreAllEmotes()
		stopLocalEmote()
	end
	refreshToggle()
end)

resetBtn.MouseButton1Click:Connect(function()
	table.clear(cfg.skins)
	table.clear(cfg.emotes)
	restoreAllReal()
	restoreAllEmotes()
end)

function S.Unload()
	if G.EzeSkins == S then G.EzeSkins = nil end
	for _, c in ipairs(S.conns) do pcall(function() c:Disconnect() end) end
	if VM and S.skinHook then pcall(rawset, VM, "Get", nil) end
	if S.unlockHook then
		pcall(rawset, CosLib, "OwnsCosmetic", origOwns)
		pcall(rawset, CosLib, "OwnsCosmeticForSomething", origOwnsAny)
		if Eq then pcall(rawset, Eq, "SelectCosmetic", nil) end
		pcall(restoreAllReal)
		pcall(restoreAllEmotes)
		pcall(stopLocalEmote)
		if EC then
			pcall(rawset, EC, "EquipEmote", nil)
			pcall(rawset, EC, "UseEmoteByName", nil)
		end
	end
	pcall(function() gui:Destroy() end)
end

installSkins()
installUnlock()
if cfg.unlockSkins then pcall(applyLocalCosmetics) pcall(applyLocalEmotes) end

task.spawn(function()
	while alive() do
		local ok, json = pcall(HttpService.JSONEncode, HttpService, cfg)
		if ok and json ~= S.savedJson and writefile then
			S.savedJson = json
			pcall(writefile, CFG_FILE, json)
		end
		task.wait(2)
	end
end)
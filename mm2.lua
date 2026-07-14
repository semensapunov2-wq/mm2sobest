if getgenv().MM2HubUnload then
	pcall(getgenv().MM2HubUnload)
end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local LP = Players.LocalPlayer
local Gameplay = RS:WaitForChild("Remotes"):WaitForChild("Gameplay")
local GetCurrentPlayerData = Gameplay:WaitForChild("GetCurrentPlayerData")
local PlayerDataChanged = Gameplay:WaitForChild("PlayerDataChanged")

----------------------------------------------------------------
-- Rayfield
----------------------------------------------------------------
local Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()

local Window = Rayfield:CreateWindow({
	Name = "cursormm2",
	LoadingTitle = "Murder Mystery 2",
	LoadingSubtitle = "loading mm2 script",
	Theme = "Default",
	ToggleUIKeybind = "K",
	DisableRayfieldPrompts = true,
	DisableBuildWarnings = true,
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "MM2Hub",
		FileName = "Config",
	},
	Discord = { Enabled = false },
	KeySystem = false,
})

----------------------------------------------------------------
-- State
----------------------------------------------------------------
local State = {
	ESP = true,
	GunESP = true,
	Tracers = false,
	ShowDead = false,
	KnifeAura = false,
	AutoGrabGun = false,
	SilentAim = false,
	SilentAimFOV = 180,
	SilentAimVisible = false,
	ShowFOV = false,
	AutoKillMurder = false,
	AutoKillRange = 400,
	AutoKillDelay = 3,
	AutoKillTP = true,
	FlingBusy = false,
	SpeedHack = false,
	SpeedValue = 32,
	Fly = false,
	FlySpeed = 60,
	Noclip = false,
	InfJump = false,
	AuraRange = 18,
	PlayerData = {},
	LastGrab = 0,
}

local Connections = {}
local ESPFolder = Instance.new("Folder")
ESPFolder.Name = "MM2_ESP_RF"
pcall(function()
	ESPFolder.Parent = CoreGui
end)
if not ESPFolder.Parent then
	ESPFolder.Parent = LP:WaitForChild("PlayerGui")
end

local Colors = {
	Murderer = Color3.fromRGB(255, 60, 60),
	Sheriff = Color3.fromRGB(60, 150, 255),
	Hero = Color3.fromRGB(80, 200, 255),
	Innocent = Color3.fromRGB(90, 255, 130),
	Dead = Color3.fromRGB(145, 145, 145),
	Unknown = Color3.fromRGB(230, 230, 230),
	Gun = Color3.fromRGB(255, 215, 40),
}

local function connect(sig, fn)
	local c = sig:Connect(fn)
	table.insert(Connections, c)
	return c
end

----------------------------------------------------------------
-- Roles
----------------------------------------------------------------
local function refreshPlayerData()
	local ok, data = pcall(function()
		return GetCurrentPlayerData:InvokeServer()
	end)
	if ok and type(data) == "table" then
		State.PlayerData = data
	end
	pcall(function()
		local mod = require(RS.Modules.CurrentRoundClient)
		if type(mod.PlayerData) == "table" then
			for k, v in pairs(mod.PlayerData) do
				State.PlayerData[k] = v
			end
		end
	end)
end

local function getRole(plr)
	local info = State.PlayerData[plr.Name]
	if not info then
		return "Unknown", false
	end
	return info.Role or "Unknown", info.Dead == true
end

local function roleColor(role, dead)
	if dead then
		return Colors.Dead
	end
	return Colors[role] or Colors.Unknown
end

local function getHRP(plr)
	local char = plr.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function getHum(plr)
	local char = plr.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function findByRole(roleName)
	refreshPlayerData()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LP then
			local role, dead = getRole(plr)
			if not dead and role == roleName and getHRP(plr) then
				return plr
			end
		end
	end
	return nil
end

----------------------------------------------------------------
-- Map / Lobby
----------------------------------------------------------------
local function findMapModel()
	local best, bestCount = nil, 0
	for _, child in ipairs(workspace:GetChildren()) do
		if child:IsA("Model")
			and child.Name ~= "RegularLobby"
			and child.Name ~= "EffectLoader"
			and child.Name ~= "ServerStatus"
			and not Players:FindFirstChild(child.Name)
		then
			local n = #child:GetDescendants()
			if n > bestCount and n > 80 then
				best, bestCount = child, n
			end
		end
	end
	return best
end

local function teleportTo(cf)
	local hrp = getHRP(LP)
	if not (hrp and cf) then
		return false
	end
	hrp.CFrame = cf
	return true
end

local function teleportToPlayer(plr)
	local target = getHRP(plr)
	local my = getHRP(LP)
	if not (target and my) then
		return false
	end
	my.CFrame = target.CFrame * CFrame.new(0, 0, 3)
	return true
end

local function getLobbyCF()
	local lobby = workspace:FindFirstChild("RegularLobby")
	if not lobby then
		return nil
	end
	local part = lobby:FindFirstChildWhichIsA("SpawnLocation", true)
		or lobby:FindFirstChildWhichIsA("BasePart", true)
	return part and (part.CFrame + Vector3.new(0, 5, 0))
end

local function getMapCF()
	local map = findMapModel()
	if not map then
		return nil, nil
	end
	local part = map:FindFirstChildWhichIsA("SpawnLocation", true)
		or map:FindFirstChild("Spawn", true)
		or map:FindFirstChildWhichIsA("BasePart", true)
	return part and (part.CFrame + Vector3.new(0, 5, 0)), map.Name
end

----------------------------------------------------------------
-- GunDrop (CRITICAL: nested under map, Part + TouchTransmitter)
----------------------------------------------------------------
local function findGunDrop()
	-- recursive search — GunDrop lives inside the map model
	local gun = workspace:FindFirstChild("GunDrop", true)
	if gun and gun:IsA("BasePart") then
		return gun
	end
	-- fallback scan
	for _, d in ipairs(workspace:GetDescendants()) do
		if d.Name == "GunDrop" and d:IsA("BasePart") then
			return d
		end
	end
	return nil
end

local function hasGunAlready()
	local function scan(container)
		if not container then
			return false
		end
		for _, t in ipairs(container:GetChildren()) do
			if t:IsA("Tool") and string.find(string.lower(t.Name), "gun") then
				return true
			end
		end
		return false
	end
	return scan(LP.Character) or scan(LP.Backpack)
end

local function fireTouch(a, b)
	if not (a and b and firetouchinterest) then
		return false
	end
	pcall(firetouchinterest, a, b, 0)
	pcall(firetouchinterest, a, b, 1)
	return true
end

local function fireTouched(part, hit)
	if not (getconnections and part and hit) then
		return false
	end
	local ok, conns = pcall(getconnections, part.Touched)
	if not (ok and type(conns) == "table") then
		return false
	end
	for _, conn in ipairs(conns) do
		pcall(function()
			if conn.Fire then
				conn:Fire(hit)
			elseif conn.Function then
				conn.Function(hit)
			end
		end)
	end
	return true
end

local function grabGunRemote()
	if hasGunAlready() then
		return false, "already have gun"
	end
	local gun = findGunDrop()
	if not gun then
		return false, "GunDrop not found"
	end
	local char = LP.Character
	local hrp = getHRP(LP)
	if not (char and hrp) then
		return false, "no character"
	end
	if not firetouchinterest then
		return false, "no firetouchinterest"
	end

	-- GunDrop itself IS the touchable Part
	fireTouch(gun, hrp)
	fireTouched(gun, hrp)
	for _, part in ipairs(char:GetChildren()) do
		if part:IsA("BasePart") then
			fireTouch(gun, part)
		end
	end

	State.LastGrab = os.clock()
	return true, gun:GetFullName()
end

local function autoGrabTick()
	if not State.AutoGrabGun then
		return
	end
	if hasGunAlready() or not findGunDrop() then
		return
	end
	if os.clock() - State.LastGrab < 0.1 then
		return
	end
	local ok = grabGunRemote()
	if ok then
		Rayfield:Notify({
			Title = "Auto Grab",
			Content = "Picked up GunDrop (remote)",
			Duration = 2,
		})
	end
end

----------------------------------------------------------------
-- Knife
----------------------------------------------------------------
local function getKnife()
	local function scan(c)
		if not c then
			return nil
		end
		for _, t in ipairs(c:GetChildren()) do
			if t:IsA("Tool") and (t.Name == "Knife" or string.find(string.lower(t.Name), "knife")) then
				return t
			end
		end
		return nil
	end
	return scan(LP.Character) or scan(LP.Backpack)
end

local function getGunTool()
	local function scan(c)
		if not c then
			return nil
		end
		for _, t in ipairs(c:GetChildren()) do
			if t:IsA("Tool") and (t.Name == "Gun" or string.find(string.lower(t.Name), "gun")) then
				return t
			end
		end
		return nil
	end
	return scan(LP.Character) or scan(LP.Backpack)
end

local function findMurdererCached()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LP then
			local info = State.PlayerData[plr.Name]
			if info and info.Role == "Murderer" and not info.Dead then
				return plr
			end
		end
	end
	return nil
end

local function findSheriffCached()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LP then
			local info = State.PlayerData[plr.Name]
			if info and (info.Role == "Sheriff" or info.Role == "Hero") and not info.Dead then
				return plr
			end
		end
	end
	return nil
end

local function getAimPart(plr)
	local char = plr.Character
	if not char then
		return nil
	end
	return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
end

local function isVisible(fromPos, toPart)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LP.Character, toPart.Parent }
	local dir = toPart.Position - fromPos
	local result = workspace:Raycast(fromPos, dir, params)
	if not result then
		return true
	end
	return result.Instance:IsDescendantOf(toPart.Parent)
end

local function forceNoclipSelf()
	local char = LP.Character
	if not char then
		return
	end
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
end

local function tpBehind(targetPlr, studs)
	studs = studs or 3.2
	local their = getHRP(targetPlr)
	local my = getHRP(LP)
	if not (their and my) then
		return false
	end
	forceNoclipSelf()
	local look = their.CFrame.LookVector
	local behind = their.Position - look * studs + Vector3.new(0, 0.5, 0)
	my.AssemblyLinearVelocity = Vector3.zero
	my.CFrame = CFrame.new(behind, their.Position)
	return true
end

local function equipGun()
	local gun = getGunTool()
	if not gun then
		return nil
	end
	local hum = getHum(LP)
	if hum and gun.Parent == LP.Backpack then
		hum:EquipTool(gun)
	end
	return getGunTool()
end

----------------------------------------------------------------
-- Auto Kill Murderer — ONE shot attempt, then full gun cooldown
-- Save CF → TP → shoot once → return on miss → wait reload
----------------------------------------------------------------
local lastAutoKillShot = 0
local autoKillBusy = false
local AUTO_KILL_HIT_WAIT = 0.55
local AUTO_KILL_RETURN_HOLD = 0.12
-- MM2 sheriff gun needs ~3s between shots; never go below this floor
local AUTO_KILL_RELOAD_FLOOR = 2.8

local function canAutoKillRole()
	local role = select(1, getRole(LP))
	if role == "Sheriff" or role == "Hero" then
		return true
	end
	return getGunTool() ~= nil
end

local function murdererStillAlive(murderer)
	if not murderer or not murderer.Parent then
		return false
	end
	local hum = getHum(murderer)
	if not hum or hum.Health <= 0 then
		return false
	end
	local info = State.PlayerData[murderer.Name]
	if info then
		if info.Dead then
			return false
		end
		if info.Role and info.Role ~= "Murderer" then
			return false
		end
	end
	return true
end

local function returnAutoKillHome(homeCF)
	local hrp = getHRP(LP)
	if not (hrp and homeCF) then
		return
	end
	pcall(function()
		hrp.Anchored = true
	end)
	hrp.CFrame = homeCF
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	pcall(function()
		hrp.Anchored = false
	end)
	hrp.CFrame = homeCF
	hrp.AssemblyLinearVelocity = Vector3.zero

	local holdUntil = os.clock() + AUTO_KILL_RETURN_HOLD
	while os.clock() < holdUntil do
		local root = getHRP(LP)
		if not root then
			break
		end
		root.CFrame = homeCF
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		task.wait()
	end
end

local function waitGunReady(timeout)
	local deadline = os.clock() + (timeout or 0.4)
	while os.clock() < deadline do
		local gun = equipGun()
		local root = getHRP(LP)
		local shoot = gun and gun:FindFirstChild("Shoot")
		local attach = root and root:FindFirstChild("GunRaycastAttachment")
		if gun and shoot and shoot:IsA("RemoteEvent") and attach then
			return gun, shoot, attach, root
		end
		task.wait(0.05)
	end
	local gun = getGunTool()
	local root = getHRP(LP)
	return gun, gun and gun:FindFirstChild("Shoot"), root and root:FindFirstChild("GunRaycastAttachment"), root
end

local function autoKillCooldown()
	return math.max(State.AutoKillDelay, AUTO_KILL_RELOAD_FLOOR)
end

-- Instant remote shot at Murderer (no TP). Needs Gun + attachment.
-- Server raycasts origin→target; walls can block. Spoof helps thru walls if server is soft.
local function shootMurdererRemote(spoofOrigin)
	refreshPlayerData()
	if autoKillBusy then
		return false, "Busy"
	end
	if not canAutoKillRole() then
		return false, "Need Gun (Sheriff/Hero)"
	end
	local _, dead = getRole(LP)
	if dead then
		return false, "You are dead"
	end
	local now = os.clock()
	if now - lastAutoKillShot < autoKillCooldown() then
		local left = math.ceil((autoKillCooldown() - (now - lastAutoKillShot)) * 10) / 10
		return false, ("Reload %.1fs"):format(left)
	end

	local murderer = findMurdererCached()
	if not murderer then
		return false, "No Murderer"
	end
	if not murdererStillAlive(murderer) then
		return false, "Murderer already dead"
	end

	local head = murderer.Character and (murderer.Character:FindFirstChild("Head") or getHRP(murderer))
	if not head then
		return false, "No target part"
	end

	autoKillBusy = true
	lastAutoKillShot = now

	local gun, shoot, attach, root = waitGunReady(0.5)
	if not (gun and shoot and shoot:IsA("RemoteEvent") and attach and root) then
		autoKillBusy = false
		return false, "Gun not ready"
	end

	head = murderer.Character and (murderer.Character:FindFirstChild("Head") or getHRP(murderer))
	if not head then
		autoKillBusy = false
		return false, "Target lost"
	end

	local targetCF = CFrame.new(head.Position)
	local originCF = attach.WorldCFrame
	if spoofOrigin then
		-- Place origin just in front of head so server ray hits even through walls (if soft)
		local myPos = root.Position
		local dir = (head.Position - myPos)
		if dir.Magnitude > 1 then
			dir = dir.Unit
		else
			dir = head.CFrame.LookVector
		end
		originCF = CFrame.new(head.Position - dir * 2, head.Position)
	end

	local ok = pcall(function()
		shoot:FireServer(originCF, targetCF)
	end)
	task.delay(0.15, function()
		autoKillBusy = false
	end)
	if not ok then
		return false, "FireServer failed"
	end
	return true, murderer.Name
end

local function runAutoKillAttempt(murderer, homeCF, didTP)
	local gun, shoot, attach, root = waitGunReady(0.45)
	if not (gun and shoot and shoot:IsA("RemoteEvent") and attach and root) then
		if didTP then
			returnAutoKillHome(homeCF)
		end
		-- still consume full reload cooldown so we don't TP-spam
		lastAutoKillShot = os.clock()
		autoKillBusy = false
		return
	end

	local targetHead = murderer.Character
		and (murderer.Character:FindFirstChild("Head") or getHRP(murderer))
	if not targetHead then
		if didTP then
			returnAutoKillHome(homeCF)
		end
		lastAutoKillShot = os.clock()
		autoKillBusy = false
		return
	end

	-- Face + single FireServer
	root.CFrame = CFrame.new(root.Position, targetHead.Position)
	task.wait(0.05) -- let attachment/world CF settle
	root = getHRP(LP)
	attach = root and root:FindFirstChild("GunRaycastAttachment")
	targetHead = murderer.Character
		and (murderer.Character:FindFirstChild("Head") or getHRP(murderer))
	gun = getGunTool()
	shoot = gun and gun:FindFirstChild("Shoot")
	if not (root and attach and targetHead and shoot) then
		if didTP then
			returnAutoKillHome(homeCF)
		end
		lastAutoKillShot = os.clock()
		autoKillBusy = false
		return
	end

	root.CFrame = CFrame.new(root.Position, targetHead.Position)
	pcall(function()
		shoot:FireServer(attach.WorldCFrame, CFrame.new(targetHead.Position))
	end)

	-- Wait for hit register (stay near target briefly)
	local hit = false
	local deadline = os.clock() + AUTO_KILL_HIT_WAIT
	while os.clock() < deadline do
		refreshPlayerData()
		if not murdererStillAlive(murderer) then
			hit = true
			break
		end
		task.wait(0.05)
	end

	if didTP and not hit then
		returnAutoKillHome(homeCF)
	end

	-- Cooldown starts AFTER attempt finishes (reload time)
	lastAutoKillShot = os.clock()
	autoKillBusy = false
end

local function autoKillMurderTick()
	if not State.AutoKillMurder or autoKillBusy then
		return
	end
	if not canAutoKillRole() then
		return
	end
	local _, dead = getRole(LP)
	if dead then
		return
	end

	local now = os.clock()
	if now - lastAutoKillShot < autoKillCooldown() then
		return
	end

	local murderer = findMurdererCached()
	if not murderer then
		return
	end
	local head = murderer.Character and (murderer.Character:FindFirstChild("Head") or getHRP(murderer))
	local mHum = getHum(murderer)
	local myHRP = getHRP(LP)
	if not (head and mHum and myHRP) or mHum.Health <= 0 then
		return
	end

	local dist = (head.Position - myHRP.Position).Magnitude
	if dist > State.AutoKillRange then
		return
	end

	-- Lock immediately so Heartbeat cannot start a second TP loop
	autoKillBusy = true
	lastAutoKillShot = now
	local homeCF = myHRP.CFrame

	task.spawn(function()
		local didTP = false
		if State.AutoKillTP then
			didTP = tpBehind(murderer, 3) == true
			if not getHRP(LP) then
				autoKillBusy = false
				return
			end
		end
		runAutoKillAttempt(murderer, homeCF, didTP)
	end)
end

----------------------------------------------------------------
-- Fling Murderer / Sheriff (button burst)
-- Spin-clip ONLY (no linear launch — that yeets YOU).
-- Save CF → clip+spin into target → destroy movers → return home.
----------------------------------------------------------------
local FLING_SPIN = Vector3.new(9e4, 9e4, 9e4)
local FLING_DURATION = 0.75
local FLING_RETURN_HOLD = 0.45
local flingAV = nil
local flingBV = nil
local flingOldCollide = {}
local flingConn = nil
local flingReturnConn = nil

local function restoreFlingCollide()
	for part, can in pairs(flingOldCollide) do
		if part and part.Parent then
			pcall(function()
				part.CanCollide = can
			end)
		end
	end
	table.clear(flingOldCollide)
end

local function destroyFlingMovers()
	if flingAV then
		pcall(function()
			flingAV:Destroy()
		end)
		flingAV = nil
	end
	if flingBV then
		pcall(function()
			flingBV:Destroy()
		end)
		flingBV = nil
	end
	local hrp = getHRP(LP)
	if not hrp then
		return
	end
	pcall(function()
		local a = hrp:FindFirstChild("MM2FlingAV")
		if a then
			a:Destroy()
		end
		local b = hrp:FindFirstChild("MM2FlingBV")
		if b then
			b:Destroy()
		end
	end)
end

local function zeroRootMotion(hrp)
	if not hrp then
		return
	end
	pcall(function()
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.Velocity = Vector3.zero
		hrp.RotVelocity = Vector3.zero
	end)
end

local function stopFlingForce()
	if flingConn then
		flingConn:Disconnect()
		flingConn = nil
	end
	if flingReturnConn then
		flingReturnConn:Disconnect()
		flingReturnConn = nil
	end
	destroyFlingMovers()
	local hrp = getHRP(LP)
	if hrp then
		pcall(function()
			hrp.Anchored = false
		end)
		zeroRootMotion(hrp)
		pcall(function()
			hrp.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.3, 0.5)
		end)
	end
	local hum = getHum(LP)
	if hum and not State.Fly then
		hum.PlatformStand = false
		hum.Sit = false
		pcall(function()
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end)
	end
	restoreFlingCollide()
	State.FlingBusy = false
end

local function prepareFlingCharacter()
	local char = LP.Character
	local hrp = getHRP(LP)
	if not (char and hrp) then
		return
	end
	-- HRP + torso collide = better spin transfer; limbs noclip so you don't snag map
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			if flingOldCollide[part] == nil then
				flingOldCollide[part] = part.CanCollide
			end
			local n = part.Name
			local keep = (part == hrp)
				or n == "UpperTorso"
				or n == "LowerTorso"
				or n == "Torso"
				or n == "HumanoidRootPart"
			part.CanCollide = keep
			part.Massless = false
		end
	end
	hrp.CanCollide = true
	hrp.Massless = false
end

local function attachFlingMovers(hrp)
	destroyFlingMovers()
	-- BodyAngularVelocity = fling force transferred on contact
	local av = Instance.new("BodyAngularVelocity")
	av.Name = "MM2FlingAV"
	av.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
	av.P = 9e4
	av.AngularVelocity = FLING_SPIN
	av.Parent = hrp
	flingAV = av

	-- BodyVelocity LOCKED at 0 = you don't rocket yourself off the map
	local bv = Instance.new("BodyVelocity")
	bv.Name = "MM2FlingBV"
	bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
	bv.P = 9e4
	bv.Velocity = Vector3.zero
	bv.Parent = hrp
	flingBV = bv
end

local function returnHomeSafe(homeCF)
	if flingConn then
		flingConn:Disconnect()
		flingConn = nil
	end
	destroyFlingMovers()

	local hrp = getHRP(LP)
	local hum = getHum(LP)
	if not hrp then
		restoreFlingCollide()
		State.FlingBusy = false
		return
	end

	zeroRootMotion(hrp)
	pcall(function()
		hrp.Anchored = true
	end)
	hrp.CFrame = homeCF
	zeroRootMotion(hrp)

	if hum and not State.Fly then
		hum.PlatformStand = false
		hum.Sit = false
		pcall(function()
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end)
	end
	restoreFlingCollide()

	pcall(function()
		hrp.Anchored = false
	end)
	hrp.CFrame = homeCF
	zeroRootMotion(hrp)

	local holdUntil = os.clock() + FLING_RETURN_HOLD
	if flingReturnConn then
		flingReturnConn:Disconnect()
		flingReturnConn = nil
	end
	flingReturnConn = RunService.Heartbeat:Connect(function()
		local root = getHRP(LP)
		if not root or os.clock() >= holdUntil then
			if flingReturnConn then
				flingReturnConn:Disconnect()
				flingReturnConn = nil
			end
			if root then
				zeroRootMotion(root)
			end
			State.FlingBusy = false
			return
		end
		root.CFrame = homeCF
		zeroRootMotion(root)
	end)
	table.insert(Connections, flingReturnConn)
end

local function flingContactFrame(root, victim)
	-- Clip into their root (collision + spin = they fly, not you)
	root.CFrame = victim.CFrame
	root.AssemblyAngularVelocity = FLING_SPIN
	pcall(function()
		root.RotVelocity = FLING_SPIN
	end)
	-- NEVER set huge linear velocity — that launches LOCAL player
	root.AssemblyLinearVelocity = Vector3.zero
	pcall(function()
		root.Velocity = Vector3.zero
	end)
	if flingAV and flingAV.Parent == root then
		flingAV.AngularVelocity = FLING_SPIN
	end
	if flingBV and flingBV.Parent == root then
		flingBV.Velocity = Vector3.zero
	end
end

local function flingPlayerBurst(target)
	if State.FlingBusy then
		return false, "Already flinging"
	end
	if not target then
		return false, "No target"
	end
	local their = getHRP(target)
	local my = getHRP(LP)
	local hum = getHum(LP)
	if not (their and my and hum) or hum.Health <= 0 then
		return false, "No character"
	end
	local thum = getHum(target)
	if not thum or thum.Health <= 0 then
		return false, "Target dead"
	end

	State.FlingBusy = true
	local homeCF = my.CFrame
	prepareFlingCharacter()
	hum.Sit = false
	hum.PlatformStand = true
	pcall(function()
		hum:ChangeState(Enum.HumanoidStateType.Physics)
	end)
	attachFlingMovers(my)

	local started = os.clock()
	if flingConn then
		flingConn:Disconnect()
		flingConn = nil
	end

	flingConn = RunService.Heartbeat:Connect(function()
		local root = getHRP(LP)
		local victim = getHRP(target)
		local localHum = getHum(LP)
		if not root or not localHum or localHum.Health <= 0 then
			returnHomeSafe(homeCF)
			return
		end
		if os.clock() - started >= FLING_DURATION or not victim then
			returnHomeSafe(homeCF)
			return
		end
		flingContactFrame(root, victim)
	end)
	table.insert(Connections, flingConn)
	return true, target.Name
end

local function flingMurdererNow()
	refreshPlayerData()
	return flingPlayerBurst(findMurdererCached())
end

local function flingSheriffNow()
	refreshPlayerData()
	return flingPlayerBurst(findSheriffCached())
end

----------------------------------------------------------------
-- Silent Aim (hooks WeaponService aim used by GunClient)
-- GunClient: Shoot:FireServer(originCF, WeaponService:GetMouseTargetCFrame())
----------------------------------------------------------------
local WeaponService
pcall(function()
	WeaponService = require(RS:WaitForChild("ClientServices"):WaitForChild("WeaponService"))
end)

local function getSilentAimCFrame()
	if not State.SilentAim then
		return nil
	end
	local murderer = findMurdererCached()
	if not murderer then
		return nil
	end
	local part = getAimPart(murderer)
	local hum = getHum(murderer)
	if not part or not hum or hum.Health <= 0 then
		return nil
	end

	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end

	local screenPos = cam:WorldToViewportPoint(part.Position)
	if screenPos.Z < 0 then
		return nil
	end

	-- use .call not :call — safer if any namecall hooks exist
	local mouse = UserInputService.GetMouseLocation(UserInputService)
	local dist = (Vector2.new(screenPos.X, screenPos.Y) - mouse).Magnitude
	if dist > State.SilentAimFOV then
		return nil
	end

	if State.SilentAimVisible then
		local origin = cam.CFrame.Position
		local myHead = LP.Character and LP.Character:FindFirstChild("Head")
		if myHead then
			origin = myHead.Position
		end
		if not isVisible(origin, part) then
			return nil
		end
	end

	return CFrame.new(part.Position)
end

local fovCircle
local function updateFOVCircle()
	if not State.ShowFOV or not State.SilentAim or typeof(Drawing) ~= "table" then
		if fovCircle then
			fovCircle.Visible = false
		end
		return
	end
	if not fovCircle then
		fovCircle = Drawing.new("Circle")
		fovCircle.Thickness = 1
		fovCircle.NumSides = 64
		fovCircle.Filled = false
		fovCircle.Transparency = 1
		fovCircle.Color = Color3.fromRGB(255, 80, 80)
	end
	local mouse = UserInputService.GetMouseLocation(UserInputService)
	fovCircle.Position = mouse
	fovCircle.Radius = State.SilentAimFOV
	fovCircle.Visible = true
end

local function setupSilentAimHooks()
	if not WeaponService then
		return false
	end

	-- restore previous WeaponService hooks if re-executing
	if getgenv().__MM2SilentAimOld and getgenv().__MM2SilentAimOld.mouse then
		pcall(function()
			WeaponService.GetMouseTargetCFrame = getgenv().__MM2SilentAimOld.mouse
			WeaponService.GetTargetPosition = getgenv().__MM2SilentAimOld.target
		end)
	end

	local oldMouse = WeaponService.GetMouseTargetCFrame
	local oldTarget = WeaponService.GetTargetPosition

	WeaponService.GetMouseTargetCFrame = function(self, ...)
		local silent = getSilentAimCFrame()
		if silent then
			return silent
		end
		return oldMouse(self, ...)
	end

	WeaponService.GetTargetPosition = function(self, x, y, ...)
		local silent = getSilentAimCFrame()
		if silent then
			return silent
		end
		return oldTarget(self, x, y, ...)
	end

	-- NOTE: do NOT hook __namecall FireServer here.
	-- Nested GetMouseLocation inside that hook clobbers getnamecallmethod
	-- and turns Shoot:FireServer into Shoot:GetMouseLocation (breaks gun).

	getgenv().__MM2SilentAimHooked = true
	getgenv().__MM2SilentAimOld = { mouse = oldMouse, target = oldTarget }
	return true
end

setupSilentAimHooks()

local function knifeAuraTick()
	if not State.KnifeAura then
		return
	end
	if select(1, getRole(LP)) ~= "Murderer" then
		return
	end
	local knife = getKnife()
	local my = getHRP(LP)
	if not (knife and my) then
		return
	end
	local hum = getHum(LP)
	if hum and knife.Parent == LP.Backpack then
		hum:EquipTool(knife)
	end
	local handle = knife:FindFirstChild("Handle")
	if not handle then
		return
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == LP then
			continue
		end
		local role, dead = getRole(plr)
		if dead or role == "Murderer" then
			continue
		end
		local hrp = getHRP(plr)
		local ph = getHum(plr)
		if not (hrp and ph) or ph.Health <= 0 then
			continue
		end
		if (hrp.Position - my.Position).Magnitude <= State.AuraRange then
			fireTouch(handle, hrp)
			pcall(function()
				knife:Activate()
			end)
		end
	end
end

----------------------------------------------------------------
-- Movement: Speed / CFrame Fly / Noclip / Inf Jump
----------------------------------------------------------------
local DefaultWalkSpeed = 16
local clipParts = {} -- [BasePart] = original CanCollide

local function movementKeys()
	return {
		W = UserInputService:IsKeyDown(Enum.KeyCode.W),
		A = UserInputService:IsKeyDown(Enum.KeyCode.A),
		S = UserInputService:IsKeyDown(Enum.KeyCode.S),
		D = UserInputService:IsKeyDown(Enum.KeyCode.D),
		Space = UserInputService:IsKeyDown(Enum.KeyCode.Space),
		LeftControl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
			or UserInputService:IsKeyDown(Enum.KeyCode.C),
	}
end

local function speedHackTick()
	local hum = getHum(LP)
	if not hum then
		return
	end
	if State.SpeedHack and not State.Fly then
		hum.WalkSpeed = State.SpeedValue
	elseif not State.SpeedHack and not State.Fly then
		if hum.WalkSpeed == State.SpeedValue then
			hum.WalkSpeed = DefaultWalkSpeed
		end
	end
end

local function flyTick(dt)
	if not State.Fly then
		return
	end
	local hrp = getHRP(LP)
	local hum = getHum(LP)
	local cam = workspace.CurrentCamera
	if not (hrp and hum and cam) then
		return
	end

	hum.PlatformStand = true
	local keys = movementKeys()
	local move = Vector3.zero
	local look = cam.CFrame.LookVector
	local right = cam.CFrame.RightVector
	-- flatten horizontal look for WASD, keep full look for optional feel
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 0 then
		flat = flat.Unit
	end
	local flatRight = Vector3.new(right.X, 0, right.Z)
	if flatRight.Magnitude > 0 then
		flatRight = flatRight.Unit
	end

	if keys.W then
		move += flat
	end
	if keys.S then
		move -= flat
	end
	if keys.A then
		move -= flatRight
	end
	if keys.D then
		move += flatRight
	end
	if keys.Space then
		move += Vector3.new(0, 1, 0)
	end
	if keys.LeftControl then
		move -= Vector3.new(0, 1, 0)
	end

	if move.Magnitude > 0 then
		move = move.Unit
	end

	local step = State.FlySpeed * (typeof(dt) == "number" and dt or (1 / 60))
	local newPos = hrp.Position + move * step
	local lookFlat = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
	if lookFlat.Magnitude < 0.05 then
		lookFlat = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
	end
	if lookFlat.Magnitude > 0 then
		lookFlat = lookFlat.Unit
	else
		lookFlat = Vector3.new(0, 0, -1)
	end
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	hrp.CFrame = CFrame.new(newPos, newPos + lookFlat)
end

local function stopFly()
	local hum = getHum(LP)
	if hum then
		hum.PlatformStand = false
	end
	local hrp = getHRP(LP)
	if hrp then
		hrp.AssemblyLinearVelocity = Vector3.zero
	end
end

local function noclipTick()
	if not State.Noclip then
		-- restore
		for part, can in pairs(clipParts) do
			if part and part.Parent then
				pcall(function()
					part.CanCollide = can
				end)
			end
		end
		table.clear(clipParts)
		return
	end
	local char = LP.Character
	if not char then
		return
	end
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			if clipParts[part] == nil then
				clipParts[part] = part.CanCollide
			end
			part.CanCollide = false
		end
	end
end

local function setupInfJump()
	connect(UserInputService.JumpRequest, function()
		if not State.InfJump then
			return
		end
		local hum = getHum(LP)
		if hum then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end)
end

setupInfJump()

----------------------------------------------------------------
-- ESP
----------------------------------------------------------------
local function clearPlayerESP(plr)
	local f = ESPFolder:FindFirstChild(plr.Name)
	if f then
		f:Destroy()
	end
end

local function createPlayerESP(plr)
	clearPlayerESP(plr)
	if not State.ESP or plr == LP then
		return
	end
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local head = char and char:FindFirstChild("Head")
	if not (hrp and head) then
		return
	end
	local role, dead = getRole(plr)
	if dead and not State.ShowDead then
		return
	end
	local color = roleColor(role, dead)

	local holder = Instance.new("Folder")
	holder.Name = plr.Name
	holder.Parent = ESPFolder

	local hl = Instance.new("Highlight")
	hl.Adornee = char
	hl.FillColor = color
	hl.OutlineColor = color
	hl.FillTransparency = 0.65
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Parent = holder

	local bb = Instance.new("BillboardGui")
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(170, 40)
	bb.StudsOffset = Vector3.new(0, 2.5, 0)
	bb.AlwaysOnTop = true
	bb.Parent = holder

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.TextStrokeTransparency = 0.4
	label.TextColor3 = color
	label.Text = string.format("%s\n[%s]%s", plr.Name, role, dead and " DEAD" or "")
	label.Parent = bb
end

local function clearGunESP()
	local f = ESPFolder:FindFirstChild("__GUN")
	if f then
		f:Destroy()
	end
end

local function refreshGunESP()
	clearGunESP()
	if not State.GunESP then
		return
	end
	local gun = findGunDrop()
	if not gun then
		return
	end

	local holder = Instance.new("Folder")
	holder.Name = "__GUN"
	holder.Parent = ESPFolder

	local hl = Instance.new("Highlight")
	hl.Adornee = gun
	hl.FillColor = Colors.Gun
	hl.OutlineColor = Colors.Gun
	hl.FillTransparency = 0.35
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Parent = holder

	local bb = Instance.new("BillboardGui")
	bb.Adornee = gun
	bb.Size = UDim2.fromOffset(150, 40)
	bb.StudsOffset = Vector3.new(0, 2.5, 0)
	bb.AlwaysOnTop = true
	bb.Parent = holder

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 15
	label.TextStrokeTransparency = 0.3
	label.TextColor3 = Colors.Gun
	label.Text = "GUN DROP"
	label.Parent = bb
end

local function refreshAllESP()
	for _, plr in ipairs(Players:GetPlayers()) do
		createPlayerESP(plr)
	end
	refreshGunESP()
end

----------------------------------------------------------------
-- Tracers
----------------------------------------------------------------
local tracerLines = {}
local function clearTracers()
	for _, line in pairs(tracerLines) do
		pcall(function()
			line:Remove()
		end)
	end
	table.clear(tracerLines)
end

local function updateTracers()
	if not State.Tracers or typeof(Drawing) ~= "table" then
		clearTracers()
		return
	end
	local cam = workspace.CurrentCamera
	local my = getHRP(LP)
	if not (cam and my) then
		return
	end
	local seen = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == LP then
			continue
		end
		local role, dead = getRole(plr)
		if dead and not State.ShowDead then
			continue
		end
		local hrp = getHRP(plr)
		if not hrp then
			continue
		end
		seen[plr.Name] = true
		local line = tracerLines[plr.Name]
		if not line then
			line = Drawing.new("Line")
			line.Thickness = 1.5
			line.Transparency = 1
			tracerLines[plr.Name] = line
		end
		local a = cam:WorldToViewportPoint(my.Position)
		local b = cam:WorldToViewportPoint(hrp.Position)
		line.From = Vector2.new(a.X, a.Y)
		line.To = Vector2.new(b.X, b.Y)
		line.Color = roleColor(role, dead)
		line.Visible = a.Z > 0 and b.Z > 0
	end
	for name, line in pairs(tracerLines) do
		if not seen[name] then
			pcall(function()
				line:Remove()
			end)
			tracerLines[name] = nil
		end
	end
end

----------------------------------------------------------------
-- Status helper
----------------------------------------------------------------
local StatusLabel
local function updateStatus()
	refreshPlayerData()
	local myRole, myDead = getRole(LP)
	local murderer = findByRole("Murderer")
	local sheriff = findByRole("Sheriff") or findByRole("Hero")
	local map = findMapModel()
	local gun = findGunDrop()
	local text = string.format(
		"You: %s%s | Murderer: %s | Sheriff: %s | Map: %s | Gun: %s",
		myRole,
		myDead and " (dead)" or "",
		murderer and murderer.Name or "?",
		sheriff and sheriff.Name or "?",
		map and map.Name or "lobby",
		gun and "DROPPED" or (hasGunAlready() and "YOU" or "-")
	)
	if StatusLabel then
		StatusLabel:Set(text)
	end
	refreshAllESP()
end

----------------------------------------------------------------
-- Tabs / UI
----------------------------------------------------------------
local Visuals = Window:CreateTab("Visuals", "eye")
local Combat = Window:CreateTab("Combat", "swords")
local Movement = Window:CreateTab("Movement", "gauge")
local Teleports = Window:CreateTab("Teleports", "map-pin")
local Info = Window:CreateTab("Info", "info")

Visuals:CreateSection("ESP")
Visuals:CreateToggle({
	Name = "Player ESP",
	CurrentValue = true,
	Flag = "ESP",
	Callback = function(v)
		State.ESP = v
		refreshAllESP()
	end,
})
Visuals:CreateToggle({
	Name = "Gun ESP",
	CurrentValue = true,
	Flag = "GunESP",
	Callback = function(v)
		State.GunESP = v
		refreshGunESP()
	end,
})
Visuals:CreateToggle({
	Name = "Tracers",
	CurrentValue = false,
	Flag = "Tracers",
	Callback = function(v)
		State.Tracers = v
		if not v then
			clearTracers()
		end
	end,
})
Visuals:CreateToggle({
	Name = "Show Dead",
	CurrentValue = false,
	Flag = "ShowDead",
	Callback = function(v)
		State.ShowDead = v
		refreshAllESP()
	end,
})

Combat:CreateSection("Murderer")
Combat:CreateToggle({
	Name = "Knife Aura",
	CurrentValue = false,
	Flag = "KnifeAura",
	Callback = function(v)
		State.KnifeAura = v
	end,
})
Combat:CreateSlider({
	Name = "Aura Range",
	Range = { 8, 50 },
	Increment = 1,
	Suffix = "studs",
	CurrentValue = 18,
	Flag = "AuraRange",
	Callback = function(v)
		State.AuraRange = v
	end,
})

Combat:CreateSection("Gun")
Combat:CreateButton({
	Name = "Kill Murderer (remote shot)",
	Callback = function()
		local ok, msg = shootMurdererRemote(false)
		Rayfield:Notify({
			Title = "Remote Kill",
			Content = ok and ("Shot → " .. tostring(msg)) or tostring(msg),
			Duration = 2.5,
		})
	end,
})
Combat:CreateButton({
	Name = "Kill Murderer (spoof thru walls)",
	Callback = function()
		local ok, msg = shootMurdererRemote(true)
		Rayfield:Notify({
			Title = "Remote Kill (spoof)",
			Content = ok and ("Shot → " .. tostring(msg)) or tostring(msg),
			Duration = 2.5,
		})
	end,
})
Combat:CreateKeybind({
	Name = "Remote Kill Bind",
	CurrentKeybind = "R",
	HoldToInteract = false,
	Flag = "RemoteKillBind",
	Callback = function()
		local ok, msg = shootMurdererRemote(false)
		Rayfield:Notify({
			Title = "Remote Kill",
			Content = ok and ("Shot → " .. tostring(msg)) or tostring(msg),
			Duration = 2,
		})
	end,
})
Combat:CreateToggle({
	Name = "Auto Kill Murderer",
	CurrentValue = false,
	Flag = "AutoKillMurder",
	Callback = function(v)
		State.AutoKillMurder = v
		if not v then
			autoKillBusy = false
		end
		Rayfield:Notify({
			Title = "Auto Kill",
			Content = v and "1 shot → wait reload (~3s) → return on miss" or "OFF",
			Duration = 2.5,
		})
	end,
})
Combat:CreateToggle({
	Name = "Auto Kill: TP Behind",
	CurrentValue = true,
	Flag = "AutoKillTP",
	Callback = function(v)
		State.AutoKillTP = v
	end,
})
Combat:CreateSlider({
	Name = "Auto Kill Range",
	Range = { 50, 500 },
	Increment = 10,
	Suffix = "studs",
	CurrentValue = 400,
	Flag = "AutoKillRange",
	Callback = function(v)
		State.AutoKillRange = v
	end,
})
Combat:CreateSlider({
	Name = "Auto Kill Delay (reload)",
	Range = { 2, 5 },
	Increment = 0.1,
	Suffix = "s",
	CurrentValue = 3,
	Flag = "AutoKillDelay",
	Callback = function(v)
		State.AutoKillDelay = v
	end,
})
Combat:CreateSection("Fling")
Combat:CreateButton({
	Name = "Fling Murderer (return home)",
	Callback = function()
		local ok, msg = flingMurdererNow()
		Rayfield:Notify({
			Title = "Fling Murderer",
			Content = ok and ("Yeeting " .. tostring(msg) .. " → return") or tostring(msg),
			Duration = 2.5,
		})
	end,
})
Combat:CreateButton({
	Name = "Fling Sheriff / Hero (return home)",
	Callback = function()
		local ok, msg = flingSheriffNow()
		Rayfield:Notify({
			Title = "Fling Sheriff",
			Content = ok and ("Yeeting " .. tostring(msg) .. " → return") or tostring(msg),
			Duration = 2.5,
		})
	end,
})
Combat:CreateToggle({
	Name = "Silent Aim (Murderer)",
	CurrentValue = false,
	Flag = "SilentAim",
	Callback = function(v)
		State.SilentAim = v
		if not WeaponService then
			Rayfield:Notify({
				Title = "Silent Aim",
				Content = "WeaponService missing — rejoin?",
				Duration = 3,
			})
			return
		end
		Rayfield:Notify({
			Title = "Silent Aim",
			Content = v and "ON — aim redirects to Murderer" or "OFF",
			Duration = 2,
		})
	end,
})
Combat:CreateSlider({
	Name = "Silent Aim FOV",
	Range = { 40, 500 },
	Increment = 5,
	Suffix = "px",
	CurrentValue = 180,
	Flag = "SilentAimFOV",
	Callback = function(v)
		State.SilentAimFOV = v
	end,
})
Combat:CreateToggle({
	Name = "Silent Aim Wall Check",
	CurrentValue = false,
	Flag = "SilentAimVisible",
	Callback = function(v)
		State.SilentAimVisible = v
	end,
})
Combat:CreateToggle({
	Name = "Show FOV Circle",
	CurrentValue = false,
	Flag = "ShowFOV",
	Callback = function(v)
		State.ShowFOV = v
		if not v and fovCircle then
			fovCircle.Visible = false
		end
	end,
})
Combat:CreateToggle({
	Name = "Auto Grab Gun (remote)",
	CurrentValue = false,
	Flag = "AutoGrabGun",
	Callback = function(v)
		State.AutoGrabGun = v
		if v then
			local ok, msg = grabGunRemote()
			Rayfield:Notify({
				Title = "Auto Grab",
				Content = ok and ("OK: " .. tostring(msg)) or ("Wait: " .. tostring(msg)),
				Duration = 3,
			})
		end
	end,
})
Combat:CreateButton({
	Name = "Grab Gun Now (remote, no TP)",
	Callback = function()
		local ok, msg = grabGunRemote()
		Rayfield:Notify({
			Title = "Grab Gun",
			Content = ok and ("Grabbed\n" .. tostring(msg)) or tostring(msg),
			Duration = 3,
		})
		refreshGunESP()
	end,
})

----------------------------------------------------------------
Movement:CreateSection("Speed")
local SpeedHackToggle = Movement:CreateToggle({
	Name = "Speed Hack",
	CurrentValue = false,
	Flag = "SpeedHack",
	Callback = function(v)
		State.SpeedHack = v
		if not v then
			local hum = getHum(LP)
			if hum then
				hum.WalkSpeed = DefaultWalkSpeed
			end
		else
			Rayfield:Notify({
				Title = "Speed",
				Content = "Speed Hack ON (" .. tostring(State.SpeedValue) .. ")",
				Duration = 1.5,
			})
		end
	end,
})
Movement:CreateKeybind({
	Name = "Speed Hack Bind",
	CurrentKeybind = "V",
	HoldToInteract = false,
	Flag = "SpeedHackBind",
	Callback = function()
		local nextVal = not State.SpeedHack
		if SpeedHackToggle and SpeedHackToggle.Set then
			SpeedHackToggle:Set(nextVal)
		else
			State.SpeedHack = nextVal
			if not nextVal then
				local hum = getHum(LP)
				if hum then
					hum.WalkSpeed = DefaultWalkSpeed
				end
			end
		end
	end,
})
Movement:CreateSlider({
	Name = "WalkSpeed",
	Range = { 16, 120 },
	Increment = 1,
	Suffix = "",
	CurrentValue = 32,
	Flag = "SpeedValue",
	Callback = function(v)
		State.SpeedValue = v
	end,
})

Movement:CreateSection("Fly (CFrame)")
local FlyToggle = Movement:CreateToggle({
	Name = "Fly",
	CurrentValue = false,
	Flag = "Fly",
	Callback = function(v)
		State.Fly = v
		if not v then
			stopFly()
			Rayfield:Notify({
				Title = "Fly",
				Content = "Fly OFF",
				Duration = 1.5,
			})
		else
			Rayfield:Notify({
				Title = "Fly",
				Content = "WASD + Space/Ctrl · CFrame fly",
				Duration = 2,
			})
		end
	end,
})
Movement:CreateKeybind({
	Name = "Fly Bind",
	CurrentKeybind = "F",
	HoldToInteract = false,
	Flag = "FlyBind",
	Callback = function()
		local nextVal = not State.Fly
		if FlyToggle and FlyToggle.Set then
			FlyToggle:Set(nextVal)
		else
			State.Fly = nextVal
			if not nextVal then
				stopFly()
			end
		end
	end,
})
Movement:CreateSlider({
	Name = "Fly Speed",
	Range = { 20, 200 },
	Increment = 5,
	Suffix = "",
	CurrentValue = 60,
	Flag = "FlySpeed",
	Callback = function(v)
		State.FlySpeed = v
	end,
})

Movement:CreateSection("Other")
Movement:CreateToggle({
	Name = "Noclip",
	CurrentValue = false,
	Flag = "Noclip",
	Callback = function(v)
		State.Noclip = v
		if not v then
			noclipTick() -- restores
		end
	end,
})
Movement:CreateToggle({
	Name = "Infinite Jump",
	CurrentValue = false,
	Flag = "InfJump",
	Callback = function(v)
		State.InfJump = v
	end,
})

Teleports:CreateSection("World")
Teleports:CreateButton({
	Name = "TP Lobby",
	Callback = function()
		if teleportTo(getLobbyCF()) then
			Rayfield:Notify({ Title = "TP", Content = "Lobby", Duration = 2 })
		else
			Rayfield:Notify({ Title = "TP", Content = "Lobby not found", Duration = 2 })
		end
	end,
})
Teleports:CreateButton({
	Name = "TP Map",
	Callback = function()
		local cf, name = getMapCF()
		if teleportTo(cf) then
			Rayfield:Notify({ Title = "TP", Content = "Map: " .. tostring(name), Duration = 2 })
		else
			Rayfield:Notify({ Title = "TP", Content = "Map not loaded", Duration = 2 })
		end
	end,
})
Teleports:CreateButton({
	Name = "TP Gun Drop",
	Callback = function()
		local gun = findGunDrop()
		local my = getHRP(LP)
		if gun and my then
			my.CFrame = gun.CFrame + Vector3.new(0, 3, 0)
			Rayfield:Notify({ Title = "TP", Content = gun:GetFullName(), Duration = 2 })
		else
			Rayfield:Notify({ Title = "TP", Content = "GunDrop missing", Duration = 2 })
		end
	end,
})

Teleports:CreateSection("Players")
Teleports:CreateButton({
	Name = "TP Murderer",
	Callback = function()
		local plr = findByRole("Murderer")
		if plr and teleportToPlayer(plr) then
			Rayfield:Notify({ Title = "TP", Content = "Murderer: " .. plr.Name, Duration = 2 })
		else
			Rayfield:Notify({ Title = "TP", Content = "Murderer not found", Duration = 2 })
		end
	end,
})
Teleports:CreateButton({
	Name = "TP Sheriff / Hero",
	Callback = function()
		local plr = findByRole("Sheriff") or findByRole("Hero")
		if plr and teleportToPlayer(plr) then
			Rayfield:Notify({ Title = "TP", Content = plr.Name, Duration = 2 })
		else
			Rayfield:Notify({ Title = "TP", Content = "Sheriff/Hero not found", Duration = 2 })
		end
	end,
})

Info:CreateSection("Round")
StatusLabel = Info:CreateLabel("Loading...", "info", Color3.fromRGB(200, 200, 210), false)
Info:CreateButton({
	Name = "Refresh Roles / Gun",
	Callback = function()
		updateStatus()
		Rayfield:Notify({ Title = "Refreshed", Content = "Roles + Gun ESP updated", Duration = 2 })
	end,
})
Info:CreateButton({
	Name = "Unload Hub",
	Callback = function()
		if getgenv().MM2HubUnload then
			getgenv().MM2HubUnload()
		end
	end,
})
Info:CreateParagraph({
	Title = "Notes",
	Content = "GunDrop is a Part inside the map (e.g. Mansion2.GunDrop), not Workspace root.\nAuto Grab uses firetouchinterest — no teleport.\nToggle UI: K",
})

----------------------------------------------------------------
-- Hooks
----------------------------------------------------------------
refreshPlayerData()

connect(PlayerDataChanged.OnClientEvent, function(data)
	if type(data) == "table" then
		State.PlayerData = data
	end
	updateStatus()
end)

local function hookPlayer(plr)
	connect(plr.CharacterAdded, function()
		task.wait(0.35)
		createPlayerESP(plr)
	end)
end
for _, plr in ipairs(Players:GetPlayers()) do
	hookPlayer(plr)
end
connect(Players.PlayerAdded, hookPlayer)
connect(Players.PlayerRemoving, clearPlayerESP)

-- Watch whole workspace tree for GunDrop (maps load/unload)
connect(workspace.DescendantAdded, function(inst)
	if inst.Name == "GunDrop" and inst:IsA("BasePart") then
		task.defer(function()
			refreshGunESP()
			if State.AutoGrabGun then
				local ok = select(1, grabGunRemote())
				if ok then
					Rayfield:Notify({
						Title = "Auto Grab",
						Content = "GunDrop appeared — grabbed",
						Duration = 2.5,
					})
				end
			end
		end)
	end
end)
connect(workspace.DescendantRemoving, function(inst)
	if inst.Name == "GunDrop" then
		task.defer(clearGunESP)
	end
end)

connect(RunService.Heartbeat, function(dt)
	knifeAuraTick()
	autoGrabTick()
	autoKillMurderTick()
	speedHackTick()
	noclipTick()
	flyTick(dt)
end)
connect(RunService.RenderStepped, function()
	updateTracers()
	updateFOVCircle()
end)

-- reset movement on respawn
connect(LP.CharacterAdded, function(char)
	task.wait(0.3)
	table.clear(clipParts)
	if State.Fly then
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.PlatformStand = true
		end
	end
end)

task.spawn(function()
	while ESPFolder.Parent do
		updateStatus()
		task.wait(1.25)
	end
end)

getgenv().MM2HubUnload = function()
	State.Fly = false
	State.Noclip = false
	State.SpeedHack = false
	State.InfJump = false
	State.FlingBusy = false
	State.AutoKillMurder = false
	autoKillBusy = false
	stopFly()
	stopFlingForce()
	noclipTick()
	local hum = getHum(LP)
	if hum then
		hum.WalkSpeed = DefaultWalkSpeed
	end
	for _, c in ipairs(Connections) do
		pcall(function()
			c:Disconnect()
		end)
	end
	table.clear(Connections)
	clearTracers()
	if fovCircle then
		pcall(function()
			fovCircle:Remove()
		end)
		fovCircle = nil
	end
	-- restore WeaponService if we hooked it
	pcall(function()
		if WeaponService and getgenv().__MM2SilentAimOld then
			WeaponService.GetMouseTargetCFrame = getgenv().__MM2SilentAimOld.mouse
			WeaponService.GetTargetPosition = getgenv().__MM2SilentAimOld.target
		end
		getgenv().__MM2SilentAimHooked = nil
		getgenv().__MM2SilentAimOld = nil
	end)
	pcall(function()
		ESPFolder:Destroy()
	end)
	pcall(function()
		Rayfield:Destroy()
	end)
	getgenv().MM2HubUnload = nil
end

updateStatus()
Rayfield:Notify({
	Title = "cursoraimm2",
	Content = "Loaded · GunDrop search fixed · Press K to toggle UI",
	Duration = 5,
})

-- Animasi memancing & tarikan ikan:
-- 1) Bayangan ikan berenang mengelilingi pelampung saat menunggu umpan (wait) dan menyambar saat (bite).
-- 2) Ikan yang sedang dipancing (LX_FishView) menggelepar hidup di air dan melompat melengkung indah saat (land),
--    bukan menukik vertikal kaku.
-- 3) Efek cipratan air ringan saat ikan menyambar & tertangkap.
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

-- ===== 1. Efek cipratan air =====
local function spawnSplash(pos: Vector3, scale: number, tint: Color3?)
	local att = Instance.new("Attachment")
	att.WorldPosition = pos
	att.Parent = workspace.Terrain

	local p = Instance.new("ParticleEmitter")
	p.Color = ColorSequence.new(tint or Color3.fromRGB(215, 242, 255))
	p.LightEmission = 0.2
	p.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35 * scale),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	p.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	p.Lifetime = NumberRange.new(0.4, 0.75)
	p.Speed = NumberRange.new(8 * scale, 16 * scale)
	p.SpreadAngle = Vector2.new(45, 45)
	p.Acceleration = Vector3.new(0, -36, 0)
	p.EmissionDirection = Enum.NormalId.Top
	p.Enabled = false
	p.Parent = att
	p:Emit(math.clamp(math.floor(14 * scale), 8, 28))
	Debris:AddItem(att, 1.2)
end

-- ===== 2. Bayangan ikan berenang di sekitar pelampung saat wait -> bite =====
local shadowModel: Model? = nil
local shadowConn: RBXScriptConnection? = nil

local function destroyShadow()
	if shadowConn then
		shadowConn:Disconnect()
		shadowConn = nil
	end
	if shadowModel then
		shadowModel:Destroy()
		shadowModel = nil
	end
end

local function makeShadowModel(): Model
	local m = Instance.new("Model")
	m.Name = "AnimasiBayanganIkan"
	local col = Color3.fromRGB(10, 26, 38)

	local body = Instance.new("Part")
	body.Name = "Root"
	body.Size = Vector3.new(0.65, 0.45, 2.2)
	body.Color = col
	body.Material = Enum.Material.SmoothPlastic
	body.Transparency = 0.35
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.CastShadow = false
	local bm = Instance.new("SpecialMesh")
	bm.MeshType = Enum.MeshType.Sphere
	bm.Parent = body
	body.Parent = m
	m.PrimaryPart = body

	local tail = Instance.new("Part")
	tail.Name = "Tail"
	tail.Size = Vector3.new(0.14, 0.65, 0.9)
	tail.Color = col
	tail.Material = Enum.Material.SmoothPlastic
	tail.Transparency = 0.4
	tail.Anchored = true
	tail.CanCollide = false
	tail.CanQuery = false
	tail.CanTouch = false
	tail.CastShadow = false
	local tm = Instance.new("SpecialMesh")
	tm.MeshType = Enum.MeshType.Sphere
	tm.Parent = tail
	tail.Parent = m

	m.Parent = workspace
	return m
end

local function startShadow(spot: Vector3)
	destroyShadow()
	if workspace:FindFirstChild("LX_FishShadow") then
		return
	end
	local m = makeShadowModel()
	shadowModel = m
	local t0 = os.clock()
	local radius = 8.0
	local angle = math.random() * math.pi * 2
	local side = if math.random() < 0.5 then 1 else -1
	local striking = false

	shadowConn = RunService.RenderStepped:Connect(function(dt)
		if not m.Parent then
			destroyShadow()
			return
		end
		local elapsed = os.clock() - t0
		local char = player.Character
		local state = char and char:GetAttribute("LX_FishState")
		if state == "bite" then
			striking = true
		elseif state ~= "wait" and state ~= "bite" then
			destroyShadow()
			return
		end

		if striking then
			radius = math.max(radius - dt * 18, 0.2)
		else
			local targetR = 2.6 + math.sin(elapsed * 0.9) * 1.4
			radius += (targetR - radius) * math.min(1, dt * 1.6)
		end

		local speed = if striking then 2.6 else 1.25
		angle += side * speed * dt
		local depth = if striking and radius < 1.2 then -0.2 else -0.85
		local pos = spot + Vector3.new(math.cos(angle) * radius, depth, math.sin(angle) * radius)
		local tangent = Vector3.new(-math.sin(angle) * side, 0, math.cos(angle) * side)
		local dir = if striking then (spot - pos) else tangent
		if dir.Magnitude < 0.05 then dir = tangent end

		local sway = math.sin(elapsed * 11) * math.rad(14)
		local bodyCf = CFrame.lookAt(pos, pos + Vector3.new(dir.X, 0, dir.Z)) * CFrame.Angles(0, sway * 0.35, 0)
		if m.PrimaryPart then
			m.PrimaryPart.CFrame = bodyCf
		end
		local tail = m:FindFirstChild("Tail")
		if tail and tail:IsA("BasePart") then
			tail.CFrame = bodyCf * CFrame.new(0, 0, 1.35) * CFrame.Angles(0, -sway * 1.4, 0)
		end
	end)
end

-- ===== 3. Memperhalus animasi ikan yang ditarik di LX_FishView (khususnya Monster) =====
local hookedViews: { [Model]: { startAt: number, lastSplash: number } } = {}

local function watchFishView(inst: Instance)
	if not inst:IsA("Model") then return end
	if hookedViews[inst] then return end
	hookedViews[inst] = { startAt = os.clock(), lastSplash = 0 }
	inst.AncestryChanged:Connect(function(_, parent)
		if not parent then hookedViews[inst] = nil end
	end)
end

for _, m in CollectionService:GetTagged("LX_FishView") do
	watchFishView(m)
end
CollectionService:GetInstanceAddedSignal("LX_FishView"):Connect(watchFishView)

RunService:BindToRenderStep("LX_MonsterFishingAnim", Enum.RenderPriority.Last.Value, function()
	local now = os.clock()
	local char = player.Character
	local state = char and char:GetAttribute("LX_FishState")
	local rootPart = char and char:FindFirstChild("HumanoidRootPart")
	for model, info in hookedViews do
		if not model.Parent then
			hookedViews[model] = nil
			continue
		end
		local isPlainMonster = model:GetAttribute("_FacingNegZ") == true or string.sub(model.Name, 1, 5) == "Fish_"
		if not isPlainMonster then
			continue
		end
		local pivot = model:GetPivot()
		local toPlayer = if rootPart and rootPart:IsA("BasePart")
			then Vector3.new(rootPart.Position.X - pivot.Position.X, 0, rootPart.Position.Z - pivot.Position.Z)
			else Vector3.new(0, 0, -1)
		if toPlayer.Magnitude < 0.05 then
			toPlayer = Vector3.new(0, 0, -1)
		else
			toPlayer = toPlayer.Unit
		end

		local t = now - info.startAt
		if state == "fight" then
			local swimRoll = math.sin(t * 10) * math.rad(12)
			local swimYaw = math.sin(t * 12) * math.rad(24)
			local bobY = math.max(0, math.sin(t * 5.2)) * 0.45
			local pos = pivot.Position + Vector3.new(0, bobY, 0)
			local flat = CFrame.lookAt(pos, pos + toPlayer)
			model:PivotTo(flat * CFrame.Angles(0, swimYaw, swimRoll))
			if now - info.lastSplash > 0.45 then
				info.lastSplash = now
				spawnSplash(pivot.Position, 0.75)
			end
		elseif state == "land" then
			local flop = math.sin(t * 15) * math.rad(18)
			local flat = CFrame.lookAt(pivot.Position, pivot.Position + toPlayer + Vector3.new(0, 0.25, 0))
			model:PivotTo(flat * CFrame.Angles(math.rad(14), flop, math.sin(t * 11) * math.rad(12)))
		end
	end
end)

-- ===== 4. Pantau status memancing karakter lokal =====
local function bindCharacter(character: Model)
	local lastState = ""
	local function onStateChanged()
		local st = tostring(character:GetAttribute("LX_FishState") or "")
		if st == lastState then return end
		lastState = st
		local spot = character:GetAttribute("LX_FishSpot")
		if st == "wait" and typeof(spot) == "Vector3" then
			spawnSplash(spot, 0.85)
			startShadow(spot)
		elseif st == "bite" and typeof(spot) == "Vector3" then
			spawnSplash(spot, 1.35, Color3.fromRGB(255, 245, 210))
		elseif st == "land" then
			destroyShadow()
			local root = character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				spawnSplash(root.Position + root.CFrame.LookVector * 3 + Vector3.new(0, 1.5, 0), 1.1)
			end
		elseif st == "" then
			destroyShadow()
		end
	end
	character:GetAttributeChangedSignal("LX_FishState"):Connect(onStateChanged)
	character.AncestryChanged:Connect(function(_, parent)
		if not parent then destroyShadow() end
	end)
end

player.CharacterAdded:Connect(bindCharacter)
if player.Character then bindCharacter(player.Character) end

-- Animasi memegang ikan untuk R15 dan R6 + orientasi horizontal akurat & goyangan hidup.
-- Ikan kecil (<2.8 stud): satu tangan kanan. Sedang (2.8-6 stud): dua tangan di depan. Besar (>=6 stud): dua tangan di atas kepala.
if _G.__LXAnimasiIkanLoaded then
	return
end
_G.__LXAnimasiIkanLoaded = true

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local JOINT_NAMES = {
	"Waist",
	"RightShoulder", "RightElbow", "LeftShoulder", "LeftElbow",
	"Right Shoulder", "Left Shoulder",
}

type State = {
	motors: { [string]: any },
	written: { [any]: CFrame },
	weight: number,
	mode: string,
	isR6: boolean,
}

local states: { [Model]: State } = {}

local function getFishMode(character: Model): string
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("IkanId") ~= nil then
			local kat = child:GetAttribute("UkuranKategori")
			if kat == "Besar" or kat == "Sedang" or kat == "Kecil" then
				return kat
			end
			if child:GetAttribute("PeganganDuaTangan") == true then
				return "Besar"
			end
			return "Kecil"
		end
	end
	return "none"
end

local function equippedFish(character: Model): Tool?
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute("IkanId") ~= nil then
			return child
		end
	end
	return nil
end

local fishInfo: { [Tool]: any } = {}

local function measureFish(tool: Tool)
	local model: Model? = nil
	for _, c in tool:GetChildren() do
		if c:IsA("Model") then model = c; break end
	end
	local handle = tool:FindFirstChild("Handle")
	if not (model and handle) then return nil end

	local upgradedNow = model:GetAttribute("_MeshUpgraded") == true or model:FindFirstChild("DetailGLB") ~= nil
	local cached = fishInfo[tool]
	if cached and cached.upgraded == upgradedNow and cached.motor and cached.motor.Parent then
		return cached
	end

	local root = model.PrimaryPart
	if not root or not root:IsA("BasePart") then
		root = model:FindFirstChildWhichIsA("BasePart", true)
	end
	local motor = handle:FindFirstChild("FishHold")
	if not (root and motor and motor:IsA("Motor6D")) then return nil end

	local pivot = root.CFrame
	local inv = pivot:Inverse()
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	local ada = false
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= root then
			ada = true
			local h = d.Size / 2
			for _, sx in { -1, 1 } do
				for _, sy in { -1, 1 } do
					for _, sz in { -1, 1 } do
						local pt = inv:PointToWorldSpace((d.CFrame * CFrame.new(h.X * sx, h.Y * sy, h.Z * sz)).Position)
						lo = Vector3.new(math.min(lo.X, pt.X), math.min(lo.Y, pt.Y), math.min(lo.Z, pt.Z))
						hi = Vector3.new(math.max(hi.X, pt.X), math.max(hi.Y, pt.Y), math.max(hi.Z, pt.Z))
					end
				end
			end
		end
	end
	if not ada then
		local h = root.Size / 2
		lo, hi = -h, h
	end
	local ext = hi - lo
	local center = (lo + hi) / 2

	-- Tentukan sumbu panjang & atas yang pasti tegak (punggung selalu +Y, bukan miring menyamping):
	-- Monster GLB selalu memanjang di +X (kepala) dan punggung +Y.
	local isMonster = tool:GetAttribute("IsMonsterFish") == true or string.sub(model.Name, 1, 5) == "Fish_"
	local lengthAxis, upAxis, panjang, tinggi
	if isMonster then
		lengthAxis = Vector3.new(1, 0, 0)
		upAxis = Vector3.new(0, 1, 0)
		panjang, tinggi = ext.X, ext.Y
	else
		upAxis = Vector3.new(0, 1, 0)
		if ext.X >= ext.Z then
			lengthAxis = Vector3.new(1, 0, 0)
			panjang = ext.X
		else
			lengthAxis = Vector3.new(0, 0, -1)
			panjang = ext.Z
		end
		tinggi = ext.Y
	end

	local info = {
		model = model, root = root, handle = handle, motor = motor,
		upgraded = upgradedNow,
		panjang = panjang, tinggi = tinggi,
		lengthAxis = lengthAxis, upAxis = upAxis,
		centerOffset = center,
	}
	fishInfo[tool] = info
	tool.AncestryChanged:Connect(function(_, parent)
		if not parent then fishInfo[tool] = nil end
	end)
	return info
end

local function orientFish(character: Model, st: State, t: number)
	local tool = equippedFish(character)
	if not tool then return end
	local info = measureFish(tool)
	if not info then return end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then return end

	local rv = root.CFrame.RightVector
	local right = Vector3.new(rv.X, 0, rv.Z)
	if right.Magnitude < 1e-3 then right = Vector3.new(1, 0, 0) end
	right = right.Unit
	local up = Vector3.new(0, 1, 0)
	local back = right:Cross(up)
	local forward = -back

	local function grip(handName: string, armName: string): Vector3?
		local h = character:FindFirstChild(handName)
		if h and h:IsA("BasePart") then return h.Position end
		local a = character:FindFirstChild(armName)
		if a and a:IsA("BasePart") then return (a.CFrame * CFrame.new(0, -1, 0)).Position end
		return nil
	end
	local rGrip = grip("RightHand", "Right Arm")
	local lGrip = grip("LeftHand", "Left Arm")

	local center: Vector3
	if st.mode == "Kecil" then
		if not rGrip then return end
		center = rGrip + up * (info.tinggi * 0.42 + 0.08) + forward * 0.16 + right * (info.panjang * 0.12)
	elseif st.mode == "Sedang" then
		if rGrip and lGrip then
			center = (rGrip + lGrip) / 2 + up * (info.tinggi * 0.45 + 0.1) + forward * 0.32
		elseif rGrip then
			center = rGrip + up * (info.tinggi * 0.45 + 0.1) + forward * 0.32
		else
			return
		end
	else
		if rGrip and lGrip then
			center = (rGrip + lGrip) / 2 + up * (info.tinggi * 0.48 + 0.12) + forward * 0.25
		elseif rGrip then
			center = rGrip + up * (info.tinggi * 0.48 + 0.12) + forward * 0.25
		else
			return
		end
	end

	local L, U = info.lengthAxis, info.upAxis
	local T = L:Cross(U)
	local function img(v: Vector3): Vector3
		return right * v:Dot(L) + up * v:Dot(U) + back * v:Dot(T)
	end
	local rot = CFrame.fromMatrix(Vector3.zero,
		img(Vector3.new(1, 0, 0)), img(Vector3.new(0, 1, 0)), img(Vector3.new(0, 0, 1)))
	local rootPos = center - rot:VectorToWorldSpace(info.centerOffset)
	local desiredRoot = CFrame.new(rootPos) * rot
	info.motor.C0 = info.handle.CFrame:ToObjectSpace(desiredRoot)

	-- Gerakan hidup lembut: ikan menggelepar/bergoyang ringan di tangan saat dipegang
	local wiggleYaw = math.sin(t * 4.2) * math.rad(if st.mode == "Besar" then 3.5 else 6.0)
	local wiggleRoll = math.sin(t * 2.9) * math.rad(2.2)
	info.motor.Transform = CFrame.Angles(wiggleRoll, wiggleYaw, 0)
end

local function trackCharacter(character: Model)
	if states[character] then return end
	local motors: { [string]: any } = {}
	for _, d in character:GetDescendants() do
		if table.find(JOINT_NAMES, d.Name) and (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) then
			motors[d.Name] = d
		end
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	local isR6 = (hum and hum.RigType == Enum.HumanoidRigType.R6)
		or (character:FindFirstChild("Torso") ~= nil and character:FindFirstChild("UpperTorso") == nil)

	local st: State = {
		motors = motors, written = {}, weight = 0,
		mode = getFishMode(character), isR6 = isR6,
	}
	states[character] = st

	local function refreshMode()
		if states[character] then states[character].mode = getFishMode(character) end
	end
	character.ChildAdded:Connect(function(c) if c:IsA("Tool") then refreshMode() end end)
	character.ChildRemoved:Connect(function(c) if c:IsA("Tool") then refreshMode() end end)
	character.DescendantAdded:Connect(function(d)
		if table.find(JOINT_NAMES, d.Name) and (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) then
			st.motors[d.Name] = d
		end
	end)
	character.AncestryChanged:Connect(function(_, parent)
		if not parent then states[character] = nil end
	end)
end

local function watchPlayer(p: Player)
	p.CharacterAdded:Connect(trackCharacter)
	if p.Character then trackCharacter(p.Character) end
end

Players.PlayerAdded:Connect(watchPlayer)
for _, p in Players:GetPlayers() do watchPlayer(p) end

local function applyPose(st: State, targets: { [string]: CFrame }, alpha: number)
	local touched: { [any]: boolean } = {}
	for jointName, targetCf in targets do
		local motor = st.motors[jointName]
		if motor and motor.Parent then
			touched[motor] = true
			local base = motor.Transform
			if st.written[motor] == base then base = CFrame.identity end
			local result = base:Lerp(targetCf, alpha)
			motor.Transform = result
			st.written[motor] = result
		end
	end
	for motor, last in st.written do
		if not touched[motor] then
			st.written[motor] = nil
			if motor.Transform == last then motor.Transform = CFrame.identity end
		end
	end
end

RunService.PreSimulation:Connect(function(dt: number)
	local t = os.clock()
	for character, st in states do
		if not character.Parent then states[character] = nil; continue end
		local targetWeight = if st.mode ~= "none" then 1 else 0
		local step = dt / 0.2
		if st.weight < targetWeight then
			st.weight = math.min(st.weight + step, targetWeight)
		elseif st.weight > targetWeight then
			st.weight = math.max(st.weight - step, targetWeight)
		end
		if st.weight <= 0.001 then
			for motor, last in st.written do
				st.written[motor] = nil
				if motor.Transform == last then motor.Transform = CFrame.identity end
			end
			continue
		end
		local k = st.weight * st.weight * (3 - 2 * st.weight)
		local targets: { [string]: CFrame } = {}
		if st.mode == "Besar" then
			local sway = math.sin(t * 2.2) * math.rad(3.0)
			local tilt = math.cos(t * 1.4) * math.rad(1.8)
			if st.isR6 then
				targets["Right Shoulder"] = CFrame.Angles(math.rad(-18), tilt, math.rad(164) + sway)
				targets["Left Shoulder"] = CFrame.Angles(math.rad(-18), -tilt, math.rad(-164) - sway)
			else
				targets["Waist"] = CFrame.Angles(math.rad(-6) + sway * 0.4, 0, tilt * 0.5)
				targets["RightShoulder"] = CFrame.Angles(math.rad(164) + sway, 0, math.rad(-18) + tilt)
				targets["RightElbow"] = CFrame.Angles(math.rad(20), 0, math.rad(-8))
				targets["LeftShoulder"] = CFrame.Angles(math.rad(164) + sway, 0, math.rad(18) + tilt)
				targets["LeftElbow"] = CFrame.Angles(math.rad(20), 0, math.rad(8))
			end
		elseif st.mode == "Sedang" then
			local bob = math.sin(t * 2.8) * math.rad(2.5)
			if st.isR6 then
				targets["Right Shoulder"] = CFrame.Angles(math.rad(-12), math.rad(10), math.rad(72) + bob)
				targets["Left Shoulder"] = CFrame.Angles(math.rad(-12), math.rad(-10), math.rad(-72) - bob)
			else
				targets["RightShoulder"] = CFrame.Angles(math.rad(68) + bob, 0, math.rad(-12))
				targets["RightElbow"] = CFrame.Angles(math.rad(32), 0, math.rad(12))
				targets["LeftShoulder"] = CFrame.Angles(math.rad(68) + bob, 0, math.rad(12))
				targets["LeftElbow"] = CFrame.Angles(math.rad(32), 0, math.rad(-12))
			end
		else
			local bob = math.sin(t * 3.2) * math.rad(3.0)
			if st.isR6 then
				targets["Right Shoulder"] = CFrame.Angles(0, 0, math.rad(56) + bob)
			else
				targets["RightShoulder"] = CFrame.Angles(math.rad(54) + bob, 0, math.rad(-4))
				targets["RightElbow"] = CFrame.Angles(math.rad(28), 0, 0)
			end
		end
		applyPose(st, targets, k)
		orientFish(character, st, t)
	end
end)

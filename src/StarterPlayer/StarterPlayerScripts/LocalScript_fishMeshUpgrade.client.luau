-- Ikan Monsters dari server berupa rakitan Part (replikasi aman) atau model FishAssets di map.
-- Di sini tiap klien membuat mesh asli GLB (FishMeshBuilder, EditableMesh) lalu menempelkannya di ikan itu
-- dan membuang rakitan Part sementara (hanya lokal).
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

local okB, Builder = pcall(function()
	return require(RS:WaitForChild("FishMeshBuilder", 15))
end)
if not okB then
	warn("[fishMeshUpgrade] FishMeshBuilder gagal dimuat: " .. tostring(Builder))
	return
end

local TAG = "FishMeshModel"
local sudah = setmetatable({}, { __mode = "k" })
local sedang = setmetatable({}, { __mode = "k" })
local meshDataFolder = RS:FindFirstChild("FishMeshData")

local function hasValidRobloxMesh(model: Model): boolean
	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") then
			local ok, id = pcall(function() return d.MeshId end)
			if ok and type(id) == "string" and (id:match("^rbxassetid://%d") or id:match("^https?://") or id:match("^rbxasset://")) then
				return true
			end
		end
	end
	return false
end

local function inferFishId(model: Model): string?
	local attr = model:GetAttribute("FishMeshId")
	if type(attr) == "string" and attr ~= "" then
		return attr
	end
	local strVal = model:FindFirstChild("_FishMeshId")
	if strVal and strVal:IsA("StringValue") and strVal.Value ~= "" then
		return strVal.Value
	end
	if string.sub(model.Name, 1, 5) == "Fish_" then
		local candidate = string.sub(model.Name, 6)
		if not meshDataFolder then
			meshDataFolder = RS:FindFirstChild("FishMeshData")
		end
		if meshDataFolder and meshDataFolder:FindFirstChild("Fish_" .. candidate) then
			return candidate
		end
	end
	return nil
end

local function upgrade(model: Model)
	if sudah[model] or sedang[model] or not model:IsDescendantOf(workspace) then
		return
	end
	if model:FindFirstChild("DetailGLB") or hasValidRobloxMesh(model) then
		sudah[model] = true
		return
	end
	local id = inferFishId(model)
	if not id then
		return
	end

	sedang[model] = true
	local okRun, errRun = pcall(function()
		local root = model:FindFirstChild("Root") or model.PrimaryPart or model:WaitForChild("Root", 6)
		if not root or not root:IsA("BasePart") then
			return
		end
		local detail, mode = Builder.create(id)
		if not detail then
			return
		end
		if mode ~= "editable" or not model:IsDescendantOf(workspace) then
			detail:Destroy()
			return
		end

		local meshParts = {}
		for _, d in detail:GetChildren() do
			if d:IsA("BasePart") and d ~= detail.PrimaryPart then
				table.insert(meshParts, d)
			end
		end
		if #meshParts == 0 then
			detail:Destroy()
			return
		end

		local scaleFactor = math.max(root.Size.X / 0.2, 0.01)
		detail:ScaleTo(scaleFactor)
		detail:PivotTo(root.CFrame)

		local folder = Instance.new("Folder")
		folder.Name = "DetailGLB"
		local keepAnchored = root.Anchored and (model:FindFirstAncestorOfClass("Tool") == nil)
		for _, d in meshParts do
			d.Anchored = keepAnchored
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = not keepAnchored
			if not keepAnchored then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = root, d
				w.Parent = d
			end
			d.Parent = folder
		end
		detail:Destroy()

		-- Buang rakitan Part sementara di sisi klien setelah MeshPart GLB siap.
		for _, d in model:GetChildren() do
			if d:IsA("BasePart") and d ~= root then
				d:Destroy()
			end
		end
		folder.Parent = model
		sudah[model] = true
	end)
	sedang[model] = nil
	if not okRun then
		warn("[fishMeshUpgrade] Gagal upgrade " .. model:GetFullName() .. ": " .. tostring(errRun))
	end
end

local tracked = setmetatable({}, { __mode = "k" })
local function pantau(model: Instance)
	if not model:IsA("Model") then return end
	if tracked[model] then
		task.spawn(upgrade, model)
		return
	end
	tracked[model] = true
	task.spawn(upgrade, model)
	model.AncestryChanged:Connect(function()
		task.spawn(upgrade, model)
	end)
end

for _, m in CollectionService:GetTagged(TAG) do
	pantau(m)
end
CollectionService:GetInstanceAddedSignal(TAG):Connect(pantau)

-- Otomatis deteksi model Fish_* yang ditaruh langsung di Workspace/Map (mis. drag dari FishAssets)
for _, desc in workspace:GetDescendants() do
	if desc:IsA("Model") and inferFishId(desc) then
		pantau(desc)
	end
end
workspace.DescendantAdded:Connect(function(desc)
	if desc:IsA("Model") and inferFishId(desc) then
		pantau(desc)
	end
end)

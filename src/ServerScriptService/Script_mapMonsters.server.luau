-- Otomatis mengaktifkan mesh GLB asli untuk setiap model Fish_* yang ditaruh langsung di Workspace/Map.
-- Cara memanggil monster ke map pakai script:
--   local MonsterModels = require(game.ReplicatedStorage:WaitForChild("MonsterModels"))
--   MonsterModels.placeInMap("Void Leviathan", CFrame.new(0, 15, 0))

local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

local MonsterModels = require(RS:WaitForChild("MonsterModels"))

local function tagIfMonsterModel(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	local resolved = MonsterModels.resolveId(inst.Name)
	local strVal = inst:FindFirstChild("_FishMeshId")
	if strVal and strVal:IsA("StringValue") and strVal.Value ~= "" then
		resolved = MonsterModels.resolveId(strVal.Value) or strVal.Value
	end
	if not resolved then
		return
	end
	if inst:FindFirstChild("Root") and not inst:FindFirstChild("DetailGLB") then
		inst:SetAttribute("FishMeshId", resolved)
		CollectionService:AddTag(inst, "FishMeshModel")
	end
end

for _, desc in workspace:GetDescendants() do
	tagIfMonsterModel(desc)
end
workspace.DescendantAdded:Connect(tagIfMonsterModel)

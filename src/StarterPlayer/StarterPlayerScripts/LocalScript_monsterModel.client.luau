-- Supaya ikan Monsters punya model saat ditarik/ditampilkan: LX Fishing hanya mencari model di LX_Fishing/Fish,
-- jadi di sini Catalog.spawn dilengkapi dengan model dari MonsterModels (FishAssets atau FishMeshBuilder GLB).
-- Model bawaan LX_Fishing menghadap -Z, sedangkan model GLB menghadap +X, sehingga diputar +90° di sumbu Y
-- agar saat ditarik & tampil di CatchCard menghadap depan/samping dengan benar.
local RS = game:GetService("ReplicatedStorage")

local modul = RS:WaitForChild("MonsterModels", 15)
if not modul then
	warn("[monsterModel] ReplicatedStorage/MonsterModels tidak ditemukan (apakah file-nya salah letak?).")
	return
end
local okMM, MonsterModels = pcall(require, modul)
if not okMM then
	warn("[monsterModel] MonsterModels gagal dimuat: " .. tostring(MonsterModels))
	return
end
local Catalog = require(RS:WaitForChild("LX_Fishing"):WaitForChild("Internal"):WaitForChild("Catalog"))

local ROT_X_TO_NEGZ = CFrame.Angles(0, math.rad(90), 0)

local asli = Catalog.spawn
Catalog.spawn = function(name, mutation)
	local model = asli(name, mutation)
	if model then return model end
	local monster = MonsterModels.spawn(name)
	if monster then
		local pivot = monster:GetPivot()
		local targetPivot = CFrame.new(pivot.Position) * ROT_X_TO_NEGZ * pivot.Rotation
		for _, d in monster:GetDescendants() do
			if d:IsA("BasePart") then
				d.CFrame = pivot * ROT_X_TO_NEGZ * pivot:ToObjectSpace(d.CFrame)
			end
		end
		monster:SetAttribute("_FacingNegZ", true)
	end
	return monster
end

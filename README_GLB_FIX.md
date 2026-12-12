# Perbaikan Model Monster (100% GLB), Pegangan, Ukuran & Animasi Pancing

## Mengapa di HP masih terlihat bola-bola biru & kotak ungu?
Di Roblox **game live / HP**, API runtime `AssetService:CreateMeshPartAsync` (EditableMesh) **diblokir secara default** jika setting keamanan mati atau akun belum terverifikasi ID. Akibatnya klien jatuh ke model cadangan Part (`Badan*` / `Bagian*`).

Untuk tampilan **100% identik dengan `.glb` di HP & PC**:
1. **Opsi 1 (Tanpa Import ulang, butuh akun ID-verified):** Di Roblox Studio buka **Home → Game Settings → Security → Allow Mesh / Image APIs = ON**, lalu **Publish to Roblox**.
2. **Opsi 2 (Berjalan di semua akun & semua HP):** Import file `assets/FishGLB/Fish_*.glb` lewat **Import 3D** di Roblox Studio ke `ReplicatedStorage/FishAssets` (`Fish_ArmoredPuffer`, `Fish_CrystalPrismTrout`, dst.), lalu **Publish to Roblox**.

## Perbaikan Script yang Disertakan
- **`FishMeshBuilder.luau`**: Menggabungkan material menjadi 2–3 `MeshPart` ber-vertex-color per spesies + memanggang via `CreateDataModelContentAsync` agar memori HP sangat ringan; cadangan Part dibuat menyatu halus tanpa papan kotak datar.
- **`Script_lxFishing.server.luau` + `LXFishSize.luau`**: Menghapus ukuran paksa 14–20 stud, memakai skala akurat sesuai berat tangkapan, dan memasang `Motor6D("FishHold")` agar ikan dipegang horizontal.
- **`LocalScript_animasiIkan.client.luau` & `MonsterCarryPose.server.luau`**: Menjaga punggung ikan selalu di atas, orientasi melintang di depan tangan (Kecil/Sedang/Besar), dan menambahkan goyangan ikan hidup.
- **`LocalScript_animasiPancing.client.luau` & `LocalScript_monsterModel.client.luau`**: Menambahkan bayangan ikan berenang saat menunggu umpan, sambaran air saat `bite`, tarikan berenang hidup saat `fight`, dan lompatan melengkung alami saat `land`.
- **`LocalScript_tokoIkan.client.luau`**: Memperbaiki preview Buku Ikan agar tidak me-`:Clone()` `MeshPart` dinamis hasil `CreateMeshPartAsync`.

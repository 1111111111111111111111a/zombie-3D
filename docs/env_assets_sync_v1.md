# 环境树石美术资产同步说明（橡树 v9 / 松树 v7 / 石矿 v4）

## 入库文件
- 模型：`assets/models/env/`（12 个 GLB，Y-up、米单位、原点 `y≈0`、线性顶点色 + 精确平直法线）
  - 橡树：`env_tree_v9_green.glb` / `_amber` / `_halfdead` / `_dead` / `env_tree_stump_v9.glb`
  - 松树：`env_tree_pine_v7.glb` / `_halfdead_v7` / `_dead_v7`
  - 石头：`env_rock_ore_v4.glb`（标准矿）、`env_rock_veined_v4.glb`（伴生矿）、`env_rock_boulder_v4.glb`（孤石掩体，备用）、`env_rock_rubble_v4.glb`（碎石点缀，备用）
- 贴图：`assets/tex/rock_stone_albedo_v1.png`（512² 可平铺岩石细节调制图，GLB 内也内嵌了一份）
- Shader：`shaders/rock_surface.gdshader`（顶点色块面色阶 + 3D 噪声颗粒/风化/细裂隙 + 顶面积尘 + 细节贴图调制 + 视图空间伪凹凸）

## 脚本接入（`scripts/resource_node3d.gd`）
- 仅替换 `_build_tree()` / `_build_rock()` 的外观建模，碰撞体（树干 `r=0.34`、石头 `r=0.72`）、砍击/挖矿次数、掉落、刷新、进度条、特效与音效逻辑全部未动；`main.gd` 无需改动。
- 树：按 `seed_val` 派生的随机流选取——90% 健康（绿橡 / 琥珀橡 / 尖塔松）、6% 半枯、4% 枯树；实例容器绕 Y 随机转向。砍痕兼容（健康树干 `y≈1.24~1.5` 半径≈0.24）。树冠透光（`backlight`）避免俯视角背光面死黑；遮挡半透明 `set_opacity` 走 `StandardMaterial3D`（`_mats`）保持不变。树桩改用 `env_tree_stump_v9.glb`，原地缩进地面消失。
- 石：85% `ore`、15% `veined`（对应 `RARE_CHANCE=0.15`），材质使用 `rock_surface.gdshader`（叠加 `detail_tex`），裂纹沿用原 `y≈0.25~0.62` 位置。
- `_mats` 循环增加 `is StandardMaterial3D` 判断（避免 ShaderMaterial 强转报错），岩石进度条高度按模型微调。

## 验收截图（引擎 GL Compatibility 实拍）
- `docs/env_assets_sync_overview.png`：51° 俯视角树石组合与砍痕/进度条
- `docs/env_rock_closeup.png`：石矿近景（多斜面棱线、石英脉、累积裂纹）

## 注意（后续导出 GLB 必读）
- trimesh 4.x 的 `export('.glb')` 默认可能省略 `NORMAL`！GLB 无 `NORMAL` 时 Godot 4 导入后 `ARRAY_NORMAL` 为空，OpenGL 顶点法线槽会拿到上一个绘制对象残留的法线，造成同一模型随机全黑或背光面全黑。导出时务必传 `include_normals=True`，或导出后用脚本补精确平直法线。

# ✅ EndlessBlade（永劫之刃）· 全量开发打勾清单（Master TodoList）

> 严格对应 [`docs/PLAN.md`](docs/PLAN.md)，按里程碑逐项实现、逐项验证、逐项打勾（`- [x]`）。

---

## M0 · 仓库、环境与工程初始化
- [x] 创建本地独立仓库 `/Users/jinhuqi/Documents/GitHub/EndlessBlade`
- [x] 创建 GitHub 公开开源仓库 `TonyQJH/EndlessBlade`
- [x] 写入 `docs/PLAN.md`（100% 完整零缩水规划）与本 `TODO.md`
- [x] 写入 `README.md`、MIT + 非商业致敬 `LICENSE` 与 `.gitignore`
- [x] 在本机 Mac 安装 **Godot 4.8-stable** 并校验 `godot --version`（`4.8.stable.official.6b1d9928d`）
- [x] 初始化 `project.godot`（高清横屏 1920×1080、`Mobile` 渲染器、MSAA 4×、2048px 阴影、`canvas_items + expand` 适配、输入映射）
- [x] 搭建 `tests/run_tests.gd` 无头 CLI 自动化测试入口（`godot --headless --path . --script res://tests/run_tests.gd`）

---

## M1 · 100% 战斗与 RPG 纯逻辑内核（零渲染依赖，全单测覆盖）
- [x] `src/core/types.gd`：完整方向、元素（6 互克 + 吸血 + 全抗 Spectrum）、4 种命中态、5 装备槽、6 副词条枚举
- [x] `src/core/gesture_detector.gd`：8 向划屏识别 + 同轴双向 `±35°` 弹反判定 + 任意起始方向相对变形的 `Huge (200%)` / `Mega (250%)` / `Ultra (300%)` 三大连击链
- [x] `src/core/rune_recognizer.gd`：定向 `$1 Unistroke` 识别全部 8 系原版手绘符文（火 `O` / 冰 `┐` / 雷 `⚡` / 毒 `X` / 治愈 `U` / 护盾 `∩` / 光 `A` / 暗 `V`）
- [x] `src/core/combat_engine.gd`：
  - [x] 敌人三拍时序（`Windup` 白光/红光预警 → `Active` 判定窗 → `Recovery`）
  - [x] 4 种命中态精确结算（`Full 100%+元素` / `Scratch 20%纯物理` / `Blocked 0%` / `Missed 0%`）
  - [x] 闪避无敌帧（`0.38s` + 长按延帧）与 `Dodge Break!`（`2.0s`），支持 15 英尺泰坦不可弹反与定向砸地规则
  - [x] 盾牌格挡（`Shield HP`、高盾防跨级减伤、元素穿盾、红光破盾裂纹、战后自动回满）与 `Block Break!`（`1.5s`）
  - [x] 招架弹反与 `Parry Break!`（`2.8–3.2s`）、拼刀（Sword Clash 狂点进度条）、弱点突刺（Stab 蓝色光圈 2× 伤害）
  - [x] 必杀技（Super 攻防双充能、强制打断并强晕 `4.8s`）
  - [x] 实时不断时手绘魔法（被击打断施法、施法成功强制打断敌招、雷/毒/光 10 跳持续 DoT、免疫 10% 伤害）
  - [x] 战中重开（Restart Battle）与无缝连战状态切换（支持 Zero Mech → Archarin 零间隔连战）
- [x] `src/core/progression.gd`：
  - [x] 5 项战后 XP 奖励（基础 + 剩余护盾 + 速杀 + 魔法 + 必杀/连击）与 `XP+` vs `XPGain+` 精确分离
  - [x] 5 格装备 1/5 均分 XP、仅未精通装备推进角色经验、满级 `+1` 技能点、卖价翻倍、`^` 花金币一键精通
  - [x] 4 项加点精确公式（体 `+60 HP` / 攻 `+1` / 盾 `+1` / 魔 `+10` 及 10 点后百分比加成）与洗点递增价格（`10万→25万→50万→100万→200万`）
  - [x] 正轮回、Restart Bloodline 1、Reset Character、负轮回（`-1..-10` 锁定黑暗神装与解锁）、New Game+（经验 ×2）
- [x] `src/core/save_manager.gd`：多存档槽 JSON 持久化、房间/门/宝箱/已死三神王断点恢复
- [x] 编写并全部跑通 M1 无头 CLI 单元测试（**71/71 全绿**：`test_gestures_and_runes.gd`、`test_combat_engine.gd`、`test_progression_and_save.gd`）

---

## M2 · 立体连通暗黑城堡 3D 地图 + 第三人称自由行走 + 脉冲交互
- [x] `src/world/player_controller.gd`：`CharacterBody3D` 第三人称行走/冲刺/滑墙、平滑斜坡楼梯碰撞体、`SpringArm3D` 防穿墙跟拍镜头
- [x] `src/world/input_router.gd`：Android 严格分指多点触控（左下浮现虚拟摇杆 + 右屏拖动转镜头）+ Mac/Windows 键鼠（`WASD` + `Shift` + 鼠标拖动 + `E`）
- [x] `src/world/interactable.gd`：远距引导光点 → 近距（~3.2m）高亮原版脉冲圆圈（敌人/宝箱/钱袋/血瓶/门/井口/升降梯/剑座）+ 战前右下角 `!` 侦查面板
- [x] `src/world/castle_map.gd` + `materials_lib.gd`：接入 Poly Haven 100% CC0 1K PBR 石砖/地面/金属/大理石纹理 + 夜景 HDRI，搭建完整立体连通暗黑城堡与分区动态火把：
  - [x] 入口大树空地（首战 + 树下宝箱 + 枯井入口）
  - [x] 枯井暗道 & 地下牢房通道（2 场牢房战 + 牢房宝箱/钱袋）
  - [x] 雕像庭院 + 右侧阳台 1（守箱怪 + 隐藏钱袋）
  - [x] 长桥 + 石梯平滑斜坡 + 阳台 2（守箱怪 + 隐藏钱袋）
  - [x] 升降梯大厅 + 地下无尽之剑封印祭坛（中央白色方尖碑剑座 + 4 扇封印门实景）
  - [x] 黄金王座厅（暗金大理石高台、外场暗黑骑士区 + 内殿不死之王王座）
- [x] 实机 Metal GPU 截屏验收通过（高清 1K PBR 材质、脉冲圆圈、分区火把与 60fps 渲染）

---

## M3 · 5 大战斗骨架 3D 原型 + 无缝 1v1 剑盾爽感与音效
- [x] `src/characters/character_rig.gd` & `glb_rig_adapter.gd`：统一 4 挂点（武器/盾/头盔/盔甲）+ 标准战斗动作协议（预留 `.glb` 热插拔）
- [x] `src/characters/procedural_rigs.gd`：打造 5 大差异化暗黑 PBR 重甲 3D 骨架原型与实时换装外观：
  - [x] 单手剑盾骑士骨架（主角 + 骑士类敌人 + 暗黑骑士 + 不死之王）
  - [x] 高速双刃刺客骨架
  - [x] 长柄戟/长矛守卫骨架
  - [x] 重甲盾锤骨架
  - [x] 15 英尺巨型泰坦/巨魔/魔像/机械骨架
- [x] `src/characters/skinned_rig.gd`：已提前完成写实 CC0 骨骼 `.glb` 角色与武器/盾牌升级（哥特全板甲写实骑士、红披风近卫队长、暗黑兜帽审判官、巨角翼恶魔巨兽、亡灵翼魔 + 真实长剑/月光永劫大剑/绯红巨剑/长戟/战斧/钉头锤/黑骑士铆钉盾牌），支持全骨通用角色空间求解与换装变色
- [x] `src/world/camera_director.gd`：探索第三人称 ↔ 原版斜后越肩决斗机位平滑过渡 + 拼刀特写 + **2/3 血与 1/3 血电影级过场切入运镜** + **0 血终结处决环绕镜头** + 金属高光补光
- [x] `src/combat/blade_trail.gd` & `hit_vfx.gd`：动态发光剑光 Ribbon、45–65ms Hit-Stop 顿帧、镜头抖动、金属火星爆发、8 系魔法特效
- [x] `src/ui/ib_icons.gd` & `game_hud.gd`：1:1 原版横屏**纯金属锻造图标 HUD**（零文字杂乱！锻钢左右弯箭头闪避、居中带数字与碎裂纹的盾牌图标 + 滑出直砍、左上环充必杀剑徽、右上环充奥术魔法徽、敌血条 1/3 与 2/3 阶段刻痕、蓝圈突刺/金圈拼刀/脉冲交互环、右下 `!` 侦查与 `>>` 过场快进）
- [x] `src/core/combat_engine.gd`：全敌人 3 阶段战斗（**2/3 血与 1/3 血自动触发过场切入动画**、后撤狂暴连段 Stepback Fury、0 血终结处决 + Finishing Blow、`>>` 3.5× 快进）
- [x] `src/audio/sfx_synth.gd`：已接入真实 CC0 录制的钢剑招架弹反清脆环响 / 板甲受击 / 挥剑 / 重剑 / 突刺音效 + 暗黑城堡探索与战鼓战斗循环 BGM + 胜利号角 + Android 震动反馈

---

## M3.5 · 全游戏素材地毯式筹备与资产库完备（详细清单见 [`docs/ASSETS_MANIFEST.md`](docs/ASSETS_MANIFEST.md)）
> 目标：在进入 M4 之前把复刻整部游戏所需的全部 100% CC0 写实 3D 模型、武器/盾牌/头盔、城堡实景地标、全套音效/BGM 与装备视觉映射一次备齐。
- [x] **角色模型库扩容（+6 套 CC0 写实骨骼角色，共 11 套）**：全部入库并统一 24 骨 Mixamo 驱动（哥特板甲骑士、红披风队长、兜帽审判官、巨角恶魔、亡灵翼魔、锁甲轻步兵、**亡灵骷髅武士**、**发光青核石/铁魔像**、**龙裔角盔巨兽**、**地下 Boss Zero Mech 机甲**、**圣光银金太阳骑士**）
- [x] **武器 3D 库扩容（+15 把独立精雕 `.glb`，共 21 种造型 + 精确主轴对齐，完整映射原版全 54 把武器）**：木剑、锻钢长剑、骑士佩剑、维京阔剑、炽焰混沌太刀、奥术符文剑、月光永劫之刃、黄金屠龙巨剑、龙骨 `Dragoor Blade`、墓主吸血剑、黑曜绯红巨剑、虚空暗影 `Dark Blade`、巨型锈蚀处决大剑、战戟、暗黑重戟、翼状长矛、圣雷长枪、战斧、翼状钢锤、审判官钉头锤、Boss 战锤
- [x] **盾牌 3D 库扩容（+3 面独立精雕 `.glb`，共 5 种造型覆盖原版全 29 面盾牌）**：圆木彩绘盾、维京铁箍圆盾、雄狮纹章鸢盾、高大圣骑风筝大盾、黑骑士铆钉重盾
- [x] **头盔 3D 库建设（+4 顶可实时换戴头盔 `.glb`，挂载 `Head` 骨覆盖原版全 31 顶头盔）**：十字军桶盔、锻铁锤纹盔、铜银脊冠大盔、龙角战神盔
- [x] **城堡 3D 实景地标与交互道具升级（+10 件精雕 `.glb`，全面替换方块/圆柱占位）**：石化持剑骑士巨雕、入口石砌枯井、王座厅白骨金座、铁箍橡木宝箱、红水晶血瓶、金币堆、地下封印祭坛、雄狮垂挂战旗、壁挂锻铁火把架、兵器架
- [x] **材质扩展**：补齐 Poly Haven CC0 地牢潮湿岩壁（`rock_wall_04`）& 暗木门桥（`dark_wood`）1K PBR 材质集
- [x] **全套录制 SFX + 史诗 Boss 交响 BGM**：补齐巨兽咆哮、死神嚎叫、攻击/受击人声、火球/雷霆魔法实录、顿击音效与史诗 Boss 交响循环 BGM（VibeAssets CC0）
- [x] **原版 1:1 全量 146 装备（54武/29盾/31盔/9甲/23戒）+ 28 敌 + 7 Boss 档案 + 全量 3D 视觉映射与实时 3D 旋转检视台**：完成 `item_catalog.gd`、`enemy_catalog.gd`、`asset_registry.gd` 与 `item_preview_3d.gd`（商店 5 槽位分页 + 点击 3D 实时旋转检视）
- [x] 全量导入 Godot 4.8 零报错 + **83/83 无头单测全绿**（含 146 装备精确计数、28 敌 + 7 Boss 及所有 `.glb` 路径完整性校验）+ Mac Metal 4.0 实机 4 场景高清截屏验收通过

---

## M4 · 主线完整可玩闭环（序章 + 暗黑骑士 + 不死之王 + 商店/精通/轮回）
- [ ] 序章教学战（先祖直面不死之王、划屏/闪避/格挡/弹反分步引导、剧情战死、20 年后子嗣登场、支持 `>>` 快进/跳过）
- [ ] 暗黑骑士王座外场守门战
- [ ] **不死之王（The God King）完整三阶段演出**：
  - [ ] 50 级起、仅击败后每次 +50 级、轮回 2 起全魔免
  - [ ] 1/3 血震飞长剑 → 招降二选一（「臣服暗黑结局 + 字幕 + 返回重战」vs「捡剑誓死一战」）
  - [ ] 2/3 血震飞至王座外场进入终局阶段，首杀解锁商店「永劫之刃」
- [ ] `src/ui/pause_menu.tscn`：3D 角色旋转检视台、属性加点与洗点、背包/商店一键 `Compare` 对比、装备精通弹窗与 `^` 一键精通、非战态血瓶使用、选项设置（多存档槽 / 音量 / 闪避尺寸 / 视角反转 / Restart Bloodline 1 / Reset Character）
- [ ] 完整跑通「序章 → 轮回 1 → 买装换装精通 → 战死或击杀不死之王 → 轮回 2+」全流程

---

## M5 · 首批原生发布验证（v0.1.0 · Android 高清横屏 APK 优先）
- [ ] 配置 `export_presets.cfg`（Android 横屏高清 Vulkan-GLES3 优先，同步配置 macOS Metal / Windows DX12-Vulkan）
- [ ] 搭建 GitHub Actions 自动构建 CI（优先 `build-android.yml` 出签名 `.apk`，同步 `build-macos.yml` / `build-windows.yml`）
- [ ] 本机实机导出并验证 **macOS 原生 `.app`**
- [ ] 发布 **v0.1.0**，优先交付 **Android 高清横屏 `.apk`** 真机试玩验收（横屏多指摇杆+划屏手感、60fps 与震动反馈调优）

---

## M6 · 100% 全量内容补完（28 敌 + 146 装备 + 64 成就）
- [x] `src/core/enemy_catalog.gd`：已提前在 M3.5 补齐原版 **全部 28 种敌人 + 7 Boss 档案**（含 4 系元素圣骑、各类卫兵/刺客/骷髅/巨魔/石魔像/Zero Mech/Archarin）
- [x] `src/core/item_catalog.gd`：已提前在 M3.5 补齐原版 **全部 146 件完整装备图鉴**（54 武器 / 29 盾 / 31 头盔 / 9 盔甲 / 23 戒指，含完整 Lv.1–Lv.6 魔法阶梯与 6 大副词条 `+ / ++ / +++`）
- [ ] `src/core/achievements.gd` & 成就界面：完整实现 **64 项成就（含 7 项隐藏成就）**、实时解锁横幅与统计页
- [x] 编写并跑通全量 146 装备 & 28 敌 & 全量 CC0 资产路径无头单测（83/83）

---

## M7 · 隐藏地牢真结局 + 负轮回（`-1..-10`）+ New Game+
- [ ] 地下室封印剑座交互：背包持有「永劫之刃」走近白色方尖碑插剑，实时开启三扇牢门
- [ ] 三位不死神王专属密室与掉落克制链：
  - [ ] **Kuero**（双刀假动作、火/冰免疫 → 掉 `Dragoor Scale`）
  - [ ] **Gortoel**（巨型泰坦 → 掉 `Dragoor Bone` 吸血免疫盾）
  - [ ] **Ealoseum**（高吸血 `Enslaver`、雷/暗/光免疫、多招不可闪避 → 掉 `Dragoor Blade`）
- [ ] 第四扇门高科技重生实验室：**Zero Mech**（每战随机切换元素抗性 + 吸血 + 冲锋躲避送突刺）→ **无缝零间隔连战先祖 Archarin**（同步等级、暗伤、3 套后撤连招）→ **THE END? 真结局**（且已死三神王跨轮回不复活）
- [ ] **负轮回（`-1` → `-10`）**：教学战败给暗黑骑士触发 `Bloodline -1` 强制锁穿黑暗神装；打至 `-10` 解锁成就并在正轮回商店永久解锁 5 件 `Dark` 黑暗神装自由穿脱
- [ ] **New Game+**：真结局后可选开启 NG+（保留等级技能、清空金币装备、重置精通且需求 XP ×2、解锁 5 件 NG+ 专属科技神装）
- [ ] 编写并跑通地牢/负轮回/NG+ 全量无头单测

---

## M8 · 20 轮生存竞技场（Arena Survival）+ GLB 精雕模型升级 → v1.0.0
- [ ] `src/core/survival_engine.gd` & 竞技场场景：完整还原 **20 轮递进生存模式**（第 1 轮角盔卫士 → 第 16 轮 Kuero → 第 18 轮 Ealoseum → 第 20 轮不死之王 → 无限循环强化），禁魔法戒指，战间用本局金币原地买装升级
- [ ] `src/characters/glb_rig_adapter.gd`：完整打通外部 CC0/原创 `.glb` 骨骼模型导入与挂点对齐规范，为主角与核心 Boss 接入高精暗黑奇幻模型升级包
- [ ] 全量三端自动化测试 + 真机性能/手感最终回归（macOS / Windows / Android）
- [ ] 正式发布 **EndlessBlade v1.0.0** 三端原生版

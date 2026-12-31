# ⚔️ EndlessBlade（永劫之刃）· 100% 全量开发规划（Master Plan）

> **项目定位**：基于 **Godot 4.8-stable** 的纯开源（MIT）、严格非商业、全平台原生 3D 动作 RPG。  
> **核心目标**：1:1 全量复刻《无尽之剑 1》（*Infinity Blade*, v1.41 最终完全版：含 *The Deathless Kings* 地牢真结局 + *Arena Survival* 生存竞技场 + 负轮回 + NG+ + 64 成就），并在此基础上融入**第三人称自由行走的立体连通暗黑城堡探索创新**。

---

## 一、设计原则与边界

1. **原汁原味 1:1 复刻**：战斗判定、连击倍率、8 系手绘符文、装备精通、XP 均分公式、不死之王三阶段演出、地牢三神王克制链、Zero Mech + 先祖无缝连战、负轮回黑暗神装、NG+、20 轮生存模式、64 成就全部严格按原版规则实现，**不做玩法缩水**。
2. **克制而惊艳的探索创新**：用**第三人称自由操控行走**取代原版点击轨道跳点；保留箱庭连通结构（不可通行处自然堵路、主路/岔路有引导提示），敌人/宝箱/钱袋/血瓶仍用原版脉冲圆圈交互，但**必须走到近处才能触发**；开战瞬间平滑切入原版横屏斜后方越肩固定战斗机位。
3. **纯免费非商业开源合规**：所有代码采用 MIT 协议开源，全部程序、数值、音效合成与一期暗黑 PBR 3D 原型均为原创；通过 `CharacterRig` 抽象层预留标准 `.glb/.gltf` 骨骼模型热替换能力，**绝不搬运或分发任何 Epic 原版受保护二进制资源**。
4. **明确不做的范围**：原版 v1.3 依赖已停服 Apple Game Center 的双人联网对战模式（本项目坚持纯本地单机、零外部服务器依赖）。

---

## 二、技术栈与全平台原生方案

- **引擎版本**：**Godot 4.8-stable**（标准版，强类型 **GDScript**，所有 `.tscn / .tres / .gd` 均为纯文本，便于 Git 协作与代码审查）。
- **渲染管线**：统一采用 **`Mobile`（RenderingDevice）** 渲染器：
  - **macOS（arm64 & x86_64）**：原生 **Metal**（支持 Vulkan 回退），导出 `.app`
  - **Windows（x64）**：原生 **DirectX 12 / Vulkan**，导出便携 `.exe`
  - **Android（arm64 & arm32）**：原生 **Vulkan**（旧设备回落 OpenGL ES 3），导出横屏签名 `.apk`
  - 统一获得 PBR 金属/粗糙度、实时阴影、HDR Glow 剑光辉光、暗黑指数雾效与 GPU 粒子，兼顾桌面质感与手机 60fps 稳定帧率。
- **屏幕适配**：
  - 锁定**横屏（Landscape）**，`window/stretch/mode = canvas_items` + `aspect = expand`，兼容 16:9 / 19.5:9 / 20:9 现代全面屏手机与 16:9 / 16:10 电脑屏，HUD 自动避让刘海/圆角安全区。
- **输入抽象层（`InputRouter`）**：
  - **Android 触屏（严格按 `InputEventScreenTouch.index` 分指跟踪）**：
    - 探索态：左半屏浮现式虚拟摇杆（推到底自动冲刺）+ 右半屏任意拖动旋转第三人称视角 + 点击高亮交互圆圈；
    - 战斗态：隐藏摇杆，全屏划屏劈砍/弹反 + 底左/底右大号闪避（支持设置调整按钮大小）+ 底中盾牌格挡（**支持按住盾牌后直接滑离无缝接划屏劈砍**）。
  - **macOS / Windows 键鼠（预留手柄映射）**：
    - 探索态：`WASD` 移动 + `Shift` 冲刺 + 鼠标拖动转视角 + 点击圆圈或按 `E` 交互；
    - 战斗态：鼠标左键按住划屏劈砍/弹反 + `A / D`（或点按钮）闪避 + `S / Space`（或点盾牌）格挡 + `Q` 必杀 + `R` 魔法 + `Esc` 暂停菜单。

---

## 三、工程目录架构（逻辑与表现彻底分离）

```text
EndlessBlade/
├── project.godot
├── export_presets.cfg
├── LICENSE
├── README.md
├── TODO.md
├── docs/
│   └── PLAN.md
├── src/
│   ├── core/                        # 纯逻辑层（零渲染依赖，godot --headless 100% 单测）
│   │   ├── types.gd                 # 方向/元素/命中态/装备槽/副词条/状态枚举
│   │   ├── combat_engine.gd         # 1v1 Aegis 帧精确状态机（含连战与多阶段 Boss）
│   │   ├── gesture_detector.gd      # 8向划屏 + 同轴双向(±35°)弹反 + 3大连击链
│   │   ├── rune_recognizer.gd       # $1 Unistroke 识别全部 8 系手绘符文
│   │   ├── enemy_catalog.gd         # 全部 28 种敌人与 6 大 Boss 招式/抗性/成长表
│   │   ├── item_catalog.gd          # 全部 146 件装备图鉴（含 Dragoor / NG+ / Dark 系列）
│   │   ├── progression.gd           # 装备精通、1/5 XP均分、4项加点、洗点、正负轮回、NG+
│   │   ├── survival_engine.gd       # 20轮+ 生存竞技场规则与战间商店
│   │   ├── achievements.gd          # 全部 64 项成就（含 7 项隐藏成就）与累计统计
│   │   └── save_manager.gd          # 多存档槽 JSON 持久化（user://saves/slot_*.json）
│   ├── characters/                  # 模型热插拔抽象层
│   │   ├── character_rig.gd         # 标准 4 挂点 + 标准动作协议接口
│   │   ├── procedural_rigs.gd       # 5 大战斗骨架暗黑 PBR 分节原型 + 实时换装外观
│   │   └── glb_rig_adapter.gd       # 外部标准 .glb/.gltf 骨骼模型零代码换皮适配器
│   ├── world/                       # 第三人称立体连通暗黑城堡
│   │   ├── player_controller.gd     # CharacterBody3D 移动/滑墙/斜坡楼梯 + SpringArm3D
│   │   ├── interactable.gd          # 远距引导点 → 近距高亮脉冲圆圈（敌人/宝箱/钱袋/血瓶/门/剑座）
│   │   ├── castle_map.gd            # 完整立体城堡连通拓扑（含枯井暗道 & 地下剑座四门）
│   │   └── camera_director.gd       # 第三人称 ↔ 越肩决斗 ↔ 拼刀/突刺/三阶段过场平滑运镜
│   ├── combat/                      # 3D 战斗表现与打击感
│   │   ├── duel_controller.gd       # 桥接 combat_engine、3D Rig、相机、音效与震动
│   │   ├── blade_trail.gd           # 动态剑光 Ribbon 拖尾 Shader
│   │   └── hit_vfx.gd               # 45-70ms Hit-Stop 顿帧、金属火星、裂盾、受击红闪、魔法粒子
│   ├── audio/
│   │   └── sfx_synth.gd             # 程序化音效引擎（金属弹反/重斩/盾击/碎盾/上古低吟/脚步/风声）+ 外挂音频包支持
│   └── ui/                          # 1:1 原版横屏 HUD 与菜单
│       ├── battle_hud.tscn/.gd      # 顶左主角/顶中暂停/顶右敌人、必杀、魔法、闪避、护盾、反馈字
│       ├── explore_hud.tscn/.gd     # 虚拟摇杆、脉冲圆圈投影、战前 ! 侦查卡、血瓶快捷键、过场 >> 快进
│       ├── rune_overlay.tscn/.gd    # 实时不断时的手绘符文画板 + 底部可用符文微缩提示
│       ├── pause_menu.tscn/.gd      # 角色3D检视台/加点/洗点、背包/Compare、商店、成就、战中重开、Restart BL1
│       └── flow_screens.gd          # 标题、多存档槽、序章字幕、不死之王招降分支、真结局/NG+、生存入口
├── tests/                           # Godot 无头 CLI 自动化测试套件
│   ├── run_tests.gd
│   ├── test_combat_engine.gd
│   ├── test_gestures_and_runes.gd
│   ├── test_progression_and_items.gd
│   ├── test_dungeon_and_bloodlines.gd
│   └── test_survival_and_achievements.gd
└── .github/workflows/
    ├── build-macos.yml
    ├── build-windows.yml
    └── build-android.yml
```

---

## 四、核心子系统 1:1 精确规格

### 1. 立体连通暗黑城堡（完整空间拓扑 + 自由行走）

整座城堡按原版动线连通为一整套立体空间，**玩家以第三人称视角自由走动、冲刺、探索角落宝箱与钱袋**，所有楼梯统一采用平滑斜坡碰撞体（Slope Collider）避免卡脚，按所在区域动态开关局部火把实时阴影保障手机 60fps：

1. **序章区域（Prologue，首次开局触发，可 `>>` 快进）**：先祖直面不死之王教学战 → 剧情战败 → 20 年后子嗣登场。
2. **入口大树空地（Entry Gate）**：首战 + 树下宝箱 → **第一大岔路**：
   - **正路 → 雕像庭院（Statue Courtyard）**：右侧拱门可拐入 **阳台 1（Balcony 1 守箱怪 + 钱袋）**；主路击败庭院守卫后走上 **长桥（The Long Bridge）**；
   - **暗道 → 跳下枯井（The Well）**：进入 **地下牢房通道（Dungeon Cells，2 场牢房战：魔像 + 双刃怪 + 牢房宝箱与钱袋）** → 汇合至城堡内部！
3. **长桥尽头 → 第二大岔路**：
   - **正门巨怪厅（Post-Bridge Big Door）**：大型巨魔/魔像 + 左侧宝箱；
   - **石梯（The Staircase）**：盘旋向上，右侧可拐入 **阳台 2（Balcony 2 守箱怪 + 栏杆外钱袋）**。
4. **升降梯大厅（The Elevator Room）**：击败守梯巨怪 + 右侧宝箱 → **最终分叉**：
   - **乘升降梯直上 → 黄金王座厅（The Throne Room）**：先战外场 **暗黑骑士（The Dark Knight）** → 开宝箱/喝药 → 阶梯前迎战 **不死之王（The God King）**！
   - **走下阶梯 → 无尽之剑祭坛（The Infinity Blade Altar）**：地下大厅中央矗立白色方尖碑剑座，环绕 4 扇封印石门：
     - 背包拥有「永劫之刃」即可走近剑座插剑开启三扇牢门，徒步进入三间神王密室逐一挑战 **Kuero / Gortoel / Ealoseum**；
     - 三神王全灭后（死亡状态跨轮回保留）开启第四扇巨门，步入高科技重生实验室，决战 **Zero Mech → 无缝连战先祖 Archarin**！

### 2. 1:1 战斗引擎规格（`combat_engine.gd`）

- **4 种精确命中态**：
  - `Full Hit`（破防/眩晕期）：`100%` 物理 + 全额元素伤害；
  - `Scratch Hit`（敌人连招动作间隙蹭刀）：`20%` 纯物理，**不触发元素**；
  - `Blocked`（敌人非眩晕防备态乱划）：`0%` 伤害（弹刀）；
  - `Missed`（敌人后撤步连招 / 巨型泰坦重砸挥空区间）：`0%` 伤害。
- **敌人出招三拍**：
  - `Windup 蓄力（0.45–0.75s）`：冷白刀光 = 武器挥砍（可弹反/闪避/格挡）；暗红重光 = 盾击/重踢/体术（不可格挡、不可弹反，必须闪避）；15 英尺巨型泰坦砸地/重挥不可硬弹反，须看砸地侧闪避。
  - `Active 判定窗（0.20–0.24s）`：
    - **弹反（Parry）**：划屏角度与来刀轴线夹角 `≤ 35°`（**同轴双向皆可**），触发最长 `Parry Break!`（`2.8–3.2s`）+ 60ms 顿帧 + 金色火星，并按权重触发 **拼刀（Sword Clash 狂点进度条推开）** 或 **弱点突刺（Stab 蓝色脉冲圈连点 2× 伤害）**。
    - **闪避（Dodge）**：`0.38s` 无敌帧（长按略延后复位），躲完整套连招触发 `Dodge Break!`（`2.0s`）。
    - **格挡（Block）**：扣减本场 `Shield HP`（高盾防减少高阶敌人穿透伤害），挡完普通连招触发 `Block Break!`（`1.5s`）；挡元素攻击若盾牌无对应元素免疫则吃元素穿盾伤害；挡红光重击直接裂盾；**支持按住盾牌直接滑离无缝接划屏攻击**；战后护盾值自动回满。
- **三大方向连击（任意起始方向相对变形均可触发 + 腾空跃劈终结技）**：
  - `Huge Hit`（3 连交替如 `左-右-左` / `下-上-下`）：终结击 **`200%`**
  - `Mega Hit`（4 连双交替如 `左-左-右-右`）：终结击 **`250%`**
  - `Ultra Hit`（5 连全方向如 `左-右-上-下-左`）：终结击 **`300%`**
- **必杀（Super）**：由造成伤害与承受伤害共同充能，满槽点击立即打断敌人并强晕 **`4.5–5.0s`**。
- **全 8 系手绘符文魔法（`$1 Unistroke Recognizer`）**：
  - 精确符号与效果：
    | 魔法 | 手绘符文 | 效果（Lv.1–Lv.6 阶梯成长） |
    |---|---|---|
    | **火 Fire** | `O`（画圆） | 即时火伤（克冰） |
    | **冰 Ice** | `┐`（右横下竖） | 即时冰伤（克火） |
    | **雷 Shock** | `⚡`（闪电） | 雷伤 + 持续感电 DoT（每 `1/3s` 跳 `10%`，共 10 跳，克毒） |
    | **毒 Poison** | `X` 底连横 | 毒伤 + 持续中毒 DoT（每 `1/3s` 跳 `10%`，共 10 跳，克雷） |
    | **治愈 Heal** | `U` | 恢复主角大量生命值 |
    | **护盾 Shield** | `∩`（倒 U） | 恢复本场护盾持久度 |
    | **光 Light** | `A` | 光伤 + 持续伤害（克暗） |
    | **暗 Dark** | `V` | 即时暗伤（克光） |
  - 规则：画符期间**敌人时间不冻结**（被打中会打断施法），画成瞬间强制打断敌人出招；敌人对该系有免疫/抗性（或全系 `Spectrum` 抗性）时伤害降至 `10%`（约 1 伤/点魔攻）。
- **血瓶规则**：场景拾取/宝箱获得，**仅限非战斗状态喝下回血**，战斗回血依靠治愈魔法戒指。
- **辅助原版体验**：战中暂停提供 **Restart Battle（重开本场战斗）**；过场动画提供右下角 **`>>` 长按快进**；上古暗黑语低吟 + 底部中文字幕。

### 3. 敌人与 Boss 全量清单（28 敌 + 6 大 Boss）

- **5 大战斗骨架流派**：
  1. `sword_shield`（单手剑盾骑士系：Iron Guard, Hedge Knight, Cavalier, Rogue Knight, Knight Templar, Warden, 4系元素 Paladin, **The Dark Knight**, **The God King**, **Archarin**）
  2. `dual_blade`（高速双刃/刺客系：Assassin, Wood Jester, Marrow Fiend, **Kuero**）
  3. `polearm`（双头长柄戟/长矛系：Horned Guardian, Rookbane, Plated Sorok）
  4. `heavy_shield`（重甲盾锤/大剑系：Brute, Executioner, **Ealoseum**）
  5. `giant_titan`（15 英尺巨型泰坦系：Feral Troll, Iron Golem, Plated Golem, **Gortoel**, **Zero Mech**）
- **6 大 Boss 专属机制**：
  - **The Dark Knight（暗黑骑士）**：高频破盾盾击 + 拼刀；教学战故意败给它触发**负轮回 `-1`**。
  - **The God King（不死之王）**：初始 50 级，**仅击败后每次 +50 级**；轮回 2 起获得全魔免；**三阶段演出**（1/3 血震飞长剑二选一「臣服暗黑结局 / 誓死一战」，2/3 血震飞至王座外场终局决战）；首杀解锁商店「永劫之刃」。
  - **Kuero（Lv.150 / 原版初遇按档位）**：高速双刀假动作、火/冰免疫 → 掉落 `Dragoor Scale`。
  - **Gortoel（Lv.200）**：巨型泰坦重砸 → 掉落 `Dragoor Bone`（**吸血免疫神盾**）。
  - **Ealoseum（Lv.250）**：高吸血武器 `Enslaver` + 雷/暗/光免疫 + 多招不可闪避 → 掉落 `Dragoor Blade`（高火伤神剑）。
  - **Zero Mech（Lv.300）→ Archarin（同步玩家等级）**：Zero Mech 每战随机切换元素抗性 + 吸血 + 冲锋躲避送免费突刺；打爆后 **Archarin 立刻无缝接战（零喝药、零换装间隙）**，暗伤 + 3 套后撤连招，击败后解锁 **THE END? 真结局 + New Game+ / Next Bloodline 选择**。

### 4. RPG 成长、146 件完整装备、轮回与生存模式

- **4 项基础加点**（升级 `+2` 点，单件装备精通 `+1` 点）：
  - 体力 Health：`+60 HP / 点`
  - 攻击 Attack：`+1 攻击 / 点`
  - 盾防 Shield：`+1 Shield HP / 点`（且降低高等级敌人穿透伤害）
  - 魔法 Magic：`+10 魔伤 / 点` + 充能加速 + **10 点后每点额外提升魔法伤害百分比**
- **精确 XP 与装备精通规则**：
  - 战后结算 5 项 XP：怪物基础 XP + 剩余护盾奖励 + 速杀奖励 + 魔法使用奖励 + 必杀/连击奖励；
  - `XP+` 加成怪物基础 XP，`XPGain+` 加成战斗表现额外奖励；
  - 总 XP **均分给身上 5 件装备（各 1/5）**，仅推进未精通装备的实际 XP 计入人物总经验（5 件全精通则角色停级）；
  - 精通满级：`+1` 技能点 + **售价翻倍**；支持 XP 槽旁 **`^` 按钮花金币一键瞬间精通**。
- **洗点（Redistribute Stats）**：`10万 → 25万 → 50万 → 100万 → 200万`（之后每次翻倍）。
- **完整 146 件装备图鉴**（数据驱动 JSON/GDScript 表，含原版完整 6 大副词条 `Gold+ / GoldDrop+ / XP+ / XPGain+ / ItemDrop+ / LifeDrop+` 分 `+ / ++ / +++` 三档，支持背包/商店一键 `Compare` 对比）：
  - 武器 **54** 把 ｜ 盾牌 **29** 面 ｜ 头盔 **31** 顶 ｜ 盔甲 **9** 套（提升生命上限并换全身甲外观）｜ 戒指 **23** 枚（覆盖 Lv.1–Lv.6 全部 8 系法术）。
  - 含 3 件神王专属 `Dragoor` 系列、5 件 `NG+` 专属科技装备（`Obsidian / X-SC2 / Tempest / Fusion Helmet / Omega Armor XOS-7`）、5 件负轮回 `-10` 专属 `Dark` 黑暗神装（`Dark X-SC2 / Dark Tempest / Dark Fusion / Dark Omega XOS-7 / Dark Halo`）。
- **轮回 / 负轮回 / NG+ / 生存竞技场 / 64 成就**：
  - **Restart Bloodline 1**：保留全部等级、装备、金币重开 Bloodline 1；`Reset Character` 二次确认彻底删档。
  - **负轮回（`-1` → `-10`）**：教学战败给暗黑骑士选「保存并重开城堡」→ 锁穿黑暗神装打到 `-10` 解锁成就并在正轮回商店永久开放购买与自由穿脱。
  - **New Game+**：击败 Archarin 后开启，保留等级与全部技能点，清空金币与装备并重置所有装备精通（**每次 NG+ 精通需求 XP ×2**），解锁 NG+ 专属神装。
  - **生存竞技场（Arena Survival）**：20 轮递进（第 1 轮角盔卫士 → 第 16 轮 Kuero → 第 18 轮 Ealoseum → 第 20 轮不死之王 → 无限循环），**禁魔法戒指**，战间原地用金币买装升级。
  - **64 项成就（含 7 项隐藏成就）**：完整统计与弹窗解锁提示。

---

## 五、分阶段交付里程碑（M0 → M8）

- **M0**：安装 Godot 4.8-stable、创建本地与 GitHub 公开仓库、落盘 `PLAN.md` & `TODO.md`、搭好 `project.godot` 与无头 CLI 测试框架。
- **M1**：完成 `src/core/` 全部纯逻辑模块（战斗引擎、手势/连击、8 系手绘符文、装备精通/XP均分/洗点、正负轮回/NG+、存档）并通过全量无头单测。
- **M2**：建成完整立体连通暗黑城堡 3D 地图（含枯井暗道、双阳台、双线通道、升降梯与地下封印剑座）+ 第三人称自由行走滑墙 + 手机多指触控虚拟摇杆 + 近距脉冲圆圈交互 + `!` 侦查卡。
- **M3**：完成 5 大暗黑 PBR 3D 战斗骨架与挂点换装 + 无缝越肩战斗运镜 + 剑光 Ribbon、顿帧火星、裂盾、拼刀/突刺特写、不断时手绘魔法画板、纯金属图标 HUD、全敌人 2/3 & 1/3 血过场切入与 0 血终结处决。
- **M3.5（全游戏素材地毯式筹备与资产库完备）**：在进入 M4 主线闭环之前，按 [`docs/ASSETS_MANIFEST.md`](ASSETS_MANIFEST.md) 一次性补齐整部游戏所需的全部 100% CC0 高精资产——11 套写实骨骼角色（含骷髅武士/石魔像/龙裔/机械 Zero Mech/圣光骑士）、20 把独立 3D 武器、5 面独立 3D 盾牌、4 顶可实时换戴 3D 头盔、10 件暗黑城堡实景地标道具（石化骑士雕像/枯井/白骨王座/铁箍宝箱/红药水瓶/金币堆/封印祭坛/雄狮战旗/壁挂火把/兵器架）、地牢与木构 PBR 材质、完整录制音效与 Boss 交响 BGM、以及 `asset_registry.gd` 全量映射表与 3D 装备旋转检视台。
- **M4**：打通主线完整可玩闭环（序章教学、动态刷怪池、暗黑骑士、不死之王三阶段演出与双分支、商店/Compare/精通/加点/洗点/血瓶/战中重开/轮回转生）。
- **M5**：打通 **macOS + Windows + Android 三端原生导出与 GitHub Actions CI**，发布 **v0.1.0**，完成 Mac 与安卓手机真机手感实测与调优。
- **M6**：补齐全部 **28 种敌人**、**146 件完整阶梯装备** 与 **64 项完整成就**（含 7 项隐藏成就）。
- **M7**：开放地下室封印剑座真结局（**Kuero / Gortoel / Ealoseum → Zero Mech → 无缝连战 Archarin**）+ **负轮回（`-1..-10` 黑暗神装）** + **New Game+**。
- **M8**：完成 **20 轮+ 生存竞技场模式（Arena Survival）** + 通过 `glb_rig_adapter` 升级精雕暗黑奇幻 `.glb` 角色与 Boss 外观 → 回归全平台测试，发布 **v1.0.0**！

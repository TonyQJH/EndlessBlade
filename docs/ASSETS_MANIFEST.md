# EndlessBlade（永劫之刃）— M3.5 资产与适配清单

> **统计口径**：146 件是装备条目数，不是独立模型数。54 件武器、29 面盾、31 顶盔分别复用 21、5、4 种造型；9 件盔甲复用 4 套玩家身体，23 枚戒指采用程序化戒圈与宝石。具体外观与数值见 `src/core/item_catalog.gd`，模型尺寸与敌方装配见 `src/core/asset_registry.gd`。
>
> **来源与范围**：第三方资产及 CC0 来源见 [ASSETS_CREDITS.md](../assets/ASSETS_CREDITS.md)。握姿、盾把、动作、夜空和部分音效由本项目生成。未使用商业游戏的提取资产。入库或有战斗档案不代表剧情已开放；安卓帧率和包体需在真机导出后测量。

---

## 一、3D 骨骼角色库（11 套身体，28 个普通敌人和 7 个 Boss 档案）

| 序号 | 目标文件 (`assets/models/cc0/characters/`) | 使用示例 | 来源 & 协议 | 大小 | 状态 |
|---:|---|---|---|---|---|
| 1 | `knight_gothic.glb` | 玩家板甲、Warden、暗黑骑士、不死之王、Archarin | VibeAssets `lvj49vzlzd` (CC0, 24骨) | 7.9 MB | `[x]` 已入库 |
| 2 | `guard_captain.glb` | 玩家青铜甲、Iron Guard、Cavalier | VibeAssets `9h7odik5fl` (CC0, 24骨+10动作) | 3.8 MB | `[x]` 已入库 |
| 3 | `inquisitor.glb` | **暗影刺客 Assassin**、双刃死神、Wood Jester、黑袍异端 | VibeAssets `k6bdm27lba` (CC0, 24骨+10动作) | 3.1 MB | `[x]` 已入库 |
| 4 | `demon_brute.glb` | Feral Troll、Executioner | VibeAssets `b1al9kpyqp` (CC0, 24骨) | 1.4 MB | `[x]` 已入库 |
| 5 | `demon_wraith.glb` | Ealoseum、Void Stalker | VibeAssets `2fxmhhs4ql` (CC0, 24骨) | 1.9 MB | `[x]` 已入库 |
| 6 | `man_at_arms.glb` | 初始轻甲、Hedge Knight | VibeAssets `bgvqztpyki` (CC0, 24骨) | 7.3 MB | `[x]` 已入库 |
| 7 | `skeleton_warrior_rigged.glb` | Skeleton Knight、Marrow Fiend | Grab3D `skeleton-warrior-rigged` (CC0, Walk/Run) | 14.1 MB | `[x]` 已入库 |
| 8 | `stone_golem_rigged.glb` | Iron Golem、Iron Warden、Plated Golem、Stone Titan、Gortoel | Grab3D `stone-golem-rigged` (CC0, Walk/Run) | 14.0 MB | `[x]` 已入库 |
| 9 | `dragonkin_rigged.glb` | **角盔巨兽 Horned Guardian / Blood Sentinel / Kuero**（龙裔兽人双刃/巨刃） | Grab3D `dragonkin-rigged` (CC0, Walk/Run) | 14.7 MB | `[x]` 已入库 |
| 10 | `robot_mech_rigged.glb` | Zero Mech（深色机体与单独适配的角盔） | Grab3D `robot-rigged` (CC0, Walk/Run) | 12.9 MB | `[x]` 已入库 |
| 11 | `armored_knight_gold_rigged.glb` | 玩家精金 / 曦光圣甲、圣殿骑士、Sun Champion | Grab3D `armored-knight-rigged` (CC0, Walk/Run) | 13.9 MB | `[x]` 已入库 |
| 12 | `anim_walk.glb` & `anim_run.glb` | 通用 24 骨 Mixamo 走路/冲刺动捕动作库 | VibeAssets `cy69g7t2a0` / `vb5npv0n6u` (CC0) | 165 KB | `[x]` 已入库 |

---

## 二、武器库（21 款模型，54 个装备条目）

| 序号 | 目标文件 (`assets/models/cc0/weapons/`) | 武器类型 | 来源 & 协议 | 纹理档 | 状态 |
|---:|---|---|---|---|---|
| 1 | `wooden_training_sword.glb` | 木剑 / 序章初始练习剑（`Starter / Training`） | Stuffin3D `wooden-training-sword` (CC0) | 512px | `[x]` 已入库 |
| 2 | `longsword.glb` | 经典双手/单手锻钢长剑（`Steel / Knight / Broadsword` 系） | VibeAssets `i6qxdomxi0` (CC0) | 1K | `[x]` 已入库 |
| 3 | `medieval_arming_sword.glb` | 轻型骑士佩剑 / 细直剑（`Arming / Rapier / Cavalier` 系） | Stuffin3D `medieval-arming-sword` (CC0) | HD/1K | `[x]` 已入库 |
| 4 | `viking_sword.glb` | 维京阔剑 / 北方蛮族战剑（`Viking / Broad` 系） | Stuffin3D `viking-sword` (CC0) | HD/1K | `[x]` 已入库 |
| 5 | `chaos_katana.glb` | 东方太刀 / 炽焰弯刀（`Katana / Sirocco / Keldrew` 火焰太刀系） | Stuffin3D `chaos-katana` (CC0) | 512px | `[x]` 已入库 |
| 6 | `runic_fantasy_sword.glb` | 符文奥术剑（冰/雷/光魔法附魔剑系） | Stuffin3D `runic-fantasy-sword` (CC0) | 512px | `[x]` 已入库 |
| 7 | `moonlight_greatsword.glb` | 永劫之刃、月光大剑 | Stuffin3D `moonlight-greatsword` (CC0) | 1K | `[x]` 已入库 |
| 8 | `golden_dragon_slayer.glb` | **太阳黄金巨剑（Helio / Solar / 圣光高阶金剑）** | Stuffin3D `golden-dragon-slayer` (CC0) | 512px | `[x]` 已入库 |
| 9 | `dragon_fossil_blade.glb` | **神王掉落：龙骨巨剑（Dragoor Blade）** | Stuffin3D `dragon-fossil-blade` (CC0) | 512px | `[x]` 已入库 |
| 10 | `tomb_lord_sword.glb` | **诅咒吸血剑（Enslaver / 毒系 / 吸血死灵剑）** | Stuffin3D `tomb-lord-sword` (CC0) | 512px | `[x]` 已入库 |
| 11 | `crimson_greatsword.glb` | **暗黑骑士巨剑 / 绯红血焰魔剑（Fire / Blood 系）** | Stuffin3D `crimson-shadow-greatsword` (CC0) | 1K | `[x]` 已入库 |
| 12 | `void_shadow_greatsword.glb` | **负轮回 `-10` 黑暗神装：Dark Blade / Obsidian / 虚空暗影巨剑** | Stuffin3D `void-shadow-greatsword` (CC0) | 512px | `[x]` 已入库 |
| 13 | `colossal_rusted_greatsword.glb` | 巨型锈蚀处决大剑（巨型泰坦 / 处决者重剑） | Stuffin3D `colossal-rusted-greatsword` (CC0) | 512px | `[x]` 已入库 |
| 14 | `halberd.glb` | 经典步兵长柄战戟（`Polearm / Rookbane` 系） | VibeAssets `o0fkqkk0at` (CC0) | 1K | `[x]` 已入库 |
| 15 | `dark_knight_halberd.glb` | 暗黑哥特重戟（暗黑系长柄精英 / 炼狱圣骑） | Stuffin3D `dark-knight-halberd` (CC0) | 512px | `[x]` 已入库 |
| 16 | `winged_spear.glb` | 翼状长矛（轻型长矛守卫 / Plated Sorok） | VibeAssets `0ixovn92nr` (CC0) | 1K | `[x]` 已入库 |
| 17 | `divine_lightning_spear.glb` | **圣雷长枪（Shock / Light 高阶雷光枪）** | Stuffin3D `divine-lightning-spear` (CC0) | 512px | `[x]` 已入库 |
| 18 | `battle_axe.glb` | 双手丹麦战斧（`Cleaver / Battle Axe` 系） | VibeAssets `w0umqlvbge` (CC0) | 1K | `[x]` 已入库 |
| 19 | `flanged_mace.glb` | 翼状钢锤（`Mace / Morning Star` 系） | VibeAssets `9yha5i4god` (CC0) | 1K | `[x]` 已入库 |
| 20 | `inquisitor_mace.glb` | 审判官钉头锤 | Stuffin3D `inquisitor-mace` (CC0) | 512px | `[x]` 已入库 |
| 21 | `boss_war_hammer.glb` | 魔像战锤 | Stuffin3D `boss-war-hammer` (CC0) | 512px | `[x]` 已入库 |

---

## 三、盾牌库（5 款模型，29 个装备条目）

| 序号 | 目标文件 (`assets/models/cc0/weapons/`) | 盾牌类型 | 来源 & 协议 | 纹理档 | 状态 |
|---:|---|---|---|---|---|
| 1 | `knight_shield.glb` | 初始圆木铁箍盾 / 卫兵彩绘圆盾（Tier 1 盾牌） | Stuffin3D `knight-shield` (CC0) | 512px | `[x]` 已入库 |
| 2 | `viking_round_shield.glb` | 铁箍维京战盾 / 蛮族厚重圆盾（Tier 2 圆盾） | Stuffin3D `viking-round-shield` (CC0) | 512px | `[x]` 已入库 |
| 3 | `heraldic_shield.glb` | 纹章鸢盾 / 骑士精钢徽章盾（Tier 3–4 骑士盾） | Stuffin3D `heraldic-shield` (CC0) | 512px | `[x]` 已入库 |
| 4 | `medieval_kite_shield.glb` | 高大圣骑士风筝大盾 / 黄金圣光盾（Paladin / Helio / Dragoor Bone 基底） | Stuffin3D `medieval-shield-kite` (CC0) | HD/1K | `[x]` 已入库 |
| 5 | `black_knight_shield.glb` | **暗黑黑骑士铆钉重盾 / Dark Shield / 皇室金饰重盾** | Stuffin3D `fallen-black-knight-shield` (CC0) | 1K | `[x]` 已入库 |

---

## 四、头盔库（4 款造型，31 个装备条目）

> 头盔跟随 `Head` 骨骼。角盔的源文件包含整套铠甲；导入时仅提取角冠，再装到锤纹盔壳上。换盔时同步收起原模型自带的头部和羽饰。

| 序号 | 目标文件 (`assets/models/cc0/helmets/`) | 头盔类型 | 来源 & 协议 | 纹理档 | 状态 |
|---:|---|---|---|---|---|
| 1 | `knight_great_helm.glb` | 十字军桶盔 / 铁卫重盔（Tier 1–2） | Stuffin3D `knight-great-helm` (CC0) | 512px | `[x]` 已入库 |
| 2 | `dwarven_hammered_helm.glb` | 锻铁重甲锤纹盔 / 矮人战盔（Tier 2–3） | Stuffin3D `dwarven-helmet-hammered` (CC0) | 512px | `[x]` 已入库 |
| 3 | `great_helm_brown_silver.glb` | 铜银脊冠骑士大盔 / 圣殿骑士盔（Tier 3–4） | Stuffin3D `great-helm-brown-silver` (CC0) | HD/1K | `[x]` 已入库 |
| 4 | `warlord_draconic_helm.glb` | **巨龙角冠战神盔（Helio 太阳王盔 / Dark Fusion / 龙骨神盔）** | Stuffin3D `warlord-draconic-helm` (CC0) | 512px | `[x]` 已入库 |

---

## 五、城堡地标与交互道具（10 款模型，入口古树另由程序生成）

| 序号 | 目标文件 (`assets/models/cc0/props/`) | 地标与道具 | 来源 & 协议 | 纹理档 | 状态 |
|---:|---|---|---|---|---|
| 1 | `petrified_knight_statue.glb` | **雕像庭院中心：巨型石化持剑骑士雕像** | Stuffin3D `petrified-knight-statue` (CC0) | 512px | `[x]` 已入库 |
| 2 | `medieval_well.glb` | **城堡入口空地：枯井（地牢暗道入口）** | Stuffin3D `medieval-well` (CC0) | 512px | `[x]` 已入库 |
| 3 | `cursed_bone_throne.glb` | **黄金王座厅不死之王王座 & 地下神王宝座** | Stuffin3D `cursed-bone-throne` (CC0) | 512px | `[x]` 已入库 |
| 4 | `ironbound_treasure_chest.glb` | **铁箍暗黑橡木宝箱**（取代方块箱子！） | Stuffin3D `ironbound-treasure-chest` (CC0) | 512px | `[x]` 已入库 |
| 5 | `magic_potion_vial.glb` | **发光红水晶生命药水瓶**（取代圆柱瓶！） | Stuffin3D `magic-potion-vial` (CC0) | 512px | `[x]` 已入库 |
| 6 | `pirate_gold_coin_pile.glb` | **场景可拾取金币堆 / 钱袋**（取代圆球！） | Stuffin3D `pirate-gold-coin-pile` (CC0) | HD/1K | `[x]` 已入库 |
| 7 | `cursed_altar.glb` | **地下室中央：永劫之刃封印祭坛** | Stuffin3D `cursed-altar` (CC0) | 512px | `[x]` 已入库 |
| 8 | `knight_banner_lion.glb` | **城堡墙壁垂挂雄狮战旗**（庭院/王座厅） | Stuffin3D `knight-banner-lion` (CC0) | 512px | `[x]` 已入库 |
| 9 | `wall_torch.glb` | **锻铁壁挂火把架**（全城堡火把实模！） | VibeAssets `dpu20123ja` (CC0) | 512px | `[x]` 已入库 |
| 10 | `medieval_weapon_rack.glb` | **卫兵室与大厅兵器架**（城堡氛围陈设） | Stuffin3D `medieval-weapon-rack` (CC0) | 512px | `[x]` 已入库 |

---

## 六、高清 PBR 城堡材质与天空盒库（Poly Haven 100% CC0）

| 序号 | 目录 (`assets/textures/cc0/`) | 用途 | 状态 |
|---:|---|---|---|
| 1 | `castle_brick_broken_06` (1K diff/nor/rough) | 城堡残破古砖外墙与内壁 | `[x]` 已入库 |
| 2 | `cobblestone_floor_001` (1K diff/nor/rough) | 庭院、长桥、石阶鹅卵石路面 | `[x]` 已入库 |
| 3 | `metal_plate_02` (1K diff/nor/rough) | 铁栅门、盔甲、升降梯金属面 | `[x]` 已入库 |
| 4 | `marble_01` (1K diff/nor/rough) | 黄金王座厅暗金大理石 & 地下白玉方尖碑 | `[x]` 已入库 |
| 5 | `courtyard_night_1k.hdr` | 城堡金属反射；玩家看到的月亮与山脊由 `src/world/citadel_sky.gdshader` 绘制 | `[x]` 已入库 |
| 6 | `rock_wall_04` (1K PBR) | 枯井地牢潮湿岩壁 | `[x]` 已入库 |
| 7 | `dark_wood` (1K PBR) | 城堡木构与古树 | `[x]` 已入库 |

---

## 七、音频（30 个文件，另有运行时合成音效）

| 分类 | 文件 (`assets/audio/cc0/`) | 用途 | 来源 | 状态 |
|---|---|---|---|---|
| 剑斗核心 | `parry_ring.mp3` / `armor_hit.mp3` / `flesh_hit.mp3` / `sword_whoosh.mp3` / `heavy_whoosh.mp3` / `stab_swish.mp3` | 招架金属长鸣、板甲命中、肉体斩击、轻重挥砍、突刺 | VibeAssets Swordopus (CC0) | `[x]` 已入库 |
| 怪物与人声 | `demon_roar.mp3` / `demon_howl.mp3` / `grunt_attack.mp3` / `grunt_pain.mp3` / `punch_thud.wav` | 2/3 & 1/3 血巨兽咆哮、死神嚎叫、挥刀呐喊、受击闷哼、重拳顿击 | VibeAssets (`pknjjavj12`/`ya6b7su0e1`/`6xdsnxfatd`/`nkhyvoyy09`/`vu1rwpe16f`) | `[x]` 已入库 |
| 魔法采样 | `spell_fire.mp3` / `spell_shock.mp3` / `spell_ice.ogg` / `spell_heal.ogg` | 火、雷、冰、治疗 | VibeAssets、rubberduck | `[x]` 已入库 |
| 行走与装备 | `footstep_stone.ogg` / `footstep_stone_alt.ogg` / `equip_metal.ogg` / `ui_click.ogg` | 交替脚步、换装、选项和物品选择 | Kenney | `[x]` 已入库 |
| 城堡交互 | `chest_open.ogg` / `coin_clink.ogg` / `gate_grind.ogg` / `potion_pickup.wav` / `potion_drink.wav` | 开箱、拾金、开门、拾取和饮用药水 | Kenney、bonebrah、qubodup | `[x]` 已入库 |
| 盾牌 | `shield_metal.ogg` / `shield_crack.ogg` | 格挡时叠加顿击，破盾时播放木材断裂声 | rubberduck | `[x]` 已入库 |
| 程序合成 | 无独立音频文件 | 毒、盾、光、暗各有独立施法音；另有闪避、必杀与转阶段号角 | `src/audio/sfx_synth.gd` | 运行时生成 |
| 配乐与胜利号角 | `bgm_menu.mp3` / `bgm_battle.mp3` / `bgm_boss_epic.mp3` / `sfx_victory.mp3` | 探索、普通战、Boss 战切换循环曲，胜利时单次播放号角 | VibeAssets (`tfx956u4jn`/`ym0ar94ejb`/`j50jwl8ag7`/`pgd0maqxl9`) | `[x]` 已入库 |

---

## 八、角色、装备与战斗界面

- 探索时打开角色装备、属性加点、铁匠铺、图鉴和设置与存档。角色预览支持拖动旋转；铁匠铺单品自动旋转，提供仅购买、购买并装备及属性对比。模型装配共用 `src/characters/gear_fit.gd`；只检视盔甲时使用垂手姿势和原始手指，不装配武器或盾。
- 开战后暂停仅保留继续、重开、撤退、声音与视角反转。交易与角色指令还会在 `src/main.gd` 校验当前状态。战斗 HUD 的左右闪避、盾防、必杀、魔法、暂停、侦查、快进、突刺、拼刀及交互环由 `src/ui/ib_icons.gd` 绘制。
- `src/ui/effect_glyph.gd` 绘制 8 个元素图标、8 个符文、6 个副词条标记。手绘提示直接使用识别器的笔迹模板，白点为起笔位置。侦查面板以战斗相克与抗性规则计算弱点。

## 九、握姿导入与复查

角色没有独立指骨。`tools/import/grip_pose.gd` 根据每套手部的绑定姿势卷曲手指、校正权重并保存手掌局部坐标。`tools/import/fit_gear.gd` 处理过粗的柄、交叉双枪及角冠。源 GLB 保持不变，提交时须同时保留 `.glb.import` 与导入脚本。修改导入脚本后，在 Godot 的文件系统中选中关联 GLB 并执行「重新导入」，仅重跑游戏不会更新旧缓存。

在仓库根目录使用 Godot 4.8：

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_duel_integration.gd
godot --path . --audio-driver Dummy --resolution 800x800 --fixed-fps 60 --script res://tests/render_grips.gd
```

最后一条需要图形设备，默认写到 `user://grip_audit/`，可在命令后加 `-- /绝对路径`。`hands.png` 是角色正面、掌面、侧面、副手、蓄力和挥击；`weapons.png` 是 21 款武器；`shields.png` 比较普通手和巨手持盾的正反面；`helmets.png` 展示 4 套身体 × 4 种头盔的正背面。

几何测试检查三角形截面、指尖包围、握点随动、长柄副手偏移和盾把两端入板深度。它检验的是指定模型和采样动作，不是任意动画帧全身无相交的保证。

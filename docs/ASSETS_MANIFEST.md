# EndlessBlade（永劫之刃）— 资产与适配清单

> **统计口径**：146 件是装备条目数，不是独立模型数。54 件武器、29 面盾分别使用 31、9 个 GLB。31 顶盔包含 8 款外部模型和 1 款原创初装，另有 2 款首领专用面甲与 6 种程序化附件。9 件盔甲复用 4 套玩家身体，23 枚戒指采用程序化戒圈与宝石。具体外观与数值见 `src/core/item_catalog.gd`，模型尺寸与敌方装配见 `src/core/asset_registry.gd`。当前 42 个对手的出场与换装见[清单](m35-opponents.txt)。
>
> **来源与范围**：外部模型、音频和纹理的 CC0 来源及界面字体的 OFL 许可见 [ASSETS_CREDITS.md](../assets/ASSETS_CREDITS.md)。[动作库](../assets/motion/SOURCES.md)使用可追溯的 CC0 采样，握姿、盾把、夜空、火焰及部分音效由本项目生成。未使用商业游戏的提取资产。安卓实机性能另验。

运行覆盖见 [灰钟城复查](ASH_BELL.md)和[逐人站点、附魔、装备、动作及音源清单](m35-opponents.txt)。目前每轮地图 20 个战点覆盖五类招式；11 套身体都可在正常流程中看到。两份走跑动画已采样入库，由 `EBSkinnedRig` 结合实走速度、手脚约束和武器尺寸驱动。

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
| 12 | `anim_walk.glb` & `anim_run.glb` | 对齐左右脚后采样到 `fighter.tres`，按实走距离驱动 | VibeAssets `cy69g7t2a0` / `vb5npv0n6u` (CC0) | 165 KB | 运行时使用采样轨道 |

---

## 二、武器库（31 款模型，54 个装备条目）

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
| 12 | `void_shadow_greatsword.glb` | 日蚀魔剑、暗黑量子光刃 | Stuffin3D `void-shadow-greatsword` (CC0) | 512px | `[x]` 已入库 |
| 13 | `colossal_rusted_greatsword.glb` | 巨型锈蚀处决大剑（巨型泰坦 / 处决者重剑） | Stuffin3D `colossal-rusted-greatsword` (CC0) | 512px | `[x]` 已入库 |
| 14 | `halberd.glb` | 经典步兵长柄战戟（`Polearm / Rookbane` 系） | VibeAssets `o0fkqkk0at` (CC0) | 1K | `[x]` 已入库 |
| 15 | `dark_knight_halberd.glb` | 暗黑哥特重戟（暗黑系长柄精英 / 炼狱圣骑） | Stuffin3D `dark-knight-halberd` (CC0) | 512px | `[x]` 已入库 |
| 16 | `winged_spear.glb` | 翼状长矛（轻型长矛守卫 / Plated Sorok） | VibeAssets `0ixovn92nr` (CC0) | 1K | `[x]` 已入库 |
| 17 | `divine_lightning_spear.glb` | **圣雷长枪（Shock / Light 高阶雷光枪）** | Stuffin3D `divine-lightning-spear` (CC0) | 512px | `[x]` 已入库 |
| 18 | `battle_axe.glb` | 双手丹麦战斧（`Cleaver / Battle Axe` 系） | VibeAssets `w0umqlvbge` (CC0) | 1K | `[x]` 已入库 |
| 19 | `flanged_mace.glb` | 翼状钢锤（`Mace / Morning Star` 系） | VibeAssets `9yha5i4god` (CC0) | 1K | `[x]` 已入库 |
| 20 | `inquisitor_mace.glb` | 审判官钉头锤 | Stuffin3D `inquisitor-mace` (CC0) | 512px | `[x]` 已入库 |
| 21 | `boss_war_hammer.glb` | 魔像战锤 | Stuffin3D `boss-war-hammer` (CC0) | 512px | `[x]` 已入库 |
| 22 | `viking_sword_helicoidal.glb` | 铁爪短剑 | Stuffin3D `viking-sword-helicoidal` (CC0) | 512px | `[x]` 已入库 |
| 23 | `medieval_longsword.glb` | 破晓圣剑、霜王长剑 | Stuffin3D `medieval-longsword` (CC0) | 512px | `[x]` 已入库 |
| 24 | `exile_sword.glb` | 破灭之刃 | Stuffin3D `exile-sword` (CC0) | 512px | `[x]` 已入库 |
| 25 | `absolute_shadow_sword.glb` | 暗影魔刃、黑曜古刃 | Stuffin3D `absolute-shadow-sword` (CC0) | 512px | `[x]` 已入库 |
| 26 | `holy_war_halberd.glb` | 歌利亚巨斧，局部收细握柄 | Stuffin3D `holy-war-halberd` (CC0) | 512px | `[x]` 已入库 |
| 27 | `cutlass.glb` | 热风太刀、凯尔德鲁焰刀 | Grab3D `cutlass` (CC0) | 512px | `[x]` 已入库 |
| 28 | `rapier.glb` | 毒蛇之牙、圣光裁决 | Grab3D `rapier` (CC0) | 512px | `[x]` 已入库 |
| 29 | `trident.glb` | 雷神战戟 | Grab3D `trident` (CC0) | 512px | `[x]` 已入库 |
| 30 | `war_hammer.glb` | 毁灭重锤 | Grab3D `war-hammer` (CC0) | 512px | `[x]` 已入库 |
| 31 | `scythe.glb` | 剧毒镰刃、虚空死镰，独立刃根和镰尖 | Grab3D `scythe` (CC0) | 512px | `[x]` 已入库 |

---

## 三、盾牌库（9 款模型，29 个装备条目）

| 序号 | 目标文件 (`assets/models/cc0/weapons/`) | 盾牌类型 | 来源 & 协议 | 纹理档 | 状态 |
|---:|---|---|---|---|---|
| 1 | `knight_shield.glb` | 城门守卫彩绘圆盾、抗火圆盾 | Stuffin3D `knight-shield` (CC0) | 512px | `[x]` 已入库 |
| 2 | `viking_round_shield.glb` | 铁箍维京战盾 / 蛮族厚重圆盾（Tier 2 圆盾） | Stuffin3D `viking-round-shield` (CC0) | 512px | `[x]` 已入库 |
| 3 | `heraldic_shield.glb` | 纹章鸢盾 / 骑士精钢徽章盾（Tier 3–4 骑士盾） | Stuffin3D `heraldic-shield` (CC0) | 512px | `[x]` 已入库 |
| 4 | `medieval_kite_shield.glb` | 精钢风筝盾、圣骑荣光盾、龙骨御魔盾 | Stuffin3D `medieval-shield-kite` (CC0) | HD/1K | `[x]` 已入库 |
| 5 | `black_knight_shield.glb` | **暗黑黑骑士铆钉重盾 / Dark Shield / 皇室金饰重盾** | Stuffin3D `fallen-black-knight-shield` (CC0) | 1K | `[x]` 已入库 |
| 6 | `round_wood_iron_bound_shield.glb` | 初装旧木圆盾、格鲁曼之盾 | Stuffin3D `round-wood-iron-bound-shield` (CC0) | 512px | `[x]` 已入库 |
| 7 | `buckler.glb` | 青铜圆盾、白骨武士，按凸面曲率装配 | Grab3D `buckler` (CC0) | 512px | `[x]` 已入库 |
| 8 | `kite_shield.glb` | 星纹鸢盾，抗冰、光抗、曦光、风暴 | Grab3D `kite-shield` (CC0) | 512px | `[x]` 已入库 |
| 9 | `tower_shield.glb` | 长方塔盾、升降厅重盾守卫 | Grab3D `tower-shield` (CC0) | 512px | `[x]` 已入库 |

---

## 四、头盔库（8 款外部模型及 3 款原创面甲，31 个装备条目）

`assets/models/forge/` 收录刻碑匠的 `stone_sallet`、外场守卫的 `raven_mask`、不死之王的 `toll_crown`，由 `tools/import/forge_helmets.py` 构建，分别为 10,088、10,088、11,672 个三角形（导入前）。后两件为首领外观，不额外计入商店。盔体按角色身高适配，造型变化不改属性。

> 头盔跟随 `Head` 骨骼。龙盔源文件包含整套铠甲；导入时仅提取角冠，再装到锤纹盔壳上。北境角帽套在闭合桶盔上。换盔时同步收起原模型自带的头部和羽饰。`helm_crest.gd` 生成冠齿、日芒、脊梳、双翼、后掠鳍和晶簇；按 `mesh_key` 与 `crest` 组合得到 31 种配置。单品、试装、实战和图集走同一装配函数。

| 序号 | 目标文件 (`assets/models/cc0/helmets/`) | 头盔类型 | 来源 & 协议 | 纹理档 | 状态 |
|---:|---|---|---|---|---|
| 1 | `knight_great_helm.glb` | 十字军桶盔 / 铁卫重盔（Tier 1–2） | Stuffin3D `knight-great-helm` (CC0) | 512px | `[x]` 已入库 |
| 2 | `dwarven_hammered_helm.glb` | 锻铁重甲锤纹盔 / 矮人战盔（Tier 2–3） | Stuffin3D `dwarven-helmet-hammered` (CC0) | 512px | `[x]` 已入库 |
| 3 | `great_helm_brown_silver.glb` | 铜银脊冠骑士大盔 / 圣殿骑士盔（Tier 3–4） | Stuffin3D `great-helm-brown-silver` (CC0) | HD/1K | `[x]` 已入库 |
| 4 | `warlord_draconic_helm.glb` | 绯红角盔、血主龙盔、古龙战王盔 | Stuffin3D `warlord-draconic-helm` (CC0) | 512px | `[x]` 已入库 |
| 5 | `great_helm.glb` | 平顶桶盔、曦光王盔 | Grab3D `great-helm` (CC0) | 512px | `[x]` 已入库 |
| 6 | `knight_helmet.glb` | 羽冠、铜脊战盔 | Grab3D `knight-helmet` (CC0) | 512px | `[x]` 已入库 |
| 7 | `knight_visored_helmet.glb` | 带护颈的侦查面甲、典狱重盔 | Stuffin3D `knight-visored-helmet` (CC0) | 512px | `[x]` 已入库 |
| 8 | `viking_helmet.glb` | 狂战角盔、奥丁智慧盔 | Grab3D `viking-helmet` (CC0) | 512px | `[x]` 已入库 |

---

## 五、城堡地标与交互道具（14 款模型，另有程序化布景）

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
| 11 | `gothic_stained_window.glb` | 入口城门两侧彩窗 | Stuffin3D `gothic-stained-window` (CC0) | 512px | `[x]` 已入库 |
| 12 | `magic_lantern.glb` | 地牢悬灯 | Stuffin3D `magic-lantern` (CC0) | 512px | `[x]` 已入库 |
| 13 | `prison_cage.glb` | 地牢吊笼与程序化吊链 | Grab3D `prison-cage` (CC0) | 复用锻铁材质 | `[x]` 已入库 |
| 14 | `fantasy_griffin.glb` | 长桥墙外狮鹫雕像 | Stuffin3D `fantasy-griffin` (CC0) | 512px | `[x]` 已入库 |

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

## 七、音频（30 个基础文件、31 条原角色声轨、对手与打击各 1 套音库）

战斗使用 `assets/audio/impacts.wav` 和 `impacts.json`：70 个音效键、89 条录音混合版本，48 kHz 双声道 16 位 PCM，共 4,685,568 字节音频数据。下表中的旧版原文件保留作素材与对照，不再直接播放旧招架、护甲、挥动和打击录音。[音源与署名](../assets/ASSETS_CREDITS.md#duel-foley--cc0-recordings-and-original-sound-design) · [重制前后](screenshots/m35/impact-compare.mp3) · [本轮等响度对照](screenshots/m35/impact-weight.mp3)

| 分类 | 文件 (`assets/audio/cc0/`) | 用途 | 来源 | 状态 |
|---|---|---|---|---|
| 旧剑斗采样 | `parry_ring.mp3` / `armor_hit.mp3` / `flesh_hit.mp3` / `sword_whoosh.mp3` / `heavy_whoosh.mp3` / `stab_swish.mp3` | 已由打击音库替代 | VibeAssets Swordopus (CC0) | 保留原件 |
| 怪物与人声 | `demon_roar.mp3` / `demon_howl.mp3` / `grunt_attack.mp3` / `grunt_pain.mp3` / `punch_thud.wav` | 巨兽与亡灵、发力和受击剪辑源；旧顿击停用 | VibeAssets (`pknjjavj12`/`ya6b7su0e1`/`6xdsnxfatd`/`nkhyvoyy09`/`vu1rwpe16f`) | `[x]` 已入库 |
| 魔法采样 | `spell_fire.mp3` / `spell_shock.mp3` / `spell_ice.ogg` / `spell_heal.ogg` | 原火焰停用，雷、冰取短段混合；治疗保留 | VibeAssets、rubberduck | `[x]` 已入库 |
| 行走与装备 | `footstep_stone.ogg` / `footstep_stone_alt.ogg` / `equip_metal.ogg` / `ui_click.ogg` | 交替脚步、换装、选项和物品选择 | Kenney | `[x]` 已入库 |
| 城堡交互 | `chest_open.ogg` / `coin_clink.ogg` / `gate_grind.ogg` / `potion_pickup.wav` / `potion_drink.wav` | 开箱、拾金、开门、拾取和饮用药水 | Kenney、bonebrah、qubodup | `[x]` 已入库 |
| 盾牌 | `shield_metal.ogg` / `shield_crack.ogg` | 现用金属、木材和碎裂的分层音库 | rubberduck | 保留原件 |
| 程序合成 | 无独立音频文件 | 修盾、通用提示及少数非战斗备用音效 | `src/audio/sfx_synth.gd` | 运行时生成 |
| 配乐与胜利号角 | `bgm_menu.mp3` / `bgm_battle.mp3` / `bgm_boss_epic.mp3` / `sfx_victory.mp3` | 探索、普通战、Boss 战切换循环曲，胜利时单次播放号角 | VibeAssets (`tfx956u4jn`/`ym0ar94ejb`/`j50jwl8ag7`/`pgd0maqxl9`) | `[x]` 已入库 |

`assets/audio/voices/cast.wav` 是 24 kHz 单声道、16 位 PCM，共 9,739,584 帧（19,479,168 字节音频数据）。42 名对手各有吸气、叫阵、两种发力、两种受伤、挣扎、落败和两次转场，共 420 条。`cast.json` 保存每条的起点、长度和每 40 ms 的强弱值。`duel_voice.gd` 只切出本场对手的片段，8 种戏剧角色决定台词和是否应答。静音不影响颈部和胸口的动作。显著人声期间配乐最多降低 6 dB，不修改保存音量。早期 31 条 32 kHz 单声道 Vorbis 中只沿用旅人的两句回应，其他保留作对比。[声音授权与素材](../assets/ASSETS_CREDITS.md#duel-voices--edited-from-cc0-recordings) · [等响度试听](screenshots/m35/voice-compare.mp3)

`assets/audio/ui.wav` 是 48 kHz 双声道，独立声道，15 类 24 条。购买、购买并装备、出售、单独装备、精通和拒绝分开；交易结果在写档之后播放。同帧交易覆盖按键，连续划过按钮不会盖掉交易提示。[逐条试听](screenshots/m4/workshop.mp3)

---

## 八、角色、装备与战斗界面

- 探索时可打开装备、铁匠铺、属性、图鉴、试炼、战记、手册和设置。背包展示五件现装，商店按部位陈列。`gear_choice.gd` 在同一个按钮上切换实物图和文字明细，不换选中 ID。试装在独立骨架上操作，使用 `preview_stats()` 与 `element_rules.gd` 比较整装、抗性和法术升降。只检视盔甲时使用垂手姿势和原始手指，不装配武器或盾。戒指按法术数量、类型和等级生成镶座和双层切面宝石。
- `assets/ui/armory.webp` 为 2048×1280 透明图集，每格 128×128，`armory.tres` 保存 146 个物品 ID。来自游戏自己的 3D 检视台，列表没有逐行运行 3D 视口。
- `src/ui/citadel_style.gd` 统一导航、列表、确认、危险操作和焦点样式。`assets/ui/citadel-sc.ttf` 是 Noto Sans SC 500 正文子集，`citadel-serif-sc.ttf` 是 Noto Serif SC 650 标题子集。两种改名字体均离线加载；发行保留 `assets/ui/OFL.txt`、`assets/ui/OFL-serif.txt` 和字体内的许可。
- `assets/ui/return.svg`、`smith-marks.svg`、`inlay.svg` 和 `battle-iron.svg` 是项目自绘的箭头、部位与属性标志、九切片材质和战斗浮雕。`vital_strip.gd` 按接触帧更新双向生命条和伤害余量；`stroke_strip.gd` 用同一套八向坐标绘制图鉴、手册和反击记录。`decision_veil.gdshader` 仅在决策弹窗开启时读取屏幕作失焦，正常交锋和画符不启用。
- `assets/ui/opponents.webp` 为 896×640 透明头像图集，7 列 × 5 行，每格 128×128；`opponents.tres` 按 ID 索引。仅选中的对手加载到独立转台，退出图鉴后停止演示和渲染。演示沿用战斗的动作和出招音色，后撤水平距离按台面半径缩短。
- `src/core/weapon_profile.gd` 与实装共用双持长度上限和长柄前手距离，从柄轴、握点及角色身高计算兵器物伤。`duel_motion.gd` 按角色、兵器和连段位置计算出招节奏。`src/characters/enemy_stroke.gd` 控制领手、转肩、双刃交剪、长杆支点、触盾反弹和相邻两招的衔接。`regroup_pose.gd` 生成五类对手受击、失衡和转阶段时的动作。
- `src/characters/breath_cycle.gd` 为胸、肩、腕、武器提供不同相位，装备从握点跟随手掌，直到终结中明确脱手。`src/combat/blade_contact.gd` 将划线与关节投影配对，为命中反馈选择落点、技法与材质；不改招架判定或伤害。
- `src/characters/player_pose.gd` 生成主角起势、破防预备、首刀与三种接刀、腾空收尾、闪避、失盾、推拒、必杀、转场应答与胜利收势。`skinned_rig.gd` 与 `arm_chain.gd` 按各身体的绑定姿势求解肩、肘、前臂与握点。拳坐标 +Y 朝拇指，+Z 朝拳峰；安装时在柄轴上转刃面，再从实际网格计算刃段。长戟双手共同约束杆轴。触及时，武器受阻、上身受力、镜头与碎屑使用同一接触点和时钟。
- 在早期 `Hit_A` 节奏取样基础上，`motion_library.gd` 和 `travel_cycle.gd` 直接使用 `fighter.tres`：16 条 [KayKit Adventurers](https://kaylousberg.itch.io/kaykit-adventurers) CC0 动作与两条走跑周期。攻击按实战接触时钟重定时；步态按实际位移驱动。运行时不需要联网。[来源、具体片段与复建](../assets/motion/SOURCES.md)
- `src/characters/sword_form.gd` 驱动不同剑势，只在入场最后一拍收回架势。`src/combat/duel_performance.gd` 定义逐人编排，`arrival_pose.gd`、`duel_steps.gd` 负责示威、回应和脚步。`finish_beat.gd` 保留最后一击的方向、重量和接触时刻，`last_stand.gd`、`closing_exchange.gd` 处理失衡和双人回击。`fall_support.gd` 约束肘膝、脚和持械手，`falling_gear.gd` 从松手那一帧的握点计算落点、翻转和回弹，重试时不残留独立物体。
- `src/world/duel_shots.gd` 在 `camera_director.gd` 的肩后机位上叠加双方动作。42 份对手配置共用骨架、战斗时钟和预警位置。Mobile 与 Forward+ 渲染器在近景短暂虚化远处场景，兼容渲染器只调构图。特写、打击震屏与血迹分别按角色保存。
- 正式战斗暂停仅保留继续、重开、撤退、声音与视角反转。调试版「图鉴 → 试战设置」可选临时装备、对手等级与开场，暂停能切换半速。试战借用城门地面，在独立战斗引擎与临时对手上运行，退出后恢复原状态。交易与角色指令还会在 `src/main.gd` 校验当前状态。战斗图标由 `src/ui/ib_icons.gd` 绘制。
- `src/ui/effect_glyph.gd` 绘制 8 个元素图标、8 个符文、6 个副词条标记。手绘提示直接使用识别器的笔迹模板，白点为起笔位置。侦查面板以战斗相克与抗性规则计算弱点。
- `src/combat/edge_palette.gd` 分开界面浅色和兵刃发光色。附魔刃缘跟随当招发力手，不替代招架/破盾预警。火焰、冰晶、雷弧、毒滴、光束、暗影内旋、吸血回流及抵抗环复用打击面片，保留深度测试。七类附魔和抵抗声使用独立的短音色，不叠整段施法录音。
- `src/combat/hit_vfx.gd` 的火星与必杀闪光共用一个 `MultiMesh`，`impact_spray.gd` 用另一批非加色面片绘制血滴、碎石、骨片、机件和雾气。最多同时 10 次爆发，每批上限 200 片，共用一盏无阴影反光灯。`blade_trail.gd` 采样刃迹。`src/ui/duel_feedback.gd` 与 `duel_edges.gdshader` 画手势、伤害数字、来击方向和连闪暗角，无须复制屏幕。震屏与血迹可分开关闭。
- `src/audio/impact_bank.gd` 按帧索引一次性拆分预混好的打击声。`sfx_synth.gd` 用原来的 12 路播放池，在接触时叠加技法与材质，按部位、力度、攻守方向调整。挥刀、盾响、招架、拼刀连点等各自轮换录音，不使用战斗随机数。低频和直接声居中，短反射分布在左右声道。
- `src/world/torch_flame.gdshader` 的火焰附着在火把焰口。`src/ui/armory_stage.gdshader` 在一张 3072×1440 的原创远景上计算检视区的明暗、余烬和视差。旗帜、月亮和远堡属于画面，骑士、兵器和接地影实时绘制。图鉴拉远时按石坪位置与兵器下沿修正取景高度；试炼只为当站对手创建一个三维预览，换装或添烽时保持当前角度。
- `src/combat/spell_vfx.gd` 按手、躯干、盾面及脚下位置组织法术。`spell_batch.gd` 生成一张 192×192 无缝噪声纹理与六棱冰晶网格，两批 `MultiMesh` 最多容纳 192 个面片、24 枚冰晶。八系共用 `spell.gdshader` 和一盏无阴影灯，不额外下载贴图、逐粒子建节点或读取屏幕。只有取景脚本在帧渲染结束后读回图像。

## 九、导入与复查

角色没有独立指骨。`tools/import/grip_pose.gd` 根据每套手部的绑定姿势卷曲手指、校正权重并保存手掌局部坐标。`tools/import/fit_gear.gd` 处理过粗的柄、交叉双枪及角冠。源 GLB 保持不变，提交时须同时保留 `.glb.import` 与导入脚本。修改导入脚本后，在 Godot 的文件系统中选中关联 GLB 并执行「重新导入」，仅重跑游戏不会更新旧缓存。

在仓库根目录使用 Godot 4.8 和 Python 3.10+。先导入，之后每次改动跑统一入口：

```sh
godot --headless --path . --import
python3.12 tools/verify_game.py --list
python3.12 tools/verify_game.py
```

脚本只用 Python 标准库。按继承关系收集独立 `SceneTree` 测试，包含 `run_tests.gd` 统一驱动的逻辑与装配用例，不重复运行其子项。每个进程使用隔离目录；错误退出、脚本报错、超时或缺失通过摘要都算失败。默认 3 个并发，可传 `--jobs 1`、`--godot /绝对路径`、`--log-dir /临时目录`。60 fps 为基准；动作与握持、镜头、战斗输入、命名、教学、过场与主线等 14 套另跑 30/120 fps；复跑不计入基准检查数。`--fixed-fps` 设定模拟步长，不能据此宣称手机性能达标。

需要单独定位时，以下命令任选一条：

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/test_weapon_elements.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_weapon_profile.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_contact_pose.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_arm_motion.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_impact_audio.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_counter_rush.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_duel_camera.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_duel_performance.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_element_exchange.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_counter_loadout.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_guard_readability.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_sword_forms.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_duel_interrupts.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_castle_cycle.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_session_saves.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_save_recovery.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_catalog_paths.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_ui_layout.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_live_modes.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_chronicle.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_trial_run.gd
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_duel_integration.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_duel_framing.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_enemy_codex.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_practice.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_player_actions.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_blade_response.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_cut_flow.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_exchanges.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_touch_edges.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_castle_routes.gd
godot --headless --path . --script res://tests/test_hit_vfx.gd
godot --headless --path . --script res://tests/test_spell_vfx.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_play_loop.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_stat_allocation.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_field_run.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_veteran_run.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_economy_cycles.gd
```

`test_enemy_codex.gd` 默认对比 `docs/m35-opponents.txt`；城堡布置、试炼顺序、附魔、动作或装配变动后，先审查原因，确认合理后在单项命令末尾追加 `-- --record` 重建清单。`test_touch_edges.gd` 使用指定尺寸的视口、模拟的安全区和系统挂起通知。`test_veteran_run.gd` 是两套预设档，`test_economy_cycles.gd` 是结算模拟；从初始角色开始的双轮实走是 `test_castle_cycle.gd`，三者不合并为通关数。

以下命令需要图形设备，不使用真实存档：

```sh
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --script res://tests/render_live_modes.gd -- /tmp/eb-modes
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --write-movie /tmp/eb-hits.avi --script res://tests/render_impact_audio.gd
godot --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --write-movie /tmp/eb-cast-old.avi --script res://tests/render_cast_audio.gd -- old
godot --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --write-movie /tmp/eb-cast.avi --script res://tests/render_cast_audio.gd
uv run --no-project --with imageio-ffmpeg python -B tools/export_impact_audio.py --cast /tmp/eb-cast-old.avi /tmp/eb-cast.avi /tmp/voice-compare.mp3
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-render-loop --disable-vsync --fixed-fps 60 --log-file /tmp/eb-performance.log --write-movie /tmp/eb-performance.avi --script res://tests/render_duel_performance.gd -- /tmp/eb-performance frames
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-render-loop --disable-vsync --fixed-fps 60 --log-file /tmp/eb-side.log --write-movie /tmp/eb-side.avi --script res://tests/render_duel_performance.gd -- /tmp/eb-side frames side stone watch knives shaft
uv run --no-project --with imageio-ffmpeg --with pillow python -B tools/export_duel_performance.py /tmp/eb-performance --side /tmp/eb-side --dest /tmp/eb-clips
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-render-loop --disable-vsync --fixed-fps 60 --log-file /tmp/eb-camera.log --write-movie /tmp/eb-camera.avi --script res://tests/render_duel_camera.gd -- /tmp/eb-camera
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-render-loop --disable-vsync --fixed-fps 60 --log-file /tmp/eb-wide.log --write-movie /tmp/eb-wide.avi --script res://tests/render_duel_camera.gd -- /tmp/eb-wide wide
uv run --no-project --with imageio-ffmpeg --with pillow python -B tools/export_duel_camera.py /tmp/eb-camera --wide /tmp/eb-wide --dest /tmp/eb-clips
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --log-file /tmp/eb-rush.log --write-movie /tmp/eb-rush.avi --script res://tests/test_counter_rush.gd -- /tmp/eb-rush
uv run --no-project --with imageio-ffmpeg --with pillow python -B tools/export_counter_rush.py /tmp/eb-rush --dest /tmp/eb-clips
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --log-file /tmp/eb-edges.log --write-movie /tmp/eb-edges.avi --script res://tests/render_weapon_elements.gd -- /tmp/eb-edges
uv run --no-project --with imageio-ffmpeg --with pillow python -B tools/export_elements.py /tmp/eb-edges --dest /tmp/eb-clips
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --log-file /tmp/eb-forms.log --write-movie /tmp/eb-forms.avi --script res://tests/render_sword_forms.gd -- /tmp/eb-forms
uv run --no-project --with imageio-ffmpeg --with pillow python -B tools/export_sword_forms.py /tmp/eb-forms --dest /tmp/eb-clips
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --log-file /tmp/eb-cuts.log --write-movie /tmp/eb-cuts.avi --script res://tests/test_cut_flow.gd -- /tmp/eb-cuts
uv run --no-project --with imageio-ffmpeg --with pillow python -B tools/export_cut_flow.py /tmp/eb-cuts --dest /tmp/eb-clips
godot --path . --audio-driver Dummy --resolution 800x800 --fixed-fps 60 --script res://tests/render_grips.gd
godot --path . --audio-driver Dummy --resolution 1920x1080 --fixed-fps 60 --script res://tests/render_m35.gd -- /tmp/eb-m35
godot --path . --audio-driver Dummy --resolution 1280x720 --fixed-fps 60 --script res://tests/render_m35.gd -- /tmp/eb-rooms rooms
godot --path . --audio-driver Dummy --resolution 1920x1080 --fixed-fps 60 --script res://tests/render_m35.gd -- /tmp/eb-codex codex
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --script res://tests/render_motion.gd -- /tmp/eb-motion motion
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --write-movie /tmp/eb-player.avi --script res://tests/test_player_actions.gd -- /tmp/eb-player
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --write-movie /tmp/eb-blade.avi --script res://tests/test_blade_response.gd -- /tmp/eb-blade
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --write-movie /tmp/eb-exchanges.avi --script res://tests/render_exchanges.gd -- /tmp/eb-exchanges
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --write-movie /tmp/eb-miss.avi --script res://tests/render_exchanges.gd -- /tmp/eb-miss miss
godot --path . --audio-driver Dummy --resolution 1440x810 --disable-vsync --fixed-fps 60 --script res://tests/render_field_duels.gd -- /tmp/eb-live
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --script res://tests/render_spells.gd -- /tmp/eb-spells motion
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --script res://tests/render_spells.gd -- /tmp/eb-spells-tour tour motion
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --script res://tests/render_spells.gd -- /tmp/eb-ice timing
```

各组视频都用同一前缀命名 PNG 目录、AVI 和日志。`tools/replay_media.py` 要求对应测试通过、1280×720、60 fps 且含游戏声；按帧切画面，按每帧 800 个采样同步剪 48 kHz 音轨，剪口做短淡入淡出。解码复核帧数与时长后再替换成片。省略 `--dest` 会写入项目截图目录。

- `render_duel_performance.gd` 录制[八场完整交锋](screenshots/m35/duel-performance.mp4)。Metal 下 AVI 可能漏掉单帧的接触闪光，因此加 `frames` 时直接从渲染结果逐帧保存 JPEG，音轨仍来自同一趟运行。导出前检查连续帧号和 PNG 关键帧。`side` 在同一世界加一台固定相机，不接管输入或改变战斗；`--side` 对照伤害和动作时间后才导出[同步侧拍](screenshots/m35/duel-footwork.mp4)。原始帧和 AVI 需要数 GB 临时空间；只检查姿势可省略 `frames` 和 `--write-movie` 及其路径，输出目录后加场次名可单独复拍。
- 将改动前的八场原片放在输出目录之外，给 `export_duel_performance.py` 加 `--prior /旧录像/duel-performance.mp4`。可识别 3,677 或 7,220 帧的两次存档，分别以帧号 581、996 为卫兵战起点，导出[巨魔战原速对照](screenshots/m35/duel-compare.mp4)。本轮使用 7,220 帧版，另输出[实速与近景慢放](screenshots/m35/duel-contact.mp4)：先播新版原声，后半按动作标记各自对齐，左右用同一裁框，每帧显示三次，静音，不生成中间姿势。
- `render_cast_audio.gd` 只使用角色声道。旧路由和新路由各按同一时间表触发 9 个提示；`--cast` 比较整段响度和解码真峰值。只降低较响的一段，不套压缩器，不改变各提示间的强弱。
- `render_impact_audio.gd` 固定播放八秒，保留实际音效池、各声部音量和音高变化，关闭配乐及人声。在改动前后用同一脚本分别写入 `/tmp/eb-hits-old.avi` 和 `/tmp/eb-hits.avi`。运行 `uv run --no-project --with imageio-ffmpeg python -B tools/export_impact_audio.py /tmp/eb-hits-old.avi /tmp/eb-hits.avi /tmp/impact-compare.mp3`。只给较响的一段施加固定衰减，不逐击压平动态；成片再测两段响度与真峰值。
- `test_cut_flow.gd` 从图鉴试战送入闪避、格挡和 22 次划击。`export_cut_flow.py` 只去掉换装菜单，输出[六场原声](screenshots/m35/cut-flow.mp4)。如需[同帧对照](screenshots/m35/cut-flow-compare.webp)，改动作前用不同前缀（如 `/tmp/eb-old`）先录一遍，改后导出时加 `--before /tmp/eb-old`。两次日志中的动作标记和绘制帧号必须全部相同。动图每两帧取一帧，按原速播放。未将原始 AVI 放进仓库。
- `render_sword_forms.gd` 从试战设置送入触摸事件，检查首帧、来刀、接触、失衡和倒地。`export_sword_forms.py` 保留四名圣骑从开场到倒地的过程，后五场从反击机会、蓝圈或起笔前最多一秒开始。输出[九场原声](screenshots/m35/sword-forms.mp4)、[起手](screenshots/m35/sword-forms.webp)、[收势](screenshots/m35/finish-beats.webp)和[配装](screenshots/m35/counter-loadout.webp)。复查其他画幅时去掉 `--write-movie` 和 AVI 路径，分别换成 `1024x768` 配 30 fps、`1560x720` 配 120 fps，另设日志和截图目录。
- `render_weapon_elements.gd` 沿用 `test_element_exchange.gd` 的八场开局和 72 个观察点。`export_elements.py` 截取每场最后 288 帧，另加敌我配装说明。输出 [38.4 秒视频](screenshots/m35/weapon-elements.mp4)、[同招换盾](screenshots/m35/element-guard.webp)和[反击与吸血](screenshots/m35/weapon-elements.webp)。
- `render_live_modes.gd` 每个画幅取 19 张，检查侦查、装备、图鉴、手册、试炼、首胜和战记。
- `render_duel_camera.gd` 以原生视口触摸事件录制[八场应对](screenshots/m35/duel-camera.mp4)。取景脚本在 `--disable-render-loop` 下显式提交每一步画面，避免窗口被遮挡时只录到上一帧。去掉 `--write-movie` 及其参数可只取帧，输出路径后加 `hammer crown` 等场次名可局部复拍。导出需要完整八场；在各场内部核对开始、主特写、出手、首刀和收势的帧偏移。附加 `--wide` 时还检查两条录像的战果和攻防时刻是否相同，再生成[同屏开关对照](screenshots/m35/duel-camera-compare.mp4)，只用右侧录制的原声。
- `test_counter_rush.gd` 从静止转台开始，再经试战入口承受三击、闪避三套攻击并反击。`export_counter_rush.py` 对照实际截图检查视频帧号后按原速剪出[完整演示](screenshots/m35/counter-rush.mp4)。若有沿用同一套输入与标记的旧版录制，追加 `--before /tmp/eb-rush-old` 生成[原声对照](screenshots/m35/counter-compare.mp4)。复测 4:3 和 19.5:9 可去掉 `--write-movie` 及其参数，分别用 1024×768 / 30 和 1560×720 / 120。

`render_grips.gd` 默认写到 `user://grip_audit/`，可在命令后加 `-- /绝对路径`。`hands.png` 是角色正面、掌面、侧面、副手、蓄力和挥击；`weapons.png` 是 31 款武器；`shields.png` 比较普通手和巨手持盾的正反面；`helmets.png` 展示 4 套身体 × 8 种头盔基型的正背面。

`render_m35.gd` 默认采样菜单、全屏、图文切换、长兵器、六类进攻、暂停、选符、拼刀、突刺、法术、处决、战后结算和同一角色的属性暂分。输出路径之后加 `ui` 只复查菜单，加 `rooms` 采样二十处战点的对峙、转场、终结，`duels` 只取对峙。`codex` 复查入口、侦查与逐人动作。另用 `--resolution 1560x720` 或 `1024x768` 复查时请分开输出目录。

**重做 [界面对照](M35_REVIEW.md#ui-pass)**：先用相同的 `--resolution 1280x720 --fixed-fps 60 --disable-vsync --audio-driver Dummy` 分别执行 `render_m35.gd`（默认）、`render_live_modes.gd`、`render_m35.gd`（`codex`）、`render_exchanges.gd`（`ui`）和 `test_cut_flow.gd`。确认各自输出完整、无错误，再按下列次序传入 PNG 目录。对照的两个旧目录须在更改界面前用前两条取景脚本保留。只导出当前 29 张图时去掉 `--before` 及其两个参数；不需要录像时跳过第一条命令并去掉 `--tour` 及其参数。

```sh
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --log-file /tmp/eb-tour.log --write-movie /tmp/eb-tour.avi --script res://tests/render_armory_tour.gd
uv run --no-project --with pillow --with imageio-ffmpeg python -B tools/export_ui_review.py /tmp/eb-m35 /tmp/eb-modes /tmp/eb-codex /tmp/eb-exchanges-ui /tmp/eb-cuts --before /tmp/old-m35 /tmp/old-modes --tour /tmp/eb-tour --dest /tmp/eb-ui
```

`test_player_actions.gd` 用同一套 60 Hz 触摸输入做无头回归与原生回放。通过图鉴试战等级 16 的锈甲卫兵，保留初装、正常战斗充能和反击时限。录制时存下左右闪、举盾、三档连击首次顿帧与落地、必杀的截图。[主角实录](screenshots/m35/player-actions.mp4)截取试战的连续 840 帧，去掉启动菜单和退出画面，未插帧、变速或补音。[六帧对照](screenshots/m35/player-actions.webp)上排取本段，下排取城门整战。

`test_blade_response.gd` 按相同时间发送触摸事件。把无头命令的 `--fixed-fps 60` 分别改为 `30`、`120` 可检查一次渲染内的多个物理步以及一个物理步间的多次渲染。记录弹刀距离、回划次数、首次停顿时的姿势时钟、武器位置与血量。原生 [5 秒实录](screenshots/m35/blade-response.mp4)从试战开始取 300 帧。另有[调整前后原声](screenshots/m35/blade-comparison.mp4)：取两版 `test_player_actions.gd` 录像各自的 `[192, 372)` 帧，先旧后新，另加文字标明版本。两段都来自本项目。[测量方法](M35_REVIEW.md#blade-response)

`test_practice.gd`、`test_player_actions.gd`、`test_blade_response.gd` 和 `render_motion.gd` 需要带调试功能的 Godot。`render_motion.gd` 打开实际[试战界面](screenshots/m35/practice.webp)，比较五类首招预期时间与首次扣血帧，再查闪避砸地、连续三刀的接触和顿帧，以及城堡内的[十种转场](screenshots/m35/regroup.webp)。测试主动触发破防和生命阈值；[盾防对照](screenshots/m35/player-defense.webp)下排另预设最后一点盾耐久和满槽必杀，随后使用游戏内触摸按钮。把 `motion` 改为 `ui` 只拍设置和暂停界面。

`motion` 额外保存双刃与巨锤的两组序列。[出招对照](screenshots/m35/attack-tempo.webp)从 `*-swing-000.png` 到 `*-swing-110.png`，每两帧取一张，左右同步、半速播放，命中时间用日志帧号除以 60；[第三阶段](screenshots/m35/phase-three.webp)取 `assassin-cut-*`、`iron_golem-cut-*`，每三帧一张、每张 50 ms，按原速依次播放。两者均不插帧。

`render_exchanges.gd` 默认以种子 30 从新档步行至城门，向视口发送防守、点刺和反击手势，直至结算到内存存档。保留随机抽到的连招、正常血量和阶段。[城门整战](screenshots/m35/duel-voices.mp4)为完整 1,324 帧。`miss` 只预设站位至地牢魔像前，闪过首锤后不再输入，录至战败；[漏点对照](screenshots/m35/opening-miss.mp4)取前 270 帧。[九帧对照](screenshots/m35/openings.webp)取两次回放的原生截图，标题和绘制帧号在拼图时添加。

`--write-movie` 同步录制游戏混音和画面，AVI 转成 H.264 和 AAC，未后配音。去掉该选项与 AVI 路径，在截图输出目录后追加 `ui`，可单独检查[音量与字幕](screenshots/m35/voice-settings.webp)和[图鉴的闪后突刺示范](screenshots/m35/codex-opening.webp)。

`render_field_duels.gd` 复用中高阶配装的触摸输入，不直接指定姿势。保存备战、画符、举盾、首次接触、松盾和可招架场次的交锋前后帧，打印每场内的帧号、战斗时钟和几何间距。固定模拟时间步不能用于测帧率，`Dummy` 音频驱动也不能验收听感。

`render_spells.gd` 在测试档装备对应戒指，等待敌人蓄力，再把按键、笔迹和抬指送入游戏。默认在城门逐系取 8 帧，`tour` 换对手和机位；`motion` 改为隔帧取样，每系 39 帧，合计 312 帧。文件名为 `法术ID-帧号.png`，从画符开始计数。对照固定时刻可用 `render_m35.gd` 的默认模式：它直接施法，`spell_1_contact.png` 和 `spell_1.png` 分别取第 7 和第 15 个绘制帧。

`timing` 单独运行，固定种子 204 和元素之环。烈焰、寒冰分别打断城门守卫的第一次蓄力，从下一次起手算第 0 帧。每帧检查玩家生命，隔帧存图，每组 46 张。输出实际扣血帧，并检查它与蓄力时长加 55% 挥击时长的差距不超过一帧。[第 48 帧对照](screenshots/m35/ice-timing.webp)

几何测试检查三角形截面、指尖包围、握点随动、长柄副手偏移和盾把两端入板深度。它检验的是指定模型和采样动作，不是任意动画帧全身无相交的保证。

### 重新生成派生资源

灰钟城新增资源均已入库。仅修改动作、界面音效或原创面甲时才需要以下命令，取景与视频打包见[灰钟城录制流程](ASH_BELL.md#replay)。

```sh
uv run --no-project --with numpy --with scipy python -B tools/import/prepare_motion.py --check
uv run --no-project --with numpy --with scipy python -B tools/import/prepare_ui_audio.py --preview /tmp/eb-ui.wav
uv run --no-project --with numpy python -B tools/import/forge_helmets.py
godot --headless --path . --import
```

打击音库已经入库。复建时按[录音清单](../assets/ASSETS_CREDITS.md#duel-foley--cc0-recordings-and-original-sound-design)取五份 ZIP 和一份 7z，保持同目录，不混入其他素材。命令中的包名可换成实际下载名。7z 使用 `bsdtar` 读取，也可传入解压后的 `hits/` 目录。保留 `impacts.wav.import` 的 `compress/mode=0`，关闭剪边、重采样和单声道转换，确保切点不变。

```sh
uv run --no-project --with soundfile==0.13.1 --with scipy python -B tools/import/prepare_impacts.py /录音目录/*.zip /录音目录/*.7z
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 --script res://tests/test_impact_audio.gd
```

语音已入库，运行游戏不需要联网。如需重做，把[录音清单](../assets/ASSETS_CREDITS.md#duel-voices--edited-from-cc0-recordings)中的原始人声 WAV、`yelling sounds.zip`、`Voice Effects Zombie-Skeleton-Monster Human Male.zip`、`breathing tired.wav`、`ghostbreath.flac`、`evil_cackle_laugh_1.ogg` 和 `laugh-evil-1.ogg` 放在同一目录（后者下载网址末尾的 `_0` 不保留）。其余三份素材作为位置参数传入。使用现有 `gate_grind.ogg`，保留 `cast.wav.import` 的 `compress/mode=0`，关闭剪边、重采样和归一化。第一行仅在需要复建旅人回应和旧版对照时执行，依赖原有两个 `demon_*.mp3`。

```sh
uv run --no-project --with soundfile==0.13.1 --with scipy tools/import/prepare_voices.py /录音目录
uv run --no-project --with soundfile==0.13.1 --with scipy python -B tools/import/prepare_cast.py /录音目录 /录音目录/bear.zip /录音目录/t-rex_calls.mp3 /录音目录/kenney_voiceoverFighter.zip
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 --script res://tests/test_exchanges.gd
```

敌人的强弱曲线随音库重算。若改动旅人的两句回答，需要同步 `duel_voice.gd` 中的重音时刻，重录有声回放检查回答是否抢拍。

本轮新增的 18 件装备已在仓库中，无需重新下载。如需从[授权与下载清单](../assets/ASSETS_CREDITS.md#additional-m35-assets-included-in-the-totals-above)重建，把对应源文件按原始 slug 命名放进独立目录，运行 `python3 tools/import/prepare_gear.py /源文件目录`（需 Pillow），再导入 Godot。脚本只接受内嵌贴图，将大图缩到 512px、旧化清洁表面并移除部分展示底座与冲突握把。若上游网格改变，须复核切面和部件范围。四件环境 GLB 不经过这个脚本。

`tools/paint_overlook.py` 用固定种子生成天空、建筑、旗帜和薄雾，并使用现有的 CC0 Cobblestone Floor 001 三张贴图绘制石坪。物品 ID、网格、配色或检视台光照变动后重烘图集；增加文案字符后重新生成两种字体子集。字体命令需要 `gh` 和 Python `fonttools`（本次用 4.69.1），只在重新生成时联网，游戏不依赖这些工具。保留生成结果、许可及 `.import` 文件。

```sh
uv run --no-project --with numpy --with pillow python -B tools/paint_overlook.py
godot --path . --audio-driver Dummy --resolution 768x576 --fixed-fps 60 --script res://tools/render_gear_thumbnails.gd
godot --path . --audio-driver Dummy --resolution 512x512 --fixed-fps 60 --script res://tools/render_enemy_portraits.gd
gh api -H 'Accept: application/vnd.github.raw+json' repos/google/fonts/git/blobs/fb0637bafbcd804fe32152370a1225990745b4bc | python3 tools/build_ui_font.py
gh api -H 'Accept: application/vnd.github.raw+json' repos/google/fonts/git/blobs/eab063faf229160a52d3760f5555150e4eb9e5bf | python3 tools/build_ui_font.py
godot --headless --path . --import
```

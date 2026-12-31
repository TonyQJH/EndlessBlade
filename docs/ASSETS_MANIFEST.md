# EndlessBlade（永劫之刃）— M3.5 资产与适配清单

> **统计口径**：146 件是装备条目数，不是独立模型数。54 件武器、29 面盾、31 顶盔分别使用 31、9、8 个 GLB；头盔另有 6 种程序化附件。9 件盔甲复用 4 套玩家身体，23 枚戒指采用程序化戒圈与宝石。具体外观与数值见 `src/core/item_catalog.gd`，模型尺寸与敌方装配见 `src/core/asset_registry.gd`。各条目所列角色为档案示例，不代表已经在地图出场。
>
> **来源与范围**：模型、音频和纹理的 CC0 来源及界面字体的 OFL 许可见 [ASSETS_CREDITS.md](../assets/ASSETS_CREDITS.md)。握姿、盾把、动作、夜空、火焰及部分音效由本项目生成。未使用商业游戏的提取资产。入库或有战斗档案不代表剧情已开放；安卓帧率和包体需在真机导出后测量。

运行覆盖见 [M3.5 复查](M35_REVIEW.md)和[逐人装备、动作及音源清单](m35-opponents.txt)。目前地图 10 个固定对手覆盖五类招式；11 套身体中，9 套可在地图或玩家穿戴中看到，翼魔和机甲可在图鉴中演示和调试试战，未布置地图遭遇。两份独立走跑动画是备用文件；现役骨骼由 `EBSkinnedRig` 程序驱动。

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
| 12 | `anim_walk.glb` & `anim_run.glb` | 走路/冲刺动作参考，未接入运行时 | VibeAssets `cy69g7t2a0` / `vb5npv0n6u` (CC0) | 165 KB | 备用 |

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

## 四、头盔库（8 款模型，31 个装备条目）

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

## 七、音频（30 个基础文件、31 条角色声轨，另有运行时合成音效）

| 分类 | 文件 (`assets/audio/cc0/`) | 用途 | 来源 | 状态 |
|---|---|---|---|---|
| 剑斗核心 | `parry_ring.mp3` / `armor_hit.mp3` / `flesh_hit.mp3` / `sword_whoosh.mp3` / `heavy_whoosh.mp3` / `stab_swish.mp3` | 招架金属长鸣、板甲命中、肉体斩击、轻重挥砍、突刺 | VibeAssets Swordopus (CC0) | `[x]` 已入库 |
| 怪物与人声 | `demon_roar.mp3` / `demon_howl.mp3` / `grunt_attack.mp3` / `grunt_pain.mp3` / `punch_thud.wav` | 巨兽咆哮和亡灵嚎叫的合成底层、挥刀呐喊、受击闷哼、重拳顿击 | VibeAssets (`pknjjavj12`/`ya6b7su0e1`/`6xdsnxfatd`/`nkhyvoyy09`/`vu1rwpe16f`) | `[x]` 已入库 |
| 魔法采样 | `spell_fire.mp3` / `spell_shock.mp3` / `spell_ice.ogg` / `spell_heal.ogg` | 火、雷、冰、治疗 | VibeAssets、rubberduck | `[x]` 已入库 |
| 行走与装备 | `footstep_stone.ogg` / `footstep_stone_alt.ogg` / `equip_metal.ogg` / `ui_click.ogg` | 交替脚步、换装、选项和物品选择 | Kenney | `[x]` 已入库 |
| 城堡交互 | `chest_open.ogg` / `coin_clink.ogg` / `gate_grind.ogg` / `potion_pickup.wav` / `potion_drink.wav` | 开箱、拾金、开门、拾取和饮用药水 | Kenney、bonebrah、qubodup | `[x]` 已入库 |
| 盾牌 | `shield_metal.ogg` / `shield_crack.ogg` | 格挡时叠加顿击，破盾时播放木材断裂声 | rubberduck | `[x]` 已入库 |
| 程序合成 | 无独立音频文件 | 毒、盾、光、暗各有独立施法音，另有画符聚能与法术接触声；闪避、必杀、盾击、冲撞、重物落地、元素穿盾、拼刀连点与破绽提示 | `src/audio/sfx_synth.gd` | 运行时生成 |
| 配乐与胜利号角 | `bgm_menu.mp3` / `bgm_battle.mp3` / `bgm_boss_epic.mp3` / `sfx_victory.mp3` | 探索、普通战、Boss 战切换循环曲，胜利时单次播放号角 | VibeAssets (`tfx956u4jn`/`ym0ar94ejb`/`j50jwl8ag7`/`pgd0maqxl9`) | `[x]` 已入库 |

`assets/audio/voices/` 另有 31 条 32 kHz 单声道 Vorbis：10 条异语短句、21 条发力、受击、倒地与非人声。`src/audio/duel_voice.gd` 将其分配给 8 组声音角色，单独播放并按台词时间切换字幕和说话者。显著人声期间配乐最多降低 6 dB，不修改保存音量。素材来源见[三套开放录音及剪辑方法](../assets/ASSETS_CREDITS.md#duel-voices--edited-from-cc0-recordings)。

---

## 八、角色、装备与战斗界面

- 探索时打开角色装备、属性加点、铁匠铺、图鉴和设置与存档。背包与商店共用一套检视台，单品和角色均可拖动。试装在独立骨架上操作，用 `preview_stats()` 计算整套数值，包括抗性覆盖和法术升降。只检视盔甲时使用垂手姿势和原始手指，不装配武器或盾。戒指按法术数量、类型和等级生成镶座和切面宝石。
- `assets/ui/armory.webp` 为 2048×1280 透明图集，每格 128×128，`armory.tres` 保存 146 个物品 ID。来自游戏自己的 3D 检视台，列表没有逐行运行 3D 视口。`assets/ui/citadel-sc.ttf` 为 Noto Sans SC 的静态子集，字体许可在 `assets/ui/OFL.txt` 和字体元数据内。
- `assets/ui/opponents.webp` 为 896×640 透明头像图集，7 列 × 5 行，每格 128×128；`opponents.tres` 按 ID 索引。仅选中的对手加载到独立转台，退出图鉴后停止演示和渲染。演示沿用战斗的动作和出招音色，后撤水平距离按台面半径缩短。
- `src/core/duel_motion.gd` 由角色实际高度、兵器和连段位置计算出招节奏；`src/characters/regroup_pose.gd` 生成五类对手各两种转阶段动作和玩家的应对姿势。双刃只换刃迹与预警的采样挂点。入场、砸地、受击和倒地沿用已装配的身体与武器，无新增动作文件。
- 正式战斗暂停仅保留继续、重开、撤退、声音与视角反转。调试版「图鉴 → 试战设置」可选临时装备、对手等级与开场，暂停能切换半速。试战借用城门地面，在独立战斗引擎与临时对手上运行，退出后恢复原状态。交易与角色指令还会在 `src/main.gd` 校验当前状态。战斗图标由 `src/ui/ib_icons.gd` 绘制。
- `src/ui/effect_glyph.gd` 绘制 8 个元素图标、8 个符文、6 个副词条标记。手绘提示直接使用识别器的笔迹模板，白点为起笔位置。侦查面板以战斗相克与抗性规则计算弱点。
- `src/combat/hit_vfx.gd` 使用一个 `MultiMesh` 承载兵器火星和必杀闪光，最多同时 10 次爆发、200 个几何片。`src/world/torch_flame.gdshader` 的火焰附着在火把焰口，`src/ui/armory_stage.gdshader` 使用现有石墙贴图生成检视台背景。
- `src/combat/spell_vfx.gd` 按手、躯干、盾面及脚下位置组织法术。`spell_batch.gd` 生成一张 192×192 无缝噪声纹理与六棱冰晶网格，两批 `MultiMesh` 最多容纳 192 个面片、24 枚冰晶。八系共用 `spell.gdshader` 和一盏无阴影灯，不额外下载贴图、逐粒子建节点或读取屏幕。只有取景脚本在帧渲染结束后读回图像。

## 九、导入与复查

角色没有独立指骨。`tools/import/grip_pose.gd` 根据每套手部的绑定姿势卷曲手指、校正权重并保存手掌局部坐标。`tools/import/fit_gear.gd` 处理过粗的柄、交叉双枪及角冠。源 GLB 保持不变，提交时须同时保留 `.glb.import` 与导入脚本。修改导入脚本后，在 Godot 的文件系统中选中关联 GLB 并执行「重新导入」，仅重跑游戏不会更新旧缓存。

在仓库根目录使用 Godot 4.8：

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_duel_integration.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_duel_framing.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_enemy_codex.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_practice.gd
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

`test_enemy_codex.gd` 默认只检查；末尾追加 `-- --record` 才会在通过后重写 `docs/m35-opponents.txt`。`test_touch_edges.gd` 使用指定尺寸的视口、模拟的安全区和系统挂起通知。`test_veteran_run.gd` 是两套预设存档的实战输入回放，`test_economy_cycles.gd` 是结算模拟，两者不能合并为通关次数。

以下命令需要图形设备，不使用真实存档：

```sh
godot --path . --audio-driver Dummy --resolution 800x800 --fixed-fps 60 --script res://tests/render_grips.gd
godot --path . --audio-driver Dummy --resolution 1920x1080 --fixed-fps 60 --script res://tests/render_m35.gd -- /tmp/eb-m35
godot --path . --audio-driver Dummy --resolution 1280x720 --fixed-fps 60 --script res://tests/render_m35.gd -- /tmp/eb-rooms rooms
godot --path . --audio-driver Dummy --resolution 1920x1080 --fixed-fps 60 --script res://tests/render_m35.gd -- /tmp/eb-codex codex
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --script res://tests/render_motion.gd -- /tmp/eb-motion motion
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --write-movie /tmp/eb-exchanges.avi --script res://tests/render_exchanges.gd -- /tmp/eb-exchanges
godot --path . --audio-driver Dummy --resolution 1440x810 --disable-vsync --fixed-fps 60 --script res://tests/render_field_duels.gd -- /tmp/eb-live
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --script res://tests/render_spells.gd -- /tmp/eb-spells motion
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --script res://tests/render_spells.gd -- /tmp/eb-spells-tour tour motion
godot --path . --audio-driver Dummy --resolution 1280x720 --disable-vsync --fixed-fps 60 --script res://tests/render_spells.gd -- /tmp/eb-ice timing
```

`render_grips.gd` 默认写到 `user://grip_audit/`，可在命令后加 `-- /绝对路径`。`hands.png` 是角色正面、掌面、侧面、副手、蓄力和挥击；`weapons.png` 是 31 款武器；`shields.png` 比较普通手和巨手持盾的正反面；`helmets.png` 展示 4 套身体 × 8 种头盔基型的正背面。

`render_m35.gd` 默认采样菜单、六类进攻、拼刀、突刺、法术、处决、战后结算和同一角色的属性暂分。输出路径之后加 `ui` 只复查菜单，加 `rooms` 采样十处战点的对峙、转场、终结，`duels` 只取对峙。`codex` 每次输出 87 张：入口与侦查、35 人的待机与蓄力、6 人的出招与收招、后撤暂停及侧面落地和前冲。另用 `--resolution 1560x720` 或 `1024x768` 复查时请分开输出目录。

`test_practice.gd` 和 `render_motion.gd` 需要带调试功能的 Godot。后者打开实际[试战界面](screenshots/m35/practice.webp)，比较五类首招预期时间与首次扣血帧，再查闪避砸地、连续三刀的接触和顿帧，以及城堡内的[十种转场](screenshots/m35/regroup.webp)。测试主动触发破防和生命阈值。把 `motion` 改为 `ui` 只拍设置和暂停界面。

`motion` 额外保存双刃与巨锤的两组序列。[出招对照](screenshots/m35/attack-tempo.webp)从 `*-swing-000.png` 到 `*-swing-110.png`，每两帧取一张，左右同步、半速播放，命中时间用日志帧号除以 60；[第三阶段](screenshots/m35/phase-three.webp)取 `assassin-cut-*`、`iron_golem-cut-*`，每三帧一张、每张 50 ms，按原速依次播放。两者均不插帧。

`render_exchanges.gd` 在城门、庭院和地牢预设站位、开场连招及后两场的生命阶段，向实际视口发送防守、点按蓝圈、反击手势。`--write-movie` 同步录制游戏混音和画面；去掉它并在输出目录后追加 `ui`，可单独检查[音量与字幕](screenshots/m35/voice-settings.webp)和[图鉴蓝圈](screenshots/m35/codex-opening.webp)。[有声实录](screenshots/m35/duel-voices.mp4)由 AVI 转成 H.264 和 AAC，未后配音。

`render_field_duels.gd` 复用中高阶配装的触摸输入，不直接指定姿势。保存备战、画符、举盾、首次接触、松盾和可招架场次的交锋前后帧，打印每场内的帧号、战斗时钟和几何间距。固定模拟时间步不能用于测帧率，`Dummy` 音频驱动也不能验收听感。

`render_spells.gd` 在测试档装备对应戒指，等待敌人蓄力，再把按键、笔迹和抬指送入游戏。默认在城门逐系取 8 帧，`tour` 换对手和机位；`motion` 改为隔帧取样，每系 39 帧，合计 312 帧。文件名为 `法术ID-帧号.png`，从画符开始计数。对照固定时刻可用 `render_m35.gd` 的默认模式：它直接施法，`spell_1_contact.png` 和 `spell_1.png` 分别取第 7 和第 15 个绘制帧。

`timing` 单独运行，固定种子 204 和元素之环。烈焰、寒冰分别打断城门守卫的第一次蓄力，从下一次起手算第 0 帧。每帧检查玩家生命，隔帧存图，每组 46 张。输出实际扣血帧，并检查它与蓄力时长加 55% 挥击时长的差距不超过一帧。[第 48 帧对照](screenshots/m35/ice-timing.webp)

几何测试检查三角形截面、指尖包围、握点随动、长柄副手偏移和盾把两端入板深度。它检验的是指定模型和采样动作，不是任意动画帧全身无相交的保证。

### 重新生成派生资源

语音已入库，运行游戏不需要联网。如需重做，把[所列音源](../assets/ASSETS_CREDITS.md#duel-voices--edited-from-cc0-recordings)的原始 WAV 和两个未解压的 ZIP 按原文件名放在同一目录。保留项目现有两个 `demon_*.mp3`，在仓库根目录运行：

```sh
uv run --no-project --with soundfile==0.13.1 --with scipy tools/import/prepare_voices.py /录音目录
godot --headless --path . --import
```

如改动音节长度，需同步 `duel_voice.gd` 中的重音时刻，重录有声回放检查回答是否抢拍。

本轮新增的 18 件装备已在仓库中，无需重新下载。如需从[授权与下载清单](../assets/ASSETS_CREDITS.md#additional-m35-assets-included-in-the-totals-above)重建，把对应源文件按原始 slug 命名放进独立目录，运行 `python3 tools/import/prepare_gear.py /源文件目录`（需 Pillow），再导入 Godot。脚本只接受内嵌贴图，将大图缩到 512px、旧化清洁表面并移除部分展示底座与冲突握把。若上游网格改变，须复核切面和部件范围。四件环境 GLB 不经过这个脚本。

物品 ID、网格、配色或检视台光照变动后重烘图集；增加文案字符后重新子集化字体。字体命令需要 `gh` 和 Python `fonttools`（本次用 4.60.2），只在重新生成时联网，游戏不依赖这些工具。保留生成结果、许可及 `.import` 文件。

```sh
godot --path . --audio-driver Dummy --resolution 768x576 --fixed-fps 60 --script res://tools/render_gear_thumbnails.gd
godot --path . --audio-driver Dummy --resolution 512x512 --fixed-fps 60 --script res://tools/render_enemy_portraits.gd
gh api -H 'Accept: application/vnd.github.raw+json' repos/google/fonts/git/blobs/fb0637bafbcd804fe32152370a1225990745b4bc | python3 tools/build_ui_font.py
godot --headless --path . --import
```

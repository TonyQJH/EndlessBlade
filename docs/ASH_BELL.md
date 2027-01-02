# 黄金高塔 · 血脉主线试玩与复测

2027-01-02，Godot 4.8 stable。以下是本地试玩构建的结果，不是三端正式发行。先看[游戏入口](../README.md#本地试玩)、[构建办法](BUILD.md)或[未完成的实机与真人验收](../TODO.md#pre-m4)。

## 第一次进城

选择「开始旅程」和一个空槽，为家族血脉起名。姓名为 1 至 12 个字符，出现在血脉木牌、台词、标题卡、存档和生命条。已有存档可继续、改名、重看；旧档缺失的剧情标记按已有进度安全迁移，不会重置角色。读取失败的槽位不可覆盖。

片头 `intro` 展示初代先祖步入黄金王座厅、与不死之王及暗黑骑士对峙，随后无缝切入**暗黑骑士王座实战教学**（依次教授举盾、烈焰穿盾、闪避、招架、三连反击、换盾整备与抗性实测，不花金币不发经验）。完成教学后自动播放 `sacrifice`：先祖被不死之王以永劫之刃处决并汲取血脉 → **「二十年后 · 第 1 代血脉」**标题卡 → 后裔站立在城门吊桥前。回到城堡后在「旅程」页可重练、改名、查看[当前路线](screenshots/m4/chart.webp)并逐章重播已解锁的全部 12 段 3D 实景过场，回看不改变选择、不再结算。

- [十二章过场实拍总览](screenshots/m4/bloodline-cutscenes.png) · [全新城堡地标](screenshots/m4/citadel-landmarks.png) · [王座四阶段跃下](screenshots/m4/king-throne-leap.png) · [零号机甲落地](screenshots/m4/cutscene-mech-slam.png)
- [探索与沉渠客原声](screenshots/m4/waterway.mp4)：走跑、拾金、开箱、买剑、下井、双刃交锋。画符与必杀分别在约第 22 和 32 秒；看左上角的「本场已用」。
- [商店与操作音试听](screenshots/m4/workshop.mp3)：依次为打开、聚焦、轻按、翻页、选中、返回、确认、购买、购买并装备、出售、装备、精通、拒绝、启程与抵达。

## 选路、地标与十二章过场

城堡在保留全部 18 个可保存分区、20 处战点与 50 个交互点的基础上，新增合批哥特建筑层 `citadel_landmarks.gd`：护城溪流与吊桥双箭塔门楼、列柱雕像庭院、三跨深渊石拱长桥与中门巨楼、视觉雕刻石梯、12 边形圆形深井中庭、彩绘花窗与鎏金旭日屏黄金王座大殿、白色方尖碑同心符文圆阵与七座发光古科技重生培养舱密室。城门正路与东廊钟楼、枯井地牢/西渠矿道/升梯双捷径可自由组合。

<details>
<summary>首胜后怎样触发全息反转、插剑解封与进入新周目（有剧透）</summary>

1. 首次击败王座外场暗黑骑士触发 `gatekeeper`，开启黄金内殿；挑战不死之王触发 `king_rise`（王从黄金王座坐姿起身、蓄力、高抛物线腾空劈跃并重砸红毯）。血量压至 2/3 时可选「跪降，效忠于王」触发暗黑结局 `pledge`（单膝受封立于王座侧，保留伤势返回王座前，仍可再战）；拒绝则进入末段断钟台换场拔出绯红巨剑。正轮败给王触发 `return`（处决汲取血脉 → 「二十年后 · 第 N 代血脉」重返城门）。
2. 正轮首胜弑王触发 `crown`：不死之王留下警告，主角触动黄金王座扶手暗格的古科技面板，穹顶降下**三维旋转全息星球与轨道星图**，指向地底白色方尖碑并解锁永劫之刃。可直接购买，也可在**同一轮**攻下东廊钟楼与西渠蓄水厅收集两块远古铭铁，到方尖碑免费铸剑（每周目限一次）。
3. 在地底白色方尖碑确认后播放实景动画 `altar`：双手将永劫之刃插入方尖碑剑槽 → 能量波爆发 → 三条发光能量回路贯通无名者前庭 → 灰烬、惊雷、长夜三道封室铁栅齐升。焚契双刃、雷砧巨匠、蚀光执事可任选顺序击败，分别掉落龙古鳞戒、龙骨御魔盾、龙古炽焰剑。
4. 斩杀第三名不朽守卫触发 `vault_open`：第四巨门解封，露出泛着幽绿冷光的重生密室。挑战零号机甲播放 `mech_drop`（掠过七座培养舱、机甲空降液压砸地）；击倒机甲后无缝播放 `mech_eject`（机甲崩毁、叛誓先祖踏出残骸揭露当年跪降效忠并世代借血脉淬剑的真相），随后延续残血、盾防与大招消耗直接进入第二战。双胜合并写入存档后播放真结局 `release`：挥剑斩断主能源柱、七座培养舱逐一熄灭、破晓离开高塔并浮现 **「终章？」** 标题卡。
5. 「旅程」中二次确认 NG+ 会保留姓名、等级、经验、属性、解锁和战记，清空金币、重置装备及精通，发回初装，下次精通需求翻倍，开放 8 件货品。
6. 同页可独立确认负轮回。角色借用锁定暗黑套装，保留出发时的原配装。只有胜王才向下一层推进，战败不自动深入。负十轮永久开放 5 件暗黑货品。

</details>

<a id="giants"></a>
## 巨型敌人怎么接

[四段原声实战](screenshots/m4/giant-duels.mp4)：长桥压身避斧、反向招架、侧闪重砸；井底格挡火锤、让过空手拳；升降厅重盾连击；机甲后撤冲撞。前三段在地图上指定连招，最后一段用图鉴的第二阶段试战。动作、划动、伤害、招架停顿和声音都来自同一局的游戏时钟。

- **冷白的横扫**：双向箭头一亮就能划，不必划在箭头上。向左向右均可。默认开放时间为蓄力的最后 70%，上限 320 ms，直到有效段的实际命中点。例：蓄力 0.60 秒、挥击 0.22 秒，能接的时间从 281 ms 增至 441 ms。只对当下可接的方向认 28 画布像素短划，偏差至多 48°；不改变普通挥击和折返连击距离。
- **重砸、拳击、冲撞**不能招架。琥珀色可举盾，红色必须闪。横扫躲开后会从身前扫过，不再触发砸地效果。重砸先经过原站位，挥空才落地，不再造成第二次伤害。
- **保留挑战**：在[设置](screenshots/m4/assist.webp)关闭「宽松招架」，隐藏双向提示，恢复 160 ms 的提前量、35° 容差和 48 画布像素划距。两档的「精准招架」均为距命中不超过 85 ms、偏差不超过 14°，不增加伤害或破防时长。

[兵器轨迹检查](../tests/test_titan_stroke.gd)在 30、60、120 Hz 下分别检查七名巨型敌人和重盾组。沿真实骨架和兵器线段采样：巨型横扫、重砸闪空后，测得兵器至头部参考点最近约 31 cm；四种主角兵器接住横扫时，交锋点到兵器轴线的最大间隙约 11.4 mm。它们是参考点、线段的几何检查，不等同于全网格碰撞测试。[触屏与鼠标](../tests/test_parry_input.gd)重放包括反向短划、滑出盾牌、方向错误、红光和切换设置。检查连招时额外采样了两只手跨越相邻动作的第一帧。

## 战斗和动作

- 必杀旧逻辑每次完整命中回 8 点，眩晕中的 13 刀足够再蓄满。现在所有来源共用单场消耗记录，包含招架、闪避、受击、格挡、穿盾与突刺。跨阶段或机房换人不重置；整场重试、新对局才重新开始。
- 世界敌人以原始生命为基数，等级 1 不加成，2–21 级每级加 3%，22–81 级每级加 1%，随后封顶。一般首领增量减半，最后的刻名人另有镜像曲线。升级、付费精通后立刻刷新未打战点，不叠乘、不重抽抗性。调试试战指定等级和试炼站数仍可作固定基准。
- 画符时蓄力、挥击、收招和判伤一起降至 80%，法术释放后短暂以 88% 运行 0.32 秒。计时器按实际跨过的阶段分段处理，受击或主动改防会中止画符。没有改全局时间倍率，连闪破防和寒冰术仍有各自的规则。
- [动作取景](screenshots/m4/motion.webp)从上至下为步行、冲刺、剑盾回切、双刃换手、长柄突刺、重盾前顶、主角反手切。运行时采样 [18 段 CC0 动作、198 条轨道](../assets/motion/SOURCES.md)，按人物身高和实际骨长重定向。脚步声接在足跟着地帧；推墙时依据真实位移停止步态。持械时限制手背弯曲、肘部翻转和两手握距，不靠拉长兵器接上目标。
- 新增 7 份独立战斗档案，分别为执灯卫、铸钟师、沉渠客、捞骨人、背潮巨人、缄声祭司与凿碑人。六个区域战点跨轮换人。轮换池共 27 人，加原 8 名普通守卫、7 名首领，合计 [42 人](m35-opponents.txt)。这是 42 个装配与招式组合，**不是 42 套独立蒙皮**。
- `EBGlbRigAdapter` 只接受能解析双手、头和胸部的导入场景；先验证挂点与指定动画，再替换模型。保留已有装备、挂点与刃段标记。绑定偏移由导入时的握姿或显式局部变换提供。骨名兼容不代表任意模型无需重新校准。实装仍用 11 套蒙皮；[三件原创面甲](../tools/import/forge_helmets.py)提升主角及内外殿首领细节，没有替换整套角色身体。

## 验证依据

- **本地全量**：`python3.12 tools/verify_game.py` 通过 50 / 50 套、40,883 项基准检查，另 32 / 32 次跨帧率回放通过（共 82 次运行）。覆盖 60 Hz 全量和 16 套 30 / 120 Hz 复查。
- [主线触控回放](../tests/test_ash_journey.gd)：从正式场景选空槽、输入姓名、自然播放片头、跳过教学、走井道首胜。第二轮走西渠、返城矿道和东廊，铸剑并装备，打完三印和双首领，冷启动续档后确认 NG+。不改人物站位、伤害、金钱、门禁和胜负。固定种子 204，结局存档为 11 级、563,533 G、19 胜、164 次招架、98 次闪避和 19 次必杀。机房算一胜。自动输入知道来招，不能据此推断真人难度。
- [阶段与拒写](../tests/test_campaign.gd)：定点构造关键命中，验证命名失败、改名、剧情回看、守门战拒写和重试、王座换场、铸剑拒写、三次首次奖励、机房第二战战败与重试、结局拒写、负向与 NG+ 取消及确认。重置城堡保留已见的往事，NG+ 重新解锁。另有临时磁盘测试，检查旧档、备份、坏档保护、切槽和保存拒绝。原始玩家存档不用于测试。
- [走路与门禁](../tests/test_castle_routes.gd)：实走地板、坡道、捷径、九条通道和封室，逐项验证落点、胶囊体与关门碰撞。实拍发现西渠入口正对吊笼，已移出通道并为暗处补光。试玩日志中的 `duel_feedback.gd` 极短划痕退化为线，现跳过亚像素多边形。
- [持械采样](../tests/test_arm_motion.gd)：30/60/120 Hz 分别采样 105,334、207,746、413,706 次，未检测到拳峰指回前臂；三档中长柄前手最大轴向目标偏差约 1.50 mm。新三叉戟早期回扫时上臂单帧转过 107°，延长收杆和横扫后通过原有门槛。采样不能证明所有组合都不穿插。
- [试炼界面](../tests/test_trial_circuit.gd)：从第一站连胜至 21，实际换三槽、包扎、添烽、第八站暂停恢复，剩余生命 1,942 / 2,820、余火 10。另有 [36 站引擎回放](../tests/test_trial_run.gd)，覆盖完整首轮与下一轮开场。独立校场按局创建；允许在本次运行中离开菜单后继续，主动撤退、切换角色或退出应用不保存试炼局。这防止将单局资源写进角色账本，跨启动续玩仍需单独的战间存档设计。
- [音画与构建](BUILD.md)：三段录像和 UI 样音核对时长、帧数与峰值，非真人耳机或外放试听。工作流用 actionlint 校验，未在远端运行。Mac 实际启动与 Windows/Android 的静态验包分开。早期 `--quit-after` 强制中止偶发遗留两个 MP3 播放对象；最终启动探针验证真实标题与输入归属，并通过正常关窗流程释放音频。仍待其他设备、真人手感和发行资格确认。

### 设计参考

巨型挥击参考 [Derek Daniels 的攻击动作分解](http://www.derekdaniels.com/attack-animations-part-1)与 [Rashed Hindash 的锤击练习](https://rashedhindash.github.io/tutorials/foundation/hammer-strike/)，重点是先读出蓄力方向、髋肩先行、锤头滞后以及命中和挥空的收力差异。招架参考 [ChAIR 的触屏防守说明](https://www.pocketgamer.com/infinity-blade/chair-publishes-hints-tips-and-tricks-for-iphone-sword-fighter-infinity-blade/)和 [Jeff Magers 关于单独调整招架时限的访谈](https://www.pcgamer.com/star-wars-is-for-everyone-how-fallen-order-adds-difficulty-options-to-dark-souls-inspired-combat/)。本次放宽的是反应时间与输入容差，没有降低敌人生命或扩大精准档。

参考 [ChAIR 关于战斗间歇与节奏的访谈](https://www.gamedeveloper.com/design/-i-infinity-blade-i-a-new-era-of-games)及[触控导航访谈](https://toucharcade.com/2010/11/15/infinity-blade-interview/)，以短促可中断的拾取、可跳过的乘梯分隔战斗。参考[宫崎英高关于探索顺序和绕路的访谈](https://blog.playstation.com/2022/01/28/an-interview-with-fromsoftwares-hidetaka-miyazki/)，把绕行出口接回旧地标。故事、场景、镜头、手势数值与模型装配为本项目设计，不使用商业游戏的剧情、画面或提取资产。

<a id="replay"></a>
## 复跑与录制

在仓库根目录运行。`--fixed-fps` 指模拟步长；录像帧率不是热机性能。`render_campaign.gd` 需要原生图形设备，临时目录需要容纳 AVI 和逐帧图片。

```sh
godot --headless --path . --import
python3.12 tools/verify_game.py --jobs 5
godot --headless --fixed-fps 60 --script res://tests/test_ash_journey.gd
godot --headless --fixed-fps 60 --script res://tests/test_trial_circuit.gd
godot --path . --resolution 1280x720 --fixed-fps 60 --disable-render-loop --disable-vsync \
  --write-movie /tmp/eb-ash.avi --log-file /tmp/eb-ash.log \
  --script res://tests/render_campaign.gd -- /tmp/eb-ash frames
godot --path . --resolution 1280x720 --fixed-fps 60 --disable-render-loop --disable-vsync \
  --write-movie /tmp/eb-giants.avi --log-file /tmp/eb-giants.log \
  --script res://tests/render_giant_duels.gd -- /tmp/eb-giants frames
godot --fixed-fps 60 --resolution 384x384 --audio-driver Dummy \
  --script res://tests/render_motion_library.gd -- /tmp/eb-motion.png
uv run --no-project --with scipy python -B tools/import/prepare_ui_audio.py \
  --dest /tmp/eb-ui --preview /tmp/eb-ui.wav
uv run --no-project --with imageio-ffmpeg --with pillow python -B tools/export_campaign.py \
  /tmp/eb-ash --motion /tmp/eb-motion.png --sounds /tmp/eb-ui.wav --giants /tmp/eb-giants
```

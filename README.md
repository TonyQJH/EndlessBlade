# ⚔️ EndlessBlade（永劫之刃）

一款用 Godot 4.8 开发的单机 3D 动作 RPG。沿城墙走上长桥，或从枯井潜入地牢。接敌后切入横屏决斗，看清来招，用划屏招架、举盾或闪避争取反击机会。

**M3.5 · 试玩验收中**　[本地试玩](#本地试玩) · [有声决斗实录](docs/screenshots/m35/duel-voices.mp4) · [八系施法](docs/screenshots/m35/spell-schools.webp) · [格挡与招架实拍](docs/screenshots/m35/guard-parry.webp) · [六种机位](docs/screenshots/m35/duel-framing.jpg) · [素材与授权](assets/ASSETS_CREDITS.md)

![地牢魔像举锤蓄力，玩家从低机位观察锤头和发力手](docs/screenshots/m35/golem-windup.webp)

## 开发进度

**2026-12-31** · 长桥和井道两条路线都能走到王座外场。调试版可以从图鉴直接试战，选定对手、装备和开场连招，反复练习同一次防守。完整主线尚未开放，当前没有正式移动版。

- **城堡与图鉴**：31 个交互点，10 处固定对战，覆盖剑盾、双刃、长柄、重盾锤和巨型对手。[35 名对手](docs/m35-opponents.txt)均可演示和试战，其中 25 名尚无地图遭遇。
- **装备与成长**：146 件装备均有实物缩略图，其中 124 件为常规货品。武器 31 款、盾牌 9 款，8 种头盔基型搭配自制盔饰形成 31 套配置。
- **本地验证**：15 套测试共 5,659 项检查通过。触摸输入回放共 66 战：新档 22 战，另用两套中高阶测试存档完成 44 战。[查看实测记录](docs/M35_REVIEW.md#验证记录)

**M4 仍暂停。** 仍需真人连续操作、混音与素材复核、长期成长平衡和 Android 真机验收。[查看未通过项](TODO.md#pre-m4)

## 游戏画面

以下画面来自 macOS Metal 渲染。菜单和单个姿势使用独立测试角色取景；六帧对照来自一次连续的触摸输入回放。点击图片可查看大图。

### 点破绽，抢在敌人前面出手

[观看约 17 秒的有声回放（MP4）](docs/screenshots/m35/duel-voices.mp4) · [三次突刺的命中前后](docs/screenshots/m35/openings.webp)

卫兵把盾拉向外侧、刺客提膝、魔像举锤时，留意身体上的蓝圈。点中可打断来招，造成两倍伤害，再反击 2.4 秒。每个阶段能抢断一次；不点，敌人照常出手。也能交替举盾、闪避和招架，完整防住一套后，按最后一招的防守方式获得反击机会。

人形对手会在转阶段时说短句，偶尔有一问一答。巨兽、亡灵和机甲有各自的声音。对白用开放授权的真人录音重组音节，配原创中文字幕。[角色语音和字幕可分别调节](docs/screenshots/m35/voice-settings.webp)。

![城门决斗中卫兵举盾拦路，镜头随旅人的回应拉开](docs/screenshots/m35/gate-dialogue.webp)

### 同时起手，什么时候该闪？

左边的暗影刺客已在收刀，右边的黑铁魔像还在蓄力。两边从第一招起手同步播放，动图半速，标注为正常速度下的命中时间。轻刃会换手快接；巨锤闪开后仍会砸地，再从低处收回。

![暗影刺客与黑铁魔像的第一招，同一时间尺度下分别在 0.55 秒和 1.27 秒命中](docs/screenshots/m35/attack-tempo.webp)

对手剩下 2/3 和 1/3 生命时，各流派用不同动作重整。双刃侧跃、交刃，长柄立杆、翻转，巨型对手先咆哮，后举锤砸地。[五类对手的两次转场](docs/screenshots/m35/regroup.webp) · [第三阶段原速动图](docs/screenshots/m35/phase-three.webp) · [输入和命中实测](docs/M35_REVIEW.md#combat-tempo)

### 从自由探索到近身拼刀

城门前可以绕行、开箱或靠近守卫。决斗时按对手选择肩侧、高度和视野，读招时保持机位，破防后推近。拼刀时连点，突刺则要点中跟随躯干移动的蓝圈。

<p>
  <a href="docs/screenshots/m35/castle-entry.webp"><img src="docs/screenshots/m35/castle-entry.webp" width="49%" alt="入口的城门、宝箱、枯井和守卫"></a>
  <a href="docs/screenshots/m35/blade-clash.webp"><img src="docs/screenshots/m35/blade-clash.webp" width="49%" alt="与城门守卫拼刀，两把武器在侧视镜头中相交"></a>
</p>

同一场城门决斗中，上排举起塔盾，盾面受击后耐久从 30 降到 29，松手仍能看见后坐。下排用翼枪招架，双方兵器相接时短暂停顿，然后分开。

![城门连续回放：举盾、盾面接触、松盾，以及挥刀、交刃顿帧、恢复动作](docs/screenshots/m35/guard-parry.webp)

### 画符截住来招

装备戒指，魔力充满后点右上角魔法键或按 `R`，按[符文提示](docs/screenshots/m35/rune-hints.webp)一笔画完。对手还在进攻：先挨打，画符就会中断；抢先画成，连治疗和回盾也能截住这一击。

对手出招太快，用寒冰让接下来两招减速 30%；想立刻反击，用雷霆争取 0.9 秒。烈焰会追加三次灼烧，暗影能把实际伤害的 30% 转成生命。开战前先看对手的抗性，被抵抗的法术不会触发这些效果。[同一刀的减速对照](docs/M35_REVIEW.md#spell-timing) · [火环新旧画面](docs/M35_REVIEW.md#spell-feedback)

![模拟触摸画符的八次回放，逐行依次为烈焰、寒冰、雷霆、剧毒、治愈、圣盾、圣光和暗影](docs/screenshots/m35/spell-schools.webp)

### 开战前，先看清对手的起手

点右下角「!」→「查看招式」直达附近对手，也可以在整备菜单打开「图鉴」。拖动模型换角度，点右侧招式单独演示，或切换阶段看整套连招。支持暂停、半速和[后撤起手](docs/screenshots/m35/codex-stepback.webp)。左图是城门卫兵的盾击，右图是尚未布置到地图的虚空潜行者。

<p>
  <a href="docs/screenshots/m35/codex-guard.webp"><img src="docs/screenshots/m35/codex-guard.webp" width="49%" alt="城门卫兵第二套连招，盾击可以抢在破绽时打断或向两侧闪开"></a>
  <a href="docs/screenshots/m35/codex-preview.webp"><img src="docs/screenshots/m35/codex-preview.webp" width="49%" alt="虚空潜行者的踢击前摇，图鉴注明仅预览、尚未开放"></a>
</p>

### 先试装，再决定买不买

背包和铁匠铺共用一套检视界面。试装审判重锤时，整套攻击从 36 变为 57，但会失去 18 点烈焰伤害。也可以切到单品视图，拖动查看头盔和冠饰。

<p>
  <a href="docs/screenshots/m35/try-on.webp"><img src="docs/screenshots/m35/try-on.webp" width="49%" alt="试装审判重锤，比较整套属性与元素效果"></a>
  <a href="docs/screenshots/m35/helm-inspection.webp"><img src="docs/screenshots/m35/helm-inspection.webp" width="49%" alt="铁匠铺中旋转检视大魔导王冠"></a>
</p>

### 精通装备，给角色加点

两张图来自同一次结算。余烬火剑只差 28 点经验就精通，五槽合计吸收 268 点。精通得 1 点、升级得 2 点，加上原有的 3 点，角色共有 6 点可用。右图给生命、攻击、盾防、魔力各暂分 1 点，还剩 2 点。确认后才写入存档。

<p>
  <a href="docs/screenshots/m35/mastery.webp"><img src="docs/screenshots/m35/mastery.webp" width="49%" alt="胜利回执，分列装备精通和角色升级所得"></a>
  <a href="docs/screenshots/m35/stat-preview.webp"><img src="docs/screenshots/m35/stat-preview.webp" width="49%" alt="四项加点预览，生命上限从 1860 增至 1920"></a>
</p>

已精通装备不再提供角色经验。结算页优先推荐背包里同槽的未精通装备，没有时再找买得起的替代品。点「试装」只看差异，不会自动购买或换装。战后点「分配属性点」、探索时点「属性加点」可进入加点预览，离开页面会撤销未确认的分配。

## 本地试玩

安装 Godot 4.8 标准版后，在仓库根目录运行：

```sh
godot --headless --path . --import
godot --path .
```

电脑端 `WASD` 行走，`Shift` 冲刺，拖动转向，`E` 或点光环交互，`Esc` 打开整备或暂停。决斗中鼠标划屏，`A/D` 闪避，空格举盾，`Q` 必杀，`R` 画符。触屏使用左侧摇杆、右侧转向和战斗图标。

**练习一招**：从 Godot 调试版打开「图鉴」→「[试战设置](docs/screenshots/m35/practice.webp)」，选对手等级、阶段、开场连招和临时五槽装备，点「进入试战」。暂停可切换半速或按「再练一次」。试战不写档、不发奖励，退出回到原来的配装和位置。

建议先选「黑铁魔像 → 阶段 1 → 连招 2」，开场举锤时点胸口蓝圈。再练「暗影刺客 → 连招 1」，躲开两刀后点[提起的膝盖](docs/screenshots/m35/codex-opening.webp)。标有「虚晃」的招式要等真正发力再招架。

支持八向挥击、举盾滑出转攻击、长短闪避、连击和八系画符。阶段过场可按住快进。决斗期间不能交易、换装或改档。

目标平台为 Android arm64（横屏 Vulkan / GLES3）、macOS（Metal）和 Windows x64（DirectX 12 / Vulkan）。当前画面与回放在 macOS 上验证，跨平台发布验证在后续阶段。

## 开发文档

[架构与计划](docs/PLAN.md) · [验收清单](TODO.md) · [M3.5 复查与路线实测](docs/M35_REVIEW.md) · [资产清单与测试命令](docs/ASSETS_MANIFEST.md#九导入与复查)

<details>
<summary>里程碑总览</summary>

- [x] **M0 · 环境与仓库初始化**（Godot 4.8-stable、高清 `project.godot`、无头 CLI 测试入口）
- [x] **M1 · 战斗与 RPG 逻辑基础**（手势、符文、成长、存档和轮回规则；不等同于剧情入口）
- [x] **M2 · 立体连通暗黑城堡 3D 地图 + 第三人称自由行走 + 脉冲圆圈交互**（Poly Haven CC0 1K PBR + 夜景 HDRI + 枯井地牢/双阳台/长桥/平滑石梯/升降梯/地下剑座/黄金王座）
- [x] **M3 · 5 类战斗骨架与横屏决斗**（招架、闪避、格挡、拼刀、突刺、连击、手绘符文与图标 HUD）
- [ ] **M3.5 · 整备、素材与战斗验收**（图鉴、装备、战斗和成长已做本地回归；仍需真人操作、平衡、视听与实体设备验收）
- [ ] **M4 · 主线完整闭环**（暂停；序章、动态遭遇、首领演出与跨轮回流程）
- [ ] **M5 · 首批三端原生发布验证（v0.1.0）**（macOS `.app` / Windows `.exe` / Android 横屏 `.apk` CI）
- [ ] **M6 · 内容补完**（敌人与装备获取路径、法术档位、成就及统计）
- [ ] **M7 · 隐藏地牢真结局 + 负轮回（`-1..-10` 黑暗套装）+ New Game+**
- [ ] **M8 · 20 轮生存竞技场（Arena Survival）+ GLB 精雕模型热替换升级 → v1.0.0**

</details>

---

## 🙏 致谢与免责声明

《无尽之剑》（*Infinity Blade*）相关商标与原作知识产权归原权利人所有。**EndlessBlade** 为个人非商业学习项目，与原作发行方无关。代码、字体和外部素材的授权分别见 [LICENSE](LICENSE) 及 [资产说明](assets/ASSETS_CREDITS.md)。

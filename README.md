# ⚔️ EndlessBlade（永劫之刃）

一款用 Godot 4.8 开发的单机 3D 动作 RPG。沿城墙走上长桥，或从枯井潜入地牢。接敌后切入横屏决斗，看清来招，用划屏招架、举盾或闪避争取反击机会。

**M3.5 · 试玩验收中**　[本地试玩](#本地试玩) · [开发进度](#开发进度) · [六种机位对照](docs/screenshots/m35/duel-framing.jpg) · [素材与授权](assets/ASSETS_CREDITS.md)

![地牢魔像举锤蓄力，玩家从低机位观察锤头和发力手](docs/screenshots/m35/golem-windup.webp)

## 开发进度

**2026-12-31** · 从新档出发，长桥和井道两条路线都已通过触摸输入回放，走到王座外场。完整主线尚未开放，当前没有正式移动版。

- **城堡与决斗**：31 个交互点，10 处固定对战，覆盖剑盾、双刃、长柄、重盾锤和巨型对手。35 个敌人档案中还有 25 个未布置。
- **装备与成长**：146 件装备均有实物缩略图，其中 124 件为常规货品。本轮新增 22 个 CC0 模型，武器增至 31 款、盾牌 9 款，8 种头盔基型搭配自制盔饰形成 31 套配置。
- **本地验证**：从空缓存导入，8 套测试共 2,684 项检查通过。两路分别以初装和途中换装连续回放，共 22 战；另检查 120 组战点、持械和画幅组合。[查看实测记录](docs/M35_REVIEW.md#验证记录)

**M4 仍暂停。** 下一步是中高阶配装、真人连续操作、多轮经济、视听和 Android 真机验收。[查看未通过项](TODO.md#pre-m4)

## 游戏画面

以下画面来自当前版本的 macOS Metal 渲染，使用独立测试角色和指定动作取景。点击图片可查看大图。

### 从自由探索到近身拼刀

城门前可以绕行、开箱或靠近守卫。决斗时按对手选择肩侧、高度和视野，读招时保持机位，破防后推近。拼刀时连点，突刺则要点中跟随躯干移动的蓝圈。

<p>
  <a href="docs/screenshots/m35/castle-entry.webp"><img src="docs/screenshots/m35/castle-entry.webp" width="49%" alt="入口的城门、宝箱、枯井和守卫"></a>
  <a href="docs/screenshots/m35/blade-clash.webp"><img src="docs/screenshots/m35/blade-clash.webp" width="49%" alt="与城门守卫拼刀，两把武器在侧视镜头中相交"></a>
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

已精通装备不再提供角色经验。战后可直接进背包换装，或从「分配属性点」进入预览；探索时也能从「属性加点」进入。离开页面会撤销未确认的分配。

## 本地试玩

安装 Godot 4.8 标准版后，在仓库根目录运行：

```sh
godot --headless --path . --import
godot --path .
```

电脑端 `WASD` 行走，`Shift` 冲刺，拖动转向，`E` 或点光环交互，`Esc` 打开整备或暂停。决斗中鼠标划屏，`A/D` 闪避，空格举盾，`Q` 必杀，`R` 画符。触屏使用左侧摇杆、右侧转向和战斗图标。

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
- [ ] **M3.5 · 整备、素材与战斗验收**（八套本地回归；仍需高阶配置、多轮经济、视听与实体设备验收）
- [ ] **M4 · 主线完整闭环**（暂停；序章、动态遭遇、首领演出与跨轮回流程）
- [ ] **M5 · 首批三端原生发布验证（v0.1.0）**（macOS `.app` / Windows `.exe` / Android 横屏 `.apk` CI）
- [ ] **M6 · 内容补完**（敌人与装备获取路径、法术档位、成就及统计）
- [ ] **M7 · 隐藏地牢真结局 + 负轮回（`-1..-10` 黑暗套装）+ New Game+**
- [ ] **M8 · 20 轮生存竞技场（Arena Survival）+ GLB 精雕模型热替换升级 → v1.0.0**

</details>

---

## 🙏 致谢与免责声明

《无尽之剑》（*Infinity Blade*）相关商标与原作知识产权归原权利人所有。**EndlessBlade** 为个人非商业学习项目，与原作发行方无关。代码、字体和外部素材的授权分别见 [LICENSE](LICENSE) 及 [资产说明](assets/ASSETS_CREDITS.md)。

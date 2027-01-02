# ⚔️ EndlessBlade（永劫之刃）

黄金高塔盘踞荒原千年。初代先祖孤身闯入云巅王座，倒在不死之王的永劫之刃下。二十年后，血脉后裔紧握家传之剑立于城门吊桥之外——每代血誓远征，背后却埋藏着远古文明的全息星图、白色方尖碑与七座重生培养舱的秘密。

**黄金高塔 · Godot 4.8 单机 3D 动作 RPG**　[本地试玩](#本地试玩) · [十二章过场总览](docs/screenshots/m4/bloodline-cutscenes.png) · [全新城堡地标](docs/screenshots/m4/citadel-landmarks.png) · [王座四阶段跃下](docs/screenshots/m4/king-throne-leap.png) · [四场原速实战](docs/screenshots/m4/giant-duels.mp4) · [三端构建](docs/BUILD.md) · [素材与授权](assets/ASSETS_CREDITS.md)

![全新哥特高塔六大地标实拍：吊桥双塔、列柱庭院、雕刻石梯、彩窗王座殿、方尖碑圆阵与七座重生培养舱](docs/screenshots/m4/citadel-landmarks.png)

## 开发进度

**2027-01-02 · 本地试玩版**。新档从[起名](docs/screenshots/m4/name.webp)开始，先祖闯入黄金王座直面不死之王与暗黑骑士，进入**暗黑骑士王座实战教学**，完成后衔接王座处决与「二十年后 · 第 1 代血脉」抵达城门（序章和教学均可跳过）。整备菜单的「旅程」可[看路线](docs/screenshots/m4/chart.webp)、重练、更名、逐章回看已解锁的 12 段过场，并切换负轮回与 NG+。普通探索和试炼使用独立账本。

![十二章「血脉复仇 + 古科技反转」实景 3D 过场：王座对峙、先祖处决、全息星图反转、方尖碑插剑解封、零号机甲空降与叛誓先祖现身](docs/screenshots/m4/bloodline-cutscenes.png)

**不死之王王座坐姿与四阶段跃下**：全身骨骼驱动坐姿起身、蓄力深蹲、高抛物线腾空劈跃（带实时冷蓝 3D 刀光）、英雄重砸落地与冲击波震屏；零号机甲空降、祭坛双手插剑、王座处决与真结局斩断七座重生培养舱均已重做为实景骨骼演出。

![不死之王从黄金王座坐姿起身、蓄力、腾空劈跃到重砸落地的四阶段连续帧](docs/screenshots/m4/king-throne-leap.png)

**接巨人的横扫**：看到双向箭头，顺着线往任意一侧短划。举过头顶的重砸不能招架，红光时往侧面闪。默认开启[宽松招架](docs/screenshots/m4/assist.webp)，关闭后恢复原时机、角度和划距。精准招架要求不变。

[四场原速实战](docs/screenshots/m4/giant-duels.mp4) · [零号机甲落地实拍](docs/screenshots/m4/cutscene-mech-slam.png) · [全息星图](docs/screenshots/m4/cutscene-hologram.png) · [动作与输入复测](docs/ASH_BELL.md#giants)

![长桥横扫提示与压身闪避、地牢魔像举锤与招架破防](docs/screenshots/m4/giants.webp)

- **城堡**：每轮 20 个战点、50 个交互点。已重构护城溪流与吊桥双箭塔门楼、列柱雕像庭院、三跨深渊石拱长桥、雕刻石梯、圆形深井中庭、彩绘花窗黄金王座殿、白色方尖碑圆阵与七座发光培养舱组成的古科技重生密室。支持东廊钟楼、枯井地牢与西渠双捷径绕行。[支路与新场景](docs/screenshots/m4/roads.webp)
- **战斗**：怒气必杀每场一次；[画符](docs/screenshots/m4/drawing.webp)时来招慢两成，仍会被打断。拼刀连点实时角力推进并附带微震、火花与胜出突刺；重击/强击/终极三段连击配色与冲击层级分明。怪物生命随人物等级成长，42 份对手档案各有武器、招式与声线。[招式与出场清单](docs/m35-opponents.txt) · [持械与走跑](docs/screenshots/m4/motion.webp) · [动作数据来源](assets/motion/SOURCES.md)
- **成长**：146 件装备都有解锁路径。白色方尖碑插剑解封三间魂匣封室，挑战零号机甲与叛誓先祖连战、负轮回与 NG+。铁匠铺将买入、买入并装备、卖出、穿戴、精通与操作失败分开反馈。[音效试听](docs/screenshots/m4/workshop.mp3)
- **验证**：`50 / 50` 套回归、`40,883` 项基线检查与 `32 / 32` 组（30/60/120 fps）回放全部通过。[从命名到 NG+ 的 19 胜回放、21 站试炼与复测入口](docs/ASH_BELL.md)。模拟输入与固定时间步不能证明真机手感或持续帧率。[尚需验收](TODO.md#pre-m4)

![实机截帧：沉渠客叫阵、画符、必杀后的“本场已用”和末段实景换场](docs/screenshots/m4/duel.webp)

## 游戏画面与早期玩法对照

以下 M3.5 版本的取景保留作前后对照，角色装束、地形和部分数值已有调整。[八场入场到终结](docs/screenshots/m35/duel-performance.mp4) · [打击声等响度试听](docs/screenshots/m35/impact-weight.mp3) · [对手声音](docs/screenshots/m35/voice-compare.mp3) · [连闪前后对照](docs/screenshots/m35/counter-compare.mp4) · [连续整备](docs/screenshots/m35/ui/armory.mp4)

以下画面来自 macOS Metal 渲染。连击和城门整战使用触摸事件连续回放；图鉴与单个姿势另行取景。早期动作录像保留录制时的界面，当前版本见[新版实拍](docs/screenshots/m35/ui/)。

### 持械与打击

[19.4 秒实录](docs/screenshots/m35/duel-contact.mp4)前 8 秒是原速连击，随后左旧右新，以 1/3 速度看举剑、双刀、长戟、战斧与两次命中。握腕按每套骨架求解，长柄双手共同带杆。打中后刃口短暂停住，上身顺着来力压缩，重武器脱离得更慢。[动作参考、取样与复测](docs/M35_REVIEW.md#arm-motion)

![主角横斩不死之王，刀刃接触时对手向侧后方失衡](docs/screenshots/m35/duel-contact.webp)

### 入场与终结

巨魔捶胸、举斧，再俯身怒吼；卫兵从盾沿窥视，敲盾后横剑封路；刺客行礼后分开双刃，突然逼近。入场时点一下空处或右上角快进即可开战，也可以直接举盾、闪避、划剑或施法。终结保留玩家的最后一击，双方随后会挣扎、回击、脱手或让身，按住右下角快进可加速收场。[分场时间与动作说明](docs/M35_REVIEW.md#duel-performance)

![狂暴巨魔和暗影刺客的示威，黑铁魔像和不死之王的最后交锋](docs/screenshots/m35/duel-performance.webp)

### 特写时还能闪避和招架吗？

可以。镜头先拍清盾沿、膝盖、锤头或发力手，在可以招架时回到稳定的肩后视角。闪开后再跟主角侧身，点中蓝圈则跟进到突刺落点。想固定读招视角，可在[设置 → 声音与操作](docs/screenshots/m4/assist.webp)关闭「战斗特写」，不影响「打击震屏」。

![黑铁魔像举锤、卫兵盾撞、主角闪后突刺、不死之王第三阶段举剑](docs/screenshots/m35/duel-action-shots.webp)

[同一套操作，左右对照](docs/screenshots/m35/duel-camera-compare.mp4) · [39.95 秒原声实录](docs/screenshots/m35/duel-camera.mp4) · [35 名对手的取景与读招复查](docs/M35_REVIEW.md#duel-shots)

### 怎么打出连闪后的五连击？

试战选锈甲卫兵，等级 36、阶段一、连招一。三次落刀前依次向右、向左、任选一侧闪避。看见「连闪 · 破防」就划 `→ ← ↑ ↓ →`，不必等蓝圈。整套没受直击、末两招连续闪开即有慢镜，连续闪三招可反击 **2.76 秒**。慢下来的是对手，玩家的挥剑不减速。点蓝圈则以双倍突刺开头。

[原声演示](docs/screenshots/m35/counter-rush.mp4)：开头看静止转台上胸肩、手腕与剑尖的先后起伏；**4.30 秒**看玩家左右肩和头盔中招；**8.57 秒**起对卫兵三闪五连；**14.40 秒**换双刃，**20.13 秒**换重锤石魔。划过不同部位会改变动作和声音，不额外加伤。血液飞溅和打击震屏可在[设置](docs/screenshots/m35/ui/voice-settings.webp)分别关闭。

[铁匠铺](docs/screenshots/m35/ui/weapon-inspection.webp)按普通、精良、稀有、史诗、传说标示 54 把武器的获取品级。对手的兵器物伤另看武器类型、体型和握法；[战前侦查](docs/screenshots/m35/ui/element-scout.webp)能看到按现装盾防折算的伤害区间。[动作、音效和伤害实测](docs/M35_REVIEW.md#counter-rush)

### 同样四划，长剑和巨剑怎么发力？

[六场原声交锋 · 39.5 秒](docs/screenshots/m35/cut-flow.mp4)的前两场都对锈甲卫兵，先右闪，再挡两刀，破防后划 `→ → ← ←`。看第一刀跨出多远、第二刀怎样重新举剑，第三刀如何从另一侧接回。**约 4.4 秒**是长剑反击，**约 10.4 秒**换巨剑做同一套动作。

![原速对照：左为改动前，右为改动后。卫兵挥空、巨剑四连、刺客低挑、魔像挥空再撞盾](docs/screenshots/m35/cut-flow-compare.webp)

从 **12.12 秒**看双刀换手，**17.72 秒**看长杆横扫接直刺，**24.23 秒**看重盾前推，**30.88 秒**看魔像重砸。闪开时兵器会继续扫过原站位，撞上盾则被弹回。[取景、动作测量与复现条件](docs/M35_REVIEW.md#cut-flow)

### 同样举盾，四名圣骑什么时候落刀？

[九场原声试战 · 40.28 秒](docs/screenshots/m35/sword-forms.mp4)的前四场都用巨灵锈剑、十字军大盾和黑铁甲。看剑从哪儿起：雷霆从盾前横切，剧毒从低处上挑，炼狱从肩头斜落，极冰先稳住盾再下劈。**从起手到碰盾，最快和最慢相差 0.35 秒。**

![等级 3、阶段 3、连招 1：四名圣骑的第一刀。时间从各自蓄力开始算到碰盾](docs/screenshots/m35/sword-forms.webp)

从 **23.68 秒**起，比较同样向右划的长剑和重锤，再看闪避后点刺、画符和毒伤收尾。法术或毒伤致胜时不会再补一剑。[收势截帧](docs/screenshots/m35/finish-beats.webp) · [开场和遮挡修复前后](docs/screenshots/m35/duel-camera.webp) · [复测条件](docs/M35_REVIEW.md#sword-forms)

### 为什么明明举了盾，还会掉血？

同一个 10 级对手，同样按住格挡。旧木圆盾挡住物理，三刀仍穿透 **32 + 35 + 39 = 106** 点火伤；抗火圆盾让火伤变成 **0**。两面盾都消耗 3 点耐久。换冰剑反击，首刀是 40 物理加 30 寒冰。

![同一击在两种盾面上的火伤和抵抗](docs/screenshots/m35/element-guard.webp)

[38.4 秒原声回放](docs/screenshots/m35/weapon-elements.mp4)前 9.6 秒是换盾对照，之后可看雷毒持续伤害、光暗克制与双方吸血。兵刃和戒指效果不同：冰剑加伤，寒冰术才会减速。[伤害明细与实测条件](docs/M35_REVIEW.md#weapon-elements)

战前点「!」，可在[侦查](docs/screenshots/m35/ui/element-scout.webp)看到穿盾伤害范围，点推荐装备直达[试装](docs/screenshots/m35/ui/element-shop.webp)，比较换装后还会受多少伤。试装不扣金币。战后[回执](docs/screenshots/m35/ui/chronicle-receipt.webp)单列物理、元素、受伤、抵消与吸血。

### 烽火试炼

从整备菜单的「试炼」进入[独立校场](docs/screenshots/m4/trial.webp)。每站可以换一次装备或包扎一次，伤口带到下一站。第二站起可选「添烽」：对手攻击提高 25%，胜后多得 2 点余火。20 胜后可以继续，首轮 35 人不重复。撤退或战败结束本局，重开时不带回城堡金币或装备。切换角色或退出游戏不保留本局。

[首站整备](docs/screenshots/m35/ui/trial.webp) · [带伤进入第二站](docs/screenshots/m35/ui/trial-next.webp)

### 一根手指，怎么接上三刀？

[5 秒火剑试战](docs/screenshots/m35/blade-response.mp4) · [同一组三连，调整前后各 3 秒原声](docs/screenshots/m35/blade-comparison.mp4) · [接触帧与测试条件](docs/M35_REVIEW.md#blade-response)

开场抢攻被盾弹开。接住第一刀、压身闪过横扫，再招架末刀。**破防后按住不松，向右划、向左折返、再向右划**。录像最后一秒的三次接触分别扣 54、54、108 点生命。鼠标也可以按住左键来回拖。

![同一场余烬火剑试战，上排是弹刀、精准招架和闪避，下排是一笔三连](docs/screenshots/m35/blade-response.webp)

### 同样向右划，最后一刀有什么不同？

[14 秒试战实录](docs/screenshots/m35/player-actions.mp4)中，三次收尾都向右。**5.2 秒**，三连收盾短跃；**11.0 秒**，四连压低盾牌、转身带刀；**13.4 秒**，五连提膝举盾、跃起横斩。起跳由连击触发，不用另按跳跃。中间的踏步盾冲是必杀，打开反击机会，本身不扣血。

![上排：三连、四连、五连的命中姿势。下排：城门战从两剑相抵、连点压进到挑开对手](docs/screenshots/m35/player-actions.webp)

下排来自[城门整战](docs/screenshots/m35/duel-voices.mp4)约 12.8–14.1 秒。拼刀要连点，双方的脚步和交锋点会一起移动。赢了再看能否追刺。[闪避、盾破与必杀对照](docs/screenshots/m35/player-defense.webp) · [动作依据与复测方法](docs/M35_REVIEW.md#player-actions)

### 先接招，再看对手哪里露出破绽

[城门整战 · 22 秒有声回放](docs/screenshots/m35/duel-voices.mp4) · [魔像漏点 · 4.5 秒对照](docs/screenshots/m35/opening-miss.mp4) · [判定与资料](docs/M35_REVIEW.md#openings)

**破防可以直接划剑，蓝圈是额外的突刺机会。** 城门战约 5.8 秒，招架破防就能反击，不必等圈。约 14.1 秒拼刀推开对手、19.5 秒闪过后撤冲撞，这两次才有蓝圈。点中造成两倍伤害，能打断还没出完的连招。漏点不会白送眩晕：魔像收锤后若没点膝部，下一拳照常打来。

![上两排分别是拼刀和闪过冲撞后点中蓝圈；下排闪过重砸，漏掉膝部破绽后被重拳击中](docs/screenshots/m35/openings.webp)

人形对手会在转阶段时说短句，偶尔有一问一答。巨兽、亡灵和机甲有各自的声音。对白用开放授权的真人录音重组音节，配原创中文字幕。[角色语音和字幕可分别调节](docs/screenshots/m35/ui/voice-settings.webp)。

![城门决斗中卫兵举盾拦路，镜头随旅人的回应拉开](docs/screenshots/m35/gate-dialogue.webp)

### 同时起手，什么时候该闪？

左边的暗影刺客已在收刀，右边的黑铁魔像还在蓄力。两边从第一招起手同步播放，动图半速，标注为正常速度下的命中时间。轻刃会换手快接；巨锤闪开后仍会砸地，再从低处收回。

![暗影刺客与黑铁魔像的第一招，同一时间尺度下分别在 0.55 秒和 1.27 秒命中](docs/screenshots/m35/attack-tempo.webp)

对手剩下 2/3 和 1/3 生命时，镜头先让双方同框。旅人会转身跟住侧跃的双刃手，避开翻转的长杆，或在巨锤砸地前压身护头。[五类对手的两次转场](docs/screenshots/m35/regroup.webp) · [第三阶段原速动图](docs/screenshots/m35/phase-three.webp) · [输入和命中实测](docs/M35_REVIEW.md#combat-tempo)

### 从自由探索到近身拼刀

城门前可以绕行、开箱或靠近守卫。决斗时按对手选择肩侧、高度和视野，读招时保持机位，破防后推近。拼刀时连点，突刺则要点中跟随躯干移动的蓝圈。

<p>
  <a href="docs/screenshots/m35/ui/castle-entry.webp"><img src="docs/screenshots/m35/ui/castle-entry.webp" width="49%" alt="入口的城门、宝箱、枯井和守卫"></a>
  <a href="docs/screenshots/m35/blade-clash.webp"><img src="docs/screenshots/m35/blade-clash.webp" width="49%" alt="与城门守卫拼刀，两把武器在侧视镜头中相交"></a>
</p>

同一场城门决斗中，上排举起塔盾，盾面受击后耐久从 30 降到 29，松手仍能看见后坐。下排用翼枪招架，双方兵器相接时短暂停顿，然后分开。

![城门连续回放：举盾、盾面接触、松盾，以及挥刀、交刃顿帧、恢复动作](docs/screenshots/m35/guard-parry.webp)

### 画符截住来招

装备戒指，魔力充满后点右上角魔法键或按 `R`，按[符文提示](docs/screenshots/m35/ui/rune-hints.webp)一笔画完。画符时对手降到 80% 速度，松手施法后短暂以 88% 速度恢复。先挨打，画符就会中断；抢先画成，连治疗和回盾也能截住这一击。

对手出招太快，用寒冰让接下来两招减速 30%；想立刻反击，用雷霆争取 0.9 秒。烈焰会追加三次灼烧，暗影能把实际伤害的 30% 转成生命。开战前先看对手的抗性，被抵抗的法术不会触发这些效果。[同一刀的减速对照](docs/M35_REVIEW.md#spell-timing) · [火环新旧画面](docs/M35_REVIEW.md#spell-feedback)

![模拟触摸画符的八次回放，逐行依次为烈焰、寒冰、雷霆、剧毒、治愈、圣盾、圣光和暗影](docs/screenshots/m35/spell-schools.webp)

### 开战前，先看清对手的起手

点右下角「!」→「查看招式」直达附近对手，也可以在整备菜单打开「图鉴」。拖动模型换角度，点右侧招式单独演示，或切换阶段看整套连招。支持暂停、半速和[后撤起手](docs/screenshots/m35/codex-stepback.webp)。左图是城门卫兵的盾击，右图是西渠轮换守卫虚空潜行者。

<p>
  <a href="docs/screenshots/m35/ui/codex-guard.webp"><img src="docs/screenshots/m35/ui/codex-guard.webp" width="49%" alt="城门卫兵第二套连招，盾击起手没有蓝圈，左右均可闪开"></a>
  <a href="docs/screenshots/m35/ui/codex-preview.webp"><img src="docs/screenshots/m35/ui/codex-preview.webp" width="49%" alt="试炼第 24 站的虚空潜行者，图鉴常规档案的踢击为物理攻击"></a>
</p>

### 先试装，再决定买不买

「装备」左侧列出[五件现装](docs/screenshots/m35/ui/wardrobe.webp)。在铁匠铺点筛选旁的图标，可切换实物陈列和[文字明细](docs/screenshots/m35/ui/shop-list.webp)。选「试装」后点模型右下的展开键即可[全屏检视](docs/screenshots/m35/ui/panorama.webp)，拖动转身，再点收起键或按 `Esc` 返回原先的商品和角度。

试装审判重锤时，整套攻击从 36 变为 57，但会失去 18 点烈焰伤害。新档的「买得起」筛选如果没有结果，可以[直接试装差 10 G 的锈蚀铁剑](docs/screenshots/m35/ui/shortfall.webp)，不扣款也不换装。

<p>
  <a href="docs/screenshots/m35/ui/try-on.webp"><img src="docs/screenshots/m35/ui/try-on.webp" width="49%" alt="试装审判重锤，比较整套属性与元素效果"></a>
  <a href="docs/screenshots/m35/ui/helm-inspection.webp"><img src="docs/screenshots/m35/ui/helm-inspection.webp" width="49%" alt="铁匠铺中旋转检视大魔导王冠"></a>
</p>

### 精通装备，给角色加点

两张图来自同一次结算。余烬火剑只差 28 点经验就精通，五槽合计吸收 268 点。精通得 1 点、升级得 2 点，加上原有的 3 点，角色共有 6 点可用。右图给生命、攻击、盾防、魔力各暂分 1 点，还剩 2 点。确认后才写入存档。

<p>
  <a href="docs/screenshots/m35/ui/mastery.webp"><img src="docs/screenshots/m35/ui/mastery.webp" width="49%" alt="胜利回执，分列装备精通和角色升级所得"></a>
  <a href="docs/screenshots/m35/ui/stat-preview.webp"><img src="docs/screenshots/m35/ui/stat-preview.webp" width="49%" alt="四项加点预览，生命上限从 1860 增至 1920"></a>
</p>

已精通装备不再提供角色经验。结算页优先推荐背包里同槽的未精通装备，没有时再找买得起的替代品。点「试装」只看差异，不会自动购买或换装。战后点「分配属性点」、探索时点「属性加点」可进入加点预览，离开页面会撤销未确认的分配。

## 本地试玩

安装 Godot 4.8 标准版后，在仓库根目录运行：

```sh
godot --headless --path . --import
godot --path .
```

电脑端 `WASD` 行走，`Shift` 冲刺，拖动转向，`E` 或点光环交互，`Esc` 打开整备或[暂停](docs/screenshots/m35/ui/pause.webp)。在菜单中按 `Tab` 移动焦点，`Enter` 确认；聚焦模型时可用左右方向键旋转。决斗中鼠标划屏，`A/D` 闪避，空格举盾，`Q` 必杀，`R` 画符。触屏使用左侧摇杆、右侧转向和战斗图标。

**练习一招**：从 Godot 调试版打开「图鉴」→「[试战设置](docs/screenshots/m35/ui/practice.webp)」，选对手等级、阶段、开场连招和临时五槽装备，点「进入试战」。暂停可切换半速或按「再练一次」。试战不写档、不发奖励，退出回到原来的配装和位置。

**练习元素攻防**：用初装选「炼狱圣骑 → 第 1 阶段 → 连招 1」，先用旧木圆盾，再点「克制配装」。换剑要看整套反击伤害：如果手持 90 点的巨灵锈剑，70 点的霜噬寒剑就不再是升级。[试战示例：90 → 172](docs/screenshots/m35/counter-loadout.webp)。图鉴标的是常规配置，试炼的等级和附魔按当站预告为准。

建议先选「黑铁魔像 → 阶段 1 → 连招 2」。等锤落下时闪开，趁它俯身点膝部蓝圈。再练「暗影刺客 → 连招 1」：接住两刀、闪过踢击，最后向右闪开[回身上挑](docs/screenshots/m35/ui/codex-opening.webp)，看胸口。图鉴的「闪后突刺」单招会演示闪开后的动作，整套连招则演示对手连续出手。遇到「虚晃」要等真正发力再招架。

**练习连击**：选「锈甲卫兵 → 等级 16 → 阶段 1 → 连招 1」，先右闪、左闪，举盾挡下第三刀。直接从盾键滑出，试 `→ ← →`。等刀碰到对手再折返，提前划只保留最近一刀。`← ← → →` 中连续同向的两刀要抬指重划。必杀充满后按 `Q` 或点左上角剑图标，再划 `← → ↑ ↓ →`。每套要在同一个反击窗口里完成。

支持八向挥击、长短闪避和八系画符。阶段过场可按住快进。井降和乘梯可点「跳过」或按 `Esc`、空格、`E`。决斗期间不能交易、换装或改档。

目标平台为 Android arm64（横屏 Vulkan / GLES3）、macOS（Metal）和 Windows x64（DirectX 12 / Vulkan）。[调试构建](docs/BUILD.md)与商店发行分开；Android 测试副本使用一次性证书，不能当作旧包的覆盖更新。

## 开发文档

[架构与计划](docs/PLAN.md) · [验收清单](TODO.md) · [M3.5 复查与路线实测](docs/M35_REVIEW.md) · [资产清单与测试命令](docs/ASSETS_MANIFEST.md#九导入与复查)

导入后可用 `python3.12 tools/verify_game.py` 运行全部无头测试；加 `--list` 只列出入口。图鉴清单与实际出场、武器或附魔不符会报错。

<details>
<summary>里程碑总览</summary>

- [x] **M0 · 环境与仓库初始化**（Godot 4.8-stable、高清 `project.godot`、无头 CLI 测试入口）
- [x] **M1 · 战斗与 RPG 逻辑基础**（手势、符文、成长、存档和轮回规则；不等同于剧情入口）
- [x] **M2 · 立体连通暗黑城堡 3D 地图 + 第三人称自由行走 + 脉冲圆圈交互**（Poly Haven CC0 1K PBR + 夜景 HDRI + 枯井地牢/双阳台/长桥/平滑石梯/升降梯/地下剑座/黄金王座）
- [x] **M3 · 5 类战斗骨架与横屏决斗**（招架、闪避、格挡、拼刀、突刺、连击、手绘符文与图标 HUD）
- [ ] **M3.5 · 整备、素材与战斗验收**（图鉴、装备、战斗和成长已做本地回归；仍需真人操作、平衡、视听与实体设备验收）
- [x] **M4 · 主线可玩闭环**（原创序章、教学、轮换遭遇、首领分支和跨轮回）
- [ ] **M5 · 首批三端原生发布验证（v0.1.0）**（macOS `.app` / Windows `.exe` / Android 横屏 `.apk` CI）
- [x] **M6 · 对手、装备渠道与角色战记**（长期达成难度另列）
- [x] **M7 · 隐藏地牢真结局 + 负轮回（`-1..-10` 黑暗套装）+ New Game+**
- [ ] **M8 · 烽火试炼长局平衡与模型升级 → v1.0.0**

</details>

---

## 🙏 致谢与免责声明

《无尽之剑》（*Infinity Blade*）相关商标与原作知识产权归原权利人所有。**EndlessBlade** 为个人非商业学习项目，与原作发行方无关。代码、字体和外部素材的授权分别见 [LICENSE](LICENSE) 及 [资产说明](assets/ASSETS_CREDITS.md)。

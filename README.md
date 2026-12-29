# 峡谷争锋 3D · Canyon Clash 3D

> 3D 版单人 5v5 三路 MOBA（仿《王者荣耀》斜俯视视角）。逻辑层沿用 2D 版《峡谷争锋》（`..\canyon-clash`，原样保留不改动）：地图仍是 6000×6000 的逻辑平面，**只把表现层整套换成 3D**——程序化 3D 地形 / 5 名英雄 3D 模型与专属武器 / 小兵·野怪·Boss·防御塔·水晶 / 3D 弹道与技能区域 / 王者式透视相机 / 屏幕投影血条与伤害飘字 / 3D 瞄准指示。
>
> 目录里同时保留第 2 阶段的「英雄与武器试作展台」（`showcase.tscn`），可单独启动看 5 名英雄特写与 5 套终极技能演出。

## 怎么运行

| 入口 | 说明 |
|---|---|
| 双击 `启动游戏.cmd` | 进入 **3D 主菜单 → 3D 对局**（主场景 `res://menu.tscn`，与 2D 版共用 `Game / Sfx` 自动加载与存档 `user://canyon_clash.cfg`） |
| 双击 `启动展台.cmd` | 进入英雄与武器试作展台（`res://showcase.tscn`） |
| 命令行 | `godot --path "D:\AI\game\canyon-clash-3d"`（3D 对局）／`godot --path "D:\AI\game\canyon-clash-3d" res://showcase.tscn`（展台） |

重新生成验收截图与跑验收：

```powershell
$g = "C:\Users\1\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64.exe"
& $g --path "D:\AI\game\canyon-clash-3d" res://tools/shot_runner.tscn -- --shot --out=res://screenshots   # 3D 对局 8 张（真实窗口，约 2 分钟）
& $g --path "D:\AI\game\canyon-clash-3d" res://tools/shot_showcase.tscn                                    # 展台 13 张
& $g --path "D:\AI\game\canyon-clash-3d" res://tools/bench.tscn                                            # 实时性能基准（6 秒）
& $g --headless --path "D:\AI\game\canyon-clash-3d" res://tools/sim_runner.tscn -- --hero=tiebi --diff=1 --max=1200 --quiet
& $g --headless --fixed-fps 60 --path "D:\AI\game\canyon-clash-3d" res://tools/input_test.tscn             # 末尾应打印 INPUT_TEST_DONE fails=0
```

## 操作（与 2D 版完全一致，另加 3D 镜头操作）

| 按键 | 作用 |
|---|---|
| `W` `A` `S` `D` / 方向键 | 移动 |
| 鼠标右键 | 点地移动 / 点敌普攻 |
| `J` `K` `L` | 技能（按住进入 3D 瞄准，松开释放；3D 地面显示范围环 / 直线矩形 / 冲刺条） |
| `D` 召唤师 · `B` 回城 · `P` 商店 · `Tab` 记分板 · `T` 快捷施法 | 同 2D 版 |
| **滚轮 ↑ / ↓**（新增） | 镜头缩放：机位距离 950 × [0.90, 1.15]（438× zoom 联动 HUD 小地图视野框） |
| **`Space` 回正**（新增） | 复位镜头距离并清掉鼠标前瞻 |
| `Esc` 暂停 · `R` 重开 · `F9`（新增） | `F9` 切换画质档位：完整档（阴影 + SSAO + Glow）↔ 轻量档（关阴影 / SSAO） |

## 与《峡谷争锋 3D 设计书》的对应实现

| 设计书 | 实现 | 文件 |
|---|---|---|
| §2 相机 | Perspective FOV 42°、pitch −52°、yaw 0；机位到焦点 950（高 749 / 后撤 585）；焦点 = 目标点 + (0,0,−60)；前瞻朝鼠标 ≤120（k=2.5）；跟随 `1−exp(−9·dt)`；目标点钳制 [420,5580]；滚轮 950×[0.90,1.15]；震动指数衰减（击杀 3/0.15s、玩家阵亡 6/0.25s、塔破 8/0.3s、Boss 刷新 10/0.4s、水晶 14/0.5s）；阵亡继续跟阵亡点；`Space` 回正 | `scripts/camera_rig.gd` |
| §3 架构 | `Battle(Node2D 逻辑根，不再 _draw)` → `Stage3D(Node3D)`〔Sun + WorldEnvironment、Terrain3D、CameraRig、View3D、Fx3D、Aim3D、CanvasLayer(6)→Overlay3D〕＋ `CanvasLayer(10)→GameHud`；`battle._process()` 末尾 `world3d.sync(delta)`；逻辑层不依赖 3D（无头 sim_runner / input_test 照跑） | `scripts/world3d.gd`（`class_name Stage3D`，原拟名 `World3D` 与引擎内置资源重名故改名）、`scripts/battle.gd` |
| §4 地形 | 地面底板 6000²（世界网格 shader）+ 地图外 14000² 深色底板；三路带状路面（外沿 + 内芯 + 中线微光条 + 双边发光描边）；河道对角水带（半透明 + 流动条纹 shader）；野区走廊；不可行走区六棱柱岩台（按 `is_walkable` 自动探测，MultiMesh 一次绘制）+ 边界岩壁；泉水六棱柱平台 + 队色光环；6 块草丛各 3–6 个半透明深绿六棱柱（玩家进入该草丛时 alpha 0.55→0.25）；营地石环 / Boss 暗金圆斑 / 塔基座 | `scripts/terrain3d.gd`、`shaders/water·canyon_ground·zone_circle.gdshader` |
| §5 单位 | 英雄：`HeroBuilder` 5 套模型 × 缩放 60（高 ≈119）+ 队色脚环（玩家白环、护盾增亮）+ 回城双反向法阵 & 光柱；蓝队冷青 / 红队玫红 rim 材质；小兵 MultiMesh 分池（每队 近战棱柱 / 远程圆柱+顶球 / 炮车方箱 / 超级兵六棱柱，共 10 个 MultiMesh）；BUFF 怪胶囊+腰环+顶晶、小野球体+背刺、暴君/主宰双层八面体+双反向环+地面暗金圆斑；防御塔（六棱基座 + 柱身 + 悬浮八面体自转 40°/s，前摇拉长对准目标 + 队色光罩 + 被毁残骸）；水晶（六棱台 + 八面体自转 20°/s + 竖直光柱，未解锁变暗） | `scripts/view3d.gd` |
| §6 战斗表现 | 投射物池 48：普攻发光彗星球、技能更大彗星球（orb 加色 shader，沿飞行方向拉长）；`battle.fx` 的 ring/boom/line → FxKit 地面冲击环 / 闪爆光球 + 冲击环 + 火花迸溅 / 流光条；`battle.zones` 的 wall 火墙（火焰噪声 shader）/ meteor_warn / delayed_circle（倒计时填充 `progress`）；敌方塔 1100 内显示射程红环（进入射程更亮）；玩家普攻范围淡环；英雄走 / 攻前摇倾斜探出 / 施法抬臂 / 受击 rim 闪白 / 阵亡 0.25s 缩小下沉 + 碎块；击杀触发镜头震动 | `scripts/fx3d.gd`、`shaders/zone_rect.gdshader`、`scripts/fx_kit.gd`（`pos.y` 透传、粒子 AABB 放大） |
| §7 HUD | `hud.gd` 原样复用仅帮助文字追加「滚轮 缩放镜头 · Space 回正」；小地图视野框由 `CameraRig.map_cam`（zoom/position 代理）驱动；`menu.gd / game.gd / audio.gd / ai.gd / data.gd` 原样复用 | `scripts/hud.gd` 等 |
| Overlay | 用 `camera.unproject_position` 画：英雄名字 / 血条 / 护盾 / 蓝条 / 等级 / 眩晕·嘲讽·潜行 / 回城进度环；小兵掉血血条；野怪与 Boss 血条（Boss 带标题与数值）；防御塔血条与名称；水晶血条与「未解锁」；伤害飘字（0.6s 上飘 46 + 淡出）；只画相机前方且屏幕内（边界 40px 渐隐） | `scripts/overlay3d.gd` |
| 瞄准 | 形状池（环 8 / 矩形 4）：`dash_stun` → 矩形 + 落点环、`linear / pierce` → 直线矩形、`wall` → 橙色火墙矩形、`meteor` → 大环 + 内环、`execute / haste / buff_self / stealth / shield_reflect / aoe_taunt / aoe_bless` → 范围环、`heal / shield_ally` → 绿色范围环、`flash` → 冲刺矩形 + 落点环；`last_shapes` 供 input_test 校验 | `scripts/aim3d.gd` |
| §8 代码改动 | `battle.gd`：去 `WorldFx` / `Camera2D` / `_draw` / `_draw_thick`，`_ready` 建 `Stage3D`，`_process` 末尾 `world3d.sync`，`_update_camera` 调 `world3d.follow`，鼠标换 `world3d.mouse_to_ground()`，新增 `cam_shake()`；`unit.gd` / `hero.gd`：删除全部 2D 绘制；`world_fx.gd` 不再拷贝（由 `fx3d.gd` 接管）；`project.godot`：main_scene=`res://menu.tscn`、autoload `Game/Sfx`、forward_plus、MSAA 2x | 见 `scripts/` |

## 验收记录（2026-12-24，Windows 本地 · Godot 4.8.stable · Forward+ · RTX 3060 Ti）

| 项 | 命令 | 结果 |
|---|---|---|
| 无头整局模拟 | `sim_runner.tscn -- --hero=tiebi --diff=1 --max=1200 --quiet` | 0 报错，跑满 1200s 判定胜负；`--hero=yanshuang/lingyu/wuhen/xi --diff=2 --max=1200` 同样 0 报错且 `over=true` |
| 输入与交互回归 | `input_test.tscn`（headless `--fixed-fps 60`） | **19 项全过** `INPUT_TEST_DONE fails=0`（原 17 项 + `mouse_to_ground_roundtrip max_err=0.000` + `aim3d_shapes_by_skill_type dash_stun:["rect","ring"] wall:["rect"] meteor:["ring","ring"] execute:["ring"]`） |
| 真实窗口截图 | `shot_runner.tscn -- --shot --out=res://screenshots` | 0 报错，8 张 1280×720 写入 `screenshots\01_menu.png` … `08_result.png`（整局推进到 20:00 结算） |
| 实时性能 | `bench.tscn`（70s 快进后实时 6 秒，10 英雄 / 兵线 / 野怪 / 塔） | **164.5 FPS**，最低单帧 4.5 ms，`world3d.sync()` 平均 **0.55 ms**（设计目标 ≥60 FPS、sync <2.5 ms） |
| 展台回归 | `shot_showcase.tscn` / 无头启动 `showcase.tscn` | 13 张展台截图与无头启动 0 报错（`FxKit` 改动向后兼容：展台传 y=0，行为不变） |
| 2D 版隔离 | `..\canyon-clash` | 3D 化阶段未写入任何文件，原样保留 |

### 3D 对局截图（真实窗口渲染）

| 文件 | 内容 |
|---|---|
| `01_menu.png` | 主菜单（复用 2D 菜单：5 英雄卡、难度选择、战绩） |
| `02_battle_start.png` | 3D 开局：蓝色泉水平台 + 队色光环、五名友方英雄（铁壁 / 炎霜 / 翎羽 / 无痕 / 曦）与 3D 血条 |
| `03_battle_lane.png` | 中路对线：带发光描边的三路路面、蓝方外塔（光罩 + 悬浮八面体）、伤害飘字与命中特效环 |
| `04_battle_fight.png` | 中路遭遇战：敌方无痕 / 炎霜压上、小兵交汇、翎羽「穿云箭」弹道在飞、技能进入冷却 |
| `05_shop.png` | 商店面板（3D 背景实时渲染） |
| `06_scoreboard.png` | 记分板（Tab） |
| `07_pause.png` | 暂停菜单 |
| `08_result.png` | 结算界面（胜负 / MVP / 双方数据） |

### 展台截图（第 2 阶段，仍在 `screenshots\`）

`01_lineup.png` 5 人全景 · `02_hero_tiebi.png` … `06_hero_xi.png` 5 名英雄单手特写 · `07_ult_tiebi.png` … `11_ult_xi.png` 5 套终极技能 · `12_ult_tiebi_raise.png` / `13_ult_yanshuang_fall.png` 动作瞬间。

## 文件结构

```
canyon-clash-3d/
├─ project.godot                        主场景 menu.tscn；autoload Game / Sfx；Forward+；MSAA 2x；阴影 4096；Glow
├─ menu.tscn / battle.tscn              主菜单（复用 2D）/ 3D 对局（根 Node2D + battle.gd）
├─ showcase.tscn                        英雄与武器试作展台（独立场景）
├─ 启动游戏.cmd / 启动展台.cmd
├─ 峡谷争锋3D_设计书.md / 摄像机参数示意.png / README.md
├─ scripts/
│  ├─ 逻辑层（沿用 2D）：data.gd  ai.gd  hero.gd(去绘制)  unit.gd(去绘制)  battle.gd(3D 版总控)  hud.gd  menu.gd  game.gd  audio.gd
│  ├─ 3D 表现层（新）：camera_rig.gd  world3d.gd(Stage3D)  terrain3d.gd  view3d.gd  fx3d.gd  aim3d.gd  overlay3d.gd
│  └─ 美术工具箱（展台阶段）：mat_kit.gd  fx_kit.gd  hero_builder.gd  showcase.gd  showcase_ui.gd
├─ shaders/                             既有 10 个（rim_lit spark ring beam dome orb slash ground_glow wing floor）
│                                       + 新增 5 个（canyon_ground water zone_circle zone_rect）
├─ tools/
│  ├─ sim_runner.gd/.tscn               无头整局模拟（沿用）
│  ├─ input_test.gd/.tscn               输入交互回归 19 项（沿用 + 新增 2 项 3D 检查）
│  ├─ shot_runner.gd/.tscn              3D 对局截图 8 张
│  ├─ bench.gd/.tscn                    实时性能基准
│  ├─ shot_showcase.gd/.tscn            展台截图 13 张
│  └─ draw_camera.py                    摄像机参数示意图
└─ screenshots/                         01–08 3D 对局；01_lineup–13_* 展台
```

## 已知取舍与后续可做

- 单位与地形均为**程序化低面数几何体 + 自写 shader**（无外部模型 / 贴图 / 动画骨骼）；英雄骨骼动画为程序化姿态（走动摆臂起伏、普攻前摇前倾探出、施法抬臂、受击 rim 闪白、阵亡缩小下沉），未上 Skeleton3D。
- 岩台按 `is_walkable` 粗网格自动生成，是「不可行走区的视觉化」而非逐格精确贴合；边界岩壁为示意。
- `FxKit` 的一次性特效为瞬时生成，同屏大量同时击杀时会有较多短命 MeshInstance3D（单次 < 0.3s 自动回收，实测帧率无压力）。
- 轻量档（`F9`）只关闭阴影与 SSAO，保留 Glow 与雾。
- 可继续做：英雄骨骼动画与技能专属 3D 演出（把展台 `FxKit` 的大招套件接到各英雄 ult）、小地图 3D 塔/英雄图标、手柄与触屏虚拟摇杆。
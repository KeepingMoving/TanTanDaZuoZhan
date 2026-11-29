# 弹弹大作战

横屏手机上的三分钟弹射竞技。按住空白处向后拉，让一颗软弹玩具球撞鼓连击、画圈抢地，或把对手推出安全圈。

| 你想做什么 | 从哪里开始 |
|---|---|
| 了解整款游戏，包括三种玩法和局外成长 | [完整 GDD](doc/01_游戏设计/00_完整GDD.md) |
| 查某个模块、调参或追踪改动 | [文档导航](doc/README.md) · [统一调参表](doc/01_游戏设计/09_调参表.md) · [变更记录](doc/03_测试与交付/03_变更记录.md) |
| 开发或提交修改 | [项目协作规范](AGENTS.md) · [工程目录与模块](doc/02_工程设计/01_模块与目录.md) |
| 验证交付、接手下一阶段 | [验收矩阵](doc/03_测试与交付/01_验收矩阵.md) · [里程碑与交接](doc/03_测试与交付/02_里程碑与交接.md) |

## 打开 Godot 工程

使用 Godot 4.7.2 stable，在项目管理器点“导入”，选择 [新建游戏项目/project.godot](新建游戏项目/project.godot)。本机也可以在仓库根目录用 PowerShell 打开编辑器。

```powershell
& 'D:\中关村\工具\Godot\Godot_v4.7.2-stable_win64.exe' --editor --path '.\新建游戏项目'
```

当前仓库包含设计规格和使用 GL Compatibility 的初始工程。主场景、可玩模式、联网服务均待开发。第一个可试玩版本以离线击鼓为目标。

## 核对当前交付

在仓库根目录运行以下命令。第一项应能找到工程，第二项应列出各分册，第三项应显示引擎缓存命中的忽略规则。具体玩法与设备测试以验收矩阵为准。

```powershell
Test-Path -LiteralPath '新建游戏项目/project.godot'
rg --files doc
git check-ignore -v -- '新建游戏项目/.godot/editor/project_metadata.cfg'
git diff --check
```

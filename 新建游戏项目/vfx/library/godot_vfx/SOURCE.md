# Godot VFX Library 适配来源

本目录的 `spark_particle2.png` 为上游原始贴图，`LICENSE.txt` 随文件保留。固定版本为 `6e8fc84ef426f82f747cd540823e1d5e1fdc563a`。Copyright (c) 2024 Godot VFX Library，MIT。[上游版本](https://github.com/haowg/GODOT-VFX-LIBRARY/tree/6e8fc84ef426f82f747cd540823e1d5e1fdc563a) · [许可证](LICENSE.txt)

| 本项目配方 | 上游场景 | 本项目中的适配 |
|---|---|---|
| [雾蓝疾行](../dash_wake.tres) | [dash_trail.tscn](https://github.com/haowg/GODOT-VFX-LIBRARY/blob/6e8fc84ef426f82f747cd540823e1d5e1fdc563a/addons/vfx_library/effects/dash_trail.tscn) | 延用冰蓝至透明的色阶、0.3 秒寿命及轻微散布，改用球的移动距离发射。 |
| [熔金火尾](../fireball_wake.tres) | [fireball_trail.tscn](https://github.com/haowg/GODOT-VFX-LIBRARY/blob/6e8fc84ef426f82f747cd540823e1d5e1fdc563a/addons/vfx_library/effects/fireball_trail.tscn) | 延用亮黄至深红的色阶、0.5 秒寿命与向上加速度，用火苗轮廓随滚动生成。 |
| [日冕连环](../combo_ring.tres) | [combo_ring.tscn](https://github.com/haowg/GODOT-VFX-LIBRARY/blob/6e8fc84ef426f82f747cd540823e1d5e1fdc563a/addons/vfx_library/effects/combo_ring.tscn) | 20 粒、25 像素发射半径、暖色衰减与无重力的圆周扩散，跟随碰撞接触点触发。 |
| [落金火星](../hit_sparks.tres) | [sparks.tscn](https://github.com/haowg/GODOT-VFX-LIBRARY/blob/6e8fc84ef426f82f747cd540823e1d5e1fdc563a/addons/vfx_library/effects/sparks.tscn) | 使用上游火星贴图、黄白渐变、30 粒、0.5 秒寿命、5 像素发射半径及向下重力，改用对局粒子池绘制。 |

这些配方在工作台使用本项目的运动、柔光及生命周期渐变控制。新增库还包含十二款本项目原创配方和两款从 [VFX 2D Free](../vfx_2d_free/SOURCE.md) 烘焙的动画。

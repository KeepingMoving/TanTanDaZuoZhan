# VFX 2D Free · 烟雾与爆光动画

VFX 2D Free by heyheythere — https://heyheythere.itch.io/vfx-2d-free — CC BY 4.0。Copyright (c) 2026 heyheythere。[固定上游版本](https://github.com/Spyridon-Pikoulas/godot-vfx-2d-free/tree/cb9f3344e2a84068e96128f2236ad4b4bb4cea22) · [许可证](LICENSE.txt) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

本项目将原版 [smoke](https://github.com/Spyridon-Pikoulas/godot-vfx-2d-free/blob/cb9f3344e2a84068e96128f2236ad4b4bb4cea22/addons/vfx_2d/shaders/smoke.gdshader) 与 [explosion](https://github.com/Spyridon-Pikoulas/godot-vfx-2d-free/blob/cb9f3344e2a84068e96128f2236ad4b4bb4cea22/addons/vfx_2d/shaders/explosion.gdshader) 连同同目录的 `vfx_common.gdshaderinc` 在 Godot 4.7.2 GL Compatibility 中渲染为透明的 `puffs.png`。第一行烟雾、第二行爆光，每行八格，每格 64 × 64 像素。以种子 0.317、进度 0.04 + 帧号 × 0.114 渲染，调为灰阶以便粒子配色，透明像素解除预乘。

游戏按每粒的归一化年龄选取图集中的一帧。工作台可以改变寿命、配色、运动和大小。[丝绒云烟](../cloud_puffs.tres) · [落日焰团](../solar_bloom.tres)

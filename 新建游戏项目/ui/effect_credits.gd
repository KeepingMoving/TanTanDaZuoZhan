extends AcceptDialog

# Bundled in exported games together with the image data.
const VFX_CREDITS := """[b]VFX 2D Free by heyheythere[/b]
[url=https://heyheythere.itch.io/vfx-2d-free]源作品[/url]　·　[url=https://creativecommons.org/licenses/by/4.0/]CC BY 4.0[/url]　© 2026 heyheythere
本游戏将烟雾与爆光着色器渲染为灰阶动画图集，并在对局中重新配色。

[b]Godot VFX Library[/b]
[url=https://github.com/haowg/GODOT-VFX-LIBRARY]源作品[/url]　·　MIT
本游戏使用火星贴图，并将四个粒子场景适配为拖尾与碰撞配方。

MIT License

Copyright (c) 2024 Godot VFX Library

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE."""

func _ready() -> void:
	title = "特效素材署名"
	ok_button_text = "关闭"
	var credits := RichTextLabel.new()
	credits.bbcode_enabled = true
	credits.selection_enabled = true
	credits.text = VFX_CREDITS
	credits.meta_clicked.connect(func(url: Variant) -> void: OS.shell_open(str(url)))
	add_child(credits)

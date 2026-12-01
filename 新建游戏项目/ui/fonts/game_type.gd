extends RefCounted
## 浏览器直接使用随游戏提供的中文字体。所有字号共用字形缓存。

const WEB_FACE := preload("res://ui/fonts/NotoSansSC-Regular.woff")
const FAMILY := ["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC", "Droid Sans Fallback", "Noto Sans"]
static var _web_bold: FontVariation

static func face(weight := 400) -> Font:
	if OS.has_feature("web"):
		if weight < 600:
			return WEB_FACE
		if _web_bold == null:
			_web_bold = FontVariation.new()
			_web_bold.base_font = WEB_FACE
			_web_bold.variation_embolden = 0.55
		return _web_bold
	var native := SystemFont.new()
	native.font_names = PackedStringArray(FAMILY)
	native.font_weight = weight
	return native

static func fit_native(regular: Font, bold: Font, density: float) -> void:
	if regular is SystemFont and not is_equal_approx(regular.oversampling, density):
		regular.oversampling = density
		(bold as SystemFont).oversampling = density

## Keep readable type and control sizes stable when WebGL lowers its render resolution.
static func layout_pixel_width(window: Window) -> float:
	if OS.has_feature("web"):
		var full_width: Variant = JavaScriptBridge.get_interface("window").tantanLayoutPixelWidth
		if (full_width is float or full_width is int) and full_width > 0:
			return float(full_width)
	return window.size.x

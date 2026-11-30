extends RefCounted
## Display names are presentation data. Account keys and match seats identify players.

const MAX_LENGTH := 10
const BOT_NAMES := [
	"阿满", "木木", "迟迟", "七喜", "阿渡", "松果", "半拍", "晚风", "山雀", "初晴", "阿禾",
	"团团", "白露", "小九", "南枝", "阿福", "呼呼", "椰青", "叮咚", "水獭", "铃兰", "拾月",
	"橘子皮", "小路灯", "慢半拍", "一勺糖", "海盐卷", "绕个圈", "麦芽糖", "风来啦", "小岛民", "米饭君", "阿栗呀",
	"别挤我", "半颗梨", "乌龙茶", "卷尾巴", "周小树", "海边见", "蓝袜子", "迟早赢", "鱼丸面", "趴趴熊", "回声谷",
	"冠军选手", "大杯奶茶", "云朵面包", "小熊汽水",
	"薄荷布丁", "偷吃月亮", "橘子同学", "满分弹手", "团子快跑", "乌龙半糖",
	"旋风土豆", "栗子船长", "芋泥啵啵", "小小鼓手", "冰镇西瓜", "草莓咕噜",
	"落日飞鱼", "月亮邮差", "海盐曲奇", "甜筒超人", "飞天饭团", "芝士年糕",
	"今天不熬夜", "一颗跳跳糖", "借我一阵风", "今天吃啥呀", "刚刚好路过", "月亮不加班", "路边捡星星",
	"你先我垫后", "一会儿就到", "我就蹭一下", "风里有回声", "再睡五分钟", "汽水冒泡了", "小熊请坐好",
	"糖别放太多", "落地先转圈", "我去吹吹风", "鼓点慢半拍", "从云上路过", "再来一碗面", "灯火正阑珊", "手滑也算招",
]
const PREFIXES := ["青柠", "蜜桃", "焦糖", "抹茶", "奶油", "芒果", "柚子", "星光", "椰香", "香草", "冰沙", "海盐"]
const SUFFIXES := ["汽水", "团子", "布丁", "泡芙", "船长", "丸子", "飞鱼", "队长", "饼干", "兔兔", "同学", "果冻"]

static func clean(value: Variant) -> String:
	if not value is String:
		return ""
	var result := ""
	for character: String in value.left(80):
		var code := character.unicode_at(0)
		if code < 32 or (code >= 127 and code <= 159) or code in [0x00ad, 0x061c, 0xfeff]:
			continue
		if (code >= 0x200b and code <= 0x200f) or (code >= 0x2028 and code <= 0x202e) or (code >= 0x2060 and code <= 0x206f):
			continue
		if code in [32, 0xa0, 0x3000] or (code >= 0x2000 and code <= 0x200a):
			if not result.is_empty() and not result.ends_with(" "):
				result += " "
		else:
			result += character
		if result.length() == MAX_LENGTH:
			break
	return result.strip_edges()

static func guest(serial: int) -> String:
	var prefix_count := PREFIXES.size()
	var noun := floori(float(serial) / prefix_count)
	return PREFIXES[posmod(serial, prefix_count)] + SUFFIXES[posmod(noun, SUFFIXES.size())]

static func practice_roster(player: String, count: int, rng: RandomNumberGenerator) -> PackedStringArray:
	var players := PackedStringArray([player])
	return players + draw_opponents(players, count, rng)

static func draw_opponents(players: PackedStringArray, count: int, rng: RandomNumberGenerator) -> PackedStringArray:
	var opponents := PackedStringArray()
	if count <= 0:
		return opponents
	var pool := PackedStringArray(BOT_NAMES)
	for player in players:
		pool.erase(player)
	var extra := 0
	while pool.size() < count:
		var candidate := guest(extra)
		var cycle := floori(float(extra) / (PREFIXES.size() * SUFFIXES.size()))
		if cycle > 0:
			candidate += str(cycle + 1)
		extra += 1
		if not players.has(candidate) and not pool.has(candidate):
			pool.append(candidate)
	var by_length: Dictionary[int, Array] = {}
	for nickname in pool:
		var length := nickname.length()
		if not by_length.has(length):
			by_length[length] = []
		by_length[length].append(nickname)
	var lengths: Array[int] = []
	for index in count:
		# Draw once from each available length before another length can repeat.
		if lengths.is_empty():
			lengths.assign(by_length.keys())
		var length: int = lengths.pop_at(rng.randi_range(0, lengths.size() - 1))
		var choices := by_length[length]
		opponents.append(choices.pop_at(rng.randi_range(0, choices.size() - 1)))
		if choices.is_empty():
			by_length.erase(length)
	return opponents

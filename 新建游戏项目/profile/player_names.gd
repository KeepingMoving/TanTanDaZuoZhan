extends RefCounted
## Display names are presentation data. Account keys and match seats identify players.

const MAX_LENGTH := 10
const BOT_NAMES := [
	"冠军选手", "大杯奶茶", "今天不熬夜", "一颗跳跳糖", "云朵面包", "小熊汽水",
	"薄荷布丁", "偷吃月亮", "橘子同学", "满分弹手", "团子快跑", "乌龙半糖",
	"旋风土豆", "栗子船长", "芋泥啵啵", "小小鼓手", "冰镇西瓜", "草莓咕噜",
	"落日飞鱼", "月亮邮差", "海盐曲奇", "甜筒超人", "飞天饭团", "芝士年糕",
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
	for index in count:
		var pick := rng.randi_range(0, pool.size() - 1)
		opponents.append(pool[pick])
		pool[pick] = pool[pool.size() - 1]
		pool.resize(pool.size() - 1)
	return opponents

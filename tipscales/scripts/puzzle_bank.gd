extends RefCounted

# TIP THE SCALES' PUZZLE BANK (2026-12-06): puzzles generated ahead of time and shipped with the game, so a level never
# waits for one. Generating took about 1.4 s a try at level 7 on a desktop, and a level keeps the hardest of `tries`
# (the endless top level adds a try a step): 11 s a puzzle at step 5, several times that on a phone, and the web build,
# with no threads, froze while it worked.
#
# THE BANK (`res://tipscales/data/puzzle_bank.tres`, made by devtools/bots/make_tipscales_bank.sh): per level, the
# level's settings it was made for (`sig`) and its puzzles SORTED BY DEPTH (the rounds of deduction they need), each made
# with ONE try. A level that changes its settings no longer matches its bank and generates as before, until the bank is
# rebuilt.
#
# DRAWING ONE AS HARD AS "THE HARDEST OF n TRIES": the hardest of n random puzzles sits at a rank q in the sorted bank
# with P(q' < q) = q^n, so a draw at rank u^(1/n) (u uniform) is exactly that, whatever n is -- and n costs nothing now.
# Every drawn puzzle has its colors and its crates within each color shuffled (the logic is the same, the board new),
# and the last RECENT drawn are not drawn again.
#
# THE TEXT FORM: the answer as one digit per crate, "|", then the clues joined by ",": each the type (one digit), its
# crates (one base-36 character each, ARITY of them) and its brass weight k (one digit).

const PATH: String = "res://tipscales/data/puzzle_bank.tres"
const RECENT: int = 60
const B36: String = "0123456789abcdefghijklmnopqrstuvwxyz"
# puzzle.gd's ARITY: how many crates each clue type names
const ARITY: Array = [2, 2, 3, 3, 4, 3, 2, 3]

static var _levels: Dictionary = {}
static var _loaded: bool = false
static var _recent: Array = []

static func signature(cfg: Dictionary) -> String:
	return "%d,%d,%s,%d,%d" % [int(cfg["colors"]), int(cfg["crates"]), str(cfg["mix"]), int(cfg["spare"]), int(cfg["k_max"])]

static func encode(p: RefCounted) -> String:
	var ans: String = ""
	for v: int in p.get("answer"):
		ans += str(v)
	var parts: PackedStringArray = PackedStringArray()
	for cl: Dictionary in p.get("clues"):
		var s: String = str(int(cl["t"]))
		for c: int in cl["c"]:
			s += B36[c]
		s += str(int(cl["k"]))
		parts.append(s)
	return ans + "|" + ",".join(parts)

static func _load() -> void:
	_loaded = true
	if not ResourceLoader.exists(PATH):
		return
	var res: Resource = load(PATH)
	if res != null and res.has_meta("levels"):
		_levels = res.get_meta("levels")

# A puzzle for this level's settings and `tries`, filled into `p` (a puzzle.gd made with the level's colors and
# crates); false when the bank has none for these settings.
static func draw_into(p: RefCounted, cfg: Dictionary, rng: RandomNumberGenerator) -> bool:
	if not _loaded:
		_load()
	var key: String = str(int(cfg["id"]))
	if not _levels.has(key):
		return false
	var lv: Dictionary = _levels[key]
	if str(lv["sig"]) != signature(cfg):
		return false
	var codes: PackedStringArray = lv["codes"]
	var depths: PackedInt32Array = lv["depths"]
	var n: int = codes.size()
	if n == 0:
		return false
	var tries: float = maxf(1.0, float(cfg["tries"]))
	var idx: int = 0
	for _attempt in 8:
		idx = mini(n - 1, int(pow(rng.randf(), 1.0 / tries) * float(n)))
		if not _recent.has(key + ":" + str(idx)):
			break
	_recent.append(key + ":" + str(idx))
	if _recent.size() > RECENT:
		_recent.pop_front()
	_decode_into(p, codes[idx], rng)
	p.set("depth", depths[idx])
	return true

static func _decode_into(p: RefCounted, code: String, rng: RandomNumberGenerator) -> void:
	var rows: int = int(p.get("rows"))
	var cols: int = int(p.get("cols"))
	var halves: PackedStringArray = code.split("|")
	# the shuffle: a new place for every crate -- its color's row moved, its letter within the color moved
	var row_perm: Array = range(rows)
	_shuffle(row_perm, rng)
	var to: PackedInt32Array = PackedInt32Array()
	to.resize(rows * cols)
	for r in rows:
		var col_perm: Array = range(cols)
		_shuffle(col_perm, rng)
		for c in cols:
			to[r * cols + c] = int(row_perm[r]) * cols + int(col_perm[c])
	var answer: PackedInt32Array = PackedInt32Array()
	answer.resize(rows * cols)
	for i in rows * cols:
		answer[to[i]] = int(halves[0][i])
	var clues: Array = []
	for s: String in halves[1].split(",", false):
		var t: int = int(s[0])
		var crates: Array = []
		for j in int(ARITY[t]):
			crates.append(to[B36.find(s[1 + j])])
		clues.append({"t": t, "c": crates, "k": int(s[1 + int(ARITY[t])])})
	_shuffle(clues, rng)
	p.set("answer", answer)
	p.set("clues", clues)
	p.call("_index_clues")

static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = a[i]
		a[i] = a[j]
		a[j] = tmp

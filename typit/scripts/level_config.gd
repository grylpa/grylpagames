class_name TypitLevelConfig

# NIGHT WIRE's levels (the game was Typit until 2026-12-05; its folder and save key stay `typit`).
#
# THE GOAL: type a message quickly AND cleanly. A level is a PACE to keep -- each telegram has a deadline on the wall
# clock worked out from the level's words a minute -- and its texts grow: short lowercase words, then sentences, then
# capitals, then numbers and punctuation. The keyboard's SIZE is no longer a level (smaller keys train aiming at
# tiny targets, not writing): it is a setting, KEY_SIZES, chosen in the game's menu.
#
# wpm            : the pace, in words a minute (a word = 5 letters, spaces included, the usual typing measure)
# texts          : which pool the telegrams come from: "short", "long" (lowercase in the pool) or "marks" (written
#                  with their own capitals, numbers and punctuation)
# case           : how a "short"/"long" text is shown: "lower" or "sentence" (its first letter a capital)
# case_sensitive : true = Shift is shown and the case must match
# max_len        : the most letters a telegram has (cut at a word); 0 = the whole text
# telegrams      : telegrams in the level
# pass_pct       : a telegram passes with at least this % of its letters right (at most 1 in 20 wrong, at least 1
#                  allowed), sent before its train; the level passes when all but `late_ok` telegrams pass
const LEVELS: Array = [
	{"level": 1, "wpm": 10.0, "texts": "short", "case": "lower",    "case_sensitive": false, "max_len": 24, "telegrams": 6, "pass_pct": 95, "late_ok": 1},
	{"level": 2, "wpm": 14.0, "texts": "short", "case": "lower",    "case_sensitive": false, "max_len": 30, "telegrams": 6, "pass_pct": 95, "late_ok": 1},
	{"level": 3, "wpm": 18.0, "texts": "long",  "case": "lower",    "case_sensitive": false, "max_len": 40, "telegrams": 6, "pass_pct": 95, "late_ok": 1},
	{"level": 4, "wpm": 22.0, "texts": "long",  "case": "sentence", "case_sensitive": true,  "max_len": 46, "telegrams": 6, "pass_pct": 95, "late_ok": 1},
	{"level": 5, "wpm": 26.0, "texts": "long",  "case": "sentence", "case_sensitive": true,  "max_len": 54, "telegrams": 6, "pass_pct": 95, "late_ok": 1},
	{"level": 6, "wpm": 30.0, "texts": "marks", "case": "",         "case_sensitive": true,  "max_len": 0,  "telegrams": 6, "pass_pct": 95, "late_ok": 1},
	{"level": 7, "wpm": 35.0, "texts": "marks", "case": "",         "case_sensitive": true,  "max_len": 0,  "telegrams": 6, "pass_pct": 95, "late_ok": 1},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"wpm": ["mul", 1.05, 80.0]}

# The time a telegram allows on top of the pace: reading it first, and the reach for the Send key.
const GRACE_SEC: float = 4.0

# THE KEYBOARD'S SIZE, a setting (Large / Medium / Small). Desktop key width and height; on a phone the keyboard
# spans `mobile_w` of the screen's width and the key height is `mobile_key_h`. Large is the old level 1's keys, Small
# about the old level 4's (below that a tap stops being fair).
const KEY_SIZES: Array = [
	{"name": "Large",  "key_w": 62.0, "key_h": 58.0, "mobile_key_h": 60.0, "mobile_w": 1.0},
	{"name": "Medium", "key_w": 50.0, "key_h": 46.0, "mobile_key_h": 52.0, "mobile_w": 0.92},
	{"name": "Small",  "key_w": 38.0, "key_h": 34.0, "mobile_key_h": 44.0, "mobile_w": 0.84},
]

static func get_level(level_id: int) -> Dictionary:
	for lv: Dictionary in LEVELS:
		if int(lv["level"]) == level_id:
			return lv
	return LEVELS[LEVELS.size() - 1]

static func max_level() -> int:
	return LEVELS.size()

# Seconds a telegram allows at a pace: the TAPS a perfect typist needs at the level's taps a second, + GRACE_SEC.
# It counted LETTERS until 2026-12-06, but a capital is Shift + the letter and a digit or a mark means "123" and back
# ("ABC"): "Nell had a boy, 7 lb. Both well. Love, Sam." is 43 letters and 57 taps, so the marks levels asked some
# telegrams for a pace up to 8% over the level's (devtools/bots/typit_taps.py). Now every telegram asks exactly it.
static func deadline_sec(text: String, wpm: float, case_sensitive: bool) -> float:
	return float(taps_for(text, case_sensitive)) / (maxf(1.0, wpm) * 5.0 / 60.0) + GRACE_SEC

# The keyboard (level.gd): letters on the first layer, digits and marks on the "123" layer, space on both, Shift a
# single tap that holds for the next letter only, and Send at the end.
static func taps_for(text: String, case_sensitive: bool) -> int:
	var on_letters: bool = true
	var n: int = 0
	for i in text.length():
		var ch: String = text[i]
		if ch == " ":
			n += 1
		elif ch.to_lower() != ch.to_upper():
			if not on_letters:
				n += 1
				on_letters = true
			n += 2 if (case_sensitive and ch == ch.to_upper()) else 1
		else:
			if on_letters:
				n += 1
				on_letters = false
			n += 1
	return n + 1

# TELEGRAMS. Old wire style -- "stop" ends a sentence -- short and everyday; nothing sad, nothing about money owed.
const SHORT: Array = [
	"arrive monday stop",
	"all well here stop",
	"train late stop wait",
	"bring the red coat",
	"meet me at noon",
	"home friday night",
	"the cat is fine stop",
	"keys under the mat",
	"rain all week stop",
	"save me a seat",
	"call when you land",
	"happy birthday stop",
	"the roses are up",
	"pick up fresh bread",
	"wait for my letter",
	"room booked stop",
	"we won the cup stop",
	"leave the light on",
	"bring the map stop",
	"see you at dawn",
]

const LONG: Array = [
	"arriving tuesday on the late train stop please meet me",
	"the parcel left this morning stop it should reach you by friday",
	"all is well at the farm stop the new calf is strong",
	"missed the boat stop taking the next one at six",
	"the play opens saturday stop two seats kept for you",
	"rain held us up stop we will cross the hills tomorrow",
	"found your old trunk in the attic stop shall i send it",
	"the garden is in bloom stop come before the roses fade",
	"your brother passed his exams stop he wants a bicycle",
	"snow on the pass stop the road is shut until monday",
	"lost my gloves on the train stop ask the station master",
	"the band will play at the hall stop bring your dancing shoes",
	"we reached the coast at noon stop the sea is calm",
	"the new stove works well stop the kitchen is warm at last",
	"please water the plants stop back in ten days",
	"bought a small boat stop we sail on sunday if fair",
	"the twins said their first words stop both said cake",
	"the bridge is mended stop the mail coach runs again",
	"your letter came today stop the photographs made us laugh",
	"the bakery opened on main street stop the bread is good",
]

const MARKS: Array = [
	"Arrive 6:40, platform 3. Bring the blue case.",
	"Room 12 at the Grand Hotel. Ask for Mr. Hart.",
	"Train No. 7 is late. Wait at gate B until 9.",
	"Sold 40 crates at 3 each. Back on the 14th!",
	"Meet at 5 Elm Road, 2nd floor. Ring twice.",
	"Ship sails at 11:30. Pier 4, berth 2. Hurry!",
	"Order 2 dozen eggs and 3 loaves for Sunday.",
	"Concert at 8. Tickets at the door, row F, 9-10.",
	"Nell had a boy, 7 lb. Both well. Love, Sam.",
	"Exam on May 3. Room 21. Bring 2 pencils.",
	"Bus 46 to the coast leaves at 7:15 sharp.",
	"The 3:10 is full. Booked the 4:45 instead.",
	"Wire 50 to Paris office by Friday, please.",
	"Dinner for 6 on the 22nd. Bring the cake!",
	"Gate 9 closes at 10. Do not be late, Ben.",
]

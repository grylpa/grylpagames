extends Node

const CATEGORY_ORDER: Array = ["Brain twisters", "Attention & Speed", "Serenity", "Memory & Speed", "Reflexes", "Planning", "Memory & Navigation", 
"Recognition", "Language"]

# [0]=folder, [1]=display_name, [2]=description, [3]=category, [4]=needs_login (false), [5]=supports mobile (true), [6]=supports desktop (true))
var games = [
	["aliens",        "Aliens",         "Work the spaceport gates",                               "Brain twisters"],
	["sortingrobots", "Sorting Robots", "Sort items by hidden rules",                             "Brain twisters"],
	["bucketmadness", "Pockets",        "Send rolling balls into the right pocket",               "Brain twisters"],
	["monkeyc",       "Apprentice",     "Guess the rules",                                        "Brain twisters"],
	["change",        "Change",         "Pay the exact amount",                                   "Brain twisters"],
	["tipscales",     "Tip the Scales", "Weigh the crates with nothing but balance scales",       "Brain twisters"],

	["gorilla",       "Gorilla",        "Eat apples and rescue the lost baby gorillas",           "Attention & Speed"],
	["pickpocket",    "Pickpocket",     "Follow the ball and catch the pickpocket",               "Attention & Speed"],
	["wolves",        "Wolves",         "Guard your flock from the wolves",                       "Attention & Speed"],
	["didi",          "Pinpoint",       "Catch the courier and the lookout in a flash of lightning", "Attention & Speed"],
	["ddooo",         "Witness",        "Remember what flashed, and where",                         "Attention & Speed"],
	["pop",           "Glimpse",        "Catch it out of the corner of your eye",                 "Attention & Speed"],
	["ooo",           "Lineup",         "Pick the culprit out of the lineup",                     "Attention & Speed"],

	["dino",          "Dino",           "Swipe to say if you've seen the card already",           "Memory & Speed"],
	["dinoback",      "Dino N-Back",    "Does this card match the one N cards back?",             "Memory & Speed"],
	["movingcards",   "Moving Cards",   "Remember moving cards",                                  "Memory & Speed"],
	["mosaic",        "Mosaic",         "Rebuild the picture faster every round",                 "Memory & Speed"],
	["lighthouse",    "Lighthouse",     "Sail through the night by the lighthouse's beam",        "Memory & Speed"],

	["taxi",          "Taxi",           "Be a station manager and owner",                         "Planning"],
	["storm",         "Storm",          "Save your house from the storm",                         "Planning"],
	["guidem",        "Valet",          "Help your players reach their targets",                  "Planning"],
	["pneumo",        "Air Tubes",      "Route every capsule to its gate without a crash",        "Planning"],
	["parkem",        "Detour",         "Don't allow the monsters to reach their goals",          "Planning"],
	["ants",          "Ants",           "Keep the colony from carrying the food home",            "Planning"],
	
	["whack",         "Whack",          "Tap quickly and accurately. Avoid decoys",               "Reflexes"],
	["ptbits",        "Nudge",          "Nudge every ball into its own basket",     			  "Reflexes"],
	["typit",         "Night Wire",     "Type the telegrams before the last train leaves",        "Reflexes", false, true, true],

	["breathe",       "Breathe",        "Track your breathing rhythm and consistency",            "Serenity"],
	["udbr",          "Buoy",           "Float up and down with your breath",                     "Serenity"],
	["crack",         "Crack the Safe", "Crack the safe with your breath",                        "Serenity"],
	["mother",        "Mother Snake",   "Follow the mother snake's breathing path",               "Serenity"],

	["couples",       "Couples",        "Find the two identical cards",                           "Recognition"],
	["friends",       "Friends",        "Recognize your friends on an evening stroll",            "Recognition"],
	["weris",         "Weris",          "Find people in a crowd",                                 "Recognition"],
	["polkadots",     "Polka Dots",     "Identify the scatter of dots",                           "Recognition"],

	["mmm",           "Mind Palace",    "Explore and remember the room colors",                   "Memory & Navigation"],
	["lightsout",     "Lights Out",     "Remember your path, goal, and obstacles",                "Memory & Navigation"],
	["deliverem",     "Dispatch",       "Remember the delivery order",                            "Memory & Navigation"],
	["delemfp",       "Headlights",     "Deliver packets in order while zoomed in",               "Memory & Navigation"],

	# ["matchws",       "Matchws",        "Learn new words",                                        "Language", true],

]

# GAMES HIDDEN FROM THE PLAYER: list a game's folder here to take it out of the app without deleting
# anything -- e.g. HIDDEN_GAMES = ["monkeyc"] hides Apprentice. It disappears from the game chooser
# and the progress screens; its files, saved scores and settings are untouched, and everything that
# keeps data in order (file renames on login, score sync) still covers it. Take it off the list to
# bring the game back.
const HIDDEN_GAMES: Array = [
	"monkeyc",                              # Apprentice: its first minute is all watching (2026-11-15)
	"ddooo", "pop", "ooo",                  # Witness, Glimpse, Lineup: Pinpoint is kept for that skill
	"breathe", "udbr", "crack", "mother",   # the Serenity games do not belong in this collection
]

func is_hidden(folder: String) -> bool:
	return HIDDEN_GAMES.has(folder)

# Games that have an authored coached tutorial ({folder}/scripts/tutorial.gd). This drives the
# automatic first-run tutorial and the suppression of the instructions wall for those games; the
# two buttons that offer a tutorial (the game's main menu and its instructions screen) instead test
# whether the game's main.gd defines start_tutorial(). Add a folder here as each tutorial is
# written — see docs/tutorials.md for the recipe.
var tutorials: Array = ["ants", "aliens", "breathe", "bucketmadness", "change", "couples", "crack", "ddooo", "delemfp", "deliverem", "didi", "dino", "dinoback", "gorilla", "guidem", "lighthouse", "lightsout", "mmm", "monkeyc", "mother", "ooo", "parkem", "pickpocket", "pneumo", "pop", "ptbits", "sortingrobots", "storm", "taxi", "tipscales", "udbr", "whack", "wolves"]

func has_tutorial(folder: String) -> bool:
	return folder in tutorials

# the games' order in this file, before any player's own (the last played first) was laid over it
var _first_order: Array = []

func back_to_first_order() -> void:
	if not _first_order.is_empty():
		games.sort_custom(func(a: Array, b: Array) -> bool: return _first_order.find(a[0]) < _first_order.find(b[0]))

func move_to_top(folder: String):
	if _first_order.is_empty():
		for g: Array in games:
			_first_order.append(g[0])
	for i in games.size():
		if games[i][0] == folder:
			if i > 0:
				games.insert(0, games.pop_at(i))
			return

# Optional fields on a game row, past the four every row carries:
#   [4] needs_login   [5] runs on mobile   [6] runs on desktop
# A row that stops short of a field takes the default: no login needed, and the game is offered on
# both platforms. Only a game that is meaningless on one of them has to say so.
const IDX_NEEDS_LOGIN: int = 4
const IDX_SUPPORTS_MOBILE: int = 5
const IDX_SUPPORTS_DESKTOP: int = 6

func supports_mobile(g) -> bool:
	return true if g.size() <= IDX_SUPPORTS_MOBILE else bool(g[IDX_SUPPORTS_MOBILE])

func supports_desktop(g) -> bool:
	return true if g.size() <= IDX_SUPPORTS_DESKTOP else bool(g[IDX_SUPPORTS_DESKTOP])

# Whether to offer this game on the device we are actually running on. Typit, for one, only makes
# sense with a touch keyboard, so it is hidden on desktop. Score sync deliberately does NOT use
# this: a game hidden here may still have scores from the player's other device.
func runs_on_this_platform(g) -> bool:
	if is_hidden(str(g[0])):
		return false
	return supports_mobile(g) if MainGlobals.is_mobile() else supports_desktop(g)

# A LINK TO ONE GAME (2026-11-23): grylpa.com/games/nomizo/?game=tip-the-scales opens that game's menu. The name in the
# link is the display name in lowercase with every run of other characters a "-" ("Dino N-Back" -> "dino-n-back");
# devtools/make_game_links.py makes the site's per-game pages with the same rule -- change both together.
func link_slug(display_name: String) -> String:
	var out: String = ""
	for ch in display_name.to_lower():
		var letter_or_digit: bool = (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9")
		if letter_or_digit:
			out += ch
		elif not out.is_empty() and not out.ends_with("-"):
			out += "-"
	return out.trim_suffix("-")

# the folder of the game a link names (by its link name or its folder), or "" when none here can be played
func folder_for_link(link: String) -> String:
	var wanted: String = link.strip_edges().to_lower()
	if wanted.is_empty():
		return ""
	for g in games:
		if (wanted == str(g[0]) or wanted == link_slug(str(g[1]))) and runs_on_this_platform(g):
			return str(g[0])
	return ""

# set to value of game folder if a single game
var single_game = ""
# var single_game = "mmm"

var use_BE = false
# Controls whether user_events and user_game_states are written to.
# These are analytics/log tables only — no game logic reads from them.
# Disable to reduce network traffic without affecting score sync.
var use_BE_logging: bool = false

var is_anonymous_user: bool = false

var show_reset_scores: bool = false

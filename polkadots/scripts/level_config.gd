class_name PolkadotsLevelConfig

# num_options        : how many choices shown
# dot_density        : 0..100 percentage of letter pixels turned into dots
# dot_radius         : radius of each dot in pixels
# timeout_sec        : auto-advance as wrong after this many seconds
# rounds_per_level   : rounds before session ends
# option_display_sec : 0 = always visible; >0 = the choices' letters fade after N sec, and the tap is from memory of where each was. It
#                      follows the round's own pace (level.gd). ALWAYS WELL UNDER timeout_sec, AND SHORT: until 2026-12-28 it was 5-2.5 s
#                      in rounds of 3-2 s, so the letters never faded for anyone and levels 5-8 were all the same level. Now each level
#                      up gives less time to learn the choices (devtools/bots/people_sim.py)
# glow               : the level's fireflies (bright: they are all there is to see)
# letter_size        : font size of options
# pass_pct           : accuracy (%) needed to move on. Below it the SAME level is played again.
#                      A level is `rounds_per_level` rounds long, so only a few percentages are
#                      even REACHABLE: out of 10 rounds a score is a multiple of 10, out of 12 it
#                      is 0/8/16/25/33/41/50/58/66/75/83/91/100. Set this to one of them, or the
#                      card promises a bar that cannot be met — "need 65%" out of 10 rounds really
#                      means 7/10, i.e. 70%. Recheck these whenever rounds_per_level changes.
#                      As set: 6/10, 6/10, 7/10, 7/10, 7/10, 9/12, 9/12, 10/12.

# don't use more than 5 options

# pass_pct is AT MOST 75 (2026-11-15): the adaptive pace (level.gd) settles a player near 80% right
# wherever the time limit is what holds them back, so a bar at 80% or more would fail them for playing
# exactly where the game puts them.
const LEVELS: Array = [
	{"level": 1, "num_options": 3, "dot_density": 1.5, "dot_radius": 16.0, "timeout_sec": 4.0, "rounds_per_level": 10, "option_display_sec": 0.0, "letter_size": 120, "pass_pct": 60,
	"glow": Color(1.00, 0.80, 0.26)},
	{"level": 2, "num_options": 3, "dot_density": 0.9, "dot_radius": 16.0, "timeout_sec": 4.0, "rounds_per_level": 10, "option_display_sec": 0.0, "letter_size": 110, "pass_pct": 60,
	"glow": Color(0.80, 1.00, 0.34)},
	{"level": 3, "num_options": 4, "dot_density": 0.5, "dot_radius": 12.0, "timeout_sec": 4.0, "rounds_per_level": 10, "option_display_sec": 0.0, "letter_size": 100, "pass_pct": 70,
	"glow": Color(1.00, 0.66, 0.24)},
	{"level": 4, "num_options": 4, "dot_density": 0.5, "dot_radius": 12.0, "timeout_sec": 4.0, "rounds_per_level": 10, "option_display_sec": 2.6, "letter_size": 100, "pass_pct": 70,
	"glow": Color(0.52, 1.00, 0.62)},
	{"level": 5, "num_options": 5, "dot_density": 0.4, "dot_radius": 10.0, "timeout_sec": 3.8, "rounds_per_level": 10, "option_display_sec": 2.1, "letter_size": 90, "pass_pct": 70,
	"glow": Color(1.00, 0.88, 0.48)},
	{"level": 6, "num_options": 5, "dot_density": 0.5, "dot_radius":  9.0, "timeout_sec": 3.5, "rounds_per_level": 12, "option_display_sec": 1.7, "letter_size": 90, "pass_pct": 75,
	"glow": Color(1.00, 0.58, 0.34)},
	{"level": 7, "num_options": 5, "dot_density": 0.5, "dot_radius":  8.0, "timeout_sec": 3.2, "rounds_per_level": 12, "option_display_sec": 1.35, "letter_size": 80, "pass_pct": 75,
	"glow": Color(0.68, 1.00, 0.46)},
	{"level": 8, "num_options": 5, "dot_density": 0.5, "dot_radius":  8.0, "timeout_sec": 2.9, "rounds_per_level": 12, "option_display_sec": 1.0, "letter_size": 80, "pass_pct": 75,
	"glow": Color(1.00, 0.76, 0.34)},
]

# THE TOP LEVEL IS ENDLESS (2026-12-05, every game): each time the last level is passed in a play, the next one is a step
# harder by these rules (GenericGameUtil.endless_cfg: ["mul", factor, limit] or ["add", per step, limit]).
const ENDLESS: Dictionary = {"timeout_sec": ["mul", 0.95, 1.8], "option_display_sec": ["mul", 0.95, 0.6]}



#   The agent icon sizes are in _cluster_agent_scale (line ~346):                                                                                                                                                                                                                               
#   3: return 0.19 if is_corner else 0.22                                                                                                                                                                                                                                                       
#   Reduce these if the sprites themselves overlap even when positions look right.                                                                                                                                                                                                              
                                                      
# ✻ Crunched for 2m 29s                                                                                                                                                                                                                                                                         
                                                                                          
# ❯ ok but what about the distance between elements in the cluster, and the distance of the cluster from the center?                                                                                                                                                                            
                                                                                                                                                                                                                                                                                              
# ● Distance of cluster from center — controlled by the lerp factor at line ~302:                                                                                                                                                                                                               
#   var base_px: Vector2 = center_px.lerp(edge_px, 0.7)                                                                                                                                                                                                                                         
#   0.7 means the cluster anchor sits 70% of the way from center to the edge. Increase → clusters move outward; decrease → move inward. This affects all clusters (all directions, all option counts) equally.                                                                                  
                                                                                                                                                                                                            
#   Distance between elements within a cluster — for the 3-option case, s (the overall spread) combined with the multipliers controls it:                                                                                                                                                       
#   - Outer point distance from base_px: s * 0.55                                                                                                                                                                                                                                               
#   - Inner pair distance from base_px (radially): s * 0.4                                                                                                                                                                                                                                      
#   - Inner pair distance from base_px (sideways): s * 0.6                                                                                                                                                                                                                                      
                                                                                                                                                                                                                                                                                              
#   So the gap between outer point and inner pair = (0.55 + 0.4) * s along the inward axis. Increasing s (line 320: t * 0.44 / t * 0.38) scales all three simultaneously. To change inter-element spacing without moving the cluster anchor, change s. To move the whole cluster without        
#   changing spacing, change the 0.7 lerp factor.    
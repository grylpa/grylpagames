extends RefCounted
# A PICTURE THAT ANOTHER DRAWING STANDS IN FOR IS NOT DRAWN (2026-12-25, the author: "some games still use backgrounds that are never
# seen ... thus taking unnecessary cpu and mem"). The game's old sprites are kept -- their code turns, shows and tints them -- with
# their pixels hidden by a self_modulate alpha of 0; the engine still sent every one to the screen, fully clear. `mute(sprite)` takes
# back what it drew whenever its own alpha is 0; its children are untouched. Load by path. devtools/probe_unseen.gd finds such things.

static func mute(ci: CanvasItem) -> void:
	if ci == null or ci.has_meta("muted"):
		return
	ci.set_meta("muted", true)
	ci.draw.connect(func() -> void:
		if ci.self_modulate.a < 0.01:
			RenderingServer.canvas_item_clear(ci.get_canvas_item()))
	ci.queue_redraw()

class_name Flask
extends RefCounted
## The healing flask (M52): SimPlayer's DRINK action, kept here beside the action machine's other
## rules (SimPlayer._keep_acting) because sim_player.gd is near gdlint's line limit. Charges are
## rolled back (SimPlayer.flask_charges); the worn flask sets flask_max (Loadout, GEAR); a death
## and a finished rest fill them (SimPlayer._respawn, Inventories.rest).
##
## Rules:
## - A DRINK press starts it only when free to act (no action), on the ground, with a charge.
## - The wind-up (Tuning.drink_windup) can be hit: any hit staggers a drink (_take_hit), and
##   before the wind-up ends nothing is spent.
## - At the end of the wind-up one charge goes and Tuning.flask_heal is healed; the drink then
##   runs to Tuning.drink_time. Walking goes on at Tuning.drink_move of the walk speed; no roll
##   cancels it.


## From the free branch of SimPlayer._advance_action, with a DRINK press queued.
static func start(p: SimPlayer) -> void:
	p.queued = SimPlayer.Queued.NOTHING
	if p.flask_charges > 0 and p.grounded:
		p._set_action(SimPlayer.Action.DRINK)


## One tick of a drink: true while it goes on.
static func keep(p: SimPlayer, t: Tuning) -> bool:
	if p.action_time == windup_ticks(p, t) and p.flask_charges > 0:
		p.flask_charges -= 1
		p.health = minf(p.max_health(), p.health + t.flask_heal)
		if EventLog.server:
			EventLog.note("drink", {"peer": p.peer_id, "left": p.flask_charges})
	return p.action_time < Combat.ticks(t.drink_time / p.stats.flask_speed)


## In the part of a drink a hit wastes nothing of (views show the raise).
static func in_windup(p: SimPlayer) -> bool:
	return p.action == SimPlayer.Action.DRINK and p.action_time < windup_ticks(p, Tuning.data())


## Ticks of the wind-up, shorter with Stats.flask_speed (M53 trinkets).
static func windup_ticks(p: SimPlayer, t: Tuning) -> int:
	return Combat.ticks(t.drink_windup / p.stats.flask_speed)

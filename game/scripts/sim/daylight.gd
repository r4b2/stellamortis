class_name Daylight
extends RefCounted
## Time of day (M44): a pure function of world seconds, the same on every peer from the synced
## world time (Net.world_time). Not rolled back, decides nothing in the sim; the views light the
## world from it. Night is Tuning.night_share of the day around midnight, dawn and dusk
## Tuning.twilight_hours each on its edges, the rest is day.

enum Phase { NIGHT, DAWN, DAY, DUSK }


## Hour of the day, 0 to 24 (0 is midnight). World second 0 is Tuning.day_start_hour.
static func hour(world_seconds: float) -> float:
	var t := Tuning.data()
	return fposmod(t.day_start_hour + world_seconds / t.day_length * 24.0, 24.0)


static func phase(world_seconds: float) -> Phase:
	var h := hour(world_seconds)
	var b := bounds()
	if h < b[0] or h >= b[3]:
		return Phase.NIGHT
	if h < b[1]:
		return Phase.DAWN
	if h < b[2]:
		return Phase.DAY
	return Phase.DUSK


## How far into its phase the time is, 0 to 1 (blends dawn and dusk).
static func progress(world_seconds: float) -> float:
	var h := hour(world_seconds)
	var b := bounds()
	match phase(world_seconds):
		Phase.NIGHT:
			return fposmod(h - b[3], 24.0) / (24.0 - b[3] + b[0])
		Phase.DAWN:
			return (h - b[0]) / (b[1] - b[0])
		Phase.DAY:
			return (h - b[1]) / (b[2] - b[1])
	return (h - b[2]) / (b[3] - b[2])


## The first world second (from 0) at that hour of the day (--time pins the view to it).
static func seconds_at(at_hour: float) -> float:
	var t := Tuning.data()
	return fposmod(at_hour - t.day_start_hour, 24.0) / 24.0 * t.day_length


## 0 at night, 1 by day, rising through dawn and falling through dusk.
static func light(world_seconds: float) -> float:
	match phase(world_seconds):
		Phase.NIGHT:
			return 0.0
		Phase.DAWN:
			return progress(world_seconds)
		Phase.DAY:
			return 1.0
	return 1.0 - progress(world_seconds)


## Hours where dawn, day, dusk and night start.
static func bounds() -> PackedFloat32Array:
	var t := Tuning.data()
	var dawn := 12.0 * t.night_share
	var dusk := 24.0 - dawn - t.twilight_hours
	return PackedFloat32Array([dawn, dawn + t.twilight_hours, dusk, 24.0 - dawn])

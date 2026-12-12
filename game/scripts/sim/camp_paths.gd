class_name CampPaths
extends RefCounted
## M75: the paths between a realm's places to find (PoiSite), which Spawner.points leans its
## camps toward: great circles from each place to its NEIGHBOURS nearest. Pure.

## A camp candidate WIDTH m off the nearest path is kept at about a third of the chance of one
## on it (a Gaussian falloff), and never below FLOOR.
const NEIGHBOURS := 2
const WIDTH := 100.0
const FLOOR := 0.1


## The great circles between each place and its NEIGHBOURS nearest, each as
## [one end, the other end, the circle's normal] (unit vectors from the realm's center).
static func of(places: Array[PoiSite]) -> Array[PackedVector3Array]:
	var paths: Array[PackedVector3Array] = []
	var seen := {}
	for site in places:
		var others := places.filter(func(other: PoiSite) -> bool: return other != site)
		others.sort_custom(
			func(x: PoiSite, y: PoiSite) -> bool:
				return x.direction.dot(site.direction) > y.direction.dot(site.direction)
		)
		for other: PoiSite in others.slice(0, NEIGHBOURS):
			var pair := Vector2i(mini(site.index, other.index), maxi(site.index, other.index))
			if seen.has(pair):
				continue
			seen[pair] = true
			var normal := site.direction.cross(other.direction).normalized()
			paths.append(PackedVector3Array([site.direction, other.direction, normal]))
	return paths


## How likely a camp candidate here is kept, from its distance to the nearest path
## (1 on a path, FLOOR far off; 1 everywhere without paths).
static func weight(paths: Array[PackedVector3Array], direction: Vector3, radius: float) -> float:
	if paths.is_empty():
		return 1.0
	var off := off_path(paths, direction) * radius / WIDTH
	return maxf(FLOOR, exp(-off * off))


## Radians along the ground from a direction to the nearest of the paths.
static func off_path(paths: Array[PackedVector3Array], direction: Vector3) -> float:
	var best := PI
	for path in paths:
		var across := absf(direction.dot(path[2]))
		if best < PI / 2.0 and across >= sin(best):
			continue
		var foot := direction - path[2] * direction.dot(path[2])
		if path[0].cross(foot).dot(path[2]) >= 0.0 and foot.cross(path[1]).dot(path[2]) >= 0.0:
			best = minf(best, asin(across))
		else:
			var to_end := maxf(direction.dot(path[0]), direction.dot(path[1]))
			best = minf(best, acos(clampf(to_end, -1.0, 1.0)))
	return best

class_name SimMath
extends RefCounted
## Deterministic random/probability helpers. Everything takes an explicit RNG
## so a match is fully reproducible from its seed.


## Chance that A beats B. Equal power -> 0.5. Higher sharpness makes the
## stronger side win more reliably (power ratio raised to `sharpness`).
static func win_chance(a: float, b: float, sharpness: float = 4.0) -> float:
	var pa := pow(maxf(a, 0.001), sharpness)
	var pb := pow(maxf(b, 0.001), sharpness)
	return pa / (pa + pb)


## In-place Fisher-Yates shuffle using the given RNG (Array.shuffle() uses the global RNG).
static func shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func pick(arr: Array, rng: RandomNumberGenerator) -> Variant:
	if arr.is_empty():
		return null
	return arr[rng.randi_range(0, arr.size() - 1)]


static func pick_weighted(arr: Array, weights: PackedFloat32Array, rng: RandomNumberGenerator) -> Variant:
	if arr.is_empty():
		return null
	var idx := rng.rand_weighted(weights)
	return arr[idx] if idx >= 0 else arr[0]


## "mm:ss" from fractional minutes.
static func format_time(minutes: float) -> String:
	var total := int(round(minutes * 60.0))
	return "%02d:%02d" % [total / 60, total % 60]


static func format_gold(gold: float) -> String:
	return "%.1fk" % (gold / 1000.0)

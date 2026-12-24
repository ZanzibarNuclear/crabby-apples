class_name MaybeFloatBasic2D
extends RefCounted

# A float that may be missing. Callers check found before reading value.
var found := false
var value := 0.0

static func missing() -> MaybeFloatBasic2D:
	return MaybeFloatBasic2D.new()

static func of(number: float) -> MaybeFloatBasic2D:
	var hit := MaybeFloatBasic2D.new()
	hit.found = true
	hit.value = number
	return hit

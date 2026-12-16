extends RefCounted

# Permanent items have a common price across all five language editions.
const PRICE := {"bow": 250, "crossbow": 700, "multishot": 3000, "fire_arrow": 6000, "piercing": 8000}
const EXTRA := {"multishot": [2000, 4000, 6000], "piercing": [3000, 6000, 9000],
	"fire_arrow": [500, 500, 1000, 1000, 1000, 2000, 2000, 3000, 4000, 8000]}
const WALL := [0, 550, 2000, 4000, 8000, 15000]
const ROW := [0, 500, 1000, 4000, 8000]
const INSTALL := [460, 2000, 4000]


static func total_cost() -> int:
	var total := 0
	for price in PRICE.values() + WALL + INSTALL:
		total += int(price)
	for price in ROW:
		total += 3 * int(price)
	for series in EXTRA.values():
		for price in series:
			total += int(price)
	return total

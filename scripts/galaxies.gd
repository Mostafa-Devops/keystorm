class_name Galaxies
## The galaxies the ship warps through between waves. Each one recolours the
## sky, nebula, grid, stars and planet, and has its own word theme (a key into
## Words.THEMES). Wave 1 starts in the first; the list loops.

const LIST := [
	{name = "NEON FRONTIER", theme = "SPACE & TECH", words = "space",
			bg = Color(0.02, 0.02, 0.07), grid = Color(0.55, 0.3, 1.0),
			star = Color(0.8, 0.9, 1.0), planet = Color(0.3, 0.14, 0.5), ring = Color(1.0, 0.25, 0.8)},
	{name = "CRIMSON EXPANSE", theme = "DRAGONS & BATTLE", words = "battle",
			bg = Color(0.07, 0.01, 0.03), grid = Color(1.0, 0.25, 0.35),
			star = Color(1.0, 0.8, 0.75), planet = Color(0.55, 0.18, 0.08), ring = Color(1.0, 0.75, 0.25)},
	{name = "EMERALD VEIL", theme = "JUNGLE & NATURE", words = "nature",
			bg = Color(0.01, 0.05, 0.04), grid = Color(0.2, 1.0, 0.6),
			star = Color(0.75, 1.0, 0.9), planet = Color(0.08, 0.35, 0.3), ring = Color(0.5, 1.0, 0.3)},
	{name = "SOLAR FORGE", theme = "FIRE & FORGE", words = "fire",
			bg = Color(0.07, 0.035, 0.0), grid = Color(1.0, 0.6, 0.15),
			star = Color(1.0, 0.92, 0.7), planet = Color(0.6, 0.35, 0.05), ring = Color(1.0, 0.35, 0.15)},
	{name = "ICE NEBULA", theme = "ICE & SNOW", words = "ice",
			bg = Color(0.01, 0.035, 0.08), grid = Color(0.4, 0.85, 1.0),
			star = Color(0.85, 0.95, 1.0), planet = Color(0.35, 0.55, 0.75), ring = Color(0.85, 0.95, 1.0)},
	{name = "VOID ABYSS", theme = "SHADOWS & MYSTERY", words = "shadow",
			bg = Color(0.005, 0.0, 0.015), grid = Color(0.7, 0.55, 1.0),
			star = Color(0.7, 0.7, 0.85), planet = Color(0.12, 0.05, 0.2), ring = Color(0.3, 0.95, 1.0)},
]


static func at(index: int) -> Dictionary:
	return LIST[posmod(index, LIST.size())]


static func count() -> int:
	return LIST.size()

class_name Words
## Word pools. Each galaxy draws from its own theme (see Galaxies). Words are
## bucketed by length at runtime, so new words can go anywhere in a list.
## Lowercase a-z only.

const SPACE := [
	"arc", "bay", "bit", "bolt", "bot", "bug", "cap", "cell", "code", "coin",
	"core", "crew", "cube", "dart", "dash", "data", "dawn", "disk", "dock", "dome",
	"dot", "drop", "dune", "dust", "echo", "edge", "emit", "fang", "fire", "flag",
	"flux", "fog", "fuel", "fuse", "gale", "gap", "gas", "gem", "glow", "gold",
	"grid", "gust", "halo", "haze", "heat", "hex", "hive", "hook", "hull", "hum",
	"ice", "ink", "ion", "iris", "jade", "jet", "jolt", "key", "kit", "lab",
	"lamp", "lane", "lava", "lens", "link", "lock", "loop", "mask", "mesh", "mist",
	"moon", "nest", "net", "node", "oak", "orb", "ore", "path", "peak", "ping",
	"pod", "port", "quad", "quiz", "rail", "ray", "reef", "ring", "rock", "rune",
	"rust", "sail", "scan", "seed", "ship", "silk", "sky", "snap", "spin", "star",
	"sun", "tank", "tide", "tile", "tone", "unit", "vast", "vent", "void", "volt",
	"wave", "web", "wing", "wire", "wisp", "wolf", "yard", "zap", "zero", "zinc",
	"zone",
	"alien", "amber", "anchor", "arrow", "atlas", "beacon", "blade", "blaze", "blink", "bloom",
	"boost", "cable", "cargo", "carbon", "charge", "chrome", "cipher", "cloud", "comet", "copper",
	"coral", "cosmic", "crater", "cyber", "delta", "drift", "drone", "eagle", "ember", "engine",
	"falcon", "flare", "flash", "frost", "galaxy", "ghost", "giant", "glider", "glitch", "hammer",
	"harbor", "hazard", "helix", "hunter", "impact", "island", "kernel", "laser", "lever", "light",
	"lunar", "magma", "magnet", "matrix", "meteor", "mirror", "module", "motor", "nebula", "needle",
	"noble", "ocean", "omega", "optic", "orbit", "oxide", "panel", "photon", "pixel", "planet",
	"plasma", "prism", "proton", "pulse", "quartz", "radar", "radius", "raptor", "relay", "ripple",
	"rocket", "rover", "saber", "sensor", "shadow", "shield", "signal", "silver", "sonic", "spark",
	"sphere", "spiral", "static", "storm", "stream", "summit", "surge", "switch", "sword", "talon",
	"tempo", "thrust", "timber", "titan", "token", "torch", "tower", "turbo", "vapor", "vector",
	"velvet", "venom", "viper", "vortex", "winter", "wizard", "zenith",
	"asteroid", "backbone", "balance", "battery", "blackout", "blizzard", "capsule", "captain", "catalyst", "circuit",
	"cluster", "compass", "console", "crystal", "cyclone", "daylight", "diamond", "eclipse", "element", "emerald",
	"equator", "explorer", "firewall", "flagship", "freedom", "frontier", "gateway", "glacier", "gravity", "harmony",
	"horizon", "hydrogen", "infinity", "journey", "keyboard", "landing", "lantern", "magnetic", "mainframe", "mercury",
	"midnight", "mission", "monolith", "monsoon", "mountain", "network", "neutron", "nitrogen", "obsidian", "operator",
	"outpost", "overdrive", "oxygen", "paradox", "particle", "pathway", "phantom", "pioneer", "platinum", "pyramid",
	"quantum", "radiance", "reactor", "rainbow", "satellite", "scanner", "sentinel", "skyline", "software", "spectrum",
	"sprocket", "starship", "stardust", "stealth", "sunlight", "supernova", "teleport", "thunder", "tornado", "traveler",
	"triangle", "tsunami", "twilight", "universe", "upgrade", "vanguard", "velocity", "victory", "volcano", "waveform",
	"wildfire", "zeppelin",
	"accelerate", "atmosphere", "astronaut", "binoculars", "blueprint", "calibration", "coordinate", "countdown",
	"deflection", "electricity", "encryption", "engineering", "exploration", "generator", "hyperspace", "illuminate",
	"laboratory", "lighthouse", "microscope", "navigation", "observatory", "oscillator", "propulsion", "quarantine",
	"revolution", "spacecraft", "spaceship", "submarine", "technology", "telescope", "temperature", "thunderstorm",
	"trajectory", "transmission", "turbulence", "underground", "wavelength", "interstellar",
]

const BATTLE := [
	"axe", "bow", "war", "foe", "helm", "duel", "fort", "raid", "claw", "fang",
	"horn", "king", "mace", "oath", "pike", "rage", "roar", "ruby", "scar", "tusk",
	"clan", "lord", "gold",
	"armor", "arrow", "blade", "brave", "crown", "guard", "horse", "joust", "lance", "quest",
	"rider", "siege", "spear", "sword", "valor", "glory", "honor", "banner", "battle", "castle",
	"dagger", "dragon", "falcon", "hammer", "legend", "shield", "squire", "throne", "warden", "archer",
	"cannon", "charge", "empire", "knight", "helmet", "mighty",
	"warrior", "kingdom", "fortress", "champion", "conquest", "gauntlet", "catapult", "cavalry", "dungeon", "emperor",
	"longbow", "monarch", "paladin", "rampart", "soldier", "triumph", "victory", "warlord", "ironclad", "skirmish",
	"crossbow", "fearless", "defender", "chainmail", "warhammer", "battalion", "barricade", "commander", "protector", "legendary",
	"stronghold", "knighthood", "drawbridge", "broadsword", "shieldwall", "adventurer", "courageous", "invincible",
	"battlefield", "dragonslayer", "battleground", "swordsmanship",
	"noble", "nomad", "usurper", "unicorn", "yeoman", "zealot",
]

const NATURE := [
	"ant", "bee", "elm", "fig", "ivy", "oak", "owl", "sap", "dew", "nut",
	"fern", "frog", "leaf", "moss", "root", "seed", "vine", "wasp", "bark", "hive",
	"lily", "lime", "mint", "pine", "pond", "rain", "toad", "twig", "kiwi", "newt",
	"acorn", "bloom", "cedar", "cobra", "daisy", "eagle", "grove", "koala", "lemur", "lotus",
	"maple", "mango", "otter", "panda", "petal", "river", "sloth", "tiger", "tulip", "zebra",
	"gecko", "swamp", "jaguar", "orchid", "willow", "badger", "bamboo", "canopy", "forest", "garden",
	"iguana", "jungle", "meadow", "monkey", "nectar", "parrot", "python", "rabbit", "toucan", "valley",
	"blossom", "buffalo", "cricket", "firefly", "gorilla", "habitat", "ladybug", "leopard", "panther", "peacock",
	"sapling", "treetop", "chipmunk", "hedgehog", "lavender", "mushroom", "pinecone", "seedling", "wildlife", "woodland",
	"flamingo", "butterfly", "dragonfly", "chameleon", "crocodile", "evergreen", "grassland", "orangutan", "sunflower", "waterfall",
	"rainforest", "wilderness", "salamander", "wildflower", "caterpillar", "undergrowth", "honeysuckle", "grasshopper", "hummingbird",
]

const FIRE := [
	"ash", "ore", "tin", "sun", "hot", "coal", "heat", "lava", "iron", "glow",
	"burn", "sear", "fume", "kiln", "char", "oven", "fuse", "zinc", "gold", "wick",
	"bake",
	"anvil", "blaze", "ember", "flame", "flare", "forge", "magma", "ingot", "smoke", "smelt",
	"steam", "torch", "alloy", "spark", "rivet", "steel", "metal", "smith", "glaze", "fiery",
	"tongs", "bronze", "cinder", "copper", "hammer", "kindle", "molten", "scorch", "solder", "sulfur",
	"plasma", "sizzle", "boiler", "ignite",
	"furnace", "chimney", "inferno", "bonfire", "lantern", "volcano", "searing", "campfire", "charcoal", "crucible",
	"eruption", "fireball", "firework", "ignition", "meltdown", "scorcher", "sunburst", "wildfire", "heatwave", "firestorm",
	"metalwork", "ironworks", "goldsmith", "blowtorch",
	"blacksmith", "combustion", "incinerate", "smokestack", "metallurgy", "afterburner", "firecracker", "superheated",
	"temperature", "flamethrower",
	"dragon", "dynamo", "jet", "javelin", "nugget", "nozzle", "quench", "quarry", "uranium", "yellow",
]

const ICE := [
	"ice", "ski", "fur", "fog", "cold", "snow", "hail", "sled", "mist", "yeti",
	"cool", "rime", "floe", "berg", "puck", "seal", "wind", "numb", "pole", "bear",
	"mitt",
	"frost", "chill", "polar", "igloo", "sleet", "flake", "crisp", "snowy", "parka", "scarf",
	"skate", "slope", "husky", "moose", "frozen", "icicle", "arctic", "winter", "freeze", "shiver",
	"alpine", "frosty", "mitten", "tundra", "walrus", "aurora",
	"glacier", "penguin", "crystal", "snowman", "iceberg", "icefall", "blizzard", "snowball", "snowfall", "toboggan",
	"reindeer", "whiteout", "sapphire", "avalanche", "hibernate", "snowflake", "frostbite", "antarctic", "snowdrift",
	"icebreaker", "permafrost", "wintertime", "snowmobile", "antarctica", "refrigerate", "hibernation", "frostbitten",
	"snowboarder", "crystalline",
	"keel", "kayak", "lake", "lodge", "luge", "quilt", "quiver", "dazzle", "drift", "elk",
	"ermine", "eider", "jacket", "jingle", "orca", "vapor", "zero", "uphill",
]

const SHADOW := [
	"bat", "eye", "ink", "owl", "spy", "dark", "dusk", "echo", "hush", "mask",
	"myth", "omen", "rune", "veil", "void", "wisp", "cave", "lurk", "mute", "deep",
	"null", "fog",
	"abyss", "cloak", "crypt", "eerie", "ghost", "gloom", "haunt", "night", "quiet", "raven",
	"shade", "umbra", "dread", "riddle", "secret", "shadow", "silent", "sphinx", "spirit", "wraith",
	"enigma", "hollow", "mirage", "mystic", "oracle", "puzzle",
	"phantom", "specter", "whisper", "eclipse", "mystery", "sorcery", "unknown", "midnight", "darkness", "nocturne",
	"obsidian", "twilight", "moonless", "vanished", "oblivion", "catacomb", "solitude", "labyrinth", "nightfall", "nightmare",
	"invisible",
	"apparition", "mysterious", "underworld", "otherworld", "silhouette", "clairvoyant", "illusionist", "enchantment",
	"invisibility",
	"jinx", "jester", "keyhole", "kraken", "yawn", "zombie", "zenith",
]

const EVERYDAY := [
	"ant", "bee", "box", "cat", "cup", "dog", "egg", "fox", "hat", "jar",
	"kid", "map", "owl", "pen", "pie", "red", "toy", "van", "yes", "zoo",
	"apple", "bread", "chair", "dance", "early", "field", "grape", "happy", "juice", "knife",
	"laugh", "music", "night", "paper", "quiet", "river", "smile", "table", "voice", "water",
	"young", "zebra", "basket", "candle", "dinner", "forest", "garden", "guitar", "pencil", "rabbit",
	"school", "summer", "window", "yellow", "morning", "kitchen", "picture", "holiday", "blanket", "popcorn",
	"sandwich", "umbrella", "elephant", "notebook", "sunflower", "butterfly", "strawberry", "watermelon", "adventure", "chocolate",
]

const THEMES := {
	"space": SPACE,
	"battle": BATTLE,
	"nature": NATURE,
	"fire": FIRE,
	"ice": ICE,
	"shadow": SHADOW,
}
const MIN_POOL := 10  # thinner themed pools are topped up with general words

static var _pools := {}


## Returns a random word with a length in [min_len, max_len] from the theme,
## skipping words whose first letter (or the word itself) is a key in `avoid`
## when it can, so every on-screen target starts with a different letter.
static func pick(min_len: int, max_len: int, rng: RandomNumberGenerator, avoid := {}, theme := "space") -> String:
	var pool := _pool(theme, min_len, max_len)
	var word: String = pool[rng.randi() % pool.size()]
	for i in 30:
		if not avoid.has(word[0]) and not avoid.has(word):
			break
		word = pool[rng.randi() % pool.size()]
	return word


## How many of a theme's own words fit the length range (before any top-up).
static func theme_count(theme: String, min_len: int, max_len: int) -> int:
	var n := 0
	for w: String in THEMES.get(theme, []):
		if w.length() >= min_len and w.length() <= max_len:
			n += 1
	return n


static func _pool(theme: String, min_len: int, max_len: int) -> Array[String]:
	var key := "%s %d-%d" % [theme, min_len, max_len]
	if not _pools.has(key):
		var fresh: Array[String] = []
		_collect(fresh, THEMES.get(theme, SPACE), min_len, max_len)
		if fresh.size() < MIN_POOL:
			_collect(fresh, SPACE, min_len, max_len)
			_collect(fresh, EVERYDAY, min_len, max_len)
		if fresh.is_empty():
			fresh.assign(SPACE)
		_pools[key] = fresh
	return _pools[key]


static func _collect(into: Array[String], words: Array, min_len: int, max_len: int) -> void:
	for w: String in words:
		if w.length() >= min_len and w.length() <= max_len and not into.has(w):
			into.append(w)

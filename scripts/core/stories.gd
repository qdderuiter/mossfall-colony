class_name Stories
## A short colony story for every inventory item and every gear piece, shown under its name on hover.
## Keys are item ids (see Items.ITEMS) and, for the base gear that is not an item, its icon id (see Gear.icon).
## At most two sentences each.

const STORIES := {
	# Gear every colonist starts with.
	"tool_mk1": "The pick rode down in the crash pod, strapped under the only seat that survived. Its handle still smells faintly of scorched foam.",
	"backpack_0": "The issue backpack burned up somewhere over the northern ocean. For now, everything travels in pockets and under arms.",
	"boots_0": "Standard flight boots, made for walking the length of a cargo bay. Nobody asked them whether they wanted to cross a planet.",
	# Gear made at the fabricator.
	"tool_mk2": "A plated head and a wrapped grip, hammered out on the fabricator's first quiet shift. Rocks have started to take it personally.",
	"tool_mk3": "The tip is tuned so finely that it hums before it strikes. The night crew claim they can name the ore by the note.",
	"backpack_1": "Stitched from landing chute cloth, with the orange stripe left on so it can be found in tall grass. It has been lost twice anyway.",
	"backpack_2": "Somebody bolted a frame to the old pack and then kept adding pockets. There is still one that nobody has managed to find again.",
	"boots_1": "The soles were cut from a spare drill belt and grip wet moss like a gecko. They squeak on the habitat floor.",
	"boots_2": "Light as a ration wrapper and springy as a new cable. The buddy bot has filed a complaint about keeping up.",
	# Raw resources.
	"regolith": "The first thing anyone picked up on this world, and the first thing anyone dropped on a toe. Half the colony is now built on it.",
	"iron_ore": "Heavy, rusty and everywhere you do not want to carry it from. The smelter purrs when it gets some.",
	"copper_ore": "Green on the outside, bright underneath. The first settler to find a vein painted a doorframe with the dust to celebrate.",
	"titanium_ore": "It takes its time leaving the ground, as if it knows what it is worth. Picks come back from it slightly humbled.",
	"coal": "Proof that something leafy lived here long before the colony did. The burner is the only one not feeling sentimental about it.",
	"bauxite": "Looks like a lump of dried red clay and weighs like a grudge. There is a whole aluminium roof hiding in every few crates.",
	"sulfur": "Bright as a lemon and nothing like one. Anyone carrying it eats lunch alone.",
	"gold_ore": "On the old world people fought over it. Out here it is mostly prized for making very good contacts.",
	"uranium_ore": "It glows a little, which the label on the crate insists is fine. The label was written from across the room.",
	"salt": "Scraped from the shore flats where the tide forgets itself. The first stew that had any was declared a public holiday.",
	"lithium_ore": "Pale violet crust from the edges of the salt flats. Every battery in the colony remembers coming from here.",
	"water": "The pod's recycler ran for nine days before anyone trusted a local puddle. It turned out to taste better than home.",
	"biomass": "Leaves, stalks and whatever else came up with them. The generator is not fussy.",
	"wood": "The first fire on this planet was built from a fallen branch and a lot of swearing. It still warms the stories told about it.",
	"sapling": "A promise in a pot, tucked in the warmest pocket. Plant it and the next colonist gets the shade.",
	# Crystals.
	"crystal": "It was chiming softly when the first scout found it. Nobody has worked out who it is calling.",
	"crystal_amber": "Warm to the touch, even at midnight. Machines that hold one work as if they are late for something.",
	"crystal_azure": "Cool and still as deep lake water. A machine beside it sips power like it is trying to be polite.",
	"crystal_violet": "Its facets never quite agree on how many there are. Now and then a machine holding one hands back more than it was owed.",
	# From the trade ship.
	"prism_crystal": "The trader keeps it wrapped in a clean sock and will not say where it grew. Hold it to a lamp and the wall fills with colours nobody has names for.",
	"orbital_chart": "Drawn by hand from a very high window. One spot is circled twice, with a question mark.",
	"recall_flare": "The label says 'pull tab, think of home'. The small print says 'ship's crew not responsible for lost hats'.",
	# Picked and grown.
	"moss_berry": "Tart, purple and safe, as proven by a volunteer who did not strictly volunteer. Tongues stay blue until supper.",
	"sun_herb": "It turns to face the sun and, at night, the nearest lamp. A pinch makes ration bars taste like a meal.",
	"glow_petal": "Children of the pod crew would call it a night light. It keeps shining on the windowsill for days.",
	"moss_berry_seed": "Small, sticky and determined to leave the pocket it is in. Every one found in a sock is a free bush lost.",
	"sun_bean_seed": "Striped like a tiny survey marker. The gardener counts them twice and sleeps with the tin.",
	"glow_root_seed": "It gives off a faint blue spark in a closed fist. Plant it before it gets ideas.",
	"sun_bean": "A crunchy yellow pod that survives being sat on. It is the closest thing to fast food for a long way in any direction.",
	"glow_root": "Dug up after dark, because that is when it shows off. Soup made from it lights the bowl from inside.",
	# Made by machines.
	"iron_plate": "The first one off the smelter was hung on the wall of the pod. The second one went straight into a machine, because sentiment has limits.",
	"copper_wire": "Spooled onto an empty ration tube because nobody had packed reels. It has connected every warm thing in the colony since.",
	"cable": "Thick, black-sheathed and always a little shorter than hoped. Settlers step over it out of respect.",
	"glass": "Made from this world's own sand, with a few bubbles thrown in for free. Through it, the planet finally looks like a view.",
	"gold_bar": "Too soft to build with and too shiny to leave lying around. The buddy bot keeps looking at its reflection in it.",
	"aluminium": "Bright, light and faintly smug. It remembers being red mud and would rather not discuss it.",
	"titanium_bar": "Strong enough to shrug off the meteor season. The smith who poured the first one bowed to it.",
	"acid": "Bottled behind three labels and a drawing of a sad glove. It does in a minute what a drill does in an hour, and to the wrong things too.",
	"lithium": "Silvery, soft and eager to react with almost anything. It is stored far from the water, the kettle and the new recruit.",
	"isotope_pellet": "A green bead small enough to lose and far too important to. One of them can outlast a whole winter of coal.",
	"biofuel": "Yesterday's salad with a new career. The burner accepts it without asking about its past.",
	"frame": "The bones of everything that stands up out here. Stack enough of them and the wind starts to lose arguments.",
	"circuit": "Soldered by hand under a magnifier salvaged from the pod window. Each one carries a fingerprint somewhere on the back.",
	"power_cell": "Holds a bit of yesterday's sunshine for tonight. Shaking it does nothing, although everyone tries.",
	"focus_lens": "Ground so clear that it once set a lunch napkin alight. The scanner sees much further with it.",
	"scanner": "Cobbled together from a cockpit dial and a great deal of hope. Its first ping found the engineer's missing spoon.",
	"hull_panel": "A piece of the ship, made again from scratch. Looking at it, people stop talking about whether they will leave.",
	# Tools, companions and catches.
	"fishing_rod": "A cable offcut, a bent pin and a stick that was the right amount of bendy. The fish here have never seen one, which helps.",
	"rover_kit": "Four wheels and a trunk, flat-packed with one bolt left over. Nobody has found where it goes.",
	"buddy_bot": "Packed flat with a note reading 'assemble with a friend', which was awkward on arrival day. It fixed that itself.",
	"reed_minnow": "It hides among the lake reeds and believes it is invisible. It is very nearly right.",
	"amber_perch": "It suns itself in the shallows like it pays rent there. The cook calls it dinner, the gardener calls it Gerald.",
	"lantern_eel": "A soft light winds through the lake after dark. Settlers say catching one is good luck, and letting it go is better.",
	"silver_dart": "Gone before the float stops wobbling, most of the time. The ocean has thousands and lends them grudgingly.",
	"coral_flounder": "Flat, pink and perpetually unimpressed. It looks at you with both eyes from the same side.",
	"moon_ray": "It glides in only when the sky is dark, wide as a hatch cover. Those who have seen one stay a while before reeling.",
}


## The story of an item or gear icon id, "" when it has none.
static func of(id: String) -> String:
	return STORIES.get(id, "")

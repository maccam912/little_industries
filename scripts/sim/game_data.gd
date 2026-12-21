extends RefCounted
## Loads the data-driven catalogue: items, recipes, facilities, contracts and goals.

const DIRECTORY := "res://data/"
const TELEGRAM_SLOTS := 4
const REGIONS := ["iron_hills", "agricultural_plains", "electric_valley", "locomotive_works"]

var items := {}
var recipes := {}
var facilities := {}
var contracts := []
var contract_index := {}
var goals := []
## Wires that can arrive once the valley makes the goods, and the slots that hold them.
var telegrams := []
var item_order := []
var chapters := [{
	"number": 1, "title": "The Timber Settlement", "blurb": "Supply Riverbend and build the railway bridge.",
	"finale": "The bridge is open", "complete_text": "The first train has crossed the river. The Iron Hills await."
}]
var _producers := {}
var _workshops := {}


func _init() -> void:
	items = _read("items.json")
	recipes = _read("recipes.json")
	facilities = _read("facilities.json")
	contracts = _read("contracts.json")
	goals = _read("goals.json")
	for slug in REGIONS:
		_load_region(_read("chapters/%s.json" % slug))
	telegrams = _read("telegrams.json")
	for number in TELEGRAM_SLOTS:
		contracts.append({"id": "t_%d" % (number + 1), "type": "telegram", "requires": ["telegram"]})
	item_order = items.keys()
	for contract in contracts:
		contract_index[contract["id"]] = contract
	for id in recipes:
		var recipe: Dictionary = recipes[id]
		recipe["inputs"] = _int_values(recipe["inputs"])
		recipe["outputs"] = _int_values(recipe["outputs"])
		if recipe.has("returns"):
			recipe["returns"] = _int_values(recipe["returns"])
		for item in recipe["outputs"]:
			if not _producers.has(item):
				_producers[item] = []
			_producers[item].append(id)
	for id in facilities:
		var products := {}
		for recipe in facilities[id].get("recipes", []):
			if not _workshops.has(recipe):
				_workshops[recipe] = []
			_workshops[recipe].append(id)
			for item in recipes[recipe]["outputs"]:
				products[item] = true
			for item in recipes[recipe].get("returns", {}):
				products[item] = true
		facilities[id]["products"] = products
		for tier in facilities[id]["tiers"]:
			tier["materials"] = _int_values(tier.get("materials", {}))
		facilities[id]["materials"] = _int_values(facilities[id].get("materials", {}))
		facilities[id]["size"] = int(facilities[id]["size"])
	for contract in contracts:
		if contract.has("needs"):
			contract["needs"] = _int_values(contract["needs"])


func _load_region(region: Dictionary) -> void:
	var number := int(region["number"])
	var chapter := {"number": number}
	for field in ["title", "blurb", "finale", "complete_text"]:
		chapter[field] = region[field]
	chapters.append(chapter)
	for section in ["items", "recipes", "facilities"]:
		var destination: Dictionary = get(section)
		for id in region[section]:
			var record: Dictionary = region[section][id]
			record["chapter"] = number
			destination[id] = record
	for id in region["facilities"]:
		var building: Dictionary = facilities[id]
		# Regional workshops share the same 3×3 yard and ground pivot.
		building.merge({"buildable": true, "size": 3, "kind": "office" if id == "drawing_office" else "maker",
			"role": "mason" if id in ["mine", "kiln", "furnace"] else "maker", "labor": 14 + 4 * number,
			"access": [0, 1], "spots": [[-0.5, 1.0], [0.5, 1.0], [0, 1.3]],
			"in_pile": [-1.0, 0.98], "out_pile": [1.0, 0.98]})
	for id in region["add_recipes"]:
		facilities[id]["recipes"].append_array(region["add_recipes"][id])
	for section in ["contracts", "goals"]:
		var destination: Array = get(section)
		for record: Dictionary in region[section]:
			record["chapter"] = number
			destination.append(record)


## The recipe that makes `item`, or "" for something nothing in the catalogue produces.
func recipe_for(item: String) -> String:
	return _producers[item][0] if _producers.has(item) else ""


func recipes_for(item: String) -> Array:
	return _producers.get(item, [])


## Facility types able to run `recipe`.
func facilities_for(recipe: String) -> Array:
	return _workshops.get(recipe, [])


static func _read(filename: String) -> Variant:
	var text := FileAccess.get_file_as_string(DIRECTORY + filename)
	var parsed: Variant = JSON.parse_string(text)
	assert(parsed != null, "Could not parse %s" % filename)
	return parsed


# JSON numbers arrive as floats. Quantities are whole.
static func _int_values(source: Dictionary) -> Dictionary:
	var result := {}
	for key in source:
		result[key] = int(source[key])
	return result

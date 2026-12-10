extends RefCounted
## Loads the data-driven catalogue: items, recipes, facilities, contracts and goals.

const DIRECTORY := "res://data/"

var items := {}
var recipes := {}
var facilities := {}
var contracts := []
var contract_index := {}
var goals := []
var item_order := []


func _init() -> void:
	items = _read("items.json")
	recipes = _read("recipes.json")
	facilities = _read("facilities.json")
	contracts = _read("contracts.json")
	goals = _read("goals.json")
	item_order = items.keys()
	for contract in contracts:
		contract_index[contract["id"]] = contract
	for id in recipes:
		var recipe: Dictionary = recipes[id]
		recipe["inputs"] = _int_values(recipe["inputs"])
		recipe["outputs"] = _int_values(recipe["outputs"])
	for id in facilities:
		for tier in facilities[id]["tiers"]:
			tier["materials"] = _int_values(tier.get("materials", {}))
		facilities[id]["materials"] = _int_values(facilities[id].get("materials", {}))
		facilities[id]["size"] = int(facilities[id]["size"])
	for contract in contracts:
		if contract.has("needs"):
			contract["needs"] = _int_values(contract["needs"])


## The recipe that makes `item`, or "" for something nothing in the catalogue produces.
func recipe_for(item: String) -> String:
	for id in recipes:
		if recipes[id]["outputs"].has(item):
			return id
	return ""


## Facility types able to run `recipe`.
func facilities_for(recipe: String) -> Array:
	var result := []
	for id in facilities:
		if facilities[id].get("recipes", []).has(recipe):
			result.append(id)
	return result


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

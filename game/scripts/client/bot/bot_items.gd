class_name BotItems
extends RefCounted
## What a bot takes from its bag (M53 moved the bandage here from GameClient): the heal for low
## health, through the same intents a person's keys send.


## Eats the first bandage in the bag (the bot's answer to low health).
static func heal(client: GameClient) -> void:
	for cell in Inventory.BAG_SIZE:
		var stack := client.inventory.at(cell)
		var def := Items.by_id(stack.id) if stack else null
		if def != null and def.kind == ItemDef.Kind.CONSUMABLE and def.heal > 0.0:
			client.send_intent(Net.Op.USE, cell)
			return

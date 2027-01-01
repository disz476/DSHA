class_name Inventory
extends RefCounted
## 通用背包：玩家与 NPC 共用。槽位制，支持堆叠、容量限制与序列化。
## 物品定义来自 GameData.items，本类只关心 id / 数量 / 品质覆盖。

const DEFAULT_CAPACITY := 40

var slots: Array = []          ## [{id: String, count: int, quality: float}]
var capacity: int = DEFAULT_CAPACITY


func _init(cap: int = DEFAULT_CAPACITY) -> void:
	capacity = cap


func max_stack(item_id: String) -> int:
	var it: Dictionary = GameData.item(item_id)
	return int(it.get("max_stack", 99))


func count_of(item_id: String) -> int:
	var total := 0
	for s in slots:
		if s["id"] == item_id:
			total += int(s["count"])
	return total


func has(item_id: String, amount: int = 1) -> bool:
	return count_of(item_id) >= amount


func is_full() -> bool:
	return slots.size() >= capacity


## 返回实际放入数量（容量不足时可能少于请求值）
func add(item_id: String, amount: int = 1, quality: float = 1.0) -> int:
	if amount <= 0:
		return 0
	if GameData.item(item_id).is_empty():
		EventBus.notify("未知物品：%s" % item_id, "bad")
		return 0
	var remaining := amount
	var stack := max_stack(item_id)
	for s in slots:
		if remaining <= 0:
			break
		if s["id"] == item_id and int(s["count"]) < stack:
			var put: int = mini(stack - int(s["count"]), remaining)
			s["count"] = int(s["count"]) + put
			remaining -= put
	while remaining > 0 and slots.size() < capacity:
		var put2: int = mini(stack, remaining)
		slots.append({"id": item_id, "count": put2, "quality": quality})
		remaining -= put2
	var added := amount - remaining
	if added > 0:
		EventBus.item_gained.emit(item_id, added)
		EventBus.inventory_changed.emit()
	return added


func remove(item_id: String, amount: int = 1) -> bool:
	if not has(item_id, amount):
		return false
	var remaining := amount
	for i in range(slots.size() - 1, -1, -1):
		if remaining <= 0:
			break
		var s: Dictionary = slots[i]
		if s["id"] != item_id:
			continue
		var take: int = mini(int(s["count"]), remaining)
		s["count"] = int(s["count"]) - take
		remaining -= take
		if int(s["count"]) <= 0:
			slots.remove_at(i)
	EventBus.item_lost.emit(item_id, amount)
	EventBus.inventory_changed.emit()
	return true


func remove_slot(index: int, amount: int = -1) -> bool:
	if index < 0 or index >= slots.size():
		return false
	var s: Dictionary = slots[index]
	var take: int = int(s["count"]) if amount < 0 else mini(amount, int(s["count"]))
	s["count"] = int(s["count"]) - take
	var iid: String = s["id"]
	if int(s["count"]) <= 0:
		slots.remove_at(index)
	EventBus.item_lost.emit(iid, take)
	EventBus.inventory_changed.emit()
	return true


func list() -> Array:
	return slots


func total_items() -> int:
	var n := 0
	for s in slots:
		n += int(s["count"])
	return n


func find_first(predicate: Callable) -> int:
	for i in range(slots.size()):
		if predicate.call(GameData.item(slots[i]["id"])):
			return i
	return -1


func clear() -> void:
	slots.clear()
	EventBus.inventory_changed.emit()


func to_array() -> Array:
	return slots.duplicate(true)


func from_array(data) -> void:
	slots.clear()
	if typeof(data) != TYPE_ARRAY:
		return
	for e in data:
		if typeof(e) == TYPE_DICTIONARY and e.has("id"):
			slots.append({
				"id": str(e["id"]),
				"count": int(e.get("count", 1)),
				"quality": float(e.get("quality", 1.0)),
			})
	EventBus.inventory_changed.emit()

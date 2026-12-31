extends SceneTree

## godot --headless --path . --script res://tests/test_stat_allocation.gd
## Real GUI input, two in-memory profiles, no main scene or save manager.
var menu := EBArmoryMenu.new()
var active := EBProgression.new()
var requests: Array[Dictionary] = []
var singles := 0
var refunds := 0
var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error(message)

func _touch(index: int, pos: Vector2, down: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.position = pos
	touch.pressed = down
	root.push_input(touch, true)

func _tap(control: Control, index := 0) -> void:
	var center := control.get_global_rect().get_center()
	_touch(index, center, true)
	_touch(index, center, false)

func _submit(points: Dictionary) -> void:
	requests.append(points)
	_expect(active.allocate_stats(points), "整批提交可用")
	menu.refresh(active)

func _restat() -> void:
	refunds += 1
	_expect(active.redistribute_stats(), "确认后可洗点")
	menu.refresh(active)

func _run() -> void:
	menu.theme = Theme.new()
	menu.theme.default_font = load("res://assets/ui/citadel-sc.ttf")
	root.add_child(menu)
	menu.stat_allocation_requested.connect(_submit)
	menu.stat_upgrade_requested.connect(func(_key: String): singles += 1)
	menu.restat_requested.connect(_restat)
	menu.open_menu(active, {"slot_idx": 0}, "stats")
	await process_frame
	var page := menu._stats
	_tap(page.plus.health)
	_expect(page.plus.health.disabled and page.minus.health.disabled and page.confirm.disabled
		and page.undo.disabled and page.restat.disabled and requests.is_empty(), "零点时没有可执行的扣点操作")

	active.gold = active.restat_cost() + active.instant_master_cost("arm_leather")
	_expect(active.instant_master_item("arm_leather") and active.skill_points == 5, "精通和跨级合计五点")
	active.current_hp -= 137
	var original := active.to_dict()
	menu.refresh(active)
	page = menu._stats
	for viewport_size in [Vector2(1440, 1080), Vector2(2340, 1080), Vector2(1280, 720), Vector2(1920, 1080)]:
		menu.size = viewport_size
		await process_frame
		var fits := true
		for child in page.find_children("*", "Control", true, false):
			if child is Label or child is Button:
				fits = fits and menu.get_global_rect().grow(1).encloses(child.get_global_rect())
		_expect(fits and page.plus.health.get_global_rect().size.y >= 56, "文字和触屏按钮适配 %s" % viewport_size)

	_tap(page.plus.health)
	for key in ["health", "attack", "shield", "magic"]:
		_tap(page.plus[key])
	_tap(page.plus.attack)
	_expect(page.draft == {"health": 2, "attack": 1, "shield": 1, "magic": 1}
		and page.plus.magic.disabled and page.restat.disabled, "用完预算后不能超支或洗点")
	var after := active.preview_allocations(page.draft)
	_expect(page.rows.health.delta.text == "+120" and page.rows.attack.after.text == str(after.attack)
		and page.rows.shield.after.text == str(after.shield) and page.rows.magic.after.text == str(after.magic)
		and str(after.hp) in page.vitals.text and "剩余  0 点" in page.summary.text, "四项预览含整装总值和受伤后生命")
	_tap(page.minus.shield)
	_tap(page.minus.shield)
	_expect(page.draft.shield == 0 and not page.plus.magic.disabled and page.minus.shield.disabled, "只能撤回暂分点")
	_tap(page.undo)
	_expect(page.confirm.disabled and page.undo.disabled and active.to_dict() == original
		and requests.is_empty() and singles == 0, "暂分和撤销不扣点，不发单点请求")

	_tap(page.plus.magic)
	_tap(menu._tab_btns.stats)
	_expect(menu._stats == page and page.draft.magic == 1, "再点当前标签保留草稿")
	var held := page.confirm.get_global_rect().get_center()
	_touch(0, held, true)
	_tap(menu._tab_btns.options, 1)
	_touch(0, held, false)
	page.confirm.pressed.emit()
	_expect(menu._stats == null and requests.is_empty() and active.to_dict() == original, "按住确认后切页，松手不扣点")
	_tap(menu._tab_btns.stats)
	await process_frame
	page = menu._stats
	_expect(page.draft.magic == 0 and page.confirm.disabled, "返回后没有上页草稿")
	_tap(page.plus.shield)
	menu.hide()
	menu.show()
	_expect(page.draft.shield == 0 and page.confirm.disabled, "关闭菜单撤销草稿")

	_tap(page.plus.health)
	var first := active
	active = EBProgression.new()
	active.skill_points = 5
	var second := active.to_dict()
	menu.refresh(active, {"slot_idx": 1})
	page.confirm.pressed.emit()
	_expect(requests.is_empty() and first.to_dict() == original and active.to_dict() == second
		and menu._stats.confirm.disabled, "换到同余额的存档，旧按钮不能扣任一角色的点")

	active = first
	menu.refresh(active, {"slot_idx": 0})
	await process_frame
	page = menu._stats
	_tap(page.plus.health)
	_tap(page.plus.magic)
	_tap(page.plus.health)
	after = active.preview_allocations(page.draft)
	_tap(page.confirm)
	page.confirm.pressed.emit()
	_expect(requests == [{"health": 2, "attack": 0, "shield": 0, "magic": 1}] and singles == 0,
		"确认只产生一次四键请求，不逐点触发旧信号")
	_expect(active.skill_points == 2 and active.refundable_points() == 3 and active.get_effective_stats() == after,
		"实际扣点、生命和整装总值与预览相同")
	await process_frame
	page = menu._stats
	_tap(page.confirm)
	_tap(page.plus.attack)
	_tap(page.restat)
	_expect(page.restat.disabled and requests.size() == 1 and refunds == 0, "提交后连点无效，有草稿时不能洗点")
	_tap(page.undo)
	_tap(page.restat)
	_expect(refunds == 0 and active.gold == 100000 and not page.undo.disabled, "洗点第一次点击只确认价格")
	_tap(page.undo)
	_tap(page.restat)
	_tap(menu._tab_btns.options)
	page.restat.pressed.emit()
	_tap(menu._tab_btns.stats)
	await process_frame
	page = menu._stats
	_tap(page.restat)
	_expect(refunds == 0, "取消或切页后必须重新确认洗点")
	_tap(page.restat)
	page.restat.pressed.emit()
	_expect(refunds == 1 and active.skill_points == 5 and active.gold == 0 and active.restat_count == 1
		and menu._stats.restat.disabled, "只扣一次金币，返还已用三点并保留原有两点")
	print("属性分配：%d 项通过，%d 项失败" % [passed, failed])
	quit(0 if failed == 0 else 1)

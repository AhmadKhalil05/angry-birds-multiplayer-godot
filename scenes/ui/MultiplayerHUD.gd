extends CanvasLayer

const UIStyle = preload("res://scenes/ui/GameUI.gd")
const Series = preload("res://scenes/game/network/RoundSeries.gd")
const PORTRAITS = [preload("res://assets/characters/birds/red.tres"), preload("res://assets/characters/birds/blue.tres")]
const ACCENTS = [Color("d74532"), Color("318fb9")]
signal menu_requested
signal view_requested(overview: bool)
@export var preview_mode := false
@export var preview_resolution := Vector2i(1280, 720)
var _players: Dictionary = {}
var _local_id := 0
var _active_id := -1
var _phase := "LOADING"
var _chat_open := false
var _root: Control
var _turn_label: Label
var _coach_button: Button
var _menu_button: Button
var _cards: Array[PanelContainer] = []
var _names: Array[Label] = []
var _scores: Array[Label] = []
var _birds: Array[Label] = []
var _statuses: Array[Label] = []
var _health: Array[ProgressBar] = []
var _slots: Array = []
var _clock_label: Label
var _view_button: Button
var _decks: HBoxContainer
var _versus: Label
var _overview := false
var _time_left := 60.0
var _turn_expired := false


func _ready() -> void:
    layer = 2
    _build_ui()
    EventBus.online_stats_updated.connect(update_players)
    EventBus.online_turn_changed.connect(update_turn)
    EventBus.online_clock_updated.connect(update_clock)
    EventBus.ai_chat_toggled.connect(func(open: bool): _chat_open = open)
    MatchSession.state_changed.connect(_refresh_session_state)
    MatchSession.series_changed.connect(func():
        _refresh_session_state()
        _refresh_cards()
    )
    _local_id = GameState.local_peer_id
    update_players(GameState.players)
    if preview_mode:
        get_window().size = preview_resolution
        _local_id = 1
        update_players({1: {"name": "Red", "score": 1500, "birds_left": 3, "fortress": 85}, 77: {"name": "Blue", "score": 900, "birds_left": 2, "fortress": 92}})
        update_turn(1, 1, "AIMING")


func _build_ui() -> void:
    _root = Control.new()
    add_child(_root)
    _root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _root.theme = UIStyle.get_theme()
    var header := PanelContainer.new()
    _root.add_child(header)
    header.anchor_right = 1.0
    header.offset_bottom = 128
    header.mouse_filter = Control.MOUSE_FILTER_IGNORE
    header.add_theme_stylebox_override("panel", UIStyle.panel(Color("fff8e6"), 0, 14))
    var row := HBoxContainer.new()
    header.add_child(row)
    row.mouse_filter = Control.MOUSE_FILTER_IGNORE
    row.add_theme_constant_override("separation", 16)
    row.add_child(_create_card(0))
    var center := VBoxContainer.new()
    center.custom_minimum_size.x = 242
    center.alignment = BoxContainer.ALIGNMENT_CENTER
    center.add_theme_constant_override("separation", 4)
    center.mouse_filter = Control.MOUSE_FILTER_IGNORE
    row.add_child(center)
    _turn_label = _label("LOADING MATCH", 18)
    _turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    center.add_child(_turn_label)
    _clock_label = _label("1:00", 24)
    _clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    center.add_child(_clock_label)
    var buttons := HBoxContainer.new()
    buttons.add_theme_constant_override("separation", 6)
    buttons.alignment = BoxContainer.ALIGNMENT_CENTER
    center.add_child(buttons)
    _coach_button = _button("Coach")
    _coach_button.pressed.connect(func(): EventBus.ai_chat_toggled.emit(not _chat_open))
    buttons.add_child(_coach_button)
    _view_button = _button("Duel view")
    _view_button.pressed.connect(func():
        _overview = not _overview
        _view_button.text = "Focus" if _overview else "Duel view"
        view_requested.emit(_overview)
    )
    buttons.add_child(_view_button)
    _menu_button = _button("Menu")
    _menu_button.pressed.connect(func(): menu_requested.emit())
    buttons.add_child(_menu_button)
    row.add_child(_create_card(1))
    var decks := HBoxContainer.new()
    _decks = decks
    _root.add_child(decks)
    decks.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
    decks.offset_top = -92
    decks.add_theme_constant_override("separation", 6)
    decks.mouse_filter = Control.MOUSE_FILTER_IGNORE
    for index in range(2):
        var deck := PanelContainer.new()
        deck.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
        deck.add_theme_stylebox_override("panel", UIStyle.panel(Color("263b42"), 0, 16))
        decks.add_child(deck)
        var content := HBoxContainer.new()
        content.add_theme_constant_override("separation", 8)
        content.alignment = BoxContainer.ALIGNMENT_CENTER
        content.mouse_filter = Control.MOUSE_FILTER_IGNORE
        deck.add_child(content)
        var count := _label("3 SHOTS", 18)
        count.custom_minimum_size.x = 80
        count.add_theme_color_override("font_color", Color("fff8e6"))
        content.add_child(count)
        _birds.append(count)
        var slots: Array[Control] = []
        for slot in range(5):
            var card := PanelContainer.new()
            card.custom_minimum_size = Vector2(40, 48)
            card.mouse_filter = Control.MOUSE_FILTER_IGNORE
            card.add_theme_stylebox_override("panel", UIStyle.panel(ACCENTS[index].darkened(0.25), 8, 4))
            card.add_child(_portrait(index, Vector2(30, 34)))
            content.add_child(card)
            slots.append(card)
        _slots.append(slots)
    var versus := _label("VS", 36)
    _versus = versus
    _root.add_child(versus)
    versus.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    versus.offset_left = -32
    versus.offset_top = -26
    versus.offset_right = 32
    versus.offset_bottom = 26
    versus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    versus.add_theme_color_override("font_color", Color("fff8e6"))
    versus.add_theme_color_override("font_outline_color", Color("263b42"))
    versus.add_theme_constant_override("outline_size", 8)
    UIStyle.bind_buttons(self)


func _create_card(index: int) -> PanelContainer:
    var card := PanelContainer.new()
    card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    card.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _cards.append(card)
    var row := HBoxContainer.new()
    row.mouse_filter = Control.MOUSE_FILTER_IGNORE
    card.add_child(row)
    var avatar := _portrait(index, Vector2(62, 62))
    var content := VBoxContainer.new()
    content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    content.add_theme_constant_override("separation", 4)
    content.mouse_filter = Control.MOUSE_FILTER_IGNORE
    if index == 0: row.add_child(avatar)
    row.add_child(content)
    if index == 1: row.add_child(avatar)
    var name_label := _label("RED" if index == 0 else "BLUE", 18)
    name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
    name_label.add_theme_color_override("font_color", ACCENTS[index])
    content.add_child(name_label)
    _names.append(name_label)
    var score := _label("0", 26)
    content.add_child(score)
    _scores.append(score)
    var status := _label("FORTRESS 100%", 13)
    content.add_child(status)
    _statuses.append(status)
    var bar := ProgressBar.new()
    bar.show_percentage = false
    bar.custom_minimum_size.y = 12
    bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    bar.add_theme_stylebox_override("background", UIStyle.panel(Color("263b42"), 5, 0))
    bar.add_theme_stylebox_override("fill", UIStyle.panel(ACCENTS[index], 5, 0))
    content.add_child(bar)
    _health.append(bar)
    return card


func _portrait(index: int, minimum: Vector2) -> TextureRect:
    var portrait := TextureRect.new()
    portrait.texture = PORTRAITS[index]
    portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    portrait.custom_minimum_size = minimum
    portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return portrait


func _label(value: String, font_size: int) -> Label:
    var label := Label.new()
    label.text = value
    label.add_theme_font_size_override("font_size", font_size)
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return label


func _button(value: String) -> Button:
    var button := Button.new()
    button.text = value
    button.add_theme_font_size_override("font_size", 15)
    button.custom_minimum_size = Vector2(74, 30)
    return button


func update_players(players: Dictionary) -> void:
    _players = players.duplicate(true)
    _refresh_cards()


func update_turn(player_id: int, _turn_id: int, phase: String) -> void:
    _active_id = player_id
    _phase = phase
    _refresh_session_state()
    _refresh_cards()


func _refresh_session_state() -> void:
    if MatchSession.state == MatchSession.State.CLOSED: _turn_label.text = "DISCONNECTED"
    elif MatchSession.state == MatchSession.State.LOADING or _active_id <= 0 and _phase != "FINISHED": _turn_label.text = "LOADING MATCH"
    elif _phase == "FINISHED": _turn_label.text = "MATCH FINISHED"
    elif _phase == "RESOLVING": _turn_label.text = "TIME UP" if _turn_expired else "SHOT IN PLAY"
    else: _turn_label.text = "YOUR TURN" if _active_id == _local_id else "OPPONENT'S TURN"
    if not MatchSession.series.is_empty() and MatchSession.state not in [MatchSession.State.LOADING, MatchSession.State.CLOSED]:
        _turn_label.text = "R%d/5 / %s" % [MatchSession.series.round_index, _turn_label.text] if _phase != "FINISHED" else ("CUP FINISHED" if MatchSession.series.history.size() == 5 else "ROUND %d/5 DONE" % MatchSession.series.round_index)
    _refresh_clock()


func update_clock(remaining_ms: int, expired: bool) -> void:
    _time_left = remaining_ms / 1000.0
    _turn_expired = expired
    _refresh_session_state()


func _process(delta: float) -> void:
    if _phase == "AIMING" and MatchSession.state == MatchSession.State.PLAYING:
        _time_left = maxf(0.0, _time_left - delta)
        _refresh_clock()


func _refresh_clock() -> void:
    var seconds := ceili(_time_left)
    _clock_label.text = "%d:%02d" % [seconds / 60, seconds % 60] if _phase == "AIMING" else "--:--"
    _clock_label.add_theme_color_override("font_color", Color("b73842") if seconds <= 10 else UIStyle.INK)


func set_arena_ratio(ratio: float) -> void:
    for index in range(2):
        _decks.get_child(index).size_flags_stretch_ratio = ratio if index == 0 else 1.0 - ratio
    _versus.anchor_left = ratio
    _versus.anchor_right = ratio


func _refresh_cards() -> void:
    var ids: Array = _players.keys()
    ids.sort()
    for index in range(2):
        if index >= ids.size(): continue
        var id: int = ids[index]
        var player: Dictionary = _players[id]
        var display_name := str(player.get("name", "Red" if index == 0 else "Blue"))
        _names[index].text = ("P%d " % (index + 1)) + display_name + (" / YOU" if id == _local_id else "")
        _names[index].tooltip_text = _names[index].text
        _scores[index].text = "%s pts" % str(player.get("score", 0))
        var health := int(player.get("fortress", 100))
        var cleared := bool(player.get("cleared", false))
        _statuses[index].text = "FORT CLEARED" if cleared else ("%d PIGS LEFT" % int(player.pigs_left) if player.has("pigs_left") else "TARGETS READY")
        if not MatchSession.series.is_empty():
            var standings := Series.standings(MatchSession.series)
            _statuses[index].text = "%d W / %s" % [standings.wins.get(id, 0), _statuses[index].text]
        _health[index].value = health
        var birds := int(player.get("birds_left", 0))
        _birds[index].text = "BONUS\n+%d" % int(player.get("bird_bonus", 0)) if cleared else "%d SHOTS" % birds
        var budget := int(MatchSession.config.get("birds_per_player", 3))
        for slot in range(5):
            _slots[index][slot].visible = slot < budget
            _slots[index][slot].modulate = Color.WHITE if slot < birds else Color(0.45, 0.5, 0.5, 0.35)
        var style := UIStyle.panel(Color("fff0ce") if id == _active_id else Color("fff8e6"), 12, 8)
        style.border_color = ACCENTS[index] if id == _active_id else Color("cbbd99")
        style.set_border_width_all(3 if id == _active_id else 1)
        style.shadow_size = 0
        _cards[index].add_theme_stylebox_override("panel", style)

extends GdUnitTestSuite
## The chat's emoji (M55): names expand to characters, unknown names stay as typed, and the
## bundled font draws every one of them.


func test_known_names_expand_and_unknown_stay() -> void:
	assert_str(Emoji.expand("gg :fire: :nope: :heart::skull:")).is_equal(
		"gg %s :nope: %s%s" % [Emoji.glyph("fire"), Emoji.glyph("heart"), Emoji.glyph("skull")]
	)
	assert_str(Emoji.expand("no emoji, 12:30:45")).is_equal("no emoji, 12:30:45")
	assert_str(Emoji.glyph("nope")).is_equal("")


func test_every_emoji_has_a_glyph_in_the_bundled_font() -> void:
	var font := load(Menus.EMOJI_FONT) as Font
	assert_int(Emoji.TABLE.size()).is_between(30, 60)
	for emoji_name: String in Emoji.TABLE:
		assert_bool(font.has_char(Emoji.TABLE[emoji_name])).is_true()
	# Alegreya has none of them: the emoji come from the fallback.
	assert_bool((load(Menus.BODY_FONT) as Font).has_char(Emoji.TABLE["fire"])).is_false()
	assert_bool(Menus.body_font().has_char(Emoji.TABLE["fire"])).is_true()


func test_sent_text_is_expanded_before_it_goes_out() -> void:
	var box := auto_free(ChatBox.new()) as ChatBox
	add_child(box)
	var got: Array[String] = []
	box.sent.connect(func(text: String) -> void: got.append(text))
	box.open()
	box._submit("torch :fire:")
	assert_array(got).is_equal(["torch " + Emoji.glyph("fire")])

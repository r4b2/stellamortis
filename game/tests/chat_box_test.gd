extends GdUnitTestSuite
## The chat box (M55): lines fade, stay in the scroll back, and player text shows as typed.

var _box: ChatBox


func before_test() -> void:
	Settings.chat = true
	Settings.chat_fade = 15.0
	_box = auto_free(ChatBox.new()) as ChatBox
	add_child(_box)


func test_lines_fade_but_stay_in_the_scroll_back() -> void:
	_box.add("Ask", "hello")
	var born := Time.get_ticks_msec()
	assert_int(_box.shown(born + 1000)).is_equal(1)
	assert_int(_box.shown(born + 16_000)).is_equal(0)
	assert_array(_box.texts()).is_equal(PackedStringArray(["Ask: hello"]))
	_box.open()
	assert_bool(_box.typing).is_true()
	assert_int(_box.shown(born + 16_000)).is_equal(1)
	_box.close()
	assert_bool(_box.typing).is_false()


func test_markup_shows_as_typed_and_system_lines_have_no_name() -> void:
	_box.add("Ask", "[b]bold[/b] [url=x]link[/url]")
	_box.add_system("Ask joined")
	assert_array(_box.texts()).is_equal(
		PackedStringArray(["Ask: [b]bold[/b] [url=x]link[/url]", "Ask joined"])
	)


func test_sending_cleans_and_closes_and_empty_sends_nothing() -> void:
	var got: Array[String] = []
	_box.sent.connect(func(text: String) -> void: got.append(text))
	_box.open()
	_box._submit("  hi\there ")
	assert_bool(_box.typing).is_false()
	_box.open()
	_box._submit("   ")
	assert_array(got).is_equal(["hihere"])


func test_chat_off_does_not_open() -> void:
	Settings.chat = false
	assert_bool(_box.open()).is_false()
	assert_bool(_box.typing).is_false()
	Settings.chat = true

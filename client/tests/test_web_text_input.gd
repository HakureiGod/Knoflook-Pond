extends TestCase
## Tests for WebTextInput (the phone-browser typing box). Outside a browser it must stay out of the way.


func test_not_needed_outside_the_browser() -> void:
	check(not WebTextInput.is_needed(), "not needed on PC")


func test_attach_does_nothing_outside_the_browser() -> void:
	var edit := LineEdit.new()
	check(WebTextInput.attach(edit, "Name") == null, "no helper outside the browser")
	check_equal(edit.get_child_count(), 0, "the LineEdit is unchanged")
	check(edit.virtual_keyboard_enabled, "its keyboard setting is unchanged")
	edit.free()


func test_page_script_defines_the_box() -> void:
	check(WebTextInput.PAGE_SCRIPT.contains("window.kpTextInput"), "the page script adds kpTextInput")

class_name WebTextInput
extends Node
## Typing on phones in the web version. Browsers only show the phone keyboard for a real web text
## field, and Godot draws its own, so on a phone browser tapping a LineEdit opens a small web text
## box instead (with OK and Cancel); what the player types goes back into the LineEdit.
## Everywhere else (PC, the Android app) this does nothing and the LineEdit works as usual.
##
##     WebTextInput.attach(name_edit, "Your name")

## Emitted after the player pressed OK (or Enter) in the web text box.
signal confirmed(text: String)

## The web text box, added to the page once.
const PAGE_SCRIPT := """
(function () {
	if (window.kpTextInput) return;
	window.kpTextInput = function (title, value, maxLength, done) {
		var old = document.getElementById('kp-text-input');
		if (old) old.remove();
		// Nothing can sit on top of a full-screen canvas: leave full screen while typing, and go
		// back after OK or Cancel (a tap, so the browser allows it).
		var fullElement = document.fullscreenElement || null;
		var leftFull = false;
		if (fullElement && fullElement.tagName === 'CANVAS') {
			leftFull = true;
			try { document.exitFullscreen().catch(function () {}); } catch (e) {}
		}
		var cover = document.createElement('div');
		cover.id = 'kp-text-input';
		cover.style.cssText = 'position:fixed;inset:0;z-index:1000;background:rgba(10,16,20,0.6);' +
			'display:flex;justify-content:center;align-items:flex-start;padding-top:4vh;font-family:sans-serif;';
		var box = document.createElement('form');
		box.style.cssText = 'background:#1f2a30;color:#e8e2d0;border-radius:10px;padding:14px;' +
			'width:min(92vw,520px);box-shadow:0 6px 24px rgba(0,0,0,0.5);';
		var label = document.createElement('div');
		label.textContent = title;
		label.style.cssText = 'font-size:17px;margin-bottom:8px;';
		var input = document.createElement('input');
		input.type = 'text';
		input.value = value;
		if (maxLength > 0) input.maxLength = maxLength;
		input.autocomplete = 'off';
		input.setAttribute('autocapitalize', 'sentences');
		input.style.cssText = 'width:100%;box-sizing:border-box;font-size:20px;padding:10px;' +
			'border-radius:6px;border:2px solid #6c8a7a;background:#e8e2d0;color:#1f2a30;';
		var row = document.createElement('div');
		row.style.cssText = 'display:flex;gap:10px;justify-content:flex-end;margin-top:10px;';
		function button(text, primary) {
			var b = document.createElement('button');
			b.type = primary ? 'submit' : 'button';
			b.textContent = text;
			b.style.cssText = 'font-size:18px;padding:8px 20px;border-radius:6px;border:none;' +
				(primary ? 'background:#6c8a7a;color:#fff;' : 'background:#3a4a52;color:#e8e2d0;');
			return b;
		}
		var cancel = button('Cancel', false);
		var ok = button('OK', true);
		row.appendChild(cancel);
		row.appendChild(ok);
		box.appendChild(label);
		box.appendChild(input);
		box.appendChild(row);
		cover.appendChild(box);
		(fullElement && !leftFull ? fullElement : document.body).appendChild(cover);
		var finished = false;
		function finish(text) {
			if (finished) return;
			finished = true;
			input.blur();
			cover.remove();
			var canvas = document.getElementById('canvas');
			if (leftFull) {
				try {
					fullElement.requestFullscreen().then(function () {
						try { screen.orientation.lock('landscape').catch(function () {}); } catch (e) {}
					}).catch(function () {});
				} catch (e) {}
			}
			if (canvas) canvas.focus();
			done(text);
		}
		box.addEventListener('submit', function (e) { e.preventDefault(); finish(input.value); });
		cancel.addEventListener('click', function () { finish(null); });
		cover.addEventListener('pointerdown', function (e) { if (e.target === cover) finish(null); });
		// Stop the game from also reacting to taps and keys meant for the box.
		['pointerdown', 'pointerup', 'touchstart', 'touchend', 'keydown', 'keyup'].forEach(function (type) {
			cover.addEventListener(type, function (e) { e.stopPropagation(); });
		});
		function focusInput() {
			if (finished) return;
			input.focus();
			input.select();
		}
		focusInput();
		if (leftFull) {
			// Leaving full screen moves the focus; put it back in the text field.
			document.addEventListener('fullscreenchange', focusInput, { once: true });
			setTimeout(focusInput, 200);
		}
	};
})();
"""

var title := ""
var _edit: LineEdit
var _done_callback: JavaScriptObject  # kept so the browser can still call it


## True in a browser on a phone or tablet.
static func is_needed() -> bool:
	if not OS.has_feature("web"):
		return false
	return OS.has_feature("web_android") or OS.has_feature("web_ios") or DisplayServer.is_touchscreen_available()


## Makes `edit` open the web text box on phone browsers. Returns the helper (null when not needed).
static func attach(edit: LineEdit, box_title: String) -> WebTextInput:
	if not is_needed():
		return null
	var helper := WebTextInput.new()
	helper.name = "WebTextInput"
	helper.title = box_title
	edit.add_child(helper)
	return helper


func _ready() -> void:
	_edit = get_parent() as LineEdit
	_edit.virtual_keyboard_enabled = false
	_edit.focus_entered.connect(open)
	JavaScriptBridge.eval(PAGE_SCRIPT, true)
	_done_callback = JavaScriptBridge.create_callback(_on_done)


## Opens the web text box with the LineEdit's current text.
func open() -> void:
	var window := JavaScriptBridge.get_interface("window")
	if window == null:
		return
	_edit.release_focus.call_deferred()  # so the next tap opens the box again
	window.call("kpTextInput", title, _edit.text, _edit.max_length, _done_callback)


func _on_done(args: Array) -> void:
	if args.is_empty() or args[0] == null:
		return
	var text := str(args[0])
	if _edit.max_length > 0:
		text = text.left(_edit.max_length)
	_edit.text = text
	_edit.text_changed.emit(text)
	confirmed.emit(text)

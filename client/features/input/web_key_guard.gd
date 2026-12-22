class_name WebKeyGuard
extends RefCounted
## Crouching is Ctrl, and in a browser Ctrl+W (crouch and walk forward) closes the tab: a page can't
## switch that off. This makes the browser ask "Leave site?" first when the page is closed or
## reloaded while Ctrl is down. Only in the web version.

const PAGE_SCRIPT := """
(function () {
	if (window.kpKeyGuard) return;
	window.kpKeyGuard = true;
	var ctrl = false;
	['keydown', 'keyup'].forEach(function (type) {
		window.addEventListener(type, function (e) { ctrl = e.ctrlKey; }, true);
	});
	window.addEventListener('beforeunload', function (e) {
		if (!ctrl) return;
		ctrl = false;  // the key's release goes to the question, not to us
		e.preventDefault();
		e.returnValue = '';
	});
})();
"""


static func install() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval(PAGE_SCRIPT, true)

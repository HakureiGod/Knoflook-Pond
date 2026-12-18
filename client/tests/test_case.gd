class_name TestCase
extends RefCounted
## A tiny base for automated tests. Every method whose name starts with "test_" runs
## automatically (see run_tests.gd). Use check(), check_equal() and check_near() inside them.

var failures: PackedStringArray = []
var current_test := ""


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append("%s: %s" % [current_test, message])


func check_equal(actual: Variant, expected: Variant, message: String) -> void:
	check(actual == expected, "%s (expected %s, got %s)" % [message, expected, actual])


func check_near(actual: float, expected: float, tolerance: float, message: String) -> void:
	check(absf(actual - expected) <= tolerance,
		"%s (expected %.3f ± %.3f, got %.3f)" % [message, expected, tolerance, actual])

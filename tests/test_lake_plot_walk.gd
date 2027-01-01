extends "res://tests/test_plot_walk.gd"
## The real player goes round a plot over the lake (#561; docs/design/plots.md, "Over the water") as they do round one on land: along its planks, and to the deck behind the house by its doors. The Daces' has a bench in the
## way before the door, and a back that one only comes to through the kitchen.


func plots() -> String:
	return "dace"

extends "res://tests/test_plot_walk.gd"
## The real player goes round the museum of beehives (#498; docs/design/plots.md, "The museum") as they do round a house: in by the gate, to where one reads each of the labels, in their order, and out. Nothing holds them.


func plots() -> String:
	return "beehive_museum"

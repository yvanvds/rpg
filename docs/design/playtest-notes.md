# Playtest notes

How the owner writes down what is wrong while playing, with the place and a picture, and how Claude goes through
those notes (#534, 2026-12-31). The owner judges by playing and told it in the chat afterwards; which house it was, where one
stood and what it looked like got lost.

## To write one

In a debug build (any game started with `godot` from the project's folder), in [the game](world-building.md#the-game-on-the-continent),
[the walk on the continent](world-building.md#a-walk-on-the-continent) and [`house_look`](houses.md#to-walk-through-one):

1. **F2**. The picture is taken at once, the game stands still, and a small window asks what is wrong.
2. **Type, and Enter** saves it (Shift+Enter begins a new line). **Esc** throws it away.
3. A message says that it is saved, and one plays on where one was.

A released game has no such key.

## To go through them

```sh
tools/playtest_notes.py              # every open note: its words, its place, its picture and the command that leads back
tools/playtest_notes.py --show 7     # all that note 7 holds, as JSON
tools/playtest_notes.py --done 7 9   # removes these two and their pictures
```

After the owner has played, Claude lists the notes, looks at each picture, goes back with the note's command where the picture doesn't
say enough, and fixes it or files an issue with the words and the command in it. Then it removes that note, by its number, so that they
don't pile up. A note that isn't named is never removed, and a number is not used again as long as there are notes.

In a lane of `/work-issues`, `XDG_DATA_HOME` points at the lane's own `user://`: `env -u XDG_DATA_HOME tools/playtest_notes.py` finds
the owner's.

## What a note holds

`user://playtest_notes/notes.json` has them all, with the pictures beside it (`7.jpg`). They are the owner's own data, and never committed.

- **The words, the picture and the time.** The picture is the last frame before the key, with the HUD and any window that was open.
- **`back`: the command that leads back there**, to the same place, looking the same way, with the same body, at the same hour; on the
  continent also on the same day and in the same weather. It is made of the arguments in
  [`exact_view.gd`](../../scripts/debug/exact_view.gd): `--at X,Y,Z`, `--look`, `--pitch`, `--zoom`, `--facing`, `--body` and `--fly`, which can also be typed by hand.
  It doesn't bring back the clothes, the lantern or a door that was open.
- **Where one is and what one looks at**: the room, the house, the plot or the cave by its id, how far away it is and what solid thing it is,
  and the three nearest places of the layout.
- **How one plays**: the scene and its arguments, the commit (`-dirty` when something was changed since), the race, the looks and the clothes, the graphics settings,
  the mean and the longest of the last 60 frames, and the memory of the graphics card: what the game uses, and what all programs use together.
- **The engine's errors since the note before**, and whether one said that [the card was full](world-building.md#the-towns) (#530): what is
  missing in the picture can come from that, and not from the model.

The words are written before the picture, and the file is replaced as a whole. So a note is there as soon as its window has closed, also when the
picture failed or the game crashes right after. A file that can't be read is put aside as `unreadable-….json`.

[`playtest_notes.gd`](../../scripts/debug/playtest_notes.gd) says what a scene has to tell to have notes too. Its test is
[`tests/test_playtest_notes.gd`](../../tests/test_playtest_notes.gd).

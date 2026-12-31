#!/usr/bin/env python3
"""Lists what the owner wrote down while playing, and removes what is dealt with (#534; docs/design/playtest-notes.md).

    tools/playtest_notes.py              # every open note: its words, its place, its picture and the command that leads back there
    tools/playtest_notes.py --show 7     # all that note 7 holds
    tools/playtest_notes.py --done 7 9   # removes those, with their pictures; the others stay

The game writes them (scripts/debug/playtest_notes.gd, F2), in user://playtest_notes/: notes.json, with the pictures beside it. This looks where Godot on Linux keeps user://,
$XDG_DATA_HOME/godot/app_userdata/rpg/ or that under ~/.local/share, or in --folder DIR. A worker in a lane has another XDG_DATA_HOME than the owner: it unsets that, or gives the folder.

A note that isn't named is never removed, and when one of the named doesn't exist nothing is. Exit code: 0, or 1 when that is so or the file can't be read.
"""

import argparse
import json
import os
import sys
from pathlib import Path

FILE = "notes.json"
TRIES = 5


def folder_of_the_game():
    data = os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local/share")
    return Path(data) / "godot/app_userdata/rpg/playtest_notes"


def fail(message):
    print(f"playtest_notes.py: {message}", file=sys.stderr)
    sys.exit(1)


def read(path):
    """The text of the file, and what it holds."""
    if not path.exists():
        return "", {"next": 1, "notes": []}
    text = path.read_text(encoding="utf-8")
    try:
        data = json.loads(text)
        [note["id"] for note in data["notes"]]
    except (ValueError, KeyError, TypeError) as error:
        fail(f"{path} can't be read: {error!r}")
    return text, data


def picture_of(folder, note):
    """The path of its picture, or None. Only a plain name: nothing outside the folder is ever shown or removed."""
    name = note.get("picture") or ""
    return folder / name if name and Path(name).name == name else None


def place(where):
    parts = [where[key] for key in ("room", "cave") if where.get(key)]
    if not parts and where.get("house"):
        parts.append(f"at the house {where['house']}")
    if where.get("plot"):
        parts.append(f"plot {where['plot']}")
    if where.get("town"):
        parts.append(where["town"])
    if where.get("solid"):
        parts.append(f"solid: {where['solid']}")
    return ", ".join(parts)


def tell(folder, note):
    player, clock, weather, graphics = (note.get(key) or {} for key in ("player", "clock", "weather", "graphics"))
    print(f"\n## {note['id']}   {note.get('time', '')}   {Path(note.get('scene', '')).stem}   commit {note.get('commit') or 'unknown'}\n")
    for line in note.get("words", "").splitlines():
        print(f"    {line}")
    print()
    near = ", ".join(f"{one['name']} ({one['id']}) at {one['metres']} m" for one in note.get("near", [])[:2])
    at = [", ".join(str(number) for number in player.get("position", [])), place(note.get("at") or {}), f"near {near}" if near else ""]
    print("at:      " + "; ".join(part for part in at if part))
    looks = note.get("looks_at") or {}
    if looks:
        print(f"looks:   {looks.get('metres')} m away, at {', '.join(str(number) for number in looks.get('position', []))}; {place(looks) or 'open land'}")
    when = [f"{clock['hour']} h" if "hour" in clock else "no hour: a clear day", f"day {clock['day']}" if "day" in clock else "", weather.get("words", ""), f"wind {weather.get('wind_is', '')}"]
    print("when:    " + ", ".join(part for part in when if part))
    print(f"who:     {player.get('race', '')}, {str(note.get('goes', '')).lower()}")
    memory = graphics.get("card_memory_mb") or {}
    full = f", the card {memory['used']} of {memory['all']} MB" if memory else ""
    print(f"cost:    {graphics.get('frame_ms')} ms a frame, at worst {graphics.get('worst_frame_ms')}; the game {graphics.get('game_memory_mb')} MB{full}; preset {graphics.get('preset') or 'of their own'}")
    errors = note.get("errors") or []
    if errors:
        print(f"errors:  {sum(one['times'] for one in errors)} since the note before, the first: {errors[0]['said']}, at {errors[0]['at']}")
    if note.get("card_was_full"):
        print("         THE CARD WAS FULL: what is missing or broken in the picture can come from that (#530)")
    picture = picture_of(folder, note)
    if picture is None:
        print(f"picture: none, {note.get('picture_problem', 'for no known reason')}")
    else:
        print(f"picture: {picture}" + ("" if picture.exists() else "   (it is gone)"))
    print(f"back:    {note.get('back', '')}")


def remove(folder, ids):
    path = folder / FILE
    for _ in range(TRIES):
        text, data = read(path)
        gone = [note for note in data["notes"] if note["id"] in ids]
        unknown = sorted(set(ids) - {note["id"] for note in gone})
        if unknown:
            fail(f"there is no note {', '.join(map(str, unknown))}, so nothing is removed")
        data["notes"] = [note for note in data["notes"] if note["id"] not in ids]
        new = folder / (FILE + ".done")
        new.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        # The game may have added one meanwhile.
        if path.read_text(encoding="utf-8") == text:
            new.replace(path)
            break
        new.unlink()
    else:
        fail("the game writes to the file all the time, so nothing is removed")
    for note in gone:
        picture = picture_of(folder, note)
        if picture is not None:
            picture.unlink(missing_ok=True)
    print(f"Removed {', '.join(str(note['id']) for note in gone)}; {len(data['notes'])} still open.")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--folder", type=Path, default=folder_of_the_game(), help="where the notes are")
    what = parser.add_mutually_exclusive_group()
    what.add_argument("--show", type=int, metavar="ID", help="print all that a note holds, as JSON")
    what.add_argument("--done", type=int, nargs="+", metavar="ID", help="remove these notes and their pictures")
    asked = parser.parse_args()
    if asked.done:
        remove(asked.folder, set(asked.done))
        return
    notes = read(asked.folder / FILE)[1]["notes"]
    if asked.show is not None:
        found = [note for note in notes if note["id"] == asked.show]
        if not found:
            fail(f"there is no note {asked.show}")
        print(json.dumps(found[0], indent=2, ensure_ascii=False))
        return
    print(f"{len(notes)} open in {asked.folder}")
    for note in notes:
        tell(asked.folder, note)


if __name__ == "__main__":
    main()

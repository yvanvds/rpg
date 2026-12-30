"""The signpost trees (#463; docs/design/world-building.md, "The trees by the roads"): where they stand and what they say, for build_wonders.py, which puts them there. It needs numpy.

One stands wherever three roads or more meet, a deer path not counted. Each of its branches points along one of them, with the name of the nearest city, town or camp that one gets to that way; and those along the
main roads also say which city is next. So every name is of the built roads (roads.json) and of the layout, and none is written down. check_wonders.py works out anew whether they tell the truth.

One that is put down by hand is a piece of a place in data/world/wonders.json: "signs" has with "roads" the names of the fork that it stands by, and in "arms" what else it says, with "says", the way in which
that "points", in degrees from north over east, and if need be the branch, "arm", and how high its "letters" are, in metres. Nothing checks those: a tree can be wrong.
"""

import heapq
import os

import numpy as np

import groves
import rocks
import some_tiles
from build_trees import BY_CAVE, NEAR_LINE, OVER_LAKE, OVER_SEA

SEED = 46302
KINDS = ("signpost_a", "signpost_b", "signpost_c")
NAMED = ("city", "town", "camp")
NOT_OF = ("deer_path",)  # surfaces that no name leads along, and that make no fork
MOST = 5  # names on one tree: signpost_a and the others have room for so many
AHEAD = 30.0  # metres along a road to where its branch points
DETOUR = 1.25  # a road leads somewhere if that is at the most so many times as far as by the best way
OF_FORK = 20.0  # metres from a tree that was put down by hand to the fork whose names it has
OUT = (1.5, 11.0)  # metres from the middle of a fork within which it stands
OFF_ROAD = 0.75  # metres from its middle to the edge of the nearest road, at the least, and so many that it likes
LIKES = 1.7
ROOM = (2.4, 1.5, 0.8)  # metres round its middle without a trunk or a rock: the first with which there is a place
SIZES = (0.94, 1.08)
CLEAR = 2.5  # metres round it in which nothing else of the wonders is
OFF_BUSHES = 3.2  # and no bush: or one can't read it
PAST_ROOF = 0.8  # metres past the roof of an umbrella tree in which no bush is


class Roads:
    """What the roads lead to: of the [lines] of roads.read(), and the settlements of the [layout]."""

    def __init__(self, lines, layout):
        self.lines = [(road, line) for road, line in lines if "from" in road and road["surface"] not in NOT_OF]
        self.places = {place["id"]: place for place in layout.get("settlements", []) if place.get("kind") in NAMED}
        self.next_to = {}
        for i, (road, _) in enumerate(self.lines):
            for end, (one, other) in enumerate(((road["from"], road["to"]), (road["to"], road["from"]))):
                self.next_to.setdefault(one, []).append((other, road["length"], i, end))

    def forks(self):
        """The id of each fork, and where it is."""
        return {node: self.at(node) for node, ways in sorted(self.next_to.items()) if len(ways) > 2 and node not in self.places}

    def at(self, node):
        _, _, i, end = self.next_to[node][0]
        return self.lines[i][1][-end, :2]

    def distances(self, start, without=None):
        """How far it is from [start] to all that one gets to, by the roads, and not over the node [without]."""
        found, queue = {}, [(0.0, start)]
        while queue:
            away, node = heapq.heappop(queue)
            if node in found or node == without:
                continue
            found[node] = away
            for other, long, _, _ in self.next_to.get(node, []):
                if other not in found:
                    heapq.heappush(queue, (away + long, other))
        return found

    def points(self, way):
        """In which direction one of the ways from a node goes, in degrees from north over east."""
        _, _, i, end = way
        line = self.lines[i][1][::-1, :2] if end else self.lines[i][1][:, :2]
        along = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(line, axis=0).T))])
        x, z = (np.interp(AHEAD, along, line[:, i]) - line[0, i] for i in (0, 1))
        return float(np.degrees(np.arctan2(x, -z)) % 360.0)

    def leads_to(self, node):
        """For each way from that node: how far each settlement is that it leads to, by its id."""
        best = self.distances(node)
        found = []
        for other, long, _, _ in self.next_to[node]:
            beyond = self.distances(other, without=node)
            found.append({place: long + away for place, away in beyond.items() if place in self.places and long + away <= DETOUR * best[place] + 1.0})
        return best, found

    def names(self, node):
        """What a tree at that node says, the nearest first: "says", "points", and "to", the id of the settlement; and how many of its roads lead nowhere new."""
        best, leads = self.leads_to(node)
        ways = self.next_to[node]
        said, arms = set(), []

        def say(number, place, away):
            said.add(place)
            arms.append({"says": self.places[place]["name"], "points": round(self.points(ways[number]), 1), "to": place, "far": round(away)})

        nameless = []
        for number, some in enumerate(leads):
            # What this is the best way to; or else what it is nearly the best way to and no other branch says.
            its_own = [(away, place) for place, away in some.items() if away <= best[place] + 1.0 and place not in said]
            if its_own:
                away, place = min(its_own)
                say(number, place, away)
            else:
                nameless.append(number)
        for number in nameless[:]:
            others = [(away, place) for place, away in leads[number].items() if place not in said]
            if others:
                away, place = min(others)
                say(number, place, away)
                nameless.remove(number)
        cities = []
        for number, some in enumerate(leads):
            if self.lines[ways[number][2]][0]["importance"] == "main":
                far = [(away, place, number) for place, away in some.items() if self.places[place]["kind"] == "city" and away <= best[place] + 1.0]
                if far and min(far)[1] not in said:
                    cities.append(min(far))
        for away, place, number in sorted(cities)[:max(MOST - len(arms), 0)]:
            if place not in said:
                say(number, place, away)
        return sorted(arms, key=lambda arm: arm["far"])[:MOST], len(nameless)


def is_firm(builder, land, x, z, free):
    """Where the ground is dry, off the roads, and outside all settlements and caves. Not as build_trees.Builder.may_stand() has it, by which trees keep some way off from a town: there a fork needs a name most."""
    height = land.at(land.height, x, z)
    good = (height > builder.painter.lake_level_at(x, z) + OVER_LAKE) & (height > builder.painter.sea_level + OVER_SEA)
    good &= (builder.water.beside(x, z, NEAR_LINE) > free + 0.5) & (builder.roads.beside(x, z, NEAR_LINE) > OFF_ROAD)
    for place in builder.layout.get("settlements", []):
        if place.get("underground"):
            continue
        if "outline" in place:
            good &= rocks.inside_outline(x, z, place["outline"]) < -free
        else:
            good &= np.hypot(x - place["at"][0], z - place["at"][1]) > place["radius"] + free
    for cave in builder.caves:
        good &= np.hypot(x - cave["mouth"][0], z - cave["mouth"][1]) > BY_CAVE + free
    return good


def by_hand(settings, of):
    """Gives the "signs" of the pieces of the places their names, of the Roads [of]: [(the piece, what the built world says of it)]."""
    found = []
    for place in settings["places"]:
        for number, piece in enumerate(place["pieces"]):
            if not piece["signs"] or place.get("left_out"):
                continue
            arms = []
            if piece["signs"]["roads"]:
                forks = of.forks()
                node = min(forks, key=lambda one: np.hypot(*(forks[one] - piece["at"])), default=None)
                if node is None or np.hypot(*(forks[node] - piece["at"])) > OF_FORK:
                    raise ValueError(f"wonders.json: the {piece['kind']} of {place['id']} is to have the names of the roads, and there is no fork within {OF_FORK:g} m of {piece['at']}")
                arms = of.names(node)[0]
            found.append((piece, {"id": place["id"] if number == 0 else f"{place['id']}_{number}", "at": piece["at"], "arms": (arms + piece["signs"]["arms"])[:MOST]}))
    return found


def at_forks(builder, settings, of, land_at, near, is_there, taken):
    """Puts one at each fork of the Roads [of] that is [near] and has none yet at one of the places [taken]: [(what it is as a place, its piece as rocks.py has them, what the built world says of it)]."""
    found = []
    for node, (x, z) in of.forks().items():
        if not near(x, z) or not is_there(x, z) or any(np.hypot(x - at[0], z - at[1]) < OF_FORK for at in taken):
            continue
        arms, nameless = of.names(node)
        if len(arms) < 2:
            print(f"NO NAMES: {node} at {x:.0f}, {z:.0f} has no signpost, for its roads lead to {len(arms)} settlements", flush=True)
            continue
        if nameless:
            print(f"NO NAME: {nameless} of the roads at {node}, {x:.0f}, {z:.0f}, lead nowhere that another does not", flush=True)
        chance = groves.chance_at(SEED, "signpost", x, z)
        kind, size, way = KINDS[int(chance.integers(len(KINDS)))], chance.uniform(*SIZES), chance.uniform(0.0, 2.0 * np.pi)
        about, land = settings["kinds"][kind], land_at(x, z)
        out, turn = (some.ravel() for some in np.meshgrid(np.arange(*OUT, 0.5), np.linspace(0.0, 2.0 * np.pi, 40, endpoint=False), indexing="ij"))
        px, pz = x + out * np.cos(turn), z + out * np.sin(turn)
        likes = out + 2.5 * np.maximum(LIKES - builder.roads.beside(px, pz, NEAR_LINE), 0.0)
        firm = is_firm(builder, land, px, pz, 0.6)
        piece = None
        for room in ROOM:
            good = np.flatnonzero(firm & builder.is_between(px, pz, room) & ~builder.in_pool(px, pz, room))
            for i in good[np.argsort(likes[good], kind="stable")]:
                one = rocks._rock(kind, about, px[i], pz[i], way, size, chance, 1.0, 0.0, "snowy")
                rocks.rest([one], land)
                if one["numbers"] is not None:
                    piece = one
                    break
            if piece is not None:
                break
        if piece is None:
            print(f"NO ROOM: {node} at {x:.0f}, {z:.0f} has no signpost: a tree, a rock, water or a settlement is all round it, or it is too steep", flush=True)
            continue
        at = [round(float(piece["x"]), 3), round(float(piece["z"]), 3)]
        found.append(({"id": f"signpost_{node}", "clear": CLEAR, "is_sign": True}, piece, {"id": f"signpost_{node}", "at": at, "fork": node, "arms": arms}))
    return found


def lies(signs, of):
    """What is wrong with the [signs] of the built world: worked out from the roads alone, from where each branch points and what it says."""
    problems = []
    named = {place["name"]: id for id, place in of.places.items()}
    for sign in signs:
        if "fork" not in sign:
            continue
        ways = of.next_to.get(sign["fork"], [])
        best = of.distances(sign["fork"])
        for arm in sign["arms"]:
            off = [abs((of.points(way) - arm["points"] + 180.0) % 360.0 - 180.0) for way in ways]
            way = ways[int(np.argmin(off))] if ways else None
            place = named.get(arm["says"])
            if way is None or min(off) > 1.0:
                problems.append(f"{sign['id']} points to {arm['says']} where no road goes")
            elif place is None:
                problems.append(f"{sign['id']} points to {arm['says']}, which is no settlement")
            else:
                far = way[1] + of.distances(way[0], without=sign["fork"]).get(place, np.inf)
                if far > DETOUR * best.get(place, 0.0) + 1.0:
                    problems.append(f"{sign['id']} points to {arm['says']} along a road that does not go there")
    return problems


def off_bushes(world, sizes):
    """Where the trees by the roads stand in the built [world], x and z, and how many metres round each no bush is; [sizes] is what sizes.json says of each kind."""
    facts = some_tiles.read_json(os.path.join(world, "wonders", "wonders.json"))
    at, wide = [np.zeros((0, 2))], [np.zeros(0)]
    if facts is not None:
        squares = some_tiles.Squares.read(os.path.join(world, "wonders", "wonders.bin"), facts["squares"], rocks.NUMBERS)
        for number, name in enumerate(facts["kinds"]):
            roof = sizes.get(name, {}).get("roof")
            if roof is not None or name.startswith("signpost_"):
                some = squares.numbers[squares.kinds() == number]
                at.append(some[:, [0, 2]].astype(np.float64))
                wide.append(some[:, 3] * roof + PAST_ROOF if roof is not None else np.full(len(some), OFF_BUSHES))
    return np.concatenate(at), np.concatenate(wide)

"""The wood with gradual borders in the one with sharp ones (#440; docs/design/world-building.md, "The borders"), for build_trees.py: near a border (borders.near()) stands what grew with
those, and everywhere else what stood there already. The hollow trees, the rare ones and those with a name stay everywhere, with what is right round them, and the dead wood thins out with the
trees. It needs scipy.
"""

import numpy as np
from scipy.spatial import cKDTree

import borders
import clearings
import fallen
import hollows

ROUND_SPECIAL = (4.0, 0.8, 5.0)  # metres round a tree that stays, and so many more for each metre of its crown, and for a hollow or a named one, in which all stays
ROUND_WORKED = 0.1  # and the same where people work the wood: nothing but the tree itself
ROOM = 0.6  # metres between two trunks, beside what each needs
CROWDED = 0.6  # of what the crowns of two large trees need, so near they can be where the two woods meet
LARGE = 3.5  # metres: the crown of a large tree
FALLEN_LASTS, FALLEN_CLUMP = (0.0, 0.7), (14.0, 0.97)  # how the dead wood thins out, as borders.Thinning.stays() has it: a trunk goes with its branches


def merge(first, last, grown, zone, grid, kinds, thinning, kind, numbers, pieces, sets, named, town=None, withering=None):
    """The Trees of a forest, and what lies between them. [first] are those of the wood with sharp borders, with the hollow, the rare and the [named] ones, out of those that had [grown]
    before those came; [last] are those of the wood with gradual ones, which count in the [zone] on [grid]. Of the dead wood [kind] and [numbers] are as fallen.lay() has them, of those [pieces] and [sets] of its settings.
    [town] is what settlements do to the forest, a clearings.Round, or None: where they work it, a tree that stays has no wood round it that does so too, and neither has one in a forsaken
    place, by the forsaken.Withering [withering], or None."""
    names = list(kinds)
    crown, free = (np.array([kinds[name][key] for name in names], np.float64) for key in ("crown", "free"))
    in_zone = lambda trees: borders.value_at(grid, zone.astype(np.float32), trees.x, trees.z, 0) > 0.5  # noqa: E731
    # Those that became another kind since they grew, or came after: they stay, with what is right round them.
    special = np.ones(len(first), bool)
    if len(grown) and len(first):
        away, which = cKDTree(grown.places()).query(first.places())
        special = (away > 1e-6) | (grown.kind[which] != first.kind)
    hollow = [names.index(name) for name in hollows.of_species(names)]
    is_hollow = np.isin(first.kind, hollow)
    has_name = np.zeros(len(first), bool)
    for one in named:
        has_name |= np.hypot(first.x - one["x"], first.z - one["z"]) < 0.1
    special |= is_hollow | has_name
    round_them = ROUND_SPECIAL[0] + ROUND_SPECIAL[1] * crown[first.kind] * first.size + ROUND_SPECIAL[2] * (is_hollow | has_name)
    if town is not None:
        round_them = np.where(town.taken_at(first.x, first.z) > clearings.WORKED, ROUND_WORKED, round_them)
    if withering is not None:
        round_them = np.where(withering.alone(first.x, first.z) & has_name, ROUND_WORKED, round_them)

    def stays(trees):
        """Which of the places are so near to one that stays."""
        found = np.zeros(len(trees), bool)
        if special.any() and len(trees):
            reach = round_them[special]
            pairs = cKDTree(first.places()[special]).sparse_distance_matrix(cKDTree(trees.places()), float(reach.max()), output_type="ndarray")
            found[pairs["j"][pairs["v"] <= reach[pairs["i"]]]] = True
        return found

    keeps = first.only(~in_zone(first) | stays(first))
    # Which of the old trees are hollow is settled.
    more = last.only(in_zone(last) & ~stays(last) & ~np.isin(last.kind, hollow))
    if town is not None and is_hollow.any():
        # One can still come to its opening.
        away = cKDTree(first.places()[is_hollow]).query(more.places())[0]
        more = more.only((away > hollows.AHEAD[1] + free[more.kind] * more.size) | (town.taken_at(more.x, more.z) <= clearings.WORKED))
    lies = np.ones(len(kind), bool)
    if thinning is not None and len(kind):
        lies = thinning.stays(numbers[:, 0], numbers[:, 2], "fallen", FALLEN_LASTS, FALLEN_CLUMP)
    if town is not None and len(kind):
        lies &= town.what_lies_stays(list(pieces), kind, numbers[:, 0], numbers[:, 2])
    rooted = np.isin(kind, [i for i, name in enumerate(pieces) if any(one["fits"] and name in piece["kinds"] for one in sets.values() for piece in one["pieces"])])
    if len(more) and len(keeps):
        pairs = cKDTree(keeps.places()).sparse_distance_matrix(cKDTree(more.places()), 2.0 * float(crown.max()) * 1.3, output_type="ndarray")
        one, other, away = pairs["i"], pairs["j"], pairs["v"]
        wide, wide_other = crown[keeps.kind[one]] * keeps.size[one], crown[more.kind[other]] * more.size[other]
        needs = free[keeps.kind[one]] * keeps.size[one] + free[more.kind[other]] * more.size[other]
        needs = np.where((wide > LARGE) & (wide_other > LARGE), np.maximum(needs, CROWDED * (wide + wide_other)), needs)
        fits = np.ones(len(more), bool)
        fits[other[away < needs]] = False
        more = more.only(fits)
    # Roots lie at the foot of the tree that they are of.
    if rooted.any() and len(first):
        everything = keeps.and_also(more)
        at = numbers[rooted][:, [0, 2]]
        _, of = cKDTree(first.places()).query(at)
        still = np.zeros(len(at), bool)
        if len(everything):
            away, which = cKDTree(everything.places()).query(first.places()[of])
            still = (away < 1e-6) & (np.abs(everything.size[which] - first.size[of]) < 1e-6)
        lies[np.flatnonzero(rooted)] = still
    kind, numbers, rooted = kind[lies], numbers[lies], rooted[lies]
    if len(more) and (~rooted).any():
        starts, ends, wide, loose = fallen.lines(kind[~rooted], numbers[~rooted], pieces)
        new = np.flatnonzero(cKDTree(first.places()).query(more.places())[0] > 1e-6) if len(first) else np.arange(len(more))
        blocked = np.zeros(len(more), bool)
        if len(new):
            middles, longest = cKDTree((starts + ends) / 2.0), float(np.hypot(*(ends - starts).T).max() / 2.0 + wide.max())
            needs = free[more.kind] * more.size
            pairs = cKDTree(more.places()[new]).sparse_distance_matrix(middles, longest + float(needs.max()) + ROOM, output_type="ndarray")
            tree, piece = new[pairs["i"]], pairs["j"]
            along = ends[piece] - starts[piece]
            off = more.places()[tree] - starts[piece]
            share = np.clip((off * along).sum(axis=1) / np.maximum((along * along).sum(axis=1), 1e-9), 0.0, 1.0)
            away = np.hypot(*(off - share[:, None] * along).T)
            blocked[tree[away < np.where(loose[piece], 0.45 * needs[tree] + wide[piece], needs[tree] + wide[piece] + ROOM)]] = True
        more = more.only(~blocked)
    return keeps.and_also(more), kind, numbers

"""Reads the logs the heavy tests write with FLORA_SPLIT_LOG (docs/testing.md).

    python3 -I tools/split_log.py compare OLD NEW [--gone REGEX]...
        [--without SUITE MUTATION]... [--checks SUITE COUNT]...
    python3 -I tools/split_log.py weights LOG [--into tests/split_weights.tsv]

compare holds the proof of each mutation in NEW against OLD's: every
failure NEW has is one OLD had, on the same mutation; every mutation of
OLD is in NEW with a failure left; and each failure NEW lost matches a
--gone pattern, which names the pages taken out of the sweep on purpose.
Every item and every part that ran in OLD ran in NEW, and no suite makes
fewer checks. --without names a mutation, item or "part N" of a suite
taken out whole, by its item's whole name (mutant:no keep) or the part
after the colon when only one item has it; --checks says how many checks a
suite makes now when they are fewer. A name, a count or a
pattern that explains nothing is itself an error. It prints each mutation's failures before and after, and
the checks the suites made. Exit status 1 when any of that does not hold,
or when OLD has no failures to compare.

weights writes the CPU seconds each item took in LOG, at least 1, over
those tests/split_weights.tsv has for the suites in LOG; items LOG does
not name are dropped, those of other suites are kept.
"""

import argparse
import collections
import re
import sys

WEIGHTS = "tests/split_weights.tsv"


def read(path):
    """The log's failures by (suite, mutation), seconds by (suite, item)
    and checks by (suite, part)."""
    fails, times, checks = collections.defaultdict(collections.Counter), {}, {}
    with open(path, encoding="utf-8") as f:
        for n, line in enumerate(f, 1):
            parts = line.rstrip("\n").split("\t")
            if len(parts) != 4 or parts[0] not in ("time", "fail", "checks"):
                sys.exit(f"{path}:{n}: not a line of a split log: {line.rstrip()[:100]}")
            kind, suite, what, value = parts
            if kind == "fail":
                fails[suite, what][value] += 1
            elif kind == "time":
                times[suite, what] = float(value)
            else:
                checks[suite, what] = int(value)
    return fails, times, checks


def compare(old_path, new_path, gone, without, checks):
    old, old_times, old_checks = read(old_path)
    new, new_times, new_checks = read(new_path)
    patterns = [re.compile(g) for g in gone]
    bad = 0
    # What each --without excuses, by the item (or part) and by the mutation,
    # whose name is the item's after its colon (mutant:no keep).
    excuses, used = {}, set()
    for suite, name in without:
        items = [i for s, i in old_times if s == suite and name in (i, i.split(":", 1)[-1])]
        if len(items) > 1 and name not in items:
            bad += 1
            print(f"--without {suite} {name!r} names {' and '.join(sorted(items))}: write the whole name")
            continue
        item = name if name in items or not items else items[0]
        excuses[suite, item] = excuses[suite, item.split(":", 1)[-1]] = f"--without {suite} {name!r}"

    def excused(key):
        if key in excuses:
            used.add(excuses[key])
        return key in excuses

    if not old:
        bad += 1
        print(f"{old_path} has no mutation's failures: nothing to compare")
    missing = [key for key in old_times if key not in new_times and not excused(key)]
    missing += [(s, f"part {part}") for s, part in old_checks if (s, part) not in new_checks and not excused((s, f"part {part}"))]
    bad += len(missing)
    for suite, what in missing:
        print(f"{suite}  {what}\tdid not run in {new_path}")
    for key in sorted(old.keys() | new.keys()):
        if key not in new and excused(key):
            print(f"{'  '.join(key)}\t{old[key].total()}\ttaken out")
            continue
        added = new[key] - old[key]
        lost = old[key] - new[key]
        used.update(f"--gone {p.pattern!r}" for p in patterns for line in lost if p.search(line))
        unexplained = [line for line in lost.elements() if not any(p.search(line) for p in patterns)]
        notes = [f"only in {new_path}: {line}" for line in added] + [f"lost: {line}" for line in unexplained]
        if not new[key]:
            notes.insert(0, "no failure left")
        bad += len(notes)
        print(f"{'  '.join(key)}\t{old[key].total()}\t{new[key].total()}")
        for note in notes[:5]:
            print(f"    {note}")
        if len(notes) > 5:
            print(f"    and {len(notes) - 5} more")
    for suite in sorted({s for s, _ in old_checks.keys() | new_checks.keys()}):
        before, after = (sum(n for (s, _), n in c.items() if s == suite) for c in (old_checks, new_checks))
        print(f"{suite}  checks\t{before}\t{after}")
        if after < before:
            named = f"--checks {suite} {after}"
            used.add(named)
            if [suite, str(after)] not in checks:
                bad += 1
                print(f"    fewer checks, and no {named}")
    for option in sorted({*excuses.values(), *(f"--gone {g!r}" for g in gone), *(f"--checks {s} {n}" for s, n in checks)} - used):
        bad += 1
        print(f"{option} explains nothing")
    print(f"total failures\t{sum(c.total() for c in old.values())}\t{sum(c.total() for c in new.values())}")
    print("the same proof" if bad == 0 else f"{bad} differences not accounted for")
    return 0 if bad == 0 else 1


def weights(log, into):
    _, times, _ = read(log)
    suites = {s for s, _ in times}
    with open(into, encoding="utf-8") as f:
        kept = [line.rstrip("\n").split("\t") for line in f]
    rows = [tuple(r) for r in kept if r[0] not in suites]
    rows += [(s, item, str(max(1, round(t)))) for (s, item), t in times.items()]
    with open(into, "w", encoding="utf-8") as f:
        f.writelines("\t".join(r) + "\n" for r in sorted(rows))
    print(f"{into}: {len(times)} items weighed, {len(rows) - len(times)} kept")
    return 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("compare")
    c.add_argument("old")
    c.add_argument("new")
    c.add_argument("--gone", action="append", default=[], metavar="REGEX")
    c.add_argument("--without", action="append", default=[], nargs=2, metavar=("SUITE", "MUTATION"))
    c.add_argument("--checks", action="append", default=[], nargs=2, metavar=("SUITE", "COUNT"))
    w = sub.add_parser("weights")
    w.add_argument("log")
    w.add_argument("--into", default=WEIGHTS)
    a = ap.parse_args()
    return compare(a.old, a.new, a.gone, a.without, a.checks) if a.cmd == "compare" else weights(a.log, a.into)


if __name__ == "__main__":
    sys.exit(main())

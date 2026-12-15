"""Whether two bodies listings paint the same pages (tools/bodies-compare.sh).

Each listing is one line per page: the suite, the page's name and the md5
of its body, tab separated. Pages are paired by their key (suite and
name), never by their place in the listing, so a page a change adds (a
new pattern, say) does not shift every following pairing. A page only
one listing has is added (only in the new listing) or removed (only in
the reference); a key twice in one listing is an error.

    python3 -I tools/bodiescmp.py REF.txt NEW.txt [EXPECT.txt]

Prints one line per page against its pairing and a summary, and ends
with status 1 when anything is against the pairing (status 2 when a
file cannot be read or an expectation pattern is not a regular
expression).

Without EXPECT.txt a changed or removed page is against the pairing;
an added page is printed and counted but is not: a change may add
pages (a new pattern) without repainting any.

EXPECT.txt's lines, blank ones and those starting with # aside, are
regular expressions matched against a page's key ("SUITE NAME"). A
bare line expects pages present on both sides to differ from the
reference; a line starting with + expects pages only in the new
listing; a line starting with - expects pages only in the reference.
Every line must meet at least one page of its kind: a line meeting
none -- a + line for a page that was never added, say -- is itself
against the pairing, named by problems below. Status is 0 when
exactly the pages some line expects differ (or are added, or are
removed) and every other page is identical, and 1, naming each page
against the expectation, otherwise.
"""

import re
import sys


def parse(text, which):
    """One listing as {key: md5}, in the order written, and its problems.

    `which` is "the reference tree" or "the new tree", for the messages.
    A key once used again is a problem and keeps its first body.
    """
    pages = {}
    problems = []
    for line in text.splitlines():
        if not line:
            continue
        fields = line.split("\t")
        if len(fields) < 3:
            problems.append(f"malformed line in {which}: {line}")
            continue
        key = (fields[0], fields[1])
        if key in pages:
            problems.append(f"duplicate key in {which}: {key[0]} {key[1]}")
            continue
        pages[key] = fields[2]
    return pages, problems


def expectations(text):
    """An expectation file as (kind, line, compiled pattern) entries."""
    entries = []
    problems = []
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if line[0] == "+":
            kind, pat = "added", line[1:]
        elif line[0] == "-":
            kind, pat = "removed", line[1:]
        else:
            kind, pat = "changed", line
        try:
            entries.append((kind, line, re.compile(pat)))
        except re.error as exc:
            problems.append(f"bad expectation {line!r}: {exc}")
    return entries, problems


def _matched(entries, kind, key):
    """Indices of the expectation entries of `kind` matching `key`."""
    name = key[0] + " " + key[1]
    return [i for i, (k, _line, p) in enumerate(entries) if k == kind and p.search(name)]


def compare(ref_text, new_text, expect_text=None):
    """Pair two listings by key.

    Returns a dict: the counts (identical, changed, added, removed, and,
    with an expectation, how many of each are as expected), the added,
    removed and changed keys in listing order, and the problems: one
    string per page against the pairing (or against the expectation).
    """
    ref, problems = parse(ref_text, "the reference tree")
    new, new_problems = parse(new_text, "the new tree")
    problems += new_problems
    counts = {"identical": 0, "changed": 0, "added": 0, "removed": 0,
              "changed_as_expected": 0, "added_as_expected": 0, "removed_as_expected": 0}
    changed_keys, added_keys, removed_keys = [], [], []
    entries = None
    hits = []
    if expect_text is not None:
        entries, pat_problems = expectations(expect_text)
        problems += pat_problems
        hits = [0] * len(entries)
    for key, md5 in ref.items():
        name = key[0] + " " + key[1]
        if key not in new:
            counts["removed"] += 1
            removed_keys.append(key)
            if expect_text is None:
                problems.append("removed: " + name)
            else:
                matched = _matched(entries, "removed", key)
                if matched:
                    counts["removed_as_expected"] += 1
                    for i in matched:
                        hits[i] += 1
                else:
                    problems.append("removed, not expected: " + name)
        elif new[key] == md5:
            if expect_text is not None and _matched(entries, "changed", key):
                problems.append("expected to differ, identical: " + name)
            else:
                counts["identical"] += 1
        else:
            counts["changed"] += 1
            changed_keys.append(key)
            if expect_text is None:
                problems.append("differs: " + name)
            else:
                matched = _matched(entries, "changed", key)
                if matched:
                    counts["changed_as_expected"] += 1
                    for i in matched:
                        hits[i] += 1
                else:
                    problems.append("differs, not expected: " + name)
    for key in new:
        if key in ref:
            continue
        name = key[0] + " " + key[1]
        counts["added"] += 1
        added_keys.append(key)
        if expect_text is None:
            continue
        matched = _matched(entries, "added", key)
        if matched:
            counts["added_as_expected"] += 1
            for i in matched:
                hits[i] += 1
        else:
            problems.append("added, not expected: " + name)
    if entries is not None:
        for i, (kind, line, _pat) in enumerate(entries):
            if not hits[i]:
                problems.append(f"expectation matches no {kind} page: {line}")
    return {"counts": counts, "changed": changed_keys, "added": added_keys,
            "removed": removed_keys, "problems": problems}


def main(argv):
    if len(argv) not in (3, 4):
        print("usage: bodiescmp.py REF.txt NEW.txt [EXPECT.txt]", file=sys.stderr)
        return 2
    texts = []
    for path in argv[1:]:
        try:
            with open(path) as f:
                texts.append(f.read())
        except OSError as exc:
            print(f"bodies-compare: {exc}", file=sys.stderr)
            return 2
    expect = texts[2] if len(texts) == 3 else None
    result = compare(texts[0], texts[1], expect)
    counts = result["counts"]
    for problem in result["problems"]:
        print("bodies-compare: " + problem)
    if expect is None:
        for key in result["added"]:
            print(f"bodies-compare: added: {key[0]} {key[1]}")
        print(f"bodies-compare: {counts['identical']} identical, {counts['changed']} differ, "
              f"{counts['added']} added, {counts['removed']} removed")
    else:
        against = len(result["problems"])
        suffix = f", {against} against the expectation" if against else ""
        print(f"bodies-compare: {counts['identical']} identical, {counts['changed_as_expected']} differ as expected, "
              f"{counts['added_as_expected']} added as expected, {counts['removed_as_expected']} removed as expected" + suffix)
    return 1 if result["problems"] else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

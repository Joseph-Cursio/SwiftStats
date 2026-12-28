#!/usr/bin/env python3
"""Write blind holdout sheets for a labelled repository's fix patterns.

The patterns in Tests/Fixtures/FixLabels/<name>.swiftstats.yml were written
while reading the 30 labels in <name>.json, so those labels measure nothing
any more. This draws the commits the owner hasn't labelled from the label
window (<name>.window.json, written by fix-window.py), and writes them to
Tests/Fixtures/FixLabels/<name>.holdout.json with empty labels, for the
owner to label. No git runs: everything comes from the fixtures.

The holdout is unlabelled by the owner, not unseen by the patterns'
authors: they read many of these commits' messages (for
SwiftProjectLintRules, every uncounted body in the window) and judged them
by eye. The owner's labels replace those judgements, from someone who
didn't write the patterns; but the commits aren't ones the patterns were
never fitted near. Only commits after the window are that.

Every window commit not in <name>.json is classified under the config file's
`history:` lists, as SwiftStats' CommitClassifier classifies it: a commit
counts as a fix when its subject matches `fix_patterns` or its body matches
`fix_body_patterns`, unless its subject matches `fix_exclude_patterns` or
its body matches `fix_body_exclude_patterns`, and it isn't a sweep (more
than `bulk_files` Swift files, the fixture's swiftFiles standing in for the
scan's count, or a commit in `ignore_revs`). A list the file leaves out is
the default list. The windows don't say which merge brought a commit in, so
`fix_branch_patterns` is read and not applied. Two strata are drawn, in window order:

- counted: every counted commit;
- uncounted: every one of the others, or, for a repository in
  UNCOUNTED_SAMPLE, every step-th from an offset, the step being the stratum
  size over the target, rounded half up, and the offset 1 plus the SHA-256
  of the seed and "\\noffset", read as a number, modulo the step less 1:
  never 0, where label-sample.py's every-n-th sample started. (That
  sample's commits are in <name>.json, so they are out of both strata
  anyway.)

The sheet lists both strata together, shuffled reproducibly (by the SHA-256
of the seed, a line feed and the commit hash), with no sign of which stratum
a commit came from. The first SECOND_LABELLER commits in that order are
flagged secondLabeller, and listed again, in the same order, in
<name>.holdout-second.json for a second labeller. That sheet holds no first
labels and the first holds no second ones, so neither labeller sees the
other's. Both sheets record the config file's SHA-256 and the fix
definition the labels follow (the owner's words of 2026-12-08, with a
capital starting them); the first also records each stratum's size and how
it was drawn.

Python's re stands in for ICU's NSRegularExpression: subject lists compile
with re.IGNORECASE and body lists with re.IGNORECASE | re.MULTILINE, as the
classifier's .caseInsensitive and .anchorsMatchLines. The two engines agree
on ordinary patterns but differ in corners: ICU ends a line at \\r, U+0085,
U+2028 and U+2029 as well as \\n, reads \\Z differently, doesn't match ^
after a final line break, counts combining marks but fewer non-ASCII digits
as \\w, counts fewer controls as \\s, and can match case-insensitively
differently outside ASCII. This script refuses a window text holding any of
those line ends, but nothing else on that ground. Instead LabelFixtureTests
reclassifies every window commit with the real CommitClassifier and
requires each stratum to be exactly what it derives, so a sheet passes the
tests only if the two engines agree on the whole window. The config reader
handles the subset of YAML the fixtures use (block lists of single-quoted
patterns) and refuses anything else.

Run it again with an unchanged config and fixtures and it writes the same
sheets, keeping any labels already filled in. Before writing either, it
refuses to overwrite a sheet holding labels drawn under another config file
or seed, or labels for a commit the new draw doesn't list in that sheet (a
changed window or earlier labels shift the strata). Usage:

    Scripts/fix-holdout.py <name>

for example `Scripts/fix-holdout.py SwiftInferProperties`.
"""

import hashlib
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIX_LABELS = os.path.join(ROOT, "Tests", "Fixtures", "FixLabels")
# The commits flagged for a second labeller per sheet.
SECOND_LABELLER = 20
# The repositories whose uncounted stratum is sampled, with about how many
# commits to draw; any other repository's is listed whole.
UNCOUNTED_SAMPLE = {"SwiftInferProperties": 80}
# Seeds the shuffle and the sample's offset.
SEED = "{name} fix holdout 2026-12-08"
# HistoryOptions' defaults, for a list or value the config leaves out.
DEFAULTS = {
    "fix_patterns": [r"^(fix|fixes|fixed)\b", r"^hotfix\b"],
    "fix_exclude_patterns": [r"(?<![^\W_])(swiftlint|lint|violations?|warnings?)(?![^\W_])",
                             r"^(style|chore|revert)(\(.*\))?!?:", r'^revert "'],
    "fix_body_patterns": [r"^fix(es|ed)?:? \S*(#|/issues/)\d+"],
    "fix_branch_patterns": [],
    "fix_body_exclude_patterns": [],
    "ignore_revs": [],
    "bulk_files": 30,
}
LIST_KEYS = {"fix_patterns", "fix_exclude_patterns", "fix_body_patterns", "fix_body_exclude_patterns",
             "fix_branch_patterns", "ignore_revs"}
# Line ends ICU's ^ and $ honour that Python's don't.
FOREIGN_LINE_ENDS = re.compile("[\r\x85\u2028\u2029]")
FIX_DEFINITION = (
    "A fix corrects wrong behaviour, output, build or findings. BOTH of these count as fixes: "
    "(a) a commit correcting tool output text that was false (\"Stop claiming the kit verifies…\"); "
    "(b) a commit mixing a refactor with a fix. Excluded: new rules/features, refactors, performance "
    "work, measurement, docs-only text, lint cleanups."
)
LABELLING = (
    "Label every commit \"fix\" or \"not-fix\" under fixDefinition, from its whole message and diff "
    "(git show <commit> in the repository), and use note for anything doubtful. The order is shuffled "
    "and nothing here says whether the patterns count a commit; don't run them before labelling. "
)
FROZEN = (
    " The patterns were frozen when this sheet was drawn: configSHA256 is the config file's, and the "
    "tests fail if the file changes, since a changed pattern needs a fresh holdout."
)
INSTRUCTIONS = LABELLING + (
    "The commits with secondLabeller true are listed again in {second} for a second person, who "
    "labels them there; don't read that sheet's labels while labelling this one." + FROZEN
)
SECOND_INSTRUCTIONS = LABELLING + (
    "These commits are also in {first}, which the owner labels: label them here without reading "
    "that sheet's labels, so the two measure how far labellers agree." + FROZEN
)


def load(name, suffix):
    with open(os.path.join(FIX_LABELS, f"{name}{suffix}"), encoding="utf-8") as handle:
        return json.load(handle)


def single_quoted(text, where):
    """The value of a single-quoted YAML scalar starting `text`, which may
    be followed only by a comment."""
    value, index = [], 1
    while index < len(text):
        if text[index] == "'":
            if text[index + 1:index + 2] == "'":
                value.append("'")
                index += 2
                continue
            rest = text[index + 1:].strip()
            if rest and not rest.startswith("#"):
                sys.exit(f"{where}: unexpected text after a quoted scalar")
            return "".join(value)
        value.append(text[index])
        index += 1
    sys.exit(f"{where}: unterminated single-quoted scalar")


def scalar(text, where):
    """A plain scalar without its comment, or a single-quoted one."""
    if text.startswith("'"):
        return single_quoted(text, where)
    if text[:1] in set("\"[]{}|>&*!%@`"):
        sys.exit(f"{where}: this reader takes only plain and single-quoted scalars; extend it")
    return re.sub(r"\s+#.*$", "", text).strip()


def history_options(path):
    """The `history:` keys that decide what counts as a fix, read from a
    config file written in the subset of YAML the fixtures use."""
    options, key, child_indent, in_history = {}, None, None, False
    with open(path, encoding="utf-8") as handle:
        lines = handle.read().splitlines()
    for number, line in enumerate(lines, 1):
        where = f"{os.path.basename(path)}:{number}"
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        indent = len(line) - len(line.lstrip(" "))
        if indent == 0:
            in_history, key = stripped == "history:", None
            if stripped.startswith("history") and not in_history:
                sys.exit(f"{where}: expected `history:` alone on its line")
            continue
        if not in_history:
            continue
        child_indent = indent if child_indent is None else child_indent
        if stripped.startswith("- "):
            if key is None:
                sys.exit(f"{where}: a list item outside a list this reader knows")
            options[key].append(scalar(stripped[2:].strip(), where))
            if key != "ignore_revs" and not stripped[2:].strip().startswith("'"):
                sys.exit(f"{where}: quote patterns with single quotes")
        elif indent == child_indent:
            name, colon, value = stripped.partition(":")
            if not colon:
                sys.exit(f"{where}: expected `key:`")
            value = value.strip()
            key = None
            if name in LIST_KEYS:
                if value in ("", "[]"):
                    options[name] = []
                    key = name if value == "" else None
                else:
                    sys.exit(f"{where}: write `{name}` as a block list")
            elif name == "bulk_files":
                options[name] = int(scalar(value, where))
        elif key is not None:
            sys.exit(f"{where}: unexpected nesting under `{key}`")
    return {name: options.get(name, default) for name, default in DEFAULTS.items()}


class Classifier:
    """CommitClassifier's fix rule, in Python's re."""

    def __init__(self, options):
        def compiled(name, flags):
            return [re.compile(pattern, flags) for pattern in options[name]]
        self.fix = compiled("fix_patterns", re.IGNORECASE)
        self.exclude = compiled("fix_exclude_patterns", re.IGNORECASE)
        self.body = compiled("fix_body_patterns", re.IGNORECASE | re.MULTILINE)
        self.body_exclude = compiled("fix_body_exclude_patterns", re.IGNORECASE | re.MULTILINE)
        self.ignored = [revision.lower() for revision in options["ignore_revs"]]
        self.bulk_files = options["bulk_files"]

    def counts(self, commit):
        subject, body = commit["subject"], commit["body"]
        if FOREIGN_LINE_ENDS.search(subject + body):
            sys.exit(f"{commit['commit']}: a line end ICU and Python read differently")
        matched = any(p.search(subject) for p in self.fix) or any(p.search(body) for p in self.body)
        excluded = any(p.search(subject) for p in self.exclude) or any(p.search(body) for p in self.body_exclude)
        sweep = commit["swiftFiles"] > self.bulk_files or any(
            commit["commit"].lower().startswith(revision) for revision in self.ignored)
        return matched and not excluded and not sweep


def digest(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def strata(name, window, labelled, classifier, seed):
    """The two strata, each as (description, chosen commits)."""
    pool = [commit for commit in window["commits"] if commit["commit"] not in labelled]
    counted = [commit for commit in pool if classifier.counts(commit)]
    uncounted = [commit for commit in pool if not classifier.counts(commit)]
    target = UNCOUNTED_SAMPLE.get(name)
    step = max(1, (len(uncounted) + target // 2) // target) if target else 1
    offset = 1 + int(digest(f"{seed}\noffset"), 16) % (step - 1) if step > 1 else 0
    unlabelled = f"window commit not in {name}.json"
    return [
        ({"name": "counted", "size": len(counted), "listed": len(counted), "step": 1, "offset": 0,
          "rule": f"every {unlabelled} that the config counts as a fix"}, counted),
        ({"name": "uncounted", "size": len(uncounted), "listed": len(uncounted[offset::step]),
          "step": step, "offset": offset,
          "rule": f"every {unlabelled} that the config doesn't count, in window order: the step-th "
                  "of them from the one at index offset"}, uncounted[offset::step]),
    ]


def kept_labels(path, config_hash, seed, listed):
    """The labels already in the sheet at `path`, by commit; exits when they
    were drawn under another config file or seed, or when a commit holding
    one isn't in `listed`, the commits the new draw puts in that sheet."""
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as handle:
        sheet = json.load(handle)
    fields = ("label", "note")
    kept = {item["commit"]: {field: item.get(field) for field in fields} for item in sheet["commits"]
            if any(item.get(field) for field in fields)}
    where = os.path.relpath(path, ROOT)
    if kept and (sheet.get("configSHA256"), sheet.get("seed")) != (config_hash, seed):
        sys.exit(f"{where} holds labels drawn under another config file or seed; "
                 "move it aside first (its labels are the record of that holdout)")
    dropped = sorted(set(kept) - set(listed))
    if dropped:
        sys.exit(f"{where} holds labels for {len(dropped)} commit{'s' if len(dropped) > 1 else ''} this draw doesn't list there "
                 f"(the window or the earlier labels changed), {', '.join(dropped[:3])} among them; "
                 "move it aside first (its labels are the record of that holdout)")
    return kept


def write(path, document):
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(document, handle, indent=2, sort_keys=True)
        handle.write("\n")


def labelled_item(commit, old):
    return {"commit": commit["commit"], "subject": commit["subject"], "label": old.get("label"),
            "note": old.get("note") or ""}


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    name = sys.argv[1]
    window, labels = load(name, ".window.json"), load(name, ".json")
    config = os.path.join(FIX_LABELS, f"{name}.swiftstats.yml")
    with open(config, "rb") as handle:
        config_hash = hashlib.sha256(handle.read()).hexdigest()
    seed = SEED.format(name=name)
    labelled = {commit["commit"] for commit in labels["commits"]}
    drawn = strata(name, window, labelled, Classifier(history_options(config)), seed)
    chosen = sorted((commit for _, commits in drawn for commit in commits),
                    key=lambda commit: digest(f"{seed}\n{commit['commit']}"))
    second_chosen = chosen[:SECOND_LABELLER]
    first_name, second_name = f"{name}.holdout.json", f"{name}.holdout-second.json"
    first_path, second_path = os.path.join(FIX_LABELS, first_name), os.path.join(FIX_LABELS, second_name)
    kept = kept_labels(first_path, config_hash, seed, [commit["commit"] for commit in chosen])
    second_kept = kept_labels(second_path, config_hash, seed, [commit["commit"] for commit in second_chosen])
    common = {"repo": labels["repo"], "packagePath": window["packagePath"], "commit": window["commit"],
              "config": os.path.basename(config), "configSHA256": config_hash, "seed": seed,
              "fixDefinition": FIX_DEFINITION}
    commits = [dict(labelled_item(commit, kept.get(commit["commit"], {})), secondLabeller=position < SECOND_LABELLER)
               for position, commit in enumerate(chosen)]
    write(first_path, dict(
        common, windowStart=window["windowStart"], windowCommits=len(window["commits"]),
        labelledBefore=len(labelled), secondSheet=second_name,
        instructions=INSTRUCTIONS.format(second=second_name),
        strata=[stratum for stratum, _ in drawn], commits=commits))
    write(second_path, dict(
        common, firstSheet=first_name, instructions=SECOND_INSTRUCTIONS.format(first=first_name),
        commits=[labelled_item(commit, second_kept.get(commit["commit"], {})) for commit in second_chosen]))
    sizes = ", ".join(f"{s['name']} {s['listed']} of {s['size']}" for s, _ in drawn)
    print(f"wrote {os.path.relpath(first_path, ROOT)}: {len(commits)} commits ({sizes}), "
          f"and {os.path.relpath(second_path, ROOT)}: {len(second_chosen)}")


if __name__ == "__main__":
    main()

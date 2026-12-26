#!/usr/bin/env python3

"""Prints the xcodebuild arguments that select the tests of one CI machine, one per line.

Usage: scripts/ci-test-selection.py <machine> <machine count>

Each UI test suite goes to the machine with the fewest UI tests so far, the largest suite first.
Machine 1 skips the suites of the other machines instead of naming its own, so it also runs
CoreTests, AppTests, and any UI test suite this script does not find.
"""

import re
import sys
from pathlib import Path


def suites():
    counts = {}
    for file in sorted(Path(__file__).resolve().parent.parent.glob("UITests/**/*.swift")):
        suite = None
        for line in file.read_text().splitlines():
            if match := re.search(r"\bclass (\w+): SolvrUITestCase\b", line):
                suite = match[1]
                counts[suite] = 0
            elif suite and re.match(r"\s*func test", line):
                counts[suite] += 1
    return counts


def split(counts, machines):
    selection = [[] for _ in range(machines)]
    load = [0] * machines
    for suite in sorted(counts, key=lambda suite: (-counts[suite], suite)):
        target = load.index(min(load))
        selection[target].append(suite)
        load[target] += counts[suite]
    return selection


def main():
    try:
        machine, machines = (int(argument) for argument in sys.argv[1:])
    except ValueError:
        sys.exit(f"usage: {sys.argv[0]} <machine> <machine count>")
    if not 1 <= machine <= machines:
        sys.exit(f"machine {machine} is not between 1 and {machines}")
    first, *others = split(suites(), machines)
    if machine == 1:
        arguments = [f"-skip-testing:UITests/{suite}" for selection in others for suite in selection]
    else:
        arguments = [f"-only-testing:UITests/{suite}" for suite in others[machine - 2]]
    # With no arguments, xcodebuild runs every test.
    if not arguments and machines > 1:
        sys.exit(f"machine {machine} of {machines} has no UI test suite")
    print("\n".join(arguments))


main()

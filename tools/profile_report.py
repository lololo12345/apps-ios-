#!/usr/bin/env python3
"""Reads the samples that `profile.yml` takes with Instruments and says where the main thread of the app spends its time.

    python3 -I tools/profile_report.py <App> <folder with *.xml.gz> [stretches=12] [frames=22] [scene…]

For each scene: how busy the main thread is, its longest stretches without a pause (at 120 Hz a frame lasts 8,3 ms: a longer one
in the middle of a transition is a frame lost) with what it was doing, and the functions that add up the most time.
What XCUITest does inside the app to find its buttons (accessibility) is taken out: nobody pays for it on a real iPhone.
"""
import collections
import gzip
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

# Frames that only exist because a test is looking for buttons.
TEST_FRAMES = ("AXRuntime", "XCTAutomationSupport", "XCTestCore", "UIAccessibility", "AccessibilityUIKit", "AXCoreUtilities",
               "AccessibilitySupport", "libAccessibility.dylib", "libAXSpeechManager.dylib")
TEST_WORDS = ("_AXXMIG", "accessibilityHierarchy", "AXSnapshot", "_axSnapshot", "XCTElement", "XCAX")
GAP = 2_000_000          # ns: a pause shorter than this does not end a stretch
FRAME = 8_333_333        # ns


class Reader:
    """Every value in the export appears whole once, with an id, and later only as a reference to it."""

    def __init__(self):
        self.known = {}

    def frame(self, node):
        ref = node.get("ref")
        if ref:
            return self.known.get(("f", ref), ("?", "?"))
        binary = node.find("binary")
        name = "?"
        if binary is not None:
            if binary.get("ref"):
                name = self.known.get(("b", binary.get("ref")), "?")
            else:
                name = binary.get("name", "?")
                self.known[("b", binary.get("id"))] = name
        made = (node.get("name", "?"), name)
        self.known[("f", node.get("id"))] = made
        return made

    def stack(self, row):
        """Leaf first."""
        for node in row:
            if node.tag not in ("tagged-backtrace", "backtrace"):
                continue
            if node.get("ref"):
                return self.known.get((node.tag, node.get("ref")), ())
            inner = node if node.tag == "backtrace" else node.find("backtrace")
            if inner is None:
                frames = tuple(self.frame(f) for f in node.iter("frame"))
            elif inner.get("ref"):
                frames = self.known.get(("backtrace", inner.get("ref")), ())
            else:
                frames = tuple(self.frame(f) for f in inner.iter("frame"))
                self.known[("backtrace", inner.get("id"))] = frames
            self.known[(node.tag, node.get("id"))] = frames
            return frames
        return ()

    def value(self, row, tag, attribute=None):
        node = row.find(tag)
        if node is None:
            return None
        if node.get("ref"):
            return self.known.get((tag, node.get("ref")))
        made = node.get(attribute) if attribute else node.text
        self.known[(tag, node.get("id"))] = made
        return made


def samples(path):
    """(ns, thread, stack) of each sample."""
    reader = Reader()
    opener = gzip.open if path.suffix == ".gz" else open
    with opener(path, "rb") as file:
        for _, node in ET.iterparse(file, events=("end",)):
            if node.tag != "row":
                continue
            when = reader.value(node, "sample-time")
            thread = reader.value(node, "thread", "fmt")
            weight = reader.value(node, "weight")
            stack = reader.stack(node)
            if when and thread:
                yield int(when), thread, int(weight or 1_000_000), stack
            node.clear()


def is_test(stack):
    return any(binary in TEST_FRAMES or any(word in name for word in TEST_WORDS) for name, binary in stack)


def short(name, limit=118):
    """Swift names without the noise of their generic arguments."""
    before = None
    while before != name:
        before, name = name, re.sub(r"<[^<>]*>", "", name)
    name = name.replace("closure #", "c#").replace("partial apply for ", "").replace("specialized ", "").replace("protocol witness for ", "")
    name = re.sub(r" in conformance .*", "", name)
    return name[:limit]


def report(app, path, stretches, frames):
    main, other = [], collections.Counter()
    first = last = None
    for when, thread, weight, stack in samples(path):
        first = when if first is None else first
        last = when
        if thread.startswith("Main Thread"):
            main.append((when, weight, stack))
        else:
            other[thread.split(" 0x")[0]] += weight
    print(f"\n━━ {path.name.split('.')[0]}")
    if not main:
        print("   sin muestras del hilo principal")
        return
    span = (last - first) / 1e9
    mine = [(w, g, s) for w, g, s in main if not is_test(s)]
    test = sum(g for _, g, s in main if is_test(s)) / 1e6
    total = sum(g for _, g, _ in mine) / 1e6
    print(f"   {span:.0f} s · hilo principal {total:.0f} ms ({total / span / 10:.1f} %) · quitado del test {test:.0f} ms · otros hilos {sum(other.values()) / 1e6:.0f} ms")

    # Stretches without a pause. One sample of the test in the middle ends it too.
    runs, current = [], []
    for when, weight, stack in main:
        if is_test(stack):
            if current: runs.append(current)
            current = []
            continue
        if current and when - current[-1][0] > weight + GAP:
            runs.append(current)
            current = []
        current.append((when, weight, stack))
    if current: runs.append(current)
    lengths = sorted((sum(g for _, g, _ in run) for run in runs), reverse=True)
    over = [n for n in lengths if n > FRAME]
    lost = sum(int(n // FRAME) for n in over)
    print(f"   tirones: {len(over)} tramos de más de 8,3 ms ({lost} fotogramas a 120 Hz); los más largos: " +
          ", ".join(f"{n / 1e6:.0f}" for n in lengths[:14]) + " ms")
    for run in sorted(runs, key=lambda r: -sum(g for _, g, _ in r))[:stretches]:
        length = sum(g for _, g, _ in run)
        if length < FRAME: break
        inclusive = collections.Counter()
        for _, weight, stack in run:
            for key in {(name, binary) for name, binary in stack}: inclusive[key] += weight
        ours = [f"{short(n, 70)} {v / 1e6:.0f}" for (n, b), v in inclusive.most_common(400) if b == app and n not in ("main", "?") and "$main" not in n][:5]
        others = [f"{short(n, 56)} {v / 1e6:.0f}" for (n, b), v in inclusive.most_common(900)
                  if b != app and v < length * 0.85 and v > length * 0.12 and not n.startswith("0x")][:7]
        print(f"   · {(run[0][0] - first) / 1e9:6.2f} s  {length / 1e6:4.0f} ms  {' | '.join(ours) or '—'}")
        print(f"       {' | '.join(others)}")

    inclusive, own, binaries = collections.Counter(), collections.Counter(), collections.Counter()
    for _, weight, stack in mine:
        if stack:
            own[stack[0]] += weight
            binaries[stack[0][1]] += weight
        for key in set(stack): inclusive[key] += weight
    print("   de la app (con todo lo que llama):")
    count = 0
    for (name, binary), weight in inclusive.most_common():
        if binary != app or name in ("main", "?") or "$main" in name: continue
        print(f"     {weight / 1e6:6.0f} ms  {short(name)}")
        count += 1
        if count >= frames: break
    print("   por biblioteca: " + ", ".join(f"{name} {weight / 1e6:.0f}" for name, weight in binaries.most_common(10)))
    print("   lo que más tiempo tiene por sí mismo:")
    for (name, binary), weight in own.most_common(frames // 2):
        print(f"     {weight / 1e6:6.0f} ms  {short(name)}  [{binary}]")


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    app, folder = sys.argv[1], pathlib.Path(sys.argv[2])
    stretches = int(sys.argv[3]) if len(sys.argv) > 3 else 12
    frames = int(sys.argv[4]) if len(sys.argv) > 4 else 22
    scenes = sys.argv[5:]
    files = sorted(p for p in folder.rglob("*.xml*") if ".toc." not in p.name)
    for path in files:
        if not scenes or path.name.split(".")[0] in scenes:
            try:
                report(app, path, stretches, frames)
            except ET.ParseError as error:
                print(f"\n━━ {path.name}: no se puede leer ({error})")
    return 0


if __name__ == "__main__":
    sys.exit(main())

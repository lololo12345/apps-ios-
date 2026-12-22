#!/usr/bin/env python3
"""En qué se va cada pasada larga del hilo principal, toque a toque, con las pilas que ha apuntado el medidor.

    python3 -I tools/profile/pass_report.py <carpeta> <escena> [toque] [--desde MS] [--filas N] [--rama TEXTO] [--menos MS]

  toque     expresión regular con los nombres de lo que se toca (sin ella, todos)
  --desde   solo las pasadas de más de estos milisegundos (60)
  --filas   cuántas funciones de cada lista (30)
  --rama    en vez de las listas, el árbol de llamadas por debajo de la primera función que contenga ese texto (el principio: «»)
  --menos   en el árbol, lo que no llega a estos milisegundos no sale (4)

Las pilas son una por milisegundo, a partir de los doce primeros de cada pasada. «Con lo de dentro» cuenta cada función una vez por pila, y
«ella sola», solo cuando era la que estaba en marcha. «Vistas» son los trozos de la app: qué parte del código nuestro lo ha pedido.
"""
import argparse
import bisect
import collections
import gzip
import importlib.util
import os
import re
import sys

spec = importlib.util.spec_from_file_location("meter_report", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "meter_report.py"))
meter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(meter)


def stacks(folder, scene):
    """Las funciones y [(hora, [número de función, de dentro afuera])]."""
    names, seen = [], []
    with gzip.open(os.path.join(folder, f"{scene}.pilas.txt.gz"), "rt") as file:
        for line in file:
            kind, _, rest = line.rstrip("\n").partition(" ")
            if kind == "N":
                names.append(rest.partition(" ")[2])
            elif kind == "S":
                moment, *frames = rest.split()
                seen.append((float(moment), [int(f) for f in frames]))
    seen.sort(key=lambda s: s[0])
    return names, seen


def short(name, size=150):
    name = re.sub(r"partial apply for |specialized |protocol witness for |merged ", "", name)
    return name if len(name) <= size else name[: size - 1] + "…"


NOISE = re.compile(r"^(thunk for|\?\?|0x|<deduplicated_symbol>|closure #\d+ in static Update|AG::|AGGraph|swift_|objc_|_?dispatch_)")


def tree(samples, names, root, least, most_depth=60):
    """El árbol de llamadas, sin los pasos que no reparten nada."""
    def paths():
        for _, frames in samples:
            path = [names[f] for f in reversed(frames)]
            if root:
                start = next((i for i, n in enumerate(path) if root in n), None)
                if start is None:
                    continue
                path = path[start:]
            yield path

    def walk(rows, depth):
        groups = collections.defaultdict(list)
        for path in rows:
            if path:
                groups[path[0]].append(path[1:])
        for name, inside in sorted(groups.items(), key=lambda g: -len(g[1])):
            if len(inside) < least:
                continue
            # Un solo camino por debajo: se baja sin escribirlo, salvo que sea algo de la app.
            shown = name
            while True:
                below = collections.Counter(p[0] for p in inside if p)
                if len(below) == 1 and below.most_common(1)[0][1] == len(inside) and ("[Ronda]" not in shown or NOISE.match(shown)):
                    shown = below.most_common(1)[0][0]
                    inside = [p[1:] for p in inside]
                else:
                    break
            alone = sum(1 for p in inside if not p)
            print(f"{'  ' * depth}{len(inside):5}{f' (sola {alone})' if alone >= least else ''}  {short(shown)}")
            if depth < most_depth:
                walk(inside, depth + 1)

    walk(list(paths()), 0)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("folder")
    parser.add_argument("scene")
    parser.add_argument("touch", nargs="?", default="")
    parser.add_argument("--desde", type=float, default=60)
    parser.add_argument("--filas", type=int, default=30)
    parser.add_argument("--rama")
    parser.add_argument("--menos", type=int, default=4)
    parser.add_argument("--app", default="Ronda")
    options = parser.parse_args()
    passes, touches, _, starts, marks, _ = meter.read(options.folder, options.scene)
    names, seen = stacks(options.folder, options.scene)
    times = [s[0] for s in seen]
    spans = [(down, end, name) for down, _, end, name in meter.actions(touches, marks)]
    spans += [(start - 1, start + 4, "arranque") for start in starts]
    for down, end, name in sorted(spans):
        if options.touch and not re.search(options.touch, name):
            continue
        for start, wall, work, drawing in passes:
            if not down <= start <= end or wall < options.desde:
                continue
            samples = seen[bisect.bisect_left(times, start):bisect.bisect_right(times, start + wall / 1000)]
            print(f"\n=== {name} +{(start - down) * 1000:.0f} ms: {wall:.0f} ms, {work:.0f} de procesador, {drawing:.0f} dibujando; {len(samples)} pilas")
            if not samples:
                continue
            if options.rama is not None:
                tree(samples, names, options.rama, options.menos)
                continue
            whole, alone, ours = collections.Counter(), collections.Counter(), collections.Counter()
            for _, frames in samples:
                alone[frames[0]] += 1
                for frame in set(frames):
                    whole[frame] += 1
                mine = next((f for f in frames if f"[{options.app}]" in names[f]), None)
                if mine is not None:
                    ours[mine] += 1
            print("  con lo de dentro:")
            for frame, count in [w for w in whole.most_common(400) if not NOISE.match(names[w[0]])][: options.filas]:
                print(f"  {count:6}  {short(names[frame])}")
            print("  ella sola:")
            for frame, count in alone.most_common(options.filas // 2):
                print(f"  {count:6}  {short(names[frame])}")
            print("  vistas (la más de dentro):")
            for frame, count in ours.most_common(options.filas // 2):
                print(f"  {count:6}  {short(names[frame])}")


if __name__ == "__main__":
    main()

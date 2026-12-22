#!/usr/bin/env python3
"""Resume lo que apunta el medidor (`tools/profile/meter.m`), toque a toque: cuánto tiene parada a la pantalla cada acción y qué
capas se dibujan de nuevo por su culpa.

    python3 -I tools/meter_report.py <carpeta> [filas] [capas]

En la carpeta hay, por cada escena, `<escena>.medidor.txt` (la app) y `<escena>.marcas.txt` (qué se iba a tocar y cuándo).

De cada acción se mira desde que el dedo toca hasta que el recorrido busca lo siguiente o, como mucho, 1,5 s después de soltarlo:
  peor      la pasada más larga del hilo principal, en ms: mientras dura no puede salir un fotograma nuevo
  perdidos  fotogramas a 120 Hz que no llegan a tiempo por pasadas así de largas
  trabajo   lo que suman todas las pasadas, en ms de procesador
  capas     cuántas se dibujan de nuevo, y en cuántos ms
La primera vez de una acción va aparte de las demás: es la que tiene que crear cosas.
Al final, qué cambios llegaron a una pantalla entera (el tinte, un rasgo de iOS): obligan a dibujarla toda.
"""
import bisect
import collections
import glob
import os
import statistics
import sys

FRAME = 1000 / 120
AFTER = 1.5


def read(folder: str, scene: str):
    passes, touches, drawn, starts, told = [], [], [], [], []
    with open(os.path.join(folder, f"{scene}.medidor.txt"), encoding="utf-8", errors="replace") as file:
        for line in file:
            part = line.split()
            try:
                if part[0] == "P" and len(part) == 5:
                    passes.append(tuple(map(float, part[1:5])))
                elif part[0] == "T" and len(part) == 5:
                    touches.append((float(part[1]), part[2], float(part[3]), float(part[4])))
                elif part[0] == "D" and len(part) == 9:
                    drawn.append((float(part[1]), float(part[2]), *map(float, part[3:7]), part[7], part[8]))
                elif part[0] == "A":
                    starts.append(float(part[1]))
                elif part[0] == "H" and len(part) == 4:
                    told.append((float(part[1]), part[2], part[3]))
            except (ValueError, IndexError):
                continue
    marks = []
    path = os.path.join(folder, f"{scene}.marcas.txt")
    if os.path.exists(path):
        with open(path, encoding="utf-8", errors="replace") as file:
            for line in file:
                moment, _, name = line.strip().partition(" ")
                try:
                    marks.append((float(moment), name))
                except ValueError:
                    continue
    for each in (passes, touches, drawn, marks, told):
        each.sort()
    return passes, touches, drawn, starts, marks, told


def actions(touches, marks):
    """Cada dedo que baja, con el nombre de lo que se iba a tocar, y hasta cuándo dura lo que provoca."""
    downs = [t for t in touches if t[1] == "B"]
    ups = [t[0] for t in touches if t[1] == "E"]
    pending = [m for m in marks if m[1] != "."]
    over = [m[0] for m in marks if m[1] == "."]
    found = []
    for index, down in enumerate(downs):
        name = "(otro gesto)"
        # La última marca antes de este dedo, si no era ya de uno anterior.
        while pending and pending[0][0] <= down[0]:
            name = pending.pop(0)[1]
        k = bisect.bisect_left(ups, down[0])
        up = ups[k] if k < len(ups) else down[0]
        end = up + AFTER
        if index + 1 < len(downs):
            end = min(end, downs[index + 1][0])
        k = bisect.bisect_left(over, up)
        if k < len(over):
            end = min(end, over[k])
        found.append((down[0], up, end, name))
    return found


def number(value: float, digits: int = 1) -> str:
    return f"{value:.{digits}f}".replace(".", ",")


def main() -> int:
    folder = sys.argv[1] if len(sys.argv) > 1 else "."
    rows = int(sys.argv[2]) if len(sys.argv) > 2 else 60
    layers = int(sys.argv[3]) if len(sys.argv) > 3 else 30
    scenes = sorted(os.path.basename(p)[: -len(".medidor.txt")] for p in glob.glob(os.path.join(folder, "*.medidor.txt")))
    if not scenes:
        print("No hay nada medido.")
        return 1
    table = collections.defaultdict(list)
    who = collections.defaultdict(lambda: [0, 0.0, collections.Counter(), collections.Counter()])
    longest = []
    changes = collections.defaultdict(collections.Counter)
    for scene in scenes:
        passes, touches, drawn, starts, marks, told = read(folder, scene)
        begin = [p[0] for p in passes]
        when = [d[0] for d in drawn]
        busy = 0.0
        for down, up, end, name in actions(touches, marks):
            mine = passes[bisect.bisect_left(begin, down - 0.001):bisect.bisect_right(begin, end)]
            mine_drawn = drawn[bisect.bisect_left(when, down):bisect.bisect_right(when, end)]
            worst = max((p[1] for p in mine), default=0)
            lost = sum(int(p[1] // FRAME) for p in mine)
            work = sum(p[2] for p in mine)
            busy += sum(p[1] for p in mine)
            table[name].append((worst, lost, work, len(mine_drawn), sum(d[1] for d in mine_drawn)))
            for p in mine:
                if p[1] > FRAME:
                    longest.append((p[1], p[2], p[3], scene, name, (p[0] - down) * 1000))
            for moment, _, what in told:
                if down <= moment <= end:
                    changes[name][what] += 1
            for d in mine_drawn:
                entry = who[(d[6], d[7], round(d[2]), round(d[3]))]
                entry[0] += 1
                entry[1] += d[1]
                entry[2][name] += 1
                entry[3][(round(d[4] / 4) * 4, round(d[5] / 4) * 4)] += 1
        total = sum(p[1] for p in passes)
        length = passes[-1][0] - passes[0][0] if len(passes) > 1 else 0
        print(f"{scene}: {number(length, 0)} s, hilo principal ocupado {number(total / 1000)} s "
              f"({number(100 * total / 1000 / length if length else 0)} %), {len(touches) // 2} toques, {len(drawn)} capas dibujadas")
        for moment in starts:
            first = [p for p in passes if moment - 0.01 <= p[0] <= moment + 4]
            if first:
                print(f"  arranque: la pasada más larga {number(max(p[1] for p in first))} ms, "
                      f"en total {number(sum(p[1] for p in first))} ms los 4 primeros segundos")

    print(f"\n{'acción':34} {'veces':>5} | {'1ª: peor':>8} {'perdidos':>8} {'trabajo':>8} {'capas':>5} | "
          f"{'resto: peor':>11} {'perdidos':>8} {'trabajo':>8} {'capas':>5} {'ms':>6}")
    def weight(item):
        first, rest = item[1][0], item[1][1:] or item[1]
        return -statistics.median(r[1] for r in rest), -first[1]
    for name, seen in sorted(table.items(), key=weight)[:rows]:
        first, rest = seen[0], seen[1:]
        line = f"{name[:34]:34} {len(seen):5} | {number(first[0]):>8} {first[1]:>8} {number(first[2]):>8} {first[3]:>5} | "
        if rest:
            middle = [statistics.median(r[i] for r in rest) for i in range(5)]
            line += f"{number(middle[0]):>11} {number(middle[1], 0):>8} {number(middle[2]):>8} {number(middle[3], 0):>5} {number(middle[4]):>6}"
        print(line)

    print(f"\nLas pasadas más largas ({len(longest)} de más de {number(FRAME)} ms):")
    for wall, work, drawing, scene, name, after in sorted(longest, reverse=True)[:rows // 2]:
        print(f"  {number(wall):>7} ms ({number(work)} de procesador, {number(drawing)} dibujando)  {name}, {number(after, 0)} ms después de tocar  [{scene}]")

    print("\nLo que más se dibuja (clase, dueño, tamaño, dónde suele estar su centro):")
    for (layer, owner, width, height), (count, spent, names, places) in sorted(who.items(), key=lambda item: -item[1][0])[:layers]:
        place = places.most_common(1)[0][0]
        top = ", ".join(f"{n} ×{c}" for n, c in names.most_common(3))
        print(f"  {count:5} veces, {number(spent):>7} ms  {width}×{height} en ({place[0]}, {place[1]})  {layer.split('.')[-1][-40:]} / {owner[-40:]}  — {top}")

    if changes:
        print("\nCambios que llegan a una pantalla entera (cuántas veces, tras tocar qué):")
    for name, seen in sorted(changes.items(), key=lambda item: -sum(item[1].values())):
        for what, count in seen.most_common(6):
            print(f"  {count:5} × {name[:34]:34} {what[:200]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

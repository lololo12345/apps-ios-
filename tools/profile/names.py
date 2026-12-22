#!/usr/bin/env python3
"""Pone nombre a las pilas que deja el medidor (`meter.m`): `python3 -I tools/profile/names.py <carpeta> <proceso> <apuntes>`.

Una dirección de la memoria no dice nada fuera del Mac que la midió. La app, abierta otra vez con el medidor dentro (<proceso>), deja en
<apuntes> dónde está ahora cada biblioteca, y `atos` le pregunta a ella qué función hay en cada sitio. De cada `<escena>.medidor.txt.pilas`
sale un `<escena>.pilas.txt.gz`, con una línea «N <número> <nombre>» por función y una «S <hora> <número>…» por pila, de dentro afuera; el
original, que ocupa mucho más, se borra.
"""
import array
import bisect
import collections
import glob
import gzip
import os
import re
import struct
import subprocess
import sys


def libraries(path):
    """Las bibliotecas de cada proceso: {proceso: {dirección: ruta}}."""
    found = collections.defaultdict(dict)
    with open(path, errors="replace") as notes:
        for line in notes:
            if not line.startswith("I "):
                continue
            parts = line.rstrip("\n").split(" ", 3)
            if len(parts) == 4:
                found[int(parts[1])][int(parts[2], 16)] = parts[3]
    return found


def stacks(path):
    """(proceso, hora, direcciones) de cada pila, de dentro afuera."""
    data = array.array("Q")
    with open(path, "rb") as file:
        content = file.read()
    data.frombytes(content[: len(content) // 8 * 8])
    place, process = 0, None
    while place + 2 <= len(data):
        count = data[place + 1]
        if place + 2 + count > len(data):
            break
        if data[place] == 0 and count == 1:
            process = data[place + 2]
        else:
            yield process, struct.unpack("d", struct.pack("Q", data[place]))[0], data[place + 2 : place + 2 + count]
        place += 2 + count


class Places:
    """Cada sitio, como biblioteca y distancia a su principio: lo que no cambia de un proceso a otro."""

    def __init__(self, images):
        self.images = images
        self.starts = {process: sorted(each) for process, each in images.items()}
        self.known = {}

    def find(self, process, address):
        key = (process, address)
        if key not in self.known:
            starts = self.starts.get(process, [])
            index = bisect.bisect_right(starts, address) - 1
            self.known[key] = (self.images[process][starts[index]], address - starts[index]) if index >= 0 else ("", address)
        return self.known[key]


def ask(process, addresses):
    """Lo que dice `atos` de cada dirección."""
    if not addresses:
        return []
    with open("direcciones.txt", "w") as file:
        file.write("\n".join(hex(a) for a in addresses) + "\n")
    answer = subprocess.run(["sudo", "atos", "-p", str(process), "-f", "direcciones.txt"], capture_output=True, text=True, timeout=600)
    lines = answer.stdout.splitlines()
    if len(lines) != len(addresses):
        print(f"atos ha contestado {len(lines)} de {len(addresses)}: {answer.stderr[:300]}")
        return [""] * len(addresses)
    return lines


def tidy(line, path):
    """«specialized Cosa.hacer() (in SwiftUICore) + 12» → «specialized Cosa.hacer() [SwiftUICore]»."""
    library = os.path.basename(path)
    match = re.match(r"^(.*?)\s+\(in ([^)]+)\)(?:\s+\(([^)]+)\))?(?:\s+\+\s+\d+)?\s*$", line)
    if not match or match.group(1).startswith("0x"):
        return None
    where = f" ({match.group(3)})" if match.group(3) else ""
    return f"{match.group(1)} [{match.group(2) or library}]{where}"


def main():
    folder, process, notes = sys.argv[1], int(sys.argv[2]), sys.argv[3]
    now = libraries(notes).get(process, {})
    by_path = {path: start for start, path in now.items()}
    by_name = {os.path.basename(path): start for start, path in now.items()}
    scenes = {}
    wanted = {}
    for path in sorted(glob.glob(os.path.join(folder, "*.medidor.txt.pilas"))):
        places = Places(libraries(path[: -len(".pilas")]))
        scene = []
        for owner, time, frames in stacks(path):
            # De la segunda en adelante es adonde se vuelve: la llamada está justo antes.
            spots = [places.find(owner, address if i == 0 else address - 1) for i, address in enumerate(frames)]
            scene.append((time, spots))
            for spot in spots:
                wanted[spot] = None
        scenes[path] = scene
        print(f"{os.path.basename(path)}: {len(scene)} pilas")
    spots = list(wanted)
    starts = [by_path.get(path, by_name.get(os.path.basename(path))) for path, _ in spots]
    asked = [i for i, start in enumerate(starts) if start is not None]
    for i, line in zip(asked, ask(process, [starts[i] + spots[i][1] for i in asked])):
        wanted[spots[i]] = tidy(line, spots[i][0])
    unnamed = 0
    for (path, offset), name in wanted.items():
        if name is None:
            unnamed += 1
            wanted[(path, offset)] = f"{offset:#x} [{os.path.basename(path) or '?'}]"
    print(f"{len(wanted)} sitios, {unnamed} sin nombre")
    for path, scene in scenes.items():
        numbers = {}
        with gzip.open(path[: -len(".medidor.txt.pilas")] + ".pilas.txt.gz", "wt") as file:
            for time, spots in scene:
                line = []
                for spot in spots:
                    name = wanted[spot]
                    if name not in numbers:
                        numbers[name] = len(numbers)
                        file.write(f"N {numbers[name]} {name}\n")
                    line.append(str(numbers[name]))
                file.write(f"S {time:.4f} {' '.join(line)}\n")
        os.remove(path)


if __name__ == "__main__":
    main()

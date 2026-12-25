#!/usr/bin/env python3
"""Ronda's cards: count them, find those that tell the same thing in other words, try new ideas and swap one card for another.

    python3 tools/ronda_cards.py count
    python3 tools/ronda_cards.py ideas <file> [--model DIR]            the nearest cards to each new idea
    python3 tools/ronda_cards.py pairs [game…] [--new COMMIT] [--least 0.34] [--top 150] [--model DIR]
    python3 tools/ronda_cards.py swap <file.tsv> [--write]             deck⇥old card⇥new card, one per line
    python3 tools/ronda_cards.py marks                                 missing accents, signs without their pair, words said twice

The tests only see cards that are the same letter by letter. With thousands of them, what gets repeated is the idea, and there are two ways
to look for it, each of which sees what the other one misses:

  - By words: how much two cards share of the words that few others have (synonyms count as the same word). Needs nothing.
  - By meaning (`--model`): what each card says, as numbers, without what its whole game has in common. It needs numpy, onnxruntime and
    tokenizers, and a folder with `model.onnx` and `tokenizer.json` of «sentence-transformers/paraphrase-multilingual-mpnet-base-v2»
    (Hugging Face, 1.1 GB, in a virtual environment: not on the Mac of the CI). What it has read stays in the folder: 26,000 cards take five
    minutes the first time, and then only the new ones.

No number says that two cards are the same one: it only puts first the pairs to read. Of the 150 nearest of each game, about one in seven was
a true repeat in December 2026 (some 1,100 cards were written again); of the next 100, one in twenty.

A file of ideas has a line «## deck» and then one card per line; in Yo nunca, ¿Quién es más probable? and Jurado, without the words that all of
them begin with. The first number of each idea is how near the nearest card is: from 0.4 up by words, or 0.5 by meaning, it is nearly always
the same idea.
"""
import argparse
import collections
import math
import pathlib
import re
import subprocess
import sys
import unicodedata

ROOT = pathlib.Path(__file__).resolve().parent.parent
CONTENT = ROOT / "Ronda" / "Ronda" / "Content"

GAMES = {
    "never": ["neverSoft", "neverParty", "neverHot"],
    "mostLikely": ["mostLikelySoft", "mostLikelyParty", "mostLikelyHot"],
    "truth": ["truthSoft", "truthParty", "truthHot"],
    "dares": ["daresHot"],
} | {game: [f"{game}Normal", f"{game}Hot"] for game in
     "bomb wouldRather paranoia charades impostor forehead spectrum jury finger confessions".split()}
DECKS = [deck for decks in GAMES.values() for deck in decks]

# MARK: - The bank


def read_bank() -> dict[str, list[str]]:
    """Each deck with its cards. In the code, a deck is a sum of others and a list of its own."""
    parts = {}
    for path in CONTENT.glob("*.swift"):
        text = path.read_text(encoding="utf-8")
        for match in re.finditer(r"static let (\w+)(?:: \[String\])? = ([^\[\n]*)\[\n(.*?)\n    \]", text, re.S):
            cards = []
            for line in match[3].split("\n"):
                cards += re.findall(r'"((?:[^"\\]|\\.)*)"', line if line.strip().startswith('"') else line.split(" // ")[0])
            parts[match[1]] = (re.findall(r"\w+", match[2]), cards)

    def whole(name: str) -> list[str]:
        others, own = parts[name]
        return [card for other in others if other in parts for card in whole(other)] + own

    return {deck: whole(deck) for deck in DECKS}


def game_of(deck: str) -> str:
    return next(game for game, decks in GAMES.items() if deck in decks)


def changed_since(commit: str) -> set[str]:
    """The cards that were not there in that commit."""
    out = subprocess.run(["git", "diff", "-U0", commit, "--", str(CONTENT)], cwd=ROOT, check=True, capture_output=True, text=True).stdout
    lines = {sign: "\n".join(l[1:] for l in out.splitlines() if l.startswith(sign) and not l.startswith(sign * 3)) for sign in "+-"}
    came, went = (set(re.findall(r'"((?:[^"\\]|\\.)*)"', lines[sign])) for sign in "+-")
    return came - went


# MARK: - By words

STOP = set("""yo nunca he me ha han quien es mas probable que se el la los las un una unos unas de del a al en con por para y o si lo le les te
tu su sus mi mis tus nos os ya no ni como cual cuando donde este esta estos estas ese esa eso esto hay haya sea ser muy mesa alguien persona
vez alguna has haber cosas crees tres dos solo""".split())

SYNONYMS = """liado lio liar enrollado enrollar rollo ligue ligar ligado ligo ligon crush; casa piso apartamento hogar; movil telefono pantalla;
borracho borracha bebido beodo contento pedo; fiesta juerga marcha; amigo colega amiga amigos amigas; pareja novio novia marido mujer;
mensaje mensajes whatsapp chat texto; dormir dormido dormida durmio sueno siesta; coche carro auto taxi; discoteca club bar pub garito;
trabajo oficina curro reunion; jefe jefa; padres madre padre suegros suegra familia familiar; foto fotos selfie imagen; vecino vecina vecinos;
beso besos besar besado morreo; sexo hecho follar polvo acostado acostar cama; desnudo desnuda desnudar ropa quitar quitarse;
cita citas quedar quedado; ex exs; comida comer cena cenar comido cenado desayuno desayunar almuerzo; cantar cantado cancion canciones karaoke;
bailar bailado baile baila; llorar llorado lloro lagrimas; reir reido risa carcajada; mentir mentido mentira mentiras excusa excusas fingir
fingido; perder perdido perdio olvidar olvidado olvido; regalo regalar regalado; viaje viajar viajado vacaciones; playa mar piscina;
camarero barman barra; dinero pagar pagado cuenta; llegar llegado tarde retraso; chiste chistes broma bromas; secreto secretos contar contado
confesar; verguenza ridiculo; boda casarse casado matrimonio; despedida despedidas despedir; llave llaves cerradura; escapar escaparme escapado
huir huido irme ido; esconder escondido oculto ocultar; mirar mirado mirada ver visto; hablar hablado conversacion charla; grupo pandilla
cuadrilla; ducha banera bano; amor enamorar enamorado enamorarse"""


def stem(word: str) -> str:
    """The root of a word, near enough: «besarse», «besado» and «besos» are the same one."""
    if len(word) <= 4:
        return word
    return re.sub(r"(aciones|acion|ando|iendo|andome|andose|ados|adas|idos|idas|ado|ada|ido|ida|arme|arse|erse|irse|arte|ar|er|ir|os|as|es|o|a|e|s)$",
                  "", word)


SAME = {key: f"#{number}" for number, group in enumerate(SYNONYMS.split(";")) for word in group.split() for key in (word, stem(word))}


def words(card: str) -> frozenset[str]:
    """What a card is about: its words without those that say nothing, each as the root of all its synonyms."""
    plain = unicodedata.normalize("NFD", card.lower().replace("ñ", "ny")).encode("ascii", "ignore").decode()
    plain = [word.replace("ny", "n") if word.replace("ny", "n") in SAME else word for word in re.sub(r"[^a-z0-9]+", " ", plain).split()]
    return frozenset(SAME.get(word, SAME.get(stem(word), stem(word))) for word in plain if word not in STOP)


class ByWords:
    """The cards of a game, ready to say which ones share their telling words."""

    def __init__(self, cards: list[str]):
        self.cards = cards
        self.sets = [words(card) for card in cards]
        self.frequency = collections.Counter(word for one in self.sets for word in one)
        self.index = collections.defaultdict(list)
        for number, one in enumerate(self.sets):
            for word in one:
                self.index[word].append(number)

    def weight(self, group) -> float:
        return sum(math.log(1 + len(self.cards) / (1 + self.frequency[word])) for word in group)

    def near(self, one: frozenset[str], leaving: int = -1, least_shared: int = 1) -> list[tuple[float, int]]:
        """How much of their words (by weight) each card shares with these ones, the nearest first."""
        shared = collections.Counter(number for word in one if self.frequency[word] <= len(self.cards) / 10 for number in self.index[word])
        out = []
        for number in shared:
            if number == leaving or len(one & self.sets[number]) < least_shared:
                continue
            out.append((self.weight(one & self.sets[number]) / max(1e-9, self.weight(one | self.sets[number])), number))
        return sorted(out, reverse=True)


# MARK: - By meaning


def bare(game: str, card: str) -> str:
    """The card without the words that all of its game begin with: they would make them all look alike."""
    if game == "never":
        card = re.sub(r"^Yo nunca (he |me he |lo he |le he |les he |la he )?",
                      lambda m: {"me he ": "me ", "lo he ": "lo "}.get(m[1] or "", ""), card)
    elif game == "mostLikely":
        card = card.replace("¿Quién es más probable que ", "")
    elif game == "paranoia":
        card = re.sub(r" de la mesa( crees que)?", "", card)
    elif game == "dares":
        card = re.sub(r"^\{1\},? ", "", card).replace("{2}", "alguien").replace("{1}", "tú")
    elif game == "bomb":
        card = card.replace("Cosas que ", "", 1)
    elif game == "truth":
        card = card.replace(" de esta mesa", "")
    elif game == "finger":
        card = re.sub(r",? o bebe \d+\.$", ".", card)
    return card.replace("|", " o ").strip()


class Meaning:
    """What cards mean, as numbers: two that say the same thing point the same way."""

    def __init__(self, folder: str):
        import numpy
        import onnxruntime
        from tokenizers import Tokenizer
        self.np, self.folder = numpy, pathlib.Path(folder)
        self.tokenizer = Tokenizer.from_file(str(next(self.folder.glob("*tokenizer.json"))))
        self.tokenizer.enable_truncation(96)
        self.tokenizer.enable_padding(pad_id=1, pad_token="<pad>")
        self.session = onnxruntime.InferenceSession(str(self.folder / "model.onnx"), providers=["CPUExecutionProvider"])
        self.asks_for = {one.name for one in self.session.get_inputs()}
        self.store, self.known = self.folder / "ronda_cards.npz", {}
        if self.store.exists():
            saved = numpy.load(self.store)
            self.known = dict(zip(saved["texts"].tolist(), saved["vectors"]))

    def vectors(self, texts: list[str]):
        np = self.np
        missing = sorted({text for text in texts if text not in self.known}, key=len)
        for start in range(0, len(missing), 128):
            batch = missing[start:start + 128]
            coded = self.tokenizer.encode_batch(batch)
            feed = {"input_ids": np.array([one.ids for one in coded], "int64"),
                    "attention_mask": np.array([one.attention_mask for one in coded], "int64")}
            if "token_type_ids" in self.asks_for:
                feed["token_type_ids"] = np.zeros_like(feed["input_ids"])
            mask = feed["attention_mask"][:, :, None].astype("float32")
            mean = (self.session.run(None, feed)[0] * mask).sum(1) / mask.sum(1)
            self.known.update(zip(batch, (mean / np.linalg.norm(mean, axis=1, keepdims=True)).astype("float32")))
            if start % 5120 == 0 and len(missing) > 1000:
                print(f"leyendo: {start} de {len(missing)}", file=sys.stderr)
        if missing:
            np.savez(self.store, texts=np.array(list(self.known), dtype=str), vectors=np.stack(list(self.known.values())))
        return np.stack([self.known[text] for text in texts]).astype("float64")

    def closeness(self, game: str, cards: list[str], others: list[str]):
        """How near each of the others is to each card, once what the whole game has in common is taken away."""
        np = self.np
        bank = self.vectors([bare(game, card) for card in cards])
        middle = bank.mean(0)
        spread, axes = np.linalg.eigh(np.cov((bank - middle).T))
        # Small decks don't fill all the directions there are: the empty ones are not blown up.
        flat = axes / np.sqrt(np.maximum(spread, 0) + np.median(np.maximum(spread, 0)))

        def seen(rows):
            rows = (rows - middle) @ flat
            return rows / np.linalg.norm(rows, axis=1, keepdims=True)

        return seen(self.vectors([bare(game, card) for card in others])) @ seen(bank).T


# MARK: - What it does


def count(bank: dict[str, list[str]]) -> None:
    for deck, cards in bank.items():
        print(f"{deck:20}{len(cards)}")
    print(sum(map(len, bank.values())))


def read_ideas(path: str) -> list[tuple[str, str]]:
    starts = {"never": "Yo nunca {}", "mostLikely": "¿Quién es más probable que {}?", "jury": "¿Quién {}?"}
    ideas, deck = [], None
    for line in pathlib.Path(path).read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line.startswith("## "):
            deck = line[3:].strip()
            if deck not in DECKS:
                raise SystemExit(f"No hay ningún mazo «{deck}». Son: {' '.join(DECKS)}")
        elif line and deck is None:
            raise SystemExit("Falta el mazo: una línea «## neverHot» antes de las ideas")
        elif line:
            start = starts.get(game_of(deck), "{}")
            whole = line if line.startswith(start.split("{}")[0] or "\0") else start.format(line)
            ideas.append((deck, whole + "." if deck.startswith("never") and not whole.endswith(".") else whole))
    return ideas


def ideas(bank: dict[str, list[str]], path: str, model: str | None) -> None:
    meaning = Meaning(model) if model else None
    fresh = read_ideas(path)
    for game in dict.fromkeys(game_of(deck) for deck, _ in fresh):
        own = [(deck, card) for deck, card in fresh if game_of(deck) == game]
        # The other ideas are there too: two of them can tell the same thing.
        cards = [card for deck in GAMES[game] for card in bank[deck]] + [card for _, card in own]
        first = len(cards) - len(own)
        by_words = ByWords(cards)
        among = meaning.closeness(game, cards, [card for _, card in own]) if meaning else None
        found = []
        for number, (deck, card) in enumerate(own):
            near = [(value, "=", other) for value, other in by_words.near(by_words.sets[first + number], leaving=first + number)[:3]]
            if meaning:
                row = among[number].copy()
                row[first + number] = -1
                near += [(float(row[other]), "≈", int(other)) for other in row.argsort()[::-1][:3]]
            found.append((max([value for value, _, _ in near] or [0]), deck, card, near))
        for highest, deck, card, near in sorted(found, key=lambda one: (one[1], one[0])):
            print(f"{highest:.2f} [{deck}] {card}")
            told = set()
            for value, how, other in sorted(near, reverse=True):
                if other not in told:
                    told.add(other)
                    print(f"        {how} {value:.2f} {'(otra idea) ' if other >= first else ''}{cards[other]}")


def pairs(bank: dict[str, list[str]], games: list[str], new: str | None, least: float, top: int, model: str | None) -> None:
    fresh = changed_since(new) if new else None
    meaning = Meaning(model) if model else None
    for game in games or [game for game in GAMES if game != "impostor"]:
        cards = [card for deck in GAMES[game] for card in bank[deck]]
        mine = [number for number, card in enumerate(cards) if fresh is None or card in fresh]
        by_words, found = ByWords(cards), {}
        for number in mine:
            for value, other in by_words.near(by_words.sets[number], leaving=number, least_shared=2):
                if value < least:
                    break
                found[tuple(sorted((number, other)))] = (value, "=")
        if meaning and mine:
            close = meaning.closeness(game, cards, [cards[number] for number in mine])
            for row, number in enumerate(mine):
                for other in close[row].argsort()[::-1][:6]:
                    pair = tuple(sorted((number, int(other))))
                    if other != number and close[row][other] > max(least, found.get(pair, (0, ""))[0]):
                        found[pair] = (float(close[row][other]), "≈")
        print(f"## {game}: {min(top, len(found))} de {len(found)} parejas")
        for (one, other), (value, how) in sorted(found.items(), key=lambda item: -item[1][0])[:top]:
            print(f"  {how} {value:.2f}  {cards[one]}  ~  {cards[other]}")


def swap(bank: dict[str, list[str]], path: str, write: bool) -> None:
    """One card for another in the same deck, so that no count changes. A card that goes is also taken off the lists of who gets each card."""
    files = {one: one.read_text(encoding="utf-8") for one in CONTENT.glob("*.swift")}
    audience = CONTENT / "CardBankAudience.swift"
    rows = [line.split("\t") for line in pathlib.Path(path).read_text(encoding="utf-8").splitlines() if line.strip()]
    everything, wrong = {card for cards in bank.values() for card in cards}, 0
    for row in rows:
        if len(row) != 3 or row[0] not in bank:
            wrong += 1
            print("✘ no es «mazo⇥vieja⇥nueva»:", row)
            continue
        deck, old, new = row
        places = [one for one, text in files.items() if one != audience and f'"{old}"' in text]
        if old not in bank[deck] or len(places) != 1 or files[places[0]].count(f'"{old}"') != 1:
            wrong += 1
            print(f"✘ «{old}» no está una vez en {deck}")
        elif new in everything:
            wrong += 1
            print(f"✘ ya existe: «{new}»")
        else:
            everything.add(new)
            files[places[0]] = files[places[0]].replace(f'"{old}"', f'"{new}"')
            if f'"{old}"' in files[audience]:
                print(f"  sale también de las listas de CardBankAudience: «{old}» → «{new}» (¿la nueva tiene que estar?)")
                files[audience] = re.sub(r'^[ \t]*"' + re.escape(old) + r'",?[ \t]*\n', "", files[audience], flags=re.M)
    if wrong:
        raise SystemExit(f"{wrong} mal: no se ha cambiado nada")
    if write:
        for one, text in files.items():
            if text != one.read_text(encoding="utf-8"):
                one.write_text(text, encoding="utf-8")
    print(len(rows), "cambiadas" if write else "se pueden cambiar (con --write)")


MARKS = {
    "«tu» por «tú»": r"\b[Tt]u (eres|has|vas|quieres|sabes|puedes|tienes|dices|eliges|bebes|sales|estás|serías|harías|y yo|solo)\b",
    "«tú» por «tu»": r"\b[Tt]ú (madre|padre|casa|cama|ex|pareja|móvil|mano|cuerpo|vida|peor|mejor|primer|primera|última|último)\b",
    "«el» por «él»": r"\b(con|para|por|a|de|sin|sobre|contra|entre) el([,.;:?!»]|$| y | o )",
    "«mi» por «mí»": r"\b(a|para|de|por|sobre|en|sin|contra|hacia) mi([,.;:?!»]|$)",
    "«ti» sin tilde": r"\btí\b",
    "«si» por «sí»": r"\bsi([,.;:!?»]|$)",
    "«mas» por «más»": r"\bmas\b",
    "«esta» por «está»": r"\besta (en|muy|más|bien|mal|haciendo|borracho|borracha|dormido|dormida)\b",
    "«aun» por «aún»": r"\b[Aa]un (no|sigue|sigues|tienes|estás|está|hay|recuerdas)\b",
    "«porque» en una pregunta": r"¿[Pp]orque\b|\bporqué\b",
    "dos espacios": r"  ",
    "espacio antes de un signo": r" [,.;:?!»]",
    "falta un espacio": r"[,;:?!](?=[A-Za-zÁÉÍÓÚáéíóúñ¿¡«])",
    "palabra dicha dos veces": r"\b(\w{2,}) \1\b",
    "puntos suspensivos o comillas de teclado": r'\.\.|\\"|\'',
}


def marks(bank: dict[str, list[str]]) -> None:
    found = 0
    for deck, cards in bank.items():
        for card in cards:
            wrong = [name for name, rule in MARKS.items() if re.search(rule, card)]
            if any(card.count(a) != card.count(b) for a, b in ("¿?", "¡!", "«»", "()")):
                wrong.append("signo sin su pareja")
            if wrong:
                found += 1
                print(f"{deck}: {card}   ← {', '.join(wrong)}")
    print(f"{found} para mirar (no todas están mal) de {sum(map(len, bank.values()))}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    what = parser.add_subparsers(dest="what", required=True)
    what.add_parser("count")
    what.add_parser("marks")
    one = what.add_parser("ideas")
    one.add_argument("file")
    one.add_argument("--model")
    one = what.add_parser("pairs")
    one.add_argument("games", nargs="*", choices=[[], *GAMES], metavar="game")
    one.add_argument("--new", metavar="COMMIT", help="Solo las parejas con una carta que no estaba en ese commit")
    one.add_argument("--least", type=float, default=0.34)
    one.add_argument("--top", type=int, default=150)
    one.add_argument("--model")
    one = what.add_parser("swap")
    one.add_argument("file")
    one.add_argument("--write", action="store_true")
    args = parser.parse_args()
    bank = read_bank()
    if args.what == "count":
        count(bank)
    elif args.what == "marks":
        marks(bank)
    elif args.what == "ideas":
        ideas(bank, args.file, args.model)
    elif args.what == "pairs":
        pairs(bank, args.games, args.new, args.least, args.top, args.model)
    else:
        swap(bank, args.file, args.write)


if __name__ == "__main__":
    main()

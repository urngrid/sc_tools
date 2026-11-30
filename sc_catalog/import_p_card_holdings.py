"""Import the P or S card matrix from sheet 1 of !PSSR轮次2604.xlsx."""

import argparse
from collections import defaultdict
import json
import os
from pathlib import Path
import re
import tempfile
import unicodedata
from xml.etree import ElementTree as ET
from zipfile import ZipFile


OUTPUT_DIR = Path(__file__).resolve().parent / "local/data"
ROUNDS = ("C", "E", "G", "I", "K", "M", "O", "Q", "S", "U", "W", "Y")
SERIES = (("AJ", "マイコレ"), ("AL", "パラコレ"), ("AN", "キャスコレ"), ("AP", "UR"))
SUPPORT_SERIES = (
    ("AA", "币兑换"), ("AC", "魔法少女"), ("AE", "投票"),
    ("AH", "トワコレ"), ("AJ", "プレコレ"), ("AL", "パラコレ"), ("AN", "キャスコレ"), ("AP", "UR"),
)
LEVELS = {"": None, "〇": 0, "○": 0, "①": 1, "②": 2, "③": 3, "◆": 4, "■": 4, "□": 4}
GROUPS = (
    ("イルミネーションスターズ", range(2, 5)),
    ("アンティーカ", range(5, 10)),
    ("放課後クライマックスガールズ", range(10, 15)),
    ("アルストロメリア", range(15, 18)),
    ("ストレイライト", range(18, 21)),
    ("ノクチル", range(21, 25)),
    ("シーズ", range(25, 27)),
    ("コメティック", range(27, 30)),
    ("【推しの子】", range(31, 34)),
)
COLLAB_IDS = {31: "801", 32: "802", 33: "803"}
SUPPORT_IDS = {row: f"{row - 46:03}" for row in range(47, 75)} | {76: "801", 78: "091"}
# These notes use abbreviated names or the opening line of the card text.
NOTE_ALIASES = {
    "まといてハワイトフル": "まといてホワイトフル",
    "眩しいステージ": "眩いステージ",
    "Kn☆cking Kn☆cking": "Kn☆cking.Kn☆cking.",
    "ラブ・レター": "ラヴ・レター",
    "[さあ]手を伸ばして": "Boiling Sky",
    "ろウTea": "↓ろウTea",
    "てやんで": "てやんでぇ",
    "One,Two": "One, Two...♡",
    "ふわもこ注意報": "ふわもこ注意報！",
}
# Identified from the character, series and card index for cells without notes.
UNANNOTATED = {"AP13": "1050120010", "AN16": "1040150140", "AN20": "1040190130"}
# AP49 repeats the name from AP53. 八宮めぐる has a single S-UR in the card index.
SUPPORT_CORRECTIONS = {"AP49": ("HoP PoP らびっつ", "2050030010")}
ADDITIONAL_RELEASES = {
    "1040010010": "2018-04-24", "1040020010": "2018-04-24", "1040030010": "2018-04-24",
    "1040150140": "2026-10-30", "1040190130": "2026-10-30",
}


def text(element):
    return "".join(node.text or "" for node in element.findall(".//{*}t"))


def normalize(value):
    value = unicodedata.normalize("NFKC", value)
    return "".join(value.replace("’", "'").split()).casefold()


def title_prefix(value):
    if value.startswith(("【", "〖")):
        return re.split("[】〗]", value[1:], maxsplit=1)[0]
    return value


def title_from_note(note):
    body = re.sub(r"^fro[:：]\s*", "", note.strip(), flags=re.IGNORECASE)
    body = re.sub(r"^SSR\s*\d+\s*", "", body, flags=re.IGNORECASE)
    title = title_prefix(body.partition("\n")[0].strip().strip('"'))
    return NOTE_ALIASES.get(title, title)


def read_sheet(workbook):
    with ZipFile(workbook) as archive:
        sheet = ET.fromstring(archive.read("xl/worksheets/sheet1.xml"))
        shared = ET.fromstring(archive.read("xl/sharedStrings.xml"))
        comments = ET.fromstring(archive.read("xl/comments1.xml"))
    strings = [text(item) for item in shared]
    cells = {}
    for node in sheet.findall(".//{*}c"):
        value = node.findtext("{*}v", "")
        if node.get("t") == "s":
            value = strings[int(value)]
        elif node.get("t") == "inlineStr":
            value = text(node)
        cells[node.get("r")] = value.strip()
    notes = {node.get("ref"): text(node.find("{*}text")) for node in comments.findall(".//{*}comment")}
    return cells, notes


def import_holdings(workbook, card_index, card_type="p"):
    cells, notes = read_sheet(workbook)
    support = card_type == "s"
    id_prefix = "2" if support else "1"
    by_name = defaultdict(set)
    by_id = {}
    for card in json.loads(card_index.read_text(encoding="utf-8-sig")):
        enza_id = str(card["id"]).removesuffix(".0")
        if re.fullmatch(id_prefix + r"0[45][0-9]{7}", enza_id):
            by_id[enza_id] = card["name"]
            by_name[enza_id[3:6], normalize(title_prefix(card["name"]))].add(enza_id)

    rounds = ROUNDS[:10] if support else ROUNDS
    columns = [(col, f"第 {index} 轮") for index, col in enumerate(rounds, 1)]
    columns.extend(SUPPORT_SERIES if support else SERIES)
    groups = GROUPS
    if support:
        groups = tuple((group, tuple(row + 45 for row in group_rows)) for group, group_rows in GROUPS[:-1])
        groups += (("【推しの子】", (76,)), ("283プロ", (78,)))
    rows = []
    seen = set()
    for group, sheet_rows in groups:
        for row in sheet_rows:
            character_id = SUPPORT_IDS[row] if support else COLLAB_IDS.get(row, cells.get(f"A{row}", ""))
            name = cells[f"B{row}"]
            row_cards = {}
            for column, _ in columns:
                ref = f"{column}{row}"
                # The はづき パラコレ annotation is one row above her name.
                if support and ref == "AL78" and not (cells.get(ref) or notes.get(ref)):
                    ref = "AL77"
                mark = cells.get(ref, "")
                note = notes.get(ref, "")
                if not (mark or note):
                    continue
                if mark not in LEVELS:
                    raise ValueError(f"{ref} has an unknown ownership mark {mark!r}")
                card_title = title_from_note(note)
                corrected_title, corrected_id = SUPPORT_CORRECTIONS.get(ref, ("", "")) if support else ("", "")
                if support and corrected_id and card_title == corrected_title:
                    enza_id = corrected_id
                    if enza_id not in by_id or enza_id[3:6] != character_id or sum(
                        key.startswith(f"205{character_id}") for key in by_id
                    ) != 1:
                        raise ValueError(f"{ref} no longer uniquely identifies the expected S-UR")
                elif note:
                    matches = by_name[character_id, normalize(card_title)]
                    if len(matches) != 1:
                        if not support:
                            raise ValueError(f"{ref} cannot uniquely match {card_title!r}: {sorted(matches)}")
                        enza_id = ""
                    else:
                        enza_id, = matches
                else:
                    enza_id = "" if support else UNANNOTATED.get(ref, "")
                    if not support and (enza_id not in by_id or enza_id[3:6] != character_id):
                        raise ValueError(f"{ref} has an ownership mark without an identified card")
                if not enza_id:
                    row_cards[column] = {
                        "enza_id": "", "title": card_title or "卡名待确认",
                        "limit_break": LEVELS[mark], "cell": ref,
                    }
                    continue
                if enza_id in seen or (column == "AP") != enza_id.startswith(id_prefix + "05"):
                    raise ValueError(f"{ref} repeats a card or puts it in the wrong rarity column: {enza_id}")
                seen.add(enza_id)
                card = {"enza_id": enza_id, "title": by_id[enza_id], "limit_break": LEVELS[mark], "cell": ref}
                if enza_id in ADDITIONAL_RELEASES:
                    card["released"] = ADDITIONAL_RELEASES[enza_id]
                row_cards[column] = card
            rows.append({"id": character_id, "name": name, "group": group, "cards": row_cards})
    return {
        "source": {"workbook": workbook.name, "sheet": "1", "range": "B46:AP78" if support else "A1:AP33"},
        "columns": [{"id": key, "title": title} for key, title in columns],
        **({"round_count": len(rounds)} if support else {}),
        "rows": rows,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workbook", type=Path)
    parser.add_argument("card_index", type=Path, help="Local idolcardhash.json")
    parser.add_argument("--type", choices=("p", "s"), default="p")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    data = import_holdings(args.workbook, args.card_index, args.type)
    output = args.output or OUTPUT_DIR / f"{args.type}_card_holdings.json"
    output.parent.mkdir(parents=True, exist_ok=True)
    temp_path = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=output.parent, delete=False) as file:
            temp_path = Path(file.name)
            json.dump(data, file, ensure_ascii=False, indent=2)
        os.replace(temp_path, output)
    finally:
        if temp_path is not None:
            temp_path.unlink(missing_ok=True)
    cards = [card for row in data["rows"] for card in row["cards"].values()]
    print(f"{len(data['rows'])} rows, {len(cards)} cards, {sum(card['limit_break'] is not None for card in cards)} owned")
    for card in cards:
        if not card["enza_id"]:
            print(f"{card['cell']}: {card['title']} (card ID unconfirmed)")


if __name__ == "__main__":
    main()

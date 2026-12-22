"""export_screenshots.py <bundle.xcresult> <carpeta>: saca las capturas de un paquete de resultados de Xcode, en JPEG de 1100 px y con
el nombre que les dio el test. Solo en un Mac (xcresulttool y sips)."""
import json
import os
import shutil
import subprocess
import sys
import tempfile

bundle, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
with tempfile.TemporaryDirectory() as raw:
    subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", bundle, "--output-path", raw], check=True)
    for test in json.load(open(os.path.join(raw, "manifest.json"))):
        for item in test.get("attachments", []):
            source = os.path.join(raw, item["exportedFileName"])
            name = (item.get("suggestedHumanReadableName") or item["exportedFileName"]).split("_")[0]
            name = name.replace(" ", "-").replace("`", "").replace('"', "")
            if source.endswith(".txt"):
                shutil.copy(source, os.path.join(out, name + ".txt"))
            elif source.endswith(".png"):
                subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "72", "-Z", "1100", source,
                                "--out", os.path.join(out, name + ".jpg")], capture_output=True, check=True)
print("\n".join(sorted(os.listdir(out))))

#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Construit l'archive Nexus de VisualXL Core depuis mod.json (source de vérité unique).

- Lit mod.json : version, nom de l'archive, routage source -> dest dans le zip.
- Vérifie que le tag git sur HEAD correspond à la version (v<version>) ; --force contourne.
- Assemble un staging temporaire puis produit dist/<archive_name>.

Usage : python3 pack/build.py [--force]
"""
import json
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

RACINE = Path(__file__).resolve().parent.parent
MANIFESTE = RACINE / "mod.json"


def git(*args: str) -> str | None:
    r = subprocess.run(["git", "-C", str(RACINE), *args],
                       capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else None


def main() -> int:
    force = "--force" in sys.argv
    m = json.loads(MANIFESTE.read_text(encoding="utf-8"))
    version = str(m["mod"]["version"]).strip()
    archive_name = str(m["pack"]["archive_name"]).replace("{version}", version)
    print(f"Mod     : {m['mod']['name']} v{version}")
    print(f"Archive : {archive_name}")

    # Garde-fou : le tag de HEAD doit correspondre à la version du manifeste.
    attendu = f"v{version}"
    tag = git("describe", "--tags", "--exact-match", "HEAD")
    if tag != attendu:
        if not force:
            print(f"Écart version/tag : mod.json = {attendu}, "
                  f"tag sur HEAD = {tag or '<aucun>'}.", file=sys.stderr)
            print(f"Tague d'abord : git tag -a {attendu} -m 'Version {version}' "
                  f"(ou repasse --force pour un essai).", file=sys.stderr)
            return 1
        print(f"!! tag {attendu} absent sur HEAD (forcé)")

    staging = Path(tempfile.mkdtemp(prefix="vxlc-pack-"))
    try:
        for inc in m["pack"]["include"]:
            src = RACINE / inc["source"]
            dst = staging / inc["dest"]
            if not src.exists():
                print(f"Source introuvable : {inc['source']}", file=sys.stderr)
                return 1
            dst.parent.mkdir(parents=True, exist_ok=True)
            if src.is_dir():
                shutil.copytree(src, dst, dirs_exist_ok=True)
            else:
                shutil.copy2(src, dst)
            print(f"Embarqué : {inc['source']} -> {inc['dest']}")

        dist = RACINE / "dist"
        dist.mkdir(exist_ok=True)
        zip_path = dist / archive_name
        if zip_path.exists():
            zip_path.unlink()
        with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
            for f in sorted(staging.rglob("*")):
                if f.is_file():
                    z.write(f, f.relative_to(staging).as_posix())
        print(f"\nOK -> dist/{archive_name} ({zip_path.stat().st_size / 1024:.1f} Ko)")
        with zipfile.ZipFile(zip_path) as z:
            print("Contenu :")
            for n in z.namelist():
                print(f"  {n}")
        return 0
    finally:
        shutil.rmtree(staging, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())

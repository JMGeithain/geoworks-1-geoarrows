#!/bin/sh
# GeoArrows fuer das Ensemble-1.2-Profil bauen.
# Aufruf: SDK=/pfad/zu/pcgeos-1-sdk-v2 sh build.sh
#   -> out/GEOARROW.GEO (deutsch) und out/en/GEOARREN.GEO (englisch)
set -eu
cd "$(dirname "$0")"
HERE=$(pwd)
SDK=${SDK:-"$HERE/../pcgeos-1-sdk-v2"}
if [ ! -f "$SDK/sdk.pl" ]; then
    echo "SDK nicht gefunden: $SDK" >&2
    echo "SDK auf das pcgeos-1-sdk-v2-Verzeichnis setzen." >&2
    exit 2
fi
mkdir -p "$HERE/out"
python3 "$HERE/tools/build_icon.py" "$HERE/icon/icon_geoarrows.pcx" "$HERE/out/icon"
# ---- deutsch: GeoArrows ------------------------------------------------
: > "$HERE/app/lang.inc"
(cd "$SDK" && perl sdk.pl check --project "$HERE/app" && perl sdk.pl build --project "$HERE/app" >/dev/null)
# Hilfetext und Formatlaeufe fuer das echte Hilfefenster (Chunks 0x8a/0x8e).
GA_LANG=de python3 "$HERE/tools/gen_helptext.py" 8a 8e "$HERE/out"
SDK="$SDK" perl "$HERE/tools/postbuild.pl" \
    "$SDK/build/geoarrow/geoarrow.geo" "$HERE/out/GEOARROW.GEO" "$HERE/out/icon" 640 360 de
echo "Gebaut: $HERE/out/GEOARROW.GEO"

# ---- englisch: GeoArrows EN ---------------------------------------------
# Gleiche Quelle; lang.inc schaltet die Texte um.
EN="$HERE/out/app_en"
rm -rf "$EN"
mkdir -p "$EN" "$HERE/out/en"
cp "$HERE"/app/*.nasm "$HERE"/app/*.inc "$EN"/
echo '%define LANG_EN 1' > "$EN/lang.inc"
sed -e 's/"name": "geoarrow"/"name": "geoarren"/' \
    -e 's/"long_name": "GeoArrows"/"long_name": "GeoArrows EN"/' \
    -e 's/"token": "GARR"/"token": "GARE"/' "$HERE/app/project.json" > "$EN/project.json"
(cd "$SDK" && perl sdk.pl check --project "$EN" && perl sdk.pl build --project "$EN" >/dev/null)
GA_LANG=en python3 "$HERE/tools/gen_helptext.py" 8a 8e "$HERE/out/en"
SDK="$SDK" perl "$HERE/tools/postbuild.pl" \
    "$SDK/build/geoarren/geoarren.geo" "$HERE/out/en/GEOARREN.GEO" "$HERE/out/icon" 640 360 en
echo "Gebaut: $HERE/out/en/GEOARREN.GEO"

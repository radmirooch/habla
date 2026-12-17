#!/bin/bash
# Synthetic speech only: say → file → recognizer. Usage: bash Tools/speech-test.sh [es|en]
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/mac-env.sh
lang="${1:-es}"
if [[ $lang == en ]]; then
    voice=Samantha; text='Good morning. I realized that you were right. How are you?'; expect='you were right'
else
    voice='Mónica'; text='Hola, buenos días. Me di cuenta de que tenías razón. ¿Cómo estás?'; expect='tenías razón'
fi
[[ -x $out/audio ]] || bash Tools/test.sh
say -v "$voice" -o "$out/sample-$lang.aiff" "$text"
for model in tiny apple; do
    if ! "$out/audio" "$model" "$out/sample-$lang.aiff" "$lang" > "$out/$model-$lang.log"; then
        # No downloads in tests: a missing Apple asset is reported, not installed.
        if [[ $model == apple ]] && grep -q 'Скачайте пакет Apple' "$out/$model-$lang.log"; then echo "SKIP apple $lang · asset not installed"; continue; fi
        cat "$out/$model-$lang.log" >&2; exit 1
    fi
    grep '^false .' "$out/$model-$lang.log" > /dev/null
    grep -i "^true .*$expect" "$out/$model-$lang.log"
done

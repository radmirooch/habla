#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
say -v Mónica -o .build/sample.aiff 'Hola, buenos días. Me di cuenta de que tenías razón. ¿Cómo estás?'
for model in tiny apple; do
    .build/audio "$model" > ".build/$model.log"
    grep '^false .' ".build/$model.log" > /dev/null
    grep '^true .*tenías razón' ".build/$model.log"
done

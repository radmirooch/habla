"""File lists for the static site. Tools/web/site.py is the only builder."""
# Web/ files copied as they are. sw.js is rewritten with the shell list.
SHELL=('index.html','app.js','audio.js','engine.js','icon.png','manifest.webmanifest','mic.js','model.js',
       'phrases.js','hints.js','phrasing.js','translator.js','transfer.js','recognizer.mjs','storage.js','packs.js','provider.js','style.css',
       'voices.js','voice-worker.js','sw.js')
# Licence texts served at the site root.
NOTICES=('Credits.txt','TinyASR-GPL.txt','Silero-MIT.txt')
# Optional voice experiment files from .build/voices (Tools/voice-assets.py).
VOICE=('voice.onnx','ort.wasm.min.js','ort-wasm-simd-threaded.mjs','ort-wasm-simd-threaded.wasm','WeSpeaker-LICENSE.txt','ORT-LICENSE.txt')
# Large voice weights are fetched on demand, never precached by the shell.
VOICE_ON_DEMAND=('voice.onnx','ort-wasm-simd-threaded.wasm')
# GPL corresponding source for engine.wasm, shipped under source/.
SOURCE_TOOLS=('memory.rs','build.sh','prepare.py','assets.py','site.py','package.py')
TYPES={'.js':'text/javascript','.mjs':'text/javascript','.wasm':'application/wasm',
       '.webmanifest':'application/manifest+json','.json':'application/json','.txt':'text/plain; charset=utf-8'}

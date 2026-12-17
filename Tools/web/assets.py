"""Only these static assets may be served. No directory listing or archive access."""
EXTRA=('voice.onnx','ort.wasm.min.js','ort-wasm-simd-threaded.mjs','ort-wasm-simd-threaded.wasm','WeSpeaker-LICENSE.txt','ORT-LICENSE.txt','roadmap.html')
SHELL=('voice-worker.js','voices.js','app.js','audio.js','engine.js','icon.png','index.html','manifest.webmanifest',
       'mic.js','model.js','phrases.js','transfer.js','recognizer.mjs','style.css','sw.js')
DATA=('engine.wasm','en-es-it-pt.tzf','silero_vad.onnx','words.json','Credits.txt',
      'Silero-MIT.txt','TinyASR-GPL.txt')
ASSETS=SHELL+DATA+EXTRA
TYPES={'.js':'text/javascript','.mjs':'text/javascript','.wasm':'application/wasm',
       '.webmanifest':'application/manifest+json'}

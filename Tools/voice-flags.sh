voices=.build/voices
lib=$voices/sherpa-onnx-v1.12.39-osx-arm64-static-no-tts-lib/lib
voiceflags=(-D VOICE_ENGINE -I "$voices/import" "$lib"/*.a -lc++ -framework Accelerate -framework CoreML -framework Foundation)

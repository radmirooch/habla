# Компоненты Habla

## Распознавание испанской речи

- [TinyASR](https://github.com/dkaraush/tinyasr) — движок, адаптеры и языковой пакет. Лицензия кода GPL-3.0 или более поздней версии. Условия весов проверяются отдельно.
- [Silero VAD](https://github.com/snakers4/silero-vad) — определение участков речи, MIT.
- [Apple Speech](https://developer.apple.com/documentation/speech) и [Translation](https://developer.apple.com/documentation/translation) — системные возможности при наличии пакетов.
- [Русский Викисловарь](https://ru.wiktionary.org/) и [Kaikki](https://kaikki.org/) — словарные материалы. Сведения об исходных данных и изменениях входят в Credits.txt соответствующей сборки.

## Эксперимент с голосами

- [WeSpeaker](https://github.com/wenet-e2e/wespeaker) — модель ResNet34-LM в [наборе моделей sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx/releases/tag/speaker-recongition-models). Используется для сравнения векторов голоса. Это эксперимент, не система проверки личности.
- [sherpa-onnx 1.12.39](https://github.com/k2-fsa/sherpa-onnx/releases/tag/v1.12.39) — локальное извлечение признаков голоса на Mac, Apache-2.0 для кода проекта.
- [ONNX Runtime](https://github.com/microsoft/onnxruntime) — выполнение модели на устройстве, MIT. В браузере используется WebAssembly через ONNX Runtime Web 1.22.0.

Эти сведения не предоставляют права на распространение весов или исходных корпусов. Для публичного выпуска предстоит проверить условия каждого файла, лицензии статически связанных компонентов, атрибуцию словаря и комплект исходников. В комплект публичной карты веса, сборки приложений и учебные данные не входят.

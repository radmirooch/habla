# Сторонние компоненты Habla

Habla распространяется по лицензии GNU GPL версии 3 или более поздней (см. [LICENSE](LICENSE)). Ниже перечислены сторонние компоненты, входящие в исходники или в сборки, их лицензии, источники и внесённые изменения. Тексты лицензий входят в сборки вместе с соответствующими файлами.

## Перевод фраз

- Движок Bergamot Translator 0.4.9 (`@browsermt/bergamot-translator`), MPL-2.0, исходный код: <https://github.com/browsermt/bergamot-translator>.
- Модели es→en 1.0, it→en и pt→en 2.0, en→ru 2.1 из Firefox Translations, Mozilla, MPL-2.0: <https://github.com/mozilla/firefox-translations-models>.
- Файлы не изменены. Адреса загрузки и контрольные суммы: `Tools/translators.json`.

## Распознавание речи

### TinyASR — движок и модель распознавания

- Источник: <https://github.com/dkaraush/tinyasr>, закреплённый коммит `525b2b7746dc7d08d89227741956cae111c31232`. Список файлов с хешами — `Tools/tinyasr-tree.json`, загрузка и проверка — `Tools/fetch.py`.
- Лицензия: GPL-3.0-or-later. По заявлению автора, лицензия распространяется и на файлы моделей в каталоге `models/`. Текст лицензии — `Vendor/ASR/LICENSE` и `Data/TinyASR-GPL.txt`.
- Что используется: исходный код в `Vendor/ASR` (статически компонуется в приложение для Mac и собирается в WebAssembly для PWA) и модель `en-es-it-pt.tzf` (испанский, английский, итальянский, португальский).
- Данные обучения: по описанию автора, модели обучены преимущественно на корпусе [YODAS v3](https://huggingface.co/datasets/espnet/yodas3) (ESPnet, [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)); атрибуция отдельных источников — в карточке набора данных.
- Абсолютные пути в тестах `Vendor/ASR/src/tinypar.rs` принадлежат разработчику TinyASR. Они не указывают на данные пользователей Habla. При сборке сайта `Tools/web/site.py` включает этот файл в комплект исходников движка по GPL-3.0-or-later.
- Сторонние исходники в `Vendor/ASR` оставлены без изменений (совпадение с закреплённым коммитом проверяет `Tools/fetch.py`). Для веб-сборки копия исходников дополняется интерфейсом памяти (`Tools/web/memory.rs`) и изменённым интервалом повторного декодирования после первых слов (`Tools/web/prepare.py`). Изменения выполняются при сборке в `.build/asr-web`.

### Silero VAD — определение участков речи

- Источник: <https://github.com/snakers4/silero-vad>. Файл `silero_vad.onnx` берётся из того же закреплённого коммита TinyASR (`models/silero_vad.onnx.gz`).
- Лицензия: MIT, © 2020-present Silero Team. Текст — `Data/Silero-MIT.txt`.
- Изменения: нет.

## Словари

- Источник: материалы авторов [русского Викисловаря](https://ru.wiktionary.org/), извлечённые с помощью Wiktextract и опубликованные на [Kaikki.org](https://kaikki.org/ruwiktionary/rawdata.html). Авторы и история правок — на странице статьи Викисловаря с тем же заголовком.
- Лицензия словарных пакетов `Data/dict/*.json`: [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Изменённые словари распространяются на тех же условиях.
- Изменения: выбор статей нужного языка, сокращение значений, индекс словоформ, собственные примеры и дополнения. Сведения о дате получения данных и составе каждого словаря — в `Data/Credits.txt` и `Data/packs.json`; сборка — `Tools/dictionary.py` и `Tools/curate.py`.

## Эксперимент «Определение своего голоса»

Эти компоненты нужны только для экспериментальной функции, выключенной по умолчанию. Они загружаются и проверяются по хешам скриптом `Tools/voice-assets.py` (список — `Tools/voice-assets.json`) и не хранятся в репозитории.

| Компонент | Где используется | Лицензия | Источник |
|---|---|---|---|
| sherpa-onnx 1.12.39, статические библиотеки | Mac | Apache-2.0 | <https://github.com/k2-fsa/sherpa-onnx/releases/tag/v1.12.39> |
| ONNX Runtime (в составе библиотек sherpa-onnx) | Mac | MIT | <https://github.com/microsoft/onnxruntime> |
| ONNX Runtime Web 1.22.0 | PWA | MIT | <https://www.npmjs.com/package/onnxruntime-web> |
| Модель WeSpeaker ResNet34-LM (`voice.onnx`) | Mac и PWA | CC BY 4.0, см. ниже | <https://github.com/k2-fsa/sherpa-onnx/releases/tag/speaker-recongition-models>, проект <https://github.com/wenet-e2e/wespeaker> |

Тексты лицензий входят в сборки как `Sherpa-LICENSE.txt`, `ORT-LICENSE.txt` и `WeSpeaker-LICENSE.txt`.

**Веса WeSpeaker.** `WeSpeaker-LICENSE.txt` — лицензия Apache-2.0 кода проекта. Для обученных моделей [документация WeSpeaker](https://wenet-e2e.github.io/wespeaker/pretrained.html) указывает лицензию исходного набора данных, для VoxCeleb это [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Модель `wespeaker_en_voxceleb_resnet34_LM.onnx` распространяется без изменений под именем `voice.onnx`. Авторы модели — проект WeSpeaker, набор данных — [VoxCeleb](https://mm.kaist.ac.kr/datasets/voxceleb/). Функция остаётся экспериментальной. Проверено 19 декабря 2026 года.

Текст лицензии ONNX Runtime загружается из основной ветки репозитория, а не из тега версии 1.22.0; при обновлении стоит закрепить его по тегу.

## Системные возможности Apple

На Mac Habla может использовать системные Speech (альтернативный движок распознавания), Translation (перевод фраз при установленных системных пакетах) и ScreenCaptureKit (звук выбранного приложения в режиме «Кино»). Эти компоненты входят в macOS и не распространяются вместе с Habla.

## Без сторонних зависимостей

Интерфейс PWA написан на JavaScript без библиотек и фреймворков. Приложение для Mac использует SwiftUI и системные библиотеки. Инструменты разработки (Rust, Python, Node.js, Playwright для браузерных тестов) в сборки не входят.

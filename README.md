<div align="center">

<img src="Docs/banner.svg" alt="OriginLiquid" width="100%">

# OriginLiquid

**Интерактивные жидкие обои для экрана блокировки iOS 16**
*Interactive liquid wallpaper engine — real-time GPU refraction, elastic droplet physics, hand-painted effect masks*

[![Latest release](https://img.shields.io/github/v/release/rom4ikg2000-lab/OriginLiquid?style=for-the-badge&label=release&color=ff9a4d&labelColor=1c1c1e)](https://github.com/rom4ikg2000-lab/OriginLiquid/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/rom4ikg2000-lab/OriginLiquid/total?style=for-the-badge&color=ff9a4d&labelColor=1c1c1e)](https://github.com/rom4ikg2000-lab/OriginLiquid/releases)
[![License](https://img.shields.io/badge/license-MIT-9a9a9f?style=for-the-badge&labelColor=1c1c1e)](LICENSE)

[![iOS](https://img.shields.io/badge/iOS-16.0%2B-9a9a9f?style=flat-square&labelColor=1c1c1e)](#требования)
[![Arch](https://img.shields.io/badge/arch-arm64-9a9a9f?style=flat-square&labelColor=1c1c1e)](#установка)
[![Package](https://img.shields.io/badge/package-rootless-9a9a9f?style=flat-square&labelColor=1c1c1e)](#установка)
[![GPU](https://img.shields.io/badge/renderer-Metal-9a9a9f?style=flat-square&labelColor=1c1c1e)](#как-это-работает)

### [⬇ Скачать .deb](https://github.com/rom4ikg2000-lab/OriginLiquid/releases/latest) &nbsp;·&nbsp; [Статус проекта](Docs/STATUS.md) &nbsp;·&nbsp; [Как собрать](Docs/BUILD.md)

</div>

---

## Что это

OriginLiquid — rootless-твик для джейлбрейка iOS 16, который превращает фотографию на экране
блокировки в интерактивную поверхность: жидкость, стекло, упругое желе. Выбранная вами область
фотографии начинает преломлять саму себя — рисунок внутри капли реально изгибается, край
сжимается, появляются блики и контактная тень.

**Это не видео, не GIF и не зацикленная анимация.** Каждый кадр исходная текстура
пересэмплируется через аналитическую модель преломления на GPU. Ничего заранее не записано.

В комплекте идёт приложение-редактор **OriginLiquid Editor**: выбор фото, кадрирование, кисть
для области действия эффекта и библиотека тем. Все переключатели, ползунки и диагностика живут
там, где им место — в **Настройках**, отдельным разделом `Настройки → OriginLiquid`.

> Эффект вдохновлён внешним видом интерактивных обоев OriginOS (vivo). Код, шейдеры и алгоритмы
> написаны с нуля для iOS: оригинальный движок не портировался, ничего не заимствовано.

---

## Возможности

| | |
|---|---|
| 🫧 **7 эффектов** | Liquid Glass, Water Drop, Water Ripple, Jelly, Elastic, Soft Waves, Motion Parallax |
| 🖌 **Ручная маска** | кисть и ластик, размер, жёсткость, feather, инверсия, отмена/повтор, до 8 шагов истории |
| 📐 **Кадрирование** | aspect fill, масштаб и сдвиг, маска привязана к изображению, а не к экрану |
| 📱 **Реакция на наклон** | CoreMotion, low-pass фильтр, dead zone, гистерезис, адаптивная частота 12–60 Гц |
| 👆 **Реакция на касания** | волны от пальца в предпросмотре; на экране блокировки жесты не перехватываются |
| 🎚 **Параметры** | интенсивность, преломление, упругость, вязкость, амплитуда, блики, глубина |
| ⚙️ **Настройки в «Настройках»** | раздел `Настройки → OriginLiquid`: 26 пунктов, 6 групп, без респринга |
| 🔋 **Энергосбережение** | 0 fps в покое, датчики и рендер полностью выключаются при погашенном экране |
| 📦 **Темы** | несколько независимых тем, импорт/экспорт `.originliquid`, дублирование, переименование |
| 🛡 **Безопасность** | safe mode после двух прерванных инициализаций, деградация в «стоковые обои» при любой ошибке |

---

## Как это работает

```
Фотография → текстура GPU → маска области → физика (пружины + волны)
           → поле смещения → преломление → освещение → композит → Metal
```

- **Аналитическая поверхность.** Никаких height-field текстур и compute-проходов: капля — это
  сферический сегмент, волны — N аналитических кольцевых источников. CPU хранит только
  *источники* (центр, время, амплитуда), стоимость растёт от числа волн, а не от числа пикселей.
- **Отсечение по маске.** Фрагментный шейдер сначала читает маску и возвращает исходное
  изображение там, где эффекта нет. Для нарисованной области это убирает почти всю работу.
- **Один пайплайн.** Эффект выбирается по `uniform`, поэтому переключение в редакторе бесплатно.
- **sRGB сквозной.** Фильтрация и освещение считаются в линейном пространстве, кодирование
  делает железо.
- **Ни одного hook'а SpringBoard.** Жизненный цикл — публичные Darwin-уведомления, слой
  вставляется в *найденный* контейнер обоев с `userInteractionEnabled = NO`.

Подробнее: [ARCHITECTURE.md](Docs/ARCHITECTURE.md) · [PERFORMANCE.md](Docs/PERFORMANCE.md) ·
[PRIVATE_API.md](Docs/PRIVATE_API.md)

---

## Установка

### Требования

- iPhone с **iOS 16.x** (целевое устройство — iPhone X, `iPhone10,3` / `iPhone10,6`), arm64;
- джейлбрейк **rootless** (palera1n и совместимые) с установленным провайдером инъекции (ElleKit);
- **PreferenceLoader** — без него раздела в «Настройках» не будет (указан в `Depends`, ставится
  автоматически);
- файловый менеджер с доступом к `/var/jb` либо SSH.

### Способ 1 — пакетный менеджер (Sileo / Zebra / Filza)

1. Скачайте `.deb` со [страницы релизов](https://github.com/rom4ikg2000-lab/OriginLiquid/releases/latest).
2. Откройте файл в Filza → **Install** (или `dpkg -i` через SSH).
3. Respring.

### Способ 2 — SSH

```bash
scp com.originliquid.tweak_0.2.10_iphoneos-arm64.deb root@<iphone>:/var/mobile/
ssh root@<iphone>
dpkg -i /var/mobile/com.originliquid.tweak_0.2.10_iphoneos-arm64.deb
killall -9 SpringBoard
```

Пакет ставит ровно три объекта и ничего не пишет в системный раздел:

```
/var/jb/Library/MobileSubstrate/DynamicLibraries/OriginLiquid.dylib   (+ .plist фильтр)
/var/jb/Library/PreferenceBundles/OriginLiquidPrefs.bundle            (раздел в «Настройках»)
/var/jb/Applications/OriginLiquidEditor.app                           (редактор)
```

### Включение эффекта

Эффект на экране блокировки **по умолчанию выключен** — это осознанно, он зависит от
обнаружения приватного контейнера обоев.

1. **Настройки → OriginLiquid** → включите `Включить OriginLiquid`, `Эффект на экране
   блокировки` и `Экспериментальная интеграция`.
2. Откройте **OriginLiquid Editor** (кнопка `Открыть редактор` в том же разделе или иконка на
   домашнем экране).
3. Создайте тему → выберите фото → закрасьте область → **Готово**.
4. Заблокируйте устройство.

Изменения в «Настройках» подхватываются на **следующей** блокировке экрана — респринг не нужен,
SpringBoard перечитывает конфигурацию при смене состояния экрана.

Если контейнер не найден, эффект просто не появится, а обои останутся стоковыми — это штатное
поведение, а не сбой. Диагностика: **Настройки → OriginLiquid → Проверить совместимость** и
**Экспорт диагностики**.

### Удаление

```bash
dpkg -r com.originliquid.tweak
rm -rf /var/mobile/Library/OriginLiquid     # темы, конфиг, логи
```

---

## Статус проекта

Это **v0.2.10**. Шейдеры компилируются и слой привязывается — это подтверждено на устройстве.
0.2.7 показал следующую проблему:

```
20:49:44 [INFO]  renderer ready (pixelFormat=81, gpu=Apple A11 GPU)
20:49:45 [ERROR] wallpaper upload failed: Image decoding failed
20:49:45 [INFO]  layer attached to PBUIWallpaperView
```

`Image decoding failed` пришло изнутри `MTKTextureLoader` (там внутри ImageIO), хотя `UIImage`
уже создал `CGImage`. В теме при этом не было файла маски, а реализация биндила для `nil` тёмную
заглушку — coverage получался около 7%, то есть эффект был бы невидим даже с загруженными обоями.

В 0.2.8 загрузка обоев переписана на `CGBitmapContext` → `replaceRegion:` (тот же приём, что уже
использует `OLMaskEngine`), добавлена белая заглушка для маски и fail-safe: если обои не
декодировались, непрозрачный слой не вставляется в контейнер и экран блокировки остаётся нетронутым.

Предыстория — 0.2.7, первая версия, которая скомпилировала шейдеры на устройстве:

```
20:39:11 [SpringBoard:2092] [ERROR] shader compile failed (335.1 ms): ... unused variable 'aspect'
20:46:47 [SpringBoard:2092] [ERROR] shader compile failed (90.8 ms):  ... unused variable 'aspect'
20:48:05 [SpringBoard:2092] [ERROR] shader compile failed (88.3 ms):  ... unused variable 'aspect'
20:49:44 [SpringBoard:2171] [INFO] shader library compiled in 283.6 ms
20:49:45 [SpringBoard:2171] [INFO] layer attached to PBUIWallpaperView
```

Четыре падения, затем чистая компиляция и привязка слоя через секунду. Причина первых трёх — в
`Shaders/SoftWaves.metal:35`:

```metal
float3 normal = normalize(float3(-slope * 0.6f, 1.0f));   // два скаляра — так нельзя
```

`slope` — скаляр, значит это конструктор `float3` из двух скаляров. Metal принимает только
`float3(f)`, `float3(f,f,f)`, `float3(f2,f)` и `float3(f,f2)`. В логе при этом была видна только
безобидная `warning` про `aspect`: Metal отдаёт весь список диагностик одной строкой,
предупреждения первыми, и настоящая ошибка оставалась ниже. Теперь `Scripts/validate_shaders.py`
ловит оба класса ошибок **до** сборки пакета.

| Проверено | Как |
|---|---|
| Переносимое ядро (физика, фильтры, геометрия, автомат состояний) | `make -C Tests run` → **66 проверок, 0 ошибок** |
| Компиляция и линковка твика, приложения и PreferenceBundle (arm64) | Theos, `iPhoneOS16.5.sdk` |
| Ad-hoc подпись всех трёх бинарников | разбор Mach-O: `LC_CODE_SIGNATURE` присутствует |
| Rootless-раскладка пакета | `Scripts/verify_package.py` — все 10 файлов под `var/jb/` |
| Права на maintainer-скрипты | `postinst` / `prerm` / `postrm` — режим 0755 |
| Валидность `Root.plist` и совпадение ключей с кодом | 26 specifier'ов, 14 ключей, все пишут в `com.originliquid.tweak` |
| Структурная валидность шейдеров | `Scripts/validate_shaders.py`: 11 файлов, 738 строк, 27 функций |
| Исправление действительно попало в бинарник | побайтовый поиск в `.deb`: `float3(-slope * 0.6f * dir, 1.0f)` — 1, сломанной формы — 0 |

| Проверено на устройстве (iPhone X, iOS 16.7.16, A11, palera1n rootless) | |
|---|---|
| Установка `.deb` и загрузка твика в SpringBoard | да |
| Раздел `Настройки → OriginLiquid` и запись значений | да — конфиг доезжает до SpringBoard |
| Запуск приложения-редактора и создание `Themes/` | да |
| Поиск контейнера обоев на экране блокировки | да — `PBUIWallpaperView` |
| Получение Metal-устройства в SpringBoard | да — `Apple A11 GPU (apple4)` |
| Компиляция MSL в рантайме | да — 283.6 мс |
| Вставка слоя в контейнер обоев | да — `layer attached to PBUIWallpaperView` |

| Ещё не проверено | Почему |
|---|---|
| Загрузка обоев после перехода на ручной upload | в 0.2.7 падала с `Image decoding failed`; 0.2.8 исправлено, но на устройстве ещё не запускалось |
| Внешний вид эффекта | «слой привязан» ≠ «картинка правильная»; нужен скриншот с экрана блокировки |
| Frame time, батарея, память | только измерение на железе |

Отдельное известное ограничение: в приложении-редакторе `MTLCreateSystemDefaultDevice()` возвращает
`nil`, хотя в SpringBoard тот же вызов работает. Песочница, подпись, гонка и IOKit проверены и
исключены. Редактор деградирует аккуратно; CPU-превью — планируемый обход.

Полный и честный реестр: **[Docs/STATUS.md](Docs/STATUS.md)**.

---

## Сборка

```bash
# WSL / Linux + Theos
git clone https://github.com/rom4ikg2000-lab/OriginLiquid.git
cd OriginLiquid
THEOS=~/theos Scripts/build.sh          # debug  → packages/*.deb
THEOS=~/theos Scripts/build.sh final    # FINALPACKAGE=1
```

Юнит-тесты ядра (нужен только g++, Apple SDK не требуется). Запускать **внутри WSL** — бинарник
тестов собирается как ELF, и из Windows Git Bash он не запускается (`Error 193`):

```bash
make -C Tests run
```

Проверка готового пакета перед установкой (только стандартная библиотека Python, работает и на
Windows, и на Linux — `ar`/`dpkg` не нужны):

```bash
python Scripts/verify_package.py packages/com.originliquid.tweak_0.2.10_iphoneos-arm64.deb
```

Скрипт разбирает `ar`-архив, проверяет права на maintainer-скрипты, раскладку `var/jb`, наличие
`LC_CODE_SIGNATURE` у всех трёх бинарников, парсит `Root.plist` и сверяет каждый ключ с
`OLConfiguration`. Он появился потому, что «собралось» уже дважды не означало «работает».

Почему шейдеры компилируются в рантайме, а не в `.metallib`, и почему сборка идёт из
промежуточной папки без пробелов в пути — в [Docs/BUILD.md](Docs/BUILD.md).

---

## Документация

| Документ | О чём |
|---|---|
| [STATUS.md](Docs/STATUS.md) | что реально проверено, что нет, какие риски |
| [ARCHITECTURE.md](Docs/ARCHITECTURE.md) | устройство движка, конвейер кадра, физика, маски |
| [BUILD.md](Docs/BUILD.md) | окружение, сборка, подпись, проверка пакета |
| [PERFORMANCE.md](Docs/PERFORMANCE.md) | цели по fps/памяти/батарее и как их измерять |
| [COMPATIBILITY.md](Docs/COMPATIBILITY.md) | поддерживаемые iOS и джейлбрейки, что ломает эффект |
| [PRIVATE_API.md](Docs/PRIVATE_API.md) | реестр приватных имён и почему ни одно не является зависимостью |
| [DEVELOPMENT.md](Docs/DEVELOPMENT.md) | соглашения, как добавить эффект, отладка без Xcode |
| [TROUBLESHOOTING.md](Docs/TROUBLESHOOTING.md) | типовые проблемы и что смотреть |

---

## Ограничения

- Домашний экран, автоматическое выделение объектов и замена системных часов **не реализованы** —
  в интерфейсе их нет, вместо них ничего не «имитируется».
- Эффект на экране блокировки помечен как экспериментальный и выключен по умолчанию.
- Цели по батарее (1–3 п.п. в сутки) — инженерная задача, а не измеренный факт.
- Поддержка iOS 17 заявлена, но не тестировалась; iOS ≤ 15 и ≥ 18 движок отклоняет и остаётся
  выключенным.

---

## Лицензия

[MIT](LICENSE). Проект не связан с vivo и не содержит кода, ассетов или алгоритмов OriginOS;
совпадение названий эффектов — исключительно описательное.

<div align="center">
<sub>Сделано для iPhone X на iOS 16 · если сборка ведёт себя не так — откройте issue с отчётом
<code>Настройки → OriginLiquid → Экспорт диагностики</code></sub>
</div>

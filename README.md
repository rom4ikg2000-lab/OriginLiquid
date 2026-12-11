<div align="center">

<img src="Docs/banner.svg" alt="OriginLiquid" width="100%">

# OriginLiquid

**Интерактивные жидкие обои для экрана блокировки iOS 16**
*Interactive liquid wallpaper engine — real-time GPU refraction, elastic droplet physics, hand-painted effect masks*

[![Latest release](https://img.shields.io/github/v/release/rom4ikg2000-lab/OriginLiquid?style=for-the-badge&label=release&color=ff9a4d&labelColor=1c1c1e)](https://github.com/rom4ikg2000-lab/OriginLiquid/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/rom4ikg2000-lab/OriginLiquid/total?style=for-the-badge&color=ff9a4d&labelColor=1c1c1e)](https://github.com/rom4ikg2000-lab/OriginLiquid/releases)
[![License](https://img.shields.io/badge/license-MIT-9a9a9f?style=for-the-badge&labelColor=1c1c1e)](LICENSE)

[![iOS](https://img.shields.io/badge/iOS-16.0%2B-9a9a9f?style=flat-square&labelColor=1c1c1e)](#совместимость)
[![Arch](https://img.shields.io/badge/arch-arm64-9a9a9f?style=flat-square&labelColor=1c1c1e)](#установка)
[![Package](https://img.shields.io/badge/package-rootless-9a9a9f?style=flat-square&labelColor=1c1c1e)](#установка)
[![GPU](https://img.shields.io/badge/renderer-Metal-9a9a9f?style=flat-square&labelColor=1c1c1e)](#как-это-работает)

### [⬇ Скачать `.deb`](https://github.com/rom4ikg2000-lab/OriginLiquid/releases/latest) &nbsp;·&nbsp; [Статус проекта](Docs/STATUS.md) &nbsp;·&nbsp; [Как собрать](Docs/BUILD.md)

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
для области действия эффекта, настройка физики и библиотека тем.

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
- файловый менеджер с доступом к `/var/jb` либо SSH.

### Способ 1 — пакетный менеджер (Sileo / Zebra / Filza)

1. Скачайте `.deb` со [страницы релизов](https://github.com/rom4ikg2000-lab/OriginLiquid/releases/latest).
2. Откройте файл в Filza → **Install** (или `dpkg -i` через SSH).
3. Respring.

### Способ 2 — SSH

```bash
scp com.originliquid.tweak_0.1.0_iphoneos-arm64.deb root@<iphone>:/var/mobile/
ssh root@<iphone>
dpkg -i /var/mobile/com.originliquid.tweak_0.1.0_iphoneos-arm64.deb
killall -9 SpringBoard
```

Пакет ставит ровно два объекта и ничего не пишет в системный раздел:

```
/var/jb/Library/MobileSubstrate/DynamicLibraries/OriginLiquid.dylib   (+ .plist фильтр)
/var/jb/Applications/OriginLiquidEditor.app
```

### Включение эффекта

Эффект на экране блокировки **по умолчанию выключен** — это осознанно, он зависит от
обнаружения приватного контейнера обоев.

1. Откройте **OriginLiquid** с домашнего экрана.
2. Создайте тему → выберите фото → закрасьте область → **Готово**.
3. **Настройки** → включите `Enable OriginLiquid`, `Lock screen effect` и
   `Experimental integration`.
4. Заблокируйте устройство.

Если контейнер не найден, эффект просто не появится, а обои останутся стоковыми — это штатное
поведение, а не сбой. Диагностика: **Настройки → Проверить совместимость**.

### Удаление

```bash
dpkg -r com.originliquid.tweak
rm -rf /var/mobile/Library/OriginLiquid     # темы, конфиг, логи
```

---

## Статус проекта

Это **v0.1.0-dev**: движок, редактор и упаковка собраны и проверены на уровне сборки, но
**не протестированы на физическом устройстве** — в среде разработки не было iPhone.

| Проверено | Как |
|---|---|
| Переносимое ядро (физика, фильтры, геометрия, автомат состояний) | `make -C Tests run` → **61 проверка, 0 ошибок** |
| Компиляция и линковка твика и приложения (arm64) | Theos, `iPhoneOS16.5.sdk` |
| Ad-hoc подпись обоих бинарников | разбор Mach-O: `LC_CODE_SIGNATURE` присутствует |
| Rootless-раскладка пакета | `dpkg-deb --contents` |
| Структурная валидность шейдеров | `Scripts/validate_shaders.py` |

| Требует устройства | Почему |
|---|---|
| Компиляция MSL | на Linux нет Metal-компилятора; шейдеры собираются в рантайме |
| Привязка слоя к экрану блокировки | зависит от реального дерева представлений iOS 16 |
| Батарея, память, frame time | только измерение на железе |

Полный и честный реестр: **[Docs/STATUS.md](Docs/STATUS.md)**. Ни один пункт там не помечен
как проверенный на устройстве, потому что это было бы неправдой.

---

## Сборка

```bash
# WSL / Linux + Theos
git clone https://github.com/rom4ikg2000-lab/OriginLiquid.git
cd OriginLiquid
THEOS=~/theos Scripts/build.sh          # debug  → packages/*.deb
THEOS=~/theos Scripts/build.sh final    # FINALPACKAGE=1
```

Юнит-тесты ядра (нужен только g++, Apple SDK не требуется):

```bash
make -C Tests run
```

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
<code>Настройки → Экспорт диагностики</code></sub>
</div>

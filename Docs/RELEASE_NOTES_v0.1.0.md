## OriginLiquid v0.1.0-dev

Первая сборка: движок, редактор и rootless-пакет.

### Что внутри пакета

| Файл | Назначение |
|---|---|
| `OriginLiquid.dylib` + `.plist` | твик, инъекция только в `com.apple.springboard` |
| `OriginLiquidEditor.app` | приложение-редактор в `/var/jb/Applications` |

Один `.deb` — 139 КБ, ничего не пишет в системный раздел.

### Установка

```bash
scp com.originliquid.tweak_0.1.0_iphoneos-arm64.deb root@<iphone>:/var/mobile/
ssh root@<iphone>
dpkg -i /var/mobile/com.originliquid.tweak_0.1.0_iphoneos-arm64.deb
killall -9 SpringBoard
```

Либо открыть `.deb` в Filza → **Install**.

### Включение эффекта

1. Открыть **OriginLiquid** с домашнего экрана → создать тему → выбрать фото → закрасить область → **Готово**.
2. **Настройки** → `Enable OriginLiquid` + `Lock screen effect` + `Experimental integration`.
3. Заблокировать устройство.

Если контейнер обоев не найден — эффект не появится, обои останутся стоковыми. Это штатное поведение.

### Возможности

- 7 эффектов: Liquid Glass, Water Drop, Water Ripple, Jelly, Elastic, Soft Waves, Motion Parallax
- аналитическое преломление на GPU: изображение реально изгибается, без видео и GIF
- ручная маска: кисть/ластик, жёсткость, feather, инверсия, undo/redo
- реакция на наклон (CoreMotion) и касания в предпросмотре
- 0 fps в покое, полное выключение рендера и датчиков при погашенном экране
- библиотека тем, импорт/экспорт `.originliquid`
- safe mode после двух прерванных инициализаций

### ⚠️ Важно перед установкой

Сборка **не проверялась на физическом устройстве** — в среде разработки не было iPhone.
Проверено: 61 host-юнит-тест ядра, компиляция и линковка arm64, ad-hoc подпись обоих
бинарников, rootless-раскладка пакета, структурная валидность шейдеров.

Не проверено: компиляция Metal Shading Language на устройстве (на Linux нет Metal-компилятора,
шейдеры собираются в рантайме), привязка слоя к экрану блокировки, батарея, память, frame time.

Первый шаг после установки — **Настройки → Проверить совместимость**: этот экран компилирует
шейдерную библиотеку и показывает точную ошибку, если Metal её не примет.

Подробный реестр статусов: [`Docs/STATUS.md`](https://github.com/rom4ikg2000-lab/OriginLiquid/blob/main/Docs/STATUS.md)

# Changelog

## 0.2.11 — аудит довели до конца

0.2.10 закрыл восемь дефектов, но оставил три известных места и недочитанные контроллеры.
Доработал всё оставшееся.

### Исправлено после 0.2.10

1. **Чёрное превью в редакторе.** Раньше это был непрозрачный Metal-слой с `nil`-устройством.
   Добавлен настоящий CPU-рендер: CoreGraphics читает обои темы, рисует aspect-fill и применяет
   упрощённую линзу капли с параметрами проекта. С меткой `· CPU`, чтобы не выдавать результат за GPU-рендер. Рендер ограничен 500 px по длинной стороне, чтобы слайдеры не
   тормозили.
2. **`NSTimer` держал `OLPreviewView`.** Повторяющийся таймер с `target:self` создавал retain cycle
   и вид никогда не освобождался. Перешёл на block-версию со слабой ссылкой.
3. **Три контроллера не снимали наблюдателей** (`OLHome`, `OLThemes`, `OLEffects`). Добавлены
   `dealloc` с `removeObserver:self`.
4. **`OLZip` пропускал проверку CRC**, если сохранённое значение равно нулю — а это корректная
   контрольная сумма пустого entry. Теперь проверяется всегда.
5. **`deleteProject:` проверял путь через `hasPrefix:`** — `Themes_evil` тоже проходил. Теперь
   identifier проверяется на `/`, `\`, `.` и `..`, а родитель должен в точности совпадать с канонической папкой Themes.
6. **Документация.** `TROUBLESHOOTING.md` врал, что «проверить совместимость» печатает кандидатов —
   они идут в лог; раздел про чёрное превью переписан под CPU-fallback. В README убрано устаревшее
   «0.2.8 ещё не запускалось».

### Проверено

66/66 тестов ядра, валидатор шейдеров, `build.sh final`, `verify_package.py` (1 warning: нет
`preinst`). Побайтово в `.dylib` подтверждены новая проверка init-состояния, кандидаты обоев,
CRC и новая проверка пути удаления; в редакторе — CPU-рендер.

### Осталось неисправленным по существу

Только GPU-превью в приложении: Metal там возвращает `nil`, и это не обходится со стороны кода —
песочница, подпись, гонка и IOKit были исключены измерениями на устройстве. Вместо него работает
CPU-превью. Визуально ни один кадр эффекта на локскрине ещё не подтверждён.

## 0.2.10 — полный аудит на баги

Прошёл по всем 131 файлу: автоматические проверки, потом каждый исходник вручную. Исправлено 8
подтверждённых дефектов. Один из них был серьёзным и объяснял, почему рябь не появляется даже при
успешной привязке слоя.

### Исправлено

1. **`OLWaveSimulation.cpp` — рябь терялась.** `writeUniforms()` писал по одному entry на физический
   слот, но возвращал только число активных. Шейдер читает ровно `u.misc.x` записей **с индекса 0**.
   Две живые ряби в слотах 3 и 5 давали `count=2`, и шейдер брал пустые слоты 0 и 1 — ничего не
   рисовалось. Теперь активные источники уплотняются в начало, хвост зануляется. Добавлен
   регрессионный тест `testRippleUniformsArePacked`; всего **66 проверок, 0 ошибок**.
2. **`OLLifecycle.mm` — нет начального состояния.** Darwin-уведомления приходят только о будущих
   изменениях. После respring на заблокированном экране `_isLocked` оставался `NO` до следующего
   события, поэтому эффект не привязывался. Теперь при старте читается `notify_get_state()` для
   блокировки и затемнения.
3. **`OLRootListController.m` — кнопка «Открыть редактор» всегда врала.** `canOpenURL:` вызывается
   из Settings.app, а iOS требует `LSApplicationQueriesSchemes` в Info.plist **вызывающего** —
   добавить его в системное приложение нельзя. Проверка всегда возвращала `NO`. Теперь вызываем
   `openURL:` напрямую и показываем ошибку только по его completion handler.
4. **`OLProject.mm` — неполный manifest обнулял параметры.** Отсутствующий ключ давал
   `[nil floatValue] == 0`, то есть интенсивность/refraction/amplitude становились нулевыми и
   эффект отключался. Теперь значения сливаются с дефолтами с проверкой типа.
5. **`OLProjectStore.mm` — падение на битом `active.json`.** Корень JSON мог быть массивом;
   `d[@"identifier"]` посылал `objectForKeyedSubscript:` в NSArray и ронял процесс. Добавлена
   проверка типа.
6. **`OLProjectStore.mm` — падение при дублировании темы без обоев.** `nil.lastPathComponent`
   уходил в `stringByAppendingPathComponent:`. Теперь `nil` допустим.
7. **`OLMetalView.mm` — устаревший ориентир наклона.** `_lastTiltX/_lastTiltY` обновлялись только
   при пробуждении цикла, поэтому после остановки сравнение шло со старым значением. Теперь
   обновляются на каждом отсчёте датчика.
8. **`OriginLiquid.plist` — убраны диагностические цели.** Остался только `com.apple.springboard`;
   `com.apple.Preferences` и `com.apple.mobileslideshow` больше не инъектируются.

### Мелкое

* `restoreStock:` использует константу `OLThemeAppliedDarwinNotification` вместо хардкода.
* README: тесты надо запускать в WSL (собранный ELF не запускается из Git Bash, `Error 193`).

### Проверено

`make -C Tests run` в WSL → 66/66. `Scripts/validate_shaders.py` → 11 файлов, 738 строк.
`build.sh final` → успешно. `verify_package.py` → все проверки, 1 warning (нет `preinst`).

### Не исправлено

* Metal в приложении-редакторе по-прежнему `nil`; превью показывает часы на чёрном фоне.
* `OLZip`: entry с сохранённым CRC == 0 не проверяется на целостность — теоретически, но для
  наших архивов не актуально.
* `OLProjectStore.deleteProject:` проверяет путь через `hasPrefix:` — слабая проверка для
  враждебного manifest; на устройстве с root это не угроза, но оставляю на будущее.

## 0.2.9 — слой привязывался, но был не виден

Скриншот с устройства показал системную фотографию пользователя, хотя активная тема содержит
другую. Значит слой не перекрывал локскрин, хотя лог говорил `layer attached to UIImageView`.
Причина: `insertLayer:` добавлял слой **внутрь** найденной `UIImageView`, а настоящие обои
рисовались соседним вью сверху — эффект оказывался под ними.

### Исправлено

* `OLWallpaperAdapter.insertLayer:` — слой вставляется `insertSubview:aboveSubview:` **в супервью**
  найденного контейнера, сразу над ним. Так он остаётся над обоями, но под часами и виджетами,
  которые система добавляет позже.
* `findLockScreenWallpaperContainer` — логирует всех подходящих кандидатов с классом, глубиной,
  frame и score. На устройстве без пароля победитель был `UIImageView score 34`, а в другом прогоне
  `PBUIWallpaperView score 108`; теперь иерархия видна в логе.

### Не решено

Превью в приложении по-прежнему показывает часы и чёрный фон: `MTLCreateSystemDefaultDevice()`
там возвращает `nil`. Это отдельная задача — CPU-превью.

## 0.2.8 — подтверждено на устройстве

Прогон после установки 0.2.8:

```
07:50:52 evaluate attach (screen on): locked=1 blanked=0 shouldAttach=1
07:50:53 wallpaper container found: UIImageView (score 34)
07:50:53 shader library compiled in 2.7 ms
07:50:53 renderer ready (pixelFormat=81, gpu=Apple A11 GPU)
07:50:53 wallpaper uploaded 1827x2436 (17.0 MB)
07:50:53 engine visible
07:50:53 layer attached to UIImageView
```

`wallpaper uploaded` появилась — в 0.2.7 на этом месте была ошибка `Image decoding failed`.
Ручная загрузка через `CGBitmapContext` работает, даунскейл до 2436 px работает, повторная
компиляция шейдеров из кэша занимает 2.7 мс вместо 283 мс.

Открытый вопрос: контейнеровщик нашёл `UIImageView (score 34)`, а не `PBUIWallpaperView (score 108)`,
как в предыдущем прогоне. На тестовом устройстве нет Face ID и пароля, поэтому иерархия экрана
блокировки другая. Слой вставляется как сабвью этой UIImageView — это может быть именно то, что
нужно (поверх обоев, под часами), а может быть view, который позже перекрывается. Решает скриншот.

## 0.2.8 — шейдеры работают, обои не грузились

0.2.7 закрыл компиляцию и привязку слоя. Следующий лог показал следующий слой:

```
20:49:44 [INFO]  renderer ready (pixelFormat=81, gpu=Apple A11 GPU)
20:49:45 [ERROR] wallpaper upload failed: Image decoding failed
20:49:45 [ERROR] wallpaper load failed: Image decoding failed
20:49:45 [INFO]  engine visible
20:49:45 [INFO]  layer attached to PBUIWallpaperView
```

`Image decoding failed` — не наше сообщение, это пришло изнутри `MTKTextureLoader`. Он внутри себя
дёргает ImageIO, и в SpringBoard тот вызов падает, хотя `UIImage` спокойно создал `CGImage`.

При этом в теме вообще не было файла маски:

```
manifest.json  thumbnail.jpg  wallpaper.jpg
```

А в заголовке `OLMetalRenderer.h` написано: `nil means "no mask" (full-image effect)` — но в
`renderWithUniforms:` для `nil` биндилась тёмная `{18,18,20}` заглушка. Это даёт `mask ≈ 0.07`
и coverage около нуля. То есть даже с загруженными обоями эффект был бы невидим.

### Исправлено

* **`OLMetalRenderer.mm`** — `MTKTextureLoader newTextureWithCGImage:` заменён на ручную загрузку:
  `CGBitmapContext` → `CGColorSpaceCreateDeviceRGB` → `replaceRegion:` в `BGRA8Unorm_sRGB`.
  Это тот же приём, который уже используется в `OLMaskEngine` для маски. Никакого ImageIO.
* **`OLMetalRenderer.mm`** — `downscaledImage:` теперь всегда перерисовывает изображение, даже если
  уменьшение не нужно: `UIImage.CGImage` игнорирует EXIF-поворот, а перерисовка через UIKit его
  нормализует. Попутно нормализуется цветовое пространство.
* **`OLMetalRenderer.mm`** — две отдельные заглушки: тёмная для обоев и **белая** для маски.
  Белая восстанавливает обещанный контракт `nil = эффект везде`.
* **`OLMetalView` / `OLController.mm`** — fail-safe: если обои не декодировались, слой **не**
  вставляется в контейнер. Слой непрозрачный (`alpha=1`), и без этой проверки экран блокировки
  покрывался бы тёмным прямоугольником.

### Проверено до публикации

* `build.sh final` — успешно, пакет `0.2.8`.
* `verify_package.py` — все проверки пройдены, 1 warning (нет `preinst`).
* Побайтовый поиск в `.dylib`: новые сообщения об ошибках на месте, `newTextureWithCGImage`
  отсутствует, fail-safe-строка найдена в UTF-16LE (тире в тексте).

### Не проверено

Ни один кадр ещё не подтверждён визуально. 0.2.8 нужно установить и посмотреть, появится ли
`wallpaper uploaded WxH` и сам эффект на экране блокировки.

## 0.2.7 — confirmed on device

The device run that closed the loop:

```
20:39:11 [SpringBoard:2092] [ERROR] shader compile failed (335.1 ms): ... unused variable 'aspect'
20:46:47 [SpringBoard:2092] [ERROR] shader compile failed (90.8 ms):  ... unused variable 'aspect'
20:48:05 [SpringBoard:2092] [ERROR] shader compile failed (88.3 ms):  ... unused variable 'aspect'
20:49:44 [SpringBoard:2171] [INFO] shader library compiled in 283.6 ms
20:49:45 [SpringBoard:2171] [INFO] layer attached to PBUIWallpaperView
```

Four failures, then a clean compile and an attach one second later. The old lines *still* show only
the `unused variable` warning — that is the 0.2.6 binary, and it is exactly the masking this release
removes. The 0.2.7 process has no warning at all.

Not yet claimed: that the frame looks right. Attached means the layer is in the hierarchy; the
picture itself still needs a screenshot from the lock screen.

## 0.2.7 — the shader never compiled, and the log hid why

0.2.6 finally got the whole pipeline running inside SpringBoard and stopped at the last step:

```
20:39:40 evaluate attach (screen on): locked=1 blanked=0 shouldAttach=1
20:39:47 wallpaper container found: PBUIWallpaperView (score 108)
20:39:48 [ERROR] engine setup failed: program_source:348:17: warning: unused variable 'aspect'
```

GPU device obtained, wallpaper container discovered, runtime MSL compilation attempted — and
rejected. The message shown is a **warning**, which cannot fail a compile on its own. Metal returns
its entire diagnostic list as one string, warnings first, so the single-line log was showing the
first entry and hiding the real error below it.

Reading the sources by hand found the actual error, and it had nothing to do with `aspect`:

```metal
// Shaders/SoftWaves.metal:35
float3 normal = normalize(float3(-slope * 0.6f, 1.0f));
```

`slope` is a scalar, so that is a **two-scalar** `float3` constructor. Metal only accepts
`float3(f)`, `float3(f,f,f)`, `float3(f2,f)` and `float3(f,f2)`. Every other `float3(vector, scalar)`
in the shaders is legal; this was the only one passing two scalars.

### Fixed

* **`Shaders/SoftWaves.metal`** — the normal now tilts along the wave direction:
  `float3(-slope * 0.6f * dir, 1.0f)`. This is also the physically correct axis, since `dir` is the
  direction the wave travels.
* **`Shaders/WaterDrop.metal`** — removed the dead `const float aspect` in `ol_water_drop_apply`.
  The aspect correction already happens inside `ol_dropletSpace`; the duplicate was never read.
* **`Core/OLLogger.mm`** — multi-line messages now get the timestamp and `process:pid` tag on every
  line, not just the first. Any diagnostic after line one used to land in the log unattributed, so
  grepping for `SpringBoard` showed the harmless warning and skipped the error.
* **`Engine/Renderer/OLShaderLibrary.mm`** — a compile failure now expands every
  `program_source:LINE:COL` reference into numbered source context, is logged in full, and is
  written to `Logs/shader-compile.log`. A library returned *together with* a diagnostics object is
  now treated as success instead of being thrown away.

### Added

* **`Scripts/validate_shaders.py`** grew two checks that would have caught both defects before the
  build: vector-constructor arity (type-aware, so `float3(float2, float)` stays legal) and dead
  local variables. Verified by reintroducing both bugs into a scratch copy — the validator reports
  `SoftWaves.metal:38` and `WaterDrop.metal:38` and exits non-zero.

### Honest status

This is the first release whose fix is *provable on paper* rather than hopeful: the error class is
now mechanically detected before packaging. It is still not proof of a working effect. What 0.2.7
has to show on device is `shader library compiled in N ms` followed by
`layer attached to PBUIWallpaperView`.

## 0.2.6 — the IOKit probe was measuring nothing

0.2.5 produced a negative result worth more than a positive one:

```
[SpringBoard:2013] io probe (springboard): 0 IOAccelerator service(s)
[SpringBoard:2013] gpu probe (springboard): device ok via MTLCreateSystemDefaultDevice
```

SpringBoard sees **zero** IOAccelerator services and still gets a working GPU. `IOServiceMatching`
compares class names exactly and does not match subclasses, and on iOS the concrete driver class
is `AGXAccelerator`. A name that returns 0 everywhere cannot be compared.

### Fixed

* The IOKit probe tries `AGXAccelerator`, `IOAccelerator`, `IOGPU` and `IOGPUDevice` and logs a
  count per name. Noise names return 0 everywhere; the useful name returns >0 in one process and
  0 in another.

### Note on the previous run

No app-side probe exists for 0.2.5 - only SpringBoard restarted after that install - so that
comparison had a single side. The release notes now say so, and the next run has to launch
Settings, Photos and the companion app before the log means anything.

## 0.2.5 — ask IOKit directly, because Metal is not the one refusing

0.2.4 removed the last two suspects:

| | SpringBoard | OriginLiquidEditor |
|---|---|---|
| `codesign` | `0x2600100f` valid=1 platform=1 signed=1 | `0x2600100f` - identical |
| `MTLCreateSystemDefaultDevice` address | `0x1c561f760` | `0x1c561f760` - identical |
| Metal | ok | nil |

Same function at the same address, same signature flags, same sandbox, different result. So the
refusal happens inside Metal, while it tries to open the GPU service through IOKit. This release
stops asking Metal and asks IOKit.

### Added

* `OLProbeIOAccelerator` walks `IOServiceMatching("IOAccelerator")`, reports how many services
  this process can see, the first service class, and the `kern_return_t` from `IOServiceOpen`.
  That separates three diagnoses that look identical from outside: no service visible at all (an
  IOKit or entitlement wall), service visible but not permitted (a specific entitlement is
  needed), service visible and openable (Metal's own internal check is what fails).
* `IOKit` added to the framework lists of all three targets.

### Note

`IOServiceOpen` is attempted with user client type 0, which is not what Metal uses, so success
proves little. The error code does: not-permitted and no-such-type are different answers.

## 0.2.4 — the sandbox theory is dead; measure the signature and a stock app

0.2.3 disproved its own hypothesis. The companion app is already running unsandboxed - identical
to SpringBoard on every sandbox indicator - and still gets `device nil`:

| | SpringBoard | OriginLiquidEditor |
|---|---|---|
| `HOME` | `/var/mobile` | `/var/mobile` |
| `APP_SANDBOX_CONTAINER_ID` | `(none)` | `(none)` |
| `/var/mobile/Library/Preferences` | 365 entries, readable | 365 entries, readable |
| Metal | `ok` - Apple A11 GPU (apple4) | `nil` |

`no-sandbox` stays because it is harmless, but it was not the cause.

### Added

* **Code-signing flags in the probe.** `csops(CS_OPS_STATUS)` is read and logged as
  `valid` / `platform` / `signed` / `hard`. Signature identity is now the only known difference
  between the two processes, so it is measured rather than assumed.
* **A third data point from a stock app.** The injection filter temporarily also matches
  `com.apple.Preferences` and `com.apple.mobileslideshow`. In those processes the tweak installs
  no hooks and attaches nothing - it writes one probe line and returns. This answers whether Metal
  works in a normal app on this device at all, which separates "our bundle is abnormal" from
  "nothing non-platform can have a Metal device here".

### Fixed

* `OriginLiquid.plist` briefly carried `//` comments in the OpenStep filter. CoreFoundation's
  old-style parser is not reliable about those, and a filter that fails to parse means the tweak
  never loads. Comments removed; the reasoning lives here instead.
* The constructor no longer starts the lock screen controller in every process it is injected
  into. It checks for SpringBoard first, which was already the intent but was not enforced.

### Temporary

* The two stock-app filter entries are diagnostic only and will be removed once the GPU question
  is settled.

## 0.2.3 — the app was sandboxed, and the GPU is behind that wall

The 0.2.2 probe produced a clean split at the same uid (501):

| process | bundle | Metal |
|---|---|---|
| SpringBoard | `/System/Library/CoreServices/SpringBoard.app` | `device ok` — **Apple A11 GPU (apple4)** |
| OriginLiquidEditor | `.../procursus/Applications/OriginLiquidEditor.app` | `device nil`, also at +1 s and +3 s |

Same GPU, same user, `Metal.framework` dlopens in both, no race. So the hardware was never the
problem: the app process is the problem.

### Root cause (hypothesis with a mechanism)

The app declared `com.apple.private.security.no-container` but **not**
`com.apple.private.security.no-sandbox`. These are different things: `no-container` drops the data
container and keeps a sandbox profile; the resulting profile does not grant the IOKit user client
that Metal needs to open the GPU. SpringBoard, which runs unsandboxed as a platform application,
gets the device. This app does not.

`com.apple.private.security.no-sandbox` is now declared, so the app runs in the same unsandboxed
state as a system app.

### Added

* The probe now records **whether the process is sandboxed**: `HOME`,
  `APP_SANDBOX_CONTAINER_ID`, and whether `/var/mobile/Library/Preferences` is listable. A
  containerised app reports a container id and gets `DENIED`; an unsandboxed one lists the
  directory. That is the variable this release changes, so it must be visible in the log.

## 0.2.2 — isolate the GPU failure instead of guessing at it

The 0.2.1 log settled one question and raised a harder one:

```
[OriginLiquidEditor:1799] [ERROR] no Metal device: no device and no MTLCopyAllDevices symbol
```

So the failure is in the companion app, not in SpringBoard — and the fallback added in 0.2.1 was
useless, because `MTLCopyAllDevices` does not exist on iOS at all. It is a macOS symbol. That
fallback is kept for macOS-shaped processes but no longer pretended to be an iOS solution.

### Added

* **A GPU environment probe, logged once per process.** At SpringBoard start and again at app
  launch it records: `uid`, `bundlePath`, whether `Metal.framework` dlopens, whether
  `MTLCopyAllDevices` exists, and what the device lookup returns. One log file now shows whether
  the GPU is reachable in SpringBoard as well as in the app — the difference between "this app is
  broken" and "the driver is broken", which no amount of code reading can settle.
* **Two delayed re-probes** (at +1 s and +3 s) when the first lookup fails. This separates a race
  with the GPU service from a permanent failure, without blocking any thread.

### Not changed, deliberately

* `app/entitlements.plist` still carries `platform-application`. It looked like a suspect, but
  SpringBoard itself runs as a platform application and renders through the same GPU stack, so the
  entitlement cannot be what denies Metal. Changing it risked breaking a launch path that
  currently works, for no mechanism.

## 0.2.1 — the log finally says which process is talking

v0.2.0 installed correctly and the tweak loaded into SpringBoard, but the first device log
contained `[ERROR] no Metal device` with no way to tell whether it came from SpringBoard or from
the companion app — and no way to tell whether the GPU was actually unavailable. This release is
about closing that hole, plus one attempt at fixing the failure outright.

### Added

* **Every log line now carries `process:pid`.** `[SpringBoard:184]` vs `[OriginLiquidEditor:912]`
  is the difference between "the tweak cannot render" and "the preview cannot render", and v0.2.0
  could not tell them apart.
* **GPU acquisition has a fallback.** `MTLCreateSystemDefaultDevice()` can return nil inside a
  jailbreak-injected process while the hardware is healthy. `OLCompatibility
  +defaultDeviceWithMethod:` now retries through `MTLCopyAllDevices()`, resolved with `dlsym` so a
  platform without the symbol still links. The method that succeeded is logged.
* **The compatibility report describes the GPU** instead of printing a bare `metal: 0/1`: the
  device name, the highest supported Apple GPU family, and `isLowPower`.
* **`build.sh` refuses to build when the four version numbers disagree.** 0.2.0 shipped with
  `OL_VERSION_STRING` still reading `0.1.0-dev`, so the diagnostics report named the wrong build.

### Fixed

* Compatibility check no longer hands a nil device to the shader library and reports a misleading
  "compile failed" — it says `shader library: SKIPPED - no Metal device (reason)`.
* `build.sh` wrote CRLF into `control`, which Theos rejects with
  `control file contains Windows/Macintosh line endings`. Sources are now normalised to LF.

### Note on the device

The lock screen effect still does not attach with default settings, by design: it requires
`Экспериментальная интеграция` to be switched on, and the 0.2.0 log shows
`evaluate attach ... shouldAttach=0` on every lock, which is correct behaviour for that setting.

## 0.2.0 — settings where they belong, and an app that opens

Everything here came out of the first device run of 0.1.0. Three of the five items are bug fixes
for defects that were reported from the phone, not from tests.

### Fixed

* **The companion app no longer crashes on launch.** The device log showed
  `NSLayoutConstraintIsPotentiallyDanglyInContainer`: a constraint between the preview card and
  the root view was activated while the card was still detached. The card is now added to its
  stack view before any constraint touches it.
* **The app icon is real.** 0.1.0 shipped without `CFBundleIcons`, so iOS drew the generic white
  placeholder. Three PNGs (`60x60@2x`, `60x60@3x`, 1024) are now generated at build time by
  `Scripts/make_icon.py` — a dependency-free PNG writer, so the build works on a machine with no
  Pillow and no ImageMagick.
* **`uicache` runs in `postinst`**, so the app is registered with LaunchServices immediately
  instead of after the next respring.

### Added

* **A real PreferenceBundle: `Settings → OriginLiquid`.** 26 specifiers in 6 groups — master
  switch, lock-screen toggle, motion and touch toggles, performance profile picker, adaptive FPS /
  idle freeze / Low Power Mode switches, four sliders (tilt sensitivity, effect intensity,
  refraction, physics damping), a logging switch, and six action buttons (open editor, reload
  configuration, compatibility check, export diagnostics, restore stock wallpaper, reset
  settings). Installed to `/var/jb/Library/PreferenceBundles`, `preferenceloader` declared as a
  dependency.
* **One settings store, three processes.** Configuration moved from a JSON file to CFPreferences
  domain `com.originliquid.tweak`, which is the only store that the Settings pane, SpringBoard and
  the companion app can all read and write. The old JSON path is deleted by `postinst` on upgrade.
  Every preference cell posts `com.originliquid.config.changed`, and SpringBoard re-reads the
  configuration on each lock-state change, so toggling a switch takes effect on the next lock
  without a respring.
* `originliquid://` URL scheme, so the Settings pane can open the editor directly.
* `Scripts/verify_package.py` — a standard-library-only static verifier for the `.deb`. It parses
  the `ar` archive, checks every maintainer script is executable, confirms all payload is under
  `var/jb/`, verifies `LC_CODE_SIGNATURE` on all three Mach-O binaries, parses `Root.plist` and
  cross-checks every specifier key against `OLConfiguration`. It exists because "it built" has
  twice not meant "it works".

### Changed

* The companion app is now explicitly an **editor** — photo import, mask painting, crop, theme
  library. All toggles live in the Settings pane. The app's own Settings tab is a labelled mirror
  that says so at the top.
* `Version: 0.2.0`; `Depends: firmware (>= 16.0), preferenceloader`; `Recommends: mobilesubstrate`.

### Known limitations

* Unchanged from 0.1.0: the Metal shaders have still never been through an Apple Metal compiler.
  The first device run must confirm `newLibraryWithSource:` accepts them.

## 0.1.0 — first development build

### Added

* Rootless Theos tweak (`com.originliquid.tweak`) injecting into SpringBoard only.
* Companion app `OriginLiquidEditor` installed to `/var/jb/Applications`.
* Metal engine: single full-screen pass, sRGB pipeline, runtime-compiled shader library, one
  320-byte uniform blob, no per-frame allocation.
* Seven effects: Liquid Glass, Water Drop, Water Ripple, Jelly, Elastic, Soft Waves,
  Motion Parallax. Water Drop uses an analytic spherical cap with lens magnification, rim
  compression, Fresnel edge, key-light specular and a contact shadow.
* Physics: damped springs for tilt and droplet bulge, up to 8 analytic ripple sources,
  substepped integration, huge-dt protection, energy-based idle detection.
* CoreMotion input with low-pass filtering, dead zone, hysteresis, sensitivity and an adaptive
  sampling rate (12 Hz idle → 60 Hz active).
* Mask engine: single-channel bitmap, soft brush and eraser with gap-free interpolation,
  feathering, invert, clear, bounded undo history, PNG persistence, `r8Unorm` upload.
* Editor: full-screen preview with decorative clock, Wallpaper / Effects / Area / Physics / Clock
  panels, photo import from Photos and Files, crop (zoom/pan), mask painting.
* Theme library: create, edit, duplicate, rename, delete, apply, export and import
  `.originliquid` ZIP containers with CRC verification and path validation.
* Configuration: atomic JSON writes, versioning, corruption quarantine, cross-process reload via
  Darwin notification (no respring).
* Performance policy: adaptive FPS, idle freeze (0 fps at rest), dynamic resolution, thermal and
  Low Power Mode handling, complete shutdown on screen off.
* Safety: crash guard with safe mode after two interrupted initialisations, Metal/shader/config
  validation, duplicate-layer protection, graceful degradation to the stock wallpaper.
* Diagnostics: engine state, FPS, frame time, ripple count, texture memory, thermal state,
  shader compile log, exportable report.
* Host unit tests for the portable core (61 checks).
* Documentation: architecture, build, compatibility, performance, private API register,
  troubleshooting, status ledger.

### Known limitations

* The Metal shaders have never been compiled by an Apple Metal compiler (none available on the
  build host) — first device run must confirm `newLibraryWithSource:` accepts them.
* Lock screen integration is experimental and disabled by default; it depends on runtime
  discovery of a private wallpaper container.
* No home screen effect, no automatic object segmentation, no system clock replacement.
* Battery, memory and frame time targets are engineering goals, not measurements.

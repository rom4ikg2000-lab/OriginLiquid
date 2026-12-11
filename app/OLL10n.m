// OLL10n.m

#import "OLL10n.h"

BOOL OLUsesRussian(void) {
    static BOOL ru = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *lang = [NSLocale preferredLanguages].firstObject ?: @"en";
        ru = [lang hasPrefix:@"ru"];
    });
    return ru;
}

static NSDictionary<NSString *, NSArray<NSString *> *> *OLTable(void) {
    static NSDictionary *t = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // key : @[ russian, english ]
        t = @{
            @"tab.home": @[@"Главная", @"Home"],
            @"tab.themes": @[@"Темы", @"Themes"],
            @"tab.effects": @[@"Эффекты", @"Effects"],
            @"tab.settings": @[@"Настройки", @"Settings"],

            @"home.subtitle": @[@"Движок интерактивных жидких обоев", @"Interactive Liquid Wallpaper Engine"],
            @"home.current": @[@"Текущая тема", @"Current Theme"],
            @"home.no_theme": @[@"Тема не выбрана", @"No theme selected"],
            @"home.new_theme": @[@"Создать тему", @"New Theme"],
            @"home.edit": @[@"Редактировать", @"Edit"],
            @"home.apply": @[@"Применить", @"Apply"],
            @"home.library": @[@"Библиотека", @"Library"],
            @"home.status": @[@"Состояние", @"Status"],
            @"home.status_tweak": @[@"Твик", @"Tweak"],
            @"home.status_lockscreen": @[@"Экран блокировки", @"Lock Screen"],
            @"home.status_engine": @[@"Движок", @"Engine"],
            @"home.status_fps": @[@"Частота кадров", @"Frame rate"],
            @"home.enabled": @[@"включён", @"enabled"],
            @"home.disabled": @[@"выключен", @"disabled"],
            @"home.not_attached": @[@"не подключён", @"not attached"],
            @"home.experimental_off": @[@"экспериментальная интеграция выключена", @"experimental integration off"],

            @"themes.title": @[@"Темы", @"Themes"],
            @"themes.empty": @[@"Нет сохранённых тем.\nСоздайте первую тему.", @"No saved themes yet.\nCreate your first theme."],
            @"themes.rename": @[@"Переименовать", @"Rename"],
            @"themes.duplicate": @[@"Дублировать", @"Duplicate"],
            @"themes.delete": @[@"Удалить", @"Delete"],
            @"themes.export": @[@"Экспортировать", @"Export"],
            @"themes.import": @[@"Импортировать", @"Import"],
            @"themes.apply": @[@"Применить", @"Apply"],
            @"themes.applied": @[@"Применено", @"Applied"],
            @"themes.delete_confirm": @[@"Удалить тему?", @"Delete theme?"],
            @"themes.import_failed": @[@"Не удалось импортировать тему", @"Could not import theme"],

            @"editor.cancel": @[@"Отмена", @"Cancel"],
            @"editor.done": @[@"Готово", @"Done"],
            @"editor.wallpaper": @[@"Обои", @"Wallpaper"],
            @"editor.effects": @[@"Эффекты", @"Effects"],
            @"editor.area": @[@"Область", @"Area"],
            @"editor.physics": @[@"Физика", @"Physics"],
            @"editor.clock": @[@"Часы", @"Clock"],
            @"editor.import_photos": @[@"Импорт из Фото", @"Import from Photos"],
            @"editor.import_files": @[@"Импорт из Файлов", @"Import from Files"],
            @"editor.zoom": @[@"Масштаб", @"Zoom"],
            @"editor.pan_x": @[@"Сдвиг по X", @"Pan X"],
            @"editor.pan_y": @[@"Сдвиг по Y", @"Pan Y"],
            @"editor.paint_mask": @[@"Нарисовать область", @"Paint area"],
            @"editor.clear_mask": @[@"Очистить", @"Clear"],
            @"editor.invert_mask": @[@"Инвертировать", @"Invert"],
            @"editor.mask_hint": @[@"Проведите кистью по нужной области для создания динамического эффекта", @"Brush over the area that should become dynamic"],
            @"editor.mask_empty": @[@"Область не задана — эффект применяется ко всему изображению", @"No area painted — the effect applies to the whole image"],
            @"editor.clock_note": @[@"Часы в предпросмотре декоративные. Системные часы Apple не заменяются.", @"The preview clock is decorative. The system clock is not replaced."],
            @"editor.preview_label": @[@"ПРЕДПРОСМОТР", @"PREVIEW"],
            @"editor.saved": @[@"Сохранено", @"Saved"],

            @"mask.brush": @[@"Кисть", @"Brush"],
            @"mask.eraser": @[@"Ластик", @"Eraser"],
            @"mask.size": @[@"Размер", @"Size"],
            @"mask.hardness": @[@"Жёсткость", @"Hardness"],
            @"mask.undo": @[@"Отменить", @"Undo"],
            @"mask.redo": @[@"Повторить", @"Redo"],

            @"param.intensity": @[@"Интенсивность", @"Intensity"],
            @"param.refraction": @[@"Преломление", @"Refraction"],
            @"param.elasticity": @[@"Упругость", @"Elasticity"],
            @"param.viscosity": @[@"Вязкость", @"Viscosity"],
            @"param.amplitude": @[@"Амплитуда", @"Amplitude"],
            @"param.highlight": @[@"Блики", @"Highlights"],
            @"param.depth": @[@"Глубина", @"Depth"],
            @"param.feather": @[@"Смягчение края", @"Edge feather"],
            @"param.sensitivity": @[@"Чувствительность", @"Sensitivity"],
            @"param.damping": @[@"Затухание", @"Damping"],

            @"effect.0": @[@"Liquid Glass", @"Liquid Glass"],
            @"effect.1": @[@"Water Drop", @"Water Drop"],
            @"effect.2": @[@"Water Ripple", @"Water Ripple"],
            @"effect.3": @[@"Jelly", @"Jelly"],
            @"effect.4": @[@"Elastic", @"Elastic"],
            @"effect.5": @[@"Soft Waves", @"Soft Waves"],
            @"effect.6": @[@"Motion Parallax", @"Motion Parallax"],

            @"settings.behaviour": @[@"Поведение", @"Behaviour"],
            @"settings.performance": @[@"Производительность", @"Performance"],
            @"settings.enable": @[@"Включить OriginLiquid", @"Enable OriginLiquid"],
            @"settings.lockscreen": @[@"Эффект на экране блокировки", @"Lock screen effect"],
            @"settings.experimental": @[@"Экспериментальная интеграция", @"Experimental integration"],
            @"settings.experimental_note": @[@"Добавляет слой в найденный контейнер обоев. Требует проверки на устройстве.", @"Adds a layer to the discovered wallpaper container. Requires on-device testing."],
            @"settings.motion": @[@"Реакция на наклон", @"Motion response"],
            @"settings.touch": @[@"Реакция на касания (редактор)", @"Touch response (editor)"],
            @"settings.adaptive": @[@"Адаптивная частота кадров", @"Adaptive frame rate"],
            @"settings.idle": @[@"Остановка в покое", @"Idle freeze"],
            @"settings.lowpower": @[@"Учитывать режим энергосбережения", @"Respect Low Power Mode"],
            @"settings.debug": @[@"Журналирование", @"Debug logging"],
            @"settings.profile": @[@"Профиль", @"Profile"],
            @"profile.0": @[@"Экономия", @"Battery Saver"],
            @"profile.1": @[@"Сбалансированный", @"Balanced"],
            @"profile.2": @[@"Производительность", @"Performance"],
            @"profile.3": @[@"Максимум (эксп.)", @"Maximum (exp.)"],
            @"settings.tools": @[@"Диагностика", @"Diagnostics"],
            @"settings.reload": @[@"Перечитать конфигурацию", @"Reload configuration"],
            @"settings.compat": @[@"Проверить совместимость", @"Check compatibility"],
            @"settings.diagnostics": @[@"Экспорт диагностики", @"Export diagnostics"],
            @"settings.reset": @[@"Сбросить настройки", @"Reset settings"],
            @"settings.disable_engine": @[@"Отключить движок", @"Disable engine"],
            @"settings.restore": @[@"Восстановить стандартные обои", @"Restore stock wallpaper"],
            @"settings.saved": @[@"Настройки сохранены", @"Settings saved"],
            @"settings.copied": @[@"Скопировано в буфер", @"Copied to clipboard"],

            @"common.on": @[@"Вкл", @"On"],
            @"common.off": @[@"Выкл", @"Off"],
            @"common.close": @[@"Закрыть", @"Close"],
            @"common.error": @[@"Ошибка", @"Error"],
            @"common.ok": @[@"OK", @"OK"],
        };
    });
    return t;
}

NSString *OLL(NSString *key) {
    NSArray *pair = OLTable()[key];
    if (!pair) return key;
    return OLUsesRussian() ? pair[0] : pair[1];
}

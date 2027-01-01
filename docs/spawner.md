# Работа со спавнером

В меню спавна остаётся один пункт Metrostroi. По умолчанию он открывает MEL. Чтобы открывать штатное окно, в разделе **Утилиты → Metrostroi → MEL** установите флажок **Штатный спавнер Metrostroi**. Снимите его, чтобы вернуться к MEL. Выбор сохраняется на клиенте каждого игрока и действует со следующего открытия спавнера. В консоли тот же переключатель доступен через `metrostroi_ext_use_stock_spawner` (`0` — MEL, `1` — штатное окно).

## Совместимость с Metrostroi

- Сторонние аддоны могут по-прежнему вызывать штатный `gmod_train_spawner:SpawnFunction` или отправлять `MetrostroiTrainSpawner`. После загрузки сущностей MEL запоминает зарегистрированный обработчик и направляет открытие в выбранное окно. Если исходного обработчика нет, открывается MEL. В Garry’s Mod у сообщения один получатель. Поздняя замена через `net.Receive` сторонним аддоном может изменить это поведение.
- Штатное окно использует инструмент `train_spawner` и сообщение `train_spawner_open`. MEL использует `train_spawner_ext` и `train_spawner_open_ext`. Сообщения о лимитах и числе вагонов обрабатывает Metrostroi.
- В `MetrostroiSpawnerUpdate(wagon, settings)` штатный инструмент передаёт поля непосредственно в `settings`, а MEL передаёт их в `settings.options`. Оба указывают `Train` и `WagNum`. Для MEL сохраняются также `entityClass`, `wagonCount` и `AutoCouple`.
- Перезарядка инструмента MEL над вагоном открывает его настройки, если вагон хранит `_Settings`. Поддерживаются обе структуры таблиц. На вагонах MEL есть и плоские значения для штатных версий с поддержкой копирования. Возможности самого штатного окна зависят от сборки Metrostroi.
- MEL учитывает `metrostroi_maxwagons` и `Spawner.WagNumTable`. Например, для `{3, 6, 8}` выбор пяти вагонов даёт три. Если в лимит не помещается ни один разрешённый состав, кнопка «Создать» отключается. Без таблицы можно выбрать один вагон, начальное значение MEL — два.
- Сервер проверяет длину при размещении. Если `MetrostroiSpawnerRestrict` изменил `WagNum` или `wagonCount`, MEL проверяет новое значение и синхронизирует оба поля. Например, Metrostroi Advanced может увеличить длину до серверного минимума.

## Описание таблицы Spawner

Поля можно задавать по именам или в классическом формате. Пример именованной записи с обработчиком, использующим штатный интерфейс панелей

```lua
MEL.AddSpawnerField(entclass, {
    Name = "Color",
    Translation = "Spawner.Example.Color",
    Type = "List",
    Section = "Cabine",
    Subsection = "Equipment",
    Elements = {"Blue", "Green"},
    Default = 1
})

MEL.AddSpawnerField(entclass, {
    Name = "UseColor",
    Type = "Boolean",
    Default = false,
    ChangeCallback = function(control, panels)
        panels.Color:SetEnabled(control:GetChecked())
    end
})
```

| Поле | Назначение |
| --- | --- |
| `Name` | Постоянное имя, уникальное в пределах спавнера. |
| `Translation` | Ключ перевода или подпись. По умолчанию используется имя. |
| `Type` | `List`, `Slider` или `Boolean`. |
| `Section`, `Subsection` | Группа и подгруппа. Сначала идут поля без группы, остальные группы следуют порядку первого появления. Обычно используются `Body`, `Cabine` и `Interior`. |
| `Default` | Начальное значение. Для списка поддерживается ключ данных. Значения `false` и `0` сохраняются. |
| `Elements` | Для `List` задаёт таблицу постоянных ID или функцию, возвращающую варианты. |
| `Decimals`, `Min`, `Max` | Для `Slider` задают число знаков после запятой и диапазон. |
| `ChangeCallback(control, panels)` | На клиенте получает сам элемент управления и реестр полей после заполнения формы и при изменении выбора. |
| `WagonCallback(wagon, value, rotated, index, count, single)` | На сервере вызывается для каждого вагона. Последний флаг означает редактирование одного вагона правой кнопкой мыши. |
| `AlsoBase` | Для семейств, перенаправляемых в `_custom`, копирует поле в базовый спавнер в совместимом со штатным инструментом формате. |

`panels.Train` — список поездов, `panels.WagNum` — ползунок длины состава, `panels.SpawnMode` — список режима запуска при его наличии. Другие поля доступны по имени. Обработчики скинов могут использовать `panels[panels.Color.ID](2, true)`, чтобы выбрать второй вариант и временно заблокировать поле. Если один список заполняет другой, MEL повторно сопоставляет сохранённый выбор с доступными ключами после вызова обработчиков.

Для статического списка в пресете хранится ID, например `"Green"`. В инструмент передаётся соответствующий ключ данных, например `2`. Для динамического списка сохраняется сам ключ, в том числе строковый ключ скина. Порядок сортировки подписей в меню на данные не влияет. Подробнее см. [переводы и идентификаторы](language.md).

## Классический формат Spawner

Первые три позиции — имя, подпись и тип поля. Остальные позиции зависят от типа.

| Тип | `[4]` | `[5]` | `[6]` | `[7]` | `[8]` |
| --- | --- | --- | --- | --- | --- |
| `List` | `Elements` | `Default` | `WagonCallback` | `ChangeCallback` | |
| `Slider` | `Decimals` | `Min` | `Max` | `Default` | `WagonCallback` |
| `Boolean` | `Default` | `WagonCallback` | `ChangeCallback` | | |

В штатном окне `{}` пропускает одну строку, а `{n}` пропускает `n` строк. MEL группирует поля по секциям и пропускает разделители. Именованные поля MEL без позиционного типа не занимают строку в штатном окне. Исходные описания доступны через `MEL.GetSpawner(entTable)`.

## MEL.AddSpawnerConflict

Регистрируйте правила в `InjectSpawner` после добавления полей. MEL проверяет их при открытии формы, изменении выбора и применении пресета. Правила управляют интерфейсом MEL. Для серверных ограничений спавна используется `MetrostroiSpawnerRestrict`.

```lua
MEL.AddSpawnerConflict(entclass, {
    type = "forbid",
    when = {field = "Type", values = {"Spawner.717.Type.Line2"}},
    target = {field = "PultSkinType", values = {"YellowFPL"}, fallback = "YellowMPL"},
    reason = "Spawner.717.Conflict.SPB.Line2Skin"
})

MEL.AddSpawnerConflict(entclass, {
    type = "mutex",
    a = {field = "ShturmanType", values = {"Yes"}, fallback = "None"},
    b = {field = "CamsType", values = {"4Cams"}, fallback = "3Cams"},
    reasonA = "Spawner.717.Conflict.SPB.Cams4",
    reasonB = "Spawner.717.Conflict.SPB.Shturman"
})
```

- `forbid` запрещает варианты из `target.values`, пока выполняется `when`. С `target.disableField = true` блокируется всё поле с сохранением значения.
- `mutex` разрешает только одну из двух сторон. При конфликте выигрывает последняя изменённая сторона. При загрузке двух несовместимых значений первым применяется `a`.
- В условии используйте `values`, `notValues` или `predicate(value, get)`. Функция `get(name)` возвращает значение другого поля. Сравнивайте ID, а для динамических списков — ключи данных.
- Для каждого запрещённого варианта сохраняются причина и `fallback` первого применимого правила, запрещающего именно его. Если замена недоступна, проверяются `None`, `Empty`, `Random`, затем первый разрешённый вариант. Циклы и отсутствие допустимых вариантов отмечаются в журнале.

## Пресеты MEL

Именованные пресеты находятся в `garrysmod/data/metrostroi_extensions/spawner/*.json`. Последний выбор каждого поезда сохраняется в `latest/<класс>.json` при смене класса и закрытии окна. Размер, последний класс и число вагонов хранятся в клиентских cookies. [Схема v1](https://github.com/MetrostroiExtensions/MetrostroiExtensions/blob/main/data_static/spawner_schema_v1.json) сохранена.

При чтении поддерживаются старые числовые индексы и необязательное поле `wagonCount`. Пресет может содержать часть полей. Повреждённые записи пропускаются с предупреждением. Выбор из штатного файла `metrostroi_train_spawner.txt` загружает сам Metrostroi.

<a id="autorandom"></a>

## Авторандом

Передайте `true` третьим аргументом `MEL.AddSpawnerField`, чтобы включить автоматический случайный выбор. Списку нужен первый элемент для варианта «Случайно» и хотя бы один обычный вариант.

### Для списков

При выборе первого элемента MEL выбирает случайный индекс от 2 до длины списка. Явно выбранный вариант сохраняет свой индекс. В обоих случаях вагон записывает в `NW2Int` индекс минус один. `MEL.GetRealSpawnerValue` возвращает индекс с учётом позиции «Случайно».

Для поля `VoltmeterType` со списком `{"Random", "Default", "Round"}` получаются следующие значения.

| Выбор | `wagon:GetNW2Int("VoltmeterType")` | `MEL.GetRealSpawnerValue(wagon, "VoltmeterType")` |
| --- | --- | --- |
| `Random` | 1 или 2 | 2 или 3 соответственно |
| `Default` | 1 | 2 |
| `Round` | 2 | 3 |

Для взвешенного выбора передайте таблицу весов для обычных вариантов в порядке их следования. Например, `{75, 25}` даёт `Default` вероятность 75%, а `Round` — 25%.

#### Один случайный вариант на состав

У именованного поля `List` с авторандомом можно указать `RandomPerConsist = true`. Расширенный спавнер MEL один раз выбирает значение для всех вагонов с этим именем поля. Список элементов и порядок значений у них должны совпадать.

```lua
MEL.AddSpawnerField(entclass, {
    Name = "CouplerEKKType",
    Type = "List",
    Elements = {"Random", "HeadNone", "Russian", "Ussr"},
    RandomPerConsist = true
}, {5, 90, 5})
```

При следующем спавне или применении настроек ко всему составу выбор выполняется заново. При редактировании одного вагона правой кнопкой мыши «Случайно» сохраняет его текущее значение. Явно выбранный вариант применяется в любом режиме. Для обычных полей выбор по-прежнему выполняется отдельно для каждого вагона.

#### Расстановка вагонов в штатном спавнере

Если рецепт меняет геометрию сцепки, вызовите `MEL.UseSpawnerCoupling(entclass)` в серверном `Inject` для класса головного вагона. Штатный инструмент Metrostroi при создании такого состава использует расстановку MEL и общий выбор полей с `RandomPerConsist`. Меню, проверка ограничений, редактирование и формат настроек в `MetrostroiSpawnerUpdate` остаются штатными. Остальные классы используют исходный спавнер.

### Для слайдеров

При выборе минимального значения `Min` MEL генерирует случайное значение в пределах диапазона слайдера. Сохраните значение через `wagon:SetNW2Float` в `WagonCallback`, как в примере с `DirtLevelCustom` ниже.


## MEL.AddSpawnerField - Добавить новое поле в спавнер
`MEL.AddSpawnerField(ent_or_entclass, field_data, random_field_data, overwrite, pos)` - добавляет новое поле в спавнер. Автоматически передобавляет его при перезагрузке.

*(scope: Shared)*

* `ent_or_entclass` - энтити или имя энтити вагона, в таблицу Spawner которого необходимо добавить данное поле
* `field_data` - информация о поле. См. [описание таблицы Spawner](#spawner)
* `[random_field_data]` - информация о рандоме поля.
    * Если `[random_field_data]` - true, то тогда будет выбрано случайное значение из списка (или из диапазона слайдера)
    * Если `[random_field_data]` - таблица, то данная таблица будет использоваться как веса для взвешенного рандома.
    * Если `[random_field_data]` - функция, то данная функция будет вызвана для получения значения рандома. Функция принимает вагон и количество элементов, возвращает индекс выбранного элемента (с учетом первого элемента в списке, который "Random")
* `[overwrite]` — параметр оставлен для совместимости. Поле с таким же `Name` заменяется на месте.
* `[pos]` - положение в списке полей в спавнере. По умолчанию добавляется в конец.


**Пример использования**:
```lua
-- поле типа галочка
MEL.AddSpawnerField(entclass, {
    [1] = "SomeField",
    [2] = "Spawner.717.SomeField",
    [3] = "Boolean",
    [4] = false
})

-- поле типа список с равноценным рандомом
MEL.AddSpawnerField(entclass, {
    [1] = "SomeField",
    [2] = "Spawner.717.SomeField",
    [3] = "List",
    [4] = {"Random", "Type1", "Type2"}
}, true)

-- поле типа слайдер с равноценным рандомом
MEL.AddSpawnerField(ent_class, {
    [1] = "DirtLevelCustom",
    [2] = "Spawner.717.DirtLevel",
    [3] = "Slider",
    [4] = 2,
    [5] = 0,
    [6] = 1,
    [7] = 0,
    [8] = function(wagon, value)
        wagon:SetNW2Float("DirtLevelCustom", value)
    end
}, true)

-- поле типа список с взвешенным рандомом
MEL.AddSpawnerField(entclass, {
    [1] = "SomeField",
    [2] = "Spawner.717.SomeField",
    [3] = "List",
    [4] = {"Random", "Common", "Normal", "Rare", "Epic"}
}, {1000, 100, 10, 1})

-- поле типа список с кастомным рандомом
MEL.AddSpawnerField(entclass, {
    [1] = "WagonType",
    [2] = "Spawner.717.WagonType",
    [3] = "List",
    [4] = {"Random", "81-717", "81-717.5 (KVR)"}
}, function(wagon, elements_length)
    local type_ = wagon:GetNW2Int("Type")
    local isKVR = false
    if type_ == 1 then
        isKVR = wagon.WagonNumber >= 8875 or math.random() > 0.5
    elseif type_ == 3 then
        isKVR = true
    end
    return isKVR and 3 or 2
end)
```

## MEL.RemoveSpawnerField - удалить поле из спавнера
`MEL.RemoveSpawnerField(ent_or_entclass, field_name)` - удаляет поле из спавнера.

*(scope: Shared)*

* `ent_or_entclass` - энтити или имя энтити вагона
* `field_name` - имя поля.

**Пример использования**:
```lua
MEL.RemoveSpawnerField(ent, "SomeField")
MEL.RemoveSpawnerField("gmod_subway_81-775", "SomeField")
```


## MEL.FindSpawnerField - найти поле в спавнере
`MEL.FindSpawnerField(ent_or_entclass, field_name)` - находит поле в спавнере и возвращает ссылку на его таблицу

*(scope: Shared)*

* `ent_or_entclass` - энтити или имя энтити вагона
* `field_name` - имя поля.

**Пример использования**:
```lua
local SpawnerConstants = include("metrostroi/extensions/constants/spawner.lua")

-- находим поле Scheme и меняем функцию, которая возвращает элементы списка
MEL.FindSpawnerField("gmod_subway_81-775", "Scheme")[SpawnerConstants.List.ELEMENTS] = function()
    local Schemes = {}
    for k, v in pairs(Metrostroi.Skins["717_new_schemes"] or {}) do
        Schemes[k] = v.name or k
    end
    return Schemes
end
```

## MEL.IsRandomField - используется ли рандом для данного поля
`MEL.IsRandomField(ent_or_entclass, field_name)` - проверяет, используется ли рандом MetrostroiExtensionsLib в данном поле

*(scope: Shared)*

* `ent_or_entclass` - энтити или имя энтити вагона
* `field_name` - имя поля.

**Пример использования**:
```lua
MEL.IsRandomField("gmod_subway_81-775", "SomeFieldWithRandom") -- вернет true
MEL.IsRandomField("gmod_subway_81-775", "SomeFieldWithoutRandom") -- вернет false
```

## Маппинги
Как мы знаем, в спавнере в списках используются индексы, а не названия выбранных полей. Но представьте себе такой сценарий:

1. Вы добавили своё поле с тремя элементами One, Two, Three
2. Другой инжект добавил в ваше поле новый элемент Zero в самое начало списка
3. Из-за того, что вы использовали индексацию по цифрам, теперь индекс 1 отвечает за Zero.

По итогу ваш рецепт начинает работать неправильно.

Чтобы не допускать таких ситуаций, в Metrostroi Extensions существует механизм маппингов. Он позволяет сопоставлять название поля с его индексом автоматически.

### MEL.GetMappingValue - получить текущий индекс элемента в поле
`MEL.GetMappingValue(ent_or_entclass, field_name, element)` - помогает узнать индекс элемента по его названию в поле

*(scope: Shared)*

* `ent_or_entclass` - энтити или имя энтити вагона
* `field_name` - имя поля
* `element` - имя элемента

**Пример использования**:
```lua
-- представим поле SomeField с тремя элементами - {"Type1", "Type2", "Type3"}
MEL.GetMappingValue(ent, "SomeField", "Type2") -- вернет 2
```

### MEL.IsSpawnerSelected - выбран ли данный элемент в спавнере
`MEL.IsSpawnerSelected(wagon, field_name, element, [source_class])` - помогает проверить выбран ли какой-либо элемент в спавнере.

*(scope: Shared)*

* `wagon` — энтити вагона, у которого читается сетевое значение
* `source_class` — необязательный класс, задающий список вариантов и наличие Random. Например, для промежуточного 81-719 можно передать `"gmod_subway_81-718"`.
* `field_name` - имя поля
* `element` - имя элемента

**Пример использования**:
```lua
-- представим поле SomeField с тремя элементами - {"Type1", "Type2", "Type3"}
-- в данный момент выбран элемент Type1
MEL.IsSpawnerSelected(ent, "SomeField", "Type2") -- вернет false
MEL.IsSpawnerSelected(ent, "SomeField", "Type1") -- вернет true
```

### MEL.GetSelectedSpawnerName - имя текущего выбранного элемента в поле
`MEL.GetSelectedSpawnerName(ent_or_entclass, field_name, element)` - помогает узнать название элемента, который сейчас выбран.

*(scope: Shared)*

* `ent_or_entclass` - энтити или имя энтити вагона
* `field_name` - имя поля

**Пример использования**:
```lua
-- представим поле SomeField с тремя элементами - {"Type1", "Type2", "Type3"}
-- в данный момент выбран элемент Type1
MEL.GetSelectedSpawnerName(ent, "SomeField") -- вернет Type1
```

### MEL.GetRealSpawnerValue - реальный индекс выбранного элемента без учета рандома
`MEL.GetRealSpawnerValue(wagon, field_name, [source_class])` - помогает узнать реальный индекс выбранного в спавнере поля. Не уменьшает на единицу значения рандомных полей.

*(scope: Shared)*

* `wagon` — энтити вагона, у которого читается сетевое значение
* `source_class` — необязательный класс, задающий список вариантов и наличие Random. Например, для промежуточного 81-719 можно передать `"gmod_subway_81-718"`.
* `field_name` - имя поля

**Пример использования**:
```lua
-- представим поле SomeField с тремя элементами - {"Random", "Type1", "Type2"}
-- данное поле создано через Metrostroi Extensions и помечено в нем как рандомное
-- в данный момент выбран элемент Type1
MEL.GetRealSpawnerValue(ent, "SomeField") -- вернет 2
-- представим поле OtherField с тремя элементами - {"Type1", "Type2"}
-- в данный момент выбран элемент Type1
MEL.GetRealSpawnerValue(ent, "OtherField") -- вернет 1
```

## Устройство окна MEL

Клиентский код находится в `lua/entities/gmod_train_spawner_ext/`.

- `cl_init.lua` управляет временем жизни окна. `client/menu.lua` выбирает, какое окно открыть.
- `panels/` содержит рамку, боковую колонку, сетку полей, меню пресетов и нижнюю панель. В `elements/` находятся отдельные элементы управления и диалоги.
- `client/controller.lua` связывает действия пользователя с выбором поезда, пресетами и отправкой настроек. `client/trains.lua` формирует список доступных классов.
- `client/fields.lua` разбирает описания полей. `client/state.lua` хранит текущие значения. `client/bindings.lua` вызывает обработчики и обновляет панели. `client/conflicts.lua` рассчитывает ограничения без VGUI.
- `client/presets.lua` читает и сохраняет JSON. `client/transport.lua` преобразует значения для сети. `wagons.lua` и `utils.lua` используются клиентом и серверным инструментом для длины состава и совместимости форматов.

## Проверка

Из корня MEL запустите `lua tests/spawner.lua` и `lua tests/language.lua`. Для проверки реальных панелей и JSON выполните на локальном клиенте команду из начала `tests/spawner_client.lua`. На локальном сервере запустите `tests/spawner_tool.lua` для проверки инструмента, копирования и лимитов, а также `tests/spawner_coupling.lua` для проверки расстановки вагонов. Команды приведены в начале этих файлов.

В игре откройте обычный пункт Metrostroi, выберите состав и примените пресет. Проверьте смену языка, затем скопируйте настройки с вагона перезарядкой инструмента. Переключитесь на штатное окно, закройте и повторно откройте его тем же пунктом. Верните MEL через «Утилиты» и проверьте, что предыдущий выбор сохранился.

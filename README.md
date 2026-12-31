![logo](docs/images/rm_logo_MEL_white.svg)

MetrostroiExtensionsLib добавляет библиотеку для инжекта в поезда аддона Metrostroi.
Многие вещи, о которых забывают создатели инжектов MetrostroiExtensionsLib учитывает за вас - сохраните себе нервы!

<div style="white-space: nowrap; overflow: auto;">
    <a href="https://metrostroiextensions.github.io/MetrostroiExtensions/">
        <img src="docs/images/ext_docpage.svg" alt="Documentation" style="width: 24%; display: inline-block; margin-right: 1%;" />
    </a>
    <a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3401843254">
        <img src="docs/images/gm_whpage.svg" alt="Workshop" style="width: 24%; display: inline-block; margin-right: 1%;" />
    </a>
    <a href="https://discord.gg/TyaeYxfsQQ">
        <img src="docs/images/mp_ds.svg" alt="Discord" style="width: 24%; display: inline-block; margin-right: 1%;" />
    </a>
    <a href="https://vk.com/metropack">
        <img src="docs/images/mp_vk.svg" alt="VK" style="width: 24%; display: inline-block;" />
    </a>
</div>

## Сборка для Workshop

В корне репозитория выполните команды ниже. Укажите путь к `gmad` из каталога `bin` Garry’s Mod, если его нет в `PATH`. Для сборки используйте пустой каталог за пределами аддона.

```sh
gmad create -folder . -out ../release/MetrostroiExtensions.gma
gmad extract -file ../release/MetrostroiExtensions.gma -out ../release/MetrostroiExtensions
```

Для gmpublisher выберите распакованную папку `release/MetrostroiExtensions`. Так в поставку попадут только файлы, прошедшие проверку `gmad` с исключениями из `addon.json`. Тесты, отключённые рецепты и инструменты разработки останутся в репозитории.

[Клиентский профайлер](docs/profiler.md) собирается отдельно из `dev/MELProfiler`. Устанавливайте его только на тестовые серверы.

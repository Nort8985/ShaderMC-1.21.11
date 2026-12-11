# ShaderMC-1.21.11

Пакет шейдеров: `Solas Shader V4.0.zip` (Minecraft 1.21.11, Iris/OptiFine).

## Версия 4.0

**Релиз:** [Solas Shader V4.0](https://github.com/Nort8985/ShaderMC-1.21.11/releases/tag/v4.0) — прямая ссылка на архив: [Solas Shader V4.0.zip](../../raw/main/Solas%20Shader%20V4.0.zip)

- Пак переименован: **V3.9 → V4.0** (`Solas Shader V4.0.zip`).
- В меню шейдера версия теперь подписана: **Solas Shader v4.0** (все языки).
- Содержимое — с полным свечением всех руд из предыдущего обновления.

## Изменения в этой версии: свечение всех руд

Раньше в пакете светились только изумрудная, алмазная, лазуритовая и редстоуновая руды
(медь/золото/железо были в коде, но выключены опциями). Теперь светятся все руды:

| Руда | Что светится |
|---|---|
| Угольная (coal / deepslate_coal) | тёмные нейтральные угольные вкрапления (слабый серый отсвет) |
| Незер-кварц (nether_quartz) | светлые кварцевые вкрапления |
| Древние обломки (ancient_debris) | металлические блёстки |
| Незер-золото (nether_gold_ore) | добавлено в группу золотой руды |
| Медь / золото / железо | включены по умолчанию (были закомментированы) |
| Изумруд / алмаз / лазурит / редстоун | без изменений (как было) |

### Что именно правилось

- `shaders/block.properties` — новые id: `block.10017` (ancient_debris), `block.10018` (coal),
  `block.10019` (nether_quartz_ore); `nether_gold_ore` добавлен в `block.10026`.
- `shaders/item.properties` — те же id для предметов/блоков в руках и в инвентаре.
- `shaders/lib/common.glsl` — включены `EMISSIVE_COPPER_ORE`, `EMISSIVE_GOLD_ORE`,
  `EMISSIVE_IRON_ORE`, добавлены `EMISSIVE_COAL_ORE`, `EMISSIVE_QUARTZ_ORE`,
  `EMISSIVE_ANCIENT_DEBRIS`.
- `shaders/lib/pbr/blocks/ores.glsl`, `lib/pbr/items/ores.glsl`, `lib/pbr/hand/ores.glsl` —
  новая логика свечения для угля/кварца/обломков + вариант для предметов в руке.
- `shaders/lib/vx/blocklightColor.glsl` — цветная подсветка от новых руд (colored lighting / handlight).
- `shaders/shaders.properties` + `lang/{en_US,ru_RU,fr_FR,zh_CN}.lang` — новые опции в меню
  «Настройки Свечения»: `EMISSIVE_COAL_ORE`, `EMISSIVE_QUARTZ_ORE`, `EMISSIVE_ANCIENT_DEBRIS`.

Все новые опции можно выключить по отдельности в меню шейдера
(`Emissives Config` → `Emissive Ores`), общая яркость регулируется `EMISSION_STRENGTH`.

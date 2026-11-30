# MATERIAL_ASSET_REQUIREMENTS — материалы и PBR

Сейчас магазин использует только встроенные материалы Roblox, расставленные единым стилем (`World/MaterialPass`):
металл стеллажей и оборудования, стекло холодильников с отражением, резина колёс, пластик и т.д. Это бесплатно
по производительности и работает на всех устройствах.

PBR подключается без правки кода: **MaterialVariant** в MaterialService + имя в `MaterialPass.Variants`.

| Категория (`MaterialPass.Variants`) | Какие детали | Нужные карты | Базовый Material | Источник |
|---|---|---|---|---|
| `StoreFloor` | SalesFloor, PromoFloor | ColorMap, NormalMap, RoughnessMap, MetalnessMap | CeramicTiles | CC0 плитка пола (ambientCG / Poly Haven, категория Tiles) |
| `WarehouseFloor` | BaseFloor, BackRoomFloor | ColorMap, NormalMap, RoughnessMap, MetalnessMap | Concrete | CC0 бетон / окрашенный бетон |
| `Wall` | стены | ColorMap, NormalMap, RoughnessMap, MetalnessMap | Plaster | CC0 окрашенная штукатурка |
| `Ceiling` | потолок | ColorMap, NormalMap, RoughnessMap, MetalnessMap | Concrete | CC0 потолочные панели (acoustic ceiling tiles) |
| `ShelfMetal` | Kick, Post, Level | ColorMap, NormalMap, RoughnessMap, MetalnessMap | Metal | CC0 крашеный / перфорированный металл |
| `FridgeMetal` | Body, Frame, Trim | ColorMap, NormalMap, RoughnessMap, MetalnessMap | Metal | CC0 шлифованная нержавейка |
| `Cardboard` | Box | ColorMap, NormalMap, RoughnessMap, MetalnessMap | Cardboard | CC0 гофрокартон |
| `CartWire` | Rail, Bar, BasketBottom | ColorMap, NormalMap, RoughnessMap, MetalnessMap | Metal | CC0 хромированный металл |

Требования: 512–1024 px (на телефонах больше не нужно), PNG, бесшовные (tileable). ambientCG и Poly Haven
публикуют текстуры под **CC0** — можно использовать в игре, указание автора не обязательно. Конкретные названия
наборов здесь не приводятся: выберите подходящие на сайте и проверьте лицензию на странице набора.

## Подключение

1. Studio → View → **Material Manager** → «+ Create Material Variant» → базовый материал из таблицы.
2. Загрузить карты (ColorMap, NormalMap, RoughnessMap, MetalnessMap) — Studio сам загрузит их как ассеты вашего аккаунта.
3. Назвать вариант (например `NS_StoreFloor`), задать StudsPerTile (плитка ~4, бетон ~8).
4. Вписать имя в `MaterialPass.Variants.StoreFloor = "NS_StoreFloor"` (`src/server/World/MaterialPass.luau`).
5. При запуске сервер применит вариант ко всем деталям категории; несуществующее имя выводится в консоль
   предупреждением и **не применяется** (магазин остаётся на встроенном материале).

SurfaceAppearance нужен только для MeshPart (импортированных моделей) — см. ASSET_REQUIREMENTS.md.
Режим Low графики можно дополнительно оставить на встроенных материалах — MaterialVariant с 1024 px карты на
слабых телефонах лучше заменить 512 px.

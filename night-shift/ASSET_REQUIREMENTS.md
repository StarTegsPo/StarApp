# ASSET_REQUIREMENTS — все ассеты NIGHT SHIFT

**Правило проекта: ни одного выдуманного Asset ID.** Ниже — что нужно, где оно подключается и что
работает сейчас вместо него. Подробные таблицы — в отдельных файлах.

| Тип | Сколько слотов | Где вписывать | Что работает сейчас | Подробно |
|---|---|---|---|---|
| Звуки (SFX, эмбиент, голос монстра) | 71 ключ | `src/shared/Config/AudioConfig.luau` (+ `AudioAssetManifest`) | встроенные звуки `rbxasset://sounds/...` с эффектами | SOUND_ASSET_REQUIREMENTS.md |
| Музыка (лобби, магазин, смена, саспенс, погоня, побег, итоги) | 9 состояний | `AudioConfig.Music[state].id` | оригинальный процедурный саундтрек `MusicPatterns` | SOUND_ASSET_REQUIREMENTS.md |
| Анимации игрока | 27 | `src/shared/Config/PlayerAnimationConfig.luau` | стандартные R15 + эффекты камеры | ANIMATION_ASSET_REQUIREMENTS.md |
| Анимации монстра | 11 | `MonsterConfig.Animations` | процедурная анимация суставов | ANIMATION_ASSET_REQUIREMENTS.md |
| PBR-материалы | 8 категорий | `MaterialPass.Variants` | встроенные материалы Roblox | MATERIAL_ASSET_REQUIREMENTS.md |
| Модели товаров, мебели, монстра | — | собираются кодом (`ProductModels`, `World/*`, `MonsterBuilder`) | оригинальные модели из деталей | — |

## Модели (MeshPart) — необязательно

Все модели игры построены из деталей скриптами и полностью оригинальны. Если захотите заменить на меши:
* Blender → FBX/OBJ, ≤ 10 000 треугольников на модель, pivot у основания, масштаб 1 юнит = 1 стад.
* Импорт: Studio → Import 3D. Текстуры — SurfaceAppearance (ColorMap/NormalMap/RoughnessMap/MetalnessMap).
* Сохраняйте имена деталей (`Body`, `Glass`, `Handle`…) — по ним работают MaterialPass и подсветка.

## Лицензии

Используйте только: собственные работы; Roblox Creator Store с разрешением на использование; CC0
(ambientCG, Poly Haven, Kenney); CC-BY с указанием автора в CREDITS. Не используйте звуки/музыку/модели
из других игр, фильмов и YouTube.

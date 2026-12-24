# Карточка в App Store

Всё, что вводится в App Store Connect, чтобы выпустить Orcinus в TestFlight и App Store.
Тексты: [English](en-US.md), [русский](ru.md). Снимки экрана делает
`scripts/store-screenshots.sh` (см. ниже). Сборка и выгрузка — в [release.md](../release.md).

## Новое приложение (My Apps → «+» → New App)

| Поле | Значение |
| --- | --- |
| Platforms | iOS |
| Name | `Orcinus: 3D printing slicer` (просто «Orcinus» в App Store занято другим приложением) |
| Primary Language | English (U.S.) |
| Bundle ID | `app.orcinus.shadow` |
| SKU | `orcinus-ios` |
| User Access | Full Access |

## Сведения о приложении

| Поле | Значение |
| --- | --- |
| Category | Utilities; вторая — Graphics & Design |
| Content Rights | Содержит чужие материалы, права на них есть: ядро, профили и модели OrcaSlicer под GNU AGPL v3.0, список — на странице «О программе» |
| Age Rating | На все вопросы «нет» / None: получается 4+ |
| Price | Бесплатно, без встроенных покупок |
| Privacy Policy URL | `https://github.com/ArtLoz/Orcinus-iOS/blob/main/docs/privacy-policy.md` |
| Support URL | `https://github.com/ArtLoz/Orcinus-iOS/issues` |
| Marketing URL | `https://github.com/ArtLoz/Orcinus-iOS` |
| Copyright | `2026 Artem Lozovyi` |
| License Agreement | Своя вместо стандартной Apple: текст [LICENSE](../../LICENSE) (GNU AGPL v3.0) |
| Digital Services Act | Решает владелец аккаунта; приложение бесплатное и без дохода — «not a trader» |
| Export Compliance | Не спрашивается: `ITSAppUsesNonExemptEncryption` = `NO` в `app/Info.plist` |

## App Privacy

Как в `app/PrivacyInfo.xcprivacy`. «Data used to track you» — нет. Всё остальное —
«Data not linked to you»:

| Данные | Зачем |
| --- | --- |
| Location → Coarse Location | Analytics |
| Identifiers → Device ID | Analytics |
| Usage Data → Product Interaction | Analytics |
| Diagnostics → Crash Data | App Functionality |
| Diagnostics → Other Diagnostic Data | App Functionality, Analytics |

## Заметка для проверяющих (App Review → Notes)

```
Orcinus needs no account and no 3D printer to be reviewed.
1. On the first start, the Setup Wizard asks for a printer: search for "K2 Plus", check it, tap Next to the last page, then Finish.
2. On the Prepare tab, tap the cube in the toolbar ("Add a 20 mm test cube"), then "Slice plate".
3. The Preview tab shows the toolpaths; "Save G-code" saves the file with the system's picker.
The local network permission is used only to find the 3D printers the user adds and to send G-code to them.
Orcinus is free software under the GNU AGPL v3.0; its source code: https://github.com/ArtLoz/Orcinus-iOS
```

## Снимки экрана

iPhone 6,9″ (1320 × 2868) и iPad 13″ (2752 × 2064), на английском и русском; меньшие
экраны App Store Connect берёт из них. Модели — те, что идут с OrcaSlicer.

```
xcodegen generate
xcodebuild build-for-testing -project Orcinus.xcodeproj -scheme Orcinus \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData ARCHS=arm64
scripts/store-screenshots.sh <UDID iPhone 17 Pro Max> iphone
scripts/store-screenshots.sh <UDID iPad Pro 13-inch> ipad
```

Готовые — в `build/store/<iphone|ipad>/<en-US|ru>`.

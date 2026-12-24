# Выпуск iOS-версии

Как собрать релиз Orcinus для iPhone и iPad, сделать архив и выгрузить его, и что
для этого должен дать владелец проекта. Android-версия выпускается так же по смыслу:
`orcinus.sourceUrl`, подпись из `keystore.properties`, символы в Crashlytics
(`app/build.gradle.kts`).

## Что нужно решить и дать

Без этого архив не подписать и не выгрузить.

| Что | Зачем | Где задаётся |
| --- | --- | --- |
| Аккаунт Apple Developer Program и его Team ID | Подпись, профили, App Store Connect, TestFlight. Аккаунт есть с 2026-12-24 (Individual) | `xcodebuild DEVELOPMENT_TEAM=…`; в `project.yml` пусто, чтобы каждый собирал со своим |
| Bundle ID | Идентификатор приложения в аккаунте. Сейчас `app.orcinus.shadow`, как у Android. Его нужно зарегистрировать в аккаунте (или выбрать другой) | `PRODUCT_BUNDLE_IDENTIFIER` в `project.yml` |
| Канал выпуска | App Store; TestFlight (внутренние тестировщики — без проверки Apple, внешние — после Beta App Review); Ad Hoc (до 100 устройств в год, UDID в профиле); альтернативные магазины ЕС (MarketplaceKit) | Метод экспорта, см. «Выгрузка» |
| Публичный репозиторий с исходниками iOS-версии | GNU AGPL требует предлагать исходный код каждой распространяемой сборки: перед выгрузкой её коммит должен быть в репозитории, с тегом версии. Адрес Android-версии сюда не подходит — это не исходники iOS-сборки | `ORCINUS_SOURCE_URL` в `project.yml`: <https://github.com/ArtLoz/Orcinus-iOS>, страница «О программе» |
| `app/GoogleService-Info.plist` | Приложение iOS в проекте Firebase с тем же Bundle ID. Без файла сборка работает, Analytics и Crashlytics не запускаются, символы не отправляются | Файл вне git, как `google-services.json` у Android |
| Политика конфиденциальности (URL) и ответы «App Privacy» | App Store Connect требует их у каждого приложения. Ответы должны совпадать с `app/PrivacyInfo.xcprivacy` (см. «Приватность») | [privacy-policy.md](privacy-policy.md), [app-store/README.md](app-store/README.md) |
| Ответ про шифрование | App Store Connect спрашивает о нём при каждой выгрузке. Своего шифрования нет: HTTPS и хеши системы (URLSession, CryptoKit), из OpenSSL ядро берёт только MD5 (`nm` показывает `MD5_Init`, `MD5_Update`, `MD5_Final`), поэтому вопрос закрыт | `ITSAppUsesNonExemptEncryption` = `NO` в `app/Info.plist` |
| Страница в App Store | Когда она появится, её адрес `https://apps.apple.com/app/id<номер>` включает «Оценить» и «Поделиться» на странице «О программе» (`BuildConfig.storeUrl` в `app/Sources/AppContainer.swift`). | `AppContainer.swift` |
| Описание, снимки экрана, категория, возрастной рейтинг, адрес поддержки | Карточка в App Store | [app-store/README.md](app-store/README.md), снимки — `scripts/store-screenshots.sh` |

Про AGPL и App Store: условия App Store добавляют ограничения на использование
(например, правила использования на устройствах), а AGPL-3.0 (раздел 10) запрещает
добавлять ограничения к лицензии. Из-за этого противоречия FSF считает выпуск
GPL-программ в App Store проблемным; правообладатели OrcaSlicer, Bambu Studio и
PrusaSlicer вправе потребовать снять приложение. Выбор канала — решение владельца
проекта; открытый репозиторий с исходниками нужен при любом канале.

Номер версии и сборки берутся из Android-версии: `MARKETING_VERSION` —
`orcinus.versionName`, `CURRENT_PROJECT_VERSION` — `orcinus.versionCode`.
App Store Connect, как Google Play, принимает только растущий номер сборки
(`CFBundleVersion`), поэтому для повторной выгрузки той же версии номер нужно
поднять.

## Перед сборкой

1. Ядро: `scripts/engine.sh --stage deps` для обеих платформ, затем
   `scripts/package-engine.sh`. Скрипт кладёт в `OrcaEngine.xcframework` и dSYM
   ядра: без него имена функций ядра в отчётах о сбоях не появятся (ядро собрано без
   отладочной информации, поэтому в dSYM только таблица символов, без строк).
2. `xcodegen generate` — проект `Orcinus.xcodeproj` не хранится в git.
3. Проверки того, что генерируется из исходников:
   - `scripts/verify-upstream.sh` — OrcaSlicer и общий с Android код не изменены;
   - `/usr/bin/python3 -I scripts/update-notices.py --check` — уведомления о
     лицензиях совпадают с собранным (нужны `engine/build` и папка `SourcePackages`
     сборки Xcode в `build/`);
   - `xcrun swift scripts/generate-app-icon.swift --check` — иконка совпадает с
     иконкой Android-версии, а фон экрана запуска — с её фоном.
4. Релизная сборка в симуляторах iPhone и iPad режет кубик (`SliceUITests`), а её
   страница «О программе» не помечена как отладочная и перечисляет сторонние
   компоненты (`ReleaseUITests`):

   ```
   xcodebuild test -project Orcinus.xcodeproj -scheme Orcinus -configuration Release \
     -destination 'id=<UDID симулятора>' -derivedDataPath build/DerivedData \
     -only-testing:OrcinusUITests/SliceUITests -only-testing:OrcinusUITests/ReleaseUITests \
     -resultBundlePath build/release.xcresult
   ```

## Релизная сборка без подписи

Проверяет, что всё собирается для устройства:

```
xcodebuild build -project Orcinus.xcodeproj -scheme Orcinus -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO
```

Без `ORCINUS_SOURCE_URL` такая сборка проходит с предупреждением
«ORCINUS_SOURCE_URL is not the https:// address…»: страница «О программе» тогда
не показывает ссылку на исходники.

## Архив

```
xcodebuild archive -project Orcinus.xcodeproj -scheme Orcinus \
  -destination 'generic/platform=iOS' -archivePath build/Orcinus.xcarchive \
  -derivedDataPath build/DerivedData -allowProvisioningUpdates \
  DEVELOPMENT_TEAM=<Team ID> ORCINUS_SOURCE_URL=https://<публичный репозиторий>
```

- Архив (`ACTION=install`) без адреса `https://…` в `ORCINUS_SOURCE_URL`
  останавливается ошибкой шага «Check the source code address» — как
  `checkSourceUrl` Android-версии.
- Подпись автоматическая (`CODE_SIGN_STYLE: Automatic`): Xcode с вошедшим Apple ID
  команды сам создаёт сертификат и профиль, `-allowProvisioningUpdates` разрешает
  это из командной строки. Для ручной подписи: `CODE_SIGN_STYLE=Manual`,
  `CODE_SIGN_IDENTITY="Apple Distribution"` и
  `PROVISIONING_PROFILE_SPECIFIER=<имя профиля>` — профиль приложения
  (`OrcinusUITests` в архив не входит).
- Отладочная информация Release — `dwarf-with-dsym`: архив кладёт в `dSYMs/` dSYM
  приложения и dSYM ядра из `OrcaEngine.xcframework`.
- Если есть `app/GoogleService-Info.plist`, шаг «Upload symbols to Crashlytics»
  (только в архиве) отправляет оба dSYM в Crashlytics. Отправить вручную:

  ```
  build/DerivedData/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/upload-symbols \
    -gsp app/GoogleService-Info.plist -p ios build/Orcinus.xcarchive/dSYMs
  ```

## Выгрузка

Через Xcode: Window → Organizer → архив → Distribute App → App Store Connect
(для App Store и TestFlight) или Release Testing (Ad Hoc).

Из командной строки — `xcodebuild -exportArchive` с файлом настроек экспорта:

```
xcodebuild -exportArchive -archivePath build/Orcinus.xcarchive \
  -exportPath build/export -exportOptionsPlist ExportOptions.plist -allowProvisioningUpdates
```

`ExportOptions.plist` для App Store Connect (сборка сразу уходит в App Store Connect,
откуда её берут TestFlight и App Store):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>app-store-connect</string>
	<key>destination</key>
	<string>upload</string>
	<key>teamID</key>
	<string>TEAMID1234</string>
	<key>uploadSymbols</key>
	<true/>
</dict>
</plist>
```

Для Ad Hoc — `method` = `release-testing` без `destination`: в `build/export`
появится `.ipa` для установки на устройства из профиля. Готовый `.ipa` можно
выгрузить и приложением Transporter.

После выгрузки сборка проходит обработку в App Store Connect, затем её можно
выдать тестировщикам TestFlight или отправить на проверку в App Store.

## Приватность

`app/PrivacyInfo.xcprivacy` — манифест приложения и ядра.

- Слежения (tracking) нет: Analytics без рекламного идентификатора
  (`FirebaseAnalyticsCore`, без AdSupport) и без IDFV, сигналы персонализации рекламы
  выключены (`app/Info.plist`). В настройках ресурса Google Analytics должны остаться
  выключенными Google Signals и связь с Google Ads — иначе ответы меняются.
- Собираемые данные (пока Stealth-режим выключен), не связанные с пользователем:
  - данные о сбоях и прочая диагностика — Crashlytics;
  - взаимодействие с продуктом (открытые страницы, сеансы), идентификатор экземпляра
    приложения (Device ID) и приблизительное местоположение, которое Analytics
    выводит из маскированного IP-адреса, — Google Analytics. У Analytics нет своего
    манифеста, поэтому его данные записаны в манифест приложения.
- API с обязательной причиной:
  - время файлов — `C617.1`, `3B52.1`, `DDA9.1`;
  - время с загрузки системы — `35F9.1`;
  - `UserDefaults` — `CA92.1`;
  - места на диске приложение и ядро не спрашивают.

Если меняются ядро или пакеты, список API стоит проверить заново по символам
собранного приложения:

```
APP=build/DerivedData/Build/Products/Release-iphoneos/Orcinus.app
nm -u $APP/Frameworks/OrcaEngine.framework/OrcaEngine | grep -E '_(f|l)?stat(at)?$|statv?fs|getattrlist|mach_absolute_time'
nm -u $APP/Orcinus | grep -E '_(f|l)?stat(at)?$|statv?fs|getattrlist|mach_absolute_time|NSURL.*Date.*Key|NSFileSystem|VolumeAvailableCapacity'
otool -v -s __TEXT __objc_methname $APP/Orcinus | grep -o -E '(systemUptime|standardUserDefaults|initWithSuiteName:|activeInputModes|attributesOfFileSystemForPath:error:)$' | sort -u
```

3 ноября 2026 ядро импортировало `stat`, `fstat`, `lstat`, `mach_absolute_time`;
приложение — `stat` (`File` в storage/apple и network/printhost),
`NSURLContentModificationDateKey` (StorageApple), `NSURLCreationDateKey`
(StorageApple, GoogleUtilities) и селекторы `systemUptime` (render/scene,
feature/prepare, feature/sidebar), `standardUserDefaults` (AppleAppLanguage,
Firebase), `initWithSuiteName:` (Firebase, Analytics). Функций места на диске (`statfs`, `statvfs`,
`NSURLVolumeAvailableCapacity…`) нет ни там, ни там.

## Уведомления о лицензиях

`scripts/update-notices.py` пишет `data/notices/Resources/aboutlibraries.json`,
который читает страница «О программе» → «Сторонние компоненты»: ядро и его
зависимости (тексты лицензий — из исходников, которые собираются), загрузчик glad
из libvgcode, jQuery страниц вкладки «Устройство», шрифт Inter и Swift-пакеты, которые
приложение компонует (Firebase и его зависимости, Swift Collections). Пакеты из
`app/Package.resolved`, которые Firebase объявляет для других своих продуктов и
приложение не компонует (abseil, gRPC, leveldb, App Check, GTM Session Fetcher,
interop, Google Ads On-Device Conversion), в список не входят. Запускать после
обновления OrcaSlicer, зависимостей ядра или версий пакетов.

## Что пока не проверено

- Выгрузка в App Store Connect и установка из TestFlight.
- Настоящий iPhone: на устройстве проверен только iPad 10-го поколения (`docs/orca-2.5.3-plan.md`).

Подпись: если сменился профиль, а код — нет, Xcode подменяет `embedded.mobileprovision` и не
подписывает приложение заново. Перед установкой мимо Xcode — удалить собранное `Orcinus.app`,
собрать и проверить `codesign --verify --deep --strict Orcinus.app`.

# Cloud APK build para sa Windows PC na kapos sa storage

I-double-click ang `build_and_install_apks.bat`. Hindi ito nag-i-install o nagpapatakbo ng Android emulator, Flutter SDK, o Android SDK sa PC. GitHub-hosted runner ang gumagawa ng APK; ang Python helper ay nagti-trigger ng workflow at nagda-download ng resulta.

## Isang beses lang na setup

Kailangan sa PC ang internet, Git for Windows, GitHub CLI (`gh`), at Python 3. Hindi kailangan ang Android Studio o Flutter para mag-build sa PC. Sa unang paggamit, magla-login ang GitHub CLI sa browser kung hindi pa naka-authenticate ang PC. Kailangan ding may access ang account sa private repository na `mervinagustino/retail-pos-apk-builder`.

## Bawat build

Patakbuhin ang `.bat` at piliin ang `owner`, `admin`, `customer`, o `all`. Default ang `owner`. Kokopyahin nito ang latest source mula sa private repo papunta sa `%USERPROFILE%\RetailPOSCloudBuild`, magpapatakbo ng GitHub Actions, at magda-download ng APK sa `Downloads\RetailPOS_APKs\<run-id>`. Piliin ang install prompt para mag-install sa nakakonektang Android phone kung naka-install at nasa `PATH` ang `adb`; kung wala, maaari mong buksan nang mano-mano ang APK sa phone.

Ang APK build ay para sa ARM 32-bit at ARM64 Android devices (karaniwang POS phone/tablet); hindi kasama ang x86/x86_64 emulator/device targets upang mapababa ang oras at laki ng cloud build.

Ang build ay nangangailangan ng internet at maaaring tumagal ng ilang minuto. Nililimitahan ng workflow ang native build sa 30 minuto; kapag pumalya ang analysis, tests, o Android build, walang APK na ida-download. Nananatili ang artifact sa GitHub nang pitong araw.

## Firebase configuration

Wala pang flavor `google-services.json` sa source na in-upload. Kaya local/offline mode ang kasalukuyang workflow build; hindi gagana ang Firebase login, SMS verification, o cloud sync. Huwag i-commit ang Firebase config files o signing keys. Para sa Firebase build, i-configure muna ang mga credential bilang GitHub Actions secrets at baguhin ang workflow para isulat ang mga ito sa runner.

## APK signing

Debug signing ang gamit ng kasalukuyang release APK para sa sideload at testing. Hindi ito Play Store production signing. Gumawa at magtago ng hiwalay na production keystore bago mag-publish sa Play Store.

## Backup at phone verification

Sa Store Settings, piliin ang **Save local backup** para pumili ng lokasyon ng `.rpbackup` file. Hindi naka-encrypt ang backup. Naglalaman ito ng app-private root JSON/JSONL files at maaaring may sensitibong store settings. Hindi nito ibinabalik ang Firestore/cloud data o external reports.

Ang **Restore backup** ay nagva-validate at nagtatakda ng restore na ilalapat sa susunod na pagbukas ng app, bago mag-load ang POS data. Gumawa muna ng backup at isara/buksan muli ang app pagkatapos pumili ng restore file.

Ang **Verify & link mobile** ay nagli-link ng na-verify na numero sa kasalukuyang Firebase UID. Hindi nito pinapalitan o binubura ang email address. Kailangan pa ring gumawa at mag-configure ng Firebase custom claims sa trusted server para sa Admin access.

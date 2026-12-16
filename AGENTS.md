# Regras do Projeto — Contas Simples

## Distribuição do APK release otimizado

- Sempre que gerar um APK release otimizado deste projeto, compile com `--split-per-abi`:
  `flutter build apk --release --split-per-abi`
- Copie `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` para `D:\GIt\AppServer\data\repo\contas-simples-<versao>.apk`.
- `<versao>` corresponde ao `versionName` do campo `version` em `pubspec.yaml`, sem o `+<buildNumber>` (ex.: `1.0.1` quando `version: 1.0.1+3`).

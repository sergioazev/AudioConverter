# Build & Distribuição — Audio Converter

App nativo macOS (Apple Silicon / arm64) para conversão de áudio com QC de loudness.

## Requisito em cada Mac
O app usa o **ffmpeg do sistema** para normalização e MP3/FLAC:
```
brew install ffmpeg
```
Sem ffmpeg, o app ainda converte WAV/AIFF/AAC/ALAC (via AVFoundation), mas a normalização
de loudness e MP3/FLAC ficam desabilitados (o app avisa na interface).

## Fase 1 — Gerar o app (.app + .dmg) — funciona já
```
bash Packaging/build_app.sh     # → dist/AudioConverter.app (arm64, ad-hoc + hardened runtime)
bash Packaging/make_dmg.sh      # → dist/AudioConverter-1.0.dmg
```
Universal (se houver Macs Intel):
```
ARCHS="arm64 x86_64" bash Packaging/build_app.sh
```

### Abrir num Mac da equipe (assinatura ad-hoc)
Como ainda não há Developer ID, o Gatekeeper bloqueia na 1ª vez. Liberar com **uma** das opções:
- Botão direito no app → **Abrir** → **Abrir**; ou
- Terminal: `xattr -dr com.apple.quarantine /Applications/AudioConverter.app`

## Fase 2 — Notarização (abre liso, sem avisos) — requer Apple Developer ID
1. Apple Developer Program (US$ 99/ano) + certificado **Developer ID Application** no Keychain.
2. Salvar credenciais uma vez:
   ```
   xcrun notarytool store-credentials [[[[[[[[ARGO]]]]]]]]-notary \
     --apple-id "sergio@argonautas.tv" --team-id "TEAMID" --password "<senha-app-specific>"
   ```
3. Build + notarizar:
   ```
   SIGN_ID="Developer ID Application: Nome (TEAMID)" bash Packaging/build_app.sh
   SIGN_ID="Developer ID Application: Nome (TEAMID)" NOTARY_PROFILE="[[[[[[[[ARGO]]]]]]]]-notary" \
     bash Packaging/notarize.sh
   ```

## Estrutura
| Arquivo | Função |
|---|---|
| `build_app.sh` | build release + [[montagem]] do .app + assinatura |
| `make_dmg.sh` | empacota o .dmg de instalação |
| `notarize.sh` | (Fase 2) Developer ID + notarização + staple |
| `gen_icon.swift` | gera o ícone do app |
| `Info.plist` / `AudioConverter.entitlements` | metadados / entitlements |

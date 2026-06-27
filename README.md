# AudioConverter

Conversor de áudio nativo para macOS (SwiftUI), com medição de loudness — para
preparar e normalizar áudio em fluxos de pós-produção.

Feito na [Argonautas](https://argonautas.tv) (LAB de pós-produção, Brasília-DF).

## Recursos

- **Conversão de áudio** entre formatos (`ConversionEngine`)
- **Loudness** — medição/normalização (`Loudness`)
- UI SwiftUI com fila de arquivos (`ConverterViewModel`, `AudioFileModel`,
  `ContentView`)

## Build & run

Requisitos: macOS 13+, Swift 5.9+.

```bash
swift run AudioConverter
```

## Licença

[MIT](LICENSE) — © 2026 Sérgio Azevedo / Argonautas.

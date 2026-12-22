# VetECG Analyzer 🫀

Aplicación iOS nativa para digitalizar y analizar electrocardiogramas de perros y gatos.

## Estado
**Prototipo técnico inicial (v0.1).** La extracción por color y las mediciones son experimentales; **no usar para decisiones clínicas** hasta completar validación con ECG anotados.

## Funcionalidades previstas y acordadas
- Fotografía guiada (nivel mediante Core Motion) o normal; importación desde Fotos y Archivos.
- Imágenes de DII, I/II/III o las seis derivaciones frontales; asignación automática asistida y manual.
- Selección de uno o varios colores, tolerancia y edición de artefactos.
- Calibración independiente X/Y con lupa, cursores y ajuste fino; 25/50 mm/s, 5/10/20 mm/mV.
- Detección asistida de P, QRS y T con anotaciones editables, deshacer/rehacer y exclusión de segmentos dudosos.
- Medias, rangos y variabilidad, eje eléctrico cuando sea válido, ritmo y arritmias frecuentes (por validar).
- Varios archivos por estudio; ficha perro/gato con raza, edad y peso; identificador opcional, fecha, etiquetas, historial local.
- PDF con ECG anotado, PNG, CSV y JSON.

## Prototipo incluido
Incluye pantalla SwiftUI, importación de fotos y cámara, indicador de inclinación respecto a horizontal, calibración básica, selección de color del trazado, extracción experimental y cálculo de RR/FC cuando la señal lo permita.
Las funciones clínicas restantes son parte del plan y **no están implementadas**.

## Construcción
El repositorio utiliza [XcodeGen](https://github.com/yonaskolb/XcodeGen) para generar el proyecto Xcode a partir de `project.yml`.

```bash
xcodegen generate
xcodebuild -project VetECGAnalyzer.xcodeproj -scheme VetECGAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

En Codemagic, conectar este repositorio y ejecutar el workflow `ios-simulator` definido en `codemagic.yaml`. Para instalación física y TestFlight, configurar firma y credenciales de Apple Developer por separado; no hay claves privadas en este repositorio.

## Consideraciones geométricas
El nivel horizontal ayuda al fotografiar papel situado sobre una mesa horizontal, pero no garantiza perpendicularidad si el papel está inclinado. El análisis definitivo requiere evaluación de perspectiva y calibración local.

## Privacidad
Procesamiento local por defecto. No subir imágenes identificativas de pacientes al repositorio público.

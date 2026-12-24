# Quaterno

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/mark-night.png">
    <img src="assets/brand/mark.png" width="100" alt="Logo de Quaterno">
  </picture>
</p>

<p align="center"><strong>Tus apuntes de clase, organizados por materia.</strong></p>

<p align="center">
  <img src="https://img.shields.io/badge/Versi%C3%B3n%20de%20prueba-v1.5.18-7855D9?style=for-the-badge" alt="Versión local de prueba 1.5.18">
  <img src="https://img.shields.io/badge/Plataforma-Android%2010%2B-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Android 10 o posterior">
  <img src="https://img.shields.io/badge/Flutter-3.41.9-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter 3.41.9">
  <img src="https://img.shields.io/badge/Dart-3.11.5-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart 3.11.5">
  <img src="https://img.shields.io/badge/Visi%C3%B3n-ML%20Kit-4285F4?style=for-the-badge&logo=google&logoColor=white" alt="Google ML Kit">
</p>

---

## Descripción

Quaterno es una **aplicación Android que organiza las fotos de tus clases** por materia y horario. La hice porque encontrar la foto de un pizarrón o de un cuaderno entre cientos de fotos del día a día se volvía cada vez más difícil.

No cambia tu forma de tomar fotos: usas la cámara de siempre y Quaterno compara la hora de cada foto con tu horario para saber de qué clase es. **Flutter y Dart** se encargan de la interfaz, el calendario y la lectura del horario; **Kotlin y Google ML Kit** leen la galería y reconocen los apuntes dentro del teléfono. Si hay duda, la app te pregunta, y las fotos originales nunca se modifican.

**Ejemplo:** tomas una foto el lunes a las 10:48. Tu horario dice que los lunes de 10:00 a 11:30 tienes Cálculo. Si la imagen parece un apunte, aparece sola en Cálculo.

<p align="center"><strong>Tema Papel</strong></p>
<p align="center">
  <img src="docs/media/home.png" alt="Tema Papel: inicio" width="175">
  <img src="docs/media/subjects.png" alt="Tema Papel: materias" width="175">
  <img src="docs/media/schedule.png" alt="Tema Papel: horario" width="175">
  <img src="docs/media/review.png" alt="Tema Papel: revisión de fotos" width="175">
</p>

<p align="center"><strong>Tema Tinta</strong></p>
<p align="center">
  <img src="docs/media/home-dark.png" alt="Tema Tinta: inicio" width="175">
  <img src="docs/media/subjects-dark.png" alt="Tema Tinta: materias" width="175">
  <img src="docs/media/schedule-dark.png" alt="Tema Tinta: horario" width="175">
  <img src="docs/media/review-dark.png" alt="Tema Tinta: revisión de fotos" width="175">
</p>

<p align="center"><sub>Inicio, materias, horario semanal y revisión de fotos, con datos de ejemplo.</sub></p>

### Contenido

[Funciones](#funciones-principales) · [Cómo clasifica](#cómo-funciona) · [Privacidad](#privacidad) · [Instalación](#instalación) · [Cómo usarla](#cómo-usar-quaterno) · [Problemas comunes](#problemas-comunes) · [Pruebas](#pruebas-y-compilación) · [Estructura](#estructura-del-repositorio) · [Demostración](#demostración)

---

## Funciones principales

- **Organización automática:** encuentra las fotos tomadas durante tus clases, con 15 minutos de margen antes y después, y las guarda en su materia.
- **Horario de clases:** calendario semanal con fechas de vigencia. Puedes crear clases, arrastrarlas para cambiarlas de hora, o borrar varias por materia o por día. Cada una puede llevar edificio, salón, clave y CRN.
- **Importar el horario:** lee el PDF del horario del Tec de Monterrey (IRIS o MiTec) y te muestra las clases y los choques antes de guardar.
- **Materias y carpetas:** agrupa los apuntes por materia y fecha, y las materias por semestre. Cada portada se personaliza con color, ilustración o una foto.
- **Revisión de fotos:** confirma las dudosas una por una o varias a la vez, cámbialas de materia u oculta las que no son apuntes. Estos cambios se pueden deshacer.
- **Visor:** desliza o toca para pasar de foto y acerca hasta 5 veces.
- **Apariencia:** tema claro (Papel) y oscuro (Tinta).

---

## Cómo funciona

### Clasificación de fotos

```text
Galería de Android (MediaStore)
          |
          v
¿Es una foto de la cámara tomada durante una clase?  -- no --> no se analiza
          |
          sí
          v
Reconocimiento en el teléfono (ML Kit)
          |
          +-- parece apunte ----> materia de esa clase
          +-- hay duda ---------> Por revisar
          `-- no es apunte -----> no aparece en Quaterno
```

1. **Primero, la hora.** Quaterno compara la fecha y hora de cada foto con tu horario antes de abrir la imagen. Las que están fuera de clase no se analizan. Sin horario no hay búsqueda automática.
2. **Después, la imagen.** Analiza una copia pequeña en memoria: busca superficies claras u oscuras con trazos y usa ML Kit para reconocer pizarrones, papel o diapositivas.
3. **El texto, solo si hace falta.** Si todavía hay duda, busca texto en la foto. No guarda lo que lee.
4. **Al final, tu decisión.** Lo que corriges a mano siempre tiene prioridad.

Así se revisan las fotos dudosas:

<p align="center">
  <img src="docs/media/review.gif" width="480" alt="Revisar fotos dudosas: guardar dos juntas y descartar la de un perro">
</p>

Y así se resuelven los casos especiales:

| Situación | Qué hace Quaterno |
| --- | --- |
| Foto entre dos clases seguidas | Gana la clase que se estaba dando a esa hora; el margen solo cuenta si no había ninguna. |
| Dos materias posibles a la misma hora | La manda a **Por revisar**, aunque sea claramente un apunte. |
| Captura de pantalla | La descarta. |
| Foto sin fecha u hora de captura | No la clasifica sola; puedes agregarla a mano. |
| Foto fuera del horario de clase | No la busca sola; puedes agregarla a mano. |
| Cambias tu horario | Las fotos que no asignaste a mano se acomodan con el horario nuevo al sincronizar. |

El análisis avanza en grupos de cuatro fotos para mostrar resultados poco a poco, y recuerda el resultado para no repetirlo.

### Horario e importación del PDF

<p align="center">
  <img src="docs/media/import.gif" width="480" alt="Importar el PDF del horario y ver cómo se llena la semana">
</p>

El PDF se lee en el teléfono. Si tiene texto, Android 15 o posterior lo obtiene directamente; en otras versiones, o si es una imagen, se usa reconocimiento de texto. Quaterno no adivina los días, horas o fechas que falten: en ese caso crea solo la materia y te avisa.

Si una clase nueva choca con otra, eliges cuál conservar. La nueva solo reemplaza a la anterior durante sus propias fechas, así tus fotos de semestres pasados siguen en su lugar. Se aceptan archivos sin contraseña, de hasta 20 MB y 30 páginas.

---

## Privacidad

- **Funciona sin cuenta y sin internet.** La app ni siquiera pide permiso para conectarse.
- **Tus fotos originales se quedan en la galería.** Quaterno no las mueve, edita ni borra.
- **Solo guarda lo necesario en el teléfono:** materias, horario, portadas, referencias a las fotos y tus decisiones.
- **Tú eliges el acceso.** En Android 14 o posterior puedes permitir solo algunas fotos.
- **No hay copia de seguridad.** Si borras los datos o desinstalas la app, pierdes el horario y la organización, pero no las fotos.
- **Los datos públicos son de ejemplo.** Las capturas y el horario de este repositorio no son de una persona real.

---

## Requisitos

| Componente | Versión requerida o probada |
| --- | --- |
| Teléfono o emulador | Android 10 o posterior (API 29) |
| Flutter | 3.41.9 |
| Dart | 3.11.5 |
| Android SDK | API 36 |
| Java | Compila para Java 17; probado con JDK 21 |

Salvo la de Android, son las versiones con las que se probó el proyecto, no necesariamente las mínimas.

## Instalación

Aún no está publicada en una tienda; se instala desde el código. Conecta un teléfono con la depuración USB activada, o abre un emulador, y desde la carpeta del proyecto ejecuta:

```bash
flutter pub get
flutter run
```

`flutter doctor` te dice si falta algo por instalar.

### Cómo usar Quaterno

1. **Da acceso a tus fotos.** Pueden ser todas o solo las que elijas.
2. **Agrega tu horario.** En **Horario > + > Importar horario del Tec** elige tu PDF, o crea las clases a mano. Para probar, usa este [horario de ejemplo](docs/examples/sample-timetable.pdf).
3. **Toma fotos como siempre**, con la cámara del teléfono.
4. **Vuelve a Quaterno.** Se sincroniza sola al abrirla.
5. **Revisa las dudosas** en **Por revisar**. Deja presionada una foto para elegir varias.
6. **Encuentra tus apuntes** en **Materias**, o toca una clase del horario y elige **Ver apuntes**.

También puedes agregar una foto a mano, aunque la hayas tomado fuera de clase.

### Problemas comunes

| Problema | Qué revisar |
| --- | --- |
| No aparece ninguna foto | Que tengas un horario, que sus fechas incluyan el día de la foto y que la app tenga acceso a ella. |
| Falta una foto en particular | Que sea de la cámara y se haya tomado durante la clase o hasta 15 minutos antes o después. Si no, agrégala a mano. |
| Una foto está en otra materia | Cámbiala desde el visor y revisa la hora de esa clase en el horario. |
| Todo cae en **Sin materia** o **Por revisar** | Busca clases que se empalmen en el horario. |
| No reconoce el PDF | Que sea el horario de IRIS o MiTec y no tenga contraseña. También puedes crear las clases a mano. |

---

## Pruebas y compilación

```bash
flutter analyze
flutter test --concurrency=1
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

Las pruebas cubren la lectura del PDF, el calendario, la revisión de fotos, las materias y carpetas, los temas, la caché de miniaturas y el visor.

El filtro por horario en Kotlin tiene su propia prueba, que no necesita Android: compila juntos `ClassSchedule.kt` y `test/native/ClassScheduleTest.kt`, y ejecuta `dev.carlo.quaterno.ClassScheduleTestKt`.

- **Última comprobación:** las 75 pruebas de Flutter pasan y `flutter analyze` no encuentra problemas (23 de diciembre de 2026).
- El APK local de prueba más reciente es la **v1.5.18** (código de versión `2067`). `pubspec.yaml` indica `1.5.7+35` porque la versión se cambia al compilar.
- El APK usa una firma de depuración. Antes de distribuirlo, configura una firma propia y guárdala fuera del repositorio.

**Limitaciones:**

- Puede equivocarse con fotos borrosas, oscuras, lejanas o con poco contraste.
- La lectura del PDF depende de su formato. Falta comprobar el de MiTec con un horario real y más variantes de IRIS.
- Falta medir qué tan bien clasifica en teléfonos reales.

---

## Estructura del repositorio

```text
Quaterno/
|-- android/              # Integración con Android y clasificador
|-- lib/
|   |-- app.dart          # Aplicación, idioma y tema
|   |-- main.dart         # Punto de entrada
|   |-- models/           # Clases, portadas e ilustraciones
|   |-- screens/          # Apuntes, materias, horario, revisión e inicio
|   |-- services/         # Conexión con Android, lectura del PDF y caché
|   |-- theme/            # Colores y tema
|   |-- utils/            # Fechas, conteos y vibración
|   `-- widgets/          # Piezas reutilizables de la interfaz
|-- assets/               # Marca y fuentes
|-- docs/
|   |-- examples/         # Horario de ejemplo en PDF
|   `-- media/            # Capturas, GIF, tráiler ligero y créditos
|-- test/                 # Pruebas de Flutter y del horario nativo
`-- pubspec.yaml          # Dependencias y recursos
```

Para empezar a leer el código:

| Archivo | Qué hace |
| --- | --- |
| [`PhotoClassifier.kt`](android/app/src/main/kotlin/dev/carlo/quaterno/PhotoClassifier.kt) | Decide si una foto es un apunte, si hay duda o si se descarta. |
| [`ClassSchedule.kt`](android/app/src/main/kotlin/dev/carlo/quaterno/ClassSchedule.kt) | Encuentra la clase que corresponde a la hora de una foto. |
| [`MainActivity.kt`](android/app/src/main/kotlin/dev/carlo/quaterno/MainActivity.kt) | Permisos, galería, datos guardados y lectura del PDF. |
| [`tec_schedule_parser.dart`](lib/services/tec_schedule_parser.dart) | Convierte el texto del PDF en clases. |
| [`album_screen.dart`](lib/screens/album/album_screen.dart) | Guarda el estado que comparten las pantallas principales. |

## Tecnologías

| Tecnología | Para qué se usa |
| --- | --- |
| [Flutter](https://flutter.dev/) / [Dart](https://dart.dev/) | Interfaz, estado y horario |
| [Kotlin](https://kotlinlang.org/) | Integración con Android |
| [Google ML Kit](https://developers.google.com/ml-kit) | Reconocimiento de imágenes y texto en el teléfono |
| [Android MediaStore](https://developer.android.com/training/data-storage/shared/media) | Acceso a la galería y a la fecha de las fotos |
| [Remotion](https://www.remotion.dev/) / [Three.js](https://threejs.org/) | Tráiler y animación 3D de la interfaz |
| [FFmpeg](https://ffmpeg.org/) | Edición y exportación del video |

---

## Cambios recientes (v1.5.18, versión local de prueba)

- Filtro de fotos según el horario y borrado de varias clases a la vez.
- Carpetas de materias, revisión de varias fotos y visor con deslizar o tocar.
- Mejoras en las miniaturas, la animación de inicio y la edición del calendario.
- Código separado en pantallas, servicios, modelos y piezas de interfaz; más pruebas y avisos más claros.

## Próximos pasos

- **Horas libres en común (planeado):** guardar los horarios de tus amigos, con su permiso, y elegir con quiénes quieres reunirte. Quaterno compararía los horarios y marcaría cuándo están libres todos. Podrías cambiar el grupo y limitar las horas, por ejemplo de 09:00 a 19:00.

## Desarrollador

<p align="center"><a href="https://github.com/robberto-carlo">Roberto Carlo Ponce</a></p>

---

## Demostración

<p align="center">
  <a href="docs/media/demo.mp4">
    <img src="docs/media/preview.gif" width="640" alt="Quaterno: cada foto cae en la clase que corresponde a su día y hora">
  </a>
</p>

<p align="center"><strong><a href="docs/media/demo.mp4">Ver el tráiler completo (MP4)</a></strong></p>

El tráiler dura 52 segundos y muestra cómo se importa el horario, se mueve una clase, cada foto llega a su materia según el día y la hora, y se revisan las siete dudosas. Usa la interfaz real con datos de ejemplo; los movimientos de cámara y del puntero son animación, así que no representa la velocidad real de la app.

**Video:** 1280 x 720, 60 FPS, versión ligera para la web. [Créditos y licencias](docs/media/CREDITS.txt).

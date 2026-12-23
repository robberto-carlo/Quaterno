# Quaterno

Quaterno es una aplicación Android para estudiantes que organiza las fotografías de apuntes por materia y horario, sin depender de una cuenta ni de servicios en la nube.

## Funciones

- Detecta fotografías de apuntes tomadas con la cámara únicamente dentro del horario vigente, con 15 minutos de margen antes y después de cada clase. Sin horario no analiza fotos automáticamente. Las imágenes ambiguas aparecen en **Por revisar**.
- Organiza apuntes por materia y fecha mediante un horario semanal editable. También permite agregar imágenes manualmente.
- Importa horarios PDF de IRIS del Tec de Monterrey, con vista previa, fechas de vigencia y selección de conflictos.
- Permite personalizar las portadas y elegir entre los temas Papel y Tinta.
- Conserva las fotografías originales y las decisiones manuales del usuario.

## Cómo usarla

1. Otorga acceso a las fotos que quieras organizar. Android 14 o posterior permite limitar la selección.
2. Crea las materias y sus horarios o importa el PDF desde **Horario > + > Importar horario del Tec**.
3. Toma fotos con la cámara habitual y vuelve a Quaterno. Puedes revisar o corregir su clasificación.
4. En **Materias > Crear carpeta** puedes agrupar materias, por ejemplo por semestre. El menú de tres puntos cambia el nombre, mete o saca materias y borra la carpeta, con o sin sus materias. Al borrar una materia, sus fotos pasan a **Sin materia**.
5. Explora las materias, consulta las fotos y navega por las semanas del horario. Cada clase puede llevar edificio, salón, clave y CRN: se leen del PDF o se escriben en **Lugar y clave**. Toca una clase para ver sus datos y abrir sus apuntes; para moverla o cambiarla entra a **Editar** (**Cancelar** deja el horario como estaba). Desde Horario > Editar > Borrar clases puedes quitar los horarios de una materia o de todas, completos o solo ciertos días, sin borrar fotos originales.

## Tecnología y privacidad

Flutter (Dart) para la interfaz, Kotlin para la integración con Android, MediaStore para la galería y ML Kit para el procesamiento local de imágenes y documentos. Compatible con Android 10 o posterior.

La aplicación no requiere Internet. Los horarios y las referencias a las fotografías se guardan en el almacenamiento local privado de la app; no se copian los originales ni se almacenan transcripciones. La copia de seguridad de Android de los datos de Quaterno está desactivada. Si desinstalas la aplicación o borras sus datos, pierdes las asignaciones y horarios guardados, no los originales de tu galería.

El clasificador puede equivocarse, especialmente con fotos oscuras, borrosas o con pocas letras. El usuario puede corregirlas o agregarlas manualmente. La importación PDF depende del formato; revisa siempre la vista previa. El formato IRIS se ha comprobado en el emulador con ejemplos; el PDF de MiTec con horario real y el rendimiento en un teléfono físico están pendientes de validación.

## Desarrollo

Requisitos: Flutter, Android SDK y JDK compatibles con la configuración del proyecto.

```sh
flutter pub get
flutter analyze
flutter test --concurrency=1
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

Estructura principal:

```text
lib/
  main.dart     arranque
  app.dart      tema, idioma y transición claro/oscuro
  screens/      pantallas: album (apuntes, materias, horario y revisión) y startup
  widgets/      piezas reutilizables: botones, encabezados, tarjetas, calendario, portadas
  models/       clases, portadas e ilustraciones, y sus reglas
  services/     canal con Android, lectura e importación del PDF, caché de miniaturas
  theme/        colores y tema
  utils/        fechas, conteos y vibración
test/           pruebas con la misma organización que lib; helpers tiene lo que comparten
```

La pantalla `screens/album/` comparte un solo estado: `album_screen.dart` lo guarda y cada sección está en su propio archivo.

En `android/.../`: `MainActivity.kt` (permisos, galería y PDF), `PhotoClassifier.kt` (reconocimiento de apuntes) y `ClassSchedule.kt` (filtro por horario).

Las pruebas nativas del filtro horario se pueden ejecutar con Kotlin/JVM (sin Android): compila `ClassSchedule.kt` y `test/native/ClassScheduleTest.kt` juntos y ejecuta `dev.carlo.quaterno.ClassScheduleTestKt`.

El APK local usa una firma de depuración para las pruebas. Para distribuirlo como APK de producción, configura una clave de firma propia y mantenla fuera del repositorio.

## Referencias

- [Flutter](https://docs.flutter.dev/)
- [ML Kit](https://developers.google.com/ml-kit)
- [MediaStore](https://developer.android.com/training/data-storage/shared/media)
- [Acceso parcial a fotos en Android](https://developer.android.com/about/versions/14/changes/partial-photo-video-access)

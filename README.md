# Quaterno

Antes Margen y Matiz; la carpeta de desarrollo y el identificador Android se conservan para mantener los datos y compatibilidad de actualización.

Álbum local de apuntes para Android 10 o posterior. Proyecto Flutter independiente, con integración Kotlin para MediaStore, el selector de documentos y ML Kit Image Labeling 17.0.9 y Text Recognition 16.0.1 integrados. Interfaz en español. No requiere cuenta. La distribución local usa la firma de depuración de esta computadora. No es una firma de publicación.

## Uso

1. Abre Hoy y elige el acceso. En Android 14 o posterior, puedes seleccionar solo algunas imágenes. En ese caso tendrás que ampliar la selección para ver fotos nuevas. Con el permiso denegado, puedes importar una foto con el selector local. Si Android deja de mostrar el diálogo, cambia el permiso en Ajustes → Aplicaciones → Quaterno → Permisos.
2. En Materias crea un cuaderno. Horario muestra la semana habitual, de lunes a domingo y de 00:00 a 24:00: desliza horizontal/verticalmente. Usa Agregar > Crear clase manual o toca una celda libre. Toca una clase para consultar y editar; Editar habilita arrastrar con ajuste de 15 minutos y desplazamiento automático de borde. Listo desactiva el arrastre. Se conserva duración al mover y se rechazan solapamientos o cruces de medianoche. Cambiar el horario recalcula las asignaciones automáticas de fotos; las etiquetas manuales prevalecen. Importar horario del Tec sigue pendiente hasta adaptar el archivo real.
3. Usa tu cámara habitual. Al volver a la app se consultan las fotos accesibles de cámara (DCIM/Camera, DCIM raíz, OpenCamera o Pictures/Camera). También puedes sincronizar en Hoy. Las imágenes de otras carpetas se pueden importar explícitamente.
4. Los apuntes probables se agrupan por fecha y se asignan por hora local. Si falta fecha de captura, se usa la fecha de alta de MediaStore. Una importación sin fecha legible puede aparecer en «Sin fecha». Los cambios del horario recalculan las asignaciones automáticas, también las anteriores.
5. En Por revisar, abre una foto y selecciona Guardar en… o bien ocúltala. Las fotos del álbum admiten zoom y cambio de materia. Una decisión manual prevalece sobre el horario. Ocultar no elimina el original. Puedes deshacer desde el aviso o importar de nuevo.

## Datos y límites

El escaneo comienza al abrir, volver o sincronizar. No hay servicio de vigilancia en segundo plano. Un lote ya iniciado puede terminar al salir. El primer recorrido incluye el historial accesible de cámara. En lotes de hasta cuatro fotos nuevas se decodifica una versión reducida y se analiza localmente. Las aperturas siguientes reutilizan decisiones por URI y fecha de modificación. El álbum privado guarda referencias, clases, correcciones y clasificación en preferencias, sin copiar la galería ni almacenar la transcripción. Las miniaturas se generan en memoria. Los archivos importados conservan su permiso de lectura del selector mientras Android lo permita. Revocar acceso, mover o borrar originales puede impedir abrirlos. Al borrar los datos de la app se pierden la agenda y las decisiones locales. Copia de seguridad de Android desactivada.

No hay detección biométrica ni reconocimiento matemático especializado. El filtro híbrido combina etiquetas visuales, fondo, contraste local, distribución de trazos y OCR selectivo para casos ambiguos. Las pistas de interfaz y los nombres de capturas reducen falsos positivos. Una foto real con letras, una selfie detallada o una captura renombrada pueden acabar en revisión. Un apunte oscuro, lejano, borroso o muy escaso puede quedar fuera. La importación explícita permite recuperarlo. El detector no determina el tema de estudio por el contenido. Una galería grande puede tardar mucho en la primera apertura. No se ha evaluado en un Galaxy S22 físico.

## Desarrollo

En PowerShell, desde esta carpeta con Flutter disponible en PATH, ejecuta:

```powershell
flutter pub get
flutter analyze
flutter test --concurrency=1
flutter build apk --release --target-platform android-arm64 --split-per-abi
flutter build apk --debug --target-platform android-x64
```

Se excluyó INTERNET también en debug. Para probar, instala el APK con ADB en un emulador verificado. No dependas de hot reload. El proyecto limita Gradle a dos trabajadores y 1536 MiB. No se instalaron herramientas globales.

- [Guía de ML Kit](https://developers.google.com/ml-kit/vision/text-recognition/v2/android)
- [MediaStore](https://developer.android.com/training/data-storage/shared/media)
- [Acceso parcial](https://developer.android.com/about/versions/14/changes/partial-photo-video-access)



### Horario y arranque (1.2.3)

Toca el día o la hora para abrir un selector semanal o ruedas de horas y minutos; el teclado es opcional. Elige o crea una materia desde el formulario sin perder los demás datos. El arranque de Android y Flutter usa el mismo fondo morado sólido, sin sombras. Flutter espera su primer fotograma y transforma la lupa centrada en la palabra Quaterno durante 2 s, con una pausa inicial de 500 ms y el mango verde menta constante. El escaneo continúa en paralelo; si hay movimiento reducido o error no espera la animación.

### Portadas (1.3.0)

En Nueva materia o Editar materia, toca Cambiar portada. Elige una ilustración local, un color o una foto propia; confirma la creación/edición para guardar. La foto se reduce a 512 px y no modifica el original.

### Miniaturas (1.4.5)

Las portadas automáticas con foto ocupan toda la miniatura, sin un marco de cuaderno dentro. Las portadas elegidas por el usuario conservan su ilustración o imagen y sus colores. Durante la carga no se superpone un icono de foto; los fallos de lectura mantienen un indicador de error y no alteran el original.

### Importar horario del Tec (1.5.0)

En IRIS, abre **Mi horario guardado → Descargar horario** (PDF). En Quaterno ve a **Horario → Agregar → Importar horario del Tec**, selecciona el archivo y revisa la vista previa. Procesamiento local, sin cuentas ni Internet. El PDF con una materia sin horario añade únicamente su materia si confirmas. Las clases con fecha y hora válidas conservan su vigencia; navega por semanas para consultar cambios entre períodos. La cabecera muestra los días y números de fecha reales, con flechas, Hoy y un selector de fecha al tocar el rango. Reimportar el mismo horario no duplica los bloques. Los conflictos muestran ambas clases: puedes conservar la anterior o preferir la nueva durante su vigencia; la clase anterior se conserva antes y después. El cambio solo se guarda al confirmar. No se borran datos existentes.

El parser también reconoce el texto de la vista Detalle de MiTec (fecha, código, días y horas); el PDF impreso de MiTec aún no está verificado en un archivo real. No se identificó exportación JSON/ICS oficial de IRIS. En Android 15+ se lee texto del PDF; para documentos sin texto o versiones anteriores se usa el OCR local ya incluido, con revisión obligatoria. No se infieren horas ni fechas; si el formato no se reconoce, no se guarda nada. Selecciona solo PDF de origen conocido (hasta 20 MiB y 30 páginas).

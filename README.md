# ClimatIA · Android 0.2.1

Prototipo educativo para la Región de Coquimbo. No emite alertas oficiales ni vigila emergencias en segundo plano.

## Probar en equipo

Instala el APK de prueba en Android desde una fuente de confianza. No requiere cuenta ni servidor propio. La lupa permite elegir una comuna sin ubicación. El botón de ubicación solicita posición aproximada y elige el punto de referencia más cercano. Actualiza con la flecha circular. La hora indica la referencia del pronóstico en Chile.

1. Selecciona La Serena y compara con Vicuña mediante el mapa o la lupa. Amplía el mapa para separar puntos próximos. El color expresa riesgo actual, el texto cambia con la capa.
2. En Perfil activa el ejemplo guardado para comparar resultados entre teléfonos. Usa la misma fecha, comuna y perfil en ambos.
3. Cambia entre Deporte y Trabajo exterior. En Avisos revisa el intervalo y el mensaje. Varias actividades pueden compartir la misma franja. El altavoz usa la voz configurada en Android.
4. Abre «¿Cómo se calculó?» y compara la estimación a tres horas con el proveedor. La notificación de la pantalla Avisos es una prueba manual. Si Android solicita permiso, acéptalo y pulsa otra vez.
5. Para dar feedback, anota modelo de teléfono, versión Android, comuna, perfil, modo, pasos, resultado esperado y observado. Evita incluir datos personales.

## Entorno

Flutter 3.50.4 estable, SDK Android 37 y JDK 25. En este equipo Flutter está en ~/.local/opt/flutter y el JDK en ~/Escritorio/android-studio/jbr. Desde la raíz:

    flutter pub get
    flutter analyze
    flutter test
    flutter build apk --release

El APK interno usa firma de depuración. Conserva la misma clave local para actualizar sin desinstalar. No subir claves al repositorio. Antes de distribución pública se necesita firma de publicación.

## Datos y límites

[Open-Meteo](https://open-meteo.com/) (CC BY 4.0), pronóstico horario y archivo. La app consulta 15 coordenadas públicas fijas, sin enviar el GPS a la API. Conserva la última descarga. El ejemplo de diciembre de 2026 contiene predicciones archivadas, no mediciones. Mapa local de contornos simplificados de [Caracena/chile-geojson](https://github.com/Caracena/chile-geojson/blob/master/4.geojson). Verificar permisos de redistribución de la cartografía antes de publicar. No representa límites oficiales.

Para reproducir el ajuste con Python 3 ejecutar desde la raíz:

    python3 tool/train.py

El archivo histórico remoto puede revisarse posteriormente. Regresión de mínimos cuadrados sobre cuatro puntos, 2024 para ajuste y 2025 para prueba. Entrada: temperatura, variación de tres horas, humedad, viento y armónicos horarios. Objetivo: temperatura tres horas después. Referencia: persistencia. Evaluación con archivo meteorológico, no estaciones independientes. En la app las entradas son datos del pronóstico, por lo que el error histórico no mide el rendimiento operativo. Las otras once comunas extrapolan el modelo. UV, lluvia y viento proceden del proveedor. Avisos y planificación usan reglas experimentales en lib/weather.dart y lib/main.dart.

## Paso a Huawei

Source separa la adquisición de datos del cliente. Sustituir OpenMeteo por una API HTTPS en ECS que entregue las mismas series y hora regional. Versionar pesos y métricas en OBS. Repetir el entrenamiento con el mismo corte temporal en ECS o ModelArts y contrastar predicciones de ambos entornos. Mantener inferencia y ejemplo local como respaldo. Añadir RDS o DCS solo al requerir persistencia central o caché. Nunca integrar credenciales cloud en el APK. No hay recursos Huawei desplegados.

## Agenda 0.2.0

Usa Android con fecha, hora y zona horaria de Chile continental. En **Agenda** elige el día y toca **+**. Solo hacen falta el título y la fecha. Toca el nombre para desplegar el análisis, editar, borrar o añadir subtareas. Marca el círculo para completar. Al terminar la última subtarea puedes mantener la tarea principal pendiente. Una subtarea puede tener otra fecha y comuna. Toca su nombre dentro de la tarea principal para ir al día correspondiente.

- **Pendientes** incluye tareas futuras y atrasadas. Una tarea sin hora vence al terminar el día. La fecha límite es el último día programable y también limita la repetición.
- **Repeticiones**. Se crean ocurrencias independientes en una ventana móvil de 62 días y al consultar meses posteriores. La serie mensual conserva el día inicial o el último del mes más corto. Las subtareas se asignan solo a su ocurrencia. Cambiar el texto de la original no modifica citas ya generadas. Para cancelar repeticiones futuras sin cambios, edita la original y elige Nunca.
- **Preferencias**. El botón de ajustes permite elegir la comuna predeterminada, la franja de planificación y los avisos meteorológicos opcionales. La ubicación puntual solo selecciona la localidad de referencia más cercana.
- **Sugerencias**. Se evalúan la actividad y su trayecto de ida con el clima de la comuna de destino. Se excluyen los intervalos ocupados y se proponen horarios del mismo día en pasos de 15 minutos. Solo se cambia una hora si se acepta la propuesta. La estimación de temperatura local se usa exclusivamente a +3 h. Los demás valores son horarios del proveedor. El modo de demostración usa fechas fijas de diciembre de 2026. Para otras fechas se necesita un pronóstico vigente.
- **Avisos**. Activa el permiso de Android para recordatorios o cambios. Las tareas sin hora usan 09:00 como referencia. Se programan los siguientes 48 recordatorios y se renuevan periódicamente. WorkManager solicita revisiones aproximadamente cada dos horas para las siguientes 24 horas. El primer riesgo alto o muy alto y cambios relevantes pueden generar avisos. El ahorro de energía, la falta de red o forzar el cierre pueden retrasarlos o impedirlos. Esta función usa el pronóstico real incluso en modo demo. No es un sistema de emergencias.
- **Privacidad**. SQLite en el espacio privado de la app guarda tareas, ajustes y correcciones, sin integración con calendarios externos. Una corrección manual de categoría conserva localmente el texto y la etiqueta aunque se borre la tarea. Puedes borrar este historial en Preferencias. No se envían textos al proveedor del tiempo. Las notificaciones pueden mostrar el título. Desinstalar borra los datos locales.

### Prueba sugerida

Crea «Salir a correr» mañana en Vicuña, con traslado en bicicleta. Compara una hora disponible con otra ocupada y revisa el análisis. Añade «Comprar agua» como subtarea con su propio horario. Marca la subtarea y prueba ambos resultados de la confirmación. Activa un recordatorio futuro y revisa su recepción con la aplicación cerrada. Comprueba persistencia al volver a abrir y prueba la vista sin conexión.

### Clasificador en español

Desde la raíz, ejecuta `python3 tool/agenda/train.py`. El corpus de demostración incluye 84 frases de entrenamiento y 42 de evaluación en siete clases. Cada par de cadenas separa entrenamiento y prueba. Se ajustan centroides TF-IDF de palabras y trigramas, clasificados por similitud coseno. Por debajo de 0,07 se pide contexto. No es una probabilidad. Las reglas para casos ambiguos, la categoría manual y el contexto de las subtareas se aplican después. El esfuerzo y los umbrales de riesgo son heurísticos.

En las 42 frases reservadas, la versión ligera acertó 38 (90,5 %) con 23 400 bytes. Una alternativa preentrenada multilingüe acertó 39 (92,9 %) con 113 MiB solo en pesos. Para replicar la comparación, usar Node con @huggingface/transformers 4.3.2 y el modelo Xenova/paraphrase-multilingual-MiniLM-L12-v2 cuantizado en models/Xenova/paraphrase-multilingual-MiniLM-L12-v2 y ejecutar `node tool/agenda/compare.mjs tool/agenda/corpus.json`. El modelo grande no se distribuye con la app. No se midió su latencia en Android. La muestra es sintética y pequeña. No estima la precisión con tareas reales. Las correcciones no reentrenan automáticamente los pesos.

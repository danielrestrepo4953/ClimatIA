# ClimatIA · Android 0.1.0

Prototipo educativo para la Región de Coquimbo. No emite alertas oficiales ni vigila emergencias en segundo plano.

## Probar en equipo

Instala el APK de prueba en Android desde una fuente de confianza. No requiere cuenta ni servidor propio. La lupa permite elegir una comuna sin ubicación. El botón de ubicación solicita posición aproximada y elige el punto de referencia más cercano. Actualiza con la flecha circular. La hora indica la referencia del pronóstico en Chile.

1. Selecciona La Serena y compara con Vicuña mediante el mapa o la lupa. Amplía el mapa para separar puntos próximos. El color expresa riesgo actual, el texto cambia con la capa.
2. En Perfil activa el ejemplo guardado para comparar resultados entre teléfonos. Usa la misma fecha, comuna y perfil en ambos.
3. Cambia entre Deporte y Trabajo exterior. En Avisos revisa el intervalo y el mensaje. Varias actividades pueden compartir la misma franja. El altavoz usa la voz configurada en Android.
4. Abre «¿Cómo se calculó?» y compara la estimación a tres horas con el proveedor. La notificación es una prueba manual. Si Android solicita permiso, acéptalo y pulsa otra vez.
5. Para dar feedback, anota modelo de teléfono, versión Android, comuna, perfil, modo, pasos, resultado esperado y observado. Evita incluir datos personales.

## Entorno

Flutter 3.50.4 estable, SDK Android 36 y JDK 25. En este equipo Flutter está en ~/.local/opt/flutter y el JDK en ~/Escritorio/android-studio/jbr. Desde la raíz:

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

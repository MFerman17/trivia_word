# Words & Monsters 1.2.9+14 · Candidata de prueba

Parte del ZIP original 1.2.8+13. No modifica la tienda, las compras, las batallas, el banco de preguntas ni el esquema de datos. El kart es una ilustración fija. El avatar muestra al jugador equipado y la estela usa el color de su marco.

- Portal del mapa → entrada directa a un único minijuego, sin selector. Fuga de Runas es una sorpresa (25 % de probabilidad por entrada); en el otro 75 % se juega el minijuego original configurado. No aparece como modo fijo en Desafíos. Ambos comparten el intento diario y el premio que determina MinigameService. Se mantienen los siete juegos y sus ubicaciones.
- Elige Guiado o Experto. Toca una ficha o su botón. El color turquesa señala la selección, no la solución. El último carril seleccionado antes de cruzar la meta decide qué letra recoges. Tras un error se repite la posición. Completa tres palabras antes de quedarte sin ventaja.

## Validación pendiente en Flutter

Usar la misma instalación compatible con la versión original (pubspec.lock indica Flutter >=3.44.0, pubspec.yaml Dart ^3.12.2). La copia mantiene el identificador de Android y los ajustes de Firebase del proyecto. Probar primero en un emulador aislado con una cuenta de prueba. Evitar desinstalar la versión original del teléfono para no perder sus datos.

    flutter pub get
    flutter gen-l10n
    flutter analyze
    flutter test test/rune_race_test.dart
    flutter test
    flutter build apk --debug

El ZIP de origen no incluye gradlew ni el jar del wrapper. Si la herramienta no los regenera, restaurar el wrapper desde la copia de desarrollo compatible con el proyecto. El archivo gradle-wrapper.properties especifica Gradle 9.1.0.

Verificar en español e inglés los dos modos, cambio de carril de extremo a extremo, pausa al minimizar, reanudación, salida, victoria y derrota, no duplicación del premio, actualización del saldo y regreso al mapa. La demo HTML es independiente, no tiene acceso al perfil ni al progreso Android.

# Hoja de ruta

## Fases

1. **Interfaz** (hecha): pestañas (Metrónomo, Canciones, Setlists), Ajustes, panel de
   Herramientas (con "Compartir click") y persistencia en `library.json`.
   No toca el audio.
2. **Motor y sincronización** (hecha):
   - Quantum de Link fijo en 1. El compás lo calcula el motor a partir de un
     pulso de origen, con cambios programados para un pulso futuro.
   - Reglas del click como funciones puras del pulso: click desplazado,
     entrenador de tempo. Con test en C++ (`native/rules_test.cpp`).
   - Broadcast UDP (puerto 20809, cada 300 ms) del líder a los seguidores con
     `{pulso del líder, sonando, compás, origen, próximo cambio}`
     (`lib/share.dart`).
     - El seguidor calcula la diferencia entera de pulsos con
       `k = floor(miPulso − pulsoLíder + 0,05)`.
     - El seguidor arranca solo si el líder ya está sonando. Link no lo hace.
3. **Canciones** (hecha): crear, editar y borrar (nombre, tempo, compás y
   duración opcional), y cargarlas en el metrónomo tocándolas.
4. **Setlists** (hecha): listas ordenadas de canciones, con avance automático
   al acabar la duración de cada una. El tempo y el compás cambian en el pulso
   exacto (`pc_schedule_song`) y al final del setlist se para. Botones de
   anterior/siguiente (cambian en el próximo compás). El broadcast añade el
   nombre de la canción y el estado del setlist: los seguidores ven la misma
   tarjeta (setlist, posición, qué sigue y cuándo), sin los botones.
   - Pausa opcional entre canciones: compases en silencio al tempo de la
     siguiente (tramo silenciado `muteUntil` en las reglas del click, también
     compartido con los seguidores).
   - Comprobado con un seguidor sonando: sigue el cambio de canción con la
     fase del compás igual a la del líder.
5. **Calibración automática de latencia:** hecho. En Ajustes, "Calibrar con
   el líder": un seguidor, con el líder sonando, cambia su click por un tono
   más agudo (2400 Hz) y graba 8 s con el micrófono. Los dos clicks pasan por
   el mismo micrófono, así que su latencia de entrada se anula: la distancia
   entre ambos es lo que este dispositivo va tarde, y se suma al ajuste de
   latencia. No hace falta nada del líder ni del broadcast.
   - Análisis en `native/calibrate.hpp`, probado con grabaciones sintéticas
     (`native/calibrate_test.cpp`): error de menos de 1 ms, también con eco y
     con el líder flojo.
   - Comprobado: el PC con Windows midió 166 ms tarde (a mano habíamos visto
     unos 170); con la corrección, -4 y -5 ms (lo que tarda el sonido entre
     los dos aparatos). El teléfono como seguidor, -3 ms.
   - Si los clicks no dan un desfase estable (80% a menos de 5 ms de la
     mediana), no se aplica nada: líder con click desplazado, otro seguidor
     sonando o ruido. El ataque del click del líder se cuela en nuestra banda;
     se resta antes de buscar nuestros clicks.
   - Límite: errores de más de medio pulso (250 ms a 120 BPM) se confunden;
     calibrar a un tempo moderado y sin otros seguidores sonando.

6. **iOS** (hecho en código, sin probar en un iPhone): el mismo motor C++
   compilado dentro de la app, sin LinkKit (Link es solo cabeceras y ya
   soporta Darwin). Dart lo encuentra con `DynamicLibrary.process()`.
   - `ios/Runner/NativeEngine.mm` incluye `native/engine.cpp` como
     Objective-C++ y `ios/Runner/Miniaudio.m` incluye miniaudio como
     Objective-C. Los ajustes (cabeceras, defines de Link, frameworks, no
     quitar los símbolos `pc_*`) están en `ios/Runner/Engine.xcconfig`.
   - Una sola sesión de audio `PlayAndRecord` (altavoz, Bluetooth A2DP,
     mezcla con otras apps) para el click y el micrófono: si no, abrir el
     micrófono al calibrar pasaría la sesión a `Record` y callaría el click.
   - Latencia de salida: `AVAudioSession.outputLatency + IOBufferDuration`,
     al iniciar y en cada play (un cambio de salida en marcha espera al
     siguiente play).
   - Permiso de micrófono por el mismo canal `prronclick/mic` que Android.
   - Info.plist: red local, micrófono y audio en segundo plano (sigue
     sonando con la pantalla bloqueada).
   - Entitlement `com.apple.developer.networking.multicast`
     (`Runner.entitlements`): sin él iOS bloquea el multicast de Link y el
     broadcast del compás. Apple tiene que concederlo al equipo antes de
     poder firmar: <https://developer.apple.com/contact/request/networking-multicast>.
     Está desactivado en `Engine.xcconfig` hasta entonces (descomentar
     `CODE_SIGN_ENTITLEMENTS`); sin él se puede probar el modo Solo.

7. **Tap tempo y cuenta de entrada** (hecho en código, sin oír en un
   dispositivo):
   - Tap tempo: media de los últimos 5 toques; más de 3 s sin tocar empieza
     de nuevo (`tapBpm` en `lib/song.dart`).
   - Cuenta de entrada (Ajustes: 0, 1 o 2 compases): al dar a play y en cada
     cambio de canción del setlist, después de la pausa, suenan compases de
     click en otro tono (1200/750 Hz) que no cuentan para la duración de la
     canción. Es un tramo `countUntil` en las reglas del click, compartido
     en el broadcast (`count`): los seguidores oyen la cuenta del líder, no
     la de su ajuste. El entrenador de tempo no la silencia.
   - Cada setlist puede fijar su propia cuenta (0, 1 o 2) o usar la de
     Ajustes; manda la del setlist mientras está en marcha. Orden en cada
     cambio: pausa en silencio, cuenta, canción.
8. **Tonalidad, nota, letra, compases libres e importar/exportar** (hecho en
   código, sin probar en dispositivos):
   - Cada canción puede llevar tonalidad, una nota de una línea ("Entra la
     batería sola") y letra. La tonalidad y la nota se ven bajo el nombre en
     el metrónomo y viajan en el broadcast (`key`, `note`). La letra no cabe
     en un paquete UDP: el seguidor muestra la de su propia copia de la
     canción, buscada por nombre.
   - Letra en formato ChordPro (`lib/chordpro.dart`): acordes `[Am]` en
     color dentro del verso, `{comment: ...}` resaltado, nombres de sección
     (`{soc}`, `{sov}`...); el resto de directivas se guarda pero no se ve.
   - Letra en texto plano con secciones (una línea sola "Verse", "Coro 2",
     "Pre-Chorus", "Puente"...) se guarda como ChordPro
     (`{start_of_verse: Verse}` … `{end_of_verse}`), al importar un archivo
     y al guardar la canción (`lyricsToChordPro`). Un texto que ya tiene
     directivas se deja tal cual.
   - Compás con denominador (2, 4, 8, 16), elegido con dos ruedas
     (`lib/meter_picker.dart`). Es solo notación: el click suena una vez por
     pulso y el tempo cuenta esos pulsos (6/8 a 180 BPM = 180 corcheas por
     minuto). El denominador viaja en el broadcast
     (`unit`) para que los seguidores vean el mismo compás.
   - Única excepción: en 6/8, 9/8 y 12/8 el motor añade un acento más
     suave (1300 Hz) cada tres pulsos (`isSubAccent` en las reglas, con
     test). Para eso el denominador llega al motor con `pc_set_beat_unit`,
     de inmediato y sin esperar al compás. 7/8 y otros irregulares solo
     acentúan el 1.
   - Canciones: importar y exportar ChordPro (`{title}`, `{key}`, `{tempo}`,
     `{time}`, `{duration}`, `{meta: nota ...}`, `{new_song}` entre
     canciones). Un texto sin directivas entra como letra con el nombre del
     archivo. Importar una canción con el mismo nombre actualiza la nuestra y
     conserva su id.
   - Setlists: exportar e importar un JSON con el setlist y sus canciones.
     Las canciones se emparejan por id y, si no, por nombre; un setlist con
     el mismo id se actualiza.
   - Los diálogos de archivo son del paquete `file_picker`.

9. **Mi click, flash, rampa de tempo y secciones** (hecho en código; las
   secciones y la rampa comprobadas con el motor real en
   `tool/sections_smoke_test.dart`, el resto sin probar en dispositivos):
   - Mi click (panel de Herramientas, solo en este dispositivo, no se
     comparte): subdivisión (2, 3 o 4 clicks por pulso, más graves y a mitad
     de volumen), volumen y sonido (Pitido, Madera, Digital). Los tres
     sonidos mantienen el tono de 1000/1600 Hz, que es donde la calibración
     de un seguidor busca al líder; solo cambia el timbre.
   - Flash de pantalla (Ajustes): el metrónomo parpadea con cada pulso, más
     fuerte en el 1. Interruptor aparte para la cuenta de entrada, que vale
     con o sin el flash de cada pulso. Por encima de 180 BPM solo parpadea
     el primer pulso del compás (más de tres destellos por segundo pueden
     provocar crisis fotosensibles).
   - Rampa de tempo (herramienta de práctica): sube N BPM cada M compases.
     Cada canción o sección empieza de nuevo desde su tempo, y al parar
     vuelve al tempo inicial. El salto llega hasta 100 ms después del primer
     pulso del compás, no en la muestra exacta.
   - Secciones dentro de una canción: tramos con nombre, compases y, si se
     quiere, tempo y compás propios. Suenan en orden con el mismo mecanismo
     de cambio exacto que los setlists (`pc_schedule_section`: sin pausa ni
     cuenta). La duración de la canción sale de ellas. Tras la última, en
     un setlist pasa a la siguiente canción; suelta, sigue sonando. Parar
     vuelve a la primera sección. El broadcast lleva la sección que suena y
     la que sigue (`section`, `nextSection`).
   - En ChordPro las secciones viajan como
     `{meta: seccion Nombre; compases; tempo; compás}`. No tienen que ver
     con `{start_of_chorus}` y demás, que solo ordenan la letra.

10. **Código de sesión** (hecho):
    - Link une a todos los que están en la red y no tiene forma de
      separarlos, y su licencia no deja modificarlo. Así que con un código en
      Ajustes, Link se apaga y la app sincroniza por su cuenta, en el puerto
      calculado del texto (`sessionPort` en `lib/share.dart`: 500 puertos
      pares desde el 21000, más uno). Bandas con códigos distintos no se ven.
    - El seguidor manda un ping cada 250 ms y se queda con el de menor ida y
      vuelta de los últimos 5 s para saber cuánto va adelantado el reloj del
      líder (`ClockSync`). Con eso pone su línea de tiempo en el beat y el
      tempo que manda el líder (`pc_follow`, con la API pública de Link).
      Solo corrige diferencias de más de 1 ms.
    - Sin Link, play empieza 100 ms después, para que el seguidor se entere
      a tiempo del primer beat.
    - Sin código es Link estándar (20808 y 20809), compatible con Ableton
      Live y otras apps. Con código, esas apps no nos ven.
    - Límite: dos códigos pueden caer en el mismo puerto (1 entre 500).

## Audio con la pantalla apagada (Android) — hecho

- `PlaybackService`: servicio en primer plano (tipo `mediaPlayback`) con
  notificación, wake lock parcial y Wi-Fi lock de baja latencia, para que
  Android no congele la app y Link siga llegando a tiempo.
- La app lo enciende mientras suena el click o mientras comparte (líder o
  seguidor: el seguidor tiene que oír cuando arranca el líder). Lo comprueba
  cada 500 ms porque el play cambia desde muchos sitios.
- Android 12+ solo deja arrancarlo con la app delante; si se niega, se
  reintenta. Se cierra al quitar la app de recientes.
- La notificación tiene un botón **Parar** (también en la pantalla de
  bloqueo). Como líder o en Solo para el click igual que el botón de la app;
  como seguidor primero vuelve a Solo, para no parar a toda la banda.
- Android 13+ pide permiso de notificaciones la primera vez que suena; sin él
  el click sigue sonando con la pantalla apagada, pero no se ve la
  notificación.
- Comprobado en el Samsung: con la pantalla apagada el click siguió sonando, y Parar desde la
  notificación lo detuvo y cerró el servicio.
- Comprobado con el PC como compañero: Parar en el seguidor lo saca de la
  sesión y el líder sigue sonando; Parar en el líder para también al
  seguidor y el teléfono sigue como líder.

## Comprobado con dispositivos reales

- Link alinea la fase entre dispositivos, pero cada uno numera los pulsos con
  una diferencia entera. Esa diferencia se mantiene constante aunque cambie el
  tempo.
- Cambiar el quantum de Link mientras suena no mueve el pulso.
- Si un seguidor se une a una sesión que ya está sonando, Link no lo arranca.
- Con el compás compartido por broadcast, un seguidor que entra tarde arranca
  en menos de 200 ms y su fase dentro del compás coincide con la del líder
  (diferencia de 0,001 pulsos), también al pasar de 3/4 a 5/4 en marcha.
- La latencia que AAudio informa en un Samsung SM-G780G cuadra con la medida
  por micrófono. En un PC con Windows, la latencia real era unos 170 ms mayor
  que la estimada.

## Pendiente

- iOS: compilar y probar en un iPhone (latencia medida contra la calibración,
  llamadas entrantes que interrumpen el audio, Bluetooth). Con la sesión
  activa el motor sigue corriendo en segundo plano aunque esté parado; pararlo
  si se queda sin sonar ni compañeros.
- Latencia real en Windows (reloj de WASAPI).

## Fuera del alcance

PrronClick es un metrónomo para sincronizar a varios músicos, no un
reproductor de playbacks. Ideas diseñadas pero aparcadas:

- Pistas de acompañamiento: [ideas/pistas-de-acompanamiento.md](ideas/pistas-de-acompanamiento.md).

## Herramientas de desarrollo

- `tool/link_smoke.dart`: actúa como líder y comprueba que el tempo es el
  esperado.
- `native/rules_test.cpp`: test de las reglas del click. Se compila con
  `-DPRRONCLICK_TESTS=ON` en `native/CMakeLists.txt`.
- `tool/setlist_smoke.dart`: comprueba que un cambio de canción programado no
  mueve el pulso y que el final del setlist para la música.
- `tool/calibrate_smoke.dart`: sigue al líder y ejecuta la calibración desde
  el PC, imprimiendo cuánto va tarde.
- `native/calibrate_test.cpp`: test del análisis de la calibración (mismo
  `-DPRRONCLICK_TESTS=ON`).
- `tool/latency_probe`: graba el micrófono alineado con Link para medir dónde
  suena cada dispositivo. Se compila con CMake (ver su `CMakeLists.txt`).

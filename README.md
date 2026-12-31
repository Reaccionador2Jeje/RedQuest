# RedQuest

Juego de construcción en primera persona escrito en Ruby. Explora un valle de arcilla y basalto y monta una red de tres balizas a ocho bloques o más entre sí. Después puedes seguir construyendo.

## Jugar en Linux

Instala Ruby 3.3 con su biblioteca estándar. En AnduinOS, desde una sesión gráfica X11 o Wayland con XWayland, ejecuta lo siguiente en la carpeta del proyecto.

```
sudo apt install ruby-full
ruby redquest.rb
```

Se abre una ventana de 800 × 500. El cliente habla directamente con X11 desde Ruby mediante sockets locales. Requiere un servidor de 24 bits con píxeles de 32 bits en orden little-endian y teclado Linux con códigos evdev. La imagen se calcula en CPU a 200 × 109 y se amplía 4 veces. Cada acción actualiza la vista. El mundo espera mientras decides tu próximo movimiento.

| Tecla | Acción |
|---|---|
| W A S D | Caminar y subir escalones de un bloque |
| I K o rueda | Mirar arriba y abajo |
| J L | Girar 15 grados |
| X o clic izquierdo | Capturar un cangrejo cercano o extraer el bloque de la mira |
| 1 a 5 | Elegir material |
| E o clic derecho | Construir contra la cara apuntada |
| C | Fabricar una baliza con 2 cobres y 1 cristal |
| F | Consumir una ración para recuperar vida y hambre |
| Espacio | Esperar un turno |
| M | Activar o silenciar la campana X11 |
| Q o Esc | Guardar y salir |

Prueba **X J X L L X J C E** al iniciar. Recogerás el cristal turquesa y los dos cobres anaranjados, fabricarás una baliza y la colocarás. Busca vetas bajo la arcilla. Usa las coordenadas X y Z para separar tus balizas por al menos ocho bloques.

Los cangrejos rojos se acercan más rápido de noche. Las balizas los inmovilizan a menos de cuatro bloques horizontales. La noche comienza en el turno 80 de cada ciclo de 120. Las caídas de más de tres bloques hacen daño. Si pierdes toda la vida vuelves al campamento con tu inventario.

Cada semilla abre un valle de 64 × 64 × 32. El comando `ruby redquest.rb 123` abre otra partida. La semilla predeterminada es 42. El juego lee los archivos anteriores en `~/.redquest-42.json` y los actualiza al salir. Haz una copia antes de volver a la edición antigua.

## Cooperativo local

Arranca un servidor sin ventana y luego abre hasta cuatro clientes en sesiones separadas.

```
ruby redquest.rb --server 42
ruby redquest.rb --join
```

Cada viajero tiene su propia vista y posición. Todos comparten el reloj, vida, comida, mochila y objetivo. Los demás jugadores aparecen en azul. El servidor guarda tras cada acción en `~/.redquest-coop-42.json`. Al entrar apareces junto a la última posición activa. Detén el servidor con Ctrl+C.

Por defecto solo escucha en 127.0.0.1, puerto TCP 4182. Para una LAN privada de confianza usa la IP local del anfitrión, por ejemplo `REDQUEST_BIND=192.168.1.20 ruby redquest.rb --server 42` y `ruby redquest.rb --join 192.168.1.20` en cada equipo. Usa REDQUEST_PORT para cambiar el puerto en ambos extremos. No expongas el servicio a Internet. No incluye cuentas, cifrado ni protección contra clientes maliciosos.

## Verificación y límites

Ejecuta `ruby test.rb` para probar mundos, construcción, guardado, supervivencia y dos clientes TCP sin pantalla. La ventana se ha probado en Linux con Xvfb. El sonido depende de la campana del escritorio. No incluye audio mezclado, control libre con ratón, Windows ni Wayland sin XWayland.


## 0.2.0 — Motor GPU y Android (experimental)

El comando normal `ruby redquest.rb` usa SDL2 y OpenGL 2.1, mallas de terreno de 16×16 bloques, caras visibles, VBO persistentes, niebla y cámara interpolada. Instala `libsdl2-2.0-0` en Debian/Ubuntu; en Windows instala Ruby y coloca SDL2.dll de la misma arquitectura junto al ejecutable o en PATH. Usa `ruby redquest.rb --software` para conservar el cliente X11 anterior. El cooperativo conserva el cliente anterior. El mundo y los guardados JSON de escritorio siguen siendo compatibles.

WASD continuo, ratón libre, clic izquierdo extrae, derecho coloca, 1–5 selecciona, C fabrica, F come, M guarda, Tab libera el ratón, Q/Esc guarda y sale. Los enemigos ya no suben acantilados de golpe; esperan o buscan pasos adyacentes. El mapa sigue siendo 64×64×32, ahora con tres ruinas explorables y regiones de color diferenciado en partidas nuevas; las partidas existentes conservan su generación anterior.

### Android ARM64

El workflow **RedQuest desktop and Android** genera una APK debug para Android 8.0 o posterior. Abre Actions, selecciona una ejecución terminada y descarga el artefacto `RedQuest-0.2.0-Android-arm64`. Descomprime e instala app-debug.apk. No requiere Termux, conexión permanente ni WebView.

Desliza en la izquierda para caminar, en la derecha para mirar. Usa Extraer, Poner, Fabricar, Comer y la barra de inventario. Guarda al pulsar Guardar o al salir al fondo. Renderizado GLES 2.0, mruby 3.3.0 integrado y lógica en Ruby. Los guardados móviles son locales y no se importan desde escritorio; no incluye cooperativo Android.

Desarrollo: JDK 17, Gradle 8.9, Android SDK 35, NDK 27.2.12479018 y CMake 3.22.1. El workflow documenta los comandos exactos de compilación de mruby y Gradle. Las pruebas `ruby test_session.rb` y el smoke test mruby verifican el núcleo compartido. No se han medido FPS, memoria ni compatibilidad en ThinkPad E430 o Redmi A5; se requiere prueba física.

## RedQuest Online 0.3
La nueva alpha añade un servidor autoritativo Ruby con personajes propios, tres regiones, clases, progreso, criaturas, misiones, comerciantes y gremios. Conserva el modo offline anterior. Consulta [el manual del servidor](online/README.md) para arrancar y conectar desde Android o escritorio. Es una alpha de LAN privada, no un servicio público.

## RedQuest Online 0.4
Grupos de cuatro, dos mazmorras instanciadas originales, equipo de tres rangos, runas de jefe y habilidades de clase. Consulta el [manual de aventuras](online/README.md#aventuras-04).

RedQuest Online 0.4 cambia su presentación a 2D cenital con sprites y tiles originales. El modo offline conserva el 3D.

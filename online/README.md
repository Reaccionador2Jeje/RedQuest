# RedQuest Online 0.4 — alpha privada

Servidor autoritativo Ruby 3.3, sin dependencias externas. Tres regiones de 64×64×32, cada una con terreno y modificaciones compartidas. El servidor controla movimiento, inventario por personaje, oro, XP, misiones, combate, enemigos y gremios. Las cuentas usan credenciales aleatorias de 256 bits; en el servidor solo se conserva su hash. No hay contraseñas ni datos personales requeridos. El archivo de personajes y mundo se guarda de forma atómica cada 15 segundos y al desconectar.

## Arranque local
```bash
ruby online/server.rb
ruby redquest.rb --online 127.0.0.1 Cris guardian
```
Roles: guardian (más salud), explorer (más daño), artisan (salud intermedia). El cliente conserva una credencial local por IP, puerto y nombre. Guarda una copia privada de ~/.redquest-online.json: no compartas su contenido.

## Jugar por LAN (servidor de confianza)
En un equipo anfitrión, localiza su IP privada con `hostname -I` y ejecuta:
```bash
REDQUEST_BIND=0.0.0.0 ruby online/server.rb
```
En otro equipo usa `ruby redquest.rb --online IP_DEL_ANFITRION NOMBRE explorer`. En Android instala el APK de Actions y pulsa Online, introduce la IP, puerto 4190, nombre y clase. Usa un nombre diferente por jugador. Esta versión usa TCP sin TLS; únicamente en una red privada de confianza, nunca abrir el puerto del router a Internet. Una publicación pública requiere TLS, moderación, recuperación de cuenta, rate limiting por IP, copias y operación de servidor.

## Controles
WASD en coordenadas cardinales, X/clic izquierdo atacar o extraer, E/clic derecho poner, C fabricar, F ración, 1–5 inventario. P cambia de región desde campamento; R reclama misión completada; B compra ración (5 oro), V vende cobre (+3 oro). Android ofrece esas acciones y gestión de gremio en el menú Online. El cliente de consola permite crear/unirse a gremios:
```bash
ruby online/console.rb 127.0.0.1 Cris guardian
```
Escribe `guild_create AtDev` (15 oro) o `guild_join AtDev` (gremio abierto). El mercado permite listar materiales con `sell MATERIAL CANTIDAD PRECIO`, consultar con `market`, comprar con `buy ID` y cancelar con `cancel ID`. Las ofertas quedan en custodia del servidor hasta venta o cancelación. No pueden moverse dos sesiones con el mismo personaje. Salir de Online en Android cierra la actividad; volver a abrir permite escoger modo offline, que conserva su guardado separado.

El servidor limita sesiones simultáneas a 32. Esto es una alpha de RPG multijugador persistente, no una infraestructura masiva lista para producción; las regiones son instancias del mismo formato voxel, no mundos ilimitados. No incluye PvP, chat, hosting público ni transferencias entre servidores. Los tres retos son de minería, combate y construcción. Pruebas: `ruby test_online.rb` (autenticación, sincronización, riqueza, movimiento, misiones, gremios, viaje, persistencia y 32 conexiones TCP).


## Aventuras 0.4

- Grupo de hasta 4 jugadores: crea con `party`, comparte el código con tus compañeros de confianza, únete con `join CODIGO`. Sal con `leave`.
- En campamento, el líder abre `crypt` (nivel 1) o `citadel` (nivel 3); cada miembro usa el mismo comando para entrar. Los jugadores sin grupo pueden entrar solos. Las expediciones son instancias separadas con seis guardianes y un jefe protegido hasta derrotarlos.
- Derrota enemigos con X; T activa la habilidad de clase (guardián: escudo, explorador: golpe potente, artesano: curación cercana). Tiempo de recarga: 8 s.
- El terreno de las mazmorras no puede editarse. P o `exit` devuelve al campamento. Las expediciones duran hasta 30 minutos y no persisten si se reinicia el servidor. El equipo, las runas y las victorias sí se guardan.
- Mejora arma y armadura con `weapon` / `armor` desde el campamento. Necesitas cobre, cristal y oro; el tercer rango requiere una runa de jefe. Las runas se ganan al aportar al combate de una expedición completada.
- En el cliente gráfico de escritorio, pulsa Enter para escribir los comandos anteriores sin desconectarte. En Android, Online → Aventuras y equipo ofrece los mismos controles.
- Prueba adicional: `ruby test_adventure.rb` verifica aislamiento, grupos, límites de nivel, jefe protegido, recompensas, recetas y recuperación tras reinicio.

Alpha privada: no TLS, no PvP, no chat ni alojamiento público. Se conserva el protocolo 3 para clientes antiguos, aunque estos no tienen los menús nuevos.


## Presentación MMORPG 2D

La versión 0.4 utiliza **2D cenital** en todos los clientes nuevos online. El terreno voxel del servidor se proyecta como tiles cuadrados con alturas y bordes sombreados. Los personajes y criaturas tienen sprites pixel art originales dibujados mediante geometría plana. No se generan caras 3D ni se aplica perspectiva en modo online.

- WASD: norte/sur/oeste/este absolutos; clic para orientar y atacar/construir. X/E usan el cuadro adyacente resaltado. En Android, el joystick izquierdo mueve; tocar o arrastrar a la derecha orienta al personaje.
- Las mazmorras y regiones se muestran como mapas 2D. Cámara sigue al héroe; no gira con la vista.
- La autoridad sigue siendo Ruby: el servidor comprueba los límites del mapa, alcance, colisiones y materiales. Se mantiene el formato de guardados, las sesiones y el protocolo 3; los clientes 0.3 siguen usando sus controles relativos.
- Offline conserva el modo 3D. Pruebas: `ruby test_topdown.rb` y prueba de mallas 2D en mruby.

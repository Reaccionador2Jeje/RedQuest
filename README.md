# RedQuest

Juego de construcción en primera persona escrito en Ruby. Explora un valle de arcilla y basalto y monta una red de tres balizas a ocho bloques o más entre sí. Después puedes seguir construyendo.

## Jugar

Usa Ruby 3.3 con su biblioteca estándar y una terminal UTF-8 con color de 24 bits de al menos 74 columnas y 15 filas. En AnduinOS puedes instalar Ruby con `sudo apt install ruby-full`.

```
ruby redquest.rb
ruby redquest.rb 123
```

Cada número abre un mundo diferente. El predeterminado es 42. Al salir con Q se guarda en `~/.redquest-42.json` o el archivo de la semilla elegida. Repite el comando para continuar.

| Tecla | Acción |
|---|---|
| W A S D | Caminar y subir escalones de un bloque |
| I K | Mirar arriba y abajo |
| J L | Girar 15 grados |
| X | Extraer el bloque de la mira |
| 1 a 5 | Elegir material |
| E | Construir contra la cara apuntada |
| C | Fabricar y seleccionar una baliza usando 2 cobres y 1 cristal |
| Q | Guardar y salir |

Prueba desde el inicio con **X J X L L X J C E**. Recogerás el cristal turquesa y los dos cobres anaranjados, fabricarás una baliza y la colocarás. Para las otras dos, busca vetas bajo la arcilla. Mide la distancia horizontal con las coordenadas X y Z. Puedes recuperar una baliza con X.

## Desarrollo

Ejecuta `ruby test.rb` para probar cuatro semillas. El motor recorre la cuadrícula con rayos 3D, dibuja dos píxeles por carácter y actualiza la vista con cada tecla. El terreno mide 64 × 64 × 32. El archivo de guardado conserva las modificaciones sobre el terreno generado.

Versión inicial para un jugador. Sin ventana gráfica, audio, criaturas ni red. Probado en Linux. Falta verificar Windows Terminal.
